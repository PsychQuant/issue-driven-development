#!/usr/bin/env python3
"""issue-body.py — the edits of idd-clarify and idd-all-chain to an issue body, every other byte kept (#802).

    printf '%s' "$BODY"  | issue-body.py clarity-status --row N --action resolved|dismissed [--reason TEXT]
    printf '%s' "$BODY"  | IDD_BLOCK="$AUDIT_BLOCK" issue-body.py insert-audit

stdin is the body, stdout the new body. Both edits used to be pieces of shell that passed the body through `echo`; the
echo of zsh reads backslash sequences in its argument, so `\\nu` became a line break and everything after `\\cdot` was
dropped, and the result was written back as the whole body.

clarity-status  sets the Status cell of row N of the first table in the first `### Clarity Surface` block. Row N is the
                Nth data row by position (#343), the Status column is the header cell that reads `Status` (else the
                fourth cell). The new value is `<action> @ <UTC time>`, with ` (reason: …)` when there is a reason; a
                row that goes from dismissed to resolved, or back, keeps the earlier time: `resolved (was: dismissed
                @ …; reason: …)`. stderr: `status: <the new value>`. A block inside a closed code fence is no block.
insert-audit    puts IDD_BLOCK above the first `---` line among the first 50 lines of the body, or above the whole
                body, followed by a `---` of its own, when there is none. A `---` right below a line of text is that
                line's setext underline, not a separator.

Exit: 0 written · 2 usage · 3 no `### Clarity Surface` block · 4 no row N (stderr gives the valid ones).
"""
import argparse
import datetime
import os
import re
import sys

HEADING = "### Clarity Surface"
BLOCK_END = re.compile(r"^(#|##|###) ")
FENCE = re.compile(r"^ {0,3}(`{3,}(?=[^`]*$)|~{3,})(.*)$")
SEPARATOR = re.compile(r"^\|[ :|-]+$")
CELL_BAR = re.compile(r"(?<!\\)\|")
HEAD_LINES = 50


def fenced(plain):
    """The line numbers inside closed code fences, the fences included. One never closed hides nothing."""
    inside, mark, opened = set(), "", 0
    for k, line in enumerate(plain):
        m = FENCE.match(line)
        if mark:
            if m and m.group(1)[0] == mark[0] and len(m.group(1)) >= len(mark) and not m.group(2).strip():
                inside.update(range(opened, k + 1))
                mark = ""
        elif m:
            mark, opened = m.group(1), k
    return inside


def cell_spans(line):
    """(start, end) of the text between each pair of `|` in a row that begins with one."""
    bars = [m.start() for m in CELL_BAR.finditer(line)]
    ends = bars[1:] + ([] if line[bars[-1] + 1:].strip() == "" else [len(line)])
    return [(a + 1, b) for a, b in zip(bars, ends)]


def clarity_rows(plain):
    """(index of the Status cell, line numbers of the data rows), or None without a block."""
    hidden = fenced(plain)
    start = next((k for k, line in enumerate(plain) if k not in hidden and line.startswith(HEADING)), None)
    if start is None:
        return None
    rows, sep, column = [], None, 3
    for k in range(start + 1, len(plain)):
        line = plain[k]
        if k in hidden:   # a table or a heading shown as an example
            if sep is None:
                continue
            break
        if BLOCK_END.match(line):
            break
        if sep is None:
            if SEPARATOR.match(line):
                sep = k
                head = plain[k - 1]
                names = [head[a:b].strip("*_` \t").lower() for a, b in cell_spans(head)] if head.startswith("|") else []
                column = names.index("status") if "status" in names else 3
        elif line.startswith("|"):
            rows.append(k)
        else:
            break
    return column, rows


def new_status(old, action, reason):
    earlier = re.match(r"(resolved|dismissed)\b", old)
    if earlier and earlier.group(1) != action:
        when = re.search(r"@ [0-9TZ:-]+", old)
        return f"{action} (was: {earlier.group(1)}{' ' + when.group(0) if when else ''}; reason: {reason})"
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    return f"{action} @ {now}" + (f" (reason: {reason})" if reason else "")


def clarity_status(body, row, action, reason):
    lines = body.split("\n")
    plain = [l[:-1] if l.endswith("\r") else l for l in lines]
    found = clarity_rows(plain)
    if found is None:
        print("issue-body: the body has no `### Clarity Surface` block", file=sys.stderr)
        return 3, None
    column, rows = found
    if not 1 <= row <= len(rows):
        print(f"issue-body: row {row} does not exist; the block has " + (f"rows 1..{len(rows)}" if rows else "no rows"),
              file=sys.stderr)
        return 4, None
    at = rows[row - 1]
    # a bar or a line break in the reason would end the cell
    reason = CELL_BAR.sub(r"\\|", " ".join(reason.split()))
    spans = cell_spans(plain[at])
    if column >= len(spans):
        print(f"issue-body: row {row} has no Status cell", file=sys.stderr)
        return 4, None
    a, b = spans[column]
    value = new_status(plain[at][a:b].strip(), action, reason)
    lines[at] = lines[at][:a] + f" {value} " + lines[at][b:]
    print(f"status: {value}", file=sys.stderr)
    return 0, "\n".join(lines)


def insert_audit(body, block):
    block = block.strip("\n")
    lines = body.split("\n")
    for k, line in enumerate(lines[:HEAD_LINES]):
        if line.rstrip("\r") == "---" and (k == 0 or not lines[k - 1].strip()):
            head = "".join(l + "\n" for l in lines[:k])
            return head + block + "\n\n" + "\n".join(lines[k:])
    return block + "\n\n---\n\n" + body


def main(argv):
    parser = argparse.ArgumentParser(prog="issue-body.py")
    sub = parser.add_subparsers(dest="command", required=True)
    status = sub.add_parser("clarity-status")
    status.add_argument("--row", type=int, required=True)
    status.add_argument("--action", choices=("resolved", "dismissed"), required=True)
    status.add_argument("--reason", default="")
    sub.add_parser("insert-audit")
    args = parser.parse_args(argv)
    body = sys.stdin.buffer.read().decode("utf-8", "surrogateescape")
    if args.command == "insert-audit":
        block = os.environ.get("IDD_BLOCK", "")
        if not block.strip():
            print("issue-body: IDD_BLOCK is empty", file=sys.stderr)
            return 2
        rc, out = 0, insert_audit(body, block)
    else:
        rc, out = clarity_status(body, args.row, args.action, args.reason)
    if out is not None:
        sys.stdout.buffer.write(out.encode("utf-8", "surrogateescape"))
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
