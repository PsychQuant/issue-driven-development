#!/usr/bin/env python3
"""A stand-in for gh used by the close-stage suite. Answers from $FAKE_GH_DIR.

Files read (all optional unless the call needs them):
  login                 account name for `gh api user`
  comments.json         the issue's comments as the REST API returns them
  perm                  viewerPermission of the session account
  default-branch        the repository's default branch (default main)
  comment-editor.json   GraphQL answer for the last editor of a comment (default: me)
  perm-<login>.json     collaborator permission of <login> (default: admin)
  authors.json          GraphQL issue state/author/editor/userContentEdits/timelineItems (default: OPEN, author me, nothing else)
  deletions.json        the answer when only the deleted comments of the issue are asked for (default: authors.json)
  pr-people.json        GraphQL PR author/isDraft/reviewDecision/reviews/comments/edits/timeline (default: author me, none)
                        Like GitHub, a GraphQL answer holds only the fields the query asked for: `filteredCount` is
                        removed from an answer when the query does not name it (the 2026-11 bug compared totalCount,
                        and every fixture's totalCount had been written to equal its node count)
  review-requests.json  the nodes of its reviewRequests (#982; default: none), put into every answer above that has no such field
                        of its own; review-requests.json with `null`: the answer is without it
  minimized.json        GraphQL node isMinimized for the verify report (default: false)
  issue-body.html       body_html of the issue (REST issues/N with the full+json media type; default empty)
  on-checks.sh          run once (bash) on the first `gh pr checks` call — e.g. to move the remote's main
  mq.json               GraphQL mergeQueue answer (default: none)
  prs.json              `gh pr list` result
  prs-head.json         `gh pr list --state open --head <b> --json number,isCrossRepository` (delete-branch asks for
  prs-base.json         the other open pull requests that use the branch; the same with --base; default: none)
  prs-other.rc          exit code of those two calls (default 0)
  prs-base.rc           exit code of the --base call alone (default 0)
  prs-branch            the branch those two calls must name after --head or --base (default idd/7-x): another
                        name gets an empty list, as GitHub would answer for a branch no pull request uses;
                        a call without --state open fails
  on-pr-list.sh         run once (bash) on the first of those two calls — e.g. a push that lands meanwhile
  checks-<k>.json       `gh pr checks` answers in order (k = 1, 2, ...); the last repeats.
                        A missing checks-1.json means "no checks reported".
  checks.rc             exit code for gh pr checks (0 or 8)
  job-<id>.json         `gh api repos/o/r/actions/jobs/<id>`, (job-<id>.err: what gh prints instead), and annotations-<id>.json the annotations of its check run
                        (#888), and run-<id>.json `gh api repos/o/r/actions/runs/<id>`; without the file gh fails with a 404
  earlier-runs.json     check runs of the head that `gh pr checks` no longer shows (#888). `gh api …/commits/<sha>/check-runs`
                        answers with those of the last `gh pr checks` answer that link to a job, and, only when it asks for
                        filter=all, with these too; two on a page. check-runs.py changes the pages (python on `pages`);
                        check-runs.rc fails after the first page
  refs.json             closingIssuesReferences
  commits.json          commits
  merge.rc              exit code of gh pr merge (default 0)
  on-merge.sh           run once (bash) when gh pr merge is called — e.g. to look at what is written before the merge
  on-people.sh          run once (bash) when the people of the pull request are read, the last read on the PR path that can change something
  after-merge-<k>.json  `gh pr view --json state,mergeCommit` answers in order; the last repeats
  pr-view.json          `gh pr view --json state,headRefName,headRefOid,isCrossRepository` (default: the state of
                        after-merge-1.json with the head branch, head commit and fork flag of prs.json)
  pr-view.rc            exit code of that call (default 0)
  earlier-pr.json       `gh pr view --json state,mergeCommit,mergedAt,headRefOid`, the read of a merge an earlier close
                        stage of the same run may have made (default: OPEN); earlier-pr.rc its exit code (default 0);
                        earlier-pr-<k>.json answers that read in order, the last repeating
  pr-rest.json          fields that replace those of `gh api repos/o/r/pulls/9`, the open pull request a rest run took over
                        (#940; default: the entry of prs.json, by me, no reviewer, label or assignee)
  pr-accounts.json      its commits, as the jq of openpr.check_accounts gives them (default: none)
  issue-state           `gh issue view --json state` (default CLOSED)
  issue-body            `gh issue view --json body` (default empty)
  protected             `protected` of the default branch (default false); rules.json, protection.json: the rules and
                        the classic protection of that branch (defaults: none); rules.err, protection.err: what gh says
                        when it cannot read them (exit 1)
  $FAKE_REMOTE          bare repository whose `main` answers `gh api repos/o/r/branches/main`
Every call is appended to calls.log as one JSON array.
"""
import json, os, subprocess, sys
d = os.environ["FAKE_GH_DIR"]
argv = sys.argv[1:]
with open(os.path.join(d, "calls.log"), "a") as fh:
    fh.write(json.dumps(argv) + "\n")
def read(name, default=None):
    p = os.path.join(d, name)
    return open(p).read() if os.path.exists(p) else default
def seq(prefix):
    k = int(read(prefix + ".count", "0")) + 1
    open(os.path.join(d, prefix + ".count"), "w").write(str(k))
    while k >= 1:
        ans = read(f"{prefix}-{k}.json")
        if ans is not None:
            return ans
        k -= 1
    return None
if argv[:2] == ["api", "user"]:
    print(read("login", "me").strip()); sys.exit(0)
if argv[:2] == ["api", "graphql"]:
    q = " ".join(argv)
    query = next((x[6:] for x in argv if x.startswith("query=")), "")
    if query.count("{") != query.count("}"):   # a real gh would get a syntax error (#392 verify r7)
        sys.stderr.write("fake gh: unbalanced GraphQL\n"); sys.exit(1)
    def answer(text):
        """`text` as GitHub would return it for this query: a field the query did not ask for is not in the answer."""
        if "filteredCount" in query:
            return text
        def strip(o):
            if isinstance(o, dict):
                return {k: strip(v) for k, v in o.items() if k != "filteredCount"}
            return [strip(x) for x in o] if isinstance(o, list) else o
        try:
            return json.dumps(strip(json.loads(text)))
        except ValueError:
            return text
    if "mergeQueue" in q:
        print(read("mq.json", '{"data":{"repository":{"mergeQueue":null}}}')); sys.exit(0)
    if "pullRequest" in q:
        def asked(text):   # a field the query does not name is not in the answer
            data = json.loads(text)
            view = ((data.get("data") or {}).get("repository") or {}).get("pullRequest")
            nodes = json.loads(read("review-requests.json", "[]"))
            if isinstance(view, dict) and "reviewRequests(" in query and nodes is not None:
                view.setdefault("reviewRequests", {"totalCount": len(nodes), "nodes": nodes})
            return json.dumps(data)
        hook = os.path.join(d, "on-people.sh")
        if os.path.exists(hook):
            os.rename(hook, hook + ".done")
            subprocess.run(["bash", hook + ".done"], capture_output=True)
        print(asked(answer(read("pr-people.json", '{"data":{"repository":{"pullRequest":{"author":{"login":"me"},"isDraft":false,'
                   '"reviewDecision":null,"reviews":{"totalCount":0,"nodes":[]},"comments":{"totalCount":0,"nodes":[]},'
                   '"userContentEdits":{"totalCount":0,"nodes":[]},'
                   '"timelineItems":{"totalCount":1,"filteredCount":0,"nodes":[]}}}}}')))); sys.exit(0)
    if "node(id" in q and "editor" in query:
        print(read("comment-editor.json", '{"data":{"node":{"editor":{"login":"me"}}}}')); sys.exit(0)
    if "node(id" in q:
        print(read("minimized.json", '{"data":{"node":{"isMinimized":false}}}')); sys.exit(0)
    if "COMMENT_DELETED_EVENT]" in query and read("deletions.json") is not None:   # the deleted comments alone (#350)
        print(answer(read("deletions.json"))); sys.exit(0)
    print(answer(read("authors.json", '{"data":{"repository":{"issue":{"state":"OPEN","author":{"login":"me"},"editor":null,'
               '"userContentEdits":{"totalCount":0,"nodes":[]},'
               '"timelineItems":{"totalCount":3,"filteredCount":0,"nodes":[]}}}}}'))); sys.exit(0)
if argv == ["api", "repos/o/r"]:
    print(json.dumps({"default_branch": read("default-branch", "main").strip()})); sys.exit(0)
if argv[0] == "api" and "/collaborators/" in argv[1]:
    login = argv[1].split("/collaborators/")[1].split("/")[0]
    print(read(f"perm-{login}.json", '{"permission":"admin","role_name":"admin"}')); sys.exit(0)
import re
if argv[0] == "api" and re.match(r"^repos/[^/]+/[^/]+/issues/\d+$", argv[1]):
    print(json.dumps({"state": "open", "title": "t", "labels": [], "body": read("issue-body", ""),
                      "body_html": read("issue-body.html", "")})); sys.exit(0)
if argv[0] == "api" and re.match(r"^repos/o/r/pulls/9/commits", argv[1]):
    print(read("pr-accounts.json", "[]")); sys.exit(0)
if argv[:2] == ["api", "repos/o/r/pulls/9"]:
    p = next(iter(json.loads(read("prs.json", "[]"))), {})
    full = {"full_name": "o/r"}
    view = {"number": 9, "state": "open" if p else "closed", "title": p.get("title", ""), "body": "Refs #7", "html_url": p.get("url", ""), "draft": False,
            "user": {"login": "me"}, "head": {"ref": p.get("headRefName", ""), "sha": p.get("headRefOid", ""), "repo": full},
            "base": {"ref": p.get("baseRefName", ""), "sha": "", "repo": full},
            "requested_reviewers": [], "requested_teams": [], "labels": [], "assignees": []}
    view.update(json.loads(read("pr-rest.json", "{}")))
    print(json.dumps(view)); sys.exit(0)
if argv[0] == "api" and argv[1].endswith("/comments"):
    jq = argv[argv.index("--jq") + 1]
    out = subprocess.run(["jq", "-c", jq], input=read("comments.json", "[]"), capture_output=True, text=True)
    sys.stdout.write(out.stdout); sys.exit(out.returncode)
if argv[:2] == ["repo", "view"]:
    print(json.dumps({"viewerPermission": read("perm", "ADMIN").strip(),
                      "defaultBranchRef": {"name": read("default-branch", "main").strip()}})); sys.exit(0)
def status(name, default):   # <name>.json, or <name>.err: what gh prints on stderr with exit 1
    err = read(name + ".err")
    if err is not None:
        sys.stderr.write(err); sys.exit(1)
    print(read(name + ".json", default)); sys.exit(0)
if argv[0] == "api" and "/rules/branches/" in argv[1]:   # like gh: the first page, and the next one (rules-2.json) with --paginate
    k = int(read("rules.count", "0")) + 1
    open(os.path.join(d, "rules.count"), "w").write(str(k))
    if read("rules.err") is not None:
        sys.stderr.write(read("rules.err")); sys.exit(1)
    late = read(f"rules-from-{k}.json")   # the answer of the k-th read alone
    pages = [late if late is not None else read("rules.json", "[]")]
    if "--paginate" in argv:
        if read("rules-2.err") is not None:
            sys.stderr.write(read("rules-2.err")); sys.exit(1)
        pages += [read("rules-2.json")] if read("rules-2.json") is not None else []
    if "--jq" not in argv:
        print(pages[0]); sys.exit(0)
    for page in pages:
        out = subprocess.run(["jq", "-c", argv[argv.index("--jq") + 1]], input=page, capture_output=True, text=True)
        sys.stdout.write(out.stdout)
        if out.returncode:
            sys.stderr.write(out.stderr); sys.exit(1)
    sys.exit(0)
job = re.match(r"^repos/o/r/(?:actions/(job|run)s/(\d+)$|check-runs/(\d+)/annotations\?per_page=100$)", argv[1]) if argv[0] == "api" else None
if job:
    text = read(f"{job.group(1)}-{job.group(2)}.json" if job.group(1) else f"annotations-{job.group(3)}.json")
    if text is None:   # job-<id>.err: what gh says in its place
        sys.stderr.write(read(f"job-{job.group(2)}.err", "gh: Not Found (HTTP 404)\n")); sys.exit(1)
    if "--jq" not in argv:
        print(text); sys.exit(0)
    out = subprocess.run(["jq", "-c", argv[argv.index("--jq") + 1]], input=text, capture_output=True, text=True)
    sys.stdout.write(out.stdout); sys.exit(1 if out.returncode else 0)
listed = re.match(r"^repos/o/r/commits/([0-9a-f]{40})/check-runs\?(.*)$", argv[1]) if argv[0] == "api" else None
if listed:
    k = int(read("checks.count", "1"))
    while k > 1 and read(f"checks-{k}.json") is None:
        k -= 1
    ends = {"pass": "success", "fail": "failure", "cancel": "cancelled", "skipping": "skipped"}
    runs = [{"id": int(c["link"].rsplit("/", 1)[1]), "name": c["name"], "head_sha": listed.group(1),
             "status": "completed" if c["bucket"] in ends else "in_progress", "conclusion": ends.get(c["bucket"]), "details_url": c["link"]}
            for c in json.loads(read(f"checks-{k}.json", "[]")) if "/job/" in (c.get("link") or "")]
    if "filter=all" in listed.group(2).split("&"):
        runs += json.loads(read("earlier-runs.json", "[]"))
    pages = [{"total_count": len(runs), "check_runs": runs[i:i + 2]} for i in range(0, len(runs), 2)] or [{"total_count": 0, "check_runs": []}]
    exec(read("check-runs.py", "pass"))
    for page in pages if "--paginate" in argv else pages[:1]:
        out = subprocess.run(["jq", "-c", argv[argv.index("--jq") + 1]], input=json.dumps(page), capture_output=True, text=True)
        sys.stdout.write(out.stdout)
        if out.returncode or read("check-runs.rc"):
            sys.stderr.write("gh: Server Error (HTTP 502)\n"); sys.exit(1)
    sys.exit(0)
if argv[0] == "api" and argv[1].endswith("/protection"):
    if read("protection.json") is None and read("protection.err") is None:
        sys.stderr.write("gh: Branch not protected (HTTP 404)\n"); sys.exit(1)
    status("protection", "")
if argv[0] == "api" and "/branches/" in argv[1]:
    sha = subprocess.run(["git", "-C", os.environ["FAKE_REMOTE"], "rev-parse", "main"], capture_output=True, text=True).stdout.strip()
    print(json.dumps({"commit": {"sha": sha}, "protected": json.loads(read("protected", "false"))})); sys.exit(0)
if argv[:2] == ["issue", "view"]:
    field = argv[argv.index("--json") + 1]
    if field == "body":
        print(json.dumps({"body": read("issue-body", "")})); sys.exit(0)
    print(json.dumps({"state": read("issue-state", "CLOSED").strip()})); sys.exit(0)
if argv[:2] == ["pr", "list"] and "--json" in argv and argv[argv.index("--json") + 1] == "number,isCrossRepository":
    hook = os.path.join(d, "on-pr-list.sh")
    if os.path.exists(hook):
        os.rename(hook, hook + ".done")
        subprocess.run(["bash", hook + ".done"], capture_output=True)
    role = "--head" if "--head" in argv else "--base"
    state = argv[argv.index("--state") + 1] if "--state" in argv else None
    if state != "open":
        sys.stderr.write("fake gh: delete-branch lists the open pull requests only\n"); sys.exit(1)
    rc = int(read("prs-other.rc", "0").strip()) or (int(read("prs-base.rc", "0").strip()) if role == "--base" else 0)
    if rc:
        sys.stderr.write("pr list refused\n"); sys.exit(rc)
    if role not in argv or argv.index(role) + 1 >= len(argv) or argv[argv.index(role) + 1] != read("prs-branch", "idd/7-x").strip():
        print("[]"); sys.exit(0)
    print(read("prs-head.json" if role == "--head" else "prs-base.json", "[]")); sys.exit(0)
if argv[:2] == ["pr", "list"]:
    print(read("prs.json", "[]")); sys.exit(0)
if argv[:2] == ["pr", "checks"]:
    hook = os.path.join(d, "on-checks.sh")
    if os.path.exists(hook):
        os.rename(hook, hook + ".done")
        subprocess.run(["bash", hook + ".done"], capture_output=True)
    ans = seq("checks")
    if ans is None:
        sys.stderr.write("no checks reported on the 'x' branch\n"); sys.exit(1)
    print(ans); sys.exit(int(read("checks.rc", "0").strip()))
if argv[:2] == ["pr", "view"]:
    field = argv[argv.index("--json") + 1]
    if field == "closingIssuesReferences":
        print(json.dumps({"closingIssuesReferences": json.loads(read("refs.json", "[]"))})); sys.exit(0)
    if field == "commits":
        print(json.dumps({"commits": json.loads(read("commits.json", "[]"))})); sys.exit(0)
    if field == "state,mergeCommit,mergedAt,headRefOid":
        rc = int(read("earlier-pr.rc", "0").strip())
        if rc:
            sys.stderr.write("fake gh: pr view refused\n"); sys.exit(rc)
        ans = seq("earlier-pr") if read("earlier-pr-1.json") is not None else None   # earlier-pr-<k>.json: in order
        print(ans or read("earlier-pr.json", '{"state":"OPEN","mergeCommit":null,"mergedAt":null,"headRefOid":null}')); sys.exit(0)
    if field == "state,mergeCommit,mergedAt":
        ans = seq("after-merge")
        print(ans if ans is not None else '{"state":"OPEN","mergeCommit":null}'); sys.exit(0)
    if field == "state,headRefName,headRefOid,isCrossRepository":
        rc = int(read("pr-view.rc", "0").strip())
        if rc:
            sys.stderr.write("fake gh: pr view refused\n"); sys.exit(rc)
        ans = read("pr-view.json")
        if ans is None:
            pr = (json.loads(read("prs.json", "[]")) or [{}])[0]
            state = json.loads(read("after-merge-1.json", '{"state":"OPEN"}')).get("state")
            ans = json.dumps({"state": state, "headRefName": pr.get("headRefName"), "headRefOid": pr.get("headRefOid"),
                              "isCrossRepository": pr.get("isCrossRepository")})
        print(ans); sys.exit(0)
    if field == "state":
        ans = read("after-merge-1.json", '{"state":"OPEN"}')
        print(json.dumps({"state": json.loads(ans).get("state")})); sys.exit(0)
if argv[:2] == ["pr", "merge"]:
    if "--disable-auto" in argv:
        sys.exit(0)
    hook = os.path.join(d, "on-merge.sh")
    if os.path.exists(hook):
        os.rename(hook, hook + ".done")
        subprocess.run(["bash", hook + ".done"], capture_output=True)
    rc = int(read("merge.rc", "0").strip())
    if rc: sys.stderr.write("merge refused\n")
    sys.exit(rc)
sys.stderr.write("fake gh: unhandled " + " ".join(argv) + "\n"); sys.exit(2)
