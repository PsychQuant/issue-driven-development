#!/usr/bin/env python3
"""branchname.py — the branch name of an issue: how it is made, and what counts as one (#935).

The slug of a title was built by a pipeline written out in four places, and most callers put `idd/<N>-` before it without
looking at it. A title without an ASCII letter or digit (one in Chinese) has an empty slug, so the branch was named
`idd/<N>-`; the push of a rest run refused that name at the very end, after implement and verify. The name is made here,
and `close-stage.py` asks here whether a name is one (`init`, before the work starts, and `push`).

    slug(title)     lower case, every run of other characters than ASCII a-z 0-9 one `-`, at most 40 characters, no `-` at
                    either end; "" when nothing is left
    name_of(n, title)   `idd/<n>-<slug>`, or `idd/<n>` when the slug is empty
    is_own(n, name)     True when `name` is a branch of issue n that may be pushed: `idd/<n>`, or `idd/<n>-` and ASCII
                    letters, digits, `.`, `_` and `-`, without `..` and not ending in `.` or `.lock`. `idd/<n>-` alone is
                    one: name_of never makes it, but a run that began before #935 is on it and has to reach its push

As a program, for the shell, with the title on stdin:
    branchname.py make <N>    prints name_of          branchname.py slug    prints the slug (an empty line for "")
Exit: 0 · 1 the title is blank: GitHub has no issue without a title, so it was lost on the way and nothing is printed
(it is not an empty slug) · 2 usage, a number that is not an issue number included.
"""
import re
import sys

CUT = 40


def slug(title):
    # ASCII only, before lower(): some letters that are not ASCII become ASCII ones in lower case
    return re.sub(r"[^A-Za-z0-9]+", "-", title).strip("-").lower()[:CUT].rstrip("-")


def name_of(n, title):
    s = slug(title)
    return f"idd/{int(n)}-{s}" if s else f"idd/{int(n)}"


def is_own(n, name):
    return bool(re.fullmatch(rf"idd/{int(n)}(?:-[A-Za-z0-9._-]*)?", name)) and ".." not in name \
        and not name.endswith((".", ".lock"))


def main(argv):
    if not (argv == ["slug"] or (len(argv) == 2 and argv[0] == "make" and re.fullmatch(r"[1-9][0-9]*", argv[1]))):
        print("branchname: usage: branchname.py make <issue number> | slug, with the title on stdin", file=sys.stderr)
        return 2
    title = sys.stdin.buffer.read().decode("utf-8", "replace")
    if not title.strip():
        print("branchname: no title was given on stdin (could it be read?) — no name is made", file=sys.stderr)
        return 1
    print(name_of(argv[1], title) if argv[0] == "make" else slug(title))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
