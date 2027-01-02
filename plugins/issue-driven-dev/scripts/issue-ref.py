#!/usr/bin/env python3
"""issue-ref.py — the pattern a commit lookup for issue N gives to `git log -E --grep` (#348).

A plain `git log --grep` on `#N` is a substring match: `#10` found `#107`, `#100`, `x#100` and `other/repo#10`. This prints the
bounded pattern instead: `#N` with nothing of A-Z a-z 0-9 _ / - before `#` and no digit after N — the rule of
references/pr-issue-matching.md, defined once in scripts/lib/issuerefs.py (`git_ere`).

Usage:
    issue-ref.py --repo OWNER/REPO N
        OWNER/REPO is the repository the issue lives in: a commit that names the issue as `OWNER/REPO#N` counts too, in
        any letter case (#993). Every step passes it; without it those commits are not found. HOST/OWNER/REPO is taken
        as OWNER/REPO.
    issue-ref.py [--repo OWNER/REPO] --then TEXT N
        the literal TEXT follows the number (`--then " scope"` for `#N scope`)
    issue-ref.py [--repo OWNER/REPO] --range --base REF N
        the range idd-verify reviews when it is given no input (run in the repository): `HEAD~K..HEAD` when the
        commits of REF..HEAD that reference #N are exactly the K commits of that range, nothing (exit 0) when no
        commit references #N. Exit 3, nothing on stdout, when they are not the last commits (another issue's commit
        came after them): a count of matches would review the wrong commits, so the input has to be named. Exit 1
        when git cannot answer.

The options come before N, in any order. N must be an issue number: 1 to 9 digits, no leading zero. stdout: the pattern,
one line, exit 0. Anything else, an empty value of --repo included, is exit 2 with nothing on stdout — callers stop
then: an empty `--grep` matches every commit, and the pattern without the repository would miss some without a word.

    REF_RE=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/issue-ref.py" --repo "$GITHUB_REPO" "$NUMBER") || exit 1
    git log --oneline -E --grep="$REF_RE"
"""
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import issuerefs  # noqa: E402

NUMBER = re.compile(r"[1-9][0-9]{0,8}")
USAGE = "usage: issue-ref.py [--repo OWNER/REPO] [--then TEXT | --range --base REF] N"


def fail(msg):
    print(f"✗ issue-ref.py: {msg}", file=sys.stderr)
    return 2


def git(args):
    r = subprocess.run(["git"] + args, capture_output=True, text=True)
    if r.returncode != 0:
        raise OSError((r.stderr or "").strip().split("\n")[0] or f"git {args[0]} failed")
    return [l for l in r.stdout.split("\n") if l]


def commit_range(n, base, repo):
    """(stdout, exit code) of --range."""
    try:
        hits = git(["log", "-E", "--grep=" + issuerefs.git_ere(n, repo=repo), "--format=%H", f"{base}..HEAD"])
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
    opts, args = {}, list(argv)
    while args and args[0] in ("--repo", "--then", "--range", "--base"):
        name = args.pop(0)
        if name in opts:
            return fail(f"{name} is given twice")
        if name != "--range" and not args:
            return fail(f"{name} needs a value")
        opts[name] = True if name == "--range" else args.pop(0)
    repo, then, base, ranged = opts.get("--repo"), opts.get("--then"), opts.get("--base"), "--range" in opts
    if len(args) != 1 or ranged != ("--base" in opts) or ranged and (then is not None or not base or base.startswith("-")):
        return fail(USAGE)
    if repo is not None and issuerefs.owner_repo(repo) is None:
        return fail("--repo names no repository (OWNER/REPO); the value is not shown, a URL can hold a credential")
    if not NUMBER.fullmatch(args[0]):
        return fail(f"'{args[0]}' is not an issue number (1 to 9 digits, no leading zero)")
    n = int(args[0])
    try:
        out, rc = commit_range(n, base, repo) if ranged else (issuerefs.git_ere(n, then, repo), 0)
    except ValueError as exc:
        return fail(str(exc))
    if out:
        print(out)
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
