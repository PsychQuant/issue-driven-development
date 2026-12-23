#!/usr/bin/env python3
"""no-repo-change.py — was this issue done without any change in the repository? (#866)

Some issues are finished and leave no commit: cleaning up the worktrees of one machine, a setting on a server.
idd-close then found no commit and no pull request, recorded the finished work as `abandoned` (Step 4.5) and offered to
publish (Step 6.5). "No commit was found" is not "nothing was changed", so the issue has to say it, in one fixed line of
its Implementation Complete:

    **Repository change**: none

usage:
  no-repo-change.py --repo R --issue N --cwd DIR      R: the repository the issue lives in

It is believed only when all of these hold (a closed list):
  1. the newest Implementation Complete (the comment `spec-change.py ic` names, as ic-stale.py reads it) has exactly one
     line that reads so, outside a code fence;
  2. that comment has a checklist, and every item of it, bulleted or numbered, is ticked `[x]`: `[ ]`, `[~]` and
     `[-]` are not done;
  3. no open or merged pull request declares the issue, in R and, when `origin` of DIR is another repository on
     github.com, in that one (lib/issueprs.py), and those lists were read whole;
  4. no commit of any ref of the clone at DIR, nor of origin's default branch as fetched now, cites the issue
     (`#N` with the guards of lib/issuerefs.py, or `R#N`), and the clone is not shallow.

stdout — one line `repository change: <word> — <reason>`, the word one of these four:
  none          all four hold. Exit 0.
  not-declared  there is no such line, or no Implementation Complete. Exit 1.
  refuted       the line is there and 2, 3 or 4 speaks against it. Exit 1.
  unread        something of 1, 3 or 4 could not be read. Exit 1.
Exit 2: a usage error, with nothing on stdout. A caller goes on as before for every exit but 0.
"""
import importlib.util
import os
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import gh_rest    # noqa: E402
import issueprs   # noqa: E402
import issuerefs  # noqa: E402

LINE = re.compile(r"^\s*\*\*Repository change\*\*:\s*(.*?)\s*$")
BOX = re.compile(r"^\s*(?:>\s*)*(?:[-*+]|[0-9]{1,9}[.)])\s+\[(.)\](?:\s|$)")   # bulleted or numbered, in a quote too


def script(name):
    spec = importlib.util.spec_from_file_location("idd_" + name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def git(cwd, *args):
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0")
    try:
        p = subprocess.run(["git", "-C", cwd, *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=120, env=env)
    except (OSError, subprocess.SubprocessError):
        return None
    return p.stdout.decode("utf-8", "replace") if p.returncode == 0 else None


def declared(repo, n):
    """(word, reason) for conditions 1 and 2; None when both hold."""
    stale = script("ic-stale")
    with tempfile.TemporaryDirectory(prefix="idd-no-repo-change-") as scratch:
        try:
            ic = stale.newest_ic(stale.comments_of(repo, n), scratch)
        except stale.Unread as exc:
            return "unread", str(exc)
    if ic is None:
        return "not-declared", f"#{n} has no Implementation Complete"
    lines = [line.rstrip("\r") for line in issuerefs._outside_fences(ic["body"])]
    values = [m.group(1) for m in map(LINE.match, lines) if m]
    if values != ["none"]:
        return "not-declared", ("its Implementation Complete has no line `**Repository change**: none`" if not values
                                else "its Implementation Complete does not have exactly one line `**Repository change**: none`")
    boxes = [m.group(1) for m in map(BOX.match, lines) if m]
    if not boxes:
        return "refuted", "its Implementation Complete has no checklist"
    if any(b not in "xX" for b in boxes):
        return "refuted", "an item of the checklist in its Implementation Complete is not ticked"
    return None


def pull_requests(cwd, repo, n):
    """(word, reason) for condition 3; None when it holds."""
    try:
        home = issueprs.name_of(repo)
        kind, where = issueprs.place(cwd, repo)
        if kind not in ("same", "other"):
            return "unread", "origin of this clone is not a repository on github.com that could be asked for pull requests"
        since = issueprs.issue_created(repo, n)
        for place, rx in [(repo, issueprs.reference(n))] + ([(where, issueprs.reference(n, home))] if kind == "other" else []):
            for state in ("open", "merged"):
                complete, prs = issueprs.find(place, state, rx, since)
                hit = next((p for p in prs if p["declared"]), None)
                if hit:
                    return "refuted", f"the {state} pull request {issueprs.name_of(place)}#{hit['number']} declares it"
                if not complete:
                    return "unread", f"the {state} pull requests of {issueprs.name_of(place)} were not read whole"
    except (issueprs.Unread, gh_rest.UsageError, gh_rest.GhError, OSError) as exc:
        return "unread", f"the pull requests could not be read: {issueprs.shown(exc, 160)}"
    return None


def commits(cwd, repo, n):
    """(word, reason) for condition 4; None when it holds."""
    if (git(cwd, "rev-parse", "--is-shallow-repository") or "").strip() != "false":
        return "unread", "this clone is shallow, or git could not say whether it is"
    try:
        p = subprocess.run([sys.executable, "-I", os.path.join(HERE, "origin-repo.py"), "default-branch", "--cwd", cwd],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=120)
        default = p.stdout.decode("utf-8", "replace").strip() if p.returncode == 0 else ""
    except (OSError, subprocess.SubprocessError):
        default = ""
    tip = ""
    if default and git(cwd, "fetch", "-q", "origin", "--", default) is not None:
        tip = (git(cwd, "rev-parse", "-q", "--verify", "FETCH_HEAD^{commit}") or "").strip()
    if not tip:
        return "unread", "the default branch of origin could not be read"
    own = "".join("\\" + c if c in issuerefs.ERE_SPECIAL else c for c in issueprs.name_of(repo))
    got = git(cwd, "log", "-1", "--format=%h", "-i", "-E", "--grep=" + issuerefs.git_ere(n),
              "--grep=(^|[^A-Za-z0-9_./-])%s#%d([^0-9]|$)" % (own, n), "--all", tip)
    if got is None:
        return "unread", "the history could not be searched"
    return ("refuted", f"commit {got.strip()} cites it") if got.strip() else None


def main(argv):
    allowed, opts, i = {"--repo", "--issue", "--cwd"}, {}, 0
    while i < len(argv):
        if argv[i] not in allowed or argv[i] in opts or i + 1 >= len(argv) or argv[i + 1] == "":
            break
        opts[argv[i]] = argv[i + 1]
        i += 2
    ok = i == len(argv) and set(opts) == allowed and re.fullmatch(r"[1-9][0-9]{0,8}", opts["--issue"]) and os.path.isdir(opts["--cwd"])
    if ok:
        try:
            gh_rest.split_repo(opts["--repo"])
        except gh_rest.UsageError:
            ok = False
    if not ok:
        print("no-repo-change: usage: no-repo-change.py --repo OWNER/REPO --issue N --cwd DIR", file=sys.stderr)
        return 2
    repo, n, cwd = opts["--repo"], int(opts["--issue"]), opts["--cwd"]
    word, reason = (declared(repo, n) or pull_requests(cwd, repo, n) or commits(cwd, repo, n)
                    or ("none", f"#{n} says so, its checklist is done, and no commit or pull request cites it"))
    print(f"repository change: {word} — {reason}")
    return 0 if word == "none" else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
