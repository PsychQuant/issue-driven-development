"""diagnosis.py — which comment is the Diagnosis of an issue, and whose Diagnosis counts (#458, #444).

One definition for every reader: the actionability gate of idd-list, idd-all, idd-implement and idd-plan, the
type reads of idd-all and idd-close (through scripts/latest-diagnosis.py), and the close stage (ghread.py).

The heading. A comment is a Diagnosis when one of its lines is the heading `## Diagnosis`: up to three leading
blanks (CommonMark), then exactly `## Diagnosis`, then nothing but blanks, or one note in parentheses and nothing
but blanks (`## Diagnosis (re-run after clarification)`, half- or full-width; the note is closed, and may hold
pairs of parentheses of its own, one level deep). A heading that goes on with another word is a different heading:
`## Diagnosis Decisions`, `## Diagnosis Update`, `## Diagnosis: …`, `## Diagnosis-readiness`, `## Diagnosis (Step 4)
Decisions`.
Before #458 every reader matched the prefix, so a `## Diagnosis Decisions (Step 4 confirmation)` comment posted
after the Diagnosis was read in its place and the gate answered complexity-missing.

A heading inside a fenced code block is text (#819): a comment that shows how a Diagnosis is written is not one. A
fence is read as CommonMark has it: at most three leading blanks, then three or more backticks (with no further
backtick on the line) or tildes; a line that holds only the same character, at least as many of them, closes it, and
one that is never closed runs to the end. A fence that opens on the line of a list marker (`- ```markdown`) belongs to
the list item: it also ends at the first line that is not indented to the item's text.

The author. A Diagnosis counts when its author can write to the repository (author_association OWNER, MEMBER or
COLLABORATOR: on a public repository anyone can comment), or is the account running the pipeline (#444): on a
repository that account cannot write to, its own Diagnosis has the association NONE. Nobody else can post under
that login. These are the only two ways; nothing else about a comment makes it trusted.
"""

import re

TRUSTED = ("OWNER", "MEMBER", "COLLABORATOR")
NOTE = r"[(（](?:[^()（）\r\n]|[(（][^()（）\r\n]*[)）])*[)）]"
HEADING_RE = re.compile(r"(?m)^[ ]{0,3}## Diagnosis[ \t]*(?:" + NOTE + r"[ \t]*)?\r?$")

FENCE_RE = re.compile(r"^(?P<item> {0,3}(?:(?:[-*+]|[0-9]{1,9}[.)]) {1,4})+| {0,3})(?P<mark>`{3,}(?=[^`]*$)|~{3,})(?P<info>.*)$")


def is_diagnosis(body):
    fence, indent = "", 0   # the open fence, and how far the text of its list item is indented
    for line in (body or "").split("\n"):
        if fence and line.strip() and len(line) - len(line.lstrip(" ")) < indent:
            fence = ""      # the list item ended, and its fence with it
        mark = FENCE_RE.match(line[indent:] if fence else line)
        if fence:
            if (mark and not mark.group("item").strip() and mark.group("mark")[0] == fence[0]
                    and len(mark.group("mark")) >= len(fence) and not mark.group("info").strip()):
                fence = ""
        elif mark:
            fence, indent = mark.group("mark"), len(mark.group("item")) if mark.group("item").strip() else 0
        elif HEADING_RE.match(line):
            return True
    return False


def association(comment):
    """The author's association, under the REST name, the porcelain name, or ghread's."""
    for key in ("author_association", "authorAssociation", "assoc"):
        if isinstance(comment.get(key), str):
            return comment[key]
    return ""


def login(comment):
    """The author's login: `login`, or the REST `user.login`, or the porcelain `author.login`."""
    if isinstance(comment.get("login"), str):
        return comment["login"]
    for key in ("user", "author"):
        who = comment.get(key)
        if isinstance(who, dict) and isinstance(who.get("login"), str):
            return who["login"]
    return ""


def latest(comments, operator=None):
    """(body of the newest trusted Diagnosis or "", how many Diagnosis comments were left out as untrusted).

    `operator` is the login of the account running the pipeline, or a function that returns it (called at most
    once, and only when some Diagnosis comment is by an author who cannot write), or None."""
    found, ignored, me = "", 0, None
    for c in comments:
        body = c.get("body") or ""
        if not is_diagnosis(body):
            continue
        if association(c) in TRUSTED:
            found = body
            continue
        if me is None:
            me = (operator() if callable(operator) else operator) or ""
        who = login(c)
        if me and who and who.lower() == me.lower():
            found = body
        else:
            ignored += 1
    return found, ignored
