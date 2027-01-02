#!/usr/bin/env python3
"""open-corrections.py — which `### Proposed Corrections` of an issue has nobody dealt with yet? (#377)

`idd-verify`, `idd-diagnose`, `idd-implement` and `idd-reorganize` list a published statement that is wrong in a table in
their own comment. An unattended run only lists it, and nothing read the table afterwards: the wrong text stayed where it
was. `idd-close` Step 3.7 prints what this finds. It asks nothing and stops nothing.

usage:
  open-corrections.py --repo OWNER/REPO --issue N

A proposal is a row of the first table below a heading `Proposed Corrections` (outside a code fence; a table after it is
replacement text), in a comment by an OWNER, MEMBER or COLLABORATOR on the issue, or on a pull request that a
`## Verify (via PR #P)` comment of the issue points at (the first MAX_POINTERS; any other `## Verify (via …)` is said and
not followed). The same target and section listed again is one proposal, with the time of the newest row. Its Section cell
names a heading, or several with `、` between them, or the whole text (WHOLE, a closed list).

The table is in a comment that is not edited afterwards (a verify report must not be, #392), so the state is not
written into it but read from what happened later. Only these four states, and no fifth is inferred:
  applied    each section it names (or the whole text) holds the marker of an `/idd-edit --correct` made after the
             proposal, in a target whose author can write; or an errata comment for that target, or for the text of the
             issue a correction comment on the issue, was posted after it
  declined   a comment by an OWNER, MEMBER or COLLABORATOR, after the proposal, has the line
             `- 不採用：<target> <section> — <reason>` (idd-close writes it into the Closing Summary)
  not known  the target is not a comment or the body of what was read, or the row does not name a target; or its
             Section cell is neither a heading nor the whole text, or names a heading that the target does not have
  open       every other one
Two limits. A correction of a whole comment leaves its marker at the end of it, so it does not settle a proposal for one
section. An errata or a correction comment names no section, so one settles every earlier proposal for its target.

stdout, exit 0:
  proposed corrections of #N: none
  proposed corrections of #N: <all> — <a> applied, <d> declined, <o> open, <u> not known
      then `  - open: <target> <section> (proposed: <address of the comment>)` for each open one, and
      `  - not known: …` for each of those
  note: the proposed corrections of #N could not be read (<reason>)
`  - (…)` says what was not read. No text of a table is printed but its Target and Section cells.

Exit 2: a usage error, with nothing on stdout. Test override: IDD_GH_BIN (lib/gh_rest.py).
"""
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import commentauthor   # noqa: E402  whose comment counts
import gh_rest         # noqa: E402
import issueprs        # noqa: E402
import issuerefs       # noqa: E402  the lines outside code fences
from verifyhistory import POINTER_RE, opening   # noqa: E402

MAX_POINTERS = 5
TITLE_RE = re.compile(r"#{2,6}\s+Proposed Corrections\s*$")
HEADING_RE = re.compile(r"(#{1,6})\s+\S")
TARGET_RE = re.compile(r"(?:comment|issue):[1-9][0-9]*")
WHOLE = ("", "（整則）", "whole-comment")   # the Section cell of a proposal for the whole text; no other cell means it
DECLINED_RE = re.compile(r"\s*[-*]\s+不採用\s*[:：]\s*((?:comment|issue):[1-9][0-9]*(?![0-9]).*)$")
MARKER_RE = re.compile(r'<!-- idd:edit mode="correct" backup-id="(?:comment-[0-9]+|issue-[0-9]+-body)-([0-9]{8}T[0-9]{6}Z)[^"]*"[^>]*-->')
ERRATA_RE = re.compile(r"<!-- idd:comment type=errata [^>]*target-comment=([0-9]+)\s*-->")
CORRECTION_RE = re.compile(r"^\s*<!-- idd:comment type=correction\b[^>]*-->\s*$", re.MULTILINE)
OTHER_POINTER_RE = re.compile(r"^## Verify \(via (?!PR #[0-9])")


def body_of(thing):
    return thing["body"].replace("\r\n", "\n") if isinstance(thing.get("body"), str) else ""


def stamp(iso):
    """`2026-10-16T00:00:00Z` as the backup id of a correction writes it, so that the two compare."""
    return re.sub(r"[-:]", "", iso or "")


def tidy(cell):
    """The text of a table cell: `\\|` is a bar, a code span around the whole of it is dropped, blanks are one blank."""
    return re.sub(r"\s+", " ", cell.replace("\\|", "|").strip().strip("`").strip())


def rows(body):
    """(target or "", the Section cell) of every row of the first table below each `Proposed Corrections` heading."""
    here = table = False
    for line in issuerefs._outside_fences(body):
        if HEADING_RE.match(line):
            here, table = bool(TITLE_RE.match(line)), False
        if not here or not line.lstrip().startswith("|"):
            here = here and not table   # the table has ended: what follows is replacement text
            continue
        table = True
        cells = [tidy(c) for c in re.split(r"(?<!\\)\|", line.strip().strip("|"))]
        if len(cells) < 3 or cells[1].lower() == "target" or not cells[1].strip(":- "):
            continue   # the head of the table and the line below it
        yield (cells[1] if TARGET_RE.fullmatch(cells[1]) else ""), cells[2]


def headings(section):
    """The headings a Section cell names: none for the whole text; None when it is neither."""
    if section in WHOLE:
        return []
    names = [tidy(name) for name in re.split(r"、\s*(?=`?#{1,6}\s)", section)]
    return names if all(map(HEADING_RE.match, names)) else None


def label(target, section):
    """How a proposal is named in a line of this script and of the closing summary."""
    return f"{target} {section}".strip()


def declined(line, labels):
    """The one of `labels` that a line of a closing summary declines, or None. A heading can hold ` — ` too, so the
    longest one that fits is meant."""
    m = DECLINED_RE.match(line)
    text = tidy(m.group(1)).replace("`", "") + " — " if m else ""
    return max((x for x in labels if text.startswith(x.replace("`", "") + " — ")), key=len, default=None)


def region(body, section):
    """The part of `body` that belongs to the heading `section`, or all of it without one; "" when it is not there."""
    if not section:
        return body
    level, out, here = len(HEADING_RE.match(section).group(1)), [], False
    for line in issuerefs._outside_fences(body):
        head = HEADING_RE.match(line)
        if head and here and len(head.group(1)) <= level:
            break
        here = here or bool(head and tidy(line) == section)
        if here:
            out.append(line)
    return "\n".join(out)


def read(repo, n):
    """(the issue, the comments of the issue and of the pull requests it points at, what was not read)."""
    host, name = gh_rest.split_repo(repo)
    subj = gh_rest.subject(name)
    issue = gh_rest.api(f"repos/{name}/issues/{n}", host, "the issue", subj)
    if not isinstance(issue, dict):
        raise gh_rest.GhError("the issue is not the JSON expected")
    comments = gh_rest.pages(f"repos/{name}/issues/{n}/comments", "", host, "the comments", subj)
    pointed, unread = [], []
    for c in comments:
        m = POINTER_RE.match(opening(body_of(c)))
        if m and commentauthor.Rule().counts(c) and m.group(1) not in pointed + [str(n)]:
            pointed.append(m.group(1))
        if OTHER_POINTER_RE.match(opening(body_of(c))) and commentauthor.Rule().counts(c):
            unread.append("a verify pointer that names no pull request was not followed: " + issueprs.shown(c.get("html_url"), 300))
    for pr in pointed[:MAX_POINTERS]:
        try:
            comments = comments + [dict(c, on_pr=pr) for c in
                                   gh_rest.pages(f"repos/{name}/issues/{pr}/comments", "", host, "the comments", subj)]
        except gh_rest.GhError:
            unread.append(f"the comments of pull request #{pr} could not be read")
    if len(pointed) > MAX_POINTERS:
        unread.append(f"the comments of {len(pointed) - MAX_POINTERS} more pull requests the issue points at were not read")
    return issue, comments, unread


def run(repo, n):
    try:
        issue, comments, unread = read(repo, n)
    except gh_rest.GhError as exc:
        return [f"note: the proposed corrections of #{n} could not be read ({issueprs.shown(exc, 200)})"]
    ours = [c for c in comments if commentauthor.Rule().counts(c)]
    targets = {f"comment:{c.get('id')}": c for c in comments}
    targets[f"issue:{n}"] = issue
    proposed = {}
    for c in sorted(ours, key=lambda c: c.get("created_at") or ""):
        for k, (target, section) in enumerate(rows(body_of(c))):
            proposed[(target, section) if target else (c.get("id"), k)] = (target, section, c)
    labels = {label(target, section) for target, section, _ in proposed.values() if target}
    counts, lines = {"applied": 0, "declined": 0, "open": 0, "not known": 0}, []
    for target, section, where in proposed.values():
        at, thing, names = where.get("created_at") or "", targets.get(target), headings(section)
        later = [("\n".join(issuerefs._outside_fences(body_of(c))), c) for c in ours if (c.get("created_at") or "") > at]
        parts = [region(body_of(thing), name) for name in names or [""]] if thing is not None and names is not None else []
        fixed = parts and commentauthor.Rule().counts(thing) \
            and all(any(m > stamp(at) for m in MARKER_RE.findall(part)) for part in parts)
        answered = any(f"comment:{m}" == target for b, _ in later for m in ERRATA_RE.findall(b)) \
            or target == f"issue:{n}" and any(CORRECTION_RE.search(b) and not c.get("on_pr") for b, c in later)
        if fixed or answered:
            state = "applied"
        elif target and any(declined(line, labels) == label(target, section) for b, _ in later for line in b.split("\n")):
            state = "declined"
        else:
            state = "open" if parts and (not names or all(parts)) else "not known"
        counts[state] += 1
        if state in ("open", "not known"):
            what = label(target, issueprs.shown(section, 300)) if target else "a row without a target"
            lines.append(f"  - {state}: {what} (proposed: {issueprs.shown(where.get('html_url'), 300)})")
    extra = [f"  - ({text})" for text in unread]
    if not proposed:
        return [f"proposed corrections of #{n}: none"] + extra
    return [f"proposed corrections of #{n}: {len(proposed)} — " + ", ".join(f"{v} {k}" for k, v in counts.items())] + lines + extra


def main(argv):
    ok = len(argv) == 4 and argv[0] == "--repo" and argv[2] == "--issue" and re.fullmatch(r"[1-9][0-9]{0,8}", argv[3])
    if ok:
        try:
            gh_rest.split_repo(argv[1])
        except gh_rest.UsageError:
            ok = False
    if not ok:
        print("open-corrections: usage: open-corrections.py --repo OWNER/REPO --issue N", file=sys.stderr)
        return 2
    print("\n".join(run(argv[1], argv[3])))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
