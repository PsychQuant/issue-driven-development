#!/usr/bin/env python3
"""meeting-deliverable.py — pick the comment a `type=meeting` close gate scans.

`/idd-close` gates a meeting issue on the Phase C action items of its
"authoritative meeting deliverable": the latest `## Meeting Plan` comment, or,
when there is none, the latest `### Strategy (meeting deliberation)` comment.
Until #386 that choice was made by recency alone. On a public repository any
account can comment, so a later comment that merely starts a line with
`## Meeting Plan` (for instance one with an empty Phase C) replaced the real
plan as the thing the gate looked at.

This script makes the choice mechanical and filters by author: only a comment
whose `author_association` is OWNER, MEMBER or COLLABORATOR can be the
deliverable. That is the "can write" half of the rule in lib/commentauthor.py.
The other half, a comment by the account running the pipeline (#444, #840), is
not applied here: the close gate of a meeting issue reads this script, and closing
needs write access, so the account that closes is a writer already.

`/idd-plan` reads it too (#457): a Meeting Plan that is still in force stops it from
writing a second one. `plan_aborted` is for that: true when a trusted
`## Plan Aborted` comment (#500) came after the chosen Meeting Plan. It changes
neither the choice nor the exit status, and the close gate does not read it.

Usage:
    meeting-deliverable.py --comments-file FILE

FILE holds the issue's comments as JSON: one array, an array of arrays, or the
concatenated pages `gh api --paginate` prints. REST field names
(`author_association`, `created_at`) and the `gh issue view --json comments`
names (`authorAssociation`, `createdAt`) are both read.

stdout — one JSON object:
    {"source": "meeting-plan" | "strategy" | "none",
     "comment_id": <id or null>, "created_at": "...", "author": "...",
     "body": "...", "plan_aborted": true | false,
     "ignored_untrusted": {"meeting_plan": N, "strategy": M}}

Exit status:
    0   a trusted deliverable was found
    3   no trusted deliverable (the gate blocks the close)
    64  bad usage
    65  FILE is missing or is not the JSON described above

A heading counts when a line outside a fenced code block is it, so a quoted
(`> ## Meeting Plan`) or fenced copy of the template does not. Letter case, the
number of `#` and an emoji before the words do not matter.
"""
import argparse
import json
import re
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
from commentauthor import Rule  # noqa: E402

WRITERS = Rule(None)   # writers only: see the note on the author above
PLAN_PREFIX = "## Meeting Plan"
STRATEGY_PREFIX = "### Strategy (meeting deliberation)"
ABORT_PREFIX = "## Plan Aborted"


def load_comments(path):
    try:
        with open(path, encoding="utf-8") as fh:
            text = fh.read()
    except OSError as exc:
        raise ValueError("cannot read %s: %s" % (path, exc.strerror or exc))
    decoder = json.JSONDecoder()
    values, pos, end = [], 0, len(text)
    while True:
        while pos < end and text[pos].isspace():
            pos += 1
        if pos >= end:
            break
        try:
            value, pos = decoder.raw_decode(text, pos)
        except ValueError:
            raise ValueError("%s is not JSON" % path)
        values.append(value)
    if not values:
        raise ValueError("%s is empty" % path)
    comments = []

    def take(value):
        if isinstance(value, list):
            for item in value:
                take(item)
        elif isinstance(value, dict):
            comments.append(value)
        else:
            raise ValueError("%s holds something that is not a comment" % path)

    for value in values:
        if not isinstance(value, list):
            raise ValueError("%s must hold arrays of comments" % path)
        take(value)
    return comments


# As idd-update and idd-list read it (#295): models write these headings, and the case, the number of # and an emoji
# between them and the words drift.
HEADINGS = {
    PLAN_PREFIX: re.compile(r"^ {0,3}#{1,6}[^\w(]*meeting plan", re.IGNORECASE),
    ABORT_PREFIX: re.compile(r"^ {0,3}#{1,6}[^\w(]*plan aborted", re.IGNORECASE),
    STRATEGY_PREFIX: re.compile(r"^ {0,3}#{1,6}[^\w(]*strategy\s*\(meeting deliberation\)", re.IGNORECASE),
}
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")


def has_heading(body, prefix):
    fence = None
    for line in body.splitlines():
        mark = FENCE.match(line)
        if fence is not None:   # it ends at a run of the same character that is as long, with nothing after it
            if mark and mark.group(1)[0] == fence[0] and len(mark.group(1)) >= len(fence) and not mark.group(2).strip():
                fence = None
            continue
        if mark and not (mark.group(1)[0] == "`" and "`" in mark.group(2)):
            fence = mark.group(1)
            continue
        if HEADINGS[prefix].match(line):
            return True
    return False


def field(comment, rest_name, graphql_name):
    value = comment.get(rest_name)
    if value is None:
        value = comment.get(graphql_name)
    return value


def author_of(comment):
    for key in ("user", "author"):
        who = comment.get(key)
        if isinstance(who, dict) and isinstance(who.get("login"), str):
            return who["login"]
    return ""


def when(candidate):
    index, comment = candidate
    return (str(field(comment, "created_at", "createdAt") or ""), index)


def latest(candidates):
    # Latest by creation time; among equal times, the one listed last.
    return max(candidates, key=when)[1] if candidates else None


def main(argv):
    parser = argparse.ArgumentParser(add_help=True, prog="meeting-deliverable.py")
    parser.add_argument("--comments-file", required=True)
    try:
        args = parser.parse_args(argv)
    except SystemExit as exc:
        return 0 if exc.code == 0 else 64

    try:
        comments = load_comments(args.comments_file)
    except ValueError as exc:
        print("✗ meeting-deliverable: %s" % exc, file=sys.stderr)
        return 65

    plans, strategies, aborts = [], [], []
    ignored = {"meeting_plan": 0, "strategy": 0}
    for index, comment in enumerate(comments):
        body = comment.get("body")
        if not isinstance(body, str):
            continue
        is_plan = has_heading(body, PLAN_PREFIX)
        is_strategy = has_heading(body, STRATEGY_PREFIX)
        if has_heading(body, ABORT_PREFIX) and WRITERS.counts(comment):
            aborts.append((index, comment))
        if not (is_plan or is_strategy):
            continue
        trusted = WRITERS.counts(comment)
        if is_plan:
            if trusted:
                plans.append((index, comment))
            else:
                ignored["meeting_plan"] += 1
        if is_strategy:
            if trusted:
                strategies.append((index, comment))
            else:
                ignored["strategy"] += 1

    chosen, source = latest(plans), "meeting-plan"
    if chosen is None:
        chosen, source = latest(strategies), "strategy"
    if chosen is None:
        source = "none"

    for key, label in (("meeting_plan", PLAN_PREFIX), ("strategy", STRATEGY_PREFIX)):
        if ignored[key]:
            print(
                "⚠ meeting-deliverable: ignored %d `%s` comment(s) from accounts that are not "
                "OWNER / MEMBER / COLLABORATOR" % (ignored[key], label),
                file=sys.stderr,
            )

    result = {
        "source": source,
        "comment_id": None if chosen is None else field(chosen, "id", "databaseId"),
        "created_at": "" if chosen is None else str(field(chosen, "created_at", "createdAt") or ""),
        "author": "" if chosen is None else author_of(chosen),
        "body": "" if chosen is None else chosen["body"],
        "plan_aborted": bool(plans and aborts and max(map(when, aborts)) >= max(map(when, plans))),
        "ignored_untrusted": ignored,
    }
    json.dump(result, sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")
    return 0 if chosen is not None else 3


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
