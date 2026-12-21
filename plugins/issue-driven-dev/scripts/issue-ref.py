#!/usr/bin/env python3
"""issue-ref.py — the pattern a commit lookup for issue N gives to `git log -E --grep` (#348).

A plain `git log --grep` on `#N` is a substring match: `#10` found `#107`, `#100`, `x#100` and `owner/repo#10`. This prints the
bounded pattern instead: `#N` with nothing of A-Z a-z 0-9 _ / - before `#` and no digit after N — the rule of
references/pr-issue-matching.md, defined once in scripts/lib/issuerefs.py (`git_ere`).

Usage:
    issue-ref.py N
    issue-ref.py --then TEXT N     the literal TEXT follows the number (`--then " scope"` for `#N scope`)
    issue-ref.py --range --base REF N
        the range idd-verify reviews when it is given no input (run in the repository): `HEAD~K..HEAD` when the
        commits of REF..HEAD that reference #N are exactly the K commits of that range, nothing (exit 0) when no
        commit references #N. Exit 3, nothing on stdout, when they are not the last commits (another issue's commit
        came after them): a count of matches would review the wrong commits, so the input has to be named. Exit 1
        when git cannot answer.

N must be an issue number: 1 to 9 digits, no leading zero. stdout: the pattern, one line, exit 0. Anything else is
exit 2 with nothing on stdout — callers stop then: an empty `--grep` matches every commit.

    REF_RE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-ref.py" "$NUMBER") || exit 1
    git log --oneline -E --grep="$REF_RE"
"""
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import issuerefs  # noqa: E402

NUMBER = re.compile(r"[1-9][0-9]{0,8}")


def fail(msg):
    print(f"✗ issue-ref.py: {msg}", file=sys.stderr)
    return 2


def git(args):
    r = subprocess.run(["git"] + args, capture_output=True, text=True)
    if r.returncode != 0:
        raise OSError((r.stderr or "").strip().split("\n")[0] or f"git {args[0]} failed")
    return [l for l in r.stdout.split("\n") if l]


def commit_range(n, base):
    """(stdout, exit code) of --range."""
    try:
        hits = git(["log", "-E", "--grep=" + issuerefs.git_ere(n), "--format=%H", f"{base}..HEAD"])
        if not hits:
            return "", 0
        k = len(hits)
        try:
            span = git(["rev-list", f"HEAD~{k}..HEAD"])
        except OSError:
            span = None   # fewer than k first-parent commits: no such range
    except OSError as exc:
        print(f"✗ issue-ref.py: {exc}", file=sys.stderr)
        return "", 1
    if span is not None and set(span) == set(hits):
        return f"HEAD~{k}..HEAD", 0
    print(f"✗ issue-ref.py: the {k} commit(s) of {base}..HEAD that reference #{n} are not the last {k} commits of HEAD; "
          f"a range made from their count would review other commits. Name the input: --commits, --since or --branch",
          file=sys.stderr)
    return "", 3


def main(argv):
    then = None
    args = list(argv)
    if args[:1] == ["--range"]:
        if len(args) != 4 or args[1] != "--base" or not args[2] or args[2].startswith("-"):
            return fail("usage: issue-ref.py --range --base REF N")
        if not NUMBER.fullmatch(args[3]):
            return fail(f"'{args[3]}' is not an issue number (1 to 9 digits, no leading zero)")
        out, rc = commit_range(int(args[3]), args[2])
        if out:
            print(out)
        return rc
    if args[:1] == ["--then"]:
        if len(args) < 2:
            return fail("--then needs a value")
        then, args = args[1], args[2:]
    if len(args) != 1:
        return fail("usage: issue-ref.py [--then TEXT] N")
    if not NUMBER.fullmatch(args[0]):
        return fail(f"'{args[0]}' is not an issue number (1 to 9 digits, no leading zero)")
    try:
        print(issuerefs.git_ere(int(args[0]), then))
    except ValueError as exc:
        return fail(str(exc))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
