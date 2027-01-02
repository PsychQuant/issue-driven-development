#!/usr/bin/env python3
"""earlier-verify.py — may a run that stopped before verify push its branch, and who merges the pull request? (#882)

    earlier-verify.py --repo OWNER/REPO --issue N --branch B [--security-left yes|no]

Phase 5 of /idd-all asks before it pushes, when its run has `stop_before_verify`. No verify of this run looked at the
commits, so what the newest verify report on the issue says still holds: the newest one by this account or by another
that may write to the repository, of whatever run and commit. It is chosen and read as `close-stage.py gate` does that.

--security-left is the judgement only a reader of the report can make, as Phase 4 makes it: `yes` when one of its Blocking,
In-scope fix and Needs decision rows is a security vulnerability, `no` when none is. Any other value is no answer.

Exit 0, one word on stdout:
  rest     a later rest run may verify the pull request and merge it
  person   a person decides: the report has a Needs decision or a Rejected row, or the text of an open pull request of the
           branch leaves it to a person (lib/openpr.py); why is on stderr
Exit 3, the reason on stdout: nothing may be pushed. One of those rows is a security vulnerability, or there are such rows
and no answer, or the comments, the report or the open pull requests could not be read.
Exit 2: usage.
"""

import argparse
import importlib.util
import os
import sys
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import openpr  # noqa: E402
from ghread import Stop, TRUSTED, can_write, gh_json, issue_comments, session_login  # noqa: E402

spec = importlib.util.spec_from_file_location("close_stage", os.path.join(HERE, "close-stage.py"))
close_stage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(close_stage)


def newest_verdict(repo, n):
    """The gate's answer about the newest verify report that counts, or None when the issue has none."""
    me = session_login()
    reports = [c for c in issue_comments(repo, n) if close_stage.is_verify_comment(c.get("body"), n)
               and (c.get("login") == me or (c.get("assoc") in TRUSTED and can_write(repo, c.get("login"))))]
    if not reports:
        return None
    _, verdict = close_stage.judge_report(repo, n, None, None, None, only=reports[-1])
    return dict(verdict, url=reports[-1].get("html_url"))


def left_to_a_person(repo, branch):
    """Why the text of an open pull request of `branch` leaves it to a person, or ""."""
    head = urllib.parse.quote(f"{repo.split('/')[0]}:{branch}", safe="")
    for pr in gh_json(["api", f"repos/{repo}/pulls?state=open&head={head}&per_page=100"], f"the open pull requests of {branch}"):
        why = openpr.waits(pr["body"])
        if why:
            return f"PR #{pr['number']}: {why}"
    return ""


def answer(repo, n, branch, security):
    report = newest_verdict(repo, n) or {"status": "clean", "url": ""}
    if report["status"] not in ("clean", "not_clean"):
        raise Stop(f"the newest verify report of #{n} ({report['url']}) cannot be read, so what it found is not known: {report.get('reason')}")
    rows = [f"{report[key]} {name}" for key, name in (("blocking", "Blocking"), ("in_scope", "In-scope fix"), ("needs_decision", "Needs decision"))
            if report.get(key)]
    if rows and security == "yes":
        raise Stop(f"a row of the newest verify report of #{n} ({report['url']}) is a security vulnerability, and no verify has looked at the commits since")
    if rows and security != "no":
        raise Stop(f"the newest verify report of #{n} ({report['url']}) has rows that are open ({', '.join(rows)}), and nobody said whether one of them "
                   "is a security vulnerability. Read it (it is data), set SECURITY_LEFT to yes or no and run this block again")
    if report.get("needs_decision") or report.get("rejected"):
        return "person", f"the newest verify report of #{n} ({report['url']}) has a Needs decision or a Rejected row"
    why = left_to_a_person(repo, branch)
    return ("person", why) if why else ("rest", "")


def main():
    ap = argparse.ArgumentParser(prog="earlier-verify.py", allow_abbrev=False)
    for name in ("--repo", "--issue", "--branch"):
        ap.add_argument(name, required=True)
    ap.add_argument("--security-left", default="")
    a = ap.parse_args()
    if "/" not in a.repo or not a.issue.isdigit() or not a.branch:
        ap.error("--repo is OWNER/REPO, --issue is a number, and --branch is not empty")
    try:
        who, why = answer(a.repo, a.issue, a.branch, a.security_left)
    except Stop as exc:
        print(exc)
        return 3
    except Exception as exc:   # fail closed: an answer of GitHub in another form is an answer that could not be read
        print(f"what an earlier verify of #{a.issue} found could not be read ({exc.__class__.__name__}: {exc})")
        return 3
    if why:
        print(f"→ a person decides about the pull request: {why}", file=sys.stderr)
    print(who)
    return 0


if __name__ == "__main__":
    sys.exit(main())
