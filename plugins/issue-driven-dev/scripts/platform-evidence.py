#!/usr/bin/env python3
"""platform-evidence.py — the part of a pull request's text that says where its commit was tested (#919).

  platform-evidence.py --cwd C --repo O/R --issue N --sha SHA --default BRANCH

Prints one line about the local CI gate: on which platform the commit passed or did not, by the records on the issue, or
by the result the gate stored in this clone when there is no record; or that no local CI ran here, and why. When `platforms`
in .claude/.idd/repo.json on the default branch of origin, fetched now, asks for some, it prints a Markdown section with one
line for each: passed, did not pass, or not run yet and what to run there; the line about the gate then comes after it, and
only when nothing ran here. A file that cannot be used counts as none (the run says that elsewhere, #460). It decides
nothing: the close stage looks for the evidence itself. Exit 0, 64 for a wrong call. It works in a cloud session too: git
and REST.
"""

import json
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import platforms  # noqa: E402
import reposettings  # noqa: E402
import cloudsession  # noqa: E402
import platformname  # noqa: E402
from ghread import CI_GATE, Stop, issue_comments, run_cmd  # noqa: E402

FLAGS = ("--cwd", "--repo", "--issue", "--sha", "--default")


def stored(cwd, sha):
    """(platform, result) the CI gate of this clone stored for the commit (idd-ci-gate.sh store_result), or None."""
    try:
        with open(os.path.join(cwd, ".claude", ".idd", "state", f"idd-ci-gate-{sha}.json"), encoding="utf-8") as fh:
            data = json.loads(fh.read(65536))
        if data["commit"] == sha and data["platform"] in platformname.NAMES and data["result"] in ("pass", "fail", "timeout"):
            return data["platform"], data["result"]
    except (OSError, ValueError, KeyError, TypeError):
        pass
    return None


def not_run(cwd):
    """Why the CI gate runs no command in this clone, or "" when it has one (or cannot say)."""
    rc, _, _ = run_cmd(CI_GATE + ["status", "--cwd", cwd])
    place = "cloud session" if cloudsession.is_cloud() else "clone"
    return {3: f"not run in this {place}, where `ci.command` is not set; the remote CI decides",
            10: "not run here, because `ci.mode` is `remote`; the remote CI decides"}.get(rc, "")


def gate_line(cwd, repo, n, sha):
    """Where the local CI gate ran on the commit, in one line."""
    def said(platform, result, link):
        return f"{'passed' if result == 'pass' else 'did not pass'} on {platform} ({link})"
    try:
        found = [said(name, result, f"[record]({url})") for name, (result, url) in
                 platforms.newest_records(repo, sha, issue_comments(repo, n)).items()]
    except Stop:
        found = []
    if not found and stored(cwd, sha):
        found = [said(*stored(cwd, sha), "no record of it on the issue was found")]
    return f"Local CI of commit `{sha}`: {' and '.join(found) or not_run(cwd) or 'no result was found'}\n"


def section(cwd, repo, n, sha, default):
    try:
        needed = reposettings.platforms(cwd, reposettings.fetch(cwd, default), default)
    except Stop:
        needed = []
    if not needed:
        return gate_line(cwd, repo, n, sha)
    lines = ["## Platforms", f"This repository asks for a pass on {' and '.join(name for name, _ in needed)} before a merge "
             f"(`{reposettings.PATH}`). When this text was written, for commit `{sha}`:"]
    try:
        found = platforms.states(repo, sha, needed, issue_comments(repo, n))
    except Stop:
        return "\n".join(lines + [f"- {name}: could not be read" for name, _ in needed]) + "\n"
    checks = dict(needed)
    for name, state, why, url in found:
        link = f" ([record]({url}))" if url else ""
        if state == platforms.PASS:
            lines.append(f"- {name}: passed; {why}{link}")
        elif state == platforms.FAIL:
            lines.append(f"- {name}: did not pass; {why}{link}")
        else:
            lines.append(f"- {name}: no pass yet; {why}. " + (f"The check `{checks[name]}` decides, or on" if checks[name] else "On")
                         + f" a machine with {name} that has `ci.command` set, run `/idd-all #{n}`")
    why = "" if stored(cwd, sha) else not_run(cwd)
    return "\n".join(lines + ([f"\nLocal CI: {why}"] if why else [])) + "\n"


def main(argv):
    given = dict(zip(argv[::2], argv[1::2]))
    if len(argv) != 2 * len(FLAGS) or set(given) != set(FLAGS) or not os.path.isdir(given["--cwd"]) or not given["--default"] \
            or not re.fullmatch(r"[1-9][0-9]*", given["--issue"]) or not re.fullmatch(r"[0-9a-f]{40}", given["--sha"]) \
            or not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", given["--repo"]):
        print("platform-evidence: " + " ".join(f"{f} <value>" for f in FLAGS), file=sys.stderr)
        return 64
    sys.stdout.write(section(*(given[f] for f in FLAGS)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
