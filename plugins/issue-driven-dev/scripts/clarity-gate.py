#!/usr/bin/env python3
"""clarity-gate.py — the reader behind `/idd-diagnose` Step 0.5 (spec idd-diagnose-clarity-gate; #135, #137, #322).

    clarity-gate.py --issue N  < issue body
    clarity-gate.py --check-block  < the block /idd-clarify is about to add (#343)

Reads the issue body on stdin, finds every `### Clarity Surface` block and decides whether the diagnosis may start.

Stdout, one line (every field is from a closed set or a count):
    clarity #N: VERDICT=proceed|refuse BLOCK=yes|no SURFACED=a DEFERRED_LEGACY=b DEFERRED_AUTO=c UNRECOGNISED=d
Stderr: the refusal (a row it names carries its number over the whole body, the one `/idd-clarify --status` takes: as
clarity-rows.py counts, #422), or the line about auto-deferred rows, or the line about a body without a block.
Exit: 0 proceed · 1 refuse · 2 usage.

--check-block: is every row of the new block one that the readers understand? Exit 0 (nothing printed) when the text is one
block with one table, with a Type and a Status column and at least one row, each Type is exactly terminology, ambiguity,
missing-context or (none), and each Status one of the five values below. Else exit 1, with one line for each fault on
stderr. A row with another Type or Status was written as it came, and the readers then misread it.

What is read:
  - Lines inside a fenced code block are dropped first: a block that is only shown as an example is no block (#181).
    A fence is read as CommonMark has it: at most three leading blanks, then three or more backticks (with no further
    backtick on the line) or tildes; it is closed by a line that holds only the same character, at least as many of
    them. A fence still open at the end of the body that holds a `### Clarity Surface` heading, or rows of a block
    that was open, counts as one UNRECOGNISED row: whether those rows are an example is not known.
  - A block starts at a line that begins with `### Clarity Surface` and ends before the next heading of level 1 to 3
    (#322: `## Current Status` usually follows, and a table there is not a clarity table).
  - A table is a run of lines that hold a `|` (a leading one is optional in Markdown). Its header is the row directly
    above the first separator row of the run; what is above the header is not part of the table. The Status column is the header cell that reads `Status`, the Reason column the one that reads `Reason`.
  - In a table with a Status column every row is judged by its Status cell. The five values, a closed list, are
    surfaced, deferred, resolved, dismissed and passed, exactly as spelled, alone or followed by a space and more
    text (`resolved @ <time> (reason: …)`). Any other cell, an empty one and a row too short to have one are
    UNRECOGNISED and count as unresolved: before #322 they matched neither grep and read as resolved.
  - The first table with a header, when that header has no Status column, cannot be judged: each of its rows is UNRECOGNISED.
  - A deferred row is AUTO when its reason is exactly the registered literal (rules/append-vs-modify.md, Reason
    pattern registry), and LEGACY otherwise. The reason is the cell of the Reason column, or the cell after the
    Status cell when the header has no Reason column.
  - Any other row of the block (a row without a header, a later table without a Status column) counts only when one
    of its cells is exactly `surfaced` or `deferred`, as the greps before #322 did.

refuse: SURFACED + DEFERRED_LEGACY + UNRECOGNISED > 0. AUTO rows alone proceed, with a line on stderr.
"""
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
from clarity import VALUES, value_of  # noqa: E402  scripts/lib/clarity.py, shared with the close stage (#835)

TYPES = ("terminology", "ambiguity", "missing-context", "(none)")   # what /idd-clarify writes
AUTO_REASON = "unattended-auto-Step-4.6-deferred"
HEADING = "### Clarity Surface"
BLOCK_END = re.compile(r"^(#|##|###) ")
FENCE = re.compile(r"^ {0,3}(`{3,}(?=[^`]*$)|~{3,})(.*)$")
SEPARATOR_CELL = re.compile(r"^:?-+:?$")
CELL_SPLIT = re.compile(r"(?<!\\)\|")


def usage(msg):
    print(f"clarity-gate.py: {msg}", file=sys.stderr)
    print("usage: clarity-gate.py --issue N  < issue body", file=sys.stderr)
    sys.exit(2)


def shown(text, limit=60):
    """Text of the issue body, made safe for one line of a message."""
    text = "".join(ch if ch.isprintable() else "?" for ch in text)
    return text if len(text) <= limit else text[:limit] + "…"


def cells_of(line):
    line = line.strip()
    if line.startswith("|"):
        line = line[1:]
    if line.endswith("|") and not line.endswith("\\|"):
        line = line[:-1]
    return [c.strip() for c in CELL_SPLIT.split(line)]


def is_separator(line):
    cells = cells_of(line)
    return bool(cells) and all(SEPARATOR_CELL.match(c) for c in cells)


def header_name(cell):
    return cell.strip("*_` \t").lower()


def blocks_of(body):
    """(the lines of every Clarity Surface block, fenced lines dropped; the line number of a fence that is never
    closed and holds a Clarity Surface heading or rows of an open block, or None)."""
    out, cur = [], None
    fence, opened, hides = "", 0, False   # the marker of the open fence, its line, whether it holds something to judge
    for k, line in enumerate(body.replace("\r\n", "\n").replace("\r", "\n").split("\n"), 1):
        mark = FENCE.match(line)
        if fence:
            if mark and mark.group(1)[0] == fence[0] and len(mark.group(1)) >= len(fence) and not mark.group(2).strip():
                fence = ""
            elif line.startswith(HEADING) or (cur is not None and CELL_SPLIT.search(line)):
                hides = True
            continue
        if mark:
            fence, opened, hides = mark.group(1), k, False
            continue
        if line.startswith(HEADING):
            cur = []
            out.append(cur)
            continue
        if cur is not None and BLOCK_END.match(line):
            cur = None
        if cur is not None:
            cur.append(line)
    return out, (opened if fence and hides else None)


def tables_of(lines):
    """Runs of consecutive lines that hold a `|`, each as (rows above the header, header cells or None, rows)."""
    runs, cur = [], None
    for line in lines:
        if CELL_SPLIT.search(line):
            if cur is None:
                cur = []
                runs.append(cur)
            cur.append(line)
        else:
            cur = None
    out = []
    for run in runs:
        sep = next((i for i in range(1, len(run)) if is_separator(run[i])), None)
        out.append(([], None, run) if sep is None else (run[:sep - 1], cells_of(run[sep - 1]), run[sep + 1:]))
    return out


def count_loose(row, counts):
    """A row without a header, or of a later table without a Status column: counted as the greps before #322 did."""
    cells = cells_of(row)
    if "surfaced" in cells:
        counts["surfaced"] += 1
    for i, c in enumerate(cells):
        if c == "deferred":
            nxt = cells[i + 1] if i + 1 < len(cells) else ""
            counts["auto" if nxt == AUTO_REASON else "legacy"] += 1


def judge(body):
    counts = {"surfaced": 0, "legacy": 0, "auto": 0, "unrecognised": 0}
    unread = []   # one line of the message for each row that could not be judged
    blocks, open_fence = blocks_of(body)
    number = 0    # of the row over the whole body, as clarity-rows.py counts them for --status
    for at, block in enumerate(blocks):
        headed = 0   # tables of this block that have a header
        for above, header, rows in tables_of(block):
            for row in above:
                count_loose(row, counts)
            names = [header_name(c) for c in header] if header is not None else []
            headed += header is not None
            status = names.index("status") if "status" in names else None
            reason = names.index("reason") if "reason" in names else None
            for row in rows:
                numbered = status is not None or (at == 0 and header is not None and headed == 1)
                number += numbered
                name = f"row {number}" if numbered else "a row of a later block"
                if status is not None:
                    cells = cells_of(row)
                    cell = cells[status] if status < len(cells) else None
                    value = value_of(cell) if cell is not None else None
                    if value is None:
                        counts["unrecognised"] += 1
                        unread.append(f"{name}: " + ("(no Status cell)" if cell is None else f'Status "{shown(cell)}"'))
                    elif value == "surfaced":
                        counts["surfaced"] += 1
                    elif value == "deferred":
                        r = reason if reason is not None else status + 1
                        why = cells[r] if r < len(cells) else ""
                        counts["auto" if why == AUTO_REASON else "legacy"] += 1
                elif header is not None and headed == 1:
                    counts["unrecognised"] += 1
                    unread.append(f"{name}: (the table has no Status column)")
                else:
                    count_loose(row, counts)
    if open_fence is not None:
        counts["unrecognised"] += 1
        unread.append(f"the code fence opened on line {open_fence} is never closed, and a Clarity Surface block or its "
                      "rows are inside it; close the fence in the issue body")
    return bool(blocks) or open_fence is not None, counts, unread


def check_block(body):
    """The faults of a new block, as lines of a message."""
    blocks, open_fence = blocks_of(body)
    if len(blocks) != 1 or open_fence is not None:
        return [f"expected one {HEADING} block outside a code fence, found {len(blocks)}"]
    # nothing but the block is written: text before its heading, or after its end, is refused (PR #853 review)
    lines = [x for x in body.replace("\r\n", "\n").replace("\r", "\n").split("\n") if x.strip()]
    if not lines or not lines[0].startswith(HEADING) or len(lines) != 1 + len([x for x in blocks[0] if x.strip()]):
        return ["the text holds more than the block: give only the block, from its heading to its table"]
    tables = tables_of(blocks[0])
    if len(tables) != 1 or tables[0][0] or tables[0][1] is None:
        return ["expected one table with a header"]
    _, header, rows = tables[0]
    names = [header_name(c) for c in header]
    if names.count("type") != 1 or names.count("status") != 1:
        return ["the table needs exactly one Type and one Status column"]
    faults = [] if rows else ["the table has no row (nothing found is the row `| (none) | — | no issues detected | passed |`)"]
    for k, row in enumerate(rows, 1):
        cells = cells_of(row) + [""] * len(names)
        kind, status = cells[names.index("type")], cells[names.index("status")]
        if kind not in TYPES:
            faults.append(f'row {k}: Type "{shown(kind)}" is not one of {", ".join(TYPES)}')
        if value_of(status) is None:
            faults.append(f'row {k}: Status "{shown(status)}" is not one of {", ".join(VALUES)}')
    return faults


def main(argv):
    if argv == ["--check-block"]:
        faults = check_block(sys.stdin.buffer.read().decode("utf-8", errors="replace"))
        for x in faults:
            print(f"clarity block: {x}", file=sys.stderr)
        return 1 if faults else 0
    if len(argv) != 2 or argv[0] != "--issue":
        usage("expected exactly: --issue N, or --check-block")
    if not re.fullmatch(r"[1-9][0-9]*", argv[1]):
        usage("--issue needs a positive integer")
    n = argv[1]
    body = sys.stdin.buffer.read().decode("utf-8", errors="replace")
    has_block, c, unread = judge(body)
    unresolved = c["surfaced"] + c["legacy"] + c["unrecognised"]
    verdict = "refuse" if unresolved else "proceed"
    print(f"clarity #{n}: VERDICT={verdict} BLOCK={'yes' if has_block else 'no'} SURFACED={c['surfaced']} "
          f"DEFERRED_LEGACY={c['legacy']} DEFERRED_AUTO={c['auto']} UNRECOGNISED={c['unrecognised']}")
    err = sys.stderr
    if unresolved:
        print(f"✗ Step 0.5: Clarity Surface gate refuse — Issue #{n} has {unresolved} unresolved rows.\n", file=err)
        print(f"Surfaced rows: {c['surfaced']}", file=err)
        print(f"Deferred rows (legacy / non-registry reason): {c['legacy']} (REFUSE; need manual /idd-clarify)", file=err)
        print(f"Deferred rows (unattended-auto, registry-cited): {c['auto']} (PROCEED-with-warn)", file=err)
        print(f"Rows whose Status is not one of {', '.join(VALUES)}: {c['unrecognised']} (REFUSE; such a row is "
              f"not read as resolved)", file=err)
        for what in unread:
            print(f"  {what}", file=err)
        print(f"\nResolve via:\n"
              f"  - /idd-clarify #{n} --status resolved=<idx>,<reason>\n"
              f"  - /idd-clarify #{n} --status dismissed=<idx>,<reason>\n"
              f"    (<idx>: rows are counted over the whole issue body, from 1)\n"
              f"  - LINE/email domain expert and update issue body manually\n\n"
              f"Then re-run /idd-diagnose #{n}.", file=err)
        return 1
    if c["auto"]:
        print(f"[Step 0.5] {c['auto']} row(s) auto-deferred under unattended mode (reason: {AUTO_REASON}) — proceeding "
              f"with warn (per #137 / spec idd-diagnose-clarity-gate). Manual /idd-clarify follow-up surfaced in "
              f"/idd-all Phase 6 final report Action items section.", file=err)
    if not has_block:
        print("[Step 0.5] no Clarity Surface block found (legacy issue — pre-v2.71.0). Proceeding to Step 1.", file=err)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
