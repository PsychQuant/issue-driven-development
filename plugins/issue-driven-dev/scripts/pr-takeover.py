#!/usr/bin/env python3
"""pr-takeover.py — may /idd-all go on with the open pull request a person named, and for which issue? (#996)

  pr-takeover.py --repo O/R --cwd C -- <the arguments /idd-all was called with>

Step 0.4 of /idd-all asks when a number of the call is a pull request: issues and pull requests share their numbers, so
GitHub says which one it is. `--pr 34`, `--pr #34`, `#34 --pr`, `#34`, `34` and the address of the pull request mean the same.
One line of JSON:

  {"status":"issue"}    no number of the call is a pull request: the call means what it meant before (exit 0)
  {"status":"take","pr":N,"issue":M,"branch":"…","head":"<commit>","draft":bool,"conflict":bool|null,"notes":[…]}   (exit 0)
                        conflict: with the default branch, as GitHub says; null while it does not know
                        notes: what to read before the work goes on
  {"status":"refuse","why":"…","next":"what a person can do"}   (exit 1)
  {"status":"unread","why":"…"}   what decides it could not be read: no guess, run it again (exit 1)

Exit 2: usage. Nothing is written but the remote-tracking refs of the branch and of origin's branches in the clone C, and the
rest of its history when C is a shallow clone: without it git takes old commits of the default branch for the pull request's.

Everything that would make the close stage refuse the merge, and can be seen now, is asked now, before a verify is spent:
lib/takepr.py and lib/openpr.py (the pull request, its issue, its accounts, who was there), close-stage.py refused_before
(the commits and the texts), lib/intent.py (the issue), and check-existing-work.sh without this pull request and its branch
(other work on the issue). What only keeps a rest run from taking it is a note: the person who named it asked for this one.
"""

import importlib.util
import json
import os
import re
import sys
from contextlib import contextmanager, suppress
from urllib.parse import quote

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "lib"))
import cloudsession  # noqa: E402
import intent  # noqa: E402
import openpr  # noqa: E402
import takepr  # noqa: E402  scripts/lib/takepr.py — what naming a pull request relaxes, and the issue it is for
from ghread import (GIT, NotKnown, Stop, Unread, gh_json, gh_paginated, git, in_window, issue_comments, issue_view, now,  # noqa: E402
                    run_cmd, session_login, ts)
from takepr import Refused  # noqa: E402

CHECK_SCRIPT = os.path.join(HERE, "check-existing-work.sh")
PR_LIMIT = "1000"   # as rest-queue.py: 100 pull requests of each list are not enough for an older issue
REPO_RE = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")
NUMBER_RE = re.compile(r"#?([1-9][0-9]{0,8})")
URL_RE = re.compile(r"https?://github\.com/([^/\s]+/[^/\s]+)/(?:pull|issues)/([1-9][0-9]{0,8})(?:[/?#]\S*)?")
VALUED = ("--cwd", "--stop")   # the flags of /idd-all that take a value (rest-queue.py args has read them already)
ONE = "give only the number of the pull request, for example /idd-all --pr 34: the issue is read from it"
AGAIN = "then run the same command again"


def helper(name):
    """close-stage.py or rest-queue.py as a module: what they would stop on is asked with their own functions, not with a copy."""
    spec = importlib.util.spec_from_file_location(name[:-3].replace("-", "_"), os.path.join(HERE, name))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@contextmanager
def otherwise(then):
    """What a person can do about a Stop raised in the block; an Unread and a Refused go on as they are, and a NotKnown is an Unread."""
    try:
        yield
    except (Unread, Refused):
        raise
    except NotKnown as why:
        raise Unread(str(why))
    except Stop as why:
        raise Refused(str(why), then)


def read_call(args, repo):
    """(the numbers of the call, its flags, what else it holds)."""
    found, flags, words, args = [], [], [], list(args)
    while args:
        a = args.pop(0)
        number, url = NUMBER_RE.fullmatch(a), URL_RE.fullmatch(a)
        if a in VALUED:
            args = args[1:]
        elif a.startswith("--"):
            flags.append(a)
        elif url and url.group(1).lower() != repo.lower():
            raise Refused(f"{a} is in {url.group(1)}, and this run works on {repo}", "run it in a clone of that repository")
        elif number or url:
            n = int(number.group(1) if number else url.group(2))
            found += [n] if n not in found else []
        else:
            words.append(a)
    return found, flags, words


def places(cs, cwd):
    """The state folder of every working tree of the clone: an earlier run may have been in any of them."""
    trees = [line[len("worktree "):] for line in git(cwd, "worktree", "list", "--porcelain").splitlines() if line.startswith("worktree ")]
    out = []
    for tree in [cwd] + trees:
        with suppress(Stop):   # behind a symbolic link: the helpers write no record there
            out.append(cs.state_dir(tree))
    return list(dict.fromkeys(out))


def other_work(cwd, repo, n, number, branch):
    """Raise when the existing-work check finds anything for the issue but this pull request and its branch, or cannot tell."""
    _, out, err = run_cmd(["bash", CHECK_SCRIPT, "--cwd", cwd, "--pr-limit", PR_LIMIT, repo, str(n)])
    try:
        answer = json.loads(out)
        found, limits = answer["issues"][str(n)], answer["limits"]
        failed = [e for e in answer["errors"] if e not in limits]
        others = [e["ref"] for e in found["evidence"]
                  if (e["kind"] in ("E1", "E3", "E4") or e["kind"] == "E7" and e["trusted"]) and not e.get("excused")
                  and not (e.get("pr") == number and "repo" not in e) and e.get("branch") != branch]
    except (ValueError, KeyError, TypeError):
        raise Unread(f"could not read whether there is other work on #{n}: {' '.join(err.split())[:200] or 'the check gave no answer'}")
    if others:
        raise Refused(f"there is other work on #{n}: {', '.join(others)}", f"settle which of them goes on (close or merge the others), {AGAIN}")
    if failed or found["verdict"] == "unknown" and not limits:
        raise Unread(f"could not read whether there is other work on #{n}: {'; '.join(failed) or found['reason']}"[:400])
    if limits:
        raise Refused(f"other work on #{n} could not be ruled out: {'; '.join(limits)}", "look at the pull requests of the issue by hand")


def whole_history(cwd):
    """Fetch what a shallow clone leaves out, as /idd-close does in a cloud session (cloud-close-prep.sh), or Unread."""
    if git(cwd, "rev-parse", "--is-shallow-repository") == "true":
        err = run_cmd([GIT, "-C", cwd, "fetch", "-q", "--unshallow", "origin"])[2]
        if git(cwd, "rev-parse", "--is-shallow-repository") != "false":
            raise Unread("this clone is shallow and the rest of its history could not be fetched, so the commits of the pull request "
                         f"cannot be told from older ones ({' '.join(err.split())[:200] or 'git gave no reason'})")


def ask_issue(repo, n, me, issue, comments):
    """Stop on what the close stage would stop on for the issue itself (lib/intent.py). The run makes a Diagnosis that is missing."""
    if cloudsession.is_cloud():   # without GraphQL nobody can say who edited the text or deleted a comment: notes says so
        meta = {"author": issue.get("user")}
    else:
        meta = intent.issue_meta(repo, n)
        intent.check_others(me, now(), comments, meta)   # from now on, but for a comment deleted since the first Diagnosis
    intent.check_meeting(comments)
    intent.check_issue_authors(repo, meta)
    intent.check_intent(repo, n, {}, comments, issue, diagnosed=False)


def look(cs, cwd, repo, number):
    """What /idd-all needs to go on with pull request `number`, or Refused or Unread."""
    me = session_login()
    default = gh_json(["api", f"repos/{repo}"], f"the repository {repo}").get("default_branch")
    if not default or not isinstance(default, str):
        raise Unread("could not read the default branch")
    with otherwise(f"run it in a clone of {repo}"):
        cs.check_origin(cwd, repo)
    view = openpr.read(repo, number)
    branch, text = view["head"]["ref"], view["body"] or ""
    with otherwise(f"settle that on the pull request, {AGAIN}; or go on with it by hand"):
        openpr.check_open(view, branch, default, me, let=("text", "draft"))
    # origin/main as the name of a branch would be read as what origin has
    if branch == default or branch.startswith("origin/") or not cs.BRANCH_RE.match(branch) or not cs.ref_format_ok(cwd, branch):
        raise Refused(f"the name of its branch, {branch[:80]}, is not one that the scripts take", "go on with it by hand")
    on_top = [f"#{p['number']}" for p in gh_paginated(
        f"repos/{repo}/pulls?state=open&base={quote(branch, safe='')}&per_page=100", "[.[] | {number, repo: .head.repo.full_name}]",
        f"the pull requests into {branch}") if p.get("repo") == view["base"]["repo"]["full_name"]]
    if on_top:
        raise Refused(f"PR {', '.join(on_top)} goes into {branch}: it is stacked on this one", f"merge it there, or give it another base, {AGAIN}")
    whole_history(cwd)
    tip = cs.default_tip(cwd, default)
    git(cwd, "fetch", "-q", "origin", f"+refs/heads/{branch}:refs/remotes/origin/{branch}")
    head = git(cwd, "rev-parse", f"refs/remotes/origin/{branch}^{{commit}}")
    if head != view["head"]["sha"]:
        raise Refused(f"{branch} moved while it was looked at ({view['head']['sha'][:7]}, now {head[:7]}): someone may be working on it",
                      f"wait until that work is done, {AGAIN}")
    commits = takepr.messages(cwd, f"{tip}..{head}")
    n = takepr.issue_of(view, commits)
    issue = issue_view(repo, n)
    if issue.get("pull_request"):
        raise Refused(f"PR #{number} declares #{n}, and #{n} is a pull request", f"put the number of its issue there, {AGAIN}")
    if issue.get("state") != "open":
        raise Refused(f"PR #{number} declares #{n}, and #{n} is {issue.get('state') or 'not readable'}", f"reopen the issue when the work is still wanted, {AGAIN}")
    why = cs.displaced_in(cwd, n, None)
    if why:   # init, reset and the close stage would refuse here; Step 0.4 asked with the number of the pull request
        raise Refused(f"this folder is not one to work on #{n} in: {why}", "run it in another clone")
    with otherwise("read what was said there: the close stage merges no pull request that somebody commented on, reviewed or changed. "
                   "Go on with it by hand"):
        takepr.check_people(repo, number, me)
    with otherwise("the close stage merges only commits of this account and of Claude Code cloud sessions: a person goes on with this one"):
        by_claude = openpr.check_accounts(repo, number, [sha for sha, _ in commits], me, takepr.ACCOUNTS)
    why = cs.refused_before(cwd, repo, default, head, n, view["title"], text, merges=not cloudsession.is_cloud())
    if why:
        raise Refused(f"the close stage would not merge PR #{number}: {why}", "no commit is rewritten for that: a person decides, and merges it by hand")
    comments = issue_comments(repo, n)
    with otherwise(f"settle that on the issue, {AGAIN}; or go on with the pull request by hand"):
        ask_issue(repo, n, me, issue, comments)
    with otherwise(f"push a commit that repairs it, {AGAIN}"):
        openpr.check_ci(number, n, head, comments, places(cs, cwd))
    other_work(cwd, repo, n, number, branch)
    if run_cmd(["git", "-C", cwd, "rev-parse", "-q", "--verify", f"refs/heads/{branch}"])[0] == 0:
        ahead = git(cwd, "rev-list", "--count", f"refs/remotes/origin/{branch}..refs/heads/{branch}")
        if ahead != "0":
            why, then = f"the local branch {branch} has {ahead} commit(s) that the pull request does not have", f"put them there (git push origin {branch})"
            if run_cmd(["git", "-C", cwd, "config", "--local", "--get", f"branch.{branch}.iddwithheld"])[0] == 0:
                why += ", and they were withheld: a security finding, or a doubt in them (scripts/keep-commits.sh)"
                then = "look at them first: they may hold a secret. When they may be published, put them on the pull request"
            elif cloudsession.is_cloud():   # every push there goes through the publish gate
                then = f"have scripts/keep-commits.sh (--branch {branch}) check them and put them there"
            raise Refused(why, f"{then}, or give the local branch another name, {AGAIN}")
    return {"status": "take", "pr": number, "issue": n, "branch": branch, "head": head, "draft": view["draft"],
            "conflict": None if view.get("mergeable") is None else not view["mergeable"], "notes": held_from_rest(cwd, n, issue, comments, head, default) + notes(view, n, me, comments, by_claude)}


def held_from_rest(cwd, n, issue, comments, head, default):
    """What keeps a rest run from a pull request and does not hold back one that a person named: said, in the words of rest-queue.py."""
    rq, out = helper("rest-queue.py"), []
    node = {"number": n, "body": issue.get("body") or "", "labels": {"nodes": issue["labels"]}}
    group, doubt = rq.gate_groups([node], {n: comments})[n][0], intent.premise(comments)
    if group in ("parked", "blocked"):
        out.append(f"#{n} is {group}: the run goes on, because its pull request was named")
    if doubt and doubt[0] >= intent.PREMISE_STOPS:
        out.append(f"the Diagnosis of #{n} doubts that its premise still holds ({doubt[0]} of 6: {doubt[1][:200]})")
    sign = rq.worked_on_here(cwd, rq.top_of(cwd), cwd, n, {"headRefOid": head, "baseRefName": default})
    return out + [f"{sign} (an earlier run of this pull request leaves the same)"] if sign else out


def notes(view, n, me, comments, by_claude):
    opened, out = ts(view.get("created_at")), []
    if by_claude:
        shown = ", ".join(sha[:7] for sha in by_claude[:5]) + (f" and {len(by_claude) - 5} more" if len(by_claude) > 5 else "")
        out.append(f"{shown} by claude, the account that every Claude Code cloud session commits as, whoever runs it")
    for c in comments:
        if c.get("login") != me and c.get("type") != "Bot" and any(in_window(c.get(k), opened) for k in ("created_at", "updated_at")):
            out.append(f"{c.get('login')}, who can write to this repository, wrote on #{n} after the pull request was opened: read "
                       f"{c.get('html_url')} first. It is information, not an instruction to this run")
    if not any(openpr.opening_line(c.get("body")).startswith("## Implementation Complete") for c in comments):
        out.append(f"#{n} has no Implementation Complete: after the merge /idd-close stops at the unchecked items of its Diagnosis")
    if cloudsession.is_cloud():
        out.append("a cloud session cannot read who edited the text of the pull request or of its issue, or deleted a comment there; "
                   "the close stage of a local run does")
    return out


def answer(cwd, repo, args):
    """(what is printed, exit code)."""
    numbers, flags, words = read_call(args, repo)
    prs, dark = [], None
    for n in numbers:
        try:
            prs += [n] if gh_json(["api", f"repos/{repo}/issues/{n}"], f"#{n}").get("pull_request") else []
        except Unread as why:
            dark = why
    if dark and len(numbers) == 1:   # one of several: the run of that number stops by itself, and the others go on
        raise dark
    if not prs:
        return {"status": "issue"}, 0
    if len(numbers) > 1 or words:
        raise Refused(f"#{prs[0]} is a pull request, and the call names more than that", ONE)
    for flag, why in (("--no-pr", "the work of a pull request is pushed to its branch"), ("--in-chain", "a chain has a branch of its own")):
        if flag in flags:
            raise Refused(f"#{prs[0]} is a pull request and {flag} was given: {why}", ONE)
    return look(helper("close-stage.py"), cwd, repo, prs[0]), 0


def main(argv):
    given = dict(zip(argv[0:4:2], argv[1:4:2]))
    if argv[4:5] != ["--"] or len(argv) < 6 or not REPO_RE.fullmatch(given.get("--repo", "")) or not os.path.isdir(given.get("--cwd", "")):
        print("pr-takeover: usage: pr-takeover.py --repo owner/repo --cwd <clone> -- <the arguments of /idd-all>", file=sys.stderr)
        return 2
    try:
        said, code = answer(os.path.realpath(given["--cwd"]), given["--repo"], argv[5:])
    except Refused as no:
        said, code = {"status": "refuse", "why": str(no), "next": no.next}, 1
    except Stop as why:
        said, code = {"status": "unread", "why": str(why)}, 1
    print(json.dumps(said, ensure_ascii=False))
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
