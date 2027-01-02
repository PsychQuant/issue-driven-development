"""takepr.py — the rules for an open pull request that a person named (`/idd-all --pr 34`), and the one issue it is for (#996).

pr-takeover.py asks before anything is changed; close-stage.py asks when it records the run (init), before the push of
Phase 5 (taken-pr), and when it merges (run). The rules are those of a pull request that a rest run finds by itself
(openpr.py), and naming it relaxes three of them, no more (closed list; what it relaxes beside openpr.py is in
references/pr-takeover.md):

  the text may leave the merge to a person   (--review, a cloud session, "ready to merge"): the person who named it decided
  a commit may be by an account of ACCOUNTS  a cloud session commits as `claude`, whoever runs it. Anyone who can push can write
                                             that author, so it is no proof by itself: the pull request has to be by this
                                             account as well, and pr-takeover.py names such commits
  it may be a draft                          until the merge: the close stage merges none, and nobody here marks it ready

The name of its branch and a conflict with the default branch are no rules of openpr.py: pr-takeover.py asks neither.

Every function returns when nothing holds the pull request back, and raises Stop or Unread as openpr.py does. Refused is a
Stop that also says what a person can do (`next`).
"""

import os
import re

import branchname
import cloudsession
import issuerefs
import openpr
from ghread import Stop, gh_paginated, git, run_cmd

ACCOUNTS = ("claude",)   # whose commits are let through as well: what every Claude Code cloud session commits as


class Refused(Stop):
    def __init__(self, why, then):
        super().__init__(why)
        self.next = then


def recorded(state):
    """The pull request that the run of an issue took over ({"pr", "branch", "head"}, which close-stage.py init --take-pr wrote
    into its run state), or None. Stop when the record is there and is not one that init writes."""
    took = (state or {}).get("take_pr")
    if took is None:
        return None
    if not (isinstance(took, dict) and type(took.get("pr")) is int and isinstance(took.get("branch"), str) and took["branch"]):
        raise Stop("the run state has a take_pr that is not a pull request and its branch (edited?)")
    return took


def own_branch(state, n, branch):
    """Is `branch` the branch of a run of issue n (#996)? The one answer for every place that pushes a run's branch or merges
    into it: (yes or no, the number of the pull request when the branch is the one that the run took over). The names
    of the issue are its own (branchname.is_own), and so is the branch of the pull request that the run state records. The default
    branch never is. Without a run state, or with one that cannot be read, the names alone decide."""
    try:
        took = recorded(state)
    except Stop:
        took = None
    if state and branch == state.get("default"):
        return False, None
    if took and branch == took["branch"]:
        return True, took["pr"]
    return branchname.is_own(n, branch), None


def still_open(repo, took, default, me, draft=True):
    """The pull request `took` ({"pr", "branch"}) as GitHub has it now: openpr.check_open, with what naming it lets through."""
    view = openpr.read(repo, took["pr"])
    openpr.check_open(view, took["branch"], default, me, let=("text", "draft") if draft else ("text",))
    return view


def messages(cwd, span):
    """[(commit, its message)] of a range. NUL is the one character that no message can hold."""
    parts = git(cwd, "log", "-z", "--format=%H%x00%B", span).split("\x00")
    return list(zip(parts[::2], parts[1::2]))


OWN_BRANCH_RE = re.compile(r"idd/([0-9]+)(?:-.*)?$")
# the parentheses a subject ends with, when they hold a number: `(#7)`, `(#7, #8)`, `(#7) (#34)`
TAIL_RE = re.compile(r"((?:\([^()]*#[0-9][^()]*\)\s*)+)$")


def issue_of(view, commits):
    """The one issue the pull request is for, or Refused: the number its text declares (issuerefs.py: a line that starts with
    Refs, or a close keyword), when nothing else of it names another one: not its title, not the name of its branch, and no
    commit, on a `Refs` line or at the end of the subject. Its own number never counts."""
    pr = view["number"]
    others = lambda found, n: [x for x in found if x not in (n, pr)]   # noqa: E731
    shown = lambda found: ", ".join(f"#{x}" for x in found)   # noqa: E731
    declared = others(issuerefs.numbers(view["body"])[0], None)
    if not declared:
        raise Refused(f"PR #{pr} names no issue: its text has no line that starts with Refs and a number",
                      "add a line with Refs and the number of its issue to the text of the pull request, then run the same command again")
    if len(declared) > 1:
        raise Refused(f"PR #{pr} names several issues ({shown(declared)}), and only a pull request for one issue is taken over",
                      f"go on with it by hand: /idd-verify --pr {pr} verifies it; merge it, then run /idd-close for each issue")
    n = declared[0]
    settle = (f"decide which issue it is for, make its text, its title and its commits name only that one, and run the same command "
              f"again; or go on with it by hand (/idd-verify --pr {pr})")
    found = others(issuerefs.numbers(view["title"])[1], n)
    if found:
        raise Refused(f"PR #{pr} declares #{n}, and its title names {shown(found)}", settle)
    own = OWN_BRANCH_RE.match(view["head"]["ref"])
    if own and int(own.group(1)) != n:
        raise Refused(f"PR #{pr} declares #{n}, and {view['head']['ref']} is the branch of #{int(own.group(1))}", settle)
    for sha, text in commits:
        tail = TAIL_RE.search(text.split("\n", 1)[0].rstrip())
        found = others(issuerefs.numbers(text, issuerefs.COMMIT_REFS)[0] + issuerefs.numbers(tail.group(1) if tail else "")[1], n)
        if found:
            raise Refused(f"PR #{pr} declares #{n}, and its commit {sha[:7]} names {shown(dict.fromkeys(found))}", settle)
    return n


def check_cloud_origin(cwd, repo):
    """origin of the clone goes to `repo`, by the check of the publish gate (cloud-session.sh): in a Claude Code cloud session it
    is the git proxy of the session, which ghread.origin_mismatch does not take."""
    lib = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cloud-session.sh")
    rc, out, _ = run_cmd(["bash", "-c", '. "$1" && idd_cloud_origin_check "$2" "$3"', "_", lib, cwd, repo])
    if rc != 0:
        raise Stop(" ".join(out.split()) or "where origin goes cannot be read")


TOUCHED = {"labeled": "labelled", "unlabeled": "unlabelled", "renamed": "retitled", "convert_to_draft": "turned to draft",
           "closed": "closed", "reopened": "reopened"}


def check_people(repo, number, me):
    """Nobody commented on the pull request, reviewed or changed it (openpr.check_people). In a cloud session, which has no
    GraphQL and never merges, the same over REST, but for the edits of its text, which REST does not tell."""
    if not cloudsession.is_cloud():
        openpr.check_people(repo, number, me, draft=True)
        return
    who = "login: .user.login, type: .user.type"
    for path, kind, more in ((f"issues/{number}/comments", "comment", ""), (f"pulls/{number}/reviews", "review", ", state")):
        for c in gh_paginated(f"repos/{repo}/{path}?per_page=100", f"[.[] | {{{who}{more}}}]", f"the {kind}s of PR #{number}"):
            if c.get("type") != "Bot":
                raise Stop(f"PR #{number} has a {kind} by {c.get('login') or 'an unknown account'} — a person is involved; they merge this one")
            if c.get("state") == "CHANGES_REQUESTED":
                raise Stop(f"PR #{number} has a review by {c.get('login')} that asks for changes — a person reviews and merges this one")
    for e in gh_paginated(f"repos/{repo}/issues/{number}/events?per_page=100", "[.[] | {event, login: .actor.login, type: .actor.type}]",
                          f"the events of PR #{number}"):
        if e.get("event") in TOUCHED and e.get("type") != "Bot" and e.get("login") != me:
            raise Stop(f"{e.get('login') or 'an unknown account'} {TOUCHED[e['event']]} PR #{number} — a person is involved; they merge this one")
