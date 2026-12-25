#!/usr/bin/env python3
"""local_attachments.py — the table that lists the attachments kept on a machine and not uploaded (#420).

scripts/attach-upload.py writes the table into the body of the issue, or hands it to a skill for a comment;
scripts/process-attachments.sh `check` and `download` read it back. Both use this module, so the two cannot disagree
about its form.

The form is fixed: the heading HEADING on a line of its own, and below it, up to the next heading, one row a file:

    | `NAME` | `.claude/.idd/attachments/issue-N/NAME` | `SHA-256` |

A body or a comment is written by anyone. A row counts only when it has exactly this form, when N is the number of the
issue it stands on, and when NAME is a plain name (valid_name). Any other row below the heading is refused: it is
counted and never printed. What stands in a fenced code block is no table.

As a program, for the shell:

    local_attachments.py rows N    < the JSON of `gh-rest.sh issue-view N --json body,comments`

prints `row<TAB>NAME<TAB>SHA-256` once for each file, and `refused<TAB>COUNT` when a row was refused.
Exit 0; 2 when the input is not that JSON.
"""
import json
import re
import sys

HEADING = "### Local attachments（僅存本機的附件）"
MARK_OPEN = "<!-- idd:attachments-local -->"
MARK_CLOSE = "<!-- /idd:attachments-local -->"
COLUMNS = "| File | Path | SHA-256 |"
NOTE = ("這些檔案沒有上傳到 GitHub，只在有這些檔案的機器上讀得到；其他人看得到的是路徑與 SHA-256"
        "（not uploaded: only a machine whose working tree has them can read them）。")
NAME = r"[A-Za-z0-9_][A-Za-z0-9._-]{0,199}"
RESERVED = (".gitignore", ".gitattributes", "_manifest.json")   # as in process-attachments.sh (#449)
ANY_HEADING = re.compile(r" {0,3}#{1,6}(?:[ \t]|$)")
FENCE = re.compile(r" {0,3}(`{3,}|~{3,})(.*)$")


def folder(number):
    return f".claude/.idd/attachments/issue-{number}"


def valid_name(name):
    return re.fullmatch(NAME, name) is not None and name.lower() not in RESERVED


def read(text, number):
    """([(name, sha256)], how many rows were refused) of one body or comment."""
    row = re.compile(r"\| `(%s)` \| `%s/(%s)` \| `([0-9a-f]{64})` \|" % (NAME, re.escape(folder(number)), NAME))
    rows, refused, on, fence = [], 0, False, ""
    for line in (text or "").replace("\r\n", "\n").split("\n"):
        line = line.rstrip()
        m = FENCE.match(line)
        if fence:
            if m and m.group(1).startswith(fence) and not m.group(2).strip():
                fence = ""
            continue
        if m:
            fence = m.group(1)
            continue
        if ANY_HEADING.match(line):
            on = line == HEADING
            continue
        if not on or not line.lstrip().startswith("|") or line == COLUMNS or re.fullmatch(r"\|(?:-+\|)+", line):
            continue
        m = row.fullmatch(line)
        if m and m.group(1) == m.group(2) and valid_name(m.group(1)):
            rows.append((m.group(1), m.group(3)))
        else:
            refused += 1
    return rows, refused


def block(rows, number):
    """The table with its heading, between two marks that let a later run find it."""
    lines = "\n".join(f"| `{name}` | `{folder(number)}/{name}` | `{sha}` |" for name, sha in rows)
    return f"{MARK_OPEN}\n{HEADING}\n\n{NOTE}\n\n{COLUMNS}\n|---|---|---|\n{lines}\n{MARK_CLOSE}"


def main(argv):
    if len(argv) != 2 or argv[0] != "rows" or not re.fullmatch(r"[1-9][0-9]*", argv[1]):
        print("usage: local_attachments.py rows ISSUE < issue.json", file=sys.stderr)
        return 2
    try:
        issue = json.loads(sys.stdin.buffer.read().decode("utf-8"))
        texts = [issue["body"]] + [c["body"] for c in issue["comments"]]
    except (ValueError, KeyError, TypeError) as exc:
        print(f"local_attachments: the issue could not be read ({type(exc).__name__})", file=sys.stderr)
        return 2
    found, refused = {}, 0
    for text in texts:   # each on its own: a code block that is not closed ends with the text it stands in
        rows, bad = read(text, argv[1])
        refused += bad
        found.update(dict.fromkeys(rows))
    for name, sha in found:
        print(f"row\t{name}\t{sha}")
    if refused:
        print(f"refused\t{refused}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
