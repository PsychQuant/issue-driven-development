#!/usr/bin/env python3
"""mainworktree.py — the main working tree of a repository, from any folder of it (#865).

`git worktree list` prints the main entry first, and in two kinds of repository that entry is not a working tree: in a
submodule checkout, and in one made with `git init --separate-git-dir`, git prints the git directory
(`<superproject>/.git/modules/<name>`). A helper that took the first entry then looked for `.claude/worktrees/` inside
the git directory. idd-worktree.sh, lib/workdirs.py, idd-clone.py, rest-queue.py and idd-edit-helper.py (#875) ask this
module instead.

    find(cwd, run_git) -> the path; raises NoMain with the reason. run_git(cwd, *args) -> (exit code, stdout, stderr).

The answer, by the first line that applies (a closed list):
  1. `cwd` is in the main working tree itself (its git directory is the common one): the top of that working tree.
  2. `cwd` is in a linked worktree and the common git directory is named `.git`: the folder that holds it.
  3. `cwd` is in a linked worktree and the common git directory names a work tree (`core.worktree`, which git writes for
     a submodule): that folder.
Anything else (a bare repository, a separate git directory seen from a linked worktree) has no answer, and an answer of
2 or 3 counts only when git, asked in that folder, gives back the same git directory. No answer is a refusal: a git
directory is never handed out as a working tree.

As a program, for the shell: mainworktree.py <dir> prints the path (exit 0), or the reason on stderr (exit 3).
"""
import os
import subprocess
import sys

DROPPED = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY", "GIT_PREFIX")


class NoMain(Exception):
    pass


def _line(out):
    return out[:-1] if out.endswith("\n") else out


def _common(cwd, run_git):
    """The common git directory git reports in `cwd`, as a real path; '' when git gives none."""
    rc, out, _ = run_git(cwd, "rev-parse", "--git-common-dir")
    out = _line(out)
    return os.path.realpath(os.path.join(cwd, out)) if rc == 0 and out else ""


def find(cwd, run_git):
    rc, gitdir, err = run_git(cwd, "rev-parse", "--absolute-git-dir")
    common = _common(cwd, run_git)
    if rc != 0 or not common:
        raise NoMain(f"{cwd} is not inside a git repository")
    if os.path.realpath(_line(gitdir)) == common:
        rc, top, _ = run_git(cwd, "rev-parse", "--show-toplevel")
        if rc == 0 and _line(top):
            return _line(top)
        raise NoMain(f"{cwd} is not inside a working tree (a bare repository, or the git directory itself)")
    if os.path.basename(common) == ".git":
        found = os.path.dirname(common)
    else:
        rc, tree, _ = run_git(common, "--git-dir", common, "config", "--get", "core.worktree")
        found = os.path.normpath(os.path.join(common, _line(tree))) if rc == 0 and _line(tree) else ""
    if found and os.path.isdir(found) and _common(found, run_git) == common:
        rc, inside, _ = run_git(found, "rev-parse", "--is-inside-work-tree")
        if rc == 0 and _line(inside) == "true":
            return found
    raise NoMain(f"{cwd} is a linked worktree of a repository whose main working tree cannot be told")


def _git(cwd, *args):
    env = {k: v for k, v in os.environ.items() if k not in DROPPED}
    try:
        p = subprocess.run(["git", "-C", cwd, *args], capture_output=True, text=True, errors="surrogateescape", env=env)
    except OSError as exc:
        return 127, "", str(exc)
    return p.returncode, p.stdout, p.stderr


def main(argv):
    if len(argv) != 1 or not argv[0]:
        print("usage: mainworktree.py <dir>", file=sys.stderr)
        return 2
    try:
        path = find(argv[0], _git)
    except NoMain as why:
        print(why, file=sys.stderr)
        return 3
    sys.stdout.buffer.write(os.fsencode(path) + b"\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
