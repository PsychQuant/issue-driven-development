#!/usr/bin/env python3
"""current_status_splice.py — join the Current Status block of idd-update to an issue body (#413).

    printf '%s\\n' "$BODY" | IDD_NEW_STATUS="$NEW_STATUS" python3 current_status_splice.py

    printf '%s\\n' "$BODY" | python3 current_status_splice.py phase      the phase of the block, for chain-outcome.sh (#891)

stdin is the body; IDD_NEW_STATUS is the block Step 4 built (it begins with `---`). stdout is the new body.

The body is read with the CommonMark parser the plugin already pins (markdown-it-py, scripts/requirements-egress.txt),
not with a pattern of lines: a heading in a code block, an HTML block or an HTML comment is not a heading, and the
ways to write one are many (#413 verify). The anchor is the first level-2 heading whose text is `Current Status`.
What stands above it is kept verbatim, without the blank lines and the thematic break right above it; without an
anchor the whole body is kept. The two are joined with one blank line, so the last line of the body never becomes a
setext heading. A body with a carriage return outside CRLF, or with an HTML block in the part that is kept, is not
changed at all: where GitHub ends such a block cannot be told from CommonMark. The one exception is a whole fold, as
idd-issue writes around the details of an issue (#352, folds below). The result is parsed again, and it is written only
when the joined block is a level-2 heading `Current Status` of its own, the only one, at the line where it was joined:
otherwise (the body ends inside a code block or an HTML comment, for example) nothing is printed.

An audit block that stands below the anchor is kept (#791): other skills append theirs to the end of the body, which is
below Current Status once the issue has one. It moves, its text unchanged, to above the new block, so the next run finds
the usual order. AUDIT_HEADINGS lists which blocks those are; every other `###` section below the anchor is status an
earlier run wrote and goes with it.

The block that is written carries a seal (#350): the line `<!-- idd:status sha256=… -->` right below its heading, a
digest of the block. A block whose digest still agrees with its seal is what idd-update wrote; one that does not agree,
or has none, was written or changed by something else. `/idd-all` reads it (scripts/diagnosis-resume.py): what a person
wrote below that heading is a change of the body, and an update by idd-update is not.

The next idd-update writes a new block in place of the old one, and what a person wrote there goes. When the seal of the
old block does not agree with it, a mark says so in the new one: `<!-- idd:status-changed sha256=… -->`, below the seal
and covered by it, with a digest of the block that went. Later updates keep that mark. A diagnosis made from a body with
the mark, or from the changed block itself, holds; one made before does not (body_digest there). A block without any
seal, as an older idd-update wrote it, leaves no mark: nothing tells its text from a person's.

The seal has no key. It shows that something else than idd-update changed the block; it does not show that nobody forged
it: who may edit the body can compute it again.

Exit: 0 printed · 3 the result would not hold the block as its own heading: nothing printed · 4 markdown-it-py is not
installed · 64 IDD_NEW_STATUS is empty. `phase`: 0 printed · 3 the body gives none (status_phase) · 4 as above.
"""
import hashlib
import os
import re
import sys

# The audit blocks IDD writes into an issue BODY, by the start of the heading text. Closed list, only these three, not to
# be extended by similarity: `Clarity Surface` (idd-clarify, idd-issue Step 4.6), `Linked-Context Siblings` (idd-issue
# Step 4.7), `Chain pre-flight` (idd-all-chain). The other audit blocks of IDD are written into comments.
AUDIT_HEADINGS = ("Clarity Surface", "Linked-Context Siblings", "Chain pre-flight")
SEAL_RE = re.compile(r"<!-- idd:status sha256=([0-9a-f]{64}) -->")
MARK_RE = re.compile(r"<!-- idd:status-changed sha256=([0-9a-f]{64}) -->")
PHASE_RE = re.compile(r"\*\*Phase\*\*: *([a-z-]+)(?!\S)")
ONE_LINE_COMMENT = re.compile(r"<!--(?!-?>)(?:(?!--)[^\n])*-->")
FOLD_OPEN = re.compile(r"<details>\n<summary>[^<>\n]+</summary>")   # #352: how the fold of an issue body or a Diagnosis opens
# a tag of an HTML block or line, for folds; a comment is matched first, so that a tag in it is none. One that is not closed goes
# to the end, as in a browser, and the name of a tag is taken whole: so a long text is read once, not from each of its places
HTML_TAG = re.compile(r"""<!--.*?(?:-->|\Z)|<(/?)([a-z][a-z0-9-]*)(?![a-z0-9-])(?:[^<>"']|"[^"]*"|'[^']*')*>""", re.IGNORECASE | re.DOTALL)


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


def block_top(tokens, plain, anchor):
    """The line where what stands above the anchor ends: without the blank lines and the `---` right above the heading.
    The break goes with the old block: one the parser reads as a break, at the top level, with only blank lines between
    it and the heading."""
    m = anchor
    for tok in tokens:
        # only the `---` idd-update writes; a break a person wrote another way (`***`, `- - -`) is kept as it is
        if (tok.type == "hr" and tok.level == 0 and tok.map and tok.map[1] <= m and plain[tok.map[0]].strip(" \t") == "---"
                and all(blank(plain[k]) for k in range(tok.map[1], m))):
            m = tok.map[0]
        # A setext underline right above is kept: from the body alone it cannot be told whether an older idd-update
        # joined it (`last line` + `---`) or a person wrote the heading, and removing it changes a person's text.
    while m > 0 and blank(plain[m - 1]):
        m -= 1
    return m


def add_above(body, text):
    """The body with `text` as a part of its own above the Current Status block, where every idd-update keeps it (#420).
    None when the body has no such block, or more than one, or a carriage return outside CRLF: nothing tells the place."""
    lines = body.split("\n")
    plain = [l[:-1] if l.endswith("\r") else l for l in lines]
    if "\r" in "".join(plain):
        return None
    tokens = parse("\n".join(plain))
    anchors = [line for line, tag in headings(tokens) if tag == "h2" and plain[line] == "## Current Status"]
    if len(anchors) != 1:
        return None
    m = block_top(tokens, plain, anchors[0])
    below = lines[m:] if m < len(plain) and blank(plain[m]) else [""] + lines[m:]
    return "\n".join(lines[:m] + ([""] if m else []) + text.split("\n") + below)


def text_digest(lines):
    """sha256 of lines of a body: without the white space that ends each line (a CR as well: the web editor of GitHub
    writes CRLF) and without the blank lines at the end. Neither is content."""
    return hashlib.sha256("\n".join(l.rstrip(" \t\r") for l in lines).rstrip("\n").encode("utf-8", "surrogatepass")).hexdigest()


def seal_line(line):
    return SEAL_RE.fullmatch(line.strip()) or MARK_RE.fullmatch(line.strip())


def folds(tokens):
    """(opening HTML block, closing HTML block, line of the `</details>`) of every whole fold (#352), the one reader of them:
    `<details>` and `<summary>…</summary>` on two lines and a blank line; below the text a line `</details>` and a blank line;
    both at the top level. Such a pair ends for GitHub where it ends here. A <details> between the two belongs to the text and
    needs a `</details>` of its own: as in a browser, a closing tag ends the last one opened. A tag in code is text."""
    found, opened = [], []
    for part in (part for tok in tokens for part in [tok] + (tok.children or []) if part.type in ("html_block", "html_inline")):
        for m in HTML_TAG.finditer(part.content):
            if (m.group(2) or "").lower() != "details":
                continue
            if not m.group(1):
                opened.append(part)
            elif opened:
                start, above = opened.pop(), part.content[:m.start()]
                alone = m.group() == "</details>" and blank(above.rpartition("\n")[2]) and not part.content[m.end():].strip()
                if not opened and alone and all(t.type == "html_block" and t.level == 0 for t in (start, part)) \
                        and FOLD_OPEN.fullmatch(start.content.strip()):
                    found.append((start, part, part.map[0] + above.count("\n")))
    return found


def status_block(tokens, plain, anchor):
    """The lines of the Current Status block at `anchor`, without the audit blocks that stand in it."""
    audits = audit_ranges(tokens, plain, anchor)
    return [plain[k] for k in range(anchor, len(plain)) if not any(a <= k < b for a, b in audits)]


def agrees(block):
    """Whether a block has its seal right below its heading, and the seal is the one of the block."""
    seal = SEAL_RE.fullmatch(block[1].strip()) if len(block) > 1 else None
    return bool(seal) and seal.group(1) == text_digest(block[:1] + block[2:])


def mark_for(block):
    """The lines that say, in the block written in place of this one, that a change by something else went with it: the
    mark this block has when its seal agrees, a new one when it has a seal or a mark that does not, else none."""
    if agrees(block):
        return block[2:3] if len(block) > 2 and MARK_RE.fullmatch(block[2].strip()) else []
    return ["<!-- idd:status-changed sha256=%s -->" % text_digest(block)] if any(map(seal_line, block)) else []


def sealed(status_lines, own, mark):
    """The status block with its seal right below the heading at `own`, and `mark` below that. The seal and the mark of an
    earlier block, copied along with the text, go."""
    head, rest = status_lines[:own + 1], status_lines[own + 1:]
    while rest and seal_line(rest[0]):
        rest = rest[1:]
    rest = mark + rest
    return head + ["<!-- idd:status sha256=%s -->" % text_digest(status_lines[own:own + 1] + rest)] + rest


def status_is_sealed(body):
    """True: the Current Status block of this body is as idd-update wrote it. False: it is not, or that cannot be told.
    None: the body has no such block. An audit block below the heading is not part of it (audit_ranges)."""
    plain = [l[:-1] if l.endswith("\r") else l for l in body.split("\n")]
    if "\r" in "".join(plain):
        return False
    tokens = parse("\n".join(plain))
    anchors = [line for line, tag in headings(tokens) if tag == "h2" and plain[line] == "## Current Status"]
    if len(anchors) != 1:
        return False if anchors else None
    return agrees(status_block(tokens, plain, anchors[0]))


def status_phase(body):
    """The phase the one Current Status block of this body names, or None: no such block or more than one, or not exactly one
    `**Phase**:` line in the text right below its heading, where idd-update writes it. What stands anywhere else in the body
    (the original text of the issue, a code block, a quote, a `###` section of the block) is not the phase (#891)."""
    plain = [l[:-1] if l.endswith("\r") else l for l in body.split("\n")]
    if "\r" in "".join(plain):
        return None
    tokens = parse("\n".join(plain))
    anchors = [line for line, tag in headings(tokens) if tag == "h2" and plain[line] == "## Current Status"]
    if len(anchors) != 1:
        return None
    found, below = [], False
    for i, tok in enumerate(tokens):
        if tok.type == "heading_open" and tok.level == 0:
            below = tok.map[0] == anchors[0]
        elif below and tok.type == "paragraph_open" and tok.level == 0:
            found += [m.group(1) for m in map(PHASE_RE.match, tokens[i + 1].content.split("\n")) if m]
    return found[0] if len(found) == 1 else None


def main():
    if sys.argv[1:] == ["phase"]:
        try:
            phase = status_phase(sys.stdin.read())
        except ImportError:
            return 4
        print(phase or "", end="\n" if phase else "")
        return 0 if phase else 3
    status = os.environ.get("IDD_NEW_STATUS", "")
    if not status.strip():
        print("current_status_splice: IDD_NEW_STATUS is empty", file=sys.stderr)
        return 64
    try:
        import markdown_it  # noqa: F401
    except ImportError:
        print("current_status_splice: markdown-it-py is not installed (scripts/requirements-egress.txt)", file=sys.stderr)
        return 4
    code, result = splice(sys.stdin.read(), status)
    if code == 0:
        sys.stdout.write(result)
    return code


def splice(body, status, marked=True):
    """(0, the new body), or (3, "") with the reason on stderr. `marked` False leaves out the mark of a change that goes
    with the old block: for a comparison only (diagnosis-resume.py), never for a body that is written."""
    if "\r" in body.replace("\r\n", ""):
        # a CR that is not part of CRLF: the parser counts it as a line break and the lines below do not, so the two
        # would disagree on where the anchor is (#413 verify). Nothing is written; a person looks at the body.
        print("current_status_splice: the body has a carriage return that is not part of a CRLF line break — body not "
              "changed; a person looks at it", file=sys.stderr)
        return 3, ""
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
        return 3, ""
    m = anchors[0] if anchors else len(lines)
    mark = mark_for(status_block(tokens, plain, m)) if anchors and marked else []
    if anchors and any(tok.type == "heading_open" and tok.level == 0 and tok.tag in ("h1", "h2") and tok.map
                       and tok.map[0] > m for tok in tokens):
        # the block idd-update writes holds `###` sections only: a top-level `#` or `##` heading after the anchor is a
        # person's text, and cutting at the anchor would remove it (#413 verify)
        print("current_status_splice: a `#` or `##` heading follows Current Status, so the end of the block idd-update "
              "wrote cannot be told — body not changed; a person looks at it", file=sys.stderr)
        return 3, ""
    audits = audit_ranges(tokens, plain, m) if anchors else []
    m = block_top(tokens if anchors else [], plain, m)
    head = lines[:m]
    for start, end in audits:
        head += ([""] if head else []) + lines[start:end]
    # HTML (<details>, <div>, a comment) in the part that is kept: GitHub's rendering of it does not follow CommonMark's
    # blocks (a blank line ends an html_block, not the <details> GitHub shows), so where it ends cannot be told here.
    # Nothing is written then, and a person looks at the body (#413 verify). The HTML IDD itself writes into a body is not
    # in the way: a one-line comment, and the whole fold around the details of the issue (#352).
    above = tokens[:next((i for i, tok in enumerate(tokens) if tok.map and tok.map[0] >= m), len(tokens))]
    whole = [part for start, end, _ in folds(above) if end.content.strip() == "</details>" for part in (start, end)]

    def html_in_kept(toks):
        for tok in toks:
            if any(tok is part for part in whole):
                continue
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
              "a block or inline) — body not changed, since where it ends cannot be told; a person looks at it. Only a whole "
              "fold is no obstacle: <details> and <summary>…</summary> on two lines, a blank line, text without HTML, "
              "</details> on a line of its own, a blank line", file=sys.stderr)
        return 3, ""
    status_lines = status.rstrip("\n").split("\n")
    own = next((i for i, l in enumerate(status_lines) if l.strip() == "## Current Status"), None)
    if own is not None:
        status_lines = sealed(status_lines, own, mark)
    result = head + ([""] if head else []) + status_lines
    at = [line for line, tag in headings(parse("\n".join(l[:-1] if l.endswith("\r") else l for l in result))) if tag == "h2"]
    if own is None or at != [len(head) + (1 if head else 0) + own]:
        print("current_status_splice: joined to this body, the block would not be a Current Status heading of its own "
              "(the body ends inside a code block or an HTML comment that is not closed, or holds another such heading "
              "that cannot be told apart)", file=sys.stderr)
        return 3, ""
    return 0, "\n".join(result)


if __name__ == "__main__":
    sys.exit(main())
