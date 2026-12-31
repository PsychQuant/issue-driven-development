"""Positive creation receipts from the actual canonical egress entry point."""
from concurrent.futures import ThreadPoolExecutor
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
API = "https://api.github.com/repos/" + REPO
REQUEST = "a" * 64
TITLE = "A test issue"
BODY = "## Problem\nConfirm the actual issue.\n\n<!-- idd:online-intake=" + REQUEST + " -->\n"
DIGEST = hashlib.sha256((TITLE + "\0" + BODY).encode()).hexdigest()
PIN = f"55:19:{REQUEST}:{DIGEST}"


class Receipt(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.stub = self.root / "gh"
        self.stub.write_text(f"#!{sys.executable}\n" + """import json, os, sys
from pathlib import Path
root = Path(os.environ['RECEIPT_FIXTURE'])
argv = sys.argv[1:]
post = '-X' in argv
payload = json.load(sys.stdin) if post else None
with (root / 'calls').open('a') as f: f.write(json.dumps([argv, payload]) + '\\n')
if argv[-2:] != ['--hostname', 'github.com'] or argv[0] != 'api':
    sys.exit(91)
data = json.loads((root / 'response').read_text())
key = argv[1]
if post:
    if argv[2:-2] != ['-X', 'POST', '--input', '-'] or key != 'repos/owner/repo/issues':
        sys.exit(92)
    if data.get('native'):
        try:
            with (root / 'created').open('x') as f: json.dump(data['receipt'], f)
        except FileExistsError:
            sys.exit(93)
    if data.get('lost'):
        print('private diagnostic', file=sys.stderr)
        sys.exit(1)
    if data.get('malformed'):
        os.write(1, json.dumps(data['receipt'], ensure_ascii=False).encode().replace(bytes([239,191,189]), bytes([255])))
        sys.exit(0)
    print(data.get('raw_receipt', json.dumps(data['receipt'])))
else:
    if data.get('native') and ('/issues?' in key or key.endswith('/issues/42')):
        visible = (root / 'created').exists() and data.get('visible', True)
        row = json.loads((root / 'created').read_text()) if visible else None
        if row and data.get('edited'):
            row['body'] += 'Updated after creation.\\n'
        print(json.dumps(([row] if row else []) if '/issues?' in key else row))
        sys.exit(0)
    count = sum(1 for line in (root / 'calls').read_text().splitlines()
                if json.loads(line)[0][1] == key)
    result = data.get(key)
    if count > 1:
        result = data.get(key + ':after', result)
    print(data.get('raw_' + key, json.dumps(result)))
""")
        self.stub.chmod(0o700)
        self.bodyfile = self.root / "body"
        self.bodyfile.write_bytes(BODY.encode())
        self.data = {
            "user": {"id": 19},
            "repos/" + REPO: {"id": 55, "full_name": REPO, "html_url": WEB},
            "receipt": {"number": 42, "id": 1042, "title": TITLE, "body": BODY,
                        "state": "open", "user": {"id": 19},
                        "repository_url": API, "html_url": WEB + "/issues/42"},
        }
        (self.root / "claude.json").write_text("{}")
        self.env = dict(os.environ, IDD_GH_BIN=str(self.stub), IDD_CLAUDE_JSON=str(self.root / "claude.json"),
                        RECEIPT_FIXTURE=str(self.root), GH_HOST="not-github.example")
        self.env.pop("CLAUDE_CODE_REMOTE", None)
        self.env.pop("IDD_CLOUD_HOLD", None)

    def invoke(self, pin=PIN, repo=REPO, extra=(), env=None, attested=True):
        (self.root / "calls").write_text("")
        (self.root / "response").write_text(json.dumps(self.data))
        args = ["bash", str(SCRIPT), "create", "--repo", repo, "--title", TITLE,
                "--body-file", str(self.bodyfile), "--intake-receipt", pin]
        if attested:
            args += ["--scrub-attested", "warn"]
        p = subprocess.run(args + list(extra), env=env or self.env, text=True,
                           capture_output=True, timeout=30)
        calls = [json.loads(x) for x in (self.root / "calls").read_text().splitlines()]
        self.assertNotIn("private diagnostic", p.stdout + p.stderr)
        return p, calls

    def posts(self, calls):
        return [x for x in calls if "-X" in x[0]]

    def reject(self, posts, **kwargs):
        p, calls = self.invoke(**kwargs)
        self.assertNotEqual(p.returncode, 0, p.stdout)
        self.assertEqual(p.stdout, "")
        self.assertEqual(len(self.posts(calls)), posts, calls)
        return p

    def test_receipt_exact_bytes_and_identity(self):
        p, calls = self.invoke()
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(self.posts(calls), [[["api", "repos/owner/repo/issues", "-X", "POST",
                                               "--input", "-", "--hostname", "github.com"],
                                              {"title": TITLE, "body": BODY}]])
        self.assertEqual([c[0][1] for c in calls],
                         ["user", "repos/owner/repo", "repos/owner/repo/issues", "user", "repos/owner/repo"])
        self.assertEqual(json.loads(p.stdout), {
            "schema_version": 1, "status": "created", "repo": REPO, "request_id": REQUEST,
            "payload_sha256": DIGEST, "issue": 42, "issue_state": "open",
            "native_identity": {"repo_id": 55, "writer_id": 19, "issue_id": 1042},
            "url": WEB + "/issues/42"})
        self.assertNotIn("Confirm the actual issue", p.stdout)

    def test_bad_preflight_zero_post(self):
        for pin in ("bad", PIN.replace(":19:", ":20:"), PIN.replace("55:", "56:", 1),
                    PIN[:-1] + "0", PIN.replace(REQUEST, "b" * 64)):
            with self.subTest(pin=pin):
                self.reject(0, pin=pin)
        self.reject(0, repo="enterprise.example/owner/repo")
        self.reject(0, extra=("--label", "bug"))
        self.reject(0, extra=("--intake-receipt", PIN))
        self.reject(0, repo="owner/..")
        self.reject(0, attested=False)
        self.data["repos/" + REPO]["full_name"] = "other/repo"
        self.reject(0)

    def test_wrong_and_lost_receipts_no_replay(self):
        sample = self.data["receipt"].copy()
        for changes in ({"id": True}, {"id": 0}, {"number": 0}, {"number": 11},
                        {"body": BODY.rstrip()}, {"title": "Changed"}, {"state": "closed"},
                        {"user": {"id": 20}}, {"html_url": "https://evil.example/owner/repo/issues/42"},
                        {"repository_url": "https://api.github.com/repos/other/repo"},
                        {"pull_request": {}}, {"html_url": WEB + "/pull/42"}, {"html_url": WEB + "/issues/42?x=1"}):
            with self.subTest(changes=changes):
                self.data["receipt"] = dict(sample, **changes)
                p = self.reject(1)
                self.assertIn("readback", p.stderr)
        self.data["receipt"] = None
        self.reject(1)
        self.data["receipt"] = sample
        self.data["raw_receipt"] = json.dumps(sample)[:-1] + ', "id": 1042}'
        self.reject(1)
        del self.data["raw_receipt"]
        self.data["lost"] = True
        self.reject(1)

    def test_identity_changes_after_post(self):
        self.data["user:after"] = {"id": 20}
        self.reject(1)
        del self.data["user:after"]
        self.data["repos/" + REPO + ":after"] = {"id": 56, "full_name": REPO, "html_url": WEB}
        self.reject(1)

    def test_invalid_utf8_is_not_original_issue_receipt(self):
        body = BODY + "A replacement character \ufffd.\n"
        self.bodyfile.write_bytes(body.encode())
        self.data["receipt"]["body"] = body
        digest = hashlib.sha256((TITLE + "\0" + body).encode()).hexdigest()
        pin = f"55:19:{REQUEST}:{digest}"
        p, _ = self.invoke(pin=pin)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.data["malformed"] = True
        self.reject(1, pin=pin)

    def test_duplicate_authority_json_rejected_before_post(self):
        self.data["raw_user"] = '{"id":19,"id":19}'
        self.reject(0)

    def test_existing_cloud_hold_blocks_before_post(self):
        hold = self.root / "hold"
        hold.write_text("kind=security\nreason=fixture\n")
        env = dict(self.env, CLAUDE_CODE_REMOTE="true", IDD_CLOUD_HOLD=str(hold))
        self.reject(0, env=env)

    def test_exact_intake_bytes_still_pass_the_privacy_gate(self):
        body = BODY + "A private home path /Users/fixture/secret.\n"
        self.bodyfile.write_bytes(body.encode())
        digest = hashlib.sha256((TITLE + "\0" + body).encode()).hexdigest()
        p = self.reject(0, pin=f"55:19:{REQUEST}:{digest}")
        self.assertEqual(p.returncode, 10)

    def test_newline_and_marker_are_not_normalized(self):
        self.bodyfile.write_bytes(BODY.rstrip().encode())
        self.reject(0)
        no_marker = "Different body\n"
        self.bodyfile.write_bytes(no_marker.encode())
        new_digest = hashlib.sha256((TITLE + "\0" + no_marker).encode()).hexdigest()
        self.reject(0, pin=f"55:19:{REQUEST}:{new_digest}")


    def test_fixed_watchdog_terminates_owned_descendants(self):
        import importlib.util
        import time
        spec = importlib.util.spec_from_file_location("native_watchdog_fixture", SCRIPT.with_name("online-intake-native.py"))
        native = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(native)
        started = self.root / "child-started"
        later = self.root / "child-later"
        child = "import pathlib,time,sys; pathlib.Path(sys.argv[1]).touch(); time.sleep(3.5); pathlib.Path(sys.argv[2]).touch()"
        parent = "import subprocess,sys,time; subprocess.Popen(sys.argv[1:]); time.sleep(10)"
        with self.assertRaises(subprocess.TimeoutExpired):
            native.fixed_call([sys.executable, "-c", parent, sys.executable, "-c", child, str(started), str(later)], timeout=2)
        self.assertTrue(started.exists(), "child must have started before expiry")
        time.sleep(2)
        self.assertFalse(later.exists(), "owned child survived the timeout")

    def native_setup(self):
        self.journal = self.root / "journal"
        self.journal.mkdir(mode=0o700)
        script = SCRIPT.with_name("online-intake-journal.py")
        p = subprocess.run([sys.executable, "-I", str(script), "init", "--journal-dir", str(self.journal)],
                           capture_output=True, text=True, check=True)
        self.journal_id = json.loads(p.stdout)["journal_id"]
        self.data["native"] = True
        self.packet = {"schema_version": 1, "repo": REPO, "request_id": REQUEST,
                       "payload_sha256": DIGEST, "title": TITLE, "body": BODY,
                       "approval": {"status": "approved", "repo": REPO, "request_id": REQUEST,
                                    "payload_sha256": DIGEST}}
        (self.root / "calls").write_text("")

    def native_prepare(self):
        (self.root / "response").write_text(json.dumps(self.data))

    def native(self, env=None):
        script = SCRIPT.with_name("online-intake-native.py")
        args = [sys.executable, "-I", str(script), "--repo", REPO, "--repo-id", "55", "--writer-id", "19",
                "--journal-dir", str(self.journal), "--journal-id", self.journal_id, "--scrub-attested", "warn"]
        p = subprocess.run(args, input=json.dumps(self.packet), env=env or self.env, text=True,
                           capture_output=True, timeout=45)
        self.assertTrue(p.stdout, p.stderr)
        result = json.loads(p.stdout)
        self.assertFalse(result["create_authorized"])
        self.assertFalse(result["verified"])
        return p.returncode, result

    def native_posts(self):
        return self.posts([json.loads(x) for x in (self.root / "calls").read_text().splitlines()])

    def test_native_full_fixed_writer_with_two_contenders_and_restart(self):
        self.native_setup()
        self.native_prepare()
        with ThreadPoolExecutor(2) as pool:
            results = list(pool.map(lambda _: self.native(), range(2)))
        self.assertIn(0, [x[0] for x in results], results)
        self.assertEqual(len(self.native_posts()), 1)
        code, out = self.native()
        self.assertEqual((code, out["status"], out["issue"]), (0, "resume-existing", 42))
        self.assertEqual(out["native_identity"], {"repo_id": 55, "writer_id": 19, "issue_id": 1042})
        self.assertEqual(len(self.native_posts()), 1)

        # Creation and execution use distinct keys. The direct
        # continuation uses the actual native readback, patrol obtains the
        # same numeric issue identity from the fake server's persisted issue.
        import threading
        script = SCRIPT.with_name("online-execution-journal.py")
        args = [sys.executable, "-I", str(script)]
        common = ["--journal-dir", str(self.journal)]
        init = subprocess.run(args + ["init"] + common, capture_output=True, text=True, check=True)
        exec_id = json.loads(init.stdout)["journal_id"]
        server_issue = json.loads((self.root / "created").read_text())
        native_identity = out["native_identity"]
        roots = [
            ("intake", {"repo":REPO, "repo_id":native_identity["repo_id"], "issue":out["issue"],
                        "issue_id":native_identity["issue_id"]}),
            ("patrol", {"repo":REPO, "repo_id":self.data["repos/" + REPO]["id"],
                        "issue":server_issue["number"], "issue_id":server_issue["id"]})]
        barrier = threading.Barrier(2)
        def enter(pair):
            source, root = pair
            packet = {"schema_version":1,"authority":"fixed-local","source":source,
                      "root":root,"scope":"chain","workflow_revision":"a"*40,
                      "existing_work":"clear","issue_state":"open"}
            barrier.wait(timeout=5)
            p = subprocess.run(args + ["reserve"] + common + ["--journal-id",exec_id],
                               input=json.dumps(packet), capture_output=True, text=True, timeout=20)
            return p.returncode, json.loads(p.stdout)
        with ThreadPoolExecutor(2) as pool:
            execution = list(pool.map(enter, roots))
        self.assertCountEqual([rc for rc, _ in execution], [0, 3])
        self.assertEqual(sum(result["execution_reserved"] for _,result in execution), 1)
        self.assertEqual(len(self.native_posts()), 1)

    def test_native_lost_response_and_two_empty_lookups_never_replay(self):
        self.native_setup()
        self.data.update(lost=True, visible=False)
        self.native_prepare()
        for _ in range(3):
            code, out = self.native()
            self.assertEqual((code, out["status"]), (3, "await-readback"))
            self.assertEqual(len(self.native_posts()), 1)
        self.data.update(visible=True)
        self.native_prepare()
        code, out = self.native()
        self.assertEqual((code, out["status"], out["issue"]), (0, "resume-existing", 42))
        self.assertEqual(len(self.native_posts()), 1)

    def test_native_positive_receipt_then_mutated_body_blocks_resume(self):
        import sqlite3
        self.native_setup()
        self.data["edited"] = True
        self.native_prepare()
        self.assertEqual(self.native()[0], 3)
        with sqlite3.connect(self.journal / "intake.sqlite3") as db:
            self.assertEqual(db.execute("SELECT payload, issue, issue_id FROM requests").fetchone(), (DIGEST, 42, 1042))
        self.assertEqual(self.native()[0], 3)
        self.assertEqual(len(self.native_posts()), 1)

    def test_native_real_egress_hold_and_missing_approval_zero_post(self):
        self.native_setup()
        self.native_prepare()
        self.packet["approval"]["status"] = "missing"
        self.assertEqual(self.native()[0], 3)
        self.assertEqual((self.root / "calls").read_text(), "")
        self.packet["approval"]["status"] = "approved"
        hold = self.root / "hold"
        hold.write_text("kind=security\nreason=fixture\n")
        env = dict(self.env, CLAUDE_CODE_REMOTE="true", IDD_CLOUD_HOLD=str(hold))
        self.assertEqual(self.native(env)[0], 3)
        self.assertEqual(len(self.native_posts()), 0)
        self.assertEqual(self.native()[0], 3)  # do not replay even after hold removed
        self.assertEqual(len(self.native_posts()), 0)


if __name__ == "__main__":
    unittest.main()
