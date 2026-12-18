#!/usr/bin/env python3
"""repo-current.py — the name a repository has on GitHub now (#683).

After a repository is renamed or transferred, GitHub redirects the old name for most calls: `gh issue view`,
`gh issue create`, `gh issue list` and `gh api repos/<old>/…` all go on working, so nothing shows that the
name in hand is stale. A search does not follow the redirect: `gh issue list --search …` and
`gh pr list --search …` under the old name answer with zero results and no error. Every step that searches
for an existing issue or pull request then reads "found nothing" as "there is none".

Usage:
    repo-current.py --repo R

R is OWNER/REPO, HOST/OWNER/REPO or a repository URL (gh_rest.split_repo).

stdout — one line, the name to use from here on. Only these three outcomes, all exit 0:
    the name is current       R, as it was given. Nothing on stderr. (Letter case is not a difference.)
    the name changed          the current OWNER/REPO (with the host in front when R had one), and on stderr one
                              line that begins with `ℹ` and gives both names.
    the name cannot be read   R, as it was given, and on stderr one line that begins with `⚠`: the name was not
                              checked, and a search under it may find nothing. Never silent.
Exit 2 on a usage error (no --repo, an empty one, a malformed one), with nothing on stdout.

The current name is `full_name` of `GET repos/R` through `gh api` — REST, which follows the redirect and works
in Claude Code cloud sessions (`gh repo view` is GraphQL, which they block).

Callers keep their own name when this prints nothing:
    CUR=$(python3 -I repo-current.py --repo "$GITHUB_REPO") && [ -n "$CUR" ] && GITHUB_REPO="$CUR"

Test override: IDD_GH_BIN (gh_rest.gh_bin).
"""
import argparse
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import gh_rest  # noqa: E402


def current(spec):
    """(the name to use, a line for stderr or None)."""
    host, repo = gh_rest.split_repo(spec)
    try:
        obj = gh_rest.api(f"repos/{repo}", host, "reading the repository", repo)
    except gh_rest.GhError as exc:
        return spec, (f"⚠ could not read the current name of {spec} ({exc}) — going on with {spec}; if it was "
                      f"renamed or transferred, a search under this name finds nothing")
    name = obj.get("full_name") if isinstance(obj, dict) else None
    parts = name.split("/") if isinstance(name, str) else []
    if len(parts) != 2 or not all(gh_rest._name_ok(p) for p in parts):
        return spec, (f"⚠ could not read the current name of {spec} (GitHub's answer has no usable full_name) — "
                      f"going on with {spec}; if it was renamed or transferred, a search under this name finds nothing")
    if name.lower() == repo.lower():
        return spec, None
    now = f"{host}/{name}" if host else name
    return now, (f"ℹ {spec} is now {now} on GitHub (renamed or transferred) — using {now} from here on; "
                 f"the configured name is stale (github_repo in the IDD config)")


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        raise gh_rest.UsageError(message)


def main(argv):
    p = _Parser(prog="repo-current.py", allow_abbrev=False)
    p.add_argument("--repo", required=True)
    try:
        a = p.parse_args(argv)
        if not a.repo:
            raise gh_rest.UsageError("--repo is empty")
        name, line = current(a.repo)
    except gh_rest.UsageError as exc:
        print(f"repo-current: {exc}", file=sys.stderr)
        return 2
    if line:
        print(line, file=sys.stderr)
    print(name)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
