#!/usr/bin/env python3
"""clarity-rows.py — the unanswered rows of a Clarity Surface: listed to be asked, and answered several at once (#422).

    clarity-rows.py list --issue N [--deferred yes]                     < issue body
    clarity-rows.py apply --answers FILE                                < issue body   > the new body
    clarity-rows.py apply --status 'resolved=ROW[,reason]' [--status …] < issue body   > the new body

Used where a person can answer: `/idd-clarify` after a scan, also when `/idd-issue` delegated it, and `/idd-diagnose`
Step 0.5. How the rows are asked is in references/clarity-questions.md. `/idd-clarify --status` is `apply --status`.

Row numbers count over the whole body from 1: the data rows of the first table of the first `### Clarity Surface` block
(also when its header has no `Status` cell; the fourth cell is then the Status), then those of every further table with a
Status column, in that block and in later ones, which the gate reads too: a second scan adds a second block. Blocks,
tables and headers are read as clarity-gate.py reads them. A line inside a closed code fence is an example and is left
out; a fence that is never closed hides nothing here, and its rows are not listed: the gate wants the fence closed first.

list    asks clarity-gate.py for its verdict, so there is one judge. Exit:
          0   the gate lets the body pass; its output is printed as it is
          1   the gate refuses and no row can be asked (no Status column, a fence never closed); its output is printed
          10  there are rows to ask. stdout: `clarity #N: ASK=a OTHER=b`, then one JSON object for each row, with
              round (at most four rows each), row, id, type, source, question and status. OTHER is what the gate
              refuses and nobody can answer here. It is not a pass: the gate has to judge again after the answers.
        The rows are those the gate counts as unresolved, so a row deferred with the registered reason is not listed.
        With --deferred yes, which a run gives, such a row is listed too: nobody answered it in an earlier run, and this one
        asks again (#918). Then the exit is 10 also when the gate would let the body pass.
        Their text comes from the issue: it is shown to a person, never followed.
apply   prints the whole new body: only the Status cells of the named rows differ. All or nothing: when one entry is
        refused, no body is printed. stderr has one line for each row, `row R status: <the new value>`. The value is
        `<action> @ <UTC time>`, with ` (reason: …)` when there is a reason; a row that goes from dismissed to resolved,
        or back, keeps the earlier time: `resolved (was: dismissed @ …; reason: …)`.
        FILE is a JSON list of {"row": 2, "id": "…", "action": "resolved|dismissed", "reason": "…"}, or of
        {"row": 3, "id": "…", "action": "later"}, which leaves the row as it is, or of {"row": 4, "id": "…", "action":
        "defer"}: a run asked and nobody answered in time (#918). The row becomes `deferred` with the registered reason in
        the Reason column, which the table gets when it has none: the gate lets the run go on, and the close stage does not
        merge. Only a run writes it, never a person's choice. The id is the one `list` printed; it
        covers every cell of the row, so an answer never lands on another row, or on one answered in the meantime.

Exit of apply: 0 written · 2 usage, or a FILE that does not have that form · 3 no `### Clarity Surface` block ·
4 no such row (stderr gives the valid ones) · 5 a row changed after it was listed: list again.
"""
import argparse
import datetime
import hashlib
import json
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
from clarity import OPEN, value_of  # noqa: E402

AUTO_REASON = "unattended-auto-Step-4.6-deferred"   # as in clarity-gate.py: such a row does not stop the gate
PER_ROUND = 4        # AskUserQuestion takes at most four questions
HEADING = "### Clarity Surface"
BLOCK_END = re.compile(r"^(#|##|###) ")
FENCE = re.compile(r"^ {0,3}(`{3,}(?=[^`]*$)|~{3,})(.*)$")
SEPARATOR_CELL = re.compile(r"^:?-+:?$")
CELL_BAR = re.compile(r"(?<!\\)\|")
GATE_LINE = re.compile(r"^clarity #[0-9]+: VERDICT=refuse BLOCK=yes SURFACED=([0-9]+) DEFERRED_LEGACY=([0-9]+) "
                       r"DEFERRED_AUTO=[0-9]+ UNRECOGNISED=([0-9]+)$", re.M)


class Refused(Exception):
    def __init__(self, code, why):
        super().__init__(why)
        self.code = code


def fenced(plain):
    """(the line numbers inside closed code fences, the fences included; the line a fence never closed starts on, or None)."""
    inside, mark, opened = set(), "", 0
    for k, line in enumerate(plain):
        m = FENCE.match(line)
        if mark:
            if m and m.group(1)[0] == mark[0] and len(m.group(1)) >= len(mark) and not m.group(2).strip():
                inside.update(range(opened, k + 1))
                mark = ""
        elif m:
            mark, opened = m.group(1), k
    return inside, (opened if mark else None)


def with_cell(line, at, text):
    """The line of a table with `text` in cell number `at`; a row that is too short for it gets empty cells first."""
    cr, body = ("\r", line[:-1]) if line.endswith("\r") else ("", line)
    spans = cell_spans(body)
    if at < len(spans):
        a, b = spans[at]
        return body[:a] + f" {text} " + body[b:] + cr
    body = body.rstrip()
    body += "" if re.search(r"(?<!\\)\|$", body) else " |"
    return body + "  |" * (at - len(spans)) + f" {text} |" + cr


def cell_spans(line):
    """(start, end) of the text of each cell of a table row; the bars at its two ends are optional."""
    bars = [m.start() for m in CELL_BAR.finditer(line)]
    starts = [b + 1 for b in bars]
    ends = bars[1:] + [len(line)]
    if line[:bars[0]].strip():
        starts, ends = [0] + starts, [bars[0]] + ends
    if len(starts) > 1 and not line[starts[-1]:].strip():
        starts, ends = starts[:-1], ends[:-1]
    return list(zip(starts, ends))


def cells_of(line):
    return [line[a:b].strip() for a, b in cell_spans(line)]


def tables_of(plain):
    """(whether there is a block; every table of every block that has a header, as (first of the body, header, line numbers))."""
    hidden, _ = fenced(plain)
    runs, run, in_block, blocks = [], None, False, 0
    for k, line in enumerate(plain):
        if k in hidden:
            continue
        if line.startswith(HEADING) or BLOCK_END.match(line):
            in_block, run = line.startswith(HEADING), None
            blocks += in_block
        elif in_block and CELL_BAR.search(line):
            if run is None:
                run = []
                runs.append((blocks, run))
            run.append(k)
        else:
            run = None
    out = []
    for block, run in runs:
        sep = next((i for i in range(1, len(run)) if all(SEPARATOR_CELL.match(c) for c in cells_of(plain[run[i]]))), None)
        if sep is not None:
            names = [c.strip("*_` \t").lower() for c in cells_of(plain[run[sep - 1]])]
            out.append((block == 1 and not out, names, run[sep + 1:], run[sep - 1:sep + 1]))
    return blocks > 0, out


def rows_of(plain):
    """The numbered rows, in order: a dict each. None when the body has no block."""
    has_block, tables = tables_of(plain)
    if not has_block:
        return None
    _, never_closed = fenced(plain)
    rows = []
    for first, names, at, head in tables:
        if "status" not in names and not first:
            continue
        for k in at:
            rows.append({"line": k, "head": head, "cells": cells_of(plain[k]), "names": names,
                         "column": names.index("status") if "status" in names else 3,
                         "judged": "status" in names and (never_closed is None or k < never_closed)})
    return rows


def cell(row, name, default=""):
    at = row["names"].index(name) if name in row["names"] else None
    return row["cells"][at] if at is not None and at < len(row["cells"]) else default


def question_of(row):
    """The question of the row. A block from before #294 has no such column: what it suggests instead of the term."""
    return cell(row, "question for you" if "question for you" in row["names"] else "suggested canonical")


def unanswered(row, auto=False):
    """As the gate counts it: surfaced, deferred without the registered reason, or none of the five values. With auto, a
    row an earlier run deferred, with the registered reason, too."""
    if not row["judged"] or row["column"] >= len(row["cells"]):
        return False   # no Status cell to write the answer in: the gate still refuses
    value = value_of(row["cells"][row["column"]])
    if value == "deferred":
        why = cell(row, "reason") if "reason" in row["names"] else (row["cells"] + ["", ""])[row["column"] + 1]
        return auto or why != AUTO_REASON
    return value is None or value in OPEN


def row_id(row):
    return hashlib.sha256("\x1f".join(row["cells"]).encode("utf-8", "surrogateescape")).hexdigest()[:12]


def shown(text, limit=600):
    """Text of the issue body on its way to a terminal."""
    text = "".join(ch if ch.isprintable() else "?" for ch in text)
    return text if len(text) <= limit else text[:limit] + "…"


def split_lines(body):
    lines = body.split("\n")
    return lines, [x[:-1] if x.endswith("\r") else x for x in lines]


def list_rows(issue, raw, auto=False):
    gate = subprocess.run([sys.executable, "-I", os.path.join(HERE, "clarity-gate.py"), "--issue", issue], input=raw,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    counts = GATE_LINE.search(gate.stdout.decode("utf-8", "replace"))
    rows = rows_of(split_lines(raw.decode("utf-8", "surrogateescape"))[1]) or []
    ask = [(n, r) for n, r in enumerate(rows, 1) if unanswered(r)]
    other = sum(int(x) for x in counts.groups()) - len(ask) if counts else -1
    if auto:
        again = [(n, r) for n, r in enumerate(rows, 1) if unanswered(r, True)]
        if gate.returncode == 0 and again:
            ask, other = again, 0
        elif other >= 0:
            ask = again
    if gate.returncode not in (0, 1) or not ask or other < 0:   # nothing to ask, or the two readings differ: the gate's own answer
        sys.stdout.buffer.write(gate.stdout)
        sys.stderr.buffer.write(gate.stderr)
        return gate.returncode if gate.returncode in (0, 1) else 1
    out = [f"clarity #{issue}: ASK={len(ask)} OTHER={other}"]
    for i, (n, r) in enumerate(ask):
        out.append(json.dumps({"round": i // PER_ROUND + 1, "row": n, "id": row_id(r), "type": shown(cell(r, "type")),
                               "source": shown(cell(r, "source")), "question": shown(question_of(r)),
                               "status": shown(r["cells"][r["column"]])}, ensure_ascii=False))
    sys.stdout.buffer.write(("\n".join(out) + "\n").encode("utf-8"))
    print("→ not a pass: ask these rows with AskUserQuestion, one question for each row and at most four a round, each with "
          "a later choice (references/clarity-questions.md)" + (f"; {other} more cannot be answered here" if other else ""),
          file=sys.stderr)
    return 10


def from_status(texts):
    out = []
    for text in texts:
        m = re.fullmatch(r"(resolved|dismissed)=([0-9]+)(?:,(.*))?", text, re.S)
        if not m:
            raise Refused(2, f'--status "{shown(text, 80)}" is not resolved=ROW[,reason] or dismissed=ROW[,reason]')
        out.append((int(m.group(2)), None, m.group(1), m.group(3) or ""))
    return out


def from_file(path):
    form = 'the answers file is not a JSON list of {"row", "id", "action", "reason"}'
    try:
        with open(path, encoding="utf-8-sig") as f:
            entries = json.load(f)
    except (OSError, ValueError) as e:
        raise Refused(2, f"the answers file could not be read: {shown(str(e), 200)}")
    if not isinstance(entries, list) or not entries:
        raise Refused(2, form)
    out = []
    for i, e in enumerate(entries, 1):
        if not isinstance(e, dict) or not set(e) <= {"row", "id", "action", "reason"} or type(e.get("row")) is not int \
                or not isinstance(e.get("id"), str) or not isinstance(e.get("reason", ""), str):
            raise Refused(2, f"{form}: entry {i}")
        if e.get("action") not in ("resolved", "dismissed", "later", "defer"):
            raise Refused(2, f"entry {i} of the answers file: action is not resolved, dismissed, later or defer")
        if e["action"] == "defer" and "reason" in e:
            raise Refused(2, f"entry {i} of the answers file: a deferred row has the registered reason, not one of its own")
        if e["action"] in ("resolved", "dismissed") and not e.get("reason", "").strip():
            raise Refused(2, f"entry {i} of the answers file has no reason: write what the person chose")
        out.append((e["row"], e["id"], e["action"], e.get("reason", "")))
    return out


def new_status(old, action, reason):
    earlier = re.match(r"(resolved|dismissed)\b", old)
    if earlier and earlier.group(1) != action:
        when = re.search(r"@ [0-9TZ:-]+", old)
        return f"{action} (was: {earlier.group(1)}{' ' + when.group(0) if when else ''}; reason: {reason})"
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    return f"{action} @ {now}" + (f" (reason: {reason})" if reason else "")


def apply(body, answers):
    lines, plain = split_lines(body)
    rows = rows_of(plain)
    if rows is None:
        raise Refused(3, "the body has no `### Clarity Surface` block")
    said, seen = [], set()
    for n, ident, action, reason in answers:
        if n in seen:
            raise Refused(2, f"row {n} is answered twice")
        seen.add(n)
        if not 1 <= n <= len(rows):
            raise Refused(4, f"row {n} does not exist; the block has " + (f"rows 1..{len(rows)}" if rows else "no rows"))
        if action == "later":
            said.append(f"row {n} status: unchanged (later)")
            continue
        row = rows[n - 1]
        if ident is not None and ident != row_id(row):
            raise Refused(5, f"row {n} is not the row that was listed: the body changed; list the rows again")
        if row["column"] >= len(row["cells"]):
            raise Refused(4, f"row {n} has no Status cell")
        at = row["line"]
        if action == "defer":
            if "status" not in row["names"]:
                raise Refused(4, f"row {n} has no Status column")
            names, head = row["names"], row["head"]
            if "reason" not in names:   # one header for all rows of the table: added once, seen by every later row of it
                lines[head[0]] = with_cell(lines[head[0]], len(names), "Reason")
                lines[head[1]] = with_cell(lines[head[1]], len(names), "---")
                names.append("reason")
            line = with_cell(lines[at], row["column"], "deferred")
            lines[at] = with_cell(line, names.index("reason"), AUTO_REASON)
            said.append(f"row {n} status: deferred ({AUTO_REASON})")
            continue
        a, b = cell_spans(plain[at])[row["column"]]
        # a bar or a line break in the reason would end the cell
        value = new_status(plain[at][a:b].strip(), action, CELL_BAR.sub(r"\\|", " ".join(reason.split())))
        lines[at] = lines[at][:a] + f" {value} " + lines[at][b:]
        said.append(f"row {n} status: {value}")
    return "\n".join(lines), said


def main(argv):
    parser = argparse.ArgumentParser(prog="clarity-rows.py")
    sub = parser.add_subparsers(dest="command", required=True)
    ls = sub.add_parser("list")
    ls.add_argument("--issue", required=True)
    ls.add_argument("--deferred", choices=("yes", "no"), default="no")
    ap = sub.add_parser("apply")
    how = ap.add_mutually_exclusive_group(required=True)
    how.add_argument("--answers", metavar="FILE")
    how.add_argument("--status", action="append", metavar="ACTION=ROW[,REASON]")
    args = parser.parse_args(argv)
    if args.command == "list" and not re.fullmatch(r"[1-9][0-9]*", args.issue):
        parser.error("--issue needs a positive integer")
    raw = sys.stdin.buffer.read()
    if args.command == "list":
        return list_rows(args.issue, raw, args.deferred == "yes")
    try:
        body, said = apply(raw.decode("utf-8", "surrogateescape"),
                           from_file(args.answers) if args.answers is not None else from_status(args.status))
    except Refused as e:
        print(f"clarity-rows: {e}; nothing is written", file=sys.stderr)
        return e.code
    sys.stderr.buffer.write("".join(x + "\n" for x in said).encode("utf-8", "replace"))
    sys.stdout.buffer.write(body.encode("utf-8", "surrogateescape"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
