#!/usr/bin/env python3
"""latest-diagnosis.py — print the latest trusted Diagnosis comment of an issue (#458, #444).

    gh api "repos/R/issues/N/comments" --paginate \
        --jq '[.[] | {body, author_association, login: .user.login}]' | latest-diagnosis.py [--operator LOGIN]

stdin   the comments, oldest first: one JSON array per page, as `gh api --paginate --jq` prints them (one array
        works too). Each entry is an object with `body`, the author's association (`author_association`, or
        `authorAssociation` of `gh issue view --json comments`) and the author's login (`login`, `user.login` or
        `author.login`). Empty input is an issue without comments.
stdout  the body of the newest comment that is a Diagnosis by a trusted author, or nothing.
stderr  nothing on a read that worked: the callers print only their own lines.

Which comment is a Diagnosis and whose counts: scripts/lib/diagnosis.py (the heading is `## Diagnosis`, alone on
its line or followed by a note in parentheses; the author can write to the repository or is the account running
the pipeline). The login of that account is `--operator`, else `gh api user`, asked once and only when a
Diagnosis comment is by an author who cannot write. A lookup that fails leaves such comments untrusted.

Exit  0 read (a Diagnosis was printed, or there is none) · 2 usage · 3 stdin is not the JSON described above.
A caller treats every non-zero exit as "the Diagnosis could not be read", never as "there is no Diagnosis".
"""

import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import diagnosis  # noqa: E402


def pages(text):
    """Every comment of the concatenated JSON arrays in `text`; ValueError on anything else."""
    out, at, dec = [], 0, json.JSONDecoder()
    while True:
        while at < len(text) and text[at].isspace():
            at += 1
        if at >= len(text):
            return out
        page, at = dec.raw_decode(text, at)
        if not isinstance(page, list) or not all(isinstance(c, dict) for c in page):
            raise ValueError("a page is not an array of comment objects")
        out += page


def gh_login():
    try:
        got = subprocess.run(["gh", "api", "user", "--jq", ".login"], capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return ""
    return got.stdout.strip() if got.returncode == 0 else ""


def main(argv):
    operator = gh_login
    if len(argv) == 2 and argv[0] == "--operator":
        operator = argv[1]
    elif argv:
        sys.stderr.write("usage: latest-diagnosis.py [--operator LOGIN] < comments.json\n")
        return 2
    try:
        comments = pages(sys.stdin.read())
    except ValueError as exc:
        sys.stderr.write(f"latest-diagnosis: stdin is not the comment pages of an issue ({exc})\n")
        return 3
    body, _ = diagnosis.latest(comments, operator)
    if body:
        print(body)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
