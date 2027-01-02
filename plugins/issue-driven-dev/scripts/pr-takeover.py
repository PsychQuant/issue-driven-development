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

Exit 2: usage. Nothing is written but the remote-tracking refs of the branch and of origin's branches in the clone C.

Everything that would make the close stage refuse the merge, and can be seen now, is asked now, before a verify is spent:
lib/takepr.py and lib/openpr.py (the pull request, its issue, its accounts, who was there), close-stage.py refused_before
(the commits and the texts), and check-existing-work.sh without this pull request and its branch (other work on the issue).
"""

import importlib.util
import json
import os
import re
import sys
from contextlib import contextmanager, suppress

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "lib"))
import cloudsession  # noqa: E402
import openpr  # noqa: E402
import takepr  # noqa: E402  scripts/lib/takepr.py — what naming a pull request relaxes, and the issue it is for
from ghread import Stop, Unread, gh_json, git, in_window, issue_comments, run_cmd, session_login, ts  # noqa: E402
from takepr import Refused  # noqa: E402

CHECK_SCRIPT = os.path.join(HERE, "check-existing-work.sh")
PR_LIMIT = "1000"   # as rest-queue.py: 100 pull requests of each list are not enough for an older issue
REPO_RE = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")
NUMBER_RE = re.compile(r"#?([1-9][0-9]{0,8})")
URL_RE = re.compile(r"https?://github\.com/([^/\s]+/[^/\s]+)/(?:pull|issues)/([1-9][0-9]{0,8})(?:[/?#]\S*)?")
VALUED = ("--cwd", "--stop")   # the flags of /idd-all that take a value (rest-queue.py args has read them already)
ONE = "give only the number of the pull request, for example /idd-all --pr 34: the issue is read from it"
AGAIN = "then run the same command again"


def close_stage():
    """close-stage.py as a module: what it would stop on is asked with its own functions, not with a copy of them."""
    spec = importlib.util.spec_from_file_location("close_stage", os.path.join(HERE, "close-stage.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@contextmanager
def otherwise(then):
    """What a person can do about a Stop raised in the block; an Unread and a Refused go on as they are."""
    try:
        yield
    except (Unread, Refused):
        raise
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
    if branch == default or not cs.BRANCH_RE.match(branch) or not cs.ref_format_ok(cwd, branch):
        raise Refused(f"the name of its branch, {branch[:80]}, is not one that the scripts take", "go on with it by hand")
    tip = cs.default_tip(cwd, default)
    git(cwd, "fetch", "-q", "origin", f"+refs/heads/{branch}:refs/remotes/origin/{branch}")
    head = git(cwd, "rev-parse", f"refs/remotes/origin/{branch}^{{commit}}")
    if head != view["head"]["sha"]:
        raise Refused(f"{branch} moved while it was looked at ({view['head']['sha'][:7]}, now {head[:7]}): someone may be working on it",
                      f"wait until that work is done, {AGAIN}")
    commits = takepr.messages(cwd, f"{tip}..{head}")
    n = takepr.issue_of(view, commits)
    issue = gh_json(["api", f"repos/{repo}/issues/{n}"], f"issue #{n}")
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
    with otherwise("the close stage merges only commits of this account and of its cloud sessions: a person goes on with this one"):
        openpr.check_accounts(repo, number, [sha for sha, _ in commits], me, takepr.ACCOUNTS)
    why = cs.refused_before(cwd, repo, default, head, n, view["title"], text, merges=not cloudsession.is_cloud())
    if why:
        raise Refused(f"the close stage would not merge PR #{number}: {why}", "no commit is rewritten for that: a person decides, and merges it by hand")
    comments = issue_comments(repo, n)
    with otherwise(f"push a commit that repairs it, {AGAIN}"):
        openpr.check_ci(number, n, head, comments, places(cs, cwd))
    other_work(cwd, repo, n, number, branch)
    if run_cmd(["git", "-C", cwd, "rev-parse", "-q", "--verify", f"refs/heads/{branch}"])[0] == 0:
        ahead = git(cwd, "rev-list", "--count", f"refs/remotes/origin/{branch}..refs/heads/{branch}")
        if ahead != "0":
            raise Refused(f"the local branch {branch} has {ahead} commit(s) that the pull request does not have",
                          f"put them there (git push origin {branch}) or give the local branch another name, {AGAIN}")
    return {"status": "take", "pr": number, "issue": n, "branch": branch, "head": head, "draft": view["draft"],
            "conflict": None if view.get("mergeable") is None else not view["mergeable"], "notes": notes(view, n, me, comments)}


def notes(view, n, me, comments):
    opened, out = ts(view.get("created_at")), []
    for c in comments:
        if c.get("login") != me and c.get("type") != "Bot" and any(in_window(c.get(k), opened) for k in ("created_at", "updated_at")):
            out.append(f"{c.get('login') or 'an unknown account'} wrote on #{n} after the pull request was opened: read {c.get('html_url')} first")
    if not any(openpr.opening_line(c.get("body")).startswith("## Implementation Complete") for c in comments):
        out.append(f"#{n} has no Implementation Complete: after the merge /idd-close stops at the unchecked items of its Diagnosis")
    if cloudsession.is_cloud():
        out.append("a cloud session cannot read who edited the text of the pull request; the close stage of a local run does")
    return out


def answer(cwd, repo, args):
    """(what is printed, exit code)."""
    numbers, flags, words = read_call(args, repo)
    prs = [n for n in numbers if gh_json(["api", f"repos/{repo}/issues/{n}"], f"#{n}").get("pull_request")]
    if not prs:
        return {"status": "issue"}, 0
    if len(numbers) > 1 or words:
        raise Refused(f"#{prs[0]} is a pull request, and the call names more than that", ONE)
    for flag, why in (("--no-pr", "the work of a pull request is pushed to its branch"), ("--in-chain", "a chain has a branch of its own")):
        if flag in flags:
            raise Refused(f"#{prs[0]} is a pull request and {flag} was given: {why}", ONE)
    return look(close_stage(), cwd, repo, prs[0]), 0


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
