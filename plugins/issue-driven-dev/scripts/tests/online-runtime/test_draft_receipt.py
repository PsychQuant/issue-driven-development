"""Exact native draft creation receipt; fake REST, actual canonical gate."""
import copy
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "gh-egress.sh"
REPO = "owner/repo"
WEB = "https://github.com/" + REPO
TITLE = "A draft"
BODY = "Refs #42\n\nA clean change.\n"
HEAD, BASE = "a" * 40, "b" * 40
DIGEST = hashlib.sha256((TITLE + "\0" + BODY).encode()).hexdigest()
ROOT = "repos/" + REPO
BRANCH = "idd/42-run"
HEAD_REF = ROOT + "/git/ref/heads/" + BRANCH
BASE_REF = ROOT + "/git/ref/heads/main"
LOCATION = hashlib.sha256((REPO + "\0main\0" + BRANCH).encode()).hexdigest()
PIN = f"55:19:{BASE}:{HEAD}:{DIGEST}:{LOCATION}"


class Receipt(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        stub = self.root / "gh"
        stub.write_text(f"#!{sys.executable}\n" + """import json, os, sys
from pathlib import Path
root = Path(os.environ['DRAFT_FIXTURE'])
argv = sys.argv[1:]
post = '-X' in argv
payload = json.load(sys.stdin) if post else None
with (root / 'calls').open('a') as f: f.write(json.dumps([argv, payload]) + '\\n')
if argv[-2:] != ['--hostname', 'github.com'] or argv[0] != 'api':
    sys.exit(91)
data = json.loads((root / 'response').read_text())
key = argv[1]
if post:
    if argv[2:-2] != ['-X', 'POST', '--input', '-'] or key != 'repos/owner/repo/pulls':
        sys.exit(92)
    if data.get('lost'):
        print('private diagnostic', file=sys.stderr)
        sys.exit(1)
    if data.get('malformed'):
        os.write(1, json.dumps(data['receipt'], ensure_ascii=False).encode().replace(bytes([239,191,189]), bytes([255])))
        sys.exit(0)
    print(data.get('raw_receipt', json.dumps(data['receipt'])))
else:
    count = sum(1 for line in (root / 'calls').read_text().splitlines()
                if json.loads(line)[0][1] == key)
    result = data.get(key + ':after', data.get(key)) if count > 1 else data.get(key)
    if isinstance(result, str):
        print(result)
    else:
        print(json.dumps(result))
""")
        stub.chmod(0o700)
        self.bodyfile = self.root / "body"
        self.bodyfile.write_bytes(BODY.encode())
        repo = {"id": 55, "full_name": REPO, "html_url": WEB}
        self.data = {
            "user": {"id": 19},
            ROOT: repo,
            HEAD_REF: {"ref": "refs/heads/" + BRANCH, "object": {"type": "commit", "sha": HEAD}},
            BASE_REF: {"ref": "refs/heads/main", "object": {"type": "commit", "sha": BASE}},
            "receipt": {"number": 8, "id": 1008, "title": TITLE, "body": BODY,
                        "state": "open", "draft": True, "user": {"id": 19},
                        "html_url": WEB + "/pull/8",
                        "head": {"ref": BRANCH, "sha": HEAD, "repo": copy.deepcopy(repo)},
                        "base": {"ref": "main", "sha": BASE, "repo": copy.deepcopy(repo)}},
        }
        (self.root / "claude.json").write_text("{}")
        self.env = dict(os.environ, IDD_GH_BIN=str(stub), IDD_CLAUDE_JSON=str(self.root / "claude.json"),
                        DRAFT_FIXTURE=str(self.root), GH_HOST="not-github.example")
        self.env.pop("CLAUDE_CODE_REMOTE", None)
        self.env.pop("IDD_CLOUD_HOLD", None)

    def invoke(self, pin=PIN, repo=REPO, branch=BRANCH, draft=True, extra=(), attested=True, env=None):
        (self.root / "calls").write_text("")
        (self.root / "response").write_text(json.dumps(self.data))
        args = ["bash", str(SCRIPT), "pr-create", "--repo", repo, "--title", TITLE,
                "--body-file", str(self.bodyfile), "--base", "main", "--head", branch,
                "--draft-receipt", pin]
        if draft:
            args += ["--draft"]
        if attested:
            args += ["--scrub-attested", "warn"]
        p = subprocess.run(args + list(extra), env=env or self.env, text=True, capture_output=True, timeout=30)
        calls = [json.loads(x) for x in (self.root / "calls").read_text().splitlines()]
        self.assertNotIn("private diagnostic", p.stdout + p.stderr)
        return p, calls

    def reject(self, posts, **kwargs):
        p, calls = self.invoke(**kwargs)
        self.assertNotEqual(p.returncode, 0, p.stdout)
        self.assertEqual(p.stdout, "")
        self.assertEqual(sum("-X" in c[0] for c in calls), posts, calls)
        return p

    def test_exact_receipt(self):
        p, calls = self.invoke()
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual([c[0][1] for c in calls],
                         ["user", ROOT, HEAD_REF, BASE_REF, ROOT + "/pulls", "user", ROOT, HEAD_REF, BASE_REF])
        self.assertEqual([c[1] for c in calls if "-X" in c[0]],
                         [{"title": TITLE, "body": BODY, "base": "main", "head": BRANCH, "draft": True}])
        self.assertEqual(json.loads(p.stdout), {"schema_version": 1, "status": "created", "repo": REPO,
                        "repo_id": 55, "writer_id": 19, "pr": 8, "pr_id": 1008, "state": "open", "draft": True,
                        "base_ref": "main", "base": BASE, "branch": BRANCH, "head": HEAD,
                        "text_sha256": DIGEST, "url": WEB + "/pull/8"})
        self.assertNotIn(BODY.strip(), p.stdout)

    def test_bad_pin_or_destination_no_write(self):
        for kwargs in ({"pin": "bad"}, {"pin": PIN.replace(":19:", ":20:")},
                       {"pin": PIN.replace("55:", "56:", 1)}, {"pin": PIN[:-1] + "0"},
                       {"pin": PIN.replace(HEAD, "c" * 40)}, {"draft": False},
                       {"repo": "other.example/owner/repo"}, {"branch": "fork:idd/42-run"},
                       {"branch": "idd/../secret"}, {"branch": "idd/other"}, {"extra": ("--draft-receipt", PIN)}, {"attested": False}):
            with self.subTest(kwargs=kwargs):
                self.reject(0, **kwargs)

    def test_stale_or_unavailable_refs_before_post(self):
        original = copy.deepcopy(self.data)
        for key, value in ((HEAD_REF, None), (BASE_REF, None),
                           (HEAD_REF, {"ref": "refs/heads/" + BRANCH, "object": {"type":"commit", "sha":"c"*40}}),
                           (ROOT, '{"id":55,"id":55,"full_name":"owner/repo","html_url":"https://github.com/owner/repo"}')):
            self.data = copy.deepcopy(original)
            self.data[key] = value
            self.reject(0)

    def test_changed_or_ambiguous_positive_response_holds(self):
        original = copy.deepcopy(self.data)
        for field, value in (("title", "Changed"), ("body", BODY.rstrip()), ("id", True),
                             ("number", 9), ("draft", False), ("state", "closed"), ("user", {"id":20}),
                             ("html_url", WEB + "/pull/8?other=1")):
            self.data = copy.deepcopy(original)
            self.data["receipt"][field] = value
            self.assertIn("readback", self.reject(1).stderr)
        for side, field, value in (("head", "sha", "c"*40), ("base", "sha", "c"*40),
                                   ("head", "ref", "idd/other"), ("base", "repo", {"id":56,"full_name":REPO})):
            self.data = copy.deepcopy(original)
            self.data["receipt"][side][field] = value
            self.reject(1)
        self.data = copy.deepcopy(original)
        self.data["raw_receipt"] = json.dumps(self.data["receipt"])[:-1] + ', "id": 1008}'
        self.reject(1)

    def test_after_post_ref_or_authority_change_and_lost_response(self):
        original = copy.deepcopy(self.data)
        for key, value in ((HEAD_REF, None), (BASE_REF, None), ("user", {"id":20}),
                           (ROOT, {"id":56,"full_name":REPO,"html_url":WEB})):
            self.data = copy.deepcopy(original)
            self.data[key + ":after"] = value
            self.assertIn("readback", self.reject(1).stderr)
        self.data = copy.deepcopy(original)
        self.data["lost"] = True
        self.reject(1)

    def test_invalid_utf8_is_not_a_valid_original_receipt(self):
        body = BODY + "A replacement character \ufffd.\n"
        digest = hashlib.sha256((TITLE + "\0" + body).encode()).hexdigest()
        pin = f"55:19:{BASE}:{HEAD}:{digest}:{LOCATION}"
        self.bodyfile.write_text(body)
        self.data["receipt"]["body"] = body
        p, _ = self.invoke(pin=pin)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.data["malformed"] = True
        self.reject(1, pin=pin)

    def test_actual_gate_rejects_privacy_and_hold(self):
        self.bodyfile.write_text(BODY + "Private file /Users/fixture/secret.\n")
        digest = hashlib.sha256((TITLE + "\0" + self.bodyfile.read_text()).encode()).hexdigest()
        self.assertEqual(self.reject(0, pin=f"55:19:{BASE}:{HEAD}:{digest}:{LOCATION}").returncode, 10)
        self.bodyfile.write_bytes(BODY.encode())
        hold = self.root / "hold"
        hold.write_text("kind=security\nreason=fixture\n")
        self.reject(0, env=dict(self.env, CLAUDE_CODE_REMOTE="true", IDD_CLOUD_HOLD=str(hold)))


if __name__ == "__main__":
    unittest.main()
