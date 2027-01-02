#!/usr/bin/env python3
"""The stand-in for gh of the pr-takeover suite: ../cloud-session/fake-gh.py (REST over $CLOUD_GH/state.json) with what that
one does not know, about one pull request. Nothing here reaches a network.

More keys of state.json, each by the number of the pull request (default: none):
  commits   what `pulls/N/commits` holds   reviews   what `pulls/N/reviews` holds   events   what `issues/N/events` holds
  people    fields that replace those of the GraphQL node intent.check_pr_people asks for (default: made from the pull request,
            with the comments and reviews of state.json)
by the number of the issue
  meta      fields that replace those of the GraphQL node intent.issue_meta asks for (default: open, by its author, never edited)
by the name of an account
  access    its permission for the repository (default: `me` has write, anybody else read)
and "queue": true when the default branch has a merge queue. $CLOUD_GH/fail names the paths that fail, as there; `graphql` is
one of them, and so is `pulls by base`, the list of the pull requests into one branch. In a cloud session GraphQL is left to the
other stand-in, which refuses it.
"""
import json
import os
import re
import subprocess
import sys
from urllib.parse import parse_qs, urlsplit

OTHER = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "cloud-session", "fake-gh.py")
D, args = os.environ["CLOUD_GH"], sys.argv[1:]
with open(os.path.join(D, "state.json"), encoding="utf-8") as fh:
    state = json.load(fh)
failing = open(os.path.join(D, "fail")).read().split("\n") if os.path.exists(os.path.join(D, "fail")) else []
jq = next((args[i + 1] for i, a in enumerate(args) if a in ("--jq", "-q")), None)


def answer(value, what):
    with open(os.path.join(D, "calls.log"), "a") as fh:
        fh.write("api " + " ".join(args).replace("\n", " ") + "\n")
    if what in failing:
        print("gh: Server Error (HTTP 502)", file=sys.stderr)
        sys.exit(1)
    text = json.dumps(value)
    if jq is None:
        print(text)
        sys.exit(0)
    sys.exit(subprocess.run(["jq", "-r", "-c", jq], input=text, text=True).returncode)


def person(who):
    return {"login": who["login"], "__typename": who.get("type", "User")}


def conn(nodes, **more):
    return dict(totalCount=len(nodes), nodes=nodes, **more)


if args[:2] == ["api", "graphql"] and os.environ.get("CLAUDE_CODE_REMOTE") != "true":
    query = " ".join(args)
    if "mergeQueue(" in query:
        answer({"data": {"repository": {"mergeQueue": {"id": "q"} if state.get("queue") else None}}}, "graphql")
    if "isMinimized" in query:
        answer({"data": {"node": {"isMinimized": False}}}, "graphql")
    if "issue(number:" in query:
        n = next(a[2:] for a in args if a.startswith("n="))
        node = {"state": state["issues"][n]["state"].upper(), "author": {"login": state["issues"][n]["user"]["login"]}, "editor": None,
                "lastEditedAt": None, "userContentEdits": conn([]), "timelineItems": conn([], filteredCount=0)}
        answer({"data": {"repository": {"issue": dict(node, **state.get("meta", {}).get(n, {}))}}}, "graphql")
    n = next(a[2:] for a in args if a.startswith("p="))
    pr = next(p for p in state["pulls"] if str(p["number"]) == n)
    node = {"isDraft": pr["draft"], "reviewDecision": None, "author": {"login": pr["user"]["login"]},
            "reviews": conn([{"author": person(r["user"]), "state": r["state"]} for r in state.get("reviews", {}).get(n, [])]),
            "comments": conn([{"author": person(c["user"])} for c in state["comments"].get(n, [])]),
            "userContentEdits": conn([]), "timelineItems": conn([], filteredCount=0)}
    answer({"data": {"repository": {"pullRequest": dict(node, **state.get("people", {}).get(n, {}))}}}, "graphql")
m = re.match(r"repos/o/r/(pulls|issues)/([0-9]+)/(commits|reviews|events)(?:\?.*)?$", args[1]) if args[:1] == ["api"] and len(args) > 1 else None
if m:
    answer(state.get(m.group(3), {}).get(m.group(2), []), f"repos/o/r/{m.group(1)}/{m.group(2)}/{m.group(3)}")
who = re.match(r"repos/o/r/collaborators/([^/]+)/permission$", args[1]) if args[:1] == ["api"] and len(args) > 1 else None
if who:
    answer({"permission": state.get("access", {}).get(who.group(1), "write" if who.group(1) == "me" else "read")}, args[1])
base = parse_qs(urlsplit(args[1]).query).get("base") if args[:1] == ["api"] and len(args) > 1 and args[1].startswith("repos/o/r/pulls?") else None
if base:
    answer([p for p in state["pulls"] if p["state"] == "open" and p["base"]["ref"] == base[0]], "pulls by base")
os.execv(sys.executable, [sys.executable, OTHER, *args])
