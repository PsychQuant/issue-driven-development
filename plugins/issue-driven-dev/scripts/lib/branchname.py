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

    pick(n, title, clone, default)   the branch that a run of issue n works on (idd-all, idd-implement): name_of; or
                    `idd/<n>-`, when the title has no slug and only that one has commits of its own. A commit of its own
                    is one, here or on origin, that origin's default branch does not have; origin is asked and fetched
                    first, so what the clone last saw does not matter. Both have some: Stop, a person has to say which.
                    What is then done with a name that is taken is not decided here (scripts/take-branch.sh)

As a program, for the shell, with the title on stdin:
    branchname.py make <N>    prints name_of          branchname.py slug    prints the slug (an empty line for "")
    branchname.py pick <N> <clone> <default branch>   prints pick; a title with a slug asks git nothing
Exit: 0 · 1 the title is blank: GitHub has no issue without a title, so it was lost on the way and nothing is printed
(it is not an empty slug) · 2 usage, a number that is not an issue number included · 3 pick stopped, nothing is printed:
both names have commits of their own, or git or origin did not answer.
"""
import re
import subprocess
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


class Stop(Exception):
    pass


def pick(n, title, clone, default):
    new = name_of(n, title)
    old = f"idd/{int(n)}-"
    if new + "-" != old:
        return new

    def git(*args):
        try:
            r = subprocess.run(["git", "-C", clone, *args], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE, encoding="utf-8", errors="replace")
        except OSError as e:
            raise Stop(f"git {args[0]} did not run: {e}") from None
        if r.returncode:
            raise Stop(f"git {args[0]} failed: {r.stderr.strip() or 'exit ' + str(r.returncode)}")
        return r.stdout.splitlines()

    # asked of origin, and not of the tracking refs: a branch deleted there keeps its tracking ref here
    there = {line.partition("\t")[2] for line in git("ls-remote", "--heads", "origin", *(f"refs/heads/{b}" for b in (default, new, old)))}
    there = [b for b in (default, new, old) if f"refs/heads/{b}" in there]
    if default not in there:
        raise Stop(f"origin has no branch {default}")
    git("fetch", "-q", "origin", *(f"+refs/heads/{b}:refs/remotes/origin/{b}" for b in there))
    here = git("for-each-ref", "--format=%(refname)", f"refs/heads/{new}", f"refs/heads/{old}")

    def has_own(b):
        refs = [r for r in here if r == f"refs/heads/{b}"] + ([f"refs/remotes/origin/{b}"] if b in there else [])
        return bool(refs and git("rev-list", "-n", "1", *refs, "--not", f"refs/remotes/origin/{default}"))
    if not has_own(old):
        return new
    if has_own(new):
        raise Stop(f"{new} and {old} both have commits that are not on origin/{default}, and it cannot be told which one this "
                   "work goes on with. Nothing was changed. Rename or delete the one that is done with (on origin too, when "
                   "it is there), then run this again")
    return old


def main(argv):
    ok = argv == ["slug"] or (len(argv) == {"make": 2, "pick": 4}.get(argv[0] if argv else "") and re.fullmatch(r"[1-9][0-9]*", argv[1]))
    if ok and argv[0] == "pick":
        ok = argv[2] and re.fullmatch(r"[^-\s:*?\[\\^~][^\s:*?\[\\^~]*", argv[3])   # it goes into a refspec
    if not ok:
        print("branchname: usage: branchname.py make <issue number> | pick <issue number> <clone> <default branch> | slug, "
              "with the title on stdin", file=sys.stderr)
        return 2
    title = sys.stdin.buffer.read().decode("utf-8", "replace")
    if not title.strip():
        print("branchname: no title was given on stdin (could it be read?) — no name is made", file=sys.stderr)
        return 1
    if argv[0] == "pick":
        try:
            print(pick(argv[1], title, argv[2], argv[3]))
        except Stop as e:
            print(f"branchname: {e}", file=sys.stderr)
            return 3
        return 0
    print(name_of(argv[1], title) if argv[0] == "make" else slug(title))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
