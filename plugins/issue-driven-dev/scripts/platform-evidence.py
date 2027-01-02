#!/usr/bin/env python3
"""platform-evidence.py — the part of a pull request's text that says on which platforms its commit passed (#919).

  platform-evidence.py --cwd C --repo O/R --issue N --sha SHA --default BRANCH

Prints a Markdown section with one line for each platform that `platforms` in .claude/.idd/repo.json asks for on the
default branch of origin, fetched now: passed, did not pass, or not run yet and what to run there. Prints nothing when the
repository asks for none, and when the file cannot be used (the run says that elsewhere, #460). It decides nothing: the
close stage looks for the evidence itself. Exit 0, 64 for a wrong call. It works in a cloud session too: git and REST.
"""

import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import platforms  # noqa: E402
import reposettings  # noqa: E402
from ghread import Stop, issue_comments  # noqa: E402

FLAGS = ("--cwd", "--repo", "--issue", "--sha", "--default")


def section(cwd, repo, n, sha, default):
    try:
        needed = reposettings.platforms(cwd, reposettings.fetch(cwd, default), default)
    except Stop:
        return ""
    if not needed:
        return ""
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
    return "\n".join(lines) + "\n"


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
