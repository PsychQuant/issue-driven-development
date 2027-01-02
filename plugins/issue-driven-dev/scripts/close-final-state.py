#!/usr/bin/env python3
"""close-final-state.py — files an issue's commits added first and deleted last (#324).

idd-close Step 1.6 asks whether a path named by a checked item was touched by a
commit of the issue. A file that one commit of the issue added and a later
commit of the same issue deleted was touched twice, so the item passed although
the file was gone. This helper lists those files.

    close-final-state.py --grep PATTERN [--cwd DIR] [--also COMMIT | --at COMMIT]

--also: the history of COMMIT is read beside HEAD's. --at: it is read instead of HEAD's (#918).

PATTERN goes to `git log -E --grep` unchanged, an extended regular expression: the
caller passes the pattern of scripts/issue-ref.py that it uses for the issue's other
commit queries (#348), so the commit set is the same one.

stdout, one line per file whose OLDEST change in those commits is an add and
whose NEWEST change is a delete, tab-separated:

    <sha of the deleting commit> TAB <path> TAB <new path when that commit renamed it, else empty>

Paths are spelled as `git -c core.quotepath=off log --name-only` spells them, so they
compare equal to the caller's list and to what a person writes (#818). git still quotes a
name with a tab, a line break, a quotation mark or a backslash.
A file that was only deleted, or added again after the delete, is not listed.

A merge commit that PATTERN selects is read by its diff against the first parent (#819):
what it changes is a change like any other, but an add in it does not make a file one the
issue added, because such a merge also brings in the files of other issues.

One query over all the commits, without a pathspec: a pathspec makes git simplify
history, and an add and a delete on a side branch that was merged with a merge
commit then disappear from the answer. Renames are turned off for that query, so
a rename is a delete of the old path and an add of the new one whatever
`diff.renames` says; the new path is looked up afterwards for the report only.
Signature output is turned off, so `log.showSignature` adds no lines.

Exit 0: the list is complete (it may be empty). Exit 2: usage. Exit 3: git
failed or printed a line this helper does not recognise; nothing is printed, so
a caller never reads a failed query as "nothing was deleted".
"""
import re
import subprocess
import sys

STATUSES = frozenset("ADMTUXB")
COMMIT_RE = re.compile(r"^([0-9a-f]{4,64})((?: [0-9a-f]{4,64})*)$")
PLAIN_NAMES = ["-c", "core.quotepath=off"]


def usage(msg):
    sys.stderr.write("close-final-state.py: %s\nusage: close-final-state.py --grep PATTERN [--cwd DIR] [--also COMMIT | --at COMMIT]\n" % msg)
    sys.exit(2)


def cannot(msg):
    sys.stderr.write("close-final-state.py: could not determine the final state: %s\n" % msg)
    sys.exit(3)


def parse_args(argv):
    grep = None
    cwd = None
    also = None
    at = "HEAD"
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("--grep", "--cwd", "--also", "--at"):
            if i + 1 >= len(argv):
                usage("%s needs a value" % arg)
            if arg == "--grep":
                grep = argv[i + 1]
            elif arg == "--also":   # a commit whose history is read beside HEAD's: the tip origin has (#779)
                also = argv[i + 1]
                if not re.fullmatch(r"[0-9a-f]{40,64}", also):
                    usage("--also takes a full commit id")
            elif arg == "--at":   # only what the default branch has, as fetched
                at = argv[i + 1]
                if not re.fullmatch(r"[0-9a-f]{40,64}", at):
                    usage("--at takes a full commit id")
            else:
                cwd = argv[i + 1]
            i += 2
        else:
            usage("unknown argument: %s" % arg)
    if grep is None or grep == "":
        usage("--grep is required and must not be empty")
    if cwd is not None and cwd == "":
        usage("--cwd must not be empty")
    if also and at != "HEAD":
        usage("--also and --at do not go together")
    return grep, cwd, also, at


def git(cwd, args):
    cmd = ["git"] + (["-C", cwd] if cwd else []) + args
    try:
        proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    except OSError as exc:
        cannot("git could not be run (%s)" % exc)
    if proc.returncode != 0:
        detail = proc.stderr.decode("utf-8", "replace").strip().splitlines()
        cannot("git %s exited %d%s" % (next(a for a in args if a[0] != "-" and "=" not in a), proc.returncode, (": " + detail[-1]) if detail else ""))
    return proc.stdout.decode("utf-8", "surrogateescape")


def changes_newest_first(cwd, grep, also=None, at="HEAD"):
    """[(sha, status, path, is a merge)] in the order git log prints them (newest first)."""
    # two tips: --topo-order prints the whole chain of one before the other, so an old add could look newest (#779)
    order = "--date-order" if also else "--topo-order"
    out = git(cwd, PLAIN_NAMES + ["log", "-E", "--grep=" + grep, order, "--no-renames", "--no-show-signature",
                                  "--diff-merges=first-parent", "--name-status", "--format=@%h %p", at] + ([also] if also else []) + ["--"])
    rows = []
    sha, merge = None, False
    for line in out.split("\n"):
        if line == "":
            continue
        if line.startswith("@"):
            commit = COMMIT_RE.match(line[1:].rstrip())   # a root commit has no parent
            if not commit:
                cannot("unexpected commit line")
            sha, merge = commit.group(1), len(commit.group(2).split()) > 1
            continue
        status, tab, path = line.partition("\t")
        if sha is None or tab != "\t" or status not in STATUSES or path == "" or "\t" in path:
            cannot("unexpected line in the git log output")
        rows.append((sha, status, path, merge))
    return rows


def renamed_to(cwd, sha, path):
    """The path SHA renamed PATH to, or '' (also when that cannot be read)."""
    cmd = ["git"] + (["-C", cwd] if cwd else []) + PLAIN_NAMES + ["show", "-M", "--diff-merges=first-parent", "--no-show-signature", "--diff-filter=R", "--name-status", "--format=", sha]
    try:
        proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    except OSError:
        return ""
    if proc.returncode != 0:
        return ""
    for line in proc.stdout.decode("utf-8", "surrogateescape").split("\n"):
        parts = line.split("\t")
        if len(parts) == 3 and parts[0].startswith("R") and parts[1] == path:
            return parts[2]
    return ""


def main(argv):
    grep, cwd, also, at = parse_args(argv)
    newest = {}  # path -> (sha, status) of its newest change
    oldest = {}  # path -> status of its oldest change in a commit that is no merge
    order = []
    for sha, status, path, merge in changes_newest_first(cwd, grep, also, at):
        if path not in newest:
            newest[path] = (sha, status)
            order.append(path)
        if not merge:
            oldest[path] = status
    lines = []
    for path in sorted(order):
        sha, status = newest[path]
        if status == "D" and oldest.get(path) == "A":
            lines.append("%s\t%s\t%s" % (sha, path, renamed_to(cwd, sha, path)))
    data = "".join(line + "\n" for line in lines)
    sys.stdout.buffer.write(data.encode("utf-8", "surrogateescape"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
