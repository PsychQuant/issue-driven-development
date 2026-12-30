#!/usr/bin/env python3
"""Offline planning / handoff contract for portable online IDD (#988).

This is not a runner, credential broker, or publication/verification gate.
A host supplies observations from its actual tools. The result is a plan,
never authorization to write or proof that a test/reviewer ran. The canonical
IDD gates still decide at the exact external-write and verification boundaries.
"""
import argparse
import json
import re
import sys

VERSION = 1
CAPABILITIES = (
    "repo_read", "repo_write", "isolated_checkout", "test_runner", "dispatch",
    "independent_review", "cross_model_review", "spec_tool", "egress_gate",
    "publish_gate", "durable_state", "human_present", "chain_executor",
)
STATES = ("available", "unavailable", "unknown")
REQUIRED = ("repo_read", "repo_write", "isolated_checkout", "test_runner",
            "egress_gate", "publish_gate", "durable_state")
PLAN = ("schema_version", "runtime", "mode", "interaction", "spec_required", "capabilities")
SCOPES = ("chain", "node")
CHAIN_LIMIT = 10
RECEIPT = ("schema_version", "repo", "issue", "pr", "workflow_revision", "base", "head",
           "mode", "interaction", "scope", "members", "review", "test_status", "evidence")
CURRENT = ("repo", "issue", "pr", "workflow_revision", "base", "head",
           "state", "draft", "issue_state", "same_issue", "scope", "members", "member_states")
SHA = re.compile(r"[0-9a-f]{40}")
SHA256 = re.compile(r"[0-9a-f]{64}")
REPO = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")
EVIDENCE = re.compile(r"[A-Za-z0-9_.:-]{1,128}")
MAX_INPUT = 64 * 1024


def object_fields(value, names):
    if not isinstance(value, dict) or set(value) != set(names):
        raise ValueError("missing or unexpected object fields")


def unique_object(items):
    result = {}
    for name, value in items:
        if name in result:
            raise ValueError("duplicate JSON key")
        result[name] = value
    return result


def one_of(value, allowed):
    if not isinstance(value, str) or value not in allowed:
        raise ValueError("unexpected enum value")
    return value


def boolean(value):
    if type(value) is not bool:
        raise ValueError("expected boolean")
    return value


def positive_int(value):
    if type(value) is not int or value <= 0:
        raise ValueError("expected positive integer")
    return value


def version(value):
    if type(value) is not int or value != VERSION:
        raise ValueError("unsupported schema_version")


def plan(data):
    object_fields(data, PLAN + ("scope",) if isinstance(data, dict) and "scope" in data else PLAN)
    scope = one_of(data.get("scope", "chain"), SCOPES)
    version(data["schema_version"])
    runtime = one_of(data["runtime"], ("claude", "codex", "dot"))
    requested = one_of(data["mode"], ("auto", "single", "multi"))
    interaction = one_of(data["interaction"], ("attended", "unattended"))
    spec_required = boolean(data["spec_required"])
    caps = data["capabilities"]
    if not isinstance(caps, dict) or set(caps) - set(CAPABILITIES):
        raise ValueError("unknown capability")
    # Missing is unknown, not unavailable and never available. The host must
    # obtain observations from its actual adapter, not from issue prose.
    caps = {key: one_of(caps.get(key, "unknown"), STATES) for key in CAPABILITIES}
    mode = ("multi" if caps["dispatch"] == "available" else "single") if requested == "auto" else requested
    needed = list(REQUIRED)
    if scope == "chain":
        needed.append("chain_executor")
    if spec_required:
        needed.append("spec_tool")
    if mode == "multi":
        needed.append("dispatch")
    if interaction == "attended":
        needed.append("human_present")
    blockers = [key for key in needed if caps[key] != "available"]
    status = ("blocked" if "repo_read" in blockers else "diagnosis-only") if blockers else "ready"
    if mode == "single" or caps["independent_review"] != "available":
        review = "pending-independent"
    elif caps["cross_model_review"] != "available":
        review = "pending-cross-model"
    else:
        review = "pending-canonical"
    # Output deliberately offers no write authorization, regardless of status.
    # 'ready' permits entering the canonical workflow; not skipping a gate.
    return {
        "schema_version": VERSION, "runtime": runtime, "environment": "online",
        "requested_mode": requested, "mode": mode, "interaction": interaction,
        "scope": scope, "max_issues": CHAIN_LIMIT if scope == "chain" else 1,
        "capabilities": caps, "spec_required": spec_required,
        "path": "pr", "merge": False, "close": False,
        "dispatch": mode == "multi" and caps["dispatch"] == "available",
        "status": status, "blockers": blockers, "review": review,
        "publish_candidate": False, "verified": False,
    }, 3 if blockers else 0


def repo_name(repo):
    if not isinstance(repo, str) or not REPO.fullmatch(repo) or any(
        part in (".", "..") for part in repo.split("/")
    ):
        raise ValueError("expected canonical owner/repo")
    return repo


def digest(value):
    if not isinstance(value, str) or not SHA256.fullmatch(value):
        raise ValueError("expected lowercase SHA-256")
    return value


def identity(data):
    repo_name(data["repo"])
    for key in ("issue", "pr"):
        positive_int(data[key])
    for key in ("workflow_revision", "base", "head"):
        if not isinstance(data[key], str) or not SHA.fullmatch(data[key]):
            raise ValueError("expected full lowercase Git SHA")


def chain_members(scope, members):
    one_of(scope, SCOPES)
    if not isinstance(members, list) or not 1 <= len(members) <= (CHAIN_LIMIT if scope == "chain" else 1):
        raise ValueError("invalid scope membership")
    for member in members:
        positive_int(member)
    if len(set(members)) != len(members):
        raise ValueError("duplicate member")
    return members


def handoff(data):
    object_fields(data, ("receipt", "current"))
    receipt, current = data["receipt"], data["current"]
    object_fields(receipt, RECEIPT)
    object_fields(current, CURRENT)
    version(receipt["schema_version"])
    identity(receipt)
    identity(current)
    members = chain_members(receipt["scope"], receipt["members"])
    observed = chain_members(current["scope"], current["members"])
    if members[0] != receipt["issue"]:
        raise ValueError("root must be first member")
    states = current["member_states"]
    object_fields(states, [str(n) for n in observed])
    for state_value in states.values():
        one_of(state_value, ("open", "closed", "unknown"))
    one_of(receipt["mode"], ("single", "multi"))
    one_of(receipt["interaction"], ("attended", "unattended"))
    one_of(receipt["review"], ("pending-independent", "pending-cross-model", "pending-canonical"))
    one_of(receipt["test_status"], ("passed", "failed", "not-run", "unknown"))
    if not isinstance(receipt["evidence"], str) or not EVIDENCE.fullmatch(receipt["evidence"]):
        raise ValueError("expected opaque evidence identifier")
    state = one_of(current["state"], ("open", "closed", "merged"))
    issue_state = one_of(current["issue_state"], ("open", "closed"))
    draft = boolean(current["draft"])
    same_issue = boolean(current["same_issue"])
    reasons = [key for key in ("repo", "issue", "pr", "workflow_revision", "base", "head", "scope", "members")
               if receipt[key] != current[key]]
    if any(state_value != "open" for state_value in states.values()):
        reasons.append("member_states")
    if state != "open":
        reasons.append("pr_state")
    if issue_state != "open":
        reasons.append("issue_state")
    if not draft:
        reasons.append("not_draft")
    if not same_issue:
        reasons.append("issue_reference")
    outcome = "blocked" if reasons else ("resume-review" if receipt["test_status"] == "passed" else "resume-tests")
    # A matching receipt is a routing hint. A worker still re-reads the
    # linked evidence, refs and lease before acting; never trusts its verdict.
    return {
        "schema_version": VERSION, "status": outcome, "blockers": reasons,
        "new_pr": False, "merge": False, "close": False, "verified": False,
    }, 3 if reasons else 0


def intake(data):
    """Route an explicitly requested new issue after approval and lookup.

    The host must persist the opaque request ID before dispatch, read approval
    from the actual person, and perform an authoritative lookup (open AND
    closed), including when a previous create response was lost. This helper
    is only a routing check and performs no write or grant of permission.
    """
    object_fields(data, ("schema_version", "repo", "request_id", "payload_sha256",
                         "approval", "lookup"))
    version(data["schema_version"])
    repo = repo_name(data["repo"])
    key = digest(data["request_id"])
    payload = digest(data["payload_sha256"])
    approval, lookup = data["approval"], data["lookup"]
    object_fields(approval, ("status", "repo", "request_id", "payload_sha256"))
    lookup_fields = ("status", "repo", "request_id", "issue", "issue_state", "payload_sha256")
    native = isinstance(lookup, dict) and "native_identity" in lookup
    object_fields(lookup, lookup_fields + ("native_identity",) if native else lookup_fields)
    if native:
        # Native adapter observations are not approval. Preserve their immutable
        # numeric identities through the journal instead of discarding them
        # after checking the mutable owner/repo and issue number.
        observed = lookup["native_identity"]
        object_fields(observed, ("repo_id", "writer_id", "issue_id"))
        for name in ("repo_id", "writer_id"):
            positive_int(observed[name])
        if lookup["status"] == "unique":
            positive_int(observed["issue_id"])
        elif lookup["status"] != "none" or observed["issue_id"] is not None:
            raise ValueError("invalid native lookup identity")
    approved = one_of(approval["status"], ("approved", "missing", "denied"))
    found = one_of(lookup["status"], ("none", "unique", "ambiguous", "unknown"))
    repo_name(approval["repo"])
    repo_name(lookup["repo"])
    digest(approval["request_id"])
    digest(approval["payload_sha256"])
    digest(lookup["request_id"])
    if found == "unique":
        positive_int(lookup["issue"])
        one_of(lookup["issue_state"], ("open", "closed"))
        digest(lookup["payload_sha256"])
    elif lookup["issue"] is not None or lookup["issue_state"] is not None or lookup["payload_sha256"] is not None:
        raise ValueError("non-unique lookup cannot identify one issue")
    reasons = []
    if approved != "approved" or (approval["repo"], approval["request_id"], approval["payload_sha256"]) != (repo, key, payload):
        reasons.append("approval")
    if (lookup["repo"], lookup["request_id"]) != (repo, key):
        reasons.append("lookup_identity")
    if found in ("unknown", "ambiguous"):
        reasons.append("lookup_" + found)
    if found == "unique":
        if lookup["issue_state"] != "open":
            reasons.append("existing_issue_closed")
        if lookup["payload_sha256"] != payload:
            reasons.append("existing_issue_payload")
    status = "blocked" if reasons else "resume-existing" if found == "unique" else "create-candidate"
    return {
        "schema_version": VERSION, "status": status, "blockers": reasons,
        "issue": lookup["issue"] if status == "resume-existing" else None,
        "create_authorized": False, "verified": False,
    }, 3 if reasons else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("plan", "handoff", "intake"))
    args = parser.parse_args()
    try:
        raw = sys.stdin.buffer.read(MAX_INPUT + 1)
        if len(raw) > MAX_INPUT:
            raise ValueError("input exceeds limit")
        data = json.loads(raw.decode("utf-8"), object_pairs_hook=unique_object)
        result, code = {"plan": plan, "handoff": handoff, "intake": intake}[args.command](data)
    except (ValueError, UnicodeError, RecursionError):
        # Do not reflect user-controlled input, contents or credential strings.
        print("online-runtime: invalid contract input", file=sys.stderr)
        return 2
    print(json.dumps(result, ensure_ascii=True, sort_keys=True))
    return code


if __name__ == "__main__":
    sys.exit(main())
