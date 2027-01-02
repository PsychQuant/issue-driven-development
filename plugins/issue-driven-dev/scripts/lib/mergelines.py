#!/usr/bin/env python3
"""mergelines.py — what merge commits write by themselves, in the form of a difference (#1046).

    mergelines.py DIR FILE     FILE: a line per merge commit, its id and the ids of its parents (git log --format='%H %P')

idd_cloud_commit_doubts (lib/cloud-session.sh) scans what this prints together with the differences of the other commits.
Each merge commit is compared with every parent. Two things are left out, because a parent has them:
  - a file that is the same as in one of the parents;
  - of the other files, an added line that one parent has already (in the file git pairs with it, also after a rename).
A parent is either on the default branch, so public, or in the range the caller reads, where the commits that wrote its
content are read by themselves. Everything else is printed as git writes it. One line is put in: the first line of a Git LFS
pointer whose other lines the merge changed.

`git log -c -p` makes the same comparison, but it ends a line at its first NUL byte, so that a credential behind one is not
seen, and it prints nothing for a merge of 64 parents (git 2.24 to 2.51).

Exit 0; 1 when git fails or prints what this does not understand: then nothing of it may count as read.
"""
import re
import subprocess
import sys

DIFF = ("-c", "core.quotepath=false", "diff-tree", "-r", "-p", "-M", "-U3", "--no-color", "--no-textconv", "--no-ext-diff",
        "--submodule=short", "--ignore-submodules=none", "--src-prefix=a/", "--dst-prefix=b/")
HUNK = re.compile(rb"@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")
LFS = b"version https://git-lfs.github.com/spec"


def name(head):
    """The name the file has in the merge commit."""
    for line in head:
        if line.startswith(b"rename to "):
            return line[len(b"rename to "):]
    both = head[0][len(b"diff --git "):]   # one name twice: a/NAME b/NAME, each in quotes when git quotes it
    old, new = both[:len(both) // 2].replace(b"a/", b"", 1), both[len(both) // 2 + 1:].replace(b"b/", b"", 1)
    if old != new:
        raise ValueError("a file without one name")
    return new


def changes(diff):
    """{name: (head lines, {line number in the merge commit: added line})} of the difference to one parent."""
    parts, old, new, at = [], 0, 0, 0   # old, new: the lines of the hunk that are still to come
    for line in diff.split(b"\n")[:-1]:
        if old or new:
            if line[:1] not in (b"+", b"-", b" ", b"", b"\\"):   # b"": an empty line, with diff.suppressBlankEmpty
                raise ValueError("a hunk that ends too early")
            if line[:1] in (b"-", b" ", b""):
                old -= 1
            if line[:1] in (b"+", b" ", b""):
                if line[:1] == b"+":
                    parts[-1][1][at] = line
                if line[1:].startswith(LFS):
                    parts[-1][0].append(b"+" + line[1:])
                new, at = new - 1, at + 1
        elif line.startswith(b"diff --git "):
            parts.append(([line], {}))
        elif not parts:
            raise ValueError("text before the first file")
        elif HUNK.match(line):
            count, start, lines = HUNK.match(line).groups()
            old, at, new = int(count or 1), int(start), int(lines or 1)
        else:
            parts[-1][0].append(line)
    if old or new:
        raise ValueError("the last hunk is not complete")
    files = {}
    for head, lines in parts:   # two parts of one name: the file became a link, or the other way round
        known = files.setdefault(name(head), ([], {}))
        known[0].extend(head)
        known[1].update(lines)
    return files


def own(diffs):
    """The lines to print for a merge commit, from its differences to all of its parents."""
    sides = [changes(diff) for diff in diffs]
    for path in sides[0]:
        if not all(path in side for side in sides):
            continue   # the same in one parent
        versions = [side[path] for side in sides]
        yield from dict.fromkeys(line for head, _ in versions for line in head)
        # a version git calls binary shows no lines, so it cannot say that the parent has one
        shown = [lines for head, lines in versions if not any(line.startswith(b"Binary files ") for line in head)]
        added = {at: line for _, lines in versions for at, line in lines.items()}
        for at in sorted(added):
            if all(at in lines for lines in shown):
                yield added[at]


def main(where, listed):
    with open(listed, encoding="ascii") as f:
        merges = [line.split() for line in f]
    for commit, *parents in merges:
        if len(parents) < 2:
            raise ValueError(commit + " is no merge commit")
        diffs = [subprocess.run(["git", "-C", where, *DIFF, parent, commit], stdout=subprocess.PIPE, check=True).stdout
                 for parent in parents]
        sys.stdout.buffer.writelines(line + b"\n" for line in own(diffs))


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError, subprocess.CalledProcessError) as why:
        sys.exit(f"mergelines.py: {why}")
