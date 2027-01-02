#!/usr/bin/env python3
"""tracker-check.py — is this issue a tracker? (#357)

A tracker lists the issues that carry the work (the Epic of `idd-issue --bundle-mode`, a north-star roadmap). It is
never diagnosed, implemented or verified; it is closed after its children are. The skills that start work ask this
script before they make anything, and stop when the answer is not "no". The rule itself is in lib/tracker.py.

  tracker-check.py check --repo OWNER/REPO N [N ...]
      One line per issue on stdout. Exit codes (closed list):
        0  none of the issues is a tracker
        3  at least one is a tracker, and every issue was read
        1  an issue could not be read (the reason is on stderr); the caller stops, as for 3
        2  usage error; nothing was read from GitHub
      For a tracker the line also counts its children: the task-list entries of its body that start with an
      issue number (`- [ ] #12`), outside code blocks and HTML comments. When every child is closed it says the tracker can be closed.

  tracker-check.py children --repo OWNER/REPO N
      The open children of tracker N, one number per line, in the order its body lists them (what the chain queues
      for a tracker root). A closed child is left out; a child that cannot be read is left out and named on stderr.
      Exit 0; 1 when N itself cannot be read; 2 usage.

  tracker-check.py epic-body --count N --mode ordered|unordered
      The body of the Epic the bundle handler creates, on stdout: the Phase line first, `## Children` last
      (the --parent handler appends the children under it). Exit 2 for fewer than two items or another mode.

Reads GitHub through lib/ghread.py (REST; the test seam is the one of that file).
"""

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import tracker  # noqa: E402
from ghread import Stop, html_root, issue_view  # noqa: E402

PREFIX = "tracker-check: "
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
NUMBER_RE = re.compile(r"^[1-9][0-9]*$")
CHILD_RE = re.compile(r"^\s{0,3}[-*+]\s+\[[ xX]\]\s+#([1-9][0-9]*)\b")
FENCE_RE = re.compile(r"^\s{0,3}(```|~~~)")
MODES = ("ordered", "unordered")
CHILD_LIMIT = 100   # more task-list entries than this are not looked up; the line says so


class Usage(Exception):
    pass


def uncommented(line, inside):
    """(the line without its HTML comments, whether a comment goes on in the next line). `<!--` in a code span is text."""
    out = ""
    while line:
        if inside:
            end = line.find("-->")
            if end < 0:
                return out, True
            line, inside = line[end + 3:], False
            continue
        m = re.search(r"(`+)(?!`).*?(?<!`)\1(?!`)|<!--", line)
        if not m:
            return out + line, False
        out += line[:m.end()] if m.group(1) else line[:m.start()]
        line, inside = line[m.end():], not m.group(1)
    return out, inside


def children_of(body):
    """The issue numbers of the task-list entries that start with one, in order, without repeats. Only what a reader of the
    issue sees counts: code blocks are skipped (a fence runs to its closer, or to the end of the body), and so are HTML
    comments (#457; one that is not closed runs to the end of the body)."""
    out, fence, hidden = [], "", False
    for line in (body or "").splitlines():
        if not fence:
            line, hidden = uncommented(line, hidden)
        mark = FENCE_RE.match(line)
        if mark:
            fence = "" if fence == mark.group(1) else (fence or mark.group(1))
            continue
        if fence:
            continue
        found = CHILD_RE.match(line)
        if found and int(found.group(1)) not in out:
            out.append(int(found.group(1)))
    return out


def child_states(repo, numbers):
    """{number: 'open' | 'closed' | 'unknown'} — a child that cannot be read is unknown, never closed."""
    states = {}
    for n in numbers:
        try:
            state = str(issue_view(repo, n).get("state") or "").lower()
        except Stop:
            state = ""
        states[n] = state if state in ("open", "closed") else "unknown"
    return states


def refs(numbers):
    return ", ".join(f"#{n}" for n in numbers)


def answer(repo, n):
    """(is_tracker, line) for one issue; Stop when it cannot be read."""
    issue = issue_view(repo, n)
    if not isinstance(issue, dict) or "labels" not in issue:
        raise Stop(f"could not read issue #{n}: GitHub's answer is not an issue")
    labels = [(l or {}).get("name") or "" for l in issue.get("labels") or []]
    why = tracker.signal(labels, "")
    if not why:   # the label decides without the rendering; the Phase line needs it
        root = html_root(issue.get("body_html"), issue.get("body") or "")
        why = tracker.signal(labels, tracker.phase_of(root))
    if not why:
        return False, f"#{n} is not a tracker"
    line = (f"#{n} is a tracker ({why}): it is not diagnosed, implemented or verified, "
            "and the issues it lists carry the work.")
    kids = children_of(issue.get("body"))
    if kids:
        looked, rest = kids[:CHILD_LIMIT], kids[CHILD_LIMIT:]
        states = child_states(repo, looked)
        closed = [k for k in looked if states[k] == "closed"]
        still = [k for k in looked if states[k] == "open"]
        unknown = [k for k in looked if states[k] == "unknown"]
        line += f" {len(closed)} of {len(kids)} children closed"
        line += f" (open: {refs(still)})" if still else ""
        line += f" (state unknown: {refs(unknown)})" if unknown else ""
        line += f" ({len(rest)} more were not looked up)" if rest else ""
        line += "."
        if len(closed) == len(kids) and str(issue.get("state") or "").lower() == "open":
            line += f" Every child is closed: the tracker can be closed with /idd-close #{n}."
    return True, line


def parse(argv):
    """(repo, issue numbers as text) of `--repo OWNER/REPO N [N ...]`; Usage for anything else."""
    repo, numbers, i = None, [], 0
    while i < len(argv):
        if argv[i] == "--repo":
            if i + 1 >= len(argv):
                raise Usage("--repo needs a value")
            repo, i = argv[i + 1], i + 2
            continue
        if argv[i].startswith("--repo="):
            repo = argv[i][len("--repo="):]
        elif argv[i].startswith("-"):
            raise Usage(f"unknown option {argv[i][:40]}")
        else:
            numbers.append(argv[i].lstrip("#") if argv[i].startswith("#") else argv[i])
        i += 1
    if not repo or not REPO_RE.match(repo):
        raise Usage("--repo must be OWNER/REPO")
    if not numbers:
        raise Usage("give at least one issue number")
    for n in numbers:
        if not NUMBER_RE.match(n):
            raise Usage(f"not an issue number: {n[:40]}")
    return repo, numbers


def cmd_children(argv):
    repo, numbers = parse(argv)
    if len(numbers) != 1:
        raise Usage("children takes one issue number")
    try:
        issue = issue_view(repo, int(numbers[0]))
    except Stop as exc:
        print(f"{PREFIX}#{numbers[0]} could not be read: {exc}", file=sys.stderr)
        return 1
    kids = children_of(issue.get("body") if isinstance(issue, dict) else "")[:CHILD_LIMIT]
    states = child_states(repo, kids)
    unknown = [k for k in kids if states[k] == "unknown"]
    if unknown:
        print(f"{PREFIX}left out, their state could not be read: {refs(unknown)}", file=sys.stderr)
    for k in kids:
        if states[k] == "open":
            print(k)
    return 0


def cmd_check(argv):
    repo, numbers = parse(argv)
    found, failed = False, False
    for n in numbers:
        try:
            is_tracker, line = answer(repo, int(n))
        except Stop as exc:
            failed = True
            print(f"{PREFIX}#{n} could not be read, so it is not known whether it is a tracker: {exc}", file=sys.stderr)
            continue
        found = found or is_tracker
        print(PREFIX + line)
    return 1 if failed else (3 if found else 0)


def epic_body(count, mode):
    return "\n".join([
        "**Phase**: tracking",
        "",
        f"Tracker for a {count}-item bundle ({mode}). This issue lists the children and, for an ordered bundle, "
        "the order they are done in. It is not diagnosed, implemented or verified: each child runs its own "
        "lifecycle, and this issue is closed after every child is closed.",
        "",
        "To count progress across issues, use a milestone; a tracker carries what a milestone cannot: the "
        "reasoning and the order.",
        "",
        "## Children",
    ]) + "\n"


def cmd_epic_body(argv):
    opts, i = {}, 0
    while i < len(argv):
        if argv[i] in ("--count", "--mode") and i + 1 < len(argv):
            opts[argv[i]] = argv[i + 1]
            i += 2
        else:
            raise Usage(f"unexpected argument {argv[i][:40]}")
    count, mode = opts.get("--count", ""), opts.get("--mode", "")
    if not NUMBER_RE.match(count) or int(count) < 2:
        raise Usage("--count must be 2 or more: a bundle has at least two items")
    if mode not in MODES:
        raise Usage("--mode must be ordered or unordered")
    sys.stdout.write(epic_body(int(count), mode))
    return 0


def main(argv):
    commands = {"check": cmd_check, "children": cmd_children, "epic-body": cmd_epic_body}
    try:
        if not argv or argv[0] not in commands:
            raise Usage("usage: tracker-check.py check --repo OWNER/REPO N [N ...] | children --repo OWNER/REPO N | "
                        "epic-body --count N --mode ordered|unordered")
        return commands[argv[0]](argv[1:])
    except Usage as exc:
        print(f"{PREFIX}{exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
