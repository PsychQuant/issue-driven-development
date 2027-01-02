#!/usr/bin/env python3
"""ic-stale.py — was there a fix round after the issue's newest Implementation Complete? (#817)

The checklist of `## Implementation Complete` is written once, by idd-implement Step 5. A fix round after a verify
adds commits and no step posts the list again; idd-close Step 0 reads the ticks of the newest one only. This is the
reading end of that gap: a hint, printed by idd-close after Step 0. It asks nothing, stops nothing and is no warning
of Step 1.6 — under an orchestrated close (/idd-all) the lines go into the output and the close goes on.

usage:
  ic-stale.py --repo OWNER/REPO --issue N --cwd DIR [--also COMMIT]

What counts as "after" — a closed list, nothing else is inferred:
  1. a verify report posted after it (a comment whose first visible line is `## Verify: #…` or `## Verify Report`,
     on the issue or on a pull request that a `## Verify (via PR #P)` comment of the issue points at) that
     scripts/verify-gate.py does not read as clean and whose verdict is FAIL, or is PASS with findings left to fix,
     or cannot be read at all. A report that the gate reads as PASS is not listed.
  2. a commit of a merged pull request that declares the issue (lib/issueprs.py), authored after it; a merge
     commit on the branch is not one.
  3. a commit of the local history (HEAD of --cwd, no merge commits) that cites the issue (`#N` or `OWNER/REPO#N`, the
     bounded pattern of lib/issuerefs.py, the one of the commit lookup of idd-close Step 1.6, #348), authored after
     it — except the commit a pull request of the issue was merged as. A squash merge is made after the Implementation
     Complete and cites the issue in its subject: counting it would raise the hint on every issue that went through a
     pull request.
The Implementation Complete is the comment `spec-change.py ic` names (the newest one by an OWNER, MEMBER or
COLLABORATOR); the rule is not written a second time here. Reports count only from those three associations too.
Times: a comment's `created_at`, a commit's author date (a rebase keeps it; a commit date would make every rebased
commit look new).

stdout — the first line is one of these four, exit 0:
  checklist staleness: #N has no Implementation Complete — not checked
  checklist staleness: nothing after the newest Implementation Complete of #N (<time>): …
  note: the checklist of #N may be out of date — after its newest Implementation Complete (<time>) there are:
      followed by one `  - …` line for each report and each commit
  note: checklist staleness of #N could not be checked (<reason>)
A line `  - (…)` in brackets says what could not be read (the pull requests, the local history), or was not read:
the pull requests the issue points to after the first MAX_POINTERS.

Exit 2: a usage error, with nothing on stdout. Test override: IDD_GH_BIN (lib/gh_rest.py).
"""
import datetime
import json
import os
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import gh_rest   # noqa: E402
import issueprs  # noqa: E402
import issuerefs  # noqa: E402  (#348: the bounded pattern of a commit lookup)
from verifyhistory import POINTER_RE, REPORT_RE, opening   # noqa: E402

TRUSTED = {"OWNER", "MEMBER", "COLLABORATOR"}
MAX_POINTERS = 5


class Unread(Exception):
    pass


def when(text):
    """An aware datetime of an ISO 8601 time, or None."""
    try:
        t = datetime.datetime.fromisoformat((text or "").strip().replace("Z", "+00:00"))
    except ValueError:
        return None
    return t if t.tzinfo else None


def comments_of(repo, n):
    """The comments of issue (or pull request) n, with GitHub's rendering."""
    host, name = gh_rest.split_repo(repo)
    args = ["api", f"repos/{name}/issues/{int(n)}/comments?per_page=100", "-H",
            "Accept: application/vnd.github.full+json", "--paginate"] + (["--hostname", host] if host else [])
    try:
        r = gh_rest.run_gh(args)
    except gh_rest.GhError as exc:
        raise Unread(f"the comments of #{n} could not be read") from exc
    if r.returncode != 0:
        raise Unread(f"the comments of #{n} could not be read")
    items, dec, text, i = [], json.JSONDecoder(), (r.stdout or "").strip(), 0
    try:
        while i < len(text):
            page, i = dec.raw_decode(text, i)
            if not isinstance(page, list) or not all(isinstance(c, dict) for c in page):
                raise ValueError
            items.extend(page)
            while i < len(text) and text[i].isspace():
                i += 1
    except ValueError as exc:
        raise Unread(f"the comments of #{n} are not the JSON expected") from exc
    return items


def newest_ic(comments, scratch):
    """The comment `spec-change.py ic` names, or None."""
    path = os.path.join(scratch, "comments.json")
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(comments, fh)
    try:
        p = subprocess.run([sys.executable, os.path.join(HERE, "spec-change.py"), "ic", "--comments", path],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=120)
    except (OSError, subprocess.SubprocessError) as exc:
        raise Unread("the Implementation Complete could not be looked up") from exc
    if p.returncode != 0:
        raise Unread("the Implementation Complete could not be looked up")
    body = p.stdout.decode("utf-8", "replace")
    if not body.strip():
        return None
    chosen = None
    for c in comments:
        if c.get("author_association") in TRUSTED and isinstance(c.get("body"), str) and c["body"] + "\n" == body:
            chosen = c
    if chosen is None:
        raise Unread("the Implementation Complete could not be told apart from the other comments")
    return chosen


def gate(comment, scratch):
    """(status, verdict) of scripts/verify-gate.py for one report."""
    path = os.path.join(scratch, "report.html")
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(comment.get("body_html") if isinstance(comment.get("body_html"), str) else "")
    try:
        p = subprocess.run([sys.executable, os.path.join(HERE, "verify-gate.py"), "--html-file", path],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=120)
        data = json.loads(p.stdout.decode("utf-8", "replace").strip().splitlines()[-1])
    except (OSError, subprocess.SubprocessError, ValueError, IndexError):
        return "unparseable", None
    return data.get("status"), data.get("verdict")


def reports_after(repo, n, comments, at, scratch):
    """The lines for the verify reports posted after `at` that did not pass, and what could not be read."""
    pools, unread = [comments], []
    pointed = []
    for c in comments:
        m = POINTER_RE.match(opening(c.get("body") if isinstance(c.get("body"), str) else ""))
        if m and c.get("author_association") in TRUSTED and m.group(1) not in pointed and m.group(1) != str(n):
            pointed.append(m.group(1))
    for pr in pointed[:MAX_POINTERS]:
        try:
            pools.append(comments_of(repo, pr))
        except Unread:
            unread.append(f"the verify reports on pull request #{pr} could not be read")
    if len(pointed) > MAX_POINTERS:   # said, never taken as "no report there" (review of PR #860)
        rest = ", ".join(f"#{pr}" for pr in pointed[MAX_POINTERS:])
        unread.append(f"the verify reports on pull request{'s' if len(pointed) - MAX_POINTERS > 1 else ''} {rest} "
                      f"were not read: the helper reads the first {MAX_POINTERS} pull requests the issue points to")
    lines, seen = [], set()
    for pool in pools:
        for c in pool:
            body = c.get("body") if isinstance(c.get("body"), str) else ""
            posted = when(c.get("created_at"))
            if c.get("id") in seen or c.get("author_association") not in TRUSTED or not REPORT_RE.match(opening(body)):
                continue
            seen.add(c.get("id"))
            if posted is None or posted <= at:
                continue
            status, verdict = gate(c, scratch)
            if status == "clean" or (status == "unparseable" and verdict == "PASS"):
                continue
            what = ("that did not pass (FAIL)" if verdict == "FAIL"
                    else "that passed with findings left to fix" if status == "not_clean"
                    else "whose verdict could not be read")
            lines.append(f"verify report {what}: {issueprs.shown(c.get('html_url'), 300)} ({c.get('created_at')})")
    return lines, unread


def commits_after(cwd, repo, n, at, also=None):
    """The lines for the commits authored after `at`, and what could not be read."""
    lines, unread, merged_as, listed = [], [], set(), set()
    caveat = ""
    try:
        got = issueprs.lookup(cwd, repo, n, "merged")
        if got["prs"] is None:
            if got["kind"] == "not-github":
                caveat = " (may be the commit a pull request was merged as: origin is not on github.com and its pull requests were not read)"
        else:
            if not got["complete"]:
                unread.append("the list of merged pull requests was not read whole")
            for pr in sorted(got["prs"], key=lambda p: p["number"]):
                if pr["merge_sha"]:
                    merged_as.add(pr["merge_sha"])
                if not pr["declared"]:
                    continue
                for sha, date, subject in issueprs.commits(got["repo"], pr["number"]):
                    listed.add(sha)
                    made = when(date)
                    if made is not None and made > at:
                        listed.add((date, subject))
                        lines.append((made, f"commit {sha[:7]} of PR #{pr['number']} ({date}): {subject}"))
    except (issueprs.Unread, gh_rest.UsageError, gh_rest.GhError, OSError):
        unread.append("the issue's pull requests could not be read")
        caveat = " (may be the commit a pull request was merged as: the pull requests could not be read)"
    try:
        gh_rest.split_repo(repo)
        # the bounded rule of lib/issuerefs.py (#348): #31 does not find #310, other/repo#31 is another issue, and the
        # repository of this issue in front is this issue (#993)
        p = subprocess.run(["git", "-C", cwd, "log", "--no-merges", "-E",
                            "--grep=" + issuerefs.git_ere(int(n), repo=issueprs.name_of(repo)),
                            "--format=%H%x09%aI%x09%s", "HEAD"] + ([also] if also else []) + ["--"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=120)
        if p.returncode != 0:
            raise OSError
        for row in p.stdout.decode("utf-8", "replace").splitlines():
            sha, _, rest = row.partition("\t")
            date, _, subject = rest.partition("\t")
            subject, made = issueprs.shown(subject), when(date)
            if made is None or made <= at or sha in merged_as or sha in listed or (date, subject) in listed:
                continue
            if any(prior[0] == made and prior[1].endswith(f": {subject}") for prior in lines):
                continue      # the same commit after a rebase merge: a new id, the same author time and subject
            lines.append((made, f"commit {sha[:7]} ({date}): {subject}{caveat}"))
    except (OSError, subprocess.SubprocessError, gh_rest.UsageError):
        unread.append("the local history could not be read")
    lines.sort(key=lambda pair: pair[0])
    return [text for _, text in lines], unread


def run(repo, n, cwd, also=None):
    with tempfile.TemporaryDirectory(prefix="idd-ic-stale-") as scratch:
        try:
            comments = comments_of(repo, n)
            ic = newest_ic(comments, scratch)
        except Unread as exc:
            return [f"note: checklist staleness of #{n} could not be checked ({exc})"]
        if ic is None:
            return [f"checklist staleness: #{n} has no Implementation Complete — not checked"]
        at = when(ic.get("created_at"))
        if at is None:
            return [f"note: checklist staleness of #{n} could not be checked (the Implementation Complete has no time)"]
        reports, unread = reports_after(repo, n, comments, at, scratch)
        commits, more = commits_after(cwd, repo, n, at, also)
    unread += more
    stamp = ic.get("created_at")
    extra = [f"  - ({text})" for text in unread]
    if not reports and not commits:
        return [f"checklist staleness: nothing after the newest Implementation Complete of #{n} ({stamp}): "
                "no verify report that did not pass, no commit"] + extra
    return ([f"note: the checklist of #{n} may be out of date — after its newest Implementation Complete ({stamp}) there are:"]
            + [f"  - {text}" for text in reports + commits] + extra
            + ["  Step 0 read the ticks of that comment only; its items were written before the lines above."])


def main(argv):
    opts, i = {}, 0
    needed = {"--repo", "--issue", "--cwd"}
    allowed = needed | {"--also"}   # --also: a commit whose history is read beside HEAD's, the tip origin has (#779)
    while i < len(argv):
        if argv[i] not in allowed or argv[i] in opts or i + 1 >= len(argv) or argv[i + 1] == "":
            break
        opts[argv[i]] = argv[i + 1]
        i += 2
    ok = i == len(argv) and set(opts) - {"--also"} == needed and re.fullmatch(r"[0-9a-f]{40,64}", opts.get("--also", "0" * 40)) and re.fullmatch(r"[1-9][0-9]{0,8}", opts["--issue"]) \
        and os.path.isdir(opts["--cwd"])
    if ok:
        try:
            gh_rest.split_repo(opts["--repo"])
        except gh_rest.UsageError:
            ok = False
    if not ok:
        print("ic-stale: usage: ic-stale.py --repo OWNER/REPO --issue N --cwd DIR [--also COMMIT]", file=sys.stderr)
        return 2
    print("\n".join(run(opts["--repo"], opts["--issue"], opts["--cwd"], opts.get("--also"))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
