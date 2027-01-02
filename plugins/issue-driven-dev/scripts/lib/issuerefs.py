"""issuerefs.py — the one definition of "this text references issue N" (references/pr-issue-matching.md, #368).

Two layers, and no third:

  mentioned   the text holds `#N`, where the character before `#` is not one of A-Z a-z 0-9 _ / - and the
              character after the digits is not a digit. That leaves out `repo#7`, `owner/repo#7`, `page.html#7`
              and `#70` for N = 7.
  declared    a line outside a fenced block (``` or ~~~; it ends at a fence of the same kind, at least as long) starts with Refs, Closes, Fixes or Resolves (any case,
              leading spaces allowed) and that line mentions `#N`. Every number on such a line is declared.

A declaration is "this PR addresses the issue"; a mention is context and decides nothing (#366).

The lookup of an issue's commits takes one form more (#993): `OWNER/REPO#N`, letter case aside, when OWNER/REPO is the
repository the issue lives in and the caller names it (`git_ere`, `repo`). Any other repository in front stays another
issue, and the two layers above do not take this form.

scripts/release-scope.py asks another question, what a release is about, and nothing is blocked by its answer. For it `behind`
also finds the numbers behind such a word elsewhere in the text. No other caller reads that (#1004).

Users: scripts/check-existing-work.sh (one number at a time: `precise`, `declares`), scripts/pr-ref-index.py
(every number of a body: `numbers`) and scripts/issue-ref.py (the same guards as a pattern for `git log -E --grep`,
`git_ere`, #348). They read the same rule below; scripts/tests/issue-refs and scripts/tests/commit-issue-ref hold them
to one answer. A caller SHALL NOT carry a pattern of its own.
"""
import re

GUARD = r'(?<![A-Za-z0-9_/-])'                     # what may not stand before `#`
DECL = re.compile(r'^\s*(refs|closes|fixes|resolves)\b', re.I)
COMMIT_REFS = re.compile(r'^\s*refs\b', re.I)      # a commit message declares with `Refs` only (E6)
WORDS = re.compile(r'(?<![\w-])(?:refs?|close[sd]?|fix(?:e[sd])?|resolve[sd]?)\b\*{0,2}:?\*{0,2}', re.I)
INLINE = re.compile(r'\s{1,9}#\d+(?!\d)(?:(?:\s{0,9}[,、&]\s{0,9}|\s{1,9}and\s{1,9})#\d+(?!\d))*', re.I)
LINE_END = re.compile(r'[ \t\r]{0,9}\n')
ITEM = re.compile(r'\s{0,9}(?:[-*+]|\d{1,3}[.)])\s{1,9}(?:\[[ xX]\]\s{1,9})?(#\d+)(?!\d)[^\n]*')
FENCE = re.compile(r'^\s*(`{3,}|~{3,})(.*)$')     # a fence line: its run of backticks or tildes, then the rest


def _numbered_outside_fences(body):
    """(index, line) for the lines of `body` that stand outside fenced blocks. A fence opens at a run of three or more backticks (an info
    string without a backtick) or tildes, and closes only at a run of the same character, at least as long, with
    nothing after it: a shorter or other inner fence line is text of the block. An unclosed fence runs to the end."""
    opener = None
    for i, line in enumerate(body.split("\n")):
        m = FENCE.match(line)
        if opener is None:
            if m and not (m.group(1)[0] == "`" and "`" in m.group(2)):
                opener = m.group(1)
                continue
            yield i, line
        elif m and m.group(1)[0] == opener[0] and len(m.group(1)) >= len(opener) and not m.group(2).strip():
            opener = None


def _outside_fences(body):
    """The lines of `body` that stand outside fenced blocks."""
    return (line for _, line in _numbered_outside_fences(body))


ANY = re.compile(GUARD + r'#(\d+)(?!\d)')
MAX_DIGITS = 9                                     # longer digit runs are skipped before conversion


def precise(n):
    """The pattern for one issue number."""
    return re.compile(GUARD + r'#%d(?!\d)' % n)


ERE_GUARD = r'(^|[^A-Za-z0-9_/-])'                 # GUARD, as POSIX ERE (git has no look-behind)
ERE_OWN_GUARD = r'(^|[^A-Za-z0-9_./-])'            # what may not stand before the OWNER of OWNER/REPO#N
ERE_SPECIAL = set('\\.[]()*+?{}|^$')
REPO = re.compile(r'(?:[A-Za-z0-9.-]+(?::[0-9]+)?/)?([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)')


def owner_repo(repo):
    """OWNER/REPO of a repository given as [HOST/]OWNER/REPO, or None when it is not one."""
    m = REPO.fullmatch(repo)
    return m.group(1) if m and not set(m.group(1).split('/')) & {'.', '..'} else None


def git_ere(n, then=None, repo=None):
    """`precise(n)` as a POSIX extended regular expression, for `git log -E --grep` (#348).

    With `repo`, the repository the issue lives in, `OWNER/REPO#N` of that repository counts too, in any letter case
    (#993). Each letter becomes a bracket pair: git's -i would read the text of `then` without its letter case too.
    Without `then`, the number ends where a non-digit or the end of the line follows. With `then`, that literal text
    follows the number instead (escaped); it must start with something other than a digit, or it would extend the
    number. `^` and `$` are line anchors in a commit message, so a reference on any line of the message counts."""
    front = ERE_GUARD
    if repo is not None:
        own = owner_repo(repo)
        if own is None:
            raise ValueError("the repository is not OWNER/REPO")
        own = ''.join('[%s%s]' % (c.upper(), c.lower()) if c.isalpha() else '[.]' if c == '.' else c for c in own)
        front = '(%s|%s%s)' % (ERE_GUARD, ERE_OWN_GUARD, own)
    if then is None:
        return front + '#%d([^0-9]|$)' % n
    if not then or then[0].isdigit():
        raise ValueError("the text after the number must start with something other than a digit")
    return front + '#%d' % n + ''.join('\\' + c if c in ERE_SPECIAL else c for c in then)


def declares(body, n, rx=DECL):
    """True when a line outside a fenced block starts as `rx` says and mentions `#n`."""
    pat = precise(n)
    return any(rx.match(line) and pat.search(line) for line in _outside_fences(body or ""))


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
    declared, mentioned = [], []
    seen = set()
    for line in _outside_fences(body):
        if rx.match(line):
            _found(line, seen, declared)
    _found(body, set(), mentioned)
    return declared, mentioned


def behind(text):
    """The issue numbers behind a declaring word, wherever in a line: `- a thing. **Closes** #5, #6`. Or the first number of
    each item of a list right below such a word. `text` holds no code: a caller that reads Markdown takes it out first."""
    out, seen = [], set()
    for m in WORDS.finditer(text):
        at = INLINE.match(text, m.end())
        if at:
            _found(at.group(), seen, out)
            continue
        end = LINE_END.match(text, m.end())
        item = end and ITEM.match(text, end.end())
        while item:
            _found(item.group(1), seen, out)
            item = ITEM.match(text, item.end())
    return out
