"""openissues.py — the open issues of a repository over REST, for rest mode where GraphQL is blocked (#995).

Locally rest-queue.py reads them with one GraphQL query. read() gives the same nodes from REST, so that one classification
judges both, and what REST does not have is said instead of guessed:

  from the list   number, author, labels, body and its rendering, the counts of the dependencies (one request for each 100)
  per issue       every comment, when the list counts one; every event, for who took a label off or reopened it (#571)
  nowhere         who edited the body last, and when

Cost. For 150 issues that all have comments: 2 requests for the list, 150 for the comments and 150 for the events, eight at
a time. What was read per issue is kept in a file of this account, and an issue is asked about again only when its
`updated_at`, its number of comments or its labels differ from then. (The labels too: whether taking one off moves
`updated_at` is not documented, and it is what decides who released an issue.) A later call costs the list and two requests for
each changed issue. What was read before a failure is kept, so that the next call goes on from there.

Who edited the body last. Not knowing is never read as "nobody else" (edit_doubt); the first of these that holds decides:
  1. nothing ever happened to the issue (`updated_at` is `created_at`): nobody edited it
  2. the newest Diagnosis that counts carries the digest of this very body, and the Current Status block is as idd-update
     wrote it (#350): a run that may write read this text
  3. anything else: it cannot be told, with the reason
Rule 2 covers the text above Current Status only. The seal of that block has no key: who can edit the body without write
access (the Moderate role) can change the block, `### Blocking` too, and seal it again, and no comment that counts vouches
for the block. This is open, and has to be settled before rest mode may run in a cloud session.
An author who cannot write is an outsider before this is asked. That the author can write is no answer: on GitHub the Moderate
role, which cannot push, can edit the text of others.
"""

import concurrent.futures
import importlib.util
import json
import os
import tempfile

from ghread import FULL_JSON, TEST, Stop, Unread, gh_paginated, issue_comments, latest_diagnosis, now, ts

SCRIPTS = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WHAT = "the open issues"
CACHE_VERSION = 1
AT_ONCE = 8
SETTLED = 10   # seconds: an issue changed this recently is not kept, `updated_at` tells two changes of one second apart by nothing
KEPT = ("assoc", "body", "login", "type")   # what the classification reads of a comment
EVENTS = {"unlabeled": "UnlabeledEvent", "reopened": "ReopenedEvent"}   # the events that release an issue (intent.RELEASE_EVENTS)

_RESUME = []


def _resume():
    """diagnosis-resume.py as a module: the stamp, the digest of a body and the seal have one implementation."""
    if not _RESUME:
        spec = importlib.util.spec_from_file_location("diagnosis_resume", os.path.join(SCRIPTS, "diagnosis-resume.py"))
        _RESUME.append(importlib.util.module_from_spec(spec))
        spec.loader.exec_module(_RESUME[0])
    return _RESUME[0]


def edit_doubt(issue, comments):
    """'' when nobody without write access can have edited the body last; otherwise why that cannot be told (the words of
    the class `editor-unknown` say what this is the reason of)."""
    if issue["updated_at"] == issue["created_at"]:
        return ""
    try:
        report = latest_diagnosis(comments)
        if not report:
            return "no Diagnosis that counts vouches for the text"
        resume, body = _resume(), issue["body"]
        stamp = resume.stamp_of(report)
        if stamp is None:
            return "its newest Diagnosis has no digest of the text (it is from before #350, or was broken off)"
        digest, managed = resume.body_digest(body)
        if managed and resume.splice.status_is_sealed(body) is False and stamp in (digest, resume.body_digest(body, marked=False)[0]):
            return "its Current Status is not as idd-update wrote it"
        if digest != stamp:
            return "the text is not the one its newest Diagnosis read"
        return ""
    except Exception as exc:   # no Markdown parser, or a text it gives up on: this one issue cannot be judged
        return f"its text could not be compared ({type(exc).__name__}: {str(exc)[:80]})"


def cache_path(repo):
    base = os.environ.get("IDD_REST_CACHE") if TEST else None
    return os.path.join(base or os.path.join(os.path.expanduser("~"), ".claude", ".idd", "rest-cache"), repo.lower().replace("/", "--") + ".json")


def _load(repo):
    """{number as text: what was read of the issue}; empty when there is no file this version wrote for this repository."""
    try:
        with open(cache_path(repo), encoding="utf-8") as fh:
            data = json.load(fh)
        if data["version"] == CACHE_VERSION and data["repo"] == repo.lower():
            return {n: x for n, x in data["issues"].items() if isinstance(x["key"], list) and isinstance(x["events"], list)
                    and all(set(c) == set(KEPT) for c in x["comments"])}
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        pass
    return {}


def _save(repo, kept):
    """Written beside its place and moved there, for this account only. A file that cannot be written costs the next call
    its requests, and nothing else."""
    path, tmp = cache_path(repo), None
    try:
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        fd, tmp = tempfile.mkstemp(prefix=".", dir=os.path.dirname(path))
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump({"version": CACHE_VERSION, "repo": repo.lower(), "issues": kept}, fh)
        os.replace(tmp, path)
    except OSError:
        if tmp and os.path.exists(tmp):
            os.unlink(tmp)


def _listed(repo):
    """Every open issue as REST lists it, without the pull requests; Stop unless every field that is read is there."""
    found = {}
    for x in gh_paginated(f"repos/{repo}/issues?state=open&sort=created&direction=asc&per_page=100", ".", WHAT, accept=FULL_JSON):
        try:
            if "pull_request" in x:
                continue
            issue = {"number": x["number"], "user": x["user"], "body": x["body"] or "", "body_html": x["body_html"] or "",
                     "created_at": x["created_at"], "updated_at": x["updated_at"], "comments": x["comments"],
                     "labels": [l["name"] for l in x["labels"]], "deps": x.get("issue_dependencies_summary")}
            ok = (type(issue["number"]) is int and type(issue["comments"]) is int and ts(issue["created_at"]) and ts(issue["updated_at"])
                  and (issue["user"] is None or isinstance(issue["user"]["login"], str))
                  and all(isinstance(v, str) for v in (issue["body"], issue["body_html"], *issue["labels"])))
        except (KeyError, TypeError):
            ok = False
        if not ok:
            raise Unread(f"could not read {WHAT}: an issue in the answer lacks an expected field")
        found.setdefault(issue["number"], issue)   # a page boundary that moved while reading
    return list(found.values())


def _event(e):
    """An event of REST as the GraphQL read has it (intent.last_releases reads both)."""
    actor, label = e.get("actor"), e.get("label")
    return {"__typename": EVENTS[e["event"]], "createdAt": e.get("created_at"),
            "actor": actor and {"login": actor.get("login"), "__typename": actor.get("type")},
            **({"label": {"name": (label or {}).get("name")}} if e["event"] == "unlabeled" else {})}


def _read_one(repo, issue):
    """The comments and the releases of one issue: two requests, one when the list counts no comment."""
    n, comments = issue["number"], []
    if issue["comments"]:
        comments = [{k: c.get(k) for k in KEPT} for c in issue_comments(repo, n)]
        if len(comments) < issue["comments"]:
            raise Stop(f"the comments of #{n} could not be read completely ({len(comments)} of {issue['comments']})")
    events = gh_paginated(f"repos/{repo}/issues/{n}/events?per_page=100", ".", f"the events of #{n}")
    if not all(isinstance(e, dict) for e in events):
        raise Unread(f"could not read the events of #{n}: an entry of the answer is no event")
    return {"key": _key(issue), "comments": comments, "events": [_event(e) for e in events if e.get("event") in EVENTS]}


def _key(issue):
    return [issue["updated_at"], issue["comments"], sorted(issue["labels"])]


def read(repo):
    """(nodes, {number: comments}) of every open issue, oldest first: the nodes of rest-queue.py's query, with `deps` (its
    issue_dependencies_summary) and `edit_doubt` in place of the last editor."""
    began = now()   # before the list: an issue changed while the reads went on is recent, however long they took
    issues, had = _listed(repo), _load(repo)
    got = {i["number"]: had[str(i["number"])] for i in issues if had.get(str(i["number"]), {}).get("key") == _key(i)}
    todo = [i for i in issues if i["number"] not in got]
    if todo:
        failed = None
        with concurrent.futures.ThreadPoolExecutor(max_workers=AT_ONCE) as pool:
            jobs = [(i["number"], pool.submit(_read_one, repo, i)) for i in todo]
            for n, job in jobs:
                try:
                    if failed is None or not job.cancel():
                        got[n] = job.result()
                except Stop as exc:
                    failed = failed or exc
        recent = {i["number"] for i in issues if began - ts(i["updated_at"]) < SETTLED}
        _save(repo, {str(n): x for n, x in got.items() if n not in recent})
        if failed:
            raise failed
    nodes = []
    for i in issues:
        x = got[i["number"]]
        nodes.append({"number": i["number"], "author": i["user"], "editor": None, "lastEditedAt": None,
                      "labels": {"nodes": [{"name": name} for name in i["labels"]]}, "body": i["body"], "bodyHTML": i["body_html"],
                      "timelineItems": {"filteredCount": len(x["events"]), "nodes": x["events"]},
                      "deps": i["deps"], "edit_doubt": edit_doubt(i, x["comments"])})
    return nodes, {n: got[n]["comments"] for n in got}
