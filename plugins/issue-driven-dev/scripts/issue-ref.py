#!/usr/bin/env python3
"""issue-ref.py — the pattern a commit lookup for issue N gives to `git log -E --grep` (#348).

A plain `git log --grep` on `#N` is a substring match: `#10` found `#107`, `#100`, `x#100` and `owner/repo#10`. This prints the
bounded pattern instead: `#N` with nothing of A-Z a-z 0-9 _ / - before `#` and no digit after N — the rule of
references/pr-issue-matching.md, defined once in scripts/lib/issuerefs.py (`git_ere`).

Usage:
    issue-ref.py N
    issue-ref.py --then TEXT N     the literal TEXT follows the number (`--then " scope"` for `#N scope`)

N must be an issue number: 1 to 9 digits, no leading zero. stdout: the pattern, one line, exit 0. Anything else is
exit 2 with nothing on stdout — callers stop then: an empty `--grep` matches every commit.

    REF_RE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-ref.py" "$NUMBER") || exit 1
    git log --oneline -E --grep="$REF_RE"
"""
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import issuerefs  # noqa: E402

NUMBER = re.compile(r"[1-9][0-9]{0,8}")


def fail(msg):
    print(f"✗ issue-ref.py: {msg}", file=sys.stderr)
    return 2


def main(argv):
    then = None
    args = list(argv)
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
