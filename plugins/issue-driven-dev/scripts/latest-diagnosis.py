#!/usr/bin/env python3
"""latest-diagnosis.py — print the latest trusted Diagnosis comment of an issue (#458, #444, #1029).

    gh api "repos/R/issues/N/comments" --paginate \
        --jq '[.[] | {body, author_association, login: .user.login}]' |
        latest-diagnosis.py --repo OWNER/REPO [--operator LOGIN] [--answers FILE]

stdin   the comments, oldest first: one JSON array per page, as `gh api --paginate --jq` prints them (one array
        works too). Each entry is an object with `body`, the author's association (`author_association`, or
        `authorAssociation` of `gh issue view --json comments`) and the author's login (`login`, `user.login` or
        `author.login`). Empty input is an issue without comments.
stdout  the body of the newest comment that is a Diagnosis by a trusted author, or nothing.
stderr  nothing on a read that worked: the callers print only their own lines.

--repo     the repository of the issue. GitHub is asked whether a member or a collaborator can write to it. Without
           this option the author's association alone decides, which takes a member who can only read for a writer.
--answers  a file that keeps what GitHub said about accounts, for the calls of one listing of issues: each account is
           asked about once, not once per issue. An empty file holds nothing yet. A read that failed is not kept.

Which comment is a Diagnosis and whose counts: scripts/lib/diagnosis.py (the heading is `## Diagnosis`, alone on
its line or followed by a note in parentheses; the author can write to the repository or is the account running
the pipeline). The login of that account is `--operator`, else `gh api user`, asked once and only when a
Diagnosis comment is not by the owner. When that lookup fails, a comment of that account counts only if its author
can write.

Exit  0 read (a Diagnosis was printed, or there is none) · 2 usage · 3 stdin is not the JSON described above, or GitHub
could not be asked whether an author can write, or the answers file cannot be used.
A caller treats every non-zero exit as "the Diagnosis could not be read", never as "there is no Diagnosis".
"""

import json
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import diagnosis  # noqa: E402
import ghread  # noqa: E402
from commentauthor import gh_login  # noqa: E402

USAGE = "usage: latest-diagnosis.py --repo OWNER/REPO [--operator LOGIN] [--answers FILE] < comments.json\n"
REPO_RE = re.compile(r"[A-Za-z0-9._-]+/[A-Za-z0-9._-]+")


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


class Answers:
    """What GitHub said about accounts, kept in the file of --answers: `{"operator": "login", "writes": {"login": true}}`."""

    def __init__(self, path):
        self.path = path
        with open(path, encoding="utf-8") as f:
            text = f.read()
        self.said = json.loads(text) if text.strip() else {}
        if not isinstance(self.said, dict) or not isinstance(self.said.setdefault("writes", {}), dict):
            raise ValueError("it holds something else")

    def keep(self):
        with open(self.path + ".new", "w", encoding="utf-8") as f:
            json.dump(self.said, f)
        os.replace(self.path + ".new", self.path)

    def operator(self):
        if not self.said.get("operator"):
            self.said["operator"] = gh_login()
            self.keep()
        return self.said["operator"]

    def writes(self, ask):
        def asked(login):
            if not isinstance(self.said["writes"].get(login.lower()), bool):
                self.said["writes"][login.lower()] = ask(login)
                self.keep()
            return self.said["writes"][login.lower()]
        return asked


def main(argv):
    given = dict(zip(argv[::2], argv[1::2]))
    if len(argv) % 2 or len(given) != len(argv) // 2 or not set(given) <= {"--repo", "--operator", "--answers"} \
            or "--repo" in given and not REPO_RE.fullmatch(given["--repo"]):
        sys.stderr.write(USAGE)
        return 2
    operator, writes = given.get("--operator", gh_login), ghread.writes_in(given.get("--repo"))
    try:
        comments = pages(sys.stdin.read())
    except ValueError as exc:
        sys.stderr.write(f"latest-diagnosis: stdin is not the comment pages of an issue ({exc})\n")
        return 3
    try:
        if "--answers" in given:
            answers = Answers(given["--answers"])
            operator = given.get("--operator", answers.operator)
            writes = writes and answers.writes(writes)
        body, _ = diagnosis.latest(comments, operator, writes)
    except ghread.Stop as exc:
        sys.stderr.write(f"latest-diagnosis: {exc}\n")
        return 3
    except (OSError, ValueError) as exc:
        sys.stderr.write(f"latest-diagnosis: the answers file cannot be used ({exc})\n")
        return 3
    if body:
        print(body)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
