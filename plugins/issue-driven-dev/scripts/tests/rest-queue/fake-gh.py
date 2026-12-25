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
  default-branch       the default branch of the repository, over REST and for `gh repo view` (default main)
  perm-<login>.403     when present, the permission request fails with HTTP 403
  prs-open.json        the open pull requests, as `gh pr list --json` gives them, over REST too (default: none); prs-merged.json likewise
  prs-open.fail        when present, reading the open pull requests over REST fails
                       Over GraphQL (#940) each entry of prs-open.json also takes baseRefName (default main), isDraft,
                       isCrossRepository, author ({"login"}, default the login below) and mergeable (default MERGEABLE)
  prs-graphql.fail     when present, reading the open pull requests over GraphQL fails; prs-graphql.json: that answer, as it is
  pr-page-size         pull requests per GraphQL page (default 50); pr-fail-page: 1-based page whose request exits 1
  mergeable-<n>        what REST says of `mergeable` of pull request n: true, false or null (default null)
  pr-people-<n>.json   the pullRequest node of the query for the people of pull request n (default: this account's, and
                       nobody else touched it); pr-people-<n>.fail: the read fails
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
Every call is appended to calls.log as one JSON array.
"""
import html, json, os, sys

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


if argv[:2] == ["api", "graphql"]:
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
                       "mergeable": p.get("mergeable", "MERGEABLE"), "author": p.get("author", {"login": login})}
                      for p in prs[start:start + size]]}}}}))
        sys.exit(0)
    if "pullRequest(number:" in query:   # who touched one pull request (lib/intent.py check_pr_people)
        n = field("p")
        if read(f"pr-people-{n}.fail") is not None:
            sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
        none = {"totalCount": 0, "nodes": []}
        node = {"isDraft": False, "reviewDecision": None, "author": {"login": login}, "reviews": none, "comments": none,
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
    if read(f"perm-{login}.403") is not None:
        sys.stderr.write("gh: Must have push access to view collaborator permission. (HTTP 403)\n"); sys.exit(1)
    if read(f"perm-{login}.500") is not None:
        sys.stderr.write("gh: Server Error (HTTP 500)\n"); sys.exit(1)
    print(read(f"perm-{login}.json", '{"permission": "admin", "role_name": "admin"}')); sys.exit(0)

if argv[:1] == ["api"] and len(argv) > 1 and "/issues/" in argv[1] and argv[1].endswith("/comments"):
    n = argv[1].split("/issues/")[1].split("/")[0]
    got = read(f"comments-{n}.json")
    if got is None:   # no list of its own: the comments the query gives for the issue
        node = next((x for x in json.loads(read("issues.json", "[]")) if str(x["number"]) == n), None)
        got = json.dumps([{"assoc": c["authorAssociation"], "body": c["body"], "login": (c["author"] or {}).get("login"),
                           "type": (c["author"] or {}).get("__typename"), "id": 1, "created_at": "2026-11-01T00:00:00Z",
                           "body_html": "<p>" + html.escape(c["body"]) + "</p>"} for c in node["comments"]["nodes"]] if node else [])
    print(got); sys.exit(0)

if argv[:1] == ["api"] and len(argv) > 1 and "/issues/" in argv[1] and argv[1].split("/issues/")[1].isdigit():
    n = int(argv[1].split("/issues/")[1])
    if read(f"issue-{n}.fail") is not None:
        sys.stderr.write("gh: Server Error (HTTP 500)\n"); sys.exit(1)
    node = next((x for x in json.loads(read("issues.json", "[]")) if x["number"] == n), None)
    if node is None:
        sys.stderr.write("gh: Not Found (HTTP 404)\n"); sys.exit(1)
    print(json.dumps({"number": n, "state": (read(f"state-{n}", "OPEN") or "OPEN").strip().lower(), "title": node.get("title", ""),
                      **({"pull_request": {}} if read(f"issue-{n}.pr") is not None else {}),
                      "created_at": (read(f"created-{n}", "2020-01-01T00:00:00Z") or "").strip(), "labels": [], "body": node["body"], "body_html": node["bodyHTML"]})); sys.exit(0)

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

if argv[:1] == ["api"] and len(argv) > 1 and argv[1].startswith("repos/o/r/pulls?"):
    state = "open" if "state=open" in argv[1] else "merged"
    if read(f"prs-{state}.fail") is not None:
        sys.stderr.write("fake gh: HTTP 502\n"); sys.exit(1)
    print(json.dumps([{"number": p.get("number"), "body": p.get("body"), "html_url": p.get("url"), "created_at": p.get("createdAt"),
                       "merged_at": p.get("mergedAt"), "state": "open" if state == "open" else "closed",
                       "head": {"ref": p.get("headRefName"), "sha": p.get("headRefOid")}}
                      for p in json.loads(read(f"prs-{state}.json", "[]"))])); sys.exit(0)

if argv[:1] == ["api"] and len(argv) == 2 and argv[1].startswith("repos/o/r/pulls/"):   # does it conflict (#940)
    print('{"mergeable": %s}' % (read("mergeable-" + argv[1].rsplit("/", 1)[1], "null") or "null").strip()); sys.exit(0)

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

if argv[:1] == ["api"] and len(argv) > 1 and "/issues/" in argv[1] and argv[1].endswith("/events"):
    print("[]"); sys.exit(0)

sys.stderr.write("fake gh: unhandled call: " + json.dumps(argv) + "\n")
sys.exit(1)
