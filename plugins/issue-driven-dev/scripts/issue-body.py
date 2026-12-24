#!/usr/bin/env python3
"""issue-body.py — the edit of idd-all-chain to an issue body, every other byte kept (#802).

    printf '%s' "$BODY"  | IDD_BLOCK="$AUDIT_BLOCK" issue-body.py insert-audit

stdin is the body, stdout the new body. The edit used to be a piece of shell that passed the body through `echo`; the
echo of zsh reads backslash sequences in its argument, so `\\nu` became a line break and everything after `\\cdot` was
dropped, and the result was written back as the whole body. The Status cells of a Clarity Surface are written by
clarity-rows.py (#422).

insert-audit    puts IDD_BLOCK above the first `---` line among the first 50 lines of the body, or above the whole
                body, followed by a `---` of its own, when there is none. A `---` right below a line of text is that
                line's setext underline, not a separator.

Exit: 0 written · 2 usage.
"""
import argparse
import os
import sys

HEAD_LINES = 50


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
    sub.add_parser("insert-audit")
    parser.parse_args(argv)
    body = sys.stdin.buffer.read().decode("utf-8", "surrogateescape")
    block = os.environ.get("IDD_BLOCK", "")
    if not block.strip():
        print("issue-body: IDD_BLOCK is empty", file=sys.stderr)
        return 2
    sys.stdout.buffer.write(insert_audit(body, block).encode("utf-8", "surrogateescape"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
