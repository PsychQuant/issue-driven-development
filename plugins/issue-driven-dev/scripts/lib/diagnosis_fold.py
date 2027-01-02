#!/usr/bin/env python3
"""diagnosis_fold.py — put a block into the fold of a Diagnosis comment (#352).

    printf '%s' "$CURRENT_BODY" | IDD_BLOCK="$AUDIT_BLOCK" python3 diagnosis_fold.py

stdin is the comment, stdout the new one. A Diagnosis has a summary on top and every section in one fold:

    <details>
    <summary>完整診斷</summary>          or, in English, Full diagnosis

idd-diagnose Step 3.4 adds its block after the comment was posted. It goes right above the `</details>` that closes this
fold, so it stays with the sections it belongs to. That line is often not the last one of the comment: a cloud session
adds two lines of its own below it. A comment without the fold (an older Diagnosis), or with one that is never closed,
gets the block at its end. What stands in the comment is not changed; one blank line is put on either side of the block.

Exit: 0 written · 2 IDD_BLOCK is empty.
"""
import os
import re
import sys

NAMES = ("<summary>完整診斷</summary>", "<summary>Full diagnosis</summary>")   # the two names of the fold, a closed list
FENCE_RE = re.compile(r" {0,3}(`{3,}(?=[^`]*$)|~{3,})")
CODE_RE = re.compile(r"(`+)(?!`).*?(?<!`)\1(?!`)")
TAG_RE = re.compile(r"<(/?)details\b", re.IGNORECASE)


def shown(lines):
    """The lines without what is code: a fenced block is blank, and so is a code span in a line."""
    fence, out = "", []
    for line in lines:
        mark = FENCE_RE.match(line)
        if fence:
            if mark and mark.group(1).startswith(fence) and line.strip() == mark.group(1):
                fence = ""
            out.append("")
        elif mark:
            fence = mark.group(1)
            out.append("")
        else:
            out.append(CODE_RE.sub("", line))
    return out


def end_of_fold(lines):
    """The index of the `</details>` that closes the fold, or None."""
    lines = shown(lines)
    start = next((k for k in range(1, len(lines)) if lines[k].strip() in NAMES and lines[k - 1].strip() == "<details>"), None)
    if start is None:
        return None
    depth = 1
    for k in range(start + 1, len(lines)):
        for closing in TAG_RE.findall(lines[k]):
            depth += -1 if closing else 1
            if depth == 0:
                return k if lines[k].strip() == "</details>" else None
    return None


def put(body, block):
    block = block.strip("\n")
    lines = body.split("\n")
    at = end_of_fold(lines)
    if at is None:
        kept = body.rstrip("\r\n")
        return kept + "\n\n" + block if kept else block
    above = lines[:at]
    while above and not above[-1].strip():
        above.pop()
    return "\n".join(above) + "\n\n" + block + "\n\n" + "\n".join(lines[at:])


def main():
    body = sys.stdin.buffer.read().decode("utf-8", "surrogateescape")
    block = os.environ.get("IDD_BLOCK", "")
    if not block.strip():
        print("diagnosis_fold: IDD_BLOCK is empty", file=sys.stderr)
        return 2
    sys.stdout.buffer.write(put(body, block).encode("utf-8", "surrogateescape"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
