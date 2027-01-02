#!/usr/bin/env python3
"""A stand-in for gh as a Claude Code cloud session has it (#416): REST answers from a state file, and everything that
goes through GraphQL — every porcelain command, `gh api graphql` — or the search API gets GitHub's 403. Each refused call
is a line `REJECT <arguments>` in $CLOUD_GH/calls.log, so a call on the path that was not ported fails the suite.

State, $CLOUD_GH/state.json: {"repo": {…}, "repos": {"a/b": {…}}, "issues": {"7": {…}}, "comments": {"7": […]}, "pulls": […],
"timeline": {"7": […]}, "links": {"7": {"sub_issues": […], "dependencies/blocking": […]}}, "commits": {"<sha>": {…}}, "renamed": {"old/name": "o/r"}, "permissions": {"<login>": "read"}} in REST shapes; a GET under an old name is redirected, as GitHub does it.
$CLOUD_GH/fail holds one path per line; a GET of such a path answers 404 with GitHub's JSON error on stdout, as `gh api`
prints it. Writes change the state. Nothing here reaches a network.
"""
import json
import os
import subprocess
import sys
import time
from urllib.parse import parse_qs, unquote, urlsplit

D = os.environ["CLOUD_GH"]
GRAPHQL_403 = "HTTP 403: GitHub GraphQL is not available from Claude Code sessions; use the REST API (https://api.github.com/graphql)"
args = sys.argv[1:]
if args[:2] == ["api", "-X"] and len(args) > 3:   # gh takes the method before the path too
    args = ["api", args[3], "-X", args[2]] + args[4:]


def log(word):
    with open(os.path.join(D, "calls.log"), "a") as fh:
        fh.write(word + " " + " ".join(args).replace("\n", " ") + "\n")


def reject(message):
    log("REJECT")
    print(message, file=sys.stderr)
    sys.exit(1)


def missing():
    print('{"message":"Not Found","documentation_url":"https://docs.github.com/rest","status":"404"}')
    print("gh: Not Found (HTTP 404)", file=sys.stderr)
    sys.exit(1)


if args[:2] == ["auth", "status"]:   # the token of the session is a placeholder
    log("AUTH")
    print("The token in GH_TOKEN is invalid.", file=sys.stderr)
    sys.exit(1)
if args[:2] == ["auth", "token"]:
    log("AUTH")
    print("placeholder")
    sys.exit(0)
if args[:1] != ["api"] or args[1:2] == ["graphql"]:
    reject(GRAPHQL_403)
if args[1].startswith("search/"):
    reject("gh: GitHub access to this API path is not enabled for this session (HTTP 403)")
log("api")

method, jq, fields, i = None, None, {}, 2
while i < len(args):
    a = args[i]
    if a in ("-X", "--method"):
        method, i = args[i + 1], i + 2
    elif a in ("--jq", "-q"):
        jq, i = args[i + 1], i + 2
    elif a == "--hostname":   # this GitHub is github.com; a call for another host must not read as answered
        if args[i + 1] != "github.com":
            reject(f"fake gh: unexpected host {args[i + 1]}")
        i += 2
    elif a in ("-H", "--header"):
        i += 2
    elif a in ("-f", "-F"):
        key, value = args[i + 1].split("=", 1)
        if a == "-F" and value.startswith("@"):
            value = sys.stdin.read() if value == "@-" else open(value[1:], encoding="utf-8").read()
        fields[key], i = value, i + 2
    elif a == "--input":
        fields, i = json.load(sys.stdin), i + 2
    elif a in ("--paginate", "--silent"):
        i += 1
    else:
        sys.exit(f"fake gh: unexpected argument {a}")
method = method or ("POST" if fields else "GET")
url = urlsplit(args[1].replace("{owner}/{repo}", "o/r"))   # gh fills these in from the remote of the current directory
path, query = unquote(url.path).strip("/"), {k: v[0] for k, v in parse_qs(url.query).items()}
statefile = os.path.join(D, "state.json")
with open(statefile, encoding="utf-8") as fh:
    state = json.load(fh)
if method == "GET" and os.path.exists(os.path.join(D, "fail")):
    with open(os.path.join(D, "fail")) as fh:
        if path in fh.read().split("\n"):
            missing()


def out(value, save=False):
    if save:
        with open(statefile, "w", encoding="utf-8") as fh:
            json.dump(state, fh)
    if "--silent" in args:
        sys.exit(0)
    text = json.dumps(value)
    if jq is None:
        print(text)
        sys.exit(0)
    sys.exit(subprocess.run(["jq", "-r", "-c", jq], input=text, text=True).returncode)


def page(items):
    n, k = int(query.get("per_page", 30)), int(query.get("page", 1))
    return items if "--paginate" in args else items[(k - 1) * n:k * n]


parts = path.split("/")
if method == "GET" and "/".join(parts[1:3]) in state.get("renamed", {}):   # #959
    parts[1:3] = state["renamed"]["/".join(parts[1:3])].split("/")
now = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 86400))   # after the run's start, however slow the machine
if path.startswith(("users/", "orgs/")) or path == "repos/o/r/collaborators":   # REST, and refused by the session's proxy (#958)
    reject("gh: Access to this GitHub API path is not permitted through this proxy. (HTTP 403)")
if path == "user":
    out({"login": "me", "id": 1})
if parts[0] == "repos" and "/".join(parts[1:]) in state.get("repos", {}):   # other repositories of the session, read only (#960)
    out(state["repos"]["/".join(parts[1:])])
if parts[:3] != ["repos", "o", "r"]:
    print("gh: GitHub access to this repository is not enabled for this session. Use add_repo. (HTTP 403)", file=sys.stderr)
    sys.exit(1)
rest = parts[3:]
if not rest:
    out(state["repo"])
if rest[0] == "collaborators" and len(rest) == 3 and rest[2] == "permission":   # one account: the proxy lets it through (#1029)
    out({"permission": state.get("permissions", {}).get(rest[1], "none")})
if rest == ["assignees"]:   # logins, no names
    out(page([{"login": login, "type": "User"} for login in state.get("assignees", ["me"])]))
if rest[0] == "issues" and len(rest) == 2 and rest[1] in state["issues"]:
    issue = state["issues"][rest[1]]
    if method == "PATCH":
        issue.update(fields)
        out(issue, True)
    out(issue)
if rest[0] == "issues" and len(rest) == 1 and method == "POST":
    issue = dict(fields, number=8, state="open", html_url="https://github.com/o/r/issues/8")
    state["issues"]["8"] = issue
    out(issue, True)
if rest[:2] == ["issues", "comments"] and len(rest) == 3:   # one comment, by its number
    one = next((c for cs in state["comments"].values() for c in cs if str(c["id"]) == rest[2]), None)
    if one is None:
        missing()
    if method == "PATCH":
        one.update(fields)
        out(one, True)
    out(one)
if rest[0] == "issues" and len(rest) == 3 and rest[2] == "comments":
    comments = state["comments"].setdefault(rest[1], [])
    if method == "POST":
        cid = 100 + len(comments)
        comment = {"id": cid, "node_id": "IC_x", "issue_url": f"https://api.github.com/repos/o/r/issues/{rest[1]}", "html_url": f"https://github.com/o/r/issues/{rest[1]}#issuecomment-{cid}",
                   "user": {"login": "me", "type": "User"}, "author_association": "OWNER", "created_at": now,
                   "updated_at": now, "minimized": None, "body": fields["body"], "body_html": ""}
        comments.append(comment)
        out(comment, True)
    out(page(comments))
if rest[0] == "issues" and len(rest) == 3 and rest[2] == "events":
    out([])
if rest[0] == "issues" and len(rest) == 3 and rest[2] == "timeline":   # #959
    out(page(state.get("timeline", {}).get(rest[1], [])))
if rest[0] == "issues" and "/".join(rest[2:]) in ("sub_issues", "dependencies/blocking", "dependencies/blocked_by"):   # #959
    out(page(state.get("links", {}).get(rest[1], {}).get("/".join(rest[2:]), [])))
if rest[0] == "commits" and len(rest) == 2 and rest[1] in state.get("commits", {}):   # #959
    out(state["commits"][rest[1]])
if rest[0] == "labels" and len(rest) == 2 and rest[1] in ("bug", "enhancement"):
    out({"name": rest[1]})
if rest[0] == "pulls" and len(rest) == 1:
    if method == "POST":
        n = 77 + len(state["pulls"])
        pr = {"number": n, "title": fields["title"], "body": fields["body"], "state": "open", "draft": False,
              "html_url": f"https://github.com/o/r/pull/{n}", "user": {"login": "me"}, "created_at": now, "merged_at": None,
              "head": {"ref": fields["head"], "sha": "0" * 40, "repo": {"id": 1}},
              "base": {"ref": fields["base"], "repo": {"id": 1}}}
        state["pulls"].insert(0, pr)
        out(pr, True)
    prs = [p for p in state["pulls"] if query.get("state", "open") in (p["state"], "all")]
    if ":" in query.get("head", ""):
        prs = [p for p in prs if query["head"] == "o:" + p["head"]["ref"]]
    out(page(prs))
if rest[0] == "pulls" and len(rest) == 2:
    pr = next((p for p in state["pulls"] if str(p["number"]) == rest[1]), None)
    if pr is None:
        missing()
    if method == "PATCH":
        pr.update(fields)
        out(pr, True)
    out(pr)
missing()
