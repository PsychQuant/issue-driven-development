"""Read-only native intake lookup: a fake gh records only REST GETs."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "online-intake-lookup.py"
REQ = "a" * 64
REPO = "owner/repo"
MARKER = f"<!-- idd:online-intake={REQ} -->"
BODY = "## Problem\nExample.\n\n" + MARKER + "\n"
TITLE = "Test request"
BASE = "https://api.github.com/repos/" + REPO
WEB = "https://github.com/" + REPO


def item(n, body=BODY, state="open", actor=19):
    return {"number": n, "id": 1000 + n, "title": TITLE, "body": body, "state": state,
            "user": {"id": actor}, "repository_url": BASE, "html_url": f"{WEB}/issues/{n}"}


class Lookup(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.stub = self.root / "gh"
        self.stub.write_text(f"#!{sys.executable}\n" + """import json, os, sys
from pathlib import Path
root = Path(os.environ['FIXTURE_ROOT'])
argv = sys.argv[1:]
with (root / 'calls').open('a') as f: f.write(json.dumps(argv) + '\\n')
if len(argv) != 4 or argv[0] != 'api' or argv[2:] != ['--hostname', 'github.com']:
    sys.exit(91)
data = json.loads((root / 'responses').read_text())
value = data.get(argv[1], {'fail': True})
if isinstance(value, dict) and value.get('fail'):
    print('private diagnostic', file=sys.stderr)
    sys.exit(1)
print(json.dumps(value))
""")
        self.stub.chmod(0o700)
        self.responses = {"user": {"id": 19}, "repos/" + REPO: {"id": 55, "full_name": REPO, "html_url": WEB}}
        self.page(1, [])

    def key(self, p):
        return f"repos/{REPO}/issues?state=all&sort=created&direction=asc&per_page=100&page={p}"

    def page(self, p, rows):
        self.responses[self.key(p)] = rows

    def find(self, *rows):
        self.page(1, list(rows))
        for row in rows:
            if isinstance(row, dict) and "number" in row:
                self.responses[f"repos/{REPO}/issues/{row['number']}"] = row

    def call(self, expected="unknown", code=3, **overrides):
        (self.root / "responses").write_text(json.dumps(self.responses))
        env = dict(os.environ, IDD_GH_BIN=str(self.stub), FIXTURE_ROOT=str(self.root))
        params = {"repo": REPO, "request-id": REQ, "repo-id": "55", "writer-id": "19"}
        params.update(overrides)
        p = subprocess.run([sys.executable, "-I", str(SCRIPT)] + [s for k, v in params.items() for s in ("--" + k, v)],
                           capture_output=True, text=True, env=env, timeout=20)
        self.assertEqual(p.returncode, code, p.stderr)
        out = json.loads(p.stdout)
        self.assertEqual(out["status"], expected)
        self.assertEqual(out["repo"], REPO)
        self.assertNotIn("private diagnostic", p.stderr)
        return out

    def test_no_match(self):
        self.find(item(1, "unrelated"))
        out = self.call("none", 0)
        self.assertIsNone(out["issue"])
        self.assertEqual(out["native_identity"], {"repo_id": 55, "writer_id": 19, "issue_id": None})

    def test_exact_open_readback_hashes_title_body_bytes(self):
        self.find(item(42))
        out = self.call("unique", 0)
        self.assertEqual(out["issue"], 42)
        self.assertEqual(out["issue_state"], "open")
        self.assertEqual(out["native_identity"], {"repo_id": 55, "writer_id": 19, "issue_id": 1042})
        self.assertEqual(out["payload_sha256"], hashlib.sha256((TITLE + "\0" + BODY).encode()).hexdigest())
        self.assertIn(f"repos/{REPO}/issues/42", (self.root / "calls").read_text())

    def test_closed_readback_is_not_none(self):
        self.find(item(42, state="closed"))
        self.assertEqual(self.call("unique", 0)["issue_state"], "closed")

    def test_second_page_match(self):
        self.page(1, [item(n, "unrelated") for n in range(1, 101)])
        self.page(2, [item(101)])
        self.responses[f"repos/{REPO}/issues/101"] = item(101)
        self.assertEqual(self.call("unique", 0)["issue"], 101)

    def test_second_page_failure_cannot_claim_none_or_unique(self):
        self.page(1, [item(1)] + [item(n, "unrelated") for n in range(2, 101)])
        self.responses[f"repos/{REPO}/issues/1"] = item(1)
        self.call()

    def test_duplicate_matching_markers(self):
        self.find(item(1), item(2))
        self.call("ambiguous", 3)

    def test_duplicate_even_if_closed(self):
        self.find(item(1), item(2, state="closed"))
        self.call("ambiguous", 3)

    def test_untrusted_author(self):
        self.find(item(42, actor=99))
        self.call()

    def test_wrong_actor_or_repository_id(self):
        self.call(**{"writer-id": "20"})
        self.call(**{"repo-id": "56"})

    def test_redirected_repository(self):
        self.responses["repos/" + REPO]["full_name"] = "other/repo"
        self.call()

    def test_readback_changes(self):
        self.find(item(42))
        self.responses[f"repos/{REPO}/issues/42"] = item(42, body="removed")
        self.call()

    def test_readback_replaced_issue(self):
        self.find(item(42))
        self.responses[f"repos/{REPO}/issues/42"]["id"] = 444
        # Separate object in list (avoid mutating shared fixture).
        self.page(1, [item(42)])
        self.call()

    def test_wrong_issue_url(self):
        row = item(42)
        row["html_url"] = "https://github.com/other/repo/issues/42"
        self.find(row)
        self.call()

    def test_unrelated_row_from_wrong_repo_blocks_absence(self):
        row = item(42, "unrelated")
        row["repository_url"] = "https://api.github.com/repos/other/repo"
        self.find(row)
        self.call()

    def test_nonmatching_pr_is_not_an_issue(self):
        row = item(42, "unrelated")
        row["pull_request"] = {"url": BASE + "/pulls/42"}
        row["html_url"] = WEB + "/pull/42"
        self.find(row)
        self.call("none", 0)

    def test_marker_not_standalone_or_repeated(self):
        for body in ("quoted " + MARKER, MARKER + "\n" + MARKER):
            self.find(item(42, body))
            self.call()

    def test_real_lookup_plus_durable_journal_lost_response(self):
        journal = SCRIPT.with_name("online-intake-journal.py")
        path = self.root / "journal"
        path.mkdir(mode=0o700)
        argv = [sys.executable, "-I", str(journal)]
        init = subprocess.run(argv + ["init", "--journal-dir", str(path)],
                              capture_output=True, text=True, check=True)
        ident = json.loads(init.stdout)["journal_id"]
        digest = hashlib.sha256((TITLE + "\0" + BODY).encode()).hexdigest()
        payload = {"schema_version": 1, "repo": REPO, "request_id": REQ,
                   "payload_sha256": digest,
                   "approval": {"status": "approved", "repo": REPO, "request_id": REQ,
                                "payload_sha256": digest}}

        def claim(observation, expected_code, status):
            result = subprocess.run(argv + ["claim", "--journal-dir", str(path), "--journal-id", ident],
                                    input=json.dumps(dict(payload, lookup=observation)), text=True,
                                    capture_output=True, timeout=20)
            self.assertEqual(result.returncode, expected_code, result.stdout)
            out = json.loads(result.stdout)
            self.assertEqual(out["status"], status)
            self.assertFalse(out["create_authorized"])
            return out

        self.assertTrue(claim(self.call("none", 0), 0, "reserved-once")["dispatch_reserved"])
        # The fixed writer has dispatched once. The server accepted, but a
        # delayed list still returns no issue. New processes cannot replay.
        for _ in range(2):
            self.assertFalse(claim(self.call("none", 0), 3, "await-readback")["dispatch_reserved"])
        self.find(item(42))
        self.assertEqual(claim(self.call("unique", 0), 0, "resume-existing")["issue"], 42)
        # The same visible number, trusted actor and original bytes are not
        # sufficient if the numeric issue identity has changed.
        replacement = item(42)
        replacement["id"] = 9999
        self.find(replacement)
        self.assertFalse(claim(self.call("unique", 0), 3, "blocked")["dispatch_reserved"])
        self.find(item(42))
        self.assertEqual(claim(self.call("unique", 0), 0, "resume-existing")["issue"], 42)
        # Same issue number and marker, but digest now differs: do not
        # reconstruct a historical original receipt from current mutable prose.
        self.find(item(42, BODY + "Changed status."))
        self.assertFalse(claim(self.call("unique", 0), 3, "blocked")["dispatch_reserved"])

    def test_nonmatching_pr_never_resume(self):
        row = item(42)
        row["pull_request"] = {"url": BASE + "/pulls/42"}
        row["html_url"] = WEB + "/pull/42"
        self.find(row)
        self.call()

    def test_unparseable_page_and_repeat_page(self):
        self.page(1, {"bad": "page"})
        self.call()
        rows = [item(n, "unrelated") for n in range(1, 101)]
        self.page(1, rows)
        self.page(2, rows)
        self.call()


if __name__ == "__main__":
    unittest.main()
