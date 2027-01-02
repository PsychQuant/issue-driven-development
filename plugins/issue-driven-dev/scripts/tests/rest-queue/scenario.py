#!/usr/bin/env python3
"""Write issues.json for a rest-queue scenario.

  scenario.py DIR ISSUE [ISSUE…]

ISSUE is `number[:key=value[,key=value…]]`. Keys:
  author=LOGIN (default me; `none` = the account is gone)   editor=LOGIN (the body was edited by LOGIN)
  edited=yes (the body was edited and GitHub returns no account for the editor)
  labels=a+b                                                html=FIXTURE (fixtures/FIXTURE.html and .md)
  diag=Simple|Plan|Spectra|meeting|parked|premise1…6|premisehidden      (a trusted Diagnosis comment)
  blocking=TEXT                                             (a non-empty ### Blocking in the body)
  status=TEXT                                               (a line `**PR**: TEXT` under ## Current Status in the body)
  by=M[+M…]                                                 (one line `> Blocked by #M` for each at the top of the body; #1000)
  quote=TEXT                                                (a quote with that one line at the top of the body)
  new=yes                                                   (nothing ever happened to the issue: updated_at is created_at; for REST, #995)
  stamped=yes|status|other                                  (with diag=: that Diagnosis has the digest of the body, and the body a
                                                            Current Status idd-update sealed; `status`: the block was changed
                                                            since; `other`: the text above it was)
  assoc=ASSOCIATION                                         (the author_association REST gives for the author of the issue)
  comments=N                                                (total comment count the query reports)
  commenter=LOGIN                                           (one more comment, by that account)
  bot=NAME                                                  (one more comment, by a bot account)
  unlabeled=LABEL/WHO[+LABEL/WHO…]                          (the label was taken off by WHO, oldest first; #571)
  reopened=WHO[+WHO…]                                       (the issue was reopened by WHO, oldest first)
  events=N                                                  (how many such events GitHub says there are: filteredCount)
WHO is a login, `bot:NAME` for a bot account, or `none` for an event GitHub returns no account for. The events of
unlabeled= come before those of reopened=; each is one minute after the one before it.
A diagnosis is the newest comment unless comments=N is given: then the query returns only the last 100
comments, none of them a Diagnosis, and comments-<n>.json holds all N with the Diagnosis as the 5th.
"""
import json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
DIAG = {
    "Simple": "## Diagnosis\n\n### Type\nbug\n\n### Complexity\nSimple\n",
    "Plan": "## Diagnosis\n\n### Type\nfeature\n\n### Complexity\nPlan\n",
    "Spectra": "## Diagnosis\n\n### Type\nfeature\n\n### Complexity\nSpectra\n",
    "meeting": "## Diagnosis\n\n### Type\nmeeting\n\n### Strategy (meeting deliberation)\nPhase A\n",
    "parked": "## Diagnosis\n\n### Type\nbug\n\n### Complexity\nSimple when triggered\n",
}


for score in range(1, 7):   # diag=premise4: a Diagnosis that says how far the premise of the issue still holds (#673)
    DIAG[f"premise{score}"] = DIAG["Simple"] + f"\n### Premise\n- **Premise**: {score} — src/old.py of the body (line 3) is read\n"
DIAG["premisehidden"] = DIAG["Simple"] + "\n<!--\n### Premise\n- **Premise**: 1 — an example\n-->\n"   # GitHub draws none of it (#761)


def resume():
    """diagnosis-resume.py as a module: what idd-diagnose and idd-update write into a body and a Diagnosis (#350)."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("resume", os.path.join(HERE, "..", "..", "diagnosis-resume.py"))
    got = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(got)
    return got


def fixture(name, ext):
    with open(os.path.join(HERE, "fixtures", f"{name}.{ext}"), encoding="utf-8") as fh:
        return fh.read()


def user(login):
    return {"login": login, "__typename": "User"}


def actor(who):
    if who == "none":
        return None
    if who.startswith("bot:"):
        return {"login": who[4:], "__typename": "Bot"}
    return user(who)


def timeline(opts):
    """What the query's timelineItems holds for the issue: the label removals and the reopenings (#571)."""
    events = []
    for item in [x for x in opts.get("unlabeled", "").split("+") if x]:
        label, _, who = item.partition("/")
        events.append({"__typename": "UnlabeledEvent", "actor": actor(who), "label": {"name": label}})
    for who in [x for x in opts.get("reopened", "").split("+") if x]:
        events.append({"__typename": "ReopenedEvent", "actor": actor(who)})
    for i, e in enumerate(events):
        e["createdAt"] = "2026-11-02T00:%02d:00Z" % i
    return {"totalCount": len(events), "filteredCount": int(opts.get("events", len(events))), "nodes": events}


def node(spec, out_dir):
    number, _, rest = spec.partition(":")
    opts = dict(kv.split("=", 1) for kv in rest.split(",") if kv)
    n = int(number)
    body, html = "A plain issue. SECRET-BODY-TEXT\n", "<p dir=\"auto\">A plain issue. SECRET-BODY-TEXT</p>"
    if "html" in opts:
        body, html = fixture(opts["html"], "md"), fixture(opts["html"], "html")
    for line in [f"Blocked by #{m}" for m in opts.get("by", "").split("+") if m] + ([opts["quote"]] if "quote" in opts else []):
        body, html = f"> {line}\n\n{body}", f'<blockquote>\n<p dir="auto">{line}</p>\n</blockquote>\n{html}'
    if "blocking" in opts:
        body += f"\n---\n\n## Current Status\n\n**Phase**: diagnosed\n\n### Blocking\n- {opts['blocking']}\n"
    if "status" in opts:
        body += f"\n---\n\n## Current Status\n\n**Phase**: verified\n**PR**: {opts['status']}\n"
    report = DIAG.get(opts.get("diag"), "")
    if "stamped" in opts:
        status = "## Current Status\n\n**Phase**: diagnosed"
        body = resume().splice.splice(body, status)[1]
        report = resume().stamped(report, resume().body_digest(body)[0])
        html += "\n<hr>\n<h2>Current Status</h2>\n<p><strong>Phase</strong>: diagnosed</p>"
        body = {"yes": body, "status": body + "\nlater", "other": "More.\n\n" + body}[opts["stamped"]]
    comments, total = [], 0
    if "diag" in opts:
        comments = [{"authorAssociation": "MEMBER", "body": report, "author": user("me")}]
        total = 1
    if "commenter" in opts:
        comments.append({"authorAssociation": "NONE", "body": "an outside remark", "author": user(opts["commenter"])})
        total += 1
    if "bot" in opts:
        comments.append({"authorAssociation": "NONE", "body": "automated note",
                         "author": {"login": opts["bot"], "__typename": "Bot"}})
        total += 1
    if "comments" in opts:
        total = int(opts["comments"])
        every = [{"assoc": "MEMBER", "body": f"comment {i}", "login": "me", "type": "User"} for i in range(1, total + 1)]
        if "diag" in opts:
            every[4] = {"assoc": "MEMBER", "body": DIAG[opts["diag"]], "login": "me", "type": "User"}
        if "commenter" in opts:   # older than the 100 comments the query returns
            every[2] = {"assoc": "NONE", "body": "an outside remark", "login": opts["commenter"], "type": "User"}
        with open(os.path.join(out_dir, f"comments-{n}.json"), "w", encoding="utf-8") as fh:
            json.dump(every, fh)
        comments = [{"authorAssociation": c["assoc"], "body": c["body"], "author": user(c["login"])} for c in every[-100:]]
    author = opts.get("author", "me")
    labels = [l for l in opts.get("labels", "").split("+") if l]
    return {
        "number": n,
        **({"created": "2026-10-01T00:00:00Z", "updated": "2026-10-01T00:00:00Z"} if "new" in opts else {}),
        "title": f"Issue {n} SECRET-TITLE-TEXT",   # never requested by the helper, never printed
        "author": actor(author) if author.startswith("bot:") else None if author == "none" else {"login": author},
        "editor": {"login": opts["editor"]} if "editor" in opts else None,
        "lastEditedAt": "2026-11-01T00:00:00Z" if ("editor" in opts or opts.get("edited") == "yes") else None,
        "labels": {"totalCount": len(labels), "nodes": [{"name": l} for l in labels]},
        "body": body, "bodyHTML": html, "assoc": opts.get("assoc", ""),   # the last one: for REST only
        "comments": {"totalCount": total, "nodes": comments},
        "timelineItems": timeline(opts),
    }


def main():
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    nodes = [node(spec, out_dir) for spec in sys.argv[2:]]
    with open(os.path.join(out_dir, "issues.json"), "w", encoding="utf-8") as fh:
        json.dump(nodes, fh)


if __name__ == "__main__":
    main()
