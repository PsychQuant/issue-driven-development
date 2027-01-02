#!/usr/bin/env python3
"""Fixed-host root selection through the canonical native intake/admission.

The trusted, already-authorized host selects the source, repository, writer,
scope, pinned workflow revision and durable authority. Patrol eligibility and
the person's exact approval still belong to that host. This entry point does
not discover a backlog, evaluate a plan, execute checkout, or dispatch work.
No Workboard authority, merge, close, model call or publication is emulated.
"""
import argparse
from importlib import import_module
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
admission = import_module("online-execution-native")
execution = admission.execution
contract = admission.contract
intake = admission.native


def check_ledger(args):
    # Do not start an issue POST for a coordinator with missing/replaced
    # execution authority. The actual admission rechecks the same identity.
    path, fd = execution.journal.private_directory(args.journal_dir)
    try:
        db = execution.journal.connection(path, fd, execution.DB)
        try:
            if (db.execute("PRAGMA user_version").fetchone() != (execution.DB_SCHEMA,)
                    or db.execute("SELECT journal_id FROM metadata WHERE id=1").fetchone()
                    != (args.journal_id,)):
                raise ValueError("execution authority unavailable")
        finally:
            db.close()
    finally:
        os.close(fd)


def select(args, packet):
    repo = contract.repo_name(args.repo)
    rid, writer = execution.number(args.repo_id), execution.number(args.writer_id)
    contract.digest(args.journal_id)
    contract.one_of(args.source, ("intake", "named", "patrol"))
    contract.one_of(args.scope, contract.SCOPES)
    execution.sha(args.workflow_revision)
    if args.authority != "fixed-local":
        raise ValueError("use existing Workboard authority")
    check_ledger(args)
    binding = None
    if args.source == "intake":
        # Consume the actual canonical observed and durably bound response,
        # never a caller-reconstructed resume-existing packet.
        if not all((args.intake_journal_dir, args.intake_journal_id, args.scrub_attested)):
            raise ValueError("missing fixed intake configuration")
        native_args = argparse.Namespace(repo=repo, repo_id=rid, writer_id=writer,
            journal_dir=args.intake_journal_dir, journal_id=args.intake_journal_id,
            scrub_attested=args.scrub_attested, shown=args.shown)
        observed, rc = intake.dispatch(native_args, packet)
        if rc or observed["status"] != "resume-existing" or observed["dispatch_reserved"] is not False:
            return execution.response(reason="intake_not_reconciled"), 3
        identity = observed["native_identity"]
        if (execution.number(identity["repo_id"]) != rid
                or execution.number(identity["writer_id"]) != writer):
            raise ValueError("intake identity changed")
        number, issue_id = execution.number(observed["issue"]), execution.number(identity["issue_id"])
        binding = contract.digest(packet["request_id"]), contract.digest(packet["payload_sha256"])
    else:
        if any((args.intake_journal_dir, args.intake_journal_id, args.scrub_attested, args.shown)):
            raise ValueError("intake configuration on existing selection")
        contract.object_fields(packet, ("schema_version", "issue"))
        contract.version(packet["schema_version"])
        number = execution.number(packet["issue"])
        admission.readback.identity(repo, rid, writer)
        row = admission.readback.read(f"repos/{repo}/issues/{number}")
        admission.readback.lookup.validate_row(row, repo)
        if "pull_request" in row or row["number"] != number or row["state"] != "open":
            raise ValueError("selected issue is not open")
        issue_id = execution.number(row["id"])
    root = {"repo": repo, "repo_id": rid, "issue": number, "issue_id": issue_id}
    result, rc = admission.run(args, {"schema_version": 1, "root": root, "source": args.source,
        "scope": args.scope, "workflow_revision": args.workflow_revision}, intake_binding=binding)
    if rc == 0 and result["status"] == "reserved-once" and result["execution_reserved"] is True:
        # The host has a root reservation, not authority to execute. No
        # release token from any other result may reach the next stage.
        return dict(result, root=root), 0
    return execution.response(result["status"], "root_admission_not_released"), 3


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("authority", "source", "repo", "journal-dir", "journal-id", "scope", "workflow-revision"):
        parser.add_argument("--" + name, required=True)
    parser.add_argument("--repo-id", required=True, type=int)
    parser.add_argument("--writer-id", required=True, type=int)
    parser.add_argument("--intake-journal-dir")
    parser.add_argument("--intake-journal-id")
    parser.add_argument("--scrub-attested", choices=("enforce", "warn", "light"))
    parser.add_argument("--shown")
    args = parser.parse_args()
    try:
        raw = sys.stdin.buffer.read(contract.MAX_INPUT + 1)
        if len(raw) > contract.MAX_INPUT:
            raise ValueError("input too large")
        packet = json.loads(raw.decode("utf-8"), object_pairs_hook=contract.unique_object)
        result, rc = select(args, packet)
    except (OSError, ValueError, TypeError, KeyError, AttributeError, UnicodeError,
            RecursionError, OverflowError, sqlite3.Error, admission.readback.gh_rest.GhError,
            subprocess.TimeoutExpired):
        result, rc = execution.response(reason="native_schedule_unavailable_or_conflicting"), 3
    print(json.dumps(result, sort_keys=True))
    return rc


if __name__ == "__main__":
    sys.exit(main())
