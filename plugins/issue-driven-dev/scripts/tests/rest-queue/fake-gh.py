#!/usr/bin/env python3
"""A stand-in for gh used by the rest-queue suite. Answers from $FAKE_GH_DIR.

Files read (all optional unless the call needs them):
  issues.json          the open issues, as a list of GraphQL issue nodes (see scenario.py)
  page-size            issues per GraphQL page (default 50)
  fail-page            1-based page number whose request exits 1
  perm-<login>.json    collaborator permission of <login> (default: admin)
  perm-<login>.404     when present, the permission request fails with HTTP 404
  perm-<login>.500     when present, the permission request fails with HTTP 500
  comments-<n>.json    every comment of issue n, as `gh api … --paginate --jq` prints them (one JSON list)
  state-<n>            state of issue n for `gh issue view --json state` (default OPEN)
  issue-<n>.fail       when present, reading issue n alone (`gh api repos/O/R/issues/<n>`) fails with HTTP 500; the issue
                       is otherwise answered from issues.json
  issue-<n>.author-fail  when present, every second plain read of issue n fails: check-existing-work.sh reads it once for
                       its state and body, and once more for who wrote it when the body names an open pull request (#871)
  default-branch       the default branch of the repository, over REST and for `gh repo view` (default main)
  perm-<login>.403     when present, the permission request fails with HTTP 403
  prs-open.json        the open pull requests, as `gh pr list --json` gives them, over REST too (default: none); prs-merged.json likewise
  prs-open.fail        when present, reading the open pull requests over REST fails
                       Over GraphQL (#940) each entry of prs-open.json also takes baseRefName (default main), isDraft,
                       isCrossRepository, author ({"login"}, default the login below), mergeable (default MERGEABLE),
                       title (default "work") and updatedAt (default createdAt)
  prs-graphql.fail     when present, reading the open pull requests over GraphQL fails; prs-graphql.json: that answer, as it is
  pr-page-size         pull requests per GraphQL page (default 50); pr-fail-page: 1-based page whose request exits 1
  mergeable-<n>        what REST says of `mergeable` of pull request n: true, false or null (default null)
  pr-view-<n>.json     fields that replace those of `pulls/<n>` (default: the entry of prs-open.json, no reviewer asked, no
                       label, nobody assigned; a pull request that is not in it is closed); pr-view-<n>.fail: the read fails
  pr-commits-<n>.json  the commits of pull request n, as the jq of openpr.check_accounts gives them (default: every commit
                       of the branch in <scenario>/other that main does not have, each by the login below);
                       pr-commits-<n>.fail: the read fails
  meta-<n>.json        fields that replace those of the node with the author, the edits and the timeline of issue n
  merge-queue          when present, the default branch uses a merge queue
  pr-people-<n>.json   the pullRequest node of the query for the people of pull request n (default: this account's, and
                       nobody else touched it); pr-people-<n>.fail: the read fails
  contents/<path>      a file of the default branch, for `repos/o/r/contents/<path>` (#982; default: HTTP 404);
                       contents.fail: that read fails with HTTP 500
  created-<n>          when issue n was created, for `gh issue view --json createdAt,state` (default 2020-01-01T00:00:00Z)
  login                the login `gh api user` answers (default tester)
  earlier-pr.json      what `gh pr view --json state,mergeCommit,mergedAt,headRefOid` answers (default: the call exits 1)
  pr-url               the URL `gh pr create` prints (default https://github.com/o/r/pull/77)
  minimized.json       what the GraphQL query for isMinimized answers (default: not hidden), for close-stage.py gate
  prs-all.json         the pull requests of every state as `rest-queue.py dirs` asks for them (#597): a list of
                       {number, state, merged_at, ref, repo} (default: none); prs-all.fail: the read fails
  tags.json            the tags of the repository as `rest-queue.py dirs` asks for them: a list of {ref, sha}
                       (default: none); tags.fail: the read fails
  issue-<n>.pr         when present, number n is a pull request (the answer for it carries `pull_request`)
  deps-<n>.json        what issue n depends on, as GitHub's own list has it (#1000): a list of {number, state[, state_reason]
                       [, repo]} (default: none); deps-<n>.fail: that read fails with the text of the file; deps-total-<n>:
                       how many GitHub counts (default: as many as the list has; `none`: the answer has no count)
  deps-summary.fail    when present, the read of the counts of the open issues fails
  closed-<n>           number n is no open issue but one that was closed, for the reason in the file (`completed`, `not_planned`)
  elsewhere-<n>        number n was moved to another repository, where it is open: the file holds `owner/name number`
  no-graphql           when present, GraphQL is refused as in a cloud session
  rest-listing.fail    when present, the REST list of the open issues fails; events-<n>.fail, comments-<n>.fail likewise (#995)
Every call is appended to calls.log as one JSON array.
"""
import html, json, os, re, subprocess, sys

d = os.environ["FAKE_GH_DIR"]
argv = sys.argv[1:]
with open(os.path.join(d, "calls.log"), "a") as fh:
    fh.write(json.dumps(argv) + "\n")


def read(name, default=None):
    p = os.path.join(d, name)
    return open(p, encoding="utf-8").read() if os.path.exists(p) else default


def field(name):
    """The value of `-f name=value` / `-F name=value` in argv, or None."""
    for i, a in enumerate(argv):
        if a in ("-f", "-F") and i + 1 < len(argv) and argv[i + 1].startswith(name + "="):
            return argv[i + 1][len(name) + 1:]
    return None


def counted(n):
    """issue_dependencies_summary of issue n."""
    got = json.loads(read(f"deps-{n}.json", "[]"))
    total = (read(f"deps-total-{n}", str(len(got))) or "").strip()
    return {} if total == "none" else {"issue_dependencies_summary": {
        "blocked_by": sum(x["state"] == "open" for x in got), "total_blocked_by": int(total), "blocking": 0, "total_blocking": 0}}


def account(who):
    """An account of a GraphQL answer as REST has it."""
    bot = who and who.get("__typename") == "Bot"   # REST puts [bot] behind the login of an app
    return who and {"login": who["login"] + ("[bot]" if bot else ""), "type": who.get("__typename", "User")}


if argv[:1] == ["api"] and len(argv) > 1 and re.match(r"repos/[^/]+/[^/]+/issues\?", argv[1]):
    full = any("full+json" in a for a in argv)
    if read("rest-listing.fail" if full else "deps-summary.fail") is not None:
        sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
    size, got = int(read("page-size", "100")), []
    for x in json.loads(read("issues.json", "[]")):
        n = x["number"]
        got.append({"number": n, **counted(n)} if not full else {
            "number": n, "user": account(x["author"]), "created_at": x.get("created", "2026-10-01T00:00:00Z"),
            "updated_at": x.get("updated", "2026-10-02T00:00:00Z"), "comments": x["comments"]["totalCount"],
            "labels": [{"name": l["name"]} for l in x["labels"]["nodes"]], "body": x["body"] or None, "body_html": x["bodyHTML"] or None,
            **({"pull_request": {}} if read(f"issue-{n}.pr") is not None else {}), **counted(n)})
    for i in range(0, max(len(got), 1), size):   # one JSON list for each page, as --paginate --jq prints them
        print(json.dumps(got[i:i + size]))
    sys.exit(0)

if argv[:1] == ["api"] and len(argv) > 1 and re.search(r"/issues/\d+/dependencies/blocked_by", argv[1]):
    n = argv[1].split("/issues/")[1].split("/")[0]
    if read(f"deps-{n}.fail") is not None:
        sys.stderr.write(read(f"deps-{n}.fail") or "fake gh: HTTP 502\n"); sys.exit(1)
    print(json.dumps([{"number": x["number"], "state": x["state"], "state_reason": x.get("state_reason"),
                       "repository_url": "https://api.github.com/repos/" + x.get("repo", "o/r")} for x in json.loads(read(f"deps-{n}.json", "[]"))]))
    sys.exit(0)

if argv[:1] == ["api"] and len(argv) > 1 and re.search(r"/issues/\d+$", argv[1]):
    n = argv[1].split("/")[-1]
    if read(f"closed-{n}") is not None:
        print(json.dumps({"number": int(n), "state": "closed", "state_reason": read(f"closed-{n}").strip(),
                          "repository_url": "https://api.github.com/repos/o/r"})); sys.exit(0)
    if read(f"elsewhere-{n}") is not None:
        where, there = read(f"elsewhere-{n}").split()
        print(json.dumps({"number": int(there), "state": "open", "state_reason": None,
                          "repository_url": "https://api.github.com/repos/" + where})); sys.exit(0)

if argv[:2] == ["api", "graphql"]:
    if read("no-graphql") is not None:
        sys.stderr.write("gh: GitHub GraphQL is not available in this session (HTTP 403)\n"); sys.exit(1)
    query = field("query") or ""
    if query.count("{") != query.count("}"):   # a real gh would get a syntax error
        sys.stderr.write("fake gh: unbalanced GraphQL\n"); sys.exit(1)
    if "isMinimized" in query:   # close-stage gate: is the report hidden
        print(read("minimized.json", '{"data":{"node":{"isMinimized":false}}}')); sys.exit(0)
    login = (read("login", "tester") or "tester").strip()
    if "pullRequests(" in query:   # rest mode: the open pull requests (#940)
        prs = json.loads(read("prs-open.json", "[]"))
        size, start = int(read("pr-page-size", "50")), int(field("c") or "0")
        if read("prs-graphql.fail") is not None or read("pr-fail-page") is not None and int(read("pr-fail-page")) == start // size + 1:
            sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
        if read("prs-graphql.json") is not None:
            print(read("prs-graphql.json")); sys.exit(0)
        more = start + size < len(prs)
        print(json.dumps({"data": {"repository": {"pullRequests": {
            "pageInfo": {"hasNextPage": more, "endCursor": str(start + size) if more else None},
            "nodes": [{"number": p["number"], "body": p.get("body") or "", "isDraft": p.get("isDraft", False),
                       "baseRefName": p.get("baseRefName", "main"), "headRefName": p.get("headRefName") or "",
                       "headRefOid": p.get("headRefOid") or "", "isCrossRepository": p.get("isCrossRepository", False),
                       "mergeable": p.get("mergeable", "MERGEABLE"), "createdAt": p.get("createdAt"),
                       "title": p.get("title", "work"), "updatedAt": p.get("updatedAt", p.get("createdAt")), "author": p.get("author", {"login": login})}
                      for p in prs[start:start + size]]}}}}))
        sys.exit(0)
    if "mergeQueue(" in query:
        print(json.dumps({"data": {"repository": {"mergeQueue": {"id": "q"} if read("merge-queue") is not None else None}}})); sys.exit(0)
    if "issue(number:" in query:   # who wrote, edited and changed one issue (lib/intent.py issue_meta, #940)
        n = field("n")
        node = next(x for x in json.loads(read("issues.json", "[]")) if str(x["number"]) == n)
        meta = {"state": "OPEN", "author": node["author"], "editor": node["editor"], "lastEditedAt": node["lastEditedAt"],
                "userContentEdits": {"totalCount": 0, "nodes": []}, "timelineItems": {"totalCount": 0, "filteredCount": 0, "nodes": []}}
        meta.update(json.loads(read(f"meta-{n}.json", "{}")))
        print(json.dumps({"data": {"repository": {"issue": meta}}})); sys.exit(0)
    if "pullRequest(number:" in query:   # who touched one pull request (lib/intent.py check_pr_people)
        n = field("p")
        if read(f"pr-people-{n}.fail") is not None:
            sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
        none = {"totalCount": 0, "nodes": []}
        node = {"isDraft": False, "reviewDecision": None, "author": {"login": login}, "reviews": none, "comments": none, "reviewRequests": none,
                "userContentEdits": none, "timelineItems": dict(none, filteredCount=0)}
        node.update(json.loads(read(f"pr-people-{n}.json", "{}")))
        print(json.dumps({"data": {"repository": {"pullRequest": node}}})); sys.exit(0)
    if "issues(" not in query:
        sys.stderr.write("fake gh: unexpected GraphQL query\n"); sys.exit(1)
    nodes = json.loads(read("issues.json", "[]"))
    size = int(read("page-size", "50"))
    start = int(field("c") or "0")
    page = start // size + 1
    if read("fail-page") is not None and int(read("fail-page")) == page:
        sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
    chunk = nodes[start:start + size]
    more = start + size < len(nodes)
    print(json.dumps({"data": {"repository": {"issues": {
        "pageInfo": {"hasNextPage": more, "endCursor": str(start + size) if more else None},
        "nodes": chunk}}}}))
    sys.exit(0)

if argv[:1] == ["api"] and len(argv) > 1 and "/collaborators/" in argv[1] and argv[1].endswith("/permission"):
    login = argv[1].split("/collaborators/")[1].split("/")[0]
    if read(f"perm-{login}.404") is not None:
        sys.stderr.write("gh: Not Found (HTTP 404)\n"); sys.exit(1)
    if read(f"perm-{login}.403") is not None or login.endswith("[bot]"):   # GitHub refuses to say it of an app
        sys.stderr.write("gh: Must have push access to view collaborator permission. (HTTP 403)\n"); sys.exit(1)
    if read(f"perm-{login}.500") is not None:
        sys.stderr.write("gh: Server Error (HTTP 500)\n"); sys.exit(1)
    print(read(f"perm-{login}.json", '{"permission": "admin", "role_name": "admin"}')); sys.exit(0)

if argv[:1] == ["api"] and len(argv) > 1 and "/issues/" in argv[1] and argv[1].endswith("/comments"):
    n = argv[1].split("/issues/")[1].split("/")[0]
    if read(f"comments-{n}.fail") is not None:
        sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
    got = read(f"comments-{n}.json")
    if got is None:   # no list of its own: the comments the query gives for the issue
        node = next((x for x in json.loads(read("issues.json", "[]")) if str(x["number"]) == n), None)
        got = json.dumps([{"assoc": c["authorAssociation"], "body": c["body"], "login": (c["author"] or {}).get("login"),
                           "type": (c["author"] or {}).get("__typename"), "id": 100 + i, "node_id": f"IC{i}",
                           "created_at": c.get("at", "2026-11-01T00:00:00Z"), "updated_at": c.get("edited", c.get("at", "2026-11-01T00:00:00Z")),
                           "body_html": "<p>" + html.escape(c["body"]) + "</p>"} for i, c in enumerate(node["comments"]["nodes"])] if node else [])
    print(got); sys.exit(0)

if argv[:1] == ["api"] and len(argv) > 1 and "/issues/" in argv[1] and argv[1].split("/issues/")[1].isdigit():
    n = int(argv[1].split("/issues/")[1])
    if read(f"issue-{n}.fail") is not None:
        sys.stderr.write("gh: Server Error (HTTP 500)\n"); sys.exit(1)
    node = next((x for x in json.loads(read("issues.json", "[]")) if x["number"] == n), None)
    if node is None:
        sys.stderr.write("gh: Not Found (HTTP 404)\n"); sys.exit(1)
    if read(f"issue-{n}.author-fail") is not None and argv[2:] == [] and read("calls.log").splitlines().count(json.dumps(argv)) % 2 == 0:
        sys.stderr.write("gh: Server Error (HTTP 500)\n"); sys.exit(1)
    print(json.dumps({"number": n, **({"author_association": node["assoc"]} if node.get("assoc") else {}), "state": (read(f"state-{n}", "OPEN") or "OPEN").strip().lower(), "title": node.get("title", ""),
                      **({"pull_request": {}} if read(f"issue-{n}.pr") is not None else {}),
                      "created_at": (read(f"created-{n}", "2020-01-01T00:00:00Z") or "").strip(), "labels": [], **counted(n), "body": node["body"], "body_html": node["bodyHTML"]})); sys.exit(0)

if argv[:2] == ["repo", "view"]:
    print(json.dumps({"defaultBranchRef": {"name": (read("default-branch", "main") or "main").strip()}})); sys.exit(0)

if argv[:2] == ["issue", "view"]:
    n = argv[2]
    print(json.dumps({"state": (read(f"state-{n}", "OPEN") or "OPEN").strip(),
                      "createdAt": (read(f"created-{n}", "2020-01-01T00:00:00Z") or "").strip()})); sys.exit(0)

# scripts/check-existing-work.sh, which rest-queue.py next asks, reads over REST (#416): the repository, and the pull
# requests of prs-open.json and prs-merged.json, written there as `gh pr list --json` gives them
if argv[:2] == ["api", "repos/o/r"]:
    print(json.dumps({"full_name": "o/r", "default_branch": (read("default-branch", "main") or "main").strip()})); sys.exit(0)

for prefix, name in (("repos/o/r/pulls?state=all", "prs-all"), ("repos/o/r/git/matching-refs/tags/", "tags")):   # rest-queue.py dirs
    if argv[:1] == ["api"] and len(argv) > 1 and argv[1].startswith(prefix):
        if read(f"{name}.fail") is not None:
            sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
        print(read(f"{name}.json", "[]")); sys.exit(0)

if argv[:1] == ["api"] and len(argv) > 1 and argv[1].startswith("repos/o/r/contents/"):   # start looks for a CODEOWNERS file
    if read("contents.fail") is not None:
        sys.stderr.write("gh: Server Error (HTTP 500)\n"); sys.exit(1)
    if read(argv[1][len("repos/o/r/"):].split("?")[0]) is None:
        sys.stderr.write("gh: Not Found (HTTP 404)\n"); sys.exit(1)
    print("{}"); sys.exit(0)

def page_of(url):   # → (first, last) of the page the URL asks for
    size, page = (int((re.search(rf"[?&]{k}=(\d+)", url) or [0, one])[1]) for k, one in (("per_page", 30), ("page", 1)))
    return (page - 1) * size, page * size

if argv[:1] == ["api"] and len(argv) > 1 and argv[1].startswith("repos/o/r/pulls?"):
    state = "open" if "state=open" in argv[1] else "merged"
    if read(f"prs-{state}.fail") is not None:
        sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
    print(json.dumps([{"number": p.get("number"), "body": p.get("body"), "html_url": p.get("url"), "created_at": p.get("createdAt"),
                       "merged_at": p.get("mergedAt"), "state": "open" if state == "open" else "closed",
                       "head": {"ref": p.get("headRefName"), "sha": p.get("headRefOid")}}
                      for p in json.loads(read(f"prs-{state}.json", "[]"))][slice(*page_of(argv[1]))])); sys.exit(0)

if argv[:1] == ["api"] and len(argv) > 1 and argv[1].startswith("repos/o/r/pulls/"):   # one open pull request, and its commits (#940)
    n = argv[1].split("/pulls/")[1].split("/")[0]
    me = (read("login", "tester") or "tester").strip()
    p = next((x for x in json.loads(read("prs-open.json", "[]")) if str(x["number"]) == n), None)
    if "/commits" in argv[1]:
        if read(f"pr-commits-{n}.fail") is not None:
            sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
        got = read(f"pr-commits-{n}.json")
        if got is None:
            log = subprocess.run(["git", "--git-dir", os.path.join(d, "..", "tree.origin.git"), "rev-list", "main.." + p["headRefOid"]],
                                 capture_output=True, text=True, check=True).stdout.split()
            got = json.dumps([{"sha": sha, "author": me, "committer": me} for sha in log])
        print(got); sys.exit(0)
    if read(f"pr-view-{n}.fail") is not None:
        sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
    x = p or {}
    view = {"number": int(n), "state": "open" if p else "closed", "title": x.get("title", "work"), "body": x.get("body"),
            "html_url": f"https://github.com/o/r/pull/{n}", "draft": x.get("isDraft", False), "user": x.get("author", {"login": me}),
            "head": {"ref": x.get("headRefName", ""), "sha": x.get("headRefOid", ""), "repo": {"full_name": "eve/r" if x.get("isCrossRepository") else "o/r"}},
            "base": {"ref": x.get("baseRefName", "main"), "sha": "0" * 40, "repo": {"full_name": "o/r"}},
            "requested_reviewers": [], "requested_teams": [], "labels": [], "assignees": [],
            "mergeable": json.loads((read(f"mergeable-{n}", "null") or "null").strip())}
    view.update(json.loads(read(f"pr-view-{n}.json", "{}")))
    print(json.dumps(view)); sys.exit(0)

if argv[:2] == ["api", "user"]:
    login = (read("login", "tester") or "tester").strip()
    print(login if "--jq" in argv else json.dumps({"login": login})); sys.exit(0)

if argv[:2] == ["pr", "view"] and "--json" in argv and argv[argv.index("--json") + 1] == "state,mergeCommit,mergedAt,headRefOid":
    ans = read("earlier-pr.json")
    if ans is None:
        sys.stderr.write("fake gh: pr view: no answer\n"); sys.exit(1)
    print(ans); sys.exit(0)

if argv[:2] == ["pr", "create"]:
    print((read("pr-url", "https://github.com/o/r/pull/77") or "").strip()); sys.exit(0)

if argv[:2] == ["pr", "edit"]:
    sys.exit(0)

if argv[:2] == ["pr", "list"]:   # close-stage.py push: the open pull request of the branch
    state = argv[argv.index("--state") + 1] if "--state" in argv else "open"
    if read(f"prs-{state}.fail") is not None:
        sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
    print(read(f"prs-{state}.json", "[]")); sys.exit(0)

if argv[:1] == ["api"] and len(argv) > 1 and "/issues/" in argv[1] and argv[1].split("?")[0].endswith("/events"):
    n = argv[1].split("/issues/")[1].split("/")[0]
    if read(f"events-{n}.fail") is not None:
        sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
    node = next((x for x in json.loads(read("issues.json", "[]")) if str(x["number"]) == n), None) if "?" in argv[1] else None
    kinds = {"UnlabeledEvent": "unlabeled", "ReopenedEvent": "reopened"}   # what the query gives, and one event it does not ask for
    print(json.dumps([{"event": "labeled", "actor": None, "created_at": "2026-11-01T00:00:00Z", "label": {"name": "bug"}}] + [
        {"event": kinds[e["__typename"]], "actor": account(e["actor"]), "created_at": e["createdAt"],
         **({"label": e["label"]} if "label" in e else {})} for e in node["timelineItems"]["nodes"]] if node else [])); sys.exit(0)

sys.stderr.write("fake gh: unhandled call: " + json.dumps(argv) + "\n")
sys.exit(1)
