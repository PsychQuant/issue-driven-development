"""issuerefs.py — the one definition of "this text references issue N" (references/pr-issue-matching.md, #368).

Two layers, and no third:

  mentioned   the text holds `#N`, where the character before `#` is not one of A-Z a-z 0-9 _ / - and the
              character after the digits is not a digit. That leaves out `repo#7`, `owner/repo#7`, `page.html#7`
              and `#70` for N = 7.
  declared    a line outside a fenced block (``` or ~~~) starts with Refs, Closes, Fixes or Resolves (any case,
              leading spaces allowed) and that line mentions `#N`. Every number on such a line is declared.

A declaration is "this PR addresses the issue"; a mention is context and decides nothing (#366).

Users: scripts/check-existing-work.sh (one number at a time: `precise`, `declares`) and scripts/pr-ref-index.py
(every number of a body: `numbers`). Both forms read the same patterns below; scripts/tests/issue-refs holds them
to one answer. A caller SHALL NOT carry a pattern of its own.
"""
import re

GUARD = r'(?<![A-Za-z0-9_/-])'                     # what may not stand before `#`
DECL = re.compile(r'^\s*(refs|closes|fixes|resolves)\b', re.I)
COMMIT_REFS = re.compile(r'^\s*refs\b', re.I)      # a commit message declares with `Refs` only (E6)
FENCE = re.compile(r'^\s*(```|~~~)')
ANY = re.compile(GUARD + r'#(\d+)(?!\d)')
MAX_DIGITS = 9                                     # longer digit runs are skipped before conversion


def precise(n):
    """The pattern for one issue number."""
    return re.compile(GUARD + r'#%d(?!\d)' % n)


def declares(body, n, rx=DECL):
    """True when a line outside a fenced block starts as `rx` says and mentions `#n`."""
    pat, fenced = precise(n), False
    for line in (body or "").split("\n"):
        if FENCE.match(line):
            fenced = not fenced
            continue
        if not fenced and rx.match(line) and pat.search(line):
            return True
    return False


def _found(text, seen, out):
    for tok in ANY.findall(text):
        if len(tok) > MAX_DIGITS:   # not an issue number; int() also refuses thousands of digits (Python 3.11+)
            continue
        n = int(tok)
        if n > 0 and str(n) == tok and n not in seen:   # `#0` and `#007` are not issue numbers
            seen.add(n)
            out.append(n)


def numbers(body, rx=DECL):
    """(declared, mentioned): the issue numbers of `body`, each list in order of first appearance, no repeats.

    `mentioned` holds every number the body mentions, the declared ones included, and reads fenced blocks too
    (as `precise(n).search(body)` does). `declared` is the part of it that `declares(body, n, rx)` accepts.
    """
    body = body or ""
    declared, mentioned, fenced = [], [], False
    seen = set()
    for line in body.split("\n"):
        if FENCE.match(line):
            fenced = not fenced
            continue
        if not fenced and rx.match(line):
            _found(line, seen, declared)
    _found(body, set(), mentioned)
    return declared, mentioned
