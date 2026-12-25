#!/usr/bin/env python3
"""idd-workdirs.py — every working folder of a repository besides its main one, one line each (#850).

`idd-worktree.sh list` names only `.claude/worktrees/idd-<N>`. A linked worktree under another name or in another
place, and the standalone clones of idd-clone.py and of rest mode, were listed by nothing, so they stayed after
their issue was closed and nobody could see how many there were.

Usage:
  idd-workdirs.py list --repo-root <dir> [--no-pr] [--gh-repo <owner/repo>] [--json]

Lists, for the repository that holds <dir>:
  - every linked worktree (`git worktree list` but the main folder), whatever its name and wherever it is;
  - every standalone clone directly under `<main folder>/.claude/worktrees/` (clone-<N>, rest-<N>, other names), and
    the clone of an issue that `idd-clone.py create --dir` put somewhere else (#880).

One line per folder, tab-separated, in this order (closed list):
  kind      worktree | clone | rest | other-clone
  path
  branch    the branch, or `(detached HEAD <commit>)`
  pr=       `#<n> open|merged|closed` (` (+k more)` when the branch has several; an open one is shown first, then
            a merged one), `none`, `unknown` (gh did not answer, was not asked, or the list was cut), `-` on no branch
  changes=  <entries of git status that are not untracked files>+<untracked files git does not ignore>
  loose=    (worktree) commits reachable from HEAD that no branch, tag or remote-tracking ref reaches
  unpushed= (a clone) commits on HEAD or a local branch that no remote-tracking ref reaches, as of the last fetch
  own-log=  (worktree) commits only this worktree's own records reach (its HEAD reflog, ORIG_HEAD, FETCH_HEAD, its own
            refs), which `git worktree remove` deletes with the folder; mostly versions from before an amend or a
            rebase. `-` for a clone
  notes     DETACHED, the commits that would be left without a name, stashes of a clone, locked, prunable,
            folder-missing, unreadable. Empty when there is nothing to say.
A number that could not be read is `?`, never 0. Lines that begin with `note:` on stderr say what limits the answer.

This only reads: nothing is fetched, removed or changed. Whether a folder goes is for a person to decide, one at a
time: `git worktree remove <path>` for a linked worktree, `idd-clone.py cleanup <N>` for a clone of idd-clone.py.

Exit: 0 listed (also when there is nothing to list) · 2 usage · 3 <dir> is not inside a git working tree.
"""
import json
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import workdirs  # noqa: E402


def main(argv):
    if not argv or argv[0] != "list":
        print("usage: idd-workdirs.py list --repo-root <dir> [--no-pr] [--gh-repo <owner/repo>] [--json]", file=sys.stderr)
        return 2
    root, gh_repo, with_pr, as_json, i = None, None, True, False, 1
    while i < len(argv):
        flag = argv[i]
        if flag in ("--repo-root", "--gh-repo") and i + 1 < len(argv) and argv[i + 1]:
            if flag == "--repo-root":
                root = argv[i + 1]
            else:
                gh_repo = argv[i + 1]
            i += 2
        elif flag == "--no-pr":
            with_pr, i = False, i + 1
        elif flag == "--json":
            as_json, i = True, i + 1
        else:
            print(f"idd-workdirs: unexpected or incomplete argument: {flag}", file=sys.stderr)
            return 2
    if not root:
        print("idd-workdirs: --repo-root is required", file=sys.stderr)
        return 2
    rows, notes = workdirs.listing(root, with_pr=with_pr, gh_repo=gh_repo)
    if rows is None:
        print(f"idd-workdirs: {root} is not inside a git working tree ({notes[0]})", file=sys.stderr)
        return 3
    for note in notes:
        print(f"note: {note}", file=sys.stderr)
    if as_json:
        print(json.dumps(rows, ensure_ascii=False))
    else:
        for row in rows:
            print(workdirs.line(row))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
