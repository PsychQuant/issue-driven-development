#!/usr/bin/env python3
"""Read-only GitHub.com user-authenticated intake lookup, not a write gate.

Use the approved fixed writer's repository and numeric identity. Enumerate
all states through REST (not indexed search); re-read an exact candidate.
The original approved digest is compared by intake/journal, never inferred
from an opaque marker. Changed bodies need separately trusted original
creation evidence; this adapter deliberately cannot recover those yet.
"""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import sys

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "lib"))
import gh_rest

SPEC = importlib.util.spec_from_file_location("online_runtime", ROOT / "online-runtime.py")
contract = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(contract)
HOST = "github.com"
PAGE_SIZE = 100
PAGE_LIMIT = 100  # a repo exceeding this bound has unknown lookup, not none


def outcome(repo, key, status, row=None):
    return {"status": status, "repo": repo, "request_id": key,
            "issue": row["number"] if row is not None else None,
            "issue_state": row["state"] if row is not None else None,
            "payload_sha256": hashlib.sha256(
                row["title"].encode("utf-8") + b"\0" + row["body"].encode("utf-8")
            ).hexdigest() if row is not None else None}


def identity(repo, repo_id, actor_id):
    actor = gh_rest.api("user", HOST)
    details = gh_rest.api(f"repos/{repo}", HOST)
    if not isinstance(actor, dict) or not isinstance(details, dict):
        raise ValueError("unexpected identity response")
    if (type(actor.get("id")) is not int or actor["id"] != actor_id
            or type(details.get("id")) is not int or details["id"] != repo_id
            or not isinstance(details.get("full_name"), str)
            or details["full_name"].lower() != repo.lower()
            or not isinstance(details.get("html_url"), str)
            or details["html_url"].lower() != f"https://{HOST}/{repo}".lower()):
        raise ValueError("writer/repository identity changed")


def validate_row(row, repo):
    if not isinstance(row, dict):
        raise ValueError("invalid issue list row")
    for key in ("number", "id"):
        contract.positive_int(row.get(key))
    kind = "pull" if "pull_request" in row else "issues"
    if (not isinstance(row.get("repository_url"), str)
            or row["repository_url"].lower() != f"https://api.github.com/repos/{repo}".lower()
            or not isinstance(row.get("html_url"), str)
            or row["html_url"].lower() != f"https://github.com/{repo}/{kind}/{row['number']}".lower()):
        raise ValueError("invalid issue repository identity")
    body = row.get("body")
    if "body" not in row or (body is not None and not isinstance(body, str)):
        raise ValueError("issue body unavailable")


def candidate(row, repo, actor_id, marker):
    validate_row(row, repo)
    body = row["body"]
    if body is None or marker not in body:
        return False
    # A marker in quoted prose, a PR, two markers in one issue, or a marker
    # copied by a different account is an unresolved conflict, never absence.
    if (body.count(marker) != 1 or marker not in body.splitlines()
            or "pull_request" in row or not isinstance(row.get("user"), dict)
            or type(row["user"].get("id")) is not int or row["user"]["id"] != actor_id
            or row.get("state") not in ("open", "closed") or not isinstance(row.get("title"), str)
            or "\0" in row["title"] or "\0" in body):
        raise ValueError("untrusted marker")
    return True


def lookup(repo, req, repo_id, actor_id):
    identity(repo, repo_id, actor_id)
    marker = f"<!-- idd:online-intake={req} -->"
    matched = []
    numbers, ids = set(), set()
    # Use ascending creation order to avoid shifting pages on regular edits.
    # There is no atomic GitHub snapshot; a negative result is not permission
    # to replay a previously reserved POST. The durable journal still decides.
    for page in range(1, PAGE_LIMIT + 1):
        rows = gh_rest.api(f"repos/{repo}/issues?state=all&sort=created&direction=asc&per_page={PAGE_SIZE}&page={page}", HOST)
        if not isinstance(rows, list) or len(rows) > PAGE_SIZE:
            raise ValueError("invalid issue page")
        for row in rows:
            validate_row(row, repo)
            if row["number"] in numbers or row["id"] in ids:
                raise ValueError("unstable pagination")
            numbers.add(row["number"])
            ids.add(row["id"])
            if candidate(row, repo, actor_id, marker):
                matched.append(row)
        if len(rows) < PAGE_SIZE:
            break
    else:
        raise ValueError("incomplete issue scan")
    if len(matched) > 1:
        return outcome(repo, req, "ambiguous"), 3
    if not matched:
        identity(repo, repo_id, actor_id)
        result = outcome(repo, req, "none")
        result["native_identity"] = {"repo_id": repo_id, "writer_id": actor_id, "issue_id": None}
        return result, 0
    previous = matched[0]
    actual = gh_rest.api(f"repos/{repo}/issues/{previous['number']}", HOST)
    if not candidate(actual, repo, actor_id, marker) or any(
        previous[field] != actual[field] for field in ("number", "id", "title", "body", "state")
    ):
        raise ValueError("readback changed")
    identity(repo, repo_id, actor_id)
    result = outcome(repo, req, "unique", actual)
    result["native_identity"] = {"repo_id": repo_id, "writer_id": actor_id, "issue_id": actual["id"]}
    return result, 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True)
    parser.add_argument("--repo-id", required=True, type=int)
    parser.add_argument("--writer-id", required=True, type=int)
    parser.add_argument("--request-id", required=True)
    args = parser.parse_args()
    try:
        contract.repo_name(args.repo)
        contract.digest(args.request_id)
        contract.positive_int(args.repo_id)
        contract.positive_int(args.writer_id)
    except ValueError:
        print("online-intake-lookup: invalid identity", file=sys.stderr)
        return 2
    try:
        result, rc = lookup(args.repo, args.request_id, args.repo_id, args.writer_id)
    except (ValueError, OSError, UnicodeError, RecursionError, gh_rest.GhError):
        # Do not echo issue contents, response errors, paths or auth diagnostics.
        result, rc = outcome(args.repo, args.request_id, "unknown"), 3
    print(json.dumps(result, sort_keys=True))
    return rc


if __name__ == "__main__":
    sys.exit(main())
