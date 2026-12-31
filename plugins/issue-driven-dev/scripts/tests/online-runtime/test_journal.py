"""Durable intake reservation with a fake host; never sends a real GitHub write."""
from concurrent.futures import ThreadPoolExecutor
import json
import os
import sqlite3
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "online-intake-journal.py"
REQ = "a" * 64
PAYLOAD = "b" * 64


def packet(repo="owner/repo", payload=PAYLOAD, lookup="none", issue=None):
    return {"schema_version": 1, "repo": repo, "request_id": REQ, "payload_sha256": payload,
            "approval": {"status": "approved", "repo": repo, "request_id": REQ, "payload_sha256": payload},
            "lookup": {"status": lookup, "repo": repo, "request_id": REQ, "issue": issue,
                       "issue_state": "open" if issue else None,
                       "payload_sha256": payload if issue else None}}


class Journal(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.directory = Path(self.tmp.name) / "private"
        self.directory.mkdir(mode=0o700)
        code, result = self.call("init")
        self.assertEqual(code, 0, result)
        self.journal_id = result["journal_id"]

    def call(self, command, data=None, *, directory=None, journal_id=None):
        argv = [sys.executable, "-I", str(SCRIPT), command, "--journal-dir", str(directory or self.directory)]
        if command in ("claim", "record-positive"):
            argv += ["--journal-id", journal_id or self.journal_id]
        p = subprocess.run(argv, input="" if data is None else json.dumps(data), text=True,
                           capture_output=True, timeout=20)
        self.assertTrue(p.stdout, p.stderr)
        r = json.loads(p.stdout)
        self.assertFalse(r["create_authorized"])
        return p.returncode, r

    def claim(self, data, expected_code=0, status=None):
        code, result = self.call("claim", data)
        self.assertEqual(code, expected_code, result)
        if status:
            self.assertEqual(result["status"], status)
        return result

    def test_two_processes_one_reservation(self):
        barrier = threading.Barrier(2)
        # Two workers see the same empty lookup. Only the committed winner
        # can enter the real gate; a mock dispatch records that one attempt.
        fake_server = Path(self.tmp.name) / "posted"
        def fake_dispatch(out):
            if out["dispatch_reserved"]:
                # Server accepts the operation but its response is lost.
                with fake_server.open("a") as f:
                    f.write("POST 42\n")
        def worker(_):
            barrier.wait(timeout=5)
            code, out = self.call("claim", packet())
            fake_dispatch(out)
            return code, out
        with ThreadPoolExecutor(2) as pool:
            results = list(pool.map(worker, range(2)))
        self.assertCountEqual([0, 3], [code for code, _ in results])
        self.assertEqual(sum(out["dispatch_reserved"] for _, out in results), 1)
        self.assertCountEqual(["reserved-once", "await-readback"], [out["status"] for _, out in results])
        for _ in range(2):
            fake_dispatch(self.claim(packet(), 3, "await-readback"))
        out = self.claim(packet(lookup="unique", issue=42), status="resume-existing")
        fake_dispatch(out)
        self.assertEqual(out["issue"], 42)
        self.assertEqual(fake_server.read_text().splitlines(), ["POST 42"])

    def test_lost_response_empty_lookup_restart_cannot_replay(self):
        self.assertTrue(self.claim(packet(), status="reserved-once")["dispatch_reserved"])
        for _ in range(2):  # independent processes, never reusing in-memory state
            self.assertFalse(self.claim(packet(), 3, "await-readback")["dispatch_reserved"])
        found = packet(lookup="unique", issue=42)
        self.assertEqual(self.claim(found, status="resume-existing")["issue"], 42)
        self.assertEqual(self.claim(found, status="resume-existing")["issue"], 42)
        self.assertFalse(self.claim(packet(), 3)["dispatch_reserved"])
        self.assertFalse(self.claim(packet(lookup="unique", issue=43), 3)["dispatch_reserved"])

    def test_binding_before_creation_is_resume_not_dispatch(self):
        out = self.claim(packet(lookup="unique", issue=42), status="resume-existing")
        self.assertEqual(out["issue"], 42)
        self.assertFalse(out["dispatch_reserved"])
        self.assertFalse(self.claim(packet(), 3)["dispatch_reserved"])

    def test_payload_or_repo_change_does_not_create_again(self):
        self.claim(packet(), status="reserved-once")
        for p in (packet(payload="c"*64), packet(repo="other/repo"), packet(repo="OWNER/REPO")):
            self.assertFalse(self.claim(p, 3)["dispatch_reserved"])

    def test_invalid_or_unapproved_observations_do_not_reserve(self):
        for p in (packet(lookup="ambiguous"), packet(lookup="unknown"), packet(lookup="unique", issue=42)):
            if p["lookup"]["issue"]:
                p["lookup"]["issue_state"] = "closed"
            self.assertFalse(self.claim(p, 3)["dispatch_reserved"])
        p = packet()
        p["approval"]["status"] = "denied"
        self.assertFalse(self.claim(p, 3)["dispatch_reserved"])
        self.assertTrue(self.claim(packet())["dispatch_reserved"])

    def native(self, *, issue=None, repo_id=55, writer_id=19, issue_id=None):
        data = packet(lookup="unique" if issue is not None else "none", issue=issue)
        data["lookup"]["native_identity"] = {
            "repo_id": repo_id, "writer_id": writer_id, "issue_id": issue_id,
        }
        return data

    def test_native_reservation_pins_repo_and_writer_before_binding(self):
        self.assertTrue(self.claim(self.native(), status="reserved-once")["dispatch_reserved"])
        for wrong in (self.native(issue=42, issue_id=1042, repo_id=56),
                      self.native(issue=42, issue_id=1042, writer_id=20),
                      packet(lookup="unique", issue=42)):
            self.assertFalse(self.claim(wrong, 3, "blocked")["dispatch_reserved"])
        out = self.claim(self.native(issue=42, issue_id=1042), status="resume-existing")
        self.assertEqual(out["issue"], 42)

    def test_native_bound_issue_id_cannot_be_replaced_or_downgraded(self):
        good = self.native(issue=42, issue_id=1042)
        self.assertEqual(self.claim(good, status="resume-existing")["issue"], 42)
        for wrong in (self.native(issue=42, issue_id=1043),
                      self.native(issue=42, issue_id=1042, repo_id=56),
                      self.native(issue=42, issue_id=1042, writer_id=20),
                      packet(lookup="unique", issue=42)):
            self.assertFalse(self.claim(wrong, 3, "blocked")["dispatch_reserved"])
        self.assertEqual(self.claim(good, status="resume-existing")["issue"], 42)

    def test_native_identity_invalid_or_cannot_upgrade_legacy_row(self):
        for wrong in (self.native(repo_id=True), self.native(writer_id=0),
                      self.native(issue_id=1042), self.native(issue=42)):
            self.assertFalse(self.claim(wrong, 3, "blocked")["dispatch_reserved"])
        self.assertTrue(self.claim(packet(), status="reserved-once")["dispatch_reserved"])
        self.assertFalse(self.claim(self.native(issue=42, issue_id=1042), 3, "blocked")["dispatch_reserved"])

    def positive(self, number=42, issue_id=1042, writer_id=19):
        data = self.native()
        del data["lookup"]
        data["receipt"] = {"schema_version": 1, "status": "created", "repo": "owner/repo",
                           "request_id": REQ, "payload_sha256": PAYLOAD,
                           "issue": number, "issue_state": "open",
                           "native_identity": {"repo_id": 55, "writer_id": writer_id, "issue_id": issue_id},
                           "url": f"https://github.com/owner/repo/issues/{number}"}
        return data

    def test_positive_receipt_requires_reservation_and_does_not_resume(self):
        code, out = self.call("record-positive", self.positive())
        self.assertEqual(code, 3)
        self.assertFalse(out["dispatch_reserved"])
        self.assertTrue(self.claim(self.native(), status="reserved-once")["dispatch_reserved"])
        code, out = self.call("record-positive", self.positive(writer_id=20))
        self.assertEqual(code, 3)
        code, out = self.call("record-positive", self.positive())
        self.assertEqual(code, 0, out)
        self.assertEqual(out["status"], "receipt-recorded")
        self.assertFalse(out["dispatch_reserved"])
        self.assertFalse(out["verified"])
        self.assertEqual(out["issue"], 42)
        self.assertFalse(self.claim(self.native(), 3)["dispatch_reserved"])
        self.assertFalse(self.claim(self.native(issue=43, issue_id=1043), 3)["dispatch_reserved"])
        self.assertEqual(self.call("record-positive", self.positive(42, 1043))[0], 3)
        self.assertEqual(self.call("record-positive", self.positive())[1]["status"], "receipt-recorded")
        self.assertEqual(self.claim(self.native(issue=42, issue_id=1042), status="resume-existing")["issue"], 42)

    def test_positive_receipt_preserves_original_digest_if_body_changed(self):
        self.claim(self.native(), status="reserved-once")
        data = self.positive()
        for key, value in (("url", "https://evil.example/owner/repo/issues/42"),
                           ("status", "unique"), ("payload_sha256", "c"*64)):
            changed = dict(data, receipt=dict(data["receipt"], **{key: value}))
            self.assertEqual(self.call("record-positive", changed)[0], 3)
        self.assertEqual(self.call("record-positive", data)[0], 0)
        modified = self.native(issue=42, issue_id=1042)
        modified["lookup"]["payload_sha256"] = "c"*64
        self.assertEqual(self.claim(modified, 3)["blockers"], ["existing_issue_payload"])
        with sqlite3.connect(self.directory / "intake.sqlite3") as db:
            self.assertEqual(db.execute("SELECT payload, issue, issue_id FROM requests").fetchone(), (PAYLOAD, 42, 1042))
        self.assertFalse(self.claim(self.native(), 3)["dispatch_reserved"])

    def test_old_schema_cannot_treat_missing_native_receipt_as_authority(self):
        self.assertTrue(self.claim(packet(), status="reserved-once")["dispatch_reserved"])
        with sqlite3.connect(self.directory / "intake.sqlite3") as db:
            db.execute("PRAGMA user_version=1")
        self.assertFalse(self.claim(self.native(issue=42, issue_id=1042), 3, "blocked")["dispatch_reserved"])
        self.assertFalse(self.claim(packet(lookup="unique", issue=42), 3, "blocked")["dispatch_reserved"])

    def test_missing_database_cannot_be_reinitialized_by_claim(self):
        self.claim(packet())
        db = self.directory / "intake.sqlite3"
        db.unlink()
        code, r = self.call("claim", packet())
        self.assertNotEqual(code, 0, r)
        self.assertFalse(r["dispatch_reserved"])
        self.assertFalse(db.exists())
        code, new = self.call("init")
        self.assertEqual(code, 0)
        self.assertNotEqual(new["journal_id"], self.journal_id)
        code, r = self.call("claim", packet())
        self.assertNotEqual(code, 0)
        self.assertFalse(r["dispatch_reserved"])

    def test_init_never_overwrites_existing_journal(self):
        self.claim(packet())
        code, r = self.call("init")
        self.assertNotEqual(code, 0, r)
        self.assertFalse(self.claim(packet(), 3)["dispatch_reserved"])

    def test_unsafe_directory_and_symlink_are_refused(self):
        self.directory.chmod(0o755)
        code, r = self.call("claim", packet())
        self.assertNotEqual(code, 0)
        self.assertFalse(r["dispatch_reserved"])
        self.directory.chmod(0o700)
        db = self.directory / "intake.sqlite3"
        db.unlink()
        victim = Path(self.tmp.name) / "victim"
        victim.write_bytes(b"unchanged")
        db.symlink_to(victim)
        code, r = self.call("claim", packet())
        self.assertNotEqual(code, 0)
        self.assertFalse(r["dispatch_reserved"])
        self.assertEqual(victim.read_bytes(), b"unchanged")

    def test_inconsistent_bound_row_is_not_a_successful_resume(self):
        self.claim(packet(lookup="unique", issue=42), status="resume-existing")
        # Simulate a damaged local journal; do not trust a malformed row just
        # because the current lookup is empty. This is isolated fixture data.
        with sqlite3.connect(self.directory / "intake.sqlite3") as db:
            db.execute("PRAGMA ignore_check_constraints=ON")
            db.execute("UPDATE requests SET issue = NULL WHERE request_id = ?", (REQ,))
        code, r = self.call("claim", packet())
        self.assertEqual(code, 3)
        self.assertFalse(r["dispatch_reserved"])
        self.assertNotEqual(r["status"], "resume-existing")

    def test_malformed_existing_file_is_not_replaced(self):
        db = self.directory / "intake.sqlite3"
        db.write_bytes(b"not a database")
        code, r = self.call("claim", packet())
        self.assertNotEqual(code, 0)
        self.assertFalse(r["dispatch_reserved"])
        self.assertEqual(db.read_bytes(), b"not a database")


if __name__ == "__main__":
    unittest.main(verbosity=2)
