#!/usr/bin/env python3
"""issue-last.py — the mechanical half of `/idd-issue last` (#775).

`/idd-issue last` gathers what was just discussed on one topic into ONE issue of type meeting; `/idd-issue last #N #M …`
does the same for the issues named. What belongs to the topic is the model's judgement. This helper holds what must
not be a judgement: which arguments select the mode, the marker that names a discussion issue and its sources, the
lookup that keeps a rerun from opening a second issue, and the check of the drafted text before anything is sent.
The procedure is in references/issue-last.md.

  issue-last.py args -- <the arguments /idd-issue was called with>
      JSON {"mode": "last" | "other" | "refuse", "sources": [N, ...], "reason": "..."} on stdout.
      Exit 0 for last and other, 1 for refuse.
  issue-last.py marker [--sources N ...]
      The marker line of a discussion issue, on stdout.
  issue-last.py sources --repo OWNER/REPO N [N ...]
      JSON {"read": [{number, title, state, url, pull_request}], "unreadable": [{number, reason}]}.
      Exit 0 when at least one source was read, 1 when none was (nothing to gather), 2 usage.
  issue-last.py find --repo OWNER/REPO [--sources N ...]
      JSON {"match": {...} | null, "candidates": [...], "closed": [...]}: the discussion issues of the repository
      (their marker, written by an account that can write). With --sources, `match` is the open issue whose sources
      are exactly these (the lowest number when several). Without, `match` is always null: whether a candidate is
      on the same topic is the model's judgement. Exit 0; 3 when the issues could not be read (nothing is created
      then: a second issue could not be ruled out); 2 usage.
  issue-last.py check --kind issue|comment --body-file FILE [--sources N ...] [--unreadable N ...]
      Exit 0 when the drafted text may be sent, 1 with one reason per line on stderr when not, 2 usage.

Reads GitHub through lib/ghread.py (REST; the test seam is the one of that file). Writes nothing to GitHub.
"""

import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
from ghread import TRUSTED, Stop, gh_json, gh_paginated  # noqa: E402

PREFIX = "issue-last: "
WORD = "last"
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
REF_RE = re.compile(r"^#?([1-9][0-9]*)$")
# One marker shape: `<!-- idd:last v=1 sources=61,77,103 -->`, or `sources=conversation` when no issue was named.
MARKER_RE = re.compile(r"^<!-- idd:last v=1 sources=(conversation|[1-9][0-9]*(?:,[1-9][0-9]*)*) -->$")
FENCE_RE = re.compile(r"^\s{0,3}(```|~~~)")
# The flags `last` takes, with a value each (closed list). Every other flag is refused by name.
VALUED = ("--target", "--mention", "--cwd", "--evidence")
# Flags of /idd-issue that take a value and cannot be combined with `last`: their value is not a positional argument.
OTHER_VALUED = ("--bundle-mode", "--parent", "--blocked-by", "--from-discussion", "--type")
NOT_YET = {"--open": "`--open` (every open issue of the repository) is not available: name the issues, `/idd-issue last #N #M`",
           "--draft": "`--draft` (a local preview) is not available"}
# The sections of a discussion issue, in order (closed list), and the four labels a statement carries.
ISSUE_SECTIONS = ("## Problem", "## Type", "## Coverage", "## Topics", "## Open decisions")
COMMENT_SECTIONS = ("## Coverage", "## Topics")
LABELS = ("**Verified**", "**AI suggestion**", "**Decided**", "**Open**")
HEADING_RE = re.compile(r"^(#{1,6})\s+(.*?)\s*$")
ITEM_RE = re.compile(r"^\s{0,3}(?:[-*+]|[0-9]+[.)])\s+\S")
INDENTED_RE = re.compile(r"^(?: {4}|\t)")
LABELLED_RE = re.compile(r"^\s{0,3}(?:(?:[-*+]|[0-9]+[.)])\s+)?(?:" + "|".join(re.escape(l) for l in LABELS) + ")")


class Usage(Exception):
    pass


def numbers(tokens, what):
    out = []
    for token in tokens:
        found = REF_RE.match(token)
        if not found:
            raise Usage(f"not an issue number in {what}: {token[:40]}")
        if int(found.group(1)) not in out:
            out.append(int(found.group(1)))
    return sorted(out)


def classify_args(argv):
    """(mode, sources, reason). `last` is the mode only when the first positional argument is exactly that word and
    every other positional argument is an issue number: `last login is slow` is a description, as it always was."""
    positionals, flags, i = [], [], 0
    while i < len(argv):
        arg = argv[i]
        if arg.startswith("--"):
            name = arg.split("=", 1)[0]
            separate = name in VALUED + OTHER_VALUED and "=" not in arg and i + 1 < len(argv) and not argv[i + 1].startswith("--")
            flags.append((name, "=" in arg or separate))
            i += 1 if separate else 0
        else:
            positionals.append(arg)
        i += 1
    if not positionals or positionals[0] != WORD:
        return "other", [], ""
    rest = positionals[1:]
    if any(not REF_RE.match(p) for p in rest):
        return "other", [], ""   # a description that starts with the word
    for name, has_value in flags:
        if name in NOT_YET:
            return "refuse", [], NOT_YET[name]
        if name not in VALUED:
            return "refuse", [], (f"`{name[:40]}` cannot be combined with `last`: it gathers one discussion into one issue "
                                  f"and takes only {', '.join(VALUED)}")
        if not has_value:
            return "refuse", [], f"`{name}` needs a value"
    return "last", numbers(rest, "the arguments"), ""


def cmd_args(argv):
    if not argv or argv[0] != "--":
        raise Usage("usage: issue-last.py args -- <arguments>")
    mode, sources, reason = classify_args(argv[1:])
    print(json.dumps({"mode": mode, "sources": sources, "reason": reason}))
    return 1 if mode == "refuse" else 0


def marker_line(sources):
    return "<!-- idd:last v=1 sources=%s -->" % (",".join(str(n) for n in sorted(set(sources))) if sources else "conversation")


def outside_code(text):
    """The lines of `text` that are not in a fenced code block (a fence runs to its closer, or to the end)."""
    fence = ""
    for line in (text or "").splitlines():
        mark = FENCE_RE.match(line)
        if mark:
            fence = "" if fence == mark.group(1) else (fence or mark.group(1))
            continue
        if not fence:
            yield line.rstrip("\r")


def marker_of(body):
    """The sources of the first marker line outside code: a sorted list of numbers, [] for `conversation`, or None
    when the body holds no marker."""
    for line in outside_code(body):
        if INDENTED_RE.match(line):   # four spaces or a tab: an indented code block, an example, not a marker
            continue
        found = MARKER_RE.match(line.strip())
        if found:
            value = found.group(1)
            return [] if value == "conversation" else sorted({int(n) for n in value.split(",")})
    return None


def take(argv, valued, listed):
    """Options of a subcommand: {flag: value} for `valued`, {flag: [values]} for `listed`, and the positionals."""
    opts, rest, i = {}, [], 0
    while i < len(argv):
        arg = argv[i]
        if arg in valued:
            if i + 1 >= len(argv):
                raise Usage(f"{arg} needs a value")
            opts[arg] = argv[i + 1]
            i += 2
        elif arg in listed:
            opts[arg] = []
            i += 1
            while i < len(argv) and not argv[i].startswith("--"):
                opts[arg].append(argv[i])
                i += 1
        elif arg.startswith("--"):
            raise Usage(f"unknown option {arg[:40]}")
        else:
            rest.append(arg)
            i += 1
    return opts, rest


def repo_of(opts):
    repo = opts.get("--repo", "")
    if not REPO_RE.match(repo):
        raise Usage("--repo must be OWNER/REPO")
    return repo


def cmd_marker(argv):
    opts, rest = take(argv, (), ("--sources",))
    if rest:
        raise Usage(f"unexpected argument {rest[0][:40]}")
    print(marker_line(numbers(opts.get("--sources", []), "--sources")))
    return 0


def cmd_sources(argv):
    opts, rest = take(argv, ("--repo",), ())
    repo, wanted = repo_of(opts), numbers(rest, "the sources")
    if not wanted:
        raise Usage("give at least one issue number")
    read, unreadable = [], []
    for n in wanted:
        try:
            issue = gh_json(["api", f"repos/{repo}/issues/{n}"], f"issue #{n}")
            if not isinstance(issue, dict) or "title" not in issue:
                raise Stop(f"could not read issue #{n}: GitHub's answer is not an issue")
        except Stop as exc:
            unreadable.append({"number": n, "reason": str(exc)[:300]})
            continue
        read.append({"number": n, "title": issue.get("title") or "", "state": str(issue.get("state") or "").lower(),
                     "url": issue.get("html_url") or "", "pull_request": "pull_request" in issue})
    print(json.dumps({"read": read, "unreadable": unreadable}, ensure_ascii=False))
    if not read:
        print(f"{PREFIX}none of the issues named could be read: there is nothing to gather, and no issue is created", file=sys.stderr)
        return 1
    return 0


def cmd_find(argv):
    opts, rest = take(argv, ("--repo",), ("--sources",))
    if rest:
        raise Usage(f"unexpected argument {rest[0][:40]}")
    repo = repo_of(opts)
    wanted = numbers(opts["--sources"], "--sources") if "--sources" in opts else None
    if wanted == []:
        raise Usage("--sources needs at least one issue number")
    try:
        items = gh_paginated(f"repos/{repo}/issues?state=all&per_page=100",
                             "[.[] | select(.pull_request | not) | {number, title, state, html_url, body, author_association}]",
                             "the issues of the repository")
    except Stop as exc:
        print(f"{PREFIX}{exc} — whether a discussion issue already exists is not known, so none is created", file=sys.stderr)
        return 3
    found = []
    for item in items:
        if item.get("author_association") not in TRUSTED:   # a marker written by an account that cannot write is not one
            continue
        sources = marker_of(item.get("body"))
        if sources is None:
            continue
        found.append({"number": item["number"], "title": item.get("title") or "", "url": item.get("html_url") or "",
                      "state": str(item.get("state") or "").lower(), "sources": sources})
    found.sort(key=lambda f: f["number"])
    is_open = [f for f in found if f["state"] == "open"]
    same = [f for f in found if wanted is not None and f["sources"] == wanted]
    match = next((f for f in same if f["state"] == "open"), None)
    print(json.dumps({"match": match, "candidates": is_open,
                      "closed": [f for f in same if f["state"] != "open"]}, ensure_ascii=False))
    return 0


def sections_of(lines):
    """[(heading line, [content lines])] for the level-2 headings, in order."""
    out = []
    for line in lines:
        found = HEADING_RE.match(line)
        if found and len(found.group(1)) == 2:
            out.append(("## " + found.group(2), []))
        elif out:
            out[-1][1].append(line)
    return out


def problems_of(kind, body, sources, unreadable):
    lines = list(outside_code(body))
    sections = sections_of(lines)
    names = [name for name, _ in sections]
    by_name = {}
    for name, content in sections:
        by_name.setdefault(name, content)
    out = []
    wanted = ISSUE_SECTIONS if kind == "issue" else COMMENT_SECTIONS
    for name in wanted:
        if name not in by_name:
            out.append(f"the section `{name}` is missing")
        elif not any(l.strip() for l in by_name[name]):
            out.append(f"the section `{name}` is empty")
    order = []
    for name in names:
        if name in wanted and name not in order:
            order.append(name)
    if len(order) == len(wanted) and order != list(wanted):
        out.append("the sections are not in the order " + ", ".join(wanted))
    if kind == "issue":
        if marker_of(body) is None:
            out.append("the marker line is missing (issue-last.py marker prints it)")
        elif marker_of(body) != sorted(sources):
            out.append("the marker line does not name the sources given: " + marker_line(sources))
        type_lines = [l.strip() for l in by_name.get("## Type", []) if l.strip()]
        if type_lines and type_lines[0] != "meeting":
            out.append("`## Type` must be `meeting`")
        if "## Open decisions" in by_name and not any(ITEM_RE.match(l) for l in by_name["## Open decisions"]):
            out.append("`## Open decisions` lists nothing to decide: without an open question no issue is created")
    topics = by_name.get("## Topics", [])
    topic_names, labelled = [], []   # by position: two topics of one name are two topics
    for line in topics:
        found = HEADING_RE.match(line)
        if found and len(found.group(1)) == 3:
            topic_names.append(found.group(2))
            labelled.append(False)
        elif topic_names and LABELLED_RE.match(line):   # a statement that starts with a label, not one that names it
            labelled[-1] = True
    if "## Topics" in by_name and any(l.strip() for l in topics):
        if not topic_names:
            out.append("`## Topics` has no `### <topic>` heading")
        for name, ok in zip(topic_names, labelled):
            if not ok:
                out.append(f"the topic `{name[:60]}` has no statement labelled " + ", ".join(LABELS))
    text = "\n".join(lines)
    for n in sources:
        if not re.search(r"(?:#|/issues/|/pull/)%d\b" % n, text):
            out.append(f"the source #{n} is not referred to")
    coverage = "\n".join(by_name.get("## Coverage", []))
    for n in unreadable:
        if not re.search(r"#%d\b" % n, coverage):
            out.append(f"`## Coverage` does not say that #{n} could not be read")
    return out


def cmd_check(argv):
    opts, rest = take(argv, ("--kind", "--body-file"), ("--sources", "--unreadable"))
    if rest:
        raise Usage(f"unexpected argument {rest[0][:40]}")
    kind = opts.get("--kind", "")
    if kind not in ("issue", "comment"):
        raise Usage("--kind must be issue or comment")
    if "--body-file" not in opts:
        raise Usage("--body-file is needed")
    sources = numbers(opts.get("--sources", []), "--sources")
    unreadable = numbers(opts.get("--unreadable", []), "--unreadable")
    try:
        with open(opts["--body-file"], encoding="utf-8") as handle:
            body = handle.read()
    except (OSError, UnicodeDecodeError) as exc:
        print(f"{PREFIX}could not read the body file: {exc}", file=sys.stderr)
        return 1
    problems = problems_of(kind, body, sources, unreadable)
    for problem in problems:
        print(PREFIX + problem, file=sys.stderr)
    return 1 if problems else 0


def main(argv):
    commands = {"args": cmd_args, "marker": cmd_marker, "sources": cmd_sources, "find": cmd_find, "check": cmd_check}
    try:
        if not argv or argv[0] not in commands:
            raise Usage("usage: issue-last.py args|marker|sources|find|check …")
        return commands[argv[0]](argv[1:])
    except Usage as exc:
        print(f"{PREFIX}{exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
