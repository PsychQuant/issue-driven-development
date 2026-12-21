#!/usr/bin/env python3
"""current_status_splice.py — join the Current Status block of idd-update to an issue body (#413).

    printf '%s\\n' "$BODY" | IDD_NEW_STATUS="$NEW_STATUS" python3 current_status_splice.py

stdin is the body; IDD_NEW_STATUS is the block Step 4 built (it begins with `---`). stdout is the new body.

The body is read with the CommonMark parser the plugin already pins (markdown-it-py, scripts/requirements-egress.txt),
not with a pattern of lines: a heading in a code block, an HTML block or an HTML comment is not a heading, and the
ways to write one are many (#413 verify). The anchor is the first level-2 heading whose text is `Current Status`.
What stands above it is kept verbatim, without the blank lines and the thematic break right above it; without an
anchor the whole body is kept. The two are joined with one blank line, so the last line of the body never becomes a
setext heading. A body with a carriage return outside CRLF, or with an HTML block in the part that is kept, is not
changed at all: where GitHub ends such a block cannot be told from CommonMark. The result is parsed again, and it is written only when the joined block is a level-2 heading
`Current Status` of its own, the only one, at the line where it was joined: otherwise (the body ends inside a code
block or an HTML comment, for example) nothing is printed.

An audit block that stands below the anchor is kept (#791): other skills append theirs to the end of the body, which is
below Current Status once the issue has one. It moves, its text unchanged, to above the new block, so the next run finds
the usual order. AUDIT_HEADINGS lists which blocks those are; every other `###` section below the anchor is status an
earlier run wrote and goes with it.

Exit: 0 printed · 3 the result would not hold the block as its own heading: nothing printed · 4 markdown-it-py is not
installed · 64 IDD_NEW_STATUS is empty.
"""
import os
import re
import sys

# The audit blocks IDD writes into an issue BODY, by the start of the heading text. Closed list, only these three, not to
# be extended by similarity: `Clarity Surface` (idd-clarify, idd-issue Step 4.6), `Linked-Context Siblings` (idd-issue
# Step 4.7), `Chain pre-flight` (idd-all-chain). The other audit blocks of IDD are written into comments.
AUDIT_HEADINGS = ("Clarity Surface", "Linked-Context Siblings", "Chain pre-flight")
ONE_LINE_COMMENT = re.compile(r"<!--(?!-?>)(?:(?!--)[^\n])*-->")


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


def audit_ranges(tokens, plain, anchor):
    """(start, end) of every audit block below the anchor, end exclusive: from its heading (level 3) to the next
    top-level heading of level 1 to 3, without the blank lines and the `---` that end it."""
    heads = [(tok.map[0], int(tok.tag[1]), tokens[i + 1].content.strip()) for i, tok in enumerate(tokens)
             if tok.type == "heading_open" and tok.level == 0 and tok.markup.startswith("#") and tok.map and tok.map[0] > anchor]
    rules = {tok.map[0] for tok in tokens if tok.type == "hr" and tok.level == 0 and tok.map}
    ranges = []
    for start, level, text in heads:
        if level != 3 or not text.startswith(AUDIT_HEADINGS):
            continue
        end = next((line for line, lvl, _ in heads if line > start and lvl <= 3), len(plain))
        while blank(plain[end - 1]) or (end - 1 in rules and plain[end - 1].strip(" \t") == "---"):
            end -= 1
        ranges.append((start, end))
    return ranges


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
    if "\r" in body.replace("\r\n", ""):
        # a CR that is not part of CRLF: the parser counts it as a line break and the lines below do not, so the two
        # would disagree on where the anchor is (#413 verify). Nothing is written; a person looks at the body.
        print("current_status_splice: the body has a carriage return that is not part of a CRLF line break — body not "
              "changed; a person looks at it", file=sys.stderr)
        return 3
    lines = body.split("\n")
    if lines and lines[-1] == "":
        lines.pop()   # the newline printf added
    plain = [l[:-1] if l.endswith("\r") else l for l in lines]   # parsed without CR; the lines kept are the original ones
    tokens = parse("\n".join(plain))
    # only the line idd-update writes, `## Current Status`, is an anchor; `## Current Status ##` or an indented one is
    # a person's heading
    anchors = [line for line, tag in headings(tokens) if tag == "h2" and plain[line] == "## Current Status"]
    if len(anchors) > 1:
        # which of them starts the status idd-update wrote cannot be told: what stands between them may be a person's
        # text, and taking the first would cut it (#413 verify)
        print("current_status_splice: the body has more than one `## Current Status` heading — body not changed; a "
              "person looks at it", file=sys.stderr)
        return 3
    m = anchors[0] if anchors else len(lines)
    if anchors and any(tok.type == "heading_open" and tok.level == 0 and tok.tag in ("h1", "h2") and tok.map
                       and tok.map[0] > m for tok in tokens):
        # the block idd-update writes holds `###` sections only: a top-level `#` or `##` heading after the anchor is a
        # person's text, and cutting at the anchor would remove it (#413 verify)
        print("current_status_splice: a `#` or `##` heading follows Current Status, so the end of the block idd-update "
              "wrote cannot be told — body not changed; a person looks at it", file=sys.stderr)
        return 3
    audits = audit_ranges(tokens, plain, m) if anchors else []
    if anchors:
        # the thematic break right above the heading goes with the old block: one the parser reads as a break, at
        # the top level, with only blank lines between it and the heading
        for tok in tokens:
            # only the `---` idd-update writes; a break a person wrote another way (`***`, `- - -`) is kept as it is
            if (tok.type == "hr" and tok.level == 0 and tok.map and tok.map[1] <= m and plain[tok.map[0]].strip(" \t") == "---"
                    and all(blank(plain[k]) for k in range(tok.map[1], m))):
                m = tok.map[0]
            # A setext underline right above is kept: from the body alone it cannot be told whether an older idd-update
            # joined it (`last line` + `---`) or a person wrote the heading, and removing it changes a person's text.
    while m > 0 and blank(plain[m - 1]):
        m -= 1
    head = lines[:m]
    for start, end in audits:
        head += ([""] if head else []) + lines[start:end]
    # HTML (<details>, <div>, a comment) in the part that is kept: GitHub's rendering of it does not follow CommonMark's
    # blocks (a blank line ends an html_block, not the <details> GitHub shows), so where it ends cannot be told here.
    # Nothing is written then: the only HTML IDD writes into a body is a one-line comment, and a person looks at one that has it (#413 verify).
    def html_in_kept(toks):
        for tok in toks:
            if tok.map and tok.map[0] >= m and not any(a <= tok.map[0] < b for a, b in audits):
                continue
            # a comment that is whole on one line ends there for GitHub too: `/idd-edit --correct` leaves such markers
            # (`<!-- idd:edit ... -->`) in a body, and they do not stop an update
            if tok.type == "html_block" and ONE_LINE_COMMENT.fullmatch(tok.content.strip()):
                continue
            if tok.type in ("html_block", "html_inline") or (tok.children and any(c.type == "html_inline" for c in tok.children)):
                return True
        return False
    if html_in_kept(tokens):
        print("current_status_splice: the part of the body above Current Status has HTML (<details>, <div>, a comment, in "
              "a block or inline) — body not changed, since where it ends cannot be told; a person looks at it", file=sys.stderr)
        return 3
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
