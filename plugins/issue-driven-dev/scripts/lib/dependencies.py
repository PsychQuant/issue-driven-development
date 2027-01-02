"""dependencies.py — what an issue waits for before rest mode may run it (#1000).

/idd-issue --blocked-by writes a dependency in two places: GitHub's own list, and a line `> Blocked by #M` in the body (the
only one of the two in a cloud session, where the other write is blocked). Both are read, and either one is enough. A
person may add a reason: `> Blocked by #M — reason` or `> Blocked by #M (reason)`, when the reason names no other issue.

The line counts as GitHub renders it: a line of a quote that stands at the top level of the body. One in a code block, an
HTML comment, a list or a quote in a quote is no dependency. A line there that begins with "Blocked by" and goes on in
any other way is not guessed at: the dependencies of that issue count as unread.

An issue that was closed as a duplicate still holds back: the work may be open under the other number, which nothing here
says for sure. Any other closed one holds nothing back.

GitHub's list is asked for only when the issue says that it has one (`issue_dependencies_summary`, which every issue of
REST carries). Fewer entries than that count mean that some cannot be seen from here: unread.

Nothing here ends a command: what cannot be read is a reason (`unread`) of that one issue.
"""

import re

import rendered
from ghread import Stop, Unread, gh_json, gh_paginated, refused, why_unread

LINE_RE = re.compile(r"Blocked by #([1-9][0-9]{0,8})(?:\s*[—(（](.*))?")
SECOND_RE = re.compile(r"#[0-9]|\bGH-[0-9]|/(?:issues|pull)/[0-9]", re.IGNORECASE)   # the reason names an issue too: which one is waited for?
OPENS_RE = re.compile(r"blocked by\b", re.IGNORECASE)


def body_targets(root):
    """([issue numbers], [lines that begin like one and cannot be read]) of a rendered body (rendered.parse)."""
    numbers, odd = [], []
    for quote in [c for c in root.children if isinstance(c, rendered.Node) and c.tag == "blockquote"]:
        for el, run, _ in rendered.lines(quote):
            if el is not quote and not (el.tag == "p" and el.parent is quote):   # a quote, a list or a table in the quote
                continue
            for text in rendered.raw_line_texts(run):
                exact = LINE_RE.fullmatch(text)
                if exact and not SECOND_RE.search(exact.group(2) or ""):
                    numbers.append(int(exact.group(1)))
                elif OPENS_RE.match(text):
                    odd.append(text)
    return list(dict.fromkeys(numbers)), odd


def summaries(repo):
    """{number: issue_dependencies_summary} of the open issues: one request for each 100."""
    got = gh_paginated(f"repos/{repo}/issues?state=open&per_page=100", "[.[] | {number, issue_dependencies_summary}]",
                       "the dependencies of the open issues")
    if not all(isinstance(x, dict) for x in got):
        raise Unread("could not read the dependencies of the open issues: an entry of the answer is no issue")
    return {x.get("number"): x.get("issue_dependencies_summary") for x in got}


def _repo_of(issue, repo):
    """The repository an answer of REST is about; `repo` in the spelling of this run when it is the same one."""
    theirs = "/".join(str(issue.get("repository_url") or "").split("/")[-2:])
    return repo if not theirs or theirs.lower() == repo.lower() else theirs


def passing(exc):
    """Whether a read failed in a way that says nothing of the dependency itself: not when GitHub refused it or the issue is
    gone, and not when its answer was read and was no good."""
    return isinstance(exc, Unread) and not refused(str(exc)) and "(HTTP 410)" not in str(exc)


class Reader:
    """The dependencies of the issues of one repository, for one command: an issue that several wait for is asked for once.
    `open_now`: the numbers of the open issues, when the command has read them."""

    def __init__(self, repo, open_now=()):
        self.repo = repo
        self._state = {n: (n, repo, "open", None) for n in open_now}

    def _one(self, issue, what):
        """(number, repository, state, why it was closed) of an issue as REST gives it."""
        if not isinstance(issue, dict) or issue.get("state") not in ("open", "closed") or not isinstance(issue.get("number"), int):
            raise Unread(f"could not read {what}: the answer is no issue with a state")
        return issue["number"], _repo_of(issue, self.repo), issue["state"], issue.get("state_reason")

    def _named(self, n):
        """What GitHub says of #n of this repository, which a line of the body names."""
        if n not in self._state:
            try:
                got = gh_json(["api", f"repos/{self.repo}/issues/{n}"], f"#{n}")
                if isinstance(got, dict) and "pull_request" in got:
                    raise Stop(f"could not read #{n}: it is a pull request, not an issue")
                self._state[n] = self._one(got, f"#{n}")
            except Stop as exc:
                self._state[n] = type(exc)(f"#{n}: {why_unread(exc)}")
        if isinstance(self._state[n], Stop):
            raise self._state[n]
        return self._state[n]

    def _native(self, n, summary):
        """GitHub's own list of what #n waits for. `summary` is its issue_dependencies_summary."""
        total = summary.get("total_blocked_by") if isinstance(summary, dict) else None
        if not isinstance(total, int) or isinstance(total, bool):
            raise Stop("GitHub's answer has no count of them")
        if total == 0:
            return []
        what = f"what #{n} depends on"
        got = [self._one(x, what) for x in gh_paginated(
            f"repos/{self.repo}/issues/{n}/dependencies/blocked_by?per_page=100",
            "[.[] | {number, state, state_reason, repository_url}]", what)]
        if len({x[:2] for x in got}) < total:
            raise Stop(f"GitHub counts {total} and shows {len(got)}: the others cannot be seen from here")
        return got

    def read(self, n, summary, root):
        """{"open": [(number, repository)], "duplicate": likewise, closed as one, "released": [(number, repository, reason)],
        "unread": str, "failed": whether a read failed that may work the next time} for #n."""
        numbers, odd = body_targets(root)
        why, found, failed = [f"this line cannot be read: {text[:80]} — write `> Blocked by #N` or `> Blocked by #N — reason`, "
                              "one issue a line" for text in odd], {}, False
        try:
            native = self._native(n, summary)
        except Stop as exc:
            native = []
            why.append(why_unread(exc))
            failed = passing(exc)
        for got in native:
            found[got[0], got[1].lower()] = got
        for m in numbers:
            try:
                got = self._named(m)
                found.setdefault((got[0], got[1].lower()), got)
            except Stop as exc:
                why.append(str(exc))
                failed = failed or passing(exc)
        entries = [found[k] for k in sorted(found, key=lambda k: (k[1] != self.repo.lower(), k[1], k[0]))]
        return {"open": [e[:2] for e in entries if e[2] == "open"],
                "duplicate": [e[:2] for e in entries if e[2] == "closed" and e[3] == "duplicate"],
                "released": [(e[0], e[1], e[3]) for e in entries if e[2] == "closed" and e[3] not in (None, "completed", "reopened", "duplicate")],
                "unread": "; ".join(why), "failed": failed}

    def name(self, number, repo):
        return f"#{number}" if repo == self.repo else f"{repo}#{number}"

    def says(self, found, ring=()):
        """What the list and the report say of an issue with these dependencies; '' when nothing holds it back. `ring`:
        the issues that wait for each other, this one among them (rings)."""
        parts = []
        if found["open"]:
            parts.append("waits for " + ", ".join(self.name(*x) for x in found["open"]))
            if ring:
                parts.append("these wait for each other: " + ", ".join(f"#{n}" for n in ring))
        if found["duplicate"]:
            parts.append("depends on " + ", ".join(self.name(*x) for x in found["duplicate"])
                         + ", which was closed as a duplicate: point the dependency at the issue it duplicates")
        if found["unread"]:
            parts.append(f"its dependencies could not be read: {found['unread']}")
        return "; ".join(parts)

    def let_go(self, found):
        """What is said of a dependency that was closed without having been done: it holds nothing back any more."""
        return ", ".join(f"{self.name(n, repo)} was closed as {str(why).replace('_', ' ')}" for n, repo, why in found["released"])


def rings(waits):
    """{issue: the issues that wait for each other, this one among them}, from {issue: [the issues it waits for]}."""
    reach = {}
    for n in waits:
        seen, todo = set(), list(waits[n])
        while todo:
            m = todo.pop()
            if m not in seen:
                seen.add(m)
                todo += waits.get(m, [])
        reach[n] = seen
    return {n: sorted(m for m in reach[n] if n in reach.get(m, ())) for n in waits if n in reach[n]}
