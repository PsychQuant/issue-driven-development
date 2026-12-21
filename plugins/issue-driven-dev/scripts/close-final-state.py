#!/usr/bin/env python3
"""close-final-state.py — files an issue's commits added first and deleted last (#324).

idd-close Step 1.6 asks whether a path named by a checked item was touched by a
commit of the issue. A file that one commit of the issue added and a later
commit of the same issue deleted was touched twice, so the item passed although
the file was gone. This helper lists those files.

    close-final-state.py --grep PATTERN [--cwd DIR]

PATTERN goes to `git log -E --grep` unchanged, an extended regular expression: the
caller passes the pattern of scripts/issue-ref.py that it uses for the issue's other
commit queries (#348), so the commit set is the same one.

stdout, one line per file whose OLDEST change in those commits is an add and
whose NEWEST change is a delete, tab-separated:

    <sha of the deleting commit> TAB <path> TAB <new path when that commit renamed it, else empty>

Paths are spelled as `git log --name-only` spells them in the same repository
(C-quoted when git quotes them), so they compare equal to the caller's list.
A file that was only deleted, or added again after the delete, is not listed.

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
SHA_RE = re.compile(r"^[0-9a-f]{4,64}$")


def usage(msg):
    sys.stderr.write("close-final-state.py: %s\nusage: close-final-state.py --grep PATTERN [--cwd DIR]\n" % msg)
    sys.exit(2)


def cannot(msg):
    sys.stderr.write("close-final-state.py: could not determine the final state: %s\n" % msg)
    sys.exit(3)


def parse_args(argv):
    grep = None
    cwd = None
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("--grep", "--cwd"):
            if i + 1 >= len(argv):
                usage("%s needs a value" % arg)
            if arg == "--grep":
                grep = argv[i + 1]
            else:
                cwd = argv[i + 1]
            i += 2
        else:
            usage("unknown argument: %s" % arg)
    if grep is None or grep == "":
        usage("--grep is required and must not be empty")
    if cwd is not None and cwd == "":
        usage("--cwd must not be empty")
    return grep, cwd


def git(cwd, args):
    cmd = ["git"] + (["-C", cwd] if cwd else []) + args
    try:
        proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    except OSError as exc:
        cannot("git could not be run (%s)" % exc)
    if proc.returncode != 0:
        detail = proc.stderr.decode("utf-8", "replace").strip().splitlines()
        cannot("git %s exited %d%s" % (args[0], proc.returncode, (": " + detail[-1]) if detail else ""))
    return proc.stdout.decode("utf-8", "surrogateescape")


def changes_newest_first(cwd, grep):
    """[(sha, status, path)] in the order git log prints them (newest first)."""
    out = git(cwd, ["log", "-E", "--grep=" + grep, "--topo-order", "--no-renames", "--no-show-signature", "--name-status", "--format=@%h"])
    rows = []
    sha = None
    for line in out.split("\n"):
        if line == "":
            continue
        if line.startswith("@"):
            sha = line[1:]
            if not SHA_RE.match(sha):
                cannot("unexpected commit line")
            continue
        status, tab, path = line.partition("\t")
        if sha is None or tab != "\t" or status not in STATUSES or path == "" or "\t" in path:
            cannot("unexpected line in the git log output")
        rows.append((sha, status, path))
    return rows


def renamed_to(cwd, sha, path):
    """The path SHA renamed PATH to, or '' (also when that cannot be read)."""
    cmd = ["git"] + (["-C", cwd] if cwd else []) + ["show", "-M", "--no-show-signature", "--diff-filter=R", "--name-status", "--format=", sha]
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
    grep, cwd = parse_args(argv)
    newest = {}  # path -> (sha, status) of its newest change
    oldest = {}  # path -> status of its oldest change
    order = []
    for sha, status, path in changes_newest_first(cwd, grep):
        if path not in newest:
            newest[path] = (sha, status)
            order.append(path)
        oldest[path] = status
    lines = []
    for path in sorted(order):
        sha, status = newest[path]
        if status == "D" and oldest[path] == "A":
            lines.append("%s\t%s\t%s" % (sha, path, renamed_to(cwd, sha, path)))
    data = "".join(line + "\n" for line in lines)
    sys.stdout.buffer.write(data.encode("utf-8", "surrogateescape"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
