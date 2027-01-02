"""openpr.py — may a rest run go on with an open pull request that an earlier run or a person opened, and is it still
that one? (#940)

rest-queue.py next asks before it hands the pull request out (before a verify is spent on it); close-stage.py push asks
before it pushes, and close-stage.py run asks when it begins and again right before the merge. One set of rules for the
three. Every function returns nothing when nothing holds the pull request back, and raises

  Stop    a person is needed; the message says why
  Unread  (a Stop) what decides it could not be read

Nobody named this pull request, so every doubt leaves it for a person. What cannot be told apart: this account's own edits
of the text of the issue and of the pull request, and a comment of this account in the form of one the skills write.
"""

import os
import re
import unicodedata

import commentauthor
import diagnosis
import intent
import receipt
import reststate
from ghread import Stop, Unread, gh_json, gh_paginated, in_window, operator_login

# ── what its text says ─────────────────────────────────────────────────────

# The words by which the text of a pull request leaves the merge to a person (closed list; letter case and line breaks do
# not count): what idd-all Phase 5 writes, what it wrote before #940, and what idd-implement and idd-all wrote and write
# where no run merges ("ready to merge → after merge, run /idd-close"). The suite holds the list against those texts.
LEFT_TO_A_PERSON = (
    ("this run carries --review", "its text says that the run that opened it carried --review: a person looks first"),
    ("a setting of this repository leaves every merge to a person", "its text says that a setting of the repository left the merge to a person"),
    ("the setting of this repository for merges cannot be read", "its text says that the repository's setting for merges could not be read"),
    ("a claude code cloud session: it never merges", "its text says that a cloud session opened it and leaves the merge to a person"),
    ("will not merge this pr", "its text says that a person decides whether it is merged"),
    ("a person decides", "its text says that a person decides whether it is merged"),
    ("ready to merge", "its text leaves the merge to a person (ready to merge)"),
)
# A line that begins with "Verify gate" is Phase 5's. These two say that no person is waited for; any other is held back.
GOES_ON = ("/idd-all merges this pr next if ci and the close-stage guardrails pass",
           "a later /idd-all rest run may fix them on this branch and merge it")

# The words by which its title does (closed list; letter case, wide punctuation and the form of the apostrophe do not count).
# WIP, DNM, "do not merge" and "don't merge" count anywhere in it; Draft and Hold are ordinary words too, so they count only
# as a tag: in brackets, or at the beginning with a colon after them (or as the whole title).
TITLE_WAITS_RE = re.compile(r"(?<![a-z0-9])(?:wip|dnm|do not merge|don't merge)(?![a-z0-9])"
                            r"|[\[(\u3010] ?(?:draft|hold) ?[\])\u3011]|^(?:draft|hold) ?(?::|$)")


def flat(text):
    return " ".join(text.split()).casefold()


def waits(body):
    """'' when the text of a pull request does not leave it to a person; otherwise why it does."""
    whole = flat(body or "")
    for words, why in LEFT_TO_A_PERSON:
        if words in whole:
            return why
    for line in (body or "").splitlines():
        said = flat(line).lstrip("->*_#[]x ")
        if said.startswith("verify gate") and not any(words in said for words in GOES_ON):
            return "its text has a line about the verify gate that does not say whether a person is waited for"
    return ""


def title_waits(title):
    """'' when the title of a pull request does not leave it to a person; otherwise why it does."""
    if TITLE_WAITS_RE.search(flat(unicodedata.normalize("NFKC", title or "")).replace("\u2019", "'")):
        return "its title says that it is not to be merged yet (WIP, Draft, Hold, DNM, do not merge)"
    return ""


# ── whose draft it is (#903) ───────────────────────────────────────────────

def draft_event(repo, number):
    """The id of the newest event that turned pull request `number` into a draft or ready, or None when none did (one that
    was opened as a draft has none). GitHub gives the ids, so that no clock is compared."""
    found = gh_paginated(f"repos/{repo}/issues/{number}/events?per_page=100",
                         '[.[] | select(.event == "convert_to_draft" or .event == "converted_to_draft" or .event == "ready_for_review") | .id]', f"the events of PR #{number}")
    return found[-1] if found else None


def draft_of_a_run(repo, number, body):
    """'' when a run of IDD made the pull request a draft and nobody did it since; otherwise why its draft mark stays. Asked
    with the text before it is refreshed: the receipt in it says how the draft came about."""
    data, _ = receipt.parse(body)
    made = data.get("drafted") if data and data.get("draft") is True else None
    if made is None:
        return "its receipt does not say that a run made it a draft: a person decides when it is ready"
    now = draft_event(repo, number)
    return "" if now == (None if made == "opened" else made) else "a person turned it into a draft after the run did"


# ── what GitHub says of it ─────────────────────────────────────────────────

def read(repo, number):
    """The pull request as REST returns it, after checking the fields the rules read."""
    view = gh_json(["api", f"repos/{repo}/pulls/{number}"], f"PR #{number}")
    try:
        login = lambda who: who is None or isinstance(who["login"], str)
        ok = (view["number"] == number and view["state"] in ("open", "closed") and isinstance(view["draft"], bool)
              and isinstance(view["title"], str) and (view["body"] is None or isinstance(view["body"], str)) and login(view["user"])
              and all(isinstance(view[end]["ref"], str) and isinstance(view[end]["sha"], str) for end in ("head", "base"))
              and isinstance(view["html_url"], str)
              and all(isinstance(x["login"], str) for k in ("requested_reviewers", "assignees") for x in view[k])
              and all(isinstance(x["slug"], str) for x in view["requested_teams"])
              and all(isinstance(x["name"], str) for x in view["labels"]))
    except (KeyError, TypeError):
        ok = False
    if not ok:
        raise Unread(f"could not read PR #{number}: the answer lacks an expected field")
    return view


def check_open(view, branch, default, me):
    """It is still open, from `branch` of this repository into `default`, by this account, not a draft; nobody was asked for a
    review, nobody else is assigned, it has no label (whoever put it there), and neither its title nor its text waits for a person."""
    pr = f"PR #{view['number']}"
    if view["state"] != "open":
        raise Stop(f"{pr} is not open any more: someone closed or merged it — a closed pull request is not opened again")
    head, base = ((view[end].get("repo") or {}).get("full_name") for end in ("head", "base"))
    if view["head"]["ref"] != branch or not head or head != base:
        raise Stop(f"{pr} does not come from {branch} of this repository any more")
    if view["base"]["ref"] != default:
        raise Stop(f"{pr} goes into {view['base']['ref']}, not into {default}")
    if view["draft"]:
        raise Stop(f"{pr} is a draft")
    author = (view["user"] or {}).get("login")
    if author != me:
        raise Stop(f"{pr} was opened by {author or 'an account GitHub does not name'}, not by this account")
    asked = [x["login"] for x in view["requested_reviewers"]] + ["team " + x["slug"] for x in view["requested_teams"]]
    if asked:
        raise Stop(f"{pr} waits for a review by {', '.join(asked)}")
    others = [x["login"] for x in view["assignees"] if x["login"] != me]
    if others:
        raise Stop(f"{pr} is assigned to {', '.join(others)}")
    if view["labels"]:
        raise Stop(f"{pr} has a label ({', '.join(x['name'] for x in view['labels'])}): a rest run merges none that has one")
    why = title_waits(view["title"]) or waits(view["body"])
    if why:
        raise Stop(f"{pr}: {why}")


def check_accounts(repo, number, commits, me):
    """Every commit of `commits` (full ids: what a merge would bring in) is by this account, as GitHub tells it: its author,
    and its committer, or GitHub itself for a commit made on the web site. One that GitHub knows no account for, or does
    not list for the pull request, counts as another person's."""
    known = {c.get("sha"): c for c in gh_paginated(
        f"repos/{repo}/pulls/{number}/commits?per_page=100",
        "[.[] | {sha, author: .author.login, committer: .committer.login}]", f"the commits of PR #{number}") if isinstance(c, dict)}
    for sha in commits:
        who = known.get(sha) or {}
        if who.get("author") != me or who.get("committer") not in (me, "web-flow"):
            other = next((x for x in (who.get("author"), who.get("committer")) if x not in (me, "web-flow", None)), None)
            raise Stop(f"commit {sha[:7]} of PR #{number} is by {other}, not by this account" if other else
                       f"GitHub does not say which account made commit {sha[:7]} of PR #{number}")


# ── what was said since ────────────────────────────────────────────────────

HTML_COMMENT_LINE_RE = re.compile(r"^\s*<!--(?:(?!-->).)*-->\s*$")


def opening_line(body):
    """The first line of a comment a person sees: blank lines and lines that hold one whole HTML comment (the
    `<!-- idd:comment … -->` marker) are skipped, as intent.is_decision skips them (#790)."""
    for line in (body or "").lstrip("\ufeff").splitlines():
        if line.strip() and not HTML_COMMENT_LINE_RE.match(line):
            return line.lstrip()
    return ""


# What the pipeline posts on an issue by itself: a verify report or the pointer to one, the plan, the Implementation
# Complete, the record of the CI gate; the dashboard and the follow-up table by their markers; a Diagnosis (lib/diagnosis.py).
PIPELINE_RE = re.compile(r"#{1,6}[ \t]*(?:[^\w\s#]+[ \t]*)?Verify(?:: #[0-9]| \(via PR #[0-9])"
                         r"|## Implementation (?:Plan|Complete)(?![A-Za-z0-9_-])|## Local CI: ")
PIPELINE_MARKERS = ("<!-- idd:dashboard -->", "<!-- idd:followup-ledger ")


def pipeline_wrote(body):
    """True when a comment of this account has the form of one the pipeline posts by itself (closed list)."""
    body = (body or "").lstrip("\ufeff \t\r\n")
    return body.startswith(PIPELINE_MARKERS) or bool(PIPELINE_RE.match(opening_line(body))) or diagnosis.is_diagnosis(body)


def on_request(body):
    """True for what a skill posts on an issue at a person's word: idd-comment's types, notes to a Diagnosis. It counts as
    known to the work when it was there before the pull request, and as something new after it."""
    return (body or "").lstrip("\ufeff \t\r\n").startswith("<!-- idd:comment type=") or opening_line(body).startswith("## Diagnosis")


def check_people(repo, number, me):
    """Nobody touched the pull request (intent.check_pr_people), and no bot asked for changes in a review of it: what else a
    bot does there says nothing about whether a person is needed."""
    intent.check_pr_people(repo, number, me, bots_ask=True)


def window(comments, opened):
    """(since, id) — from when on what is said about the issue counts as new to the pull request opened at `opened` (seconds):
    its newest trusted Diagnosis when that is older than the pull request (`id` is that comment), else the pull request."""
    found = intent.newest_diagnosis(comments, operator_login)
    return found if found and found[0] <= opened else (opened, None)


def check_talk(repo, number, me, opened, since, known, comments, meta):
    """Nobody said anything about the issue, or changed it, that the pull request may not know (closed list of what counts):
    another person's comment, edit, label, title or state change since `since` (intent.check_others; `known` is the comment
    the window begins with), and a comment of this account since then that the skills did not write: a person who uses the
    same account may have written it."""
    when = f"after the Diagnosis PR #{number} goes by" if known is not None else f"after PR #{number} was opened"
    intent.check_others(me, since, comments, meta, when, known)
    for c in comments:
        if c.get("login") != me or c.get("type") == "Bot":
            continue
        new = lambda at: (c.get("id") != known and in_window(c.get("created_at"), at)) \
            or (c.get("updated_at") is not None and c.get("updated_at") != c.get("created_at") and in_window(c.get("updated_at"), at))
        if new(since) and not pipeline_wrote(c.get("body")) and (new(opened) or not on_request(c.get("body"))):
            raise Stop(f"this account commented on the issue (or edited a comment) {when}, and not in a form the skills write: "
                       "a person may have")


# ── did its CI fail ────────────────────────────────────────────────────────

CI_RECORD = "## Local CI:"   # how the record of the CI gate begins (idd-ci-gate.sh write_record); it names the commit in full


def check_ci(number, n, sha, comments, places, result=None):
    """No record says that `sha`, the head of the pull request, failed its CI: a commit that did is run again only when a
    person asks for it (#517), and the run of a pull request nobody named has no such word. The records (closed list):

      in each state folder of `places`: the failures in the run state of issue n; its result, when it names this commit
      as one that failed, or names none and says that only a person may ask for another try (`rerun`); what the CI gate
      stored for this commit
      `result`, a result of the close stage that is not in its file any more
      the newest trusted comment on the issue that is the CI gate's record and names this commit, when it is no pass

    One that is there and cannot be read holds it back too."""
    def failed(what):
        raise Stop(f"commit {sha[:7]}, the head of PR #{number}, failed CI before ({what}): it is run again only when a person asks for it")

    # a result written before it named the commit (ci_failed_commit) is taken for one about this commit
    asks = lambda r: isinstance(r, dict) and r.get("ci_failed_commit", sha if r.get("rerun") == "person" else None) == sha
    for place in places:
        for name in (f"idd-all-run-{n}.json", f"idd-all-result-{n}.json", f"idd-ci-gate-{sha}.json"):
            kind, data = reststate.read(os.path.join(place, name))
            if kind == "none":
                continue
            if kind != "ok" or not isinstance(data, dict) or not isinstance(data.get("ci_failures") or [], list):
                raise Stop(f"{name} in {place} cannot be read, so it is not known whether the head of PR #{number} failed CI before")
            for one in data.get("ci_failures") or []:
                if isinstance(one, dict) and one.get("sha") == sha:
                    failed(f"{one.get('result')}, {one.get('at')}, as an earlier run recorded")
            if name.startswith("idd-ci-gate-") and data.get("result") != "pass":
                failed(f"{data.get('result')}, as the CI gate stored")
            if asks(data):
                failed("as the result of an earlier run says")
    if asks(result):
        failed("as the result of an earlier close stage says")
    rule, newest = commentauthor.Rule(operator_login), None
    for c in comments:
        if opening_line(c.get("body")).startswith(CI_RECORD) and sha in c["body"] and rule.counts(c):
            newest = opening_line(c["body"])[len(CI_RECORD):].strip()
    if newest not in (None, "pass"):
        failed(f"{' '.join(newest.split())[:40]}, as its record on the issue says")
