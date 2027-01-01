#!/usr/bin/env python3
"""Single fixed GitHub.com writer: actual lookup, durable claim, gated create.

This native adapter is called only by a host that has already acquired the
actual person's exact request approval and completed canonical IDD privacy,
hold and issue-create preflight. Approval observations and attestations are
not trust anchors/permission grants. No Claude runtime impersonation, token
storage, cross-host claim, automatic retry or model request happens here.
"""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import signal
import sqlite3
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parent


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, ROOT / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


journal = load("online_intake_journal", "online-intake-journal.py")
contract = journal.contract


def empty_observation(repo, request, status="none"):
    return {"status": status, "repo": repo, "request_id": request,
            "issue": None, "issue_state": None, "payload_sha256": None}


def fixed_call(command, timeout=120, *, env=None):
    # Own the group so a watchdog expiry does not leave the fixed gh command
    # running after the caller has returned. A killed POST is still uncertain.
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          stdin=subprocess.DEVNULL, start_new_session=True, env=env) as process:
        try:
            stdout, _ = process.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.communicate()
            raise
        return process.returncode, stdout


def dispatch(args, data):
    contract.object_fields(data, ("schema_version", "repo", "request_id", "payload_sha256",
                                  "approval", "title", "body"))
    repo = contract.repo_name(args.repo)
    request = contract.digest(data["request_id"])
    digest = contract.digest(data["payload_sha256"])
    contract.digest(args.journal_id)
    if args.shown is not None:
        contract.digest(args.shown)
    for identity in (args.repo_id, args.writer_id):
        if not 0 < contract.positive_int(identity) <= 2**63 - 1:
            raise ValueError("invalid native identity")
    title, body = data["title"], data["body"]
    marker = f"<!-- idd:online-intake={request} -->"
    if (data["repo"] != repo or not isinstance(title, str) or not title
            or not isinstance(body, str) or "\0" in title or "\0" in body
            or marker not in body.splitlines() or body.count(marker) != 1
            or hashlib.sha256(title.encode("utf-8") + b"\0" + body.encode("utf-8")).hexdigest() != digest):
        raise ValueError("request bytes or identity mismatch")
    packet = {k: data[k] for k in ("schema_version", "repo", "request_id", "payload_sha256", "approval")}

    # Check the exact approval observation before making even a lookup. This
    # synthetic none is only a shape check, never a journal claim or a write.
    checked, code = contract.intake(dict(packet, lookup=empty_observation(repo, request)))
    if code:
        result = journal.blocked(None)
        result["blockers"] = checked["blockers"]
        return result, code

    path, fd = journal.private_directory(args.journal_dir)
    try:
        def read_and_claim(*, after_dispatch=False):
            observed = empty_observation(repo, request, "unknown")
            try:
                rc, stdout = fixed_call([sys.executable, "-I", str(ROOT / "online-intake-lookup.py"),
                                         "--repo", repo, "--repo-id", str(args.repo_id),
                                         "--writer-id", str(args.writer_id), "--request-id", request])
                candidate = json.loads(stdout.decode("utf-8"), object_pairs_hook=contract.unique_object)
                if rc == 0:
                    identity = candidate["native_identity"]
                    if (type(identity["repo_id"]) is int and identity["repo_id"] == args.repo_id
                            and type(identity["writer_id"]) is int and identity["writer_id"] == args.writer_id):
                        observed = candidate
                elif rc == 3 and candidate == empty_observation(repo, request, "ambiguous"):
                    observed = candidate
            except (ValueError, TypeError, KeyError, OSError, UnicodeError, RecursionError, subprocess.TimeoutExpired):
                pass
            result, rc = journal.claim(path, fd, args.journal_id, dict(packet, lookup=observed),
                                       require_existing=after_dispatch)
            if rc == 0 and result["status"] == "resume-existing":
                # This exact fresh readback was also bound in the durable
                # intake ledger. It identifies the root, not ownership of it.
                result["native_identity"] = observed["native_identity"]
            return result, rc

        def reconcile():
            result, rc = read_and_claim(after_dispatch=True)
            if result["dispatch_reserved"]:
                # A vanished reservation is not a new create opportunity.
                return journal.blocked("reservation_lost"), 3
            return result, rc

        first, code = read_and_claim()
        if code or not first["dispatch_reserved"]:
            return first, code
        # Only the one transaction winner enters this fixed gate. An unknown
        # or even a conclusively refused invocation remains reserved, not retryable.
        try:
            with tempfile.TemporaryDirectory(prefix="idd-intake-egress-") as directory:
                body_file = Path(directory) / "body"
                body_file.write_bytes(body.encode("utf-8"))
                body_file.chmod(0o600)
                pin = f"{args.repo_id}:{args.writer_id}:{request}:{digest}"
                command = ["bash", str(ROOT / "gh-egress.sh"), "create", "--repo", repo,
                           "--title=" + title, "--body-file", str(body_file),
                           "--intake-receipt=" + pin, "--scrub-attested", args.scrub_attested]
                if args.shown is not None:
                    command += ["--shown", args.shown]
                rc, stdout = fixed_call(command)
        except (OSError, subprocess.TimeoutExpired):
            return reconcile()
        if rc == 0:
            # Preserve the actual positive response, not a later mutable body.
            # A receipt by itself does not advance to the implementation step.
            try:
                receipt = json.loads(stdout.decode("utf-8"), object_pairs_hook=contract.unique_object)
                recorded, code = journal.record_positive(path, fd, args.journal_id, dict(packet, receipt=receipt))
            except (ValueError, UnicodeError, RecursionError):
                return journal.blocked("invalid_positive_receipt"), 3
            if code or recorded["status"] != "receipt-recorded":
                return journal.blocked("positive_receipt_not_recorded"), 3
        # Read all states and the exact issue again, even after a valid POST.
        # On lost/refused responses a fresh negative result still cannot replay.
        return reconcile()
    finally:
        os.close(fd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True)
    parser.add_argument("--repo-id", required=True, type=int)
    parser.add_argument("--writer-id", required=True, type=int)
    parser.add_argument("--journal-dir", required=True)
    parser.add_argument("--journal-id", required=True)
    parser.add_argument("--scrub-attested", choices=("enforce", "warn", "light"), required=True)
    parser.add_argument("--shown")
    args = parser.parse_args()
    try:
        raw = sys.stdin.buffer.read(contract.MAX_INPUT + 1)
        if len(raw) > contract.MAX_INPUT:
            raise ValueError("input too large")
        data = json.loads(raw.decode("utf-8"), object_pairs_hook=contract.unique_object)
        result, code = dispatch(args, data)
    except (OSError, ValueError, TypeError, KeyError, UnicodeError, RecursionError, OverflowError, sqlite3.Error):
        result, code = journal.blocked("native_intake_unavailable_or_invalid"), 3
    print(json.dumps(result, sort_keys=True))
    return code


if __name__ == "__main__":
    sys.exit(main())
