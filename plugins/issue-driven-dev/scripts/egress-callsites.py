#!/usr/bin/env python3
"""egress-callsites.py — every text-carrying GitHub write in a skill's code block goes through gh-egress.sh (#483, #427, #832).

    egress-callsites.py [--root <plugin root>]

Reads the fenced code blocks of `skills/*/SKILL.md`, `references/**/*.md` and `rules/*.md` below the plugin root and
prints one line `path:line: text` for every command that sends an issue body, a comment, or the title or body of a
pull request without the wrapper.

What counts (a closed list; nothing else is matched, and nothing is added by likeness):

  1. `gh issue create`
  2. `gh issue comment`, `gh pr comment`
  3. `gh issue edit` with `--body`, `-b`, `--body-file` or `-F`
  4. `gh api` on a path that holds `/issues` with a `body=` field or `--input`
  5. `gh pr create` (#832)
  6. `gh pr edit` with `--body`, `-b`, `--body-file`, `-F`, `--title` or `-t`
  7. `gh api` on a path that holds `/pulls` with a `body=` field, a `title=` field or `--input`

What does not count (also closed): `gh issue edit` and `gh pr edit` without one of those flags (labels, assignees,
milestone), `gh issue close`, a read of the pulls endpoint, and the merge of a pull request (`commit_title=` is not
`title=`). Text outside a code block is not read, and neither is a comment line inside one. A line that names
`gh-egress.sh` is routed. The words count wherever they stand on a command line, inside an `echo` too: a line that
only prints a command for a person is listed in ALLOW.

A write that stays raw on purpose is listed in ALLOW with its reason, by file and exact text. An ALLOW entry that no
longer matches a line is an error too, so the list cannot outlive the line it excuses.

Exit 0: nothing raw. Exit 1: raw writes or stale ALLOW entries, listed on stdout. Exit 2: usage or an unreadable file.
"""
import pathlib
import re
import sys

ALLOW = {
    # (path below the plugin root, the logical line with its white space collapsed): why it stays raw
    ("skills/idd-edit/SKILL.md",
     "gh api 'repos/<REPO>/issues/comments/<id>' -X PATCH -F 'body=@<the BACKUP= path from Step 2>'"):
        "disaster recovery typed by a person: it puts back bytes that were public before the edit, and the nets "
        "would refuse a backup that holds an old mention",
}

BODY_FLAG = re.compile(r"(?<![\w-])(--body-file|--body|-b|-F)(?=[\s=]|$)")
# `--field body=`, `--field=body=`, `-f body=`, `-fbody=`, each with a quote before the flag or before `body`
API_BODY = re.compile(r"(?<![\w-])(?:(?:--field|--raw-field)(?:\s+|=)|-[fF](?:\s*|=))['\"]?body="
                      r"|(?<![\w-])--input(?=[\s=]|$)")
TITLE_FLAG = re.compile(r"(?<![\w-])(--title|-t)(?=[\s=]|$)")
API_TITLE = re.compile(r"(?<![\w-])(?:(?:--field|--raw-field)(?:\s+|=)|-[fF](?:\s*|=))['\"]?title=")
RULES = (
    ("gh issue create", lambda s: re.search(r"\bgh\s+issue\s+create\b", s)),
    ("gh issue|pr comment", lambda s: re.search(r"\bgh\s+(issue|pr)\s+comment\b", s)),
    ("gh issue edit with a body", lambda s: re.search(r"\bgh\s+issue\s+edit\b", s) and BODY_FLAG.search(s)),
    ("gh api …/issues with a body", lambda s: re.search(r"\bgh\s+api\b", s) and re.search(r"/issues\b", s)
        and API_BODY.search(s)),
    ("gh pr create", lambda s: re.search(r"\bgh\s+pr\s+create\b", s)),
    ("gh pr edit with a title or a body", lambda s: re.search(r"\bgh\s+pr\s+edit\b", s)
        and (BODY_FLAG.search(s) or TITLE_FLAG.search(s))),
    ("gh api …/pulls with a title or a body", lambda s: re.search(r"\bgh\s+api\b", s) and re.search(r"/pulls\b", s)
        and (API_BODY.search(s) or API_TITLE.search(s))),
)
FENCE = re.compile(r"^\s{0,3}(`{3,}|~{3,})")


def logical_lines(text):
    """(first line number, text) of every command line inside a fenced block, continuation lines joined."""
    fence, start, parts = None, 0, []
    for n, line in enumerate(text.split("\n"), 1):
        m = FENCE.match(line)
        if m and fence is None:
            fence = m.group(1)
            continue
        if m and fence is not None and m.group(1)[0] == fence[0] and len(m.group(1)) >= len(fence) \
                and not line.strip().strip("`~"):
            if parts:
                yield start, " ".join(parts)
            fence, parts = None, []
            continue
        if fence is None:
            continue
        if not parts:
            if line.lstrip().startswith("#"):
                continue
            start = n
        if line.rstrip().endswith("\\"):
            parts.append(line.rstrip()[:-1])
            continue
        parts.append(line)
        yield start, " ".join(parts)
        parts = []
    if parts:
        yield start, " ".join(parts)


def scan(root):
    files = sorted(root.glob("skills/*/SKILL.md")) + sorted(root.glob("references/**/*.md")) + sorted(root.glob("rules/*.md"))
    hits, seen = [], set()
    for path in files:
        rel = path.relative_to(root).as_posix()
        for n, raw in logical_lines(path.read_text(encoding="utf-8")):
            line = " ".join(raw.split())
            if "gh-egress.sh" in line:
                continue
            kind = next((name for name, test in RULES if test(line)), None)
            if kind is None:
                continue
            if (rel, line) in ALLOW:
                seen.add((rel, line))
                continue
            hits.append(f"{rel}:{n}: [{kind}] {line[:200]}")
    stale = [f"{rel}: ALLOW entry matches no line: {line[:120]}" for (rel, line) in ALLOW
             if (rel, line) not in seen and (root / rel).is_file()]
    return hits, stale


def main(argv):
    root = pathlib.Path(__file__).resolve().parent.parent
    if argv[:1] == ["--root"] and len(argv) == 2:
        root = pathlib.Path(argv[1])
    elif argv:
        print(__doc__.split("\n\n")[1].strip(), file=sys.stderr)
        return 2
    if not (root / "skills").is_dir():
        print(f"egress-callsites: no skills directory below {root}", file=sys.stderr)
        return 2
    try:
        hits, stale = scan(root)
    except (OSError, UnicodeDecodeError) as exc:
        print(f"egress-callsites: {exc}", file=sys.stderr)
        return 2
    for line in hits + stale:
        print(line)
    return 1 if hits or stale else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
