#!/usr/bin/env python3
"""current_status_splice.py — join the Current Status block of idd-update to an issue body (#413).

    printf '%s\\n' "$BODY" | IDD_NEW_STATUS="$NEW_STATUS" python3 current_status_splice.py

stdin is the body; IDD_NEW_STATUS is the block Step 4 built (it begins with `---`). stdout is the new body.

The body is read with the CommonMark parser the plugin already pins (markdown-it-py, scripts/requirements-egress.txt),
not with a pattern of lines: a heading in a code block, an HTML block or an HTML comment is not a heading, and the
ways to write one are many (#413 verify). The anchor is the first level-2 heading whose text is `Current Status`.
What stands above it is kept verbatim, without the blank lines and the thematic break right above it; without an
anchor the whole body is kept. The two are joined with one blank line, so the last line of the body never becomes a
setext heading. The result is parsed again, and it is written only when the joined block is a level-2 heading
`Current Status` of its own, the only one, at the line where it was joined: otherwise (the body ends inside a code
block or an HTML comment, for example) nothing is printed.

Exit: 0 printed · 3 the result would not hold the block as its own heading: nothing printed · 4 markdown-it-py is not
installed · 64 IDD_NEW_STATUS is empty.
"""
import os
import sys


def parse(text):
    from markdown_it import MarkdownIt
    return MarkdownIt("commonmark").enable("table").parse(text)


def blank(line):
    """A blank line as CommonMark reads one: spaces and tabs only (a no-break space is text)."""
    return line.strip(" \t") == ""


def headings(tokens):
    """(line, tag) of every heading of the document itself whose text is Current Status: not one in a quote or a list
    (level 0 only), and not one in a code block, an HTML block or a comment (those are not headings at all)."""
    found = []
    for i, tok in enumerate(tokens):
        # ATX only (`## Current Status`, the form idd-update writes): a setext one with that text is text a person wrote
        if tok.type == "heading_open" and tok.level == 0 and tok.markup.startswith("#") and tok.map and i + 1 < len(tokens):
            if tokens[i + 1].type == "inline" and tokens[i + 1].content.strip() == "Current Status":
                found.append((tok.map[0], tok.tag))
    return found


def main():
    status = os.environ.get("IDD_NEW_STATUS", "")
    if not status.strip():
        print("current_status_splice: IDD_NEW_STATUS is empty", file=sys.stderr)
        return 64
    try:
        import markdown_it  # noqa: F401
    except ImportError:
        print("current_status_splice: markdown-it-py is not installed (scripts/requirements-egress.txt)", file=sys.stderr)
        return 4
    body = sys.stdin.read()
    lines = body.split("\n")
    if lines and lines[-1] == "":
        lines.pop()   # the newline printf added
    plain = [l[:-1] if l.endswith("\r") else l for l in lines]   # parsed without CR; the lines kept are the original ones
    tokens = parse("\n".join(plain))
    anchors = [line for line, tag in headings(tokens) if tag == "h2"]
    m = anchors[0] if anchors else len(lines)
    if anchors:
        # the thematic break right above the heading goes with the old block: one the parser reads as a break, at
        # the top level, with only blank lines between it and the heading
        for tok in tokens:
            if tok.type == "hr" and tok.level == 0 and tok.map and tok.map[1] <= m and all(blank(plain[k]) for k in range(tok.map[1], m)):
                m = tok.map[0]
            # an older idd-update joined `last line` + `---` and CommonMark reads the two as a setext heading: only its
            # underline goes, and the line above it is kept (#413)
            elif (tok.type == "heading_open" and tok.level == 0 and tok.markup == "-" and tok.map and tok.map[1] <= m
                  and plain[tok.map[1] - 1] == "---" and all(blank(plain[k]) for k in range(tok.map[1], m))):
                m = tok.map[1] - 1
    while m > 0 and blank(plain[m - 1]):
        m -= 1
    head = lines[:m]
    status_lines = status.rstrip("\n").split("\n")
    result = head + ([""] if head else []) + status_lines
    at = [line for line, tag in headings(parse("\n".join(l[:-1] if l.endswith("\r") else l for l in result))) if tag == "h2"]
    own = next((i for i, l in enumerate(status_lines) if l.strip() == "## Current Status"), None)
    if own is None or at != [len(head) + (1 if head else 0) + own]:
        print("current_status_splice: joined to this body, the block would not be a Current Status heading of its own "
              "(the body ends inside a code block or an HTML comment that is not closed, or holds another such heading "
              "that cannot be told apart)", file=sys.stderr)
        return 3
    sys.stdout.write("\n".join(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
