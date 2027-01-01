#!/usr/bin/env python3
"""Freeze the canonical chain PR handoff, not a review or merge authorization.

Only the already-published observed manifest is bound here. The trusted chain
coordinator is responsible for the completeness of its initial admissions.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

SHA = r"[0-9a-f]{40}"
NUM = r"[1-9][0-9]{0,8}"
SECTION = "## All admitted members (node status, not aggregate)"
HEADER = "| Issue | Root | Node phase | Latest matching commit in candidate range |"
ROW = re.compile(rf"\| #({NUM}) \| ({NUM}) \| (verified|failed|not-run|meeting|tracker) \| ({SHA}|none) \|")
RANGE = re.compile(rf"\*\*Review target \(unverified\)\*\*: ({SHA})\.\.({SHA})")
REPO = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique_keys(pairs):
    out = {}
    for key, value in pairs:
        require(key not in out, "duplicate JSON key")
        out[key] = value
    return out


def decode(raw):
    return json.loads(raw, object_pairs_hook=unique_keys)


def run(args):
    result = subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True, timeout=120)
    require(result.returncode == 0, f"{args[0]} observation failed")
    return result.stdout.decode("utf-8", errors="strict")


def digest_bytes(raw):
    return hashlib.sha256(raw).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")


def positive_id(value):
    return type(value) is int and value > 0


def member_sources(repo, rows, payloads):
    """Bind actual REST observations, not issue IDs supplied by a reviewer."""
    def api(path):
        obj = decode(run(["gh", "api", path]))
        require(isinstance(obj, dict), "invalid member source observation")
        return obj
    root = api(f"repos/{repo}")
    require(positive_id(root.get("id")) and isinstance(root.get("full_name"), str)
            and root["full_name"].casefold() == repo.casefold()
            and isinstance(root.get("url"), str) and bool(root["url"]),
            "invalid member repository identity")
    seen_ids = set()
    sources = []
    for n in sorted(rows):
        obj = api(f"repos/{repo}/issues/{n}")
        require(positive_id(obj.get("id")) and obj["id"] not in seen_ids
                and type(obj.get("number")) is int and obj["number"] == n
                and obj.get("repository_url") == root["url"] and "pull_request" not in obj
                and obj.get("state") in ("open", "closed")
                and isinstance(obj.get("title"), str)
                and "body" in obj and (obj["body"] is None or isinstance(obj["body"], str))
                and isinstance(obj.get("updated_at"), str) and bool(obj["updated_at"]),
                f"invalid member source for #{n}")
        seen_ids.add(obj["id"])
        payload = {"title": obj["title"], "body": obj["body"]}
        payloads[n] = payload
        sources.append({"number": n, "id": obj["id"], "state": obj["state"],
                        "updated_at": obj["updated_at"], "requirements_sha256": digest_bytes(canonical(payload))})
    return root["id"], root["url"], sources


def observe(directory, repo, pr, payloads=None):
    require(REPO.fullmatch(repo) and all(part not in (".", "..") for part in repo.split("/"))
            and re.fullmatch(NUM, pr), "invalid PR locator")
    raw = decode(run(["gh", "pr", "view", pr, "--repo", repo, "--json",
                      "number,state,headRefName,baseRefName,headRefOid,baseRefOid,body"]))
    require(isinstance(raw, dict) and type(raw.get("number")) is int and raw["number"] == int(pr)
            and isinstance(raw.get("body"), str) and isinstance(raw.get("headRefName"), str),
            "invalid PR observation")
    body = raw["body"]
    chain = (raw["headRefName"].startswith("idd/chain-") or SECTION in body
             or "**Review target (unverified)**:" in body)
    identity = {"repo": repo, "pr": int(pr), "kind": "chain" if chain else "ordinary"}
    if not chain:
        return identity
    head, base_tip = raw.get("headRefOid"), raw.get("baseRefOid")
    require(raw.get("state") == "OPEN" and isinstance(raw.get("baseRefName"), str)
            and bool(raw["baseRefName"]) and isinstance(head, str) and re.fullmatch(SHA, head)
            and isinstance(base_tip, str) and re.fullmatch(SHA, base_tip), "invalid chain PR revision")
    def git(*args):
        return run(["git", "-C", directory, *args]).strip()
    require(git("rev-parse", "--verify", "HEAD^{commit}") == head,
            "checked-out PR head differs from live PR")
    base = git("merge-base", "--all", base_tip, head)
    require(re.fullmatch(SHA, base) and base != head, "chain range missing or ambiguous")
    lines = body.splitlines()
    require(lines.count(SECTION) == 1, "chain manifest missing or duplicated")
    start = lines.index(SECTION) + 1
    while start < len(lines) and not lines[start]:
        start += 1
    require(lines[start:start+2] == [HEADER, "|---|---|---|---|"], "invalid chain manifest header")
    rows = {}
    idx = start+2
    while idx < len(lines) and lines[idx].startswith("|"):
        match = ROW.fullmatch(lines[idx])
        require(match is not None, "invalid chain member row")
        issue, root, phase, commit = match.groups()
        issue, root = int(issue), int(root)
        require(issue not in rows, "duplicate chain member")
        rows[issue] = {"root": root, "phase": phase, "commit": commit}
        idx += 1
    require(0 < len(rows) <= 10, "empty or oversized chain manifest")
    while idx < len(lines) and not lines[idx]:
        idx += 1
    require(idx < len(lines) and lines[idx] == "## Review status",
            "unexpected content after chain members")
    ranges = [RANGE.fullmatch(line) for line in lines if line.startswith("**Review target (unverified)**:")]
    require(len(ranges) == 1 and ranges[0] is not None and ranges[0].groups() == (base, head),
            "frozen chain range differs from live PR merge-base/head")
    noncode = []
    held = []
    for issue, row in rows.items():
        root, phase, commit = row["root"], row["phase"], row["commit"]
        require(root in rows and rows[root]["root"] == root, "chain root missing or not a root")
        pattern = run([sys.executable, "-I", str(Path(__file__).resolve().with_name("issue-ref.py")),
                       str(issue)]).strip()
        require(bool(pattern), "missing issue reference pattern")
        expected = git("log", f"{base}..{head}", "-E", f"--grep={pattern}", "-1", "--format=%H")
        require(commit == (expected or "none"), "chain member reference does not match bounded history")
        if phase in ("meeting", "tracker"):
            require(commit == "none", "non-code chain member has a code reference")
            noncode.append(issue)
        elif phase != "verified" or commit == "none":
            held.append(issue)
    code = sorted(set(rows) - set(noncode))
    require(code, "chain has no code members")
    # Refs is not the admission authority, but an independently declared
    # issue may not silently disappear from the candidate review.
    refs = lines[0].split()
    require(len(refs) > 1 and refs[0] == "Refs"
            and all(re.fullmatch(rf"#{NUM}", token) for token in refs[1:]), "invalid chain Refs line")
    named = [int(token[1:]) for token in refs[1:]]
    require(len(named) == len(set(named)) and set(named) <= set(code),
            "chain Refs disagree with admitted code members")
    require(all(issue in named for issue in code if rows[issue]["phase"] == "verified"
                or (rows[issue]["phase"] == "failed" and rows[issue]["commit"] != "none")),
            "verified or partially committed member missing from Refs")
    repo_id, repo_url, sources = member_sources(repo, rows, payloads if payloads is not None else {})
    # A closed code member cannot be presented as an independently verified
    # open delivery, even when the published node table said verified.
    held = sorted(set(held) | {x["number"] for x in sources
                              if x["number"] in code and x["state"] != "open"})
    identity.update(repo_id=repo_id, repo_url=repo_url, member_sources=sources, head=head, base=base, base_tip=base_tip,
                    head_ref=raw["headRefName"], base_ref=raw["baseRefName"],
                    body_sha256=hashlib.sha256(body.encode("utf-8")).hexdigest(),
                    members=[dict(issue=issue, **rows[issue]) for issue in sorted(rows)],
                    code_members=code, noncode_members=sorted(noncode),
                    held_members=sorted(held), review_pass=False)
    return identity


def validate_report_scope(snapshot, html, gate):
    """Check the canonical rendered report, not reviewer authenticity.

    The existing verify-round renderer, severity/seat checks and verify-gate
    still own findings and exact range. Every admitted code member has its
    own coverage row; a positive aggregate may not hide a held member.
    """
    if snapshot.get("kind") == "ordinary":
        return
    require(snapshot.get("kind") == "chain", "invalid chain review snapshot")
    sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
    import rendered
    root = rendered.parse(html)
    expected = set(snapshot["code_members"])
    sections = {}
    statements = {"Verified scope": [], "Non-code members": [], "Held members": []}
    totals = []
    current = None
    for element, line, top in rendered.lines(root):
        visible = rendered.line_text(line)
        if element.parent is root and element.tag in rendered.HEADINGS:
            current = None
            match = re.fullmatch(rf"#({NUM}) — .+", visible) if element.tag == "h3" else None
            if match:
                current = int(match[1])
                require(current in expected and current not in sections,
                        "unexpected or duplicate code member section")
                sections[current] = []
        if not top:
            continue
        for label, entries in statements.items():
            if visible.startswith(label + ":"):
                entries.append(visible[len(label)+1:].strip())
        total = re.fullmatch(r"(\d+) / (\d+) requirements addressed", visible)
        if total:
            totals.append(tuple(map(int, total.groups())))
        if rendered.leading_strong(line) == "Requirements coverage":
            match = re.fullmatch(r"Requirements coverage: (\d+)/(\d+) addressed", visible)
            require(current is not None and match is not None, "coverage outside a code member section")
            x, y = map(int, match.groups())
            require(0 <= x <= y and y > 0, "invalid per-member coverage")
            sections[current].append((x, y))
    def exact_members(label, members):
        expected_text = ", ".join(f"#{n}" for n in members) or "none"
        require(statements[label] == [expected_text], f"{label} does not match frozen membership")
    exact_members("Verified scope", snapshot["code_members"])
    exact_members("Non-code members", snapshot["noncode_members"])
    exact_members("Held members", snapshot["held_members"])
    require(set(sections) == expected and all(len(v) == 1 for v in sections.values()),
            "missing or duplicate per-member coverage")
    counts = [c[0] for c in sections.values()]
    require(totals == [(sum(x for x, _ in counts), sum(y for _, y in counts))],
            "aggregate coverage not equal to all member coverage")
    if gate.get("verdict") == "PASS":
        require(not snapshot["held_members"], "held chain member prevents aggregate PASS")
        require(all(x == y for x, y in counts), "incomplete per-member coverage")
        require(gate.get("status") == "clean" and gate.get("process_gaps") is False
                and gate.get("cross_model") == "completed" and gate.get("severity_checked") is True
                and gate.get("reviewers_complete") is True and gate.get("rejected") == 0
                and gate.get("high_follow_up") == 0,
                "independent canonical review is incomplete or not clean")


def input_digests(folder, identity, payloads):
    files = {}
    for n in identity["code_members"]:
        path = folder / f"issue_{n}.json"
        require(path.is_file() and not path.is_symlink(), "missing canonical member input")
        raw = path.read_bytes()
        require(decode(raw.decode("utf-8", errors="strict")) == payloads[n],
                f"review input for #{n} differs from frozen requirements")
        files[path.name] = digest_bytes(raw)
    context = folder / "context.md"
    require(context.is_file() and not context.is_symlink(), "missing canonical requirements context")
    files[context.name] = digest_bytes(context.read_bytes())
    return {"snapshot_sha256": digest_bytes(canonical(identity)), "files": files}


def materialize(folder, identity, payloads):
    # Run the existing canonical requirement builder on precisely the verified
    # observation. Nothing gets substituted by a second porcelain read.
    seal = folder / "chain-review-inputs.json"
    require(not seal.exists() and not (folder / "context.md").exists(),
            "chain requirements already materialized; start a new round")
    for n in identity["code_members"]:
        with (folder / f"issue_{n}.json").open("xb") as f:
            f.write(canonical(payloads[n]) + b"\n")
    run([sys.executable, str(Path(__file__).resolve().with_name("verify-round.py")),
         "context", "--dir", str(folder), "--issues", " ".join(map(str, identity["code_members"]))])
    with seal.open("xb") as f:
        f.write(canonical(input_digests(folder, identity, payloads)) + b"\n")


def main():
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument("mode", choices=("freeze", "check", "materialize", "check-inputs"))
    for key in ("directory", "repo", "pr", "snapshot"):
        parser.add_argument("--" + key, required=True)
    a = parser.parse_args()
    try:
        payloads = {}
        result = observe(a.directory, a.repo, a.pr, payloads)
        path = Path(a.snapshot)
        if a.mode == "freeze":
            # No overwrite: a restarted or stale review needs a new round directory.
            with path.open("x", encoding="utf-8") as f:
                json.dump(result, f)
                f.write("\n")
        else:
            require(decode(path.read_text(encoding="utf-8")) == result,
                    "PR review scope changed since freeze")
            if result["kind"] == "chain" and a.mode == "materialize":
                materialize(path.parent, result, payloads)
            elif result["kind"] == "chain" and a.mode == "check-inputs":
                receipt = path.parent / "chain-review-inputs.json"
                require(receipt.is_file() and not receipt.is_symlink()
                        and decode(receipt.read_text(encoding="utf-8")) == input_digests(path.parent, result, payloads),
                        "canonical chain requirements inputs changed since materialization")
        print(json.dumps(result))
    except (ValueError, OSError, subprocess.SubprocessError) as exc:
        print(f"chain review held: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
