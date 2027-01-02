#!/usr/bin/env python3
"""deliver.py — every end of a /idd-all run on the PR path leaves a pull request with a receipt (#903).

One step for every stop, so that no skill block decides by itself whether a pull request is opened. What a receipt says,
and every class named here, is in scripts/lib/receipt.py (closed lists). References: references/run-receipt.md.

  stop --cwd C --repo O/R --issue N --reason CLASS --stage STEP --security yes|no|unverified --path PR|direct-commit
       [--branch B] [--rest-token K] [--code-repo O/R] [--person-approved SHA] [--workboard-item I --workboard-revision V]
        The run ends before Phase 5. Pushes the branch, and opens a draft pull request with the receipt, or gives the open
        one of this branch the newest receipt. Without a commit of its own the branch gets one empty commit: GitHub opens
        no pull request without one, and an empty one brings no file anywhere. --security as in keep-commits.sh: yes
        keeps everything back; any other value than the three does too. --stage: the step the run stopped at, from which
        the receipt tells what is not done. --person-approved: the tip the person was shown with the doubts about its
        commits, and agreed to publish; it counts as in publish-gate.sh, and never for a credential. --code-repo: the repository of origin, when the
        issue is in another one; the issue is then named in full.
  section --cwd C --repo O/R --issue N --branch B --default D --verify TEXT --review yes|no|unknown|setting [--mode M] [--merge yes|no]
        Phase 5: the text of the pull request on stdin, the same text with the receipt in it on stdout.
  update --cwd C --repo O/R --issue N --branch B [--closed yes|no] [--rest-token K]
        After the close stage: its result goes into the receipt as a class, never in its own words.
  ready --cwd C --repo O/R --issue N --branch B
        The draft of an earlier run passed verify and pr-check: takes the draft mark off, when a run put it there and no
        person did since (openpr.draft_of_a_run). A cloud session cannot.
  retry --cwd C --repo O/R --issue N [--rest-token K]
        Sends what `Delivery pending:` left here. For a rest issue also after its record, with the token of the run.
  branch --cwd C --repo O/R --issue N [--branch B]
        Prints the branch of this issue on origin that holds only a receipt, or nothing; with B, whether the local branch B
        is one. Fetches nothing.
  read [--body-file F]       the receipt in the text of a pull request (stdin without F), as JSON. Exit 1: none that can be read

The last line says what became of it: `→ Delivery: <url> …`, `Delivery withheld: <class> — …` (on purpose, nothing is
opened), `Delivery pending: …` (GitHub or the push did not take it: kept here, sent again by `retry` or the next stop), or
`→ Delivery: none — …` (there is nothing to deliver).

Before a commit is pushed that nobody verified, every commit passes the scan of lib/cloud-session.sh, in a local session
too; in a cloud session every push goes through keep-commits.sh and publish-gate.sh. The scan finds credentials and
private text. It does not find a vulnerability in the code: references/run-receipt.md says so to the user.

An answer of GitHub that was lost is not sent again blindly: the open pull request of the branch is looked for first.

Exit: 0 delivered · 3 withheld, or nothing to deliver · 4 the rest run is another session's: end this invocation ·
5 pending · 64 usage. `section` always exits 0 and prints at least the text it was given.
"""
import argparse
import importlib.util
import json
import os
import re
import sys
import tempfile
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "lib"))
import branchname  # noqa: E402
import cloudsession  # noqa: E402
import receipt as rc_  # noqa: E402
import openpr  # noqa: E402
import reststate  # noqa: E402
import runquestions  # noqa: E402
from ghread import GH, GIT, Stop, Unread, first_line, gh_json, iso, now, origin_mismatch, run_cmd, session_login  # noqa: E402

REPO = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")
SHA = re.compile(r"[0-9a-f]{40}")
BOARD = re.compile(r"[A-Za-z0-9_.:-]{1,80}")


class Usage(Exception):
    pass


class Withheld(Exception):
    """On purpose: nothing is opened. `word` is a class of receipt.WITHHELD or NOT_BEGUN."""

    def __init__(self, word, why=""):
        super().__init__(why)
        self.word = word


class Displaced(Exception):
    """The rest run of this folder belongs to another session."""


class Parser(argparse.ArgumentParser):
    def error(self, message):
        raise Usage(message)


def close_stage():
    """scripts/close-stage.py as a module: who may write in the folder of a rest issue is decided there, once."""
    spec = importlib.util.spec_from_file_location("close_stage", os.path.join(HERE, "close-stage.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def git(a, *args):
    """git's stdout in the clone of the run; Stop when it fails."""
    rc, out, err = run_cmd([GIT, "-C", a.cwd, *args])
    if rc != 0:
        raise Stop(f"git {args[0]} failed: {first_line(err) or 'exit ' + str(rc)}")
    return out


def sh(program, *args):
    """(exit code, stdout, stderr) of a line of bash with arguments."""
    return run_cmd(["bash", "-c", program, "_", *args])


def script(name, *args):
    return run_cmd(["bash", os.path.join(HERE, name), *args])


# ── what is known here ─────────────────────────────────────────────────────

def record(a):
    kind, rec = reststate.read(a.stage.state_path(a.cwd, a.issue))
    return rec if kind == "ok" and isinstance(rec, dict) and rec.get("repo") == a.repo else {}


def pending_path(a):
    return a.stage.safe_path(os.path.join(a.stage.state_dir(a.cwd), f"idd-all-delivery-{a.issue}.json"))


def forget_pending(a):
    if os.path.lexists(pending_path(a)):
        os.unlink(pending_path(a))


def keep_pending(a, why):
    """Leave what was to be delivered in the state folder of the clone. Exit 5 either way: the report says what happened."""
    try:
        path = pending_path(a)
        a.stage.make_state_dir(a.cwd)
        fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".delivery-")
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump({"repo": a.repo, "issue": a.issue, "code_repo": a.code_repo, "branch": a.branch, "reason": a.reason,
                       "stage": a.stage_at, "security": a.security, "path": a.path, "person_approved": a.person_approved, "workboard_item": a.workboard_item,
                       "workboard_revision": a.workboard_revision, "at": iso(now()), "why": why}, fh, ensure_ascii=False, indent=1)
        os.replace(tmp, path)
        kept = f"kept in {os.path.relpath(path, a.cwd)}; `deliver.py retry` sends it again"
    except (OSError, Stop) as exc:
        kept = f"and it could not be kept here ({exc})"
    print(f"Delivery pending: {a.reason} — {why}. No pull request says so yet; {kept}.")
    return 5


def own_branch(a):
    """The branch of the run: the one that was named, or the only one of the issue in this clone."""
    if a.branch:
        if not branchname.is_own(a.issue, a.branch):
            raise Usage(f"{a.branch} is not a branch of issue {a.issue}")
        names = [a.branch]
    else:
        names = git(a, "for-each-ref", "--format=%(refname:lstrip=2)", f"refs/heads/idd/{a.issue}", f"refs/heads/idd/{a.issue}-*").split()
    if len(names) > 1:
        raise Stop(f"issue {a.issue} has more than one branch here; name one with --branch")
    if not names or run_cmd([GIT, "-C", a.cwd, "show-ref", "--verify", "--quiet", "refs/heads/" + names[0]])[0] != 0:
        raise Withheld("not-started", "no branch was made")
    return names[0]


def facts(a, tip, base, verify):
    """What the receipt says besides the class: only values this program read."""
    changes = bool(git(a, "diff", "--name-only", f"{base}...{tip}", "--").strip())
    dirty = bool(git(a, "status", "--porcelain", "--", ":(top)", ":(top,exclude,glob)**/.claude/.idd/**").strip())
    return {"issue": {"repo": a.repo, "number": int(a.issue), "url": f"https://github.com/{a.repo}/issues/{a.issue}"},
            "code_repo": a.code_repo, "branch": a.branch, "commit": tip, "run_id": record(a).get("run_id"), "at": iso(now()),
            "changes": changes, "uncommitted": dirty, "verify": verify,
            "workboard": {"item": a.workboard_item, "revision": a.workboard_revision} if a.workboard_item else None}


def verify_state(a, tip):
    """The newest verify of the run about this commit: what close-stage.py gate says, in one word."""
    rc, out, _ = run_cmd(["python3", os.path.join(HERE, "close-stage.py"), "gate", "--cwd", a.cwd, "--repo", a.repo,
                          "--issue", a.issue, "--sha", tip, "--read-only", "yes"])
    try:
        said = json.loads(out)
    except ValueError:
        said = {}
    state = said.get("status") if isinstance(said, dict) else None
    return {"state": state if state in ("clean", "not_clean") else "not readable", "commit": tip if state in ("clean", "not_clean") else None}


def declined(a, tip):
    """Whether a person said no in the last run of this session: to this commit (cloud-push), or to the newest pull request
    text or push it asked about for this issue (pr-check). Silence is no answer, and a draft is opened after it."""
    try:
        data = runquestions.last(os.environ["CLAUDE_CODE_SESSION_ID"]) if os.environ.get("CLAUDE_CODE_SESSION_ID") else None
    except runquestions.Unreadable as exc:
        raise Stop(f"whether a person said no cannot be told: {exc}")
    said = [q for q in (data or {}).get("questions", []) if q["issue"] == int(a.issue) and q["state"] == "answered"
            and (q["site"] == "pr-check" or (q["site"] == "cloud-push" and q["subject"] == tip))]
    return bool(said) and said[-1]["consent"] == "no"


def questions(a):
    """The questions of the run about this issue, in the form for a pull request; '' when there is no list. The ones about
    one exact text or commit are not in it (run-questions.py): their answer would change the very text a person agreed to."""
    rc, out, _ = run_cmd(["python3", "-I", os.path.join(HERE, "run-questions.py"), "report", "--issue", a.issue, "--format", "pr"])
    if rc != 0 or not out.startswith("- "):
        return ""
    return out.strip("\n")


def not_in(body, asked):
    """`asked`, or '' when the text of the pull request lists these questions already, outside the receipt."""
    rest = rc_.SECTION_RE.sub("", body).splitlines()
    return "" if all(line in rest for line in asked.splitlines()) else asked


# ── what leaves ────────────────────────────────────────────────────────────

def writable(a):
    """Withheld without write access; Stop when it cannot be read. The default branch of the code repository."""
    view = gh_json(["api", f"repos/{a.code_repo}"], a.code_repo)
    if not isinstance(view, dict) or not isinstance(view.get("default_branch"), str):
        raise Stop(f"{a.code_repo} could not be read")
    may = view.get("permissions") or {}
    if not any(may.get(k) is True for k in ("admin", "maintain", "push")):
        raise Withheld("no-write-access")
    a.level = "light" if view.get("private") is True else "warn"
    return view["default_branch"]


def keep_back(a):
    """A security finding: nothing leaves, and the branch stays withheld until a clean verify or a person says otherwise."""
    if cloudsession.is_cloud():
        rc, out, _ = script("keep-commits.sh", "--cwd", a.cwd, "--issue", a.issue, "--branch", a.branch or "", "--security", "yes")
        print(out.strip())
    try:
        a.branch = branch = own_branch(a)
        git(a, "config", "--local", f"branch.{branch}.iddwithheld", git(a, "rev-parse", f"refs/heads/{branch}").strip())
    except Withheld:
        pass   # no branch: nothing to withhold
    except Stop as exc:
        print(f"⚠ the branch could not be marked as withheld ({exc}): do not push it")


def remote_tip(a):
    """The commit origin has the branch at, '' when it has none; asked of origin, since a tracking ref can be old."""
    ref = f"refs/heads/{a.branch}"
    return next((line.split("\t")[0] for line in git(a, "ls-remote", "origin", ref).splitlines() if line.endswith("\t" + ref)), "")


def checked(a, tip, base, default):
    """Withheld when a commit that is not on origin yet must not leave; Stop when that cannot be told. What origin has,
    in this branch or in the default one, is public already and is not read again."""
    there = remote_tip(a)
    if there and run_cmd([GIT, "-C", a.cwd, "merge-base", "--is-ancestor", there, tip])[0] == 0:
        base = there
    lib = os.path.join(HERE, "lib", "cloud-session.sh")
    rc, out, err = sh('. "$1" && idd_cloud_commit_doubts "$2" "$3" "$4" "$5"', lib, a.cwd, base, tip, f"refs/remotes/origin/{default}")
    doubts = [line for line in out.splitlines() if line.startswith("doubt: ")]
    if rc == 0:
        return
    for line in doubts[:20]:
        print(line, file=sys.stderr)   # for the person in the session: never into the pull request
    if rc != 1:
        raise Stop("the commits could not be checked before the push")
    if any(line.startswith("doubt: secret: ") for line in doubts):
        raise Withheld("security", "a credential is in the commits (the lines are above): it is never published, whoever agrees; take it out of them")
    if a.person_approved == tip and sh('. "$1" && idd_cloud_released "$2" "$3"', lib, tip, a.cwd)[0] == 0:
        return
    raise Withheld("privacy", f"{len(doubts)} thing(s) in the commits that a person must see (the lines are above); show them (--site cloud-push "
                              f"--subject {tip}), and after they agree run the same stop again with --person-approved {tip}")


def named(a):
    """The issue, in full when the code is in another repository."""
    return f"#{a.issue}" if a.repo == a.code_repo else f"{a.repo}#{a.issue}"


def empty_commit(a, tip):
    """One commit without a change, so that GitHub takes a pull request. Made without the working tree, the index and the
    hooks of the clone. The new tip."""
    message = f"chore: hand over a run that stopped ({named(a)})\n\nRefs {named(a)}\n\n{rc_.TRAILER}"
    new = git(a, "commit-tree", f"{tip}^{{tree}}", "-p", tip, "-m", message).strip()
    git(a, "update-ref", "-m", "idd: receipt", f"refs/heads/{a.branch}", new, tip)
    return new


def push(a, tip):
    """Publish the branch at `tip`, which has passed `checked` (a cloud push passes publish-gate.sh). Nothing is ever forced."""
    if cloudsession.is_cloud():
        rc, out, err = script("keep-commits.sh", "--cwd", a.cwd, "--issue", a.issue, "--branch", a.branch, "--security", a.security, "--repo", a.code_repo,
                              *(["--person-approved", a.person_approved] if a.person_approved else []))
        if rc != 0:
            print(out.strip())
            if rc == 3:
                hold = sh('. "$1" && idd_cloud_hold_kind', os.path.join(HERE, "lib", "cloud-session.sh"))[1].strip()
                raise Withheld(hold if hold in rc_.WITHHELD else "privacy")
            raise Stop("the branch could not be pushed")
        return
    if a.rest_token:
        return   # close-stage.py push does it, with the pull request, under the lock of the rest run
    rc, _, err = run_cmd([GIT, "-C", a.cwd, "push", "--no-follow-tags", "--recurse-submodules=no", "origin", f"{tip}:refs/heads/{a.branch}"])
    if rc != 0:
        raise Stop(f"git push failed: {first_line(err) or 'exit ' + str(rc)}")


def rows_of(a, state):
    """The pull requests from the branch (not a fork's), newest first."""
    head = urllib.parse.quote(f"{a.code_repo.split('/')[0]}:{a.branch}", safe="")
    rows = gh_json(["api", f"repos/{a.code_repo}/pulls?state={state}&head={head}&per_page=100"], "the pull requests of the branch")
    if not isinstance(rows, list):
        raise Stop("the pull requests of the branch could not be read")
    return [p for p in rows if p["head"]["ref"] == a.branch and (p["head"].get("repo") or {}).get("id") == p["base"]["repo"]["id"]]


def find(a, state="open"):
    """The newest pull request of this account from the branch, or None."""
    rows, me = rows_of(a, state), session_login()
    for p in rows:
        if (p.get("user") or {}).get("login") == me:
            return p
    if rows and state == "open":
        raise Withheld("other-account")
    return None


def to_draft(a, pr):
    """Make an open pull request a draft, because what it gets now is not finished. (whether it is one, the id of the event).
    GitHub takes that over GraphQL only, which a cloud session has not: there the text alone holds it."""
    if cloudsession.is_cloud():
        return False, None
    if run_cmd([GH, "pr", "ready", str(pr["number"]), "--undo", "--repo", a.code_repo])[0] != 0:
        return False, None
    try:
        return True, openpr.draft_event(a.code_repo, pr["number"])
    except Stop:
        return True, None   # then no later run takes the mark off


SCRATCH = tempfile.TemporaryDirectory(prefix="idd-deliver-")   # removed when the process ends


def files(title, body):
    d = tempfile.mkdtemp(dir=SCRATCH.name)
    for name, text in (("title", title), ("body", body)):
        with open(os.path.join(d, name), "w", encoding="utf-8") as fh:
            fh.write(text)
    return os.path.join(d, "title"), os.path.join(d, "body")


def may_leave(a, default, title, body, public=""):
    """(whether this text passes every check of a pull request text, what said no). Asked as for a draft: neither a draft
    nor another text of an open pull request asks a code owner for a review. `public`: what the open pull request says
    already; only the other lines are scanned for private text and credentials, in every environment."""
    there = set(public.splitlines())
    _, fresh = files("", "".join(line + "\n" for line in [title, *body.splitlines()] if line not in there))
    rc = sh('. "$1" && idd_cloud_privacy_scan "$2"', os.path.join(HERE, "lib", "cloud-session.sh"), fresh)[0]
    if rc == 1:
        return False, "the text holds a credential or something private"
    if rc != 0:
        raise Stop("the text could not be scanned")
    t, b = files(title, body)
    rc, out, _ = run_cmd(["python3", os.path.join(HERE, "close-stage.py"), "pr-check", "--cwd", a.cwd, "--default", default,
                          "--title-file", t, "--body-file", b, "--draft", "yes"])
    if rc != 0:
        return False, "pr-check asks a person"
    rc, _, err = script("gh-egress.sh", "check", "--title", title, "--body-file", b, "--scrub-attested", a.level)
    if rc == 12:
        raise Stop(f"the text could not be checked: {first_line(err) or 'no reason given'}")
    return rc == 0, f"gh-egress.sh refused it (exit {rc})"


def send(a, default, title, body, there):
    """Open the pull request or change its text; the pull request as GitHub has it then. Stop when GitHub did not take it."""
    t, b = files(title, body)
    if a.rest_token:
        args = ["python3", os.path.join(HERE, "close-stage.py"), "push", "--cwd", a.cwd, "--repo", a.code_repo, "--issue", a.issue, "--branch",
                a.branch, "--rest-token", a.rest_token, "--base", default, "--pr-title-file", t, "--pr-body-file", b, "--draft", "yes", *(["--recorded", "yes"] if a.cmd == "retry" else [])]
    elif there:
        args = ["bash", os.path.join(HERE, "gh-egress.sh"), "pr-edit", str(there["number"]), "--repo", a.code_repo, "--body-file", b, "--scrub-attested", a.level]
    else:
        args = ["bash", os.path.join(HERE, "gh-egress.sh"), "pr-create", "--repo", a.code_repo, "--title", title, "--body-file", b, "--base",
                default, "--head", a.branch, "--draft", "--scrub-attested", a.level]
    err = ""
    for _ in range(1 if there else 2):
        rc, out, err = run_cmd(args)
        if rc == 0:
            return there or find(a) or {"html_url": next((w for w in out.split() if "/pull/" in w), ""), "draft": True}
        if rc == 4 and a.rest_token:
            raise Displaced(first_line(err))
        if not a.rest_token and rc >= 10:
            raise Withheld("privacy", f"gh-egress.sh refused the text (exit {rc})")
        if not there:   # the answer may have been lost, not the request: look before it is sent again
            found = find(a)
            if found:
                return found
    raise Stop(f"GitHub did not take the pull request: {first_line(err) or 'no reason given'}")


def titled(a):
    """The title of the issue for the pull request, and the one without words of anyone. Only the second when the code is in
    another repository: who reads that one may not be allowed to read the issue."""
    plain = f"Stopped run of issue {a.issue} (#{a.issue})" if a.repo == a.code_repo else f"Stopped run of issue {named(a)}"
    if a.repo != a.code_repo:
        return [plain]
    view = gh_json(["api", f"repos/{a.repo}/issues/{a.issue}"], "the issue")
    title = " ".join(str(view.get("title") or "").split()) if isinstance(view, dict) else ""
    return ([f"{title} (#{a.issue})"] if title else []) + [plain]


def on_origin(a, word):
    """What a withheld delivery has to add: a branch that is on origin is published, whatever is held back now. In a cloud
    session its commits go there when implement is done, before verify has judged them."""
    if word == "replaced" or a.cmd not in ("stop", "retry") or not a.branch:
        return ""
    try:
        there = remote_tip(a)
    except Stop:
        return " Whether the branch is on origin could not be read."
    if not there:
        return ""
    return (f" The branch {a.branch} is on origin already, at {there[:12]}: its commits up to there are published, and an open pull request of it shows them."
            + (" Look at them now: a credential in them has to be replaced, and deleting the branch does not take them back." if word == "security" else ""))


# ── the commands ───────────────────────────────────────────────────────────

def stop(a):
    if a.reason in rc_.NOT_BEGUN:
        raise Withheld(a.reason)
    rec = record(a)
    if "direct-commit" in (a.path, rec.get("path")):
        raise Withheld("direct-commit")
    if rec.get("in_chain") is True:
        raise Withheld("in-chain")
    if a.reason in rc_.WITHHELD and a.reason != "security":
        raise Withheld(a.reason)
    if a.reason not in rc_.STOPPED and a.reason != "security":
        raise Usage(f"--reason {a.reason} is not a class of a stopped run ({', '.join([*rc_.STOPPED, *rc_.WITHHELD, *rc_.NOT_BEGUN])})")
    if a.rest_token or reststate.root_of(a.cwd):
        why = a.stage.displaced_in(a.cwd, int(a.issue), a.rest_token)
        if why:
            raise Displaced(why)
    if a.reason == "security" or a.security not in ("no", "unverified"):
        if a.security == "yes" or a.reason == "security":
            keep_back(a)
            raise Withheld("security")
        raise Withheld("security", "--security must say yes, no or unverified: whether the commits may be public is not known")
    if sh('. "$1" && idd_no_branch_run "$2" "$3"', os.path.join(HERE, "lib", "no-branch-run.sh"), a.cwd, a.issue)[0] == 0:
        raise Withheld("meeting")
    a.branch = own_branch(a)
    if declined(a, git(a, "rev-parse", f"refs/heads/{a.branch}").strip()):
        raise Withheld("declined")
    cloud = cloudsession.is_cloud()
    if cloud:   # first of all: what is only in this container is lost with it (#416)
        push(a, None)
    default = writable(a)
    urls = git(a, "remote", "get-url", "--all", "origin").split("\n") + git(a, "remote", "get-url", "--push", "--all", "origin").split("\n")
    if not cloud and origin_mismatch(urls, a.code_repo):   # a cloud push is checked by publish-gate.sh
        raise Stop("origin is not the repository of the run")
    held = script("keep-commits.sh", "--check", "yes", "--cwd", a.cwd, "--issue", a.issue, "--branch", a.branch, "--repo", a.repo)
    if held[0] == 3:
        raise Withheld("security", "the branch is withheld since an earlier security finding or doubt")
    if held[0] != 0:
        raise Stop("whether the branch is withheld cannot be told")
    there = find(a)   # before the push: a push reaches every open pull request of the branch
    if not there:
        last = next(iter(rows_of(a, "all")), None)
        if last and last["state"] == "closed" and not last.get("merged_at"):
            raise Withheld("closed-by-person", f"{last['html_url']}; open it again there when the work is still wanted, then run `deliver.py stop` again")
    git(a, "fetch", "-q", "origin", f"+refs/heads/{default}:refs/remotes/origin/{default}")
    tip = git(a, "rev-parse", f"refs/heads/{a.branch}").strip()
    base = git(a, "merge-base", f"refs/remotes/origin/{default}", tip).strip()
    if tip == base:
        tip = empty_commit(a, tip)
        if cloud:
            push(a, tip)
    at = rc_.STEPS.index(a.stage_at) - rc_.STEPS.index("verify")
    ran = at > 0 or (at == 0 and a.reason != "verify-stopped")
    known = facts(a, tip, base, verify_state(a, tip) if ran else {"state": "not_run", "commit": None})
    draft, drafted = (there.get("draft") is True, None) if there else (True, "opened")
    if there and draft and openpr.draft_of_a_run(a.code_repo, there["number"], there.get("body")) == "":
        drafted = rc_.parse(there["body"])[0]["drafted"]
    old = rc_.halted(there.get("body") or "") if there else ""
    old = old or f"Refs {named(a)}\n"
    text = lambda more: rc_.put(old, rc_.section(rc_.receipt("stopped", a.reason, a.stage_at, draft, drafted, **known), more))
    public = f"{there['title']}\n{there.get('body') or ''}" if there else ""
    asked, said = not_in(old, questions(a)), ""
    for title, more in [(t, q) for q in dict.fromkeys((asked, "")) for t in ([there["title"]] if there else titled(a))]:
        ok, said = may_leave(a, default, title, text(more), public)
        if ok:
            break
    else:
        raise Withheld("privacy", said)
    if not cloud:
        checked(a, tip, base, default)
        if there and not draft and not a.rest_token:   # before unfinished work reaches it
            draft, drafted = to_draft(a, there)
            if not draft:
                try:
                    a.stage.check_open_pr_owners(a.cwd, a.code_repo, default, a.branch)
                except Unread:
                    raise
                except Stop as exc:
                    raise Withheld("show-first", str(exc))
        push(a, tip)
    pr = send(a, default, title, text(more), there)
    if there and not draft and a.rest_token:   # after the push, which takes only the pull request as the run found it
        draft, drafted = to_draft(a, there)
        if draft:
            _, b = files("", text(more))
            if script("gh-egress.sh", "pr-edit", str(there["number"]), "--repo", a.code_repo, "--body-file", b, "--scrub-attested", a.level)[0] != 0:
                print("⚠ the receipt does not say yet that the pull request is a draft now")
    draft = draft if there else pr.get("draft") is True
    forget_pending(a)
    print(f"→ Delivery: {pr['html_url']} ({'draft' if draft else 'not a draft: its text says that a person decides'}, {a.reason}{'' if known['changes'] else ', no file is changed'}; verify {known['verify']['state'].replace('_', ' ')})")
    if not there:
        print(f"Undo: gh pr close {pr['html_url'].rsplit('/', 1)[-1]} -R {a.code_repo}")
    return 0


def handed_class(a):
    """Which receipt an ordinary pull request of Phase 5 gets: the same words as its Verification line."""
    said, review = a.verify, a.review != "no"
    if said == "clean":
        if cloudsession.is_cloud():
            return "cloud-session"
        if review:
            return "repo-setting" if a.review == "setting" else "review"
        return "to-close-stage" if a.mode == "none" or a.merge == "yes" else "stop-mode"
    if a.mode != "none" and a.merge == "yes" and not review:
        return "to-close-stage"
    return "findings-left" if said == "not_clean" else "needs-decision" if said.startswith("clean, with") else "verify-unreadable"


def draft_now(a):
    """(whether the open pull request of the branch is a draft, how a run made it one): `ready` goes by it after the text is
    replaced. Not told when it cannot be read: then the draft mark stays."""
    try:
        pr = find(a)
        if not pr or pr.get("draft") is not True:
            return False, None
        ours = openpr.draft_of_a_run(a.code_repo, pr["number"], pr.get("body")) == ""
        return True, rc_.parse(pr["body"])[0]["drafted"] if ours else None
    except (Stop, Withheld, OSError, KeyError, TypeError) as exc:
        print(f"⚠ whether the pull request is a draft could not be read: {exc}", file=sys.stderr)
        return False, None


def section(a):
    """Phase 5 opens its pull request with or without a receipt: nothing here stops it."""
    body = sys.stdin.read()
    try:
        tip = git(a, "rev-parse", f"refs/heads/{a.branch}").strip()
        base = git(a, "merge-base", f"refs/remotes/origin/{a.default}", tip).strip()
        state = "clean" if a.verify.startswith("clean") else "not_clean" if a.verify == "not_clean" else "not readable"
        draft, drafted = draft_now(a)
        data = rc_.receipt("handed", handed_class(a), draft=draft, drafted=drafted, **facts(a, tip, base, {"state": state, "commit": tip if state != "not readable" else None}))
        data["at"] = git(a, "log", "-1", "--format=%cI", tip).strip()   # of the commit: a second look at the same state is the same text
        text = rc_.put(body, rc_.section(data, not_in(body, questions(a))))
        forget_pending(a)   # the ordinary pull request says more than what an earlier stop left here
    except (Stop, OSError, KeyError) as exc:
        print(f"⚠ the pull request has no receipt of this state: {exc}", file=sys.stderr)
        text = body
    sys.stdout.write(text)
    return 0


def update(a):
    kind, result = reststate.read(a.stage.result_path(a.cwd, a.issue))
    if kind == "none":
        print("→ Delivery: the close stage did not run; the receipt of Phase 5 stays")
        return 0
    if kind != "ok" or not isinstance(result, dict):
        raise Stop("the result of the close stage cannot be read")
    if a.rest_token or reststate.root_of(a.cwd):
        why = a.stage.displaced_in(a.cwd, int(a.issue), a.rest_token)
        if why:
            raise Displaced(why)
    a.reason = rc_.close_class(result, a.closed == "yes")
    pr = find(a, "all")
    if not pr or (isinstance(result.get("pr"), int) and pr["number"] != result["pr"]):
        raise Withheld("not-started", "no pull request of this run was found")
    old, _ = rc_.parse(pr.get("body"))
    if not old:
        raise Stop(f"{pr['html_url']} holds no receipt that can be read")
    writable(a)
    draft = {"draft": pr.get("draft") is True, "drafted": old.get("drafted")}
    old = {k: old.get(k) for k in ("issue", "code_repo", "branch", "commit", "run_id", "changes", "uncommitted", "verify", "workboard")}
    data = rc_.receipt("closed", a.reason, **draft, **dict(old, at=iso(now())))
    text = rc_.put(pr["body"], rc_.section(data, not_in(pr["body"], questions(a))))
    _, b = files("", text)
    rc, _, err = script("gh-egress.sh", "pr-edit", str(pr["number"]), "--repo", a.code_repo, "--body-file", b, "--scrub-attested", a.level)
    if rc != 0:
        raise Stop(f"the receipt of {pr['html_url']} keeps its earlier state (gh-egress.sh exited {rc})")
    print(f"→ Delivery: {pr['html_url']} (receipt: {a.reason})")
    return 0


def ready(a):
    pr = find(a)
    if not pr or not pr.get("draft"):
        print("→ the pull request is no draft" if pr else "→ there is no open pull request")
        return 0
    said = "GitHub takes the draft mark off over GraphQL only, which a cloud session cannot use"
    if not cloudsession.is_cloud():
        said = a.stage.mark_ready(a.code_repo, pr["html_url"], pr.get("body") or "")
        if not said:
            print(f"→ {pr['html_url']} is ready for review")
            return 0
    print(f"⚠ {pr['html_url']} stays a draft ({said}): press Ready for review there. Nothing is merged before that")
    return 5


def retry(a):
    kind, kept = reststate.read(pending_path(a))
    if kind == "none":
        print("→ Delivery: nothing is pending")
        return 0
    if kind != "ok" or not isinstance(kept, dict) or kept.get("repo") != a.repo or kept.get("issue") != a.issue:
        raise Stop("what is pending here cannot be read")
    for key in ("branch", "reason", "security", "path", "code_repo", "person_approved", "workboard_item", "workboard_revision"):
        setattr(a, key, kept.get(key))
    a.stage_at = kept.get("stage")
    if a.stage_at not in rc_.STEPS:
        raise Stop("what is pending here cannot be read")
    return stop(a)


def branch(a):
    """For the branch setup: a run goes on with the branch that only carried a receipt, whatever the issue's title is now."""
    view = gh_json(["api", f"repos/{a.code_repo}"], a.code_repo)
    base = f"refs/remotes/origin/{view['default_branch']}"
    ask = lambda args: run_cmd([GIT, "-C", a.cwd, *args])[:2]
    if a.branch:
        if branchname.is_own(a.issue, a.branch) and rc_.only_receipts(ask, base, f"refs/heads/{a.branch}"):
            print(a.branch)
        return 0
    names = [n[len("origin/"):] for n in git(a, "for-each-ref", "--format=%(refname:lstrip=2)", "refs/remotes/origin/idd").split()]
    found = [n for n in names if branchname.is_own(a.issue, n) and rc_.only_receipts(ask, base, f"refs/remotes/origin/{n}")]
    if len(found) == 1:   # more than one: nothing is picked, and the branch setup says what there is
        print(found[0])
    return 0


def read(a):
    try:
        text = open(a.body_file, encoding="utf-8").read() if a.body_file else sys.stdin.read()
    except (OSError, UnicodeDecodeError) as exc:
        raise Stop(f"the text cannot be read: {exc}")
    data, why = rc_.parse(text)
    print(json.dumps(data, ensure_ascii=False) if data else f"deliver: {why}", file=sys.stdout if data else sys.stderr)
    return 0 if data else 1


def main(argv):
    p = Parser(prog="deliver.py", allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", required=True, parser_class=Parser)
    need, yes_no = {"required": True}, {"choices": ("yes", "no")}
    for name, run, flags in (
            ("stop", stop, {"--branch": {"default": ""}, "--reason": need, "--stage": {**need, "choices": rc_.STEPS, "dest": "stage_at"}, "--security": need, "--person-approved": {}, "--path": {**need, "choices": ("PR", "direct-commit")},
                            "--workboard-item": {}, "--workboard-revision": {}}),
            ("section", section, {"--branch": need, "--default": need, "--verify": need, "--review": {"choices": ("yes", "no", "unknown", "setting"), "default": "unknown"},
                                  "--mode": {"default": "none"}, "--merge": {**yes_no, "default": "no"}}),
            ("update", update, {"--branch": need, "--closed": {**yes_no, "default": "no"}}),
            ("ready", ready, {"--branch": need}), ("retry", retry, {}), ("branch", branch, {"--branch": {"default": ""}}), ("read", read, {"--body-file": {}})):
        s = sub.add_parser(name, allow_abbrev=False)
        s.set_defaults(run_it=run)
        common = {} if name == "read" else {"--cwd": need, "--repo": need, "--issue": need, "--code-repo": {}, "--rest-token": {}}
        for flag, how in {**common, **flags}.items():
            s.add_argument(flag, **how)
    try:
        a = p.parse_args(argv)
        if a.cmd == "read":
            return read(a)
        a.code_repo = a.code_repo or a.repo
        for key, fits in (("repo", REPO), ("code_repo", REPO), ("issue", re.compile(r"[1-9][0-9]*"))):
            if not fits.fullmatch(getattr(a, key)):
                raise Usage(f"--{key.replace('_', '-')} is '{getattr(a, key)}'")
        board = [getattr(a, k, None) for k in ("workboard_item", "workboard_revision")]
        if any(board) and not (all(board) and all(BOARD.fullmatch(x) for x in board)):
            raise Usage("--workboard-item and --workboard-revision go together and are short plain names")
        if a.cmd in ("update", "ready") and not branchname.is_own(a.issue, a.branch):
            raise Usage(f"--branch is '{a.branch}', not a branch of issue {a.issue}")
        if not os.path.isdir(a.cwd):
            raise Usage(f"--cwd is not a folder: {a.cwd}")
        a.cwd, a.stage = os.path.realpath(a.cwd), close_stage()
        for key in ("reason", "security", "path", "stage_at", "person_approved", "workboard_item", "workboard_revision", "branch"):
            if not hasattr(a, key):
                setattr(a, key, None)
        return a.run_it(a)
    except Usage as exc:
        print(f"deliver: {exc}", file=sys.stderr)
        return 64
    except Displaced as exc:
        print(f"Delivery withheld: replaced — {exc}; end this invocation: no record, no stop, no report")
        return 4
    except Withheld as exc:
        more = f" ({exc})" if str(exc) else ""
        if exc.word in rc_.NOT_BEGUN:
            print(f"→ Delivery: none — {exc.word}: {rc_.NOT_BEGUN[exc.word]}{more}")
        else:
            print(f"Delivery withheld: {exc.word} — {rc_.WITHHELD[exc.word]}{more}. No pull request was opened or changed.{on_origin(a, exc.word)}")
        return 3
    except (Stop, OSError, KeyError, TypeError) as exc:
        why = f"{exc.__class__.__name__}: {exc}" if isinstance(exc, (KeyError, TypeError)) else str(exc)
        if a.cmd in ("stop", "retry") and a.reason:
            return keep_pending(a, why)
        print(f"Delivery pending: {why}" if a.cmd in ("update", "retry") else f"deliver: {why}", file=sys.stdout if a.cmd in ("update", "retry") else sys.stderr)
        return 5


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
