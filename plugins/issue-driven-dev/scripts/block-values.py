#!/usr/bin/env python3
"""block-values.py — the shape check a bash block runs on the values it carries (#414; spec skill-block-values).

    block-values.py KIND=VALUE [KIND=VALUE …]

Every Bash tool call is a new shell, so a block of a SKILL.md cannot read a variable an earlier block set. A block
that needs the issue number therefore carries it as a single-quoted literal, written in the skill as a placeholder:

    NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'
    python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" || exit 1

Whoever runs the block puts the value in place of the placeholder and keeps the single quotes. This helper stops the
block when a placeholder was left as it is, a value is empty, or a value has the wrong shape. Without it an empty
issue number reached `gh`, the read failed or returned nothing, and a gate passed on an empty body.

The kinds are a closed list of six:
    issue   one issue number: digits, no leading zero, no `#`
    issues  one or more issue numbers separated by blanks
    repo    owner/name
    dir     an absolute path of a directory that exists
    file    an absolute path of a regular file that exists and is not empty
    scrub   the privacy level a write is attested at: enforce, warn or light

Stdout: for `issues`, the numbers one per line, in the order given, a repeat once. Nothing for the other kinds,
and nothing at all when any value is refused (a loop over the output must not run on part of a list).
Stderr: one `block-values:` line per refused value.
Exit: 0 every value has its shape · 1 a value is refused · 2 usage (no argument, no `=`, an unknown kind, a kind twice).
"""
import os
import re
import sys

ISSUE_RE = re.compile(r"[1-9][0-9]{0,9}")
# `_` in the owner: an account of GitHub Enterprise Managed Users is name_shortcode
REPO_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9_-]{0,38}/[A-Za-z0-9._-]{1,100}")
KINDS = ("issue", "issues", "repo", "dir", "file", "scrub")
SCRUB_LEVELS = ("enforce", "warn", "light")


def shown(value):
    """The value as it may be printed: printable ASCII only (the terminal's encoding is not known), cut at 60."""
    text = "".join(c if " " <= c <= "~" else "?" for c in value)
    return text if len(text) <= 60 else text[:60] + "..."


def unfilled(value):
    """Why the value is taken for a placeholder that was left as it is, or None."""
    return "was not filled in: the block still has the placeholder %s" % shown(value) if "<" in value or ">" in value else None


def problem(kind, value):
    """Why the value is refused, or None."""
    if value.strip() == "":
        return "is empty"
    if unfilled(value):
        return unfilled(value)
    if kind == "issue":
        return None if ISSUE_RE.fullmatch(value) else "is not an issue number (digits only, no #): %s" % shown(value)
    if kind == "issues":
        bad = [t for t in value.split() if not ISSUE_RE.fullmatch(t)]
        return "has an entry that is not an issue number (digits only, no #): %s" % shown(bad[0]) if bad else None
    if kind == "repo":
        ok = REPO_RE.fullmatch(value) and value.split("/", 1)[1] not in (".", "..")
        return None if ok else "is not owner/name: %s" % shown(value)
    if kind == "scrub":
        return None if value in SCRUB_LEVELS else "is not enforce, warn or light: %s" % shown(value)
    if not os.path.isabs(value):
        return "is not an absolute path: %s" % shown(value)
    if kind == "dir":
        return None if os.path.isdir(value) else "is not a directory that exists: %s" % shown(value)
    if not os.path.isfile(value):
        return "is not a file that exists: %s" % shown(value)
    try:
        return None if os.path.getsize(value) > 0 else "is an empty file: %s" % shown(value)
    except OSError:
        return "cannot be read: %s" % shown(value)


def main(argv):
    pairs, seen = [], set()
    for arg in argv:
        kind, eq, value = arg.partition("=")
        if not eq or kind not in KINDS or kind in seen:
            sys.stderr.write("usage: block-values.py KIND=VALUE ...   (KIND is one of %s, each at most once)\n"
                             % ", ".join(KINDS))
            return 2
        seen.add(kind)
        pairs.append((kind, value))
    if not pairs:
        sys.stderr.write("usage: block-values.py KIND=VALUE ...   (KIND is one of %s)\n" % ", ".join(KINDS))
        return 2
    refused = False
    for kind, value in pairs:
        why = problem(kind, value)
        if why:
            refused = True
            sys.stderr.write("block-values: %s %s\n" % (kind, why))
    if refused:
        sys.stderr.write("block-values: the block stops here. Put each value in its single quotes and run it again "
                         "(references/self-contained-blocks.md).\n")
        return 1
    for kind, value in pairs:
        if kind == "issues":
            out = []
            for tok in value.split():
                if tok not in out:
                    out.append(tok)
            print("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
