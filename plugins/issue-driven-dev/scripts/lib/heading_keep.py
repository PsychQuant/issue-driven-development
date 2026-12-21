#!/usr/bin/env python3
"""heading_keep.py — the headings an issue-body edit would drop (#345).

`gh-egress.sh edit` overwrites the whole issue body. A body read that failed upstream left an empty variable, and
"" plus the Current Status block passed the empty-body floor (#275) and replaced a whole issue (#345). Before the REST
transport sends a new body, it reads the body it replaces and calls `lost(old, new)`; anything returned refuses the
edit (exit 18) unless the caller passed `--allow-heading-loss`.

What counts as a heading — a closed list, nothing else counts:
  1. ATX: after any leading spaces, tabs and blockquote markers (`>`), one to six `#` followed by a space, a tab or
     the end of the line. Key: the number of `#` and the text without a closing run of `#` and the spaces around it.
  2. setext: a line made only of `=` or only of `-` (spaces and tabs around them allowed, after the same blockquote
     markers), directly below a line that is not blank. Key: level 1 for `=`, 2 for `-`, and the text of the line above.
No Markdown parser decides that a heading-shaped line is "really" code or text: one inside a code block counts too.
When it cannot be told, the edit is refused, not let through.

Which part of the old body: the lines above the first line that reads exactly `## Current Status` (white space at its
end ignored). idd-update rebuilds that block on every run and its `###` sections change, so only what stands above it
must survive. Without such a line, the whole old body. Which part of the new body: all of it. Counted: a heading the
old part has twice must be in the new body twice.
"""
import re
from collections import Counter

QUOTE = re.compile(r"^[ \t]*(?:>[ \t]?)*")
ATX = re.compile(r"^(#{1,6})(?:[ \t]+(.*?))?[ \t]*$")
CLOSING = re.compile(r"(?:^|[ \t]+)#+[ \t]*$")
UNDERLINE = re.compile(r"^[ \t]*(=+|-+)[ \t]*$")
ANCHOR = "## Current Status"


def _lines(text):
    return (text or "").replace("\r\n", "\n").replace("\r", "\n").split("\n")


def headings(lines):
    """Counter of (level, text) for every heading of the closed list in `lines`."""
    found = Counter()
    prev = None
    for raw in lines:
        line = QUOTE.sub("", raw, count=1)
        m = ATX.match(line)
        if m:
            text = CLOSING.sub("", m.group(2) or "").strip()
            found[(len(m.group(1)), text)] += 1
        else:
            u = UNDERLINE.match(line)
            if u and prev is not None and prev.strip():
                found[(1 if u.group(1)[0] == "=" else 2, QUOTE.sub("", prev, count=1).strip())] += 1
        prev = raw
    return found


def kept_part(text):
    """The lines of `text` above the first `## Current Status` line (all of them when there is none)."""
    lines = _lines(text)
    for i, line in enumerate(lines):
        if line.rstrip() == ANCHOR:
            return lines[:i]
    return lines


def lost(old, new):
    """Headings above Current Status in `old` that `new` no longer has, each as it reads (`## Problem`), in order."""
    missing = headings(kept_part(old)) - headings(_lines(new))
    return [("#" * level + " " + text).rstrip() if text or level else "" for (level, text), n in missing.items()
            for _ in range(n)]
