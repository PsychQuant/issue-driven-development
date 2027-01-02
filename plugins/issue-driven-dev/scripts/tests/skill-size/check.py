#!/usr/bin/env python3
"""check.py — the size limits of the SKILL.md files that were made smaller (#781).

usage: check.py <skills-dir> <limits.tsv>

limits.tsv has one row for each skill that is held to a size, `<skill><TAB><limit in bytes><TAB><reason>`; blank lines and
lines that begin with # are skipped. The limit is a multiple of 4096. The reason is `<limit in KB> KB since #<issue>: <why>`.
It names the limit, so a number that was raised alone fails, and whoever raises it has the reason in front of them. That
needs no older version of the file, which a checkout of one commit (GitHub's runners) does not have. A reason in which only
the KB was changed passes: whether the words fit the new limit is for the review.

Bytes, not characters: a line of Chinese takes three times the bytes of its characters, and bytes are what is loaded.

Exit: 0 within the limits · 1 a skill is over its limit, or a row is not as above · 2 something cannot be read
"""
import os
import re
import sys

STEP = 4096


def rows(text):
    """[(skill, limit as written, reason)]; a column that is not there is ''."""
    lines = (l.rstrip("\r\n") for l in text.split("\n"))
    return [tuple((l.split("\t", 2) + ["", ""])[:3]) for l in lines if l.strip() and not l.startswith("#")]


def judge(sizes, table):
    """(the lines to print, how many of them are failures)."""
    out, bad, seen = [], 0, set()

    def fail(name, why):
        nonlocal bad
        bad += 1
        out.append("FAIL   %s: %s" % (name, why))

    for name, number, reason in table:
        if name in seen:
            fail(name, "has two rows")
            continue
        seen.add(name)
        limit = int(number) if re.fullmatch(r"[0-9]{1,9}", number) else 0
        if name not in sizes:
            fail(name, "there is no such SKILL.md")
        elif not limit or limit % STEP:
            fail(name, "the limit %r is not a multiple of %d" % (number, STEP))
        elif not re.match(r"%d KB since #[0-9]+: \S" % (limit // 1024), reason):
            fail(name, "the reason of this limit has to read `%d KB since #<issue>: <why>`, and it is %r" % (limit // 1024, reason))
        elif sizes[name] > limit:
            fail(name, "%d bytes, and its limit is %d. Mechanical steps belong in scripts/, reasons in references/; when the "
                       "text has to stay in the skill, raise the limit and write why" % (sizes[name], limit))
        elif limit - sizes[name] >= STEP:
            out.append("LOWER  %s: %d bytes; the limit can be %d" % (name, sizes[name], -(-sizes[name] // STEP) * STEP))
        else:
            out.append("OK     %s: %d bytes of %d" % (name, sizes[name], limit))
    if not table:
        fail("limits", "no row, so nothing is held")
    rest = sorted(set(sizes) - seen)
    if rest:
        out.append("not judged, no row yet: " + " ".join(rest))
    return out, bad


def main(argv):
    if len(argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    skills, limits = argv
    try:
        files = {n: os.path.join(skills, n, "SKILL.md") for n in os.listdir(skills)}
        sizes = {n: os.path.getsize(p) for n, p in files.items() if os.path.isfile(p)}
        with open(limits, encoding="utf-8") as f:
            table = rows(f.read())
    except (OSError, ValueError) as e:
        print("skill-size: cannot read: %s" % e, file=sys.stderr)
        return 2
    out, bad = judge(sizes, table)
    print("\n".join(out))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
