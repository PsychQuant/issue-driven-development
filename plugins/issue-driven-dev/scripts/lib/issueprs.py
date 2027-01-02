"""issueprs.py — the pull requests of an issue, looked up where the code is (#813, #816, #817).

`idd-close` looked for an issue's pull requests only in the repository the issue lives in. With a separate code
repository the pull request is opened in the code repository and cites the issue as `OWNER/REPO#N`. This module is
the one lookup for that: scripts/check-existing-work.sh asks it before work starts (#861), scripts/issue-prs.py prints it for the skill, scripts/marketplace-members.py reads the files
of the merged ones, scripts/ic-stale.py reads their commits.

Where the pull requests are looked for — `place(cwd, issue_repo)`, only these four, no fifth is inferred:
    same        origin of the clone is the issue's repository (scripts/origin-repo.py): that repository, and a
                pull request cites the issue as `#N` (the guards of references/pr-issue-matching.md) or by the full
                form `OWNER/REPO#N` of that repository (#993).
    other       origin is another repository on github.com (a separate code repository, a fork, an unrelated clone
                used with --repo): that repository, and a pull request cites the issue only by the full form
                `OWNER/REPO#N` of the issue's repository. A bare `#N` there is that repository's own number.
    not-github  origin is another repository on another host: not looked at.
    unknown     there is no origin, or its URL does not read as a repository: not looked at.

A pull request created before the issue is never one of its pull requests (#305). It DECLARES the issue when a line
of its body outside a code fence begins with Refs, Closes, Fixes or Resolves and holds the reference; otherwise it
only mentions it.

GitHub is read through REST (lib/gh_rest.py; `gh pr list` is GraphQL, which cloud sessions block, #416). The list is
asked newest-created first and reading stops at the first pull request created before the issue, so the number of
requests follows the issue's age, not the repository's size. A list still running after MAX_PAGES pages was not read
whole: `complete` is False then, and "nothing found" is not "there is none".
"""
import itertools
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import gh_rest   # noqa: E402
import issuerefs  # noqa: E402  the bounded rule of "this text names issue N" (#368)

PAGE = 100
MAX_PAGES = 10
MAX_FILES = 3000      # GitHub lists at most this many files of one pull request
DECL = re.compile(r"^\s*(refs|closes|fixes|resolves)\b", re.I)
_REPO = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")
_CONTROL = re.compile(r"[\x00-\x1f\x7f-\x9f\u200b-\u200f\u2028-\u202e\u2066-\u2069]")


class Unread(Exception):
    """A lookup did not give an answer; the message says which one."""


def shown(text, limit=120):
    """Repository text (a subject, a title) as one printable line."""
    text = _CONTROL.sub("?", str(text or "")).strip()
    return text if len(text) <= limit else text[:limit - 1] + "…"


def place(cwd, issue_repo):
    """(kind, the repository to read: OWNER/REPO or HOST/OWNER/REPO, or None) — see the module docstring."""
    import importlib.util
    path = os.path.join(os.path.dirname(os.path.dirname(os.path.realpath(__file__))), "origin-repo.py")
    spec = importlib.util.spec_from_file_location("idd_origin_repo", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    answer = mod.compare(cwd, issue_repo)
    if answer == "same":
        return "same", issue_repo
    if answer.startswith("other "):
        host, _, name = answer[len("other "):].partition("/")
        return ("other", f"github.com/{name}") if host == "github.com" else ("not-github", f"{host}/{name}")
    return "unknown", None


def name_of(repo):
    """OWNER/REPO of a repository given with or without its host, for a line a person reads."""
    return gh_rest.split_repo(repo)[1]


def reference(n, issue_repo=None):
    """The regex of a reference to issue n: `#n`, or with issue_repo the full form `OWNER/REPO#n` only."""
    n = int(n)
    if issue_repo is None:
        return issuerefs.precise(n)   # the one rule of a bare reference (#368)
    if not _REPO.fullmatch(issue_repo):
        raise Unread("the issue's repository is not OWNER/REPO")
    return re.compile(r"(?<![A-Za-z0-9_./-])%s#%d(?!\d)" % (re.escape(issue_repo), n), re.I)


def declares(body, rx):
    """A line outside a fenced block starts with Refs, Closes, Fixes or Resolves and matches `rx`. The fences are
    those of lib/issuerefs.py: a fence closes only at a run of the same character, at least as long (#860 review)."""
    return any(DECL.match(line) and rx.search(line) for line in issuerefs._outside_fences(body or ""))


def _api(repo, tail, what):
    """GET repos/<repo>/<tail>; repo is OWNER/REPO or HOST/OWNER/REPO."""
    try:
        host, name = gh_rest.split_repo(repo)
        return gh_rest.api(f"repos/{name}/{tail}" if tail else f"repos/{name}", host, what)
    except gh_rest.UsageError as exc:
        raise Unread("not a repository name") from exc
    except gh_rest.GhError as exc:
        raise Unread(shown(exc, 200)) from exc


def issue_created(issue_repo, n):
    """When issue n of issue_repo was created (ISO 8601, as GitHub writes it)."""
    data = _api(issue_repo, f"issues/{int(n)}", "the issue")
    created = data.get("created_at") if isinstance(data, dict) else None
    if not isinstance(created, str) or not re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", created):
        raise Unread("the issue's creation time could not be read")
    return created


def listed(repo, state, since, heads=None):
    """(complete, [pull request as GitHub answers it]) of `repo` in `state` (open | merged) created at `since` or later,
    newest first. One read serves every issue asked about (#581, #861): `matching` picks an issue's own out of it.
    `heads`, a set, gets the head commit of every merged pull request on the pages read, the ones created before `since`
    among them: whether a branch is what a merge left behind does not depend on when an issue was opened. With `heads`
    the pages overlap (gh_rest.steady_pages), so that no pull request is missed when one leaves the list meanwhile (#955)."""
    rest = {"open": "open", "merged": "closed"}[state]
    found, have = [], set()

    def read(size, page):
        data = _api(repo, f"pulls?state={rest}&sort=created&direction=desc&per_page={size}&page={page}",
                    "the pull request list")
        if not isinstance(data, list):
            raise Unread("the pull request list is not a list")
        return data

    pages = gh_rest.steady_pages(read) if heads is not None else \
        ((rows, len(rows) < PAGE) for rows in (read(PAGE, page) for page in range(1, MAX_PAGES + 1)))
    for data, last in itertools.islice(pages, MAX_PAGES + (heads is not None)):   # one more, for the rows that are read twice
        if heads is not None:
            heads.update(it["head"]["sha"] for it in data if isinstance(it, dict) and it.get("merged_at")
                         and isinstance(it.get("head"), dict) and isinstance(it["head"].get("sha"), str))
        for it in data:
            created = it.get("created_at") if isinstance(it, dict) else None
            if not isinstance(created, str):
                raise Unread("a pull request has no creation time")
            if created < since:
                return True, found
            if state == "merged" and not it.get("merged_at") or heads is not None and it.get("number") in have:
                continue
            found.append(it)
            have.add(it.get("number"))
        if last:
            return True, found
    return False, found


def matching(items, rx, since):
    """The pull requests of `listed` whose body matches rx and that were created at `since` or later. Each: number, url,
    head, sha, merged_at, merge_sha, declared."""
    found = []
    for it in items:
        body = it.get("body") if isinstance(it.get("body"), str) else ""
        if it["created_at"] < since or not rx.search(body):
            continue
        number, head = it.get("number"), it.get("head") if isinstance(it.get("head"), dict) else {}
        sha = head.get("sha")
        if type(number) is not int or number < 1 or not isinstance(sha, str) or not re.fullmatch(r"[0-9a-f]{40,64}", sha):
            raise Unread("a pull request has no number or head commit")
        merge_sha = it.get("merge_commit_sha")
        found.append({"number": number, "url": shown(it.get("html_url"), 300), "head": shown(head.get("ref"), 200),
                      "sha": sha, "merged_at": it.get("merged_at") or "",
                      "merge_sha": merge_sha if isinstance(merge_sha, str) and re.fullmatch(r"[0-9a-f]{40,64}", merge_sha) else "",
                      "declared": declares(body, rx)})
    return found


def find(repo, state, rx, since):
    """(complete, [pull request]) of `repo` in `state` whose body matches rx and that were created at `since` or later,
    newest first (`listed`, then `matching`)."""
    complete, items = listed(repo, state, since)
    return complete, matching(items, rx, since)


def lookup(cwd, issue_repo, n, state):
    """{"kind", "repo", "complete", "prs"} for issue n. kind is one of place(); with not-github or unknown nothing is
    read and prs is None. Raises Unread when GitHub could not be read."""
    kind, repo = place(cwd, issue_repo)
    if kind not in ("same", "other"):
        return {"kind": kind, "repo": repo, "complete": False, "prs": None}
    home = gh_rest.split_repo(issue_repo)[1]
    rx = reference(n, home)
    if kind == "same":   # there `#n` and the full form are the same issue, as in the commits (issuerefs.git_ere, #993)
        rx = re.compile(f"{reference(n).pattern}|{rx.pattern}", re.I)
    complete, prs = find(repo, state, rx, issue_created(issue_repo, n))
    return {"kind": kind, "repo": repo, "complete": complete, "prs": prs}


def mergeable(repo, number):
    """MERGEABLE | CONFLICTING | UNKNOWN of one pull request."""
    try:
        data = _api(repo, f"pulls/{int(number)}", "the pull request")
    except Unread:
        return "UNKNOWN"
    value = data.get("mergeable") if isinstance(data, dict) else None
    return "MERGEABLE" if value is True else "CONFLICTING" if value is False else "UNKNOWN"


def files(repo, number):
    """Every path the pull request changed (a moved file at its old and its new path). Raises Unread unless the
    list was read whole: its length must be the pull request's own `changed_files`."""
    one = _api(repo, f"pulls/{int(number)}", "the pull request")
    want = one.get("changed_files") if isinstance(one, dict) else None
    if type(want) is not int or want < 0 or want >= MAX_FILES:
        raise Unread(f"the file count of pull request #{number} could not be read, or is at GitHub's limit")
    paths, count = set(), 0
    for page in range(1, MAX_FILES // PAGE + 2):
        data = _api(repo, f"pulls/{int(number)}/files?per_page={PAGE}&page={page}", "the pull request's files")
        if not isinstance(data, list):
            raise Unread("the file list is not a list")
        for it in data:
            name = it.get("filename") if isinstance(it, dict) else None
            if not isinstance(name, str) or not name:
                raise Unread("a file of the pull request has no name")
            count += 1
            paths.add(name)
            if isinstance(it.get("previous_filename"), str) and it["previous_filename"]:
                paths.add(it["previous_filename"])
        if len(data) < PAGE:
            break
    if count != want:
        raise Unread(f"pull request #{number} lists {want} changed files and {count} were read")
    return sorted(paths)


def commits(repo, number):
    """[(sha, author date, subject)] of the pull request's own commits, merge commits left out (GitHub lists at
    most 250)."""
    out = []
    for page in range(1, 4):
        data = _api(repo, f"pulls/{int(number)}/commits?per_page={PAGE}&page={page}", "the pull request's commits")
        if not isinstance(data, list):
            raise Unread("the commit list is not a list")
        for it in data:
            commit = it.get("commit") if isinstance(it, dict) and isinstance(it.get("commit"), dict) else {}
            author = commit.get("author") if isinstance(commit.get("author"), dict) else {}
            sha, when = it.get("sha") if isinstance(it, dict) else None, author.get("date")
            if not isinstance(sha, str) or not isinstance(when, str):
                raise Unread("a commit of the pull request has no id or date")
            if isinstance(it.get("parents"), list) and len(it["parents"]) > 1:
                continue      # "Merge branch main into …" brings no work of the issue
            out.append((sha, when, shown((commit.get("message") or "").split("\n", 1)[0])))
        if len(data) < PAGE:
            break
    return out
