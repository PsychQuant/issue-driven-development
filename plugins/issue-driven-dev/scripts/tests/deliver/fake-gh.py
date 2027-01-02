#!/usr/bin/env python3
"""gh for the deliver suite (and one scenario of the rest-queue suite): one repository o/r, its pull requests in $FX/prs.json, every call in $FX/calls.

$FX files that change an answer: no-push (no write access), no-undo (a pull request cannot be turned into a draft), events (the draft events GitHub knows, one JSON list), no-draft (the POST of a draft is refused), lost (the next POST
is made and its answer lost), down (every call fails), private."""
import json
import os
import re
import sys

FX = os.environ["FX"]
argv = sys.argv[1:]
has = lambda name: os.path.exists(os.path.join(FX, name))


def load():
    return json.load(open(os.path.join(FX, "prs.json"))) if has("prs.json") else []


def save(prs):
    json.dump(prs, open(os.path.join(FX, "prs.json"), "w"))


def out(data):
    jq = argv[argv.index("--jq") + 1] if "--jq" in argv else None
    if jq is None:
        print(json.dumps(data))
    elif jq in (".login", ".default_branch", ".title", ".private"):
        print(data[jq[1:]] if jq != ".private" else str(data["private"]).lower())
    elif jq.startswith("if .draft == true"):
        print(data["html_url"] if data["draft"] else "not a draft: " + data["html_url"])
    elif jq.startswith(".html_url"):
        print(data["html_url"])
    elif "id" in data and "login" in data:
        print(f"{data['id']}+{data['login']}@users.noreply.github.com")
    else:
        print(json.dumps(data))
    sys.exit(0)


with open(os.path.join(FX, "calls"), "a") as fh:
    fh.write(" ".join(argv) + "\n")
if has("down"):
    sys.exit("gh: could not connect")
if argv[:2] == ["pr", "ready"]:
    prs, undo = load(), "--undo" in argv
    if undo and has("no-undo"):
        sys.exit("gh: not supported")
    for p in prs:
        if argv[2] in (str(p["number"]), p["html_url"]):
            p["draft"] = undo
    events = json.load(open(os.path.join(FX, "events"))) if has("events") else []
    json.dump(events + [{"id": 100 + len(events), "event": "convert_to_draft" if undo else "ready_for_review"}], open(os.path.join(FX, "events"), "w"))
    save(prs)
    sys.exit(0)
flag = lambda name: argv[argv.index(name) + 1]
if argv[:2] == ["pr", "list"]:   # the push of a rest run
    print(json.dumps([{"url": p["html_url"], "isCrossRepository": False, "baseRefName": p["base"]["ref"], "author": p["user"], "isDraft": p["draft"]} for p in load() if p["state"] == "open"]))
    sys.exit(0)
if argv[:2] == ["pr", "edit"]:
    prs = load()
    for p in prs:
        if p["html_url"] == argv[2]:
            p["body"] = open(flag("--body-file")).read()
    save(prs)
    sys.exit(0)
if argv[:2] == ["pr", "create"]:
    prs, url = load(), "https://github.com/o/r/pull/1"
    save(prs + [{"number": 1, "title": flag("--title"), "body": open(flag("--body-file")).read(), "draft": "--draft" in argv, "state": "open",
                 "user": {"login": "me"}, "html_url": url, "head": {"ref": flag("--head"), "repo": {"id": 1}}, "base": {"ref": flag("--base"), "repo": {"id": 1}}}])
    print(url)
    sys.exit(0)
if argv[0] != "api":
    sys.exit("unexpected: gh " + " ".join(argv))
path, _, query = argv[1].partition("?")
method = argv[argv.index("-X") + 1] if "-X" in argv else "GET"
sent = json.load(sys.stdin) if "--input" in argv else {}
if path == "user":
    out({"login": "me", "id": 1})
if path in ("repos/o/r", "repos/o/code"):
    out({"default_branch": "main", "private": has("private"), "permissions": {"push": not has("no-push")}, "html_url": "https://github.com/" + path[6:]})
if re.fullmatch(r"repos/o/r/issues/\d+", path):
    out({"title": open(os.path.join(FX, "title")).read().strip(), "user": {"login": "me"}, "body": "", "author_association": "OWNER", "html_url": "https://github.com/o/r/issues/5"})
if re.fullmatch(r"repos/o/r/issues/\d+/comments", path):
    out([])
if re.fullmatch(r"repos/o/(?:r|code)/issues/\d+/events", path):   # the ids, as the filter of openpr.draft_event gives them
    print(json.dumps([e["id"] for e in (json.load(open(os.path.join(FX, "events"))) if has("events") else [])]))
    sys.exit(0)
m = re.fullmatch(r"repos/o/(?:r|code)/pulls(?:/(\d+))?", path)
if not m:
    sys.exit("gh: Not Found (HTTP 404) " + path)
prs = load()
if method == "POST":
    if has("no-draft") and sent.get("draft"):
        sys.exit("gh: Draft pull requests are not supported in this repository. (HTTP 422)")
    n = len(prs) + 1
    pr = {"number": n, "title": sent["title"], "body": sent["body"], "draft": sent.get("draft", False), "state": "open",
          "user": {"login": "me"}, "html_url": f"https://github.com/{path[6:].rsplit('/', 1)[0]}/pull/{n}",
          "head": {"ref": sent["head"], "repo": {"id": 1}}, "base": {"ref": sent["base"], "repo": {"id": 1}}}
    save(prs + [pr])
    if has("lost"):
        os.unlink(os.path.join(FX, "lost"))
        sys.exit("gh: connection reset")
    out(pr)
if m.group(1):
    pr = next(p for p in prs if p["number"] == int(m.group(1)))
    if method == "PATCH":
        pr.update(sent)
        save(prs)
    out(pr)
out([p for p in prs if "state=all" in query or p["state"] == "open"])
