#!/usr/bin/env python3
"""gh_rest.py — read GitHub through the REST API, in the field shapes of `gh … --json` (#416).

Claude Code cloud sessions block GitHub GraphQL, and every `gh issue …` / `gh pr …` / `gh repo view`
porcelain call is GraphQL underneath; `gh api` REST works everywhere. Scripts read through this
module (via the shell entry `gh-rest.sh`) instead of porcelain, so one place owns the REST →
porcelain field mapping, the paging, and the error hints (capability cloud-session-runtime). The process runner is
ghread.py's: the close stage and rest mode read GitHub through that module, with fields of their own.

Read-only by construction: there is no write subcommand. Issue writes go through gh-egress.sh,
whose transport (gh_egress_rest.py) imports the shared helpers below.

Usage (stdout: JSON; exit 0 ok · 1 GitHub/gh failure · 2 usage error):
  gh-rest.sh issue-view <N|issue URL> [--repo R] [--allow-pr] --json f1,f2,…
  gh-rest.sh issue-list [--repo R] [--state open|closed|all] [--label L]… [--sort created|updated]
                        [--closed-since DATE] [--limit N] --json …
                        (comments: fully paged per issue — one call per issue; --closed-since keeps issues
                         closed on/after DATE — YYYY-MM-DD or an ISO timestamp, normalised to UTC — and --limit
                         counts the kept ones)
  gh-rest.sh pr-list    [--repo R] [--state open|closed|merged|all] [--head BRANCH] [--limit N] --json …
                        (mergeable: one single-PR call per PR — the list endpoint does not carry it;
                         --head: pull requests whose head branch has that name, a fork's included, as `gh pr list --head`)
  gh-rest.sh pr-view    <N|pull request URL> [--repo R] --json …
  gh-rest.sh repo-view  [--repo R] --json …
R is OWNER/REPO, HOST/OWNER/REPO or a repository URL. Without it: GH_REPO, then the git remotes of the current
directory, in gh's own order (current_repo). The host goes to gh as --hostname whenever it is known; a bare
OWNER/REPO means gh's default host, as it does for `gh issue … --repo`.
issue-view refuses a pull request (REST serves both from issues/N); --allow-pr reads it, its state MERGED included.

Test override: IDD_GH_BIN (gh binary to call; default gh).
"""
import argparse
import concurrent.futures
import datetime
import json
import os
import re
import sys
import urllib.parse

sys.dont_write_bytecode = True   # run from the plugin's own directory: leave no __pycache__ there
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ghread  # noqa: E402  the one process runner of the GitHub helpers (run_cmd)

PAGE = 100
DEFAULT_LIMIT = 30  # gh's own default for list commands

ISSUE_FIELDS = ("number", "title", "state", "body", "url", "createdAt", "updatedAt", "closedAt",
                "author", "labels", "assignees", "milestone", "comments", "id")
PR_FIELDS = ("number", "title", "body", "state", "url", "createdAt", "updatedAt", "closedAt", "mergedAt",
             "headRefName", "headRefOid", "baseRefName", "isDraft", "author", "mergeable", "isCrossRepository")
REPO_FIELDS = ("nameWithOwner", "defaultBranchRef", "isFork", "visibility", "url", "viewerPermission", "isPrivate",
               "parent")

PLACEHOLDER = "{owner}/{repo}"

# Owner / repository names and hosts that may enter a REST path. Strict on purpose: a `#`, `?`, `.`/`..`
# segment or `user@` in an issue URL once turned `edit <url> --remove-label x` into DELETE /repos/o/r
# (#416 verify, security lens). `.` and `..` match the name class, so they are refused separately.
_NAME = re.compile(r"[A-Za-z0-9_.-]+")
_HOST = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?(?::[0-9]+)?")


def _name_ok(part):
    return bool(_NAME.fullmatch(part)) and part not in (".", "..")


class GhError(Exception):
    """A gh call failed. `exit_code` is gh's own code; `hint` is an optional extra line."""

    def __init__(self, message, hint=None, exit_code=1):
        super().__init__(message)
        self.hint = hint
        self.exit_code = exit_code


class UsageError(Exception):
    pass


def gh_bin():
    return os.environ.get("IDD_GH_BIN") or "gh"


def _host(name):
    """gh's normalisation: lower case, without `www.`; ssh.github.com is GitHub's SSH-over-HTTPS host."""
    name = re.sub(r"^www\.", "", name.lower())
    return "github.com" if name == "ssh.github.com" else name


def parse_repo_url(url):
    """(host, 'OWNER/REPO', over ssh) of https://HOST/O/R[.git], ssh://[user@]HOST[:port]/O/R or [user@]HOST:O/R, else
    None. The URL of a remote can hold a credential: callers never print it."""
    m = (re.fullmatch(r"(?P<s>https?)://(?:[^/@]*@)?(?P<h>[^/@]+)/(?P<p>[^?#]+)", url)
         or re.fullmatch(r"(?P<s>(?:git\+)?ssh|git)://(?:[^/@]*@)?(?P<h>[^/@:]+)(?::[0-9]*)?/(?P<p>[^?#]+)", url)
         or re.fullmatch(r"(?:(?P<s>[^/@:]+)@)?(?P<h>[^/@:]+):(?P<p>(?!//)[^:?#]+)", url))
    if not m:
        return None
    parts = re.sub(r"\.git$", "", m["p"].strip("/")).split("/")
    if len(parts) != 2 or not _HOST.fullmatch(m["h"]) or not all(_name_ok(p) for p in parts):
        return None
    return _host(m["h"]), "/".join(parts), not re.match(r"(https?|git)://", url)


def split_repo(spec):
    """OWNER/REPO | HOST/OWNER/REPO | a repository URL | None → (host or None, 'OWNER/REPO' or the gh placeholder).
    None as the host: a bare OWNER/REPO, which gh takes to be on its default host."""
    if not spec:
        return current_repo()
    parts = spec.split("/")
    if len(parts) == 2 and all(_name_ok(p) for p in parts):
        return None, spec
    if len(parts) == 3 and _HOST.fullmatch(parts[0]) and all(_name_ok(p) for p in parts[1:]):
        return _host(parts[0]), f"{parts[1]}/{parts[2]}"
    url = parse_repo_url(spec) if re.match(r"(https?|ssh)://|git@", spec) else None
    if url:
        return (_ssh_host(url[0]) if url[2] else url[0]), url[1]
    raise UsageError(f"bad repository '{spec}' (expected OWNER/REPO, HOST/OWNER/REPO or a repository URL)")


def _lines(cmd):
    try:
        rc, out, _ = ghread.run_cmd(cmd)
    except ghread.Stop:
        return []
    return out.splitlines() if rc == 0 else []


def _ssh_host(host):
    """The HostName of an ssh alias (`git@github-work:o/r`), as gh reads it."""
    if host == "github.com":
        return host
    name = next((line.split(" ", 1)[1] for line in _lines(["ssh", "-G", host]) if line.startswith("hostname ")), host)
    return _host(name) if _HOST.fullmatch(name) else host


def current_repo():
    """The repository gh means without --repo: GH_REPO, else a remote of the current directory — the one `gh repo
    set-default` marked, else upstream, github, origin, then the others. Host and name come from the same source. That
    remote or none: when it names no repository or a host gh has no login for, while another remote does, this refuses. (None,
    the gh placeholder) when no remote names a repository: a write then refuses, and a read leaves the answer to gh."""
    if os.environ.get("GH_REPO"):
        return split_repo(os.environ["GH_REPO"])
    remotes = {}   # name -> (host, repo), or None for a URL that names no repository on a host
    for line in _lines(["git", "remote", "-v"]):
        name, _, rest = line.partition("\t")
        m = re.fullmatch(r"(.*) \(fetch\)(?: \[[^\]]*\])?", rest)   # a partial clone adds its filter: `(fetch) [blob:none]`
        if m and name not in remotes:
            found = parse_repo_url(m[1])
            remotes[name] = found and (_ssh_host(found[0]) if found[2] else found[0], found[1])
    if os.environ.get("GH_HOST"):   # the person named the host: gh looks at its remotes only
        remotes = {n: r for n, r in remotes.items() if r and r[0] == _host(os.environ["GH_HOST"])}
    if not any(remotes.values()):
        return None, PLACEHOLDER
    order = {"upstream": 0, "github": 1, "origin": 2}
    names = sorted(remotes, key=lambda n: order.get(n.lower(), 3))
    marks = dict(line.split(" ", 1) for line in _lines(["git", "config", "--get-regexp", r"^remote\..*\.gh-resolved$"])
                 if " " in line)
    marked = next((n for n in names if marks.get(f"remote.{n}.gh-resolved")), None)
    name = marked or names[0]
    chosen = remotes[name]
    if not chosen or (len({r[0] for r in remotes.values() if r}) > 1 and chosen[0] != "github.com"
                      and not _lines([gh_bin(), "auth", "token", "--hostname", chosen[0]])):   # the token is dropped here
        raise UsageError(f"cannot tell the repository from the remote '{name}', and it is not the only one: pass --repo "
                         f"[HOST/]OWNER/REPO")
    mark = marks.get(f"remote.{name}.gh-resolved", "base")
    if mark == "base":
        return chosen
    other = split_repo(mark)
    return other[0] or chosen[0], other[1]


def parse_issue_ref(ref, repo_flag):
    """'9' / '#9' / 'https://HOST/OWNER/REPO/issues/9[#issuecomment-…]' → (host, repo, number)."""
    m = re.fullmatch(r"https?://([^/]+)/([^/]+)/([^/]+)/(?:issues|pull)/([1-9][0-9]{0,9})/?(?:#[A-Za-z0-9_-]*)?", ref or "")
    if m:
        host, owner, name = m.group(1), m.group(2), m.group(3)
        if not (_HOST.fullmatch(host) and _name_ok(owner) and _name_ok(name)):
            raise UsageError(f"bad issue URL '{ref}' (host, owner or repository has characters a REST path cannot carry)")
        return _host(host), f"{owner}/{name}", int(m.group(4))
    if (ref or "").startswith(("http://", "https://")):
        raise UsageError(f"bad issue URL '{ref}' (expected https://HOST/OWNER/REPO/issues/N)")
    m = re.fullmatch(r"#?([1-9][0-9]{0,9})", ref or "")   # bounded: int() refuses 4300+ digits
    if not m:
        raise UsageError(f"bad issue reference '{ref}' (expected a number or an issue URL)")
    host, repo = split_repo(repo_flag)
    return host, repo, int(m.group(1))


def subject(repo):
    return "the current repository" if repo == PLACEHOLDER else repo


def hint_for(stderr, subj):
    if "not enabled for this session" in stderr:
        return (f"hint: this cloud session cannot reach {subj}; attach the repository to the session "
                f"(add_repo) and retry")
    if "GraphQL is not available" in stderr:
        return ("hint: this operation needs GitHub GraphQL, which Claude Code cloud sessions block; "
                "run it from a local session")
    if "HTTP 404" in stderr:
        return f"hint: {subj} does not exist, or this token cannot see it"
    return None


class _Result:
    """What one gh call gave back."""

    def __init__(self, returncode, stdout, stderr):
        self.returncode, self.stdout, self.stderr = returncode, stdout, stderr


def run_gh(args, stdin=None, *, strict=False):
    """Run gh with args (ghread.run_cmd). stdin: an open file to feed it, else nothing."""
    try:
        with open(os.devnull) as nothing:
            kwargs = {"errors": "strict"} if strict else {}
            return _Result(*ghread.run_cmd([gh_bin()] + args, stdin=nothing if stdin is None else stdin, **kwargs))
    except ghread.Stop as exc:
        raise GhError(str(exc)) from exc


def fixed_existing_work():
    """Opt-in strict read contract of the trusted pre-checkout coordinator."""
    return os.environ.get("IDD_EXISTING_WORK_REPO_ID") is not None


def strict_json(raw):
    def unique(pairs):
        row = {}
        for key, value in pairs:
            if key in row:
                raise ValueError("duplicate JSON key")
            row[key] = value
        return row
    return json.loads(raw, object_pairs_hook=unique)


def api(path, host=None, what="gh api", subj=None):
    """GET a REST path and return parsed JSON, or raise GhError with gh's stderr and a hint."""
    strict = fixed_existing_work()
    if strict:
        if host not in (None, "github.com"):
            raise GhError("fixed existing-work read has a different host")
        host = "github.com"
    r = run_gh(["api", path] + (["--hostname", host] if host else []), strict=strict)
    if r.returncode != 0:
        first = (r.stderr or "").strip().splitlines()[:1]
        raise GhError(f"{what} failed: {first[0] if first else f'gh exited {r.returncode}'}",
                      hint_for(r.stderr or "", subj or "the repository"), r.returncode)
    try:
        return strict_json(r.stdout) if strict else json.loads(r.stdout)
    except ValueError as exc:
        raise GhError(f"{what} returned unparseable output") from exc


def pages(path, query, host, what, subj, limit=None, keep=lambda item: True, validate=None):
    """Page a list endpoint (per_page=100) until a short page or `limit` kept items."""
    items, page = [], 1
    while True:
        q = f"{query}&" if query else ""
        data = api(f"{path}?{q}per_page={PAGE}&page={page}", host, what, subj)
        if not isinstance(data, list):
            raise GhError(f"{what} returned a non-list page")
        if validate is not None and len(data) > PAGE:
            raise GhError(f"{what} returned an oversized page")
        for item in data:
            if validate is not None:
                validate(item)
            if keep(item):
                items.append(item)
                if limit is not None and len(items) >= limit:
                    return items
        if len(data) < PAGE:
            return items
        page += 1


# ── REST → porcelain shapes ──────────────────────────────────────────────────

def _login(user):
    return {"login": user.get("login")} if isinstance(user, dict) else None


def _issue_value(obj, field):
    return {
        "number": lambda: obj.get("number"),
        "title": lambda: obj.get("title"),
        "state": lambda: (obj.get("state") or "").upper() or None,
        "body": lambda: obj.get("body") or "",   # gh returns "" for an empty body; REST returns null
        "url": lambda: obj.get("html_url"),
        "createdAt": lambda: obj.get("created_at"),
        "updatedAt": lambda: obj.get("updated_at"),
        "closedAt": lambda: obj.get("closed_at"),
        "author": lambda: _login(obj.get("user")),
        "labels": lambda: [{"name": lb.get("name")} for lb in obj.get("labels") or [] if isinstance(lb, dict)],
        "assignees": lambda: [{"login": a.get("login")} for a in obj.get("assignees") or []],
        "id": lambda: obj.get("node_id"),
        "milestone": lambda: ({"title": obj["milestone"].get("title"), "number": obj["milestone"].get("number")}
                              if isinstance(obj.get("milestone"), dict) else None),
    }[field]()


def comment_shape(c):
    return {"id": c.get("node_id"), "databaseId": c.get("id"), "author": _login(c.get("user")),
            "authorAssociation": c.get("author_association"), "body": c.get("body"),
            "createdAt": c.get("created_at"), "url": c.get("html_url")}


def _pr_value(obj, field):
    head, base = obj.get("head") or {}, obj.get("base") or {}
    return {
        "number": lambda: obj.get("number"),
        "title": lambda: obj.get("title"),
        "body": lambda: obj.get("body") or "",
        "state": lambda: "MERGED" if obj.get("merged_at") else (obj.get("state") or "").upper() or None,
        "url": lambda: obj.get("html_url"),
        "createdAt": lambda: obj.get("created_at"),
        "updatedAt": lambda: obj.get("updated_at"),
        "closedAt": lambda: obj.get("closed_at"),
        "mergedAt": lambda: obj.get("merged_at"),
        "headRefName": lambda: head.get("ref"),
        "headRefOid": lambda: head.get("sha"),
        "baseRefName": lambda: base.get("ref"),
        "isDraft": lambda: bool(obj.get("draft")),
        "author": lambda: _login(obj.get("user")),
        # a head whose repository was deleted is reported as another repository's, as gh reports it
        "isCrossRepository": lambda: (head.get("repo") or {}).get("id") != (base.get("repo") or {}).get("id"),
        "mergeable": lambda: {True: "MERGEABLE", False: "CONFLICTING"}.get(obj.get("mergeable"), "UNKNOWN"),
    }[field]()


def _permission(perms):
    for key, name in (("admin", "ADMIN"), ("maintain", "MAINTAIN"), ("push", "WRITE"),
                      ("triage", "TRIAGE"), ("pull", "READ")):
        if (perms or {}).get(key):
            return name
    return None


def _repo_value(obj, field):
    return {
        "nameWithOwner": lambda: obj.get("full_name"),
        "defaultBranchRef": lambda: {"name": obj.get("default_branch")} if obj.get("default_branch") else None,
        "isFork": lambda: bool(obj.get("fork")),
        "visibility": lambda: (obj.get("visibility") or ("private" if obj.get("private") else "public")).upper(),
        "url": lambda: obj.get("html_url"),
        "viewerPermission": lambda: _permission(obj.get("permissions")),
        "isPrivate": lambda: bool(obj.get("private")),
        "parent": lambda: ({"name": obj["parent"].get("name"), "nameWithOwner": obj["parent"].get("full_name"),
                            "owner": _login(obj["parent"].get("owner"))} if isinstance(obj.get("parent"), dict) else None),
    }[field]()


# ── subcommands ──────────────────────────────────────────────────────────────

def fields_of(spec, allowed, sub):
    if not spec:
        raise UsageError(f"{sub} needs --json <fields>; accepted: {','.join(allowed)}")
    fields = [f.strip() for f in spec.split(",") if f.strip()]
    bad = [f for f in fields if f not in allowed]
    if bad or not fields:
        raise UsageError(f"{sub}: unknown field(s) {','.join(bad) or '(none)'}; accepted: {','.join(allowed)}")
    return fields


def each(fn, items):
    """fn over items, eight at a time, in the order of items. The first failure is raised and nothing more is started."""
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        jobs = [pool.submit(fn, item) for item in items]
        try:
            return [job.result() for job in jobs]
        finally:
            for job in jobs:
                job.cancel()


def issue_view(a):
    fields = fields_of(a.json, ISSUE_FIELDS, "issue-view")
    host, repo, n = parse_issue_ref(a.issue, a.repo)
    subj = f"{subject(repo)}#{n}"
    out = {}
    obj = api(f"repos/{repo}/issues/{n}", host, "issue-view", subj)   # also for comments alone: it says what #N is
    if not isinstance(obj, dict):
        raise GhError("issue-view returned a non-object")
    if isinstance(obj.get("pull_request"), dict):
        if not a.allow_pr:
            raise GhError(f"issue-view: {subj} is a pull request, not an issue")
        if obj["pull_request"].get("merged_at"):
            obj = dict(obj, state="merged")
    for f in fields:
        if f == "comments":
            out[f] = [comment_shape(c) for c in pages(f"repos/{repo}/issues/{n}/comments", "", host,
                                                      "issue-view comments", subj)]
        else:
            out[f] = _issue_value(obj, f)
    return out


def closed_since_utc(value):
    """`--closed-since` → `YYYY-MM-DDTHH:MM:SSZ` (UTC), the form `closed_at` uses, so the keep filter can
    compare strings. Accepts what `closed:>=` accepted in search: a date (`2026-10-01`, `2026-1-5`) or a
    timestamp with `Z`, an offset (`2026-10-01T08:00:00+08:00`) or neither (read as UTC)."""
    m = re.fullmatch(r"(\d{4})-(\d{1,2})-(\d{1,2})(?:T(\d{2}):(\d{2})(?::(\d{2}))?(Z|[+-]\d{2}:?\d{2})?)?", value)
    try:
        if not m:
            raise ValueError
        y, mo, d, hh, mm, ss, tz = m.groups()
        when = datetime.datetime(int(y), int(mo), int(d), int(hh or 0), int(mm or 0), int(ss or 0),
                                 tzinfo=datetime.timezone.utc)
        if tz and tz != "Z":
            sign = 1 if tz[0] == "+" else -1
            digits = tz[1:].replace(":", "")
            if int(digits[:2]) > 14 or int(digits[2:]) > 59:
                raise ValueError
            when -= sign * datetime.timedelta(hours=int(digits[:2]), minutes=int(digits[2:]))
    except (ValueError, OverflowError):
        raise UsageError(f"--closed-since needs a date: YYYY-MM-DD, or a timestamp such as 2026-10-01T08:00:00Z "
                         f"or 2026-10-01T08:00:00+08:00 (got {value[:40]!r})")
    return when.strftime("%Y-%m-%dT%H:%M:%SZ")


def issue_list(a):
    fields = fields_of(a.json, ISSUE_FIELDS, "issue-list")
    host, repo = split_repo(a.repo)
    query = f"state={a.state}"
    if a.label:
        query += "&labels=" + ",".join(urllib.parse.quote(lb, safe="") for lb in a.label)
    if a.sort:   # server-side order BEFORE the limit cuts, or "N arbitrary issues, sorted" (#299)
        query += f"&sort={a.sort}&direction=desc"
    since = None
    if a.closed_since:   # REST `since` is update time — closing updates an issue, so it only narrows
        since = closed_since_utc(a.closed_since)
        # one second earlier: `since` can leave out an issue updated exactly then; `keep` draws the exact line
        asked = (datetime.datetime.strptime(since, "%Y-%m-%dT%H:%M:%SZ") - datetime.timedelta(seconds=1)).strftime("%Y-%m-%dT%H:%M:%SZ")
        query += f"&since={asked}"
    def keep(it):
        if "pull_request" in it:
            return False
        return since is None or (it.get("closed_at") or "") >= since
    items = pages(f"repos/{repo}/issues", query, host, "issue-list", subject(repo), a.limit, keep=keep)

    def row_of(it):
        row = {}
        for f in fields:
            if f == "comments":   # every comment, not gh's oldest-100 cap
                n = it.get("number")
                if type(n) is not int or n < 1:   # fetched data about to enter an API path
                    raise GhError(f"issue-list returned a non-numeric issue number: {str(n)[:40]!r}")
                row[f] = [comment_shape(c) for c in pages(f"repos/{repo}/issues/{n}/comments", "", host,
                                                          "issue-list comments", f"{subject(repo)}#{n}")]
            else:
                row[f] = _issue_value(it, f)
        return row
    return each(row_of, items)


def pr_list(a):
    fields = fields_of(a.json, PR_FIELDS, "pr-list")
    host, repo = split_repo(a.repo)
    rest_state = {"open": "open", "closed": "closed", "merged": "closed", "all": "all"}[a.state]
    keep = (lambda it: bool(it.get("merged_at"))) if a.state == "merged" else (lambda it: True)
    if a.head:
        # REST's own `head` filter wants `owner:branch` and ignores any other form, so it would miss a fork's branch or,
        # without an owner, return every pull request: the name is compared here
        by_state = keep
        keep = lambda it: by_state(it) and (it.get("head") or {}).get("ref") == a.head   # noqa: E731
    validate = None
    if fixed_existing_work():
        seen = set()

        def validate(row):
            # Validate even rows discarded by the merged filter. A missing
            # body/merge state is not an empty/non-merged PR observation.
            try:
                number = row["number"]
                head, base = row["head"], row["base"]["repo"]
                merged = row["merged_at"]
                if (type(number) is not int or number <= 0 or number in seen
                        or row["state"] not in ("open", "closed")
                        or (rest_state != "all" and row["state"] != rest_state)
                        or (row["body"] is not None and not isinstance(row["body"], str))
                        or (merged is not None and not isinstance(merged, str))
                        or (row["state"] == "open" and merged is not None)
                        or type(base["id"]) is not int
                        or str(base["id"]) != os.environ["IDD_EXISTING_WORK_REPO_ID"]
                        or base["full_name"].lower() != repo.lower()
                        or not isinstance(head["ref"], str) or not head["ref"]
                        or not re.fullmatch(r"[0-9a-f]{40}", head["sha"])
                        or row["html_url"].lower() != f"https://github.com/{repo}/pull/{number}".lower()):
                    raise ValueError("wrong PR metadata")
                for value in (row["created_at"], merged) if merged is not None else (row["created_at"],):
                    if not re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", value):
                        raise ValueError("missing timestamp")
                    datetime.datetime.strptime(value, "%Y-%m-%dT%H:%M:%SZ")
                seen.add(number)
            except (ValueError, TypeError, KeyError, AttributeError):
                raise GhError("pr-list returned an incomplete or conflicting PR row") from None

    items = pages(f"repos/{repo}/pulls", f"state={rest_state}", host, "pr-list", subject(repo), a.limit, keep, validate)

    def row_of(it):
        row = {}
        for f in fields:
            if f == "mergeable":   # only the single-PR endpoint computes it; null while GitHub is computing
                pn = it.get("number")
                if type(pn) is not int or pn < 1:   # fetched data about to enter an API path
                    raise GhError(f"pr-list returned a non-numeric pull request number: {str(pn)[:40]!r}")
                one = api(f"repos/{repo}/pulls/{pn}", host, "pr-list mergeable", f"{subject(repo)}#{pn}")
                row[f] = _pr_value(one if isinstance(one, dict) else {}, f)
            else:
                row[f] = _pr_value(it, f)
        return row
    return each(row_of, items)


def pr_view(a):
    fields = fields_of(a.json, PR_FIELDS, "pr-view")
    host, repo, n = parse_issue_ref(a.pr, a.repo)
    obj = api(f"repos/{repo}/pulls/{n}", host, "pr-view", f"{subject(repo)}#{n}")
    if not isinstance(obj, dict):
        raise GhError("pr-view returned a non-object")
    return {f: _pr_value(obj, f) for f in fields}


def repo_view(a):
    fields = fields_of(a.json, REPO_FIELDS, "repo-view")
    host, repo = split_repo(a.repo)
    obj = api(f"repos/{repo}", host, "repo-view", subject(repo))
    if not isinstance(obj, dict):
        raise GhError("repo-view returned a non-object")
    if fixed_existing_work() and (type(obj.get("id")) is not int
            or str(obj["id"]) != os.environ["IDD_EXISTING_WORK_REPO_ID"]
            or str(obj.get("full_name")).lower() != repo.lower()
            or str(obj.get("html_url")).lower() != f"https://github.com/{repo}".lower()
            or not isinstance(obj.get("default_branch"), str) or not obj["default_branch"]):
        raise GhError("repo-view returned conflicting fixed repository metadata")
    return {f: _repo_value(obj, f) for f in fields}


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        raise UsageError(message)


def build_parser():
    p = _Parser(prog="gh-rest.sh", allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", parser_class=_Parser)
    for name, fn in (("issue-view", issue_view), ("issue-list", issue_list), ("pr-list", pr_list),
                     ("pr-view", pr_view), ("repo-view", repo_view)):
        s = sub.add_parser(name, allow_abbrev=False)
        s.set_defaults(fn=fn)
        s.add_argument("--repo", "-R")
        s.add_argument("--json")
        if name == "issue-view":
            s.add_argument("issue", nargs="?")
            s.add_argument("--allow-pr", action="store_true")
        if name == "pr-view":
            s.add_argument("pr", nargs="?")
        if name == "pr-list":
            s.add_argument("--head")
        if name in ("issue-list", "pr-list"):
            states = ("open", "closed", "all") if name == "issue-list" else ("open", "closed", "merged", "all")
            s.add_argument("--state", choices=states, default="open")
            s.add_argument("--limit", type=int, default=DEFAULT_LIMIT)
        if name == "issue-list":
            s.add_argument("--label", "-l", action="append")
            s.add_argument("--sort", choices=("created", "updated"))
            s.add_argument("--closed-since")
    return p


def main(argv):
    try:
        a = build_parser().parse_args(argv)
        if not getattr(a, "fn", None):
            raise UsageError("missing subcommand (issue-view | issue-list | pr-list | pr-view | repo-view)")
        if a.cmd == "issue-view" and not a.issue:
            raise UsageError("issue-view needs an issue number or URL")
        if a.cmd == "pr-view" and not a.pr:
            raise UsageError("pr-view needs a pull request number or URL")
        if getattr(a, "limit", 1) is not None and getattr(a, "limit", 1) < 1:
            raise UsageError("--limit must be a positive integer")
        result = a.fn(a)
    except UsageError as exc:
        print(f"gh-rest: {exc}", file=sys.stderr)
        return 2
    except GhError as exc:
        print(f"gh-rest: {exc}", file=sys.stderr)
        if exc.hint:
            print(exc.hint, file=sys.stderr)
        return 1
    print(json.dumps(result, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
