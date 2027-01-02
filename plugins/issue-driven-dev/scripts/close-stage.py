#!/usr/bin/env python3
"""close-stage.py — /idd-all's close stage, in one process (#392).

Why a helper and not bash blocks in the skill: every check that guards a merge
or a push has to run in the SAME process as the merge or push. Bash blocks in a
skill run one tool call at a time, and a failed check that ends its own block
with `exit 0` does not stop the next block (#383 r2 #12; #392 verify r1 #9).
Shell variables do not survive between tool calls either, so the values the
checks depend on (the run's flags, the PR, the verified commit) are read from a
state file and from GitHub here, never from the model's memory.

Subcommands
  init  --cwd C --repo O/R --issue N --path PR|direct-commit --requested-path PR|direct-commit
        --interaction attended|unattended --branch B --default D --review yes|no --in-chain yes|no
        --stop none|early|exhaustive-blocking|exhaustive-all --merged-branch delete|keep
        --rest-root R|none --rest-token K|none --questions L|none|unavailable
        Step 0.7: record the run's flags in C/.claude/.idd/state/idd-all-run-N.json, with the stop mode
        (#595), an empty round record, and whether the run deletes its branch after the merge (#644).
        For an issue of a rest run, R is the directory the run was started in and K its token: C must be
        the directory of the issue at R, bound to it, and K the token of that run (exit 4 otherwise:
        another session has the run). C is looked at first: when it is the directory that a rest run made for
        N (compared as a folder, however it is spelt), init writes nothing there without the token of that
        run, with R none as well, and exits 4 before any usage error. On the PR path of a rest run B must be a
        branch of issue N, by the rule push goes by (64 otherwise, #935).
        L is the question list of the run (#918), as run-questions.py begin printed it; the record keeps its path and the
        id of its run. unavailable: the list could not be made, and then the run never merges by itself, as when L cannot
        be read here. none only with --in-chain yes.
        After the record it prints one line with what the repository says about merging (.claude/.idd/repo.json, #460).
        Every value is required: a value lost between tool calls is a usage
        error (64), never a silent "no" (#392 verify r2 #3).
  gate  --cwd C --repo O/R --issue N --sha SHA [--base SHA] [--run-id ID]
        Read the newest verify report this account posted on the issue since
        the run began, as GitHub renders it (body_html), and judge it with
        verify-gate.py --expect-sha [--expect-base]. The newest one must be a
        '## Verify: #N' report (a PR-mode report or pointer is not read here).
        Prints the gate JSON plus comment_id / verify_url / round.
        A report this run has not read yet is appended to the round record of the
        run state (#595); reading the same report again adds nothing.
        Exit 0 clean, 1 not clean, 2 unparseable (including: no such report,
        any error), 64 usage.
        gate and next take the run_id that init printed (--run-id, #618): when the record on disk is another run's,
        or gone, they answer `replaced` and read and write nothing.
  next  --cwd C --repo O/R --issue N [--run-id ID]
        After each verify round (#595): fix and verify again, or stop, and whether
        the stop merges — from the run state's stop mode and round record only
        (scripts/lib/stopmode.py). Prints one JSON line. Exit 0 decided, 3 could
        not decide (no run state, no round): the answer is then stop, no merge.
  run   --cwd C --repo O/R --issue N [--ci-timeout S] [--ci-grace S] [--retry yes] [--rest-token K]
        Phase 5c: every guardrail, then the squash merge (PR) or the push
        (direct-commit). For an issue of a rest run the token of that run is checked when the stage starts
        and again, holding the lock of the run, right before the merge or the push (#583); a run that was stopped is
        not merged and not pushed. A push this run already made is found, not made again, as a merge is (earlier_push). The
        CI guardrail runs the local CI gate
        (idd-ci-gate.sh) on the verified commit, unless the gate stored a pass for that commit and
        the command it would run now since this run began (#659); only in remote mode (exit 10)
        does it wait for the PR's remote checks: --ci-timeout, else ci.remote_wait_seconds as the gate reads it, else
        an hour (#811). When every remote check that did not pass is a job that GitHub never started (#888), and no earlier
        run of a check that has not passed, and no other job with the name of one that passed, failed on this commit, the remote checks say nothing about the commit: with a
        ci.command the local CI gate runs in their place (--mode local) and decides, and without one the stage stops and
        says how to run them again; nothing is recorded against the commit. A commit that failed the CI guardrail is
        checked again only with --retry yes, which a person asks for (#517).
        --accept-report ID --max-severity LOW|MEDIUM merges the round of that report because a person
        decided to (#641, accepted_gate): the newest Decision comment after it approves that report and commit with the
        line approval-line prints, its author is a person who may write or uses this account (check_decider), no
        unattended run is going on, and only the
        rules listed there are set aside. A line that ends in "without the cross-model seat" also sets aside the gap of
        that seat, when verify-round.py check left the record that its quota was used up for this report and commit and
        the report shows no other gap (#890, quotaseat.py); the result (merged_by_decision) and the squash message say which; the result says in `rerun` whether the stage can run again by itself (anytime: the checks had
        not ended or never started, or the gate could not run) or only when a person asks (person). Prints one JSON line and writes it to
        C/.claude/.idd/state/idd-all-result-N.json.
        The question list of the run is read at the start and again right before the merge or the push (#918,
        runquestions.merge_block): a question about what the issue means without an answer, or an answer the work does
        not follow yet, stops it, and so does a list that cannot be read or is another run's.
        A merge this run already made is found, not made again: when the result at C was
        written by the same run (its run_id) and says merged, or says a merge was started
        (merge_attempted true) and GitHub has the pull request merged at the verified
        commit, run answers merged; when that pull request cannot be read, or is merged
        without a merge commit yet, it stops and keeps the result, and so it does with a
        result that cannot be read. Each result is written in one step.
        Exit 0 merged/pushed, 3 stopped (reason in the JSON, including any
        error), 64 usage.
  approval-line --repo O/R --issue N --report ID [--without-cross-model yes --cwd C]
        Print the line with which a Decision comment approves the merge of that verify report (#641). With
        --without-cross-model yes the line also says that the merge goes without the cross-model seat (#890): only where
        the record of verify-round.py at C says so, and never in a cloud session or
        while an unattended run is going on there. Exit 0, 3 when
        the comment is no such report or the line may not be printed, 64 usage.
  push  --cwd C --repo O/R --issue N --branch B --rest-token K
        Phase 5 of an issue of a rest run (#478 r15): under the lock of the run, decide (the token, the
        hand-out and its binding), check origin, and push the branch, in one command. B is a branch of issue N
        (scripts/lib/branchname.py, 64 otherwise). Exit 0 pushed, 4 refused, 3 failed.
  place --cwd C --issue N [--rest-token K]
        Only checks (#478): exit 4, with the reason, where init, reset, gate and run would refuse for the
        token at C — C, or a folder above it, is the directory a rest run that has not ended made for N, and
        K is not that run's token (or none is given); 0 otherwise. It writes nothing. idd-all runs it before
        it writes the unattended marker of a run.
  gate and next take --rest-token K as well: for an issue of a rest run they write the round record and the
        fix answer only with the token of that run (without it gate is unparseable and next answers stop).
  reset --cwd C --issue N [--rest-token K] [--run-id R] [--finish yes] [--keep-stopped yes]
        Abort duty: remove this issue's run-state and result files and the gate's answer
        file (#603, #639, through invalidate_gate_answer; also when the other two are kept).
        (init does the same for the run it records.) With --finish yes it also clears the unattended marker
        (lib/unattended-state.sh; --run-id R: only the record of that run, else exit 4; 4 as well when another run made
        the state folder since the first look), under the same locks: the whole clean-up of an issue
        in one command, which rest mode uses, and Phase 6 of a run that names its issue (#620): with --keep-stopped yes the
        run and the result of a run that stopped without a merge stay (stopped_to_resume). In the directory of an issue that a rest
        run made, K must be the token of that run, and a token given where that run can
        no longer be found is refused too (exit 4 otherwise: nothing is removed). run likewise writes nothing for such an issue without that token. Every write for an issue of a
        rest run (init's record, run's removal and its result, reset's removals) is made holding the lock of that run,
        after the token was checked under it; only the result of a merge is written whatever the token is by then.
  handover --cwd C --issue N --to D
        After idd-implement (#488): the phases that follow run in D, the directory it says it worked in. D is C: nothing
        is changed. D is the standalone clone idd-clone.py made for N from the main folder that holds C: the run state
        moves there with its times, flags and run_id, its branch becomes the branch D is on, and the unattended marker
        moves too. Any other D, and the cases of handover_refused, exit 4 and change nothing. Prints one JSON line:
        cwd, branch, run_state (kept, moved, none) and left_on (the branch C is on, when D is not C). Exit 0, 3 a file
        could not be written, 4 refused, 64 usage.
  settle-merge --cwd C --repo O/R --issue N [--rest-token K] [--merged-branch delete|keep]
        What an earlier close stage left at C (#668): settle whether its merge happened, and merge nothing.
        init exits 3 while a result there may record a merge, or records one another session closes; settle-merge is
        what comes next, then init again. Prints one JSON line. Exit 0: none, not-merged (the result and its run
        are removed) or merged (closes says whether this session closes the issue); 3 unsettled, all is kept; 4 the
        token is refused at C; 64 usage.
  confirm-close --cwd C --repo O/R --issue N
        After /idd-close: the issue is CLOSED and a comment by this account
        that opens with the canonical '## Closing Summary' heading was posted
        after the merge or push recorded in the result file. Exit 0 confirmed,
        3 not confirmed, 64 usage.

  delete-branch --cwd C --repo O/R --issue N
        After the /idd-close attempt of a run whose result is `merged` (#644):
        read the pull request again and delete the run's branch on origin and in
        the clone, each only when its tip is the pull request's head commit.
        Both are kept when origin is not the repository; the remote one is kept
        when another open pull request uses it as its head or base, or a workflow
        of the default branch runs (or may run) when a branch is deleted; the local
        one is kept when git cannot read it, it is a symbolic ref, another worktree
        has it or a rebase of it is under way, or
        leaving it would overwrite a file git does not track.
        Prints one JSON line and adds it to the result file as `branch_cleanup`;
        the result's status is never changed. Exit 0 when the two branches were
        looked at (also when one was kept or a deletion failed) or the run keeps
        its branch, 3 when there is nothing to act on (reason in the JSON), 64 usage.

In a Claude Code cloud session (CLAUDE_CODE_REMOTE=true, #416) a run ends at verified: init records every run as with
--review; run, confirm-close, delete-branch and push do nothing and say so (exit 3), and settle-merge does when a result
is there that may record a merge. init, place, reset, gate, next, rest-review and pr-check work there over REST and git;
gate reads whether the report is hidden from the comment REST returns, not from GraphQL.

Fail closed throughout: anything that cannot be read or checked stops the
stage. Nothing here asks a person; a stop is reported, not negotiated.

Test seams (honoured only when IDD_CLOSE_STAGE_TEST=1): IDD_GH / IDD_GIT name
the gh and git executables; IDD_CI_GATE names the local CI gate; IDD_SLEEP=0
makes the wait loops not sleep; IDD_REST_LOCK_WAIT sets the wait for the lock of a
rest run, IDD_REST_SLEEP_BEFORE_RECHECK=s pauses before the check of its token
that comes right before the merge, and IDD_REST_SLEEP_LOCKED=s pauses init after it
checked the token under the lock and before it writes. These seams stay in the code that merges (#464, accepted): who
can set the environment of the session can run any command in it already, so they give nobody anything new.

Result fields a merge or push can carry besides the commit: `low_in_scope` (LOW
In-scope fix findings the merge did not wait for), `proposed_corrections`
(comments whose Proposed Corrections nobody answered), `local_ci` (pass or
remote; `ci` says when it ran in place of remote checks that never started), and
with local CI `remote_ci_failed` / `remote_ci_pending` (remote checks read once;
they are reported and do not stop the merge; a check that GitHub never started
says so, with the reason). `delete-branch`
adds `branch_cleanup`: the branch, the commit, the pull request, `remote` and
`local` (deleted, absent or kept, with a reason for kept), `now_on`,
`default_updated` and `restore` (the commands that bring back what was deleted;
the push names the recorded commit, never the local branch).
A second `delete-branch` call of the same run does not handle a side the first
call deleted: it stays `deleted`, and `restore` keeps its command.

Modules (scripts/lib/): ghread.py reads GitHub and git and fails closed;
intent.py decides whether the intent was confirmed and whether anyone else got
involved; workflows.py decides whether a push to the default branch publishes;
rendered.py reads GitHub's rendering of a comment, shared with verify-gate.py;
openpr.py holds the rules for a pull request that was open before the rest run (#940);
codeowners.py decides whether GitHub would ask an owner named in CODEOWNERS for a review (#982);
reposettings.py reads the settings of the repository from the default branch of origin (#460): init prints what they say,
and run merges and pushes nothing when they leave that to a person or cannot be used;
platforms.py says on which of the platforms the repository asks for the commit passed (#919): run merges and pushes nothing
while one is missing (`platforms_waiting` names them; rerun anytime, except for a commit no other machine can see).
"""

import contextlib
import fcntl
import json
import math
import os
import re
import secrets
import stat
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "lib"))
import cloudsession  # noqa: E402  scripts/lib/cloudsession.py — is this a Claude Code cloud session? (#416)
import reststate  # noqa: E402  scripts/lib/reststate.py — what the state of a rest run is
import openpr  # noqa: E402  scripts/lib/openpr.py — the open pull request a rest run goes on with (#940)
import commentauthor  # noqa: E402  scripts/lib/commentauthor.py — whose comment counts (#840)
import runquestions  # noqa: E402  scripts/lib/runquestions.py — the question list of the run (#918)
import codeowners  # noqa: E402  scripts/lib/codeowners.py — would GitHub ask an owner for a review? (#982)
import codexprobe  # noqa: E402  scripts/lib/codexprobe.py — can the cross-model seat run? (#629)
import quotaseat  # noqa: E402  scripts/lib/quotaseat.py — the record of a round that lacks only that seat (#890)
import reposettings  # noqa: E402  scripts/lib/reposettings.py — does the repository leave merges to a person? (#460)
import platforms  # noqa: E402  scripts/lib/platforms.py — on which platforms did the commit pass? (#919)
import platformname  # noqa: E402  scripts/lib/platformname.py — which one this machine is (#919)
import workflows  # noqa: E402  scripts/lib/workflows.py — does a push to the default branch publish?
import rendered  # noqa: E402  scripts/lib/rendered.py
import branchname  # noqa: E402  scripts/lib/branchname.py — is this a branch of the issue? (#935)
from ghread import (CI_GATE, CI_GATE_RESULTS, GH, GIT, JOB_LINK_RE, SLEEP, TEST, Stop, comment_hidden, gh_json, git, issue_comments, issue_view, iso,  # noqa: E402
                    earlier_failures, local_ci, never_started_once, now, gh_paginated, origin_mismatch, parse_iso, run_cmd, session_login, stored_ci_pass, ts, first_line, html_root, refused, why_unread)
from intent import (check_intent, check_premise, check_issue_authors, check_meeting, check_others,  # noqa: E402
                    check_pr_people, is_decision, issue_meta)
from openpr import Unread, opening_line  # noqa: E402
from stopmode import MODES, answered_fix, decide, fix_key, waiting_rows  # noqa: E402  scripts/lib/stopmode.py — when the fix loop stops (#595)

WRITE_PERMS = {"WRITE", "MAINTAIN", "ADMIN"}
STATE_TTL = 24 * 3600
RUN_MAX = 7 * 24 * 3600   # #576: how long a run without a stop mode can go on, however lately it was verified
REMOTE_WAIT = 3600        # #811: the wait for remote checks when the CI gate names none (its own default)
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
SHA_RE = re.compile(r"^[0-9a-f]{40}$")
MERGED_BRANCH = ("delete", "keep")   # #644: what the run does with its branch once its pull request is merged
# A close keyword next to an issue reference in any form GitHub acts on:
# `#N`, `owner/repo#N`, or an issue/PR URL. Unlike idd-verify Step 0.8's
# warn-only Source 2, a hyphen or slash before the keyword does NOT exempt it:
# GitHub splits `idd-close #N` and closes the issue (#173). Emphasis marks around
# the keyword or the reference, and a www. address, are read too (#484).
TRAP_RE = re.compile(
    r"(?<![A-Za-z0-9])(close[sd]?|fix(?:e[sd])?|resolve[sd]?)[\s*_]*:?[\s*_]*"
    r"(#\d+|[\w.-]+/[\w.-]+#\d+|https?://(?:www\.)?github\.com/[\w.-]+/[\w.-]+/(?:issues|pull)/\d+)",
    re.IGNORECASE,
)


def state_dir(cwd):
    cwd = os.path.realpath(cwd)   # a trailing slash or a symlinked ancestor of --cwd must not move the walk (r4 #43)
    d = os.path.join(cwd, ".claude", ".idd", "state")
    probe = d
    while probe and probe != cwd and probe != os.path.dirname(probe):
        if os.path.islink(probe):
            raise Stop(f"{probe} is a symlink — refusing to read or write run state through it")
        probe = os.path.dirname(probe)
    return d


STATE_DIRS_MADE = set()


def make_state_dir(cwd):
    """The state folder below `cwd`, made when it is not there. git ignores it first (lib/runtime-ignore.sh, #404, #564):
    a run state that shows as untracked stops the next pull-request run at its clean-tree check. The rule is asked
    for once per folder and process; when it cannot be added the helper says so and the state is written all the same."""
    d = state_dir(cwd)
    if d not in STATE_DIRS_MADE:
        _, _, err = run_cmd(["bash", os.path.join(HERE, "lib", "runtime-ignore.sh"), "state", os.path.realpath(cwd)])
        if err.strip():
            print(err.strip(), file=sys.stderr)
        STATE_DIRS_MADE.add(d)
    os.makedirs(d, exist_ok=True)
    return d


def safe_path(path):
    if os.path.islink(path):
        raise Stop(f"{path} is a symlink — refusing to use it")
    return path


def state_path(cwd, n):
    return safe_path(os.path.join(state_dir(cwd), f"idd-all-run-{n}.json"))


def result_path(cwd, n):
    return safe_path(os.path.join(state_dir(cwd), f"idd-all-result-{n}.json"))


def gate_answer_path(cwd, n):
    return safe_path(os.path.join(state_dir(cwd), f"idd-all-gate-{n}.json"))


# What the gate's answer needs done relative to an open directory (os.lstat goes with os.stat, os.replace with
# os.rename), by name: a caller may have wrapped the functions themselves
DIR_FD_STEPS = {"open", "stat", "unlink", "rmdir", "rename"}
OPEN_FLAGS = ("O_NOFOLLOW", "O_DIRECTORY", "O_NONBLOCK")     # checked by open_state_dir before any of them is used


def open_state_dir(cwd):
    """#623 r2: the state directory as an open descriptor, each component of its path opened without following a
    symbolic link, so what is done relative to it cannot be sent elsewhere by a link put in after the check."""
    path = state_dir(cwd)
    # #623 r21: every step on the gate's answer is given this descriptor (dir_fd), so the process never changes its
    # working directory; a platform that cannot do one of them that way does none of them
    if not DIR_FD_STEPS <= {getattr(step, "__name__", "") for step in os.supports_dir_fd}:
        raise Stop("this platform cannot work relative to an open directory")
    # #623 r22: nor is anything done where a flag the guarded opens rely on is missing — without O_NOFOLLOW a link is
    # followed, without O_DIRECTORY a path component need not be a directory, without O_NONBLOCK a FIFO is waited on
    missing = [flag for flag in OPEN_FLAGS if not getattr(os, flag, 0)]
    if missing:
        raise Stop(f"this platform has no {', '.join(missing)}")
    # #623 r5: search permission is enough where the platform can open a directory for it (O_PATH on Linux, O_SEARCH
    # on macOS), so an ancestor that can be passed through but not listed does not stop the gate; elsewhere every
    # directory on the path has to be readable
    search = getattr(os, "O_PATH", 0) or getattr(os, "O_SEARCH", 0) or os.O_RDONLY
    flags = search | os.O_DIRECTORY | os.O_NOFOLLOW
    fd = os.open(os.sep, search | os.O_DIRECTORY)
    try:
        for part in path.split(os.sep):
            if part:
                below = os.open(part, flags, dir_fd=fd)
                os.close(fd)
                fd = below
        return fd
    except BaseException:
        os.close(fd)
        raise


def close_dir(dfd):
    """#623 r23: closing the state directory's descriptor is part of the answer file's I/O, so a failure only warns:
    it must not end the gate before it reads the report or before it prints its answer."""
    try:
        os.close(dfd)
    except OSError as exc:
        print(f"⚠ the state directory's descriptor could not be closed ({exc.strerror or exc})", file=sys.stderr)


def entry_at(dfd, name):
    """What is at `name` in the open directory `dfd`, a link not followed; None when nothing is. An entry that cannot be
    looked at is not "nothing" (#639): the OSError goes to the caller, which then treats the write as failed."""
    try:
        return os.lstat(name, dir_fd=dfd)
    except FileNotFoundError:
        return None


def write_gate_answer(cwd, n, result):
    """#623: the gate's answer for the Phase 4 `next` block, a separate Bash call that cannot keep a variable. It is
    written inside the state directory opened without following a link (open_state_dir): a symbolic link at the
    name is refused, a temporary file made exclusively by a relative name (mode 0600) is moved into place, and
    every step is given that directory's descriptor (#623 r21: the process's working directory is never changed, so
    nothing here can move where the gate reads its `--cwd` from). A write that fails removes the previous answer when that is a regular file, or
    empties it when it cannot be removed, so the next block cannot read an old one (clear_old_gate_answer), and only
    warns: the gate's answer on stdout and its exit code do not change. When the previous answer may still be there,
    the warning says so."""
    name = f"idd-all-gate-{n}.json"

    def warn(exc, left=None):
        print(f"⚠ the gate's answer was not written for the next block ({exc.__class__.__name__}: {exc})"
              + (f"; the previous answer may still be there and the next block may read it ({left})" if left else ""),
              file=sys.stderr)

    unchecked = "the state directory could not be used, so no previous answer was removed"     # #623 r3
    try:
        dfd = open_state_dir(cwd)
    except Exception as exc:
        warn(exc, unchecked)
        return
    try:
        stuck = None        # r14: an entry the gate could not remove, named in the warning
        seen = None         # r17: what the gate found at the name after the move, for the emptying
        removing = None     # r18: why removing it failed
        try:
            at = entry_at(dfd, name)
            if at is not None and stat.S_ISLNK(at.st_mode):
                raise Stop(f"{name} is a symlink — refusing to use it")
            # a relative name made exclusively, never a path resolved again (#623 r3: mkstemp makes `.` absolute)
            tmp = f"{name}.{secrets.token_hex(8)}.tmp"
            fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=dfd)
            try:
                with os.fdopen(fd, "w", encoding="utf-8") as fh:     # r5: owns the descriptor before fchmod
                    os.fchmod(fh.fileno(), 0o600)   # #623 r4: the umask must not take the owner's read away
                    fh.write(json.dumps(result, ensure_ascii=False) + "\n")
                    fh.flush()
                    written = os.fstat(fh.fileno())
                    os.replace(tmp, name, src_dir_fd=dfd, dst_dir_fd=dfd)
                    # r11: the move goes by name, so the entry now at the name must be the file written above;
                    # another one put at the temporary name in between is not published as this round's answer
                    ours, why = False, "is not the file the gate wrote: the state directory was changed"
                    try:
                        there = os.lstat(name, dir_fd=dfd)
                        ours = (there.st_dev, there.st_ino) == (written.st_dev, written.st_ino)
                    except OSError as err:   # #639: not looked at, so not known to be that file; the second look is for
                        why = f"could not be looked at after the move ({err.strerror or err})"     # what is removed below
                        there = entry_at(dfd, name)
                    if there is None:
                        raise Stop(f"{name} {why}")
                    if not ours:
                        # r13: removed by name whatever it is (a link is removed, not followed), so that it neither
                        # passes for this round's answer nor, as a link, blocks the next gate's write
                        if stat.S_ISDIR(there.st_mode):
                            try:        # r14: a directory, removed when it is empty
                                os.rmdir(name, dir_fd=dfd)
                            except OSError as err:   # it stays, and the warning names it and why (r16)
                                stuck = f"{name} is a directory that could not be removed ({err.strerror or err})"
                        else:
                            try:
                                os.unlink(name, dir_fd=dfd)
                            except OSError as err:
                                if not stat.S_ISREG(there.st_mode):   # r16: a link, say: it stays, named
                                    kind = "a symbolic link" if stat.S_ISLNK(there.st_mode) else "an entry"
                                    stuck = f"{name} is {kind} that could not be removed ({err.strerror or err})"
                                # r15: a regular file is emptied by clear_old_gate_answer below, after its checks,
                                # against what was seen here (r17), without removing it by name again (r18)
                                seen = there
                                removing = f"not removed: {err.strerror or err}"
                        raise Stop(f"{name} {why}")
            except BaseException:
                try:
                    left = entry_at(dfd, tmp) is not None
                except OSError:
                    left = True
                if left:
                    with contextlib.suppress(FileNotFoundError):    # #639: moved already, and only the look failed
                        os.unlink(tmp, dir_fd=dfd)
                raise
        except Exception as exc:
            warn(exc, stuck or clear_old_gate_answer(dfd, name, seen, removing))
    except Exception as exc:    # the cleanup itself ended in a way it does not expect: still only a warning
        warn(exc, "the cleanup after the failed write did not finish")
    finally:
        close_dir(dfd)


def invalidate_gate_answer(cwd, n):
    """#623 r4: when the gate writes no answer (its arguments were refused), the previous one is removed or emptied
    as after a failed write, so the next block cannot take it for this round's; a warning says when it may remain."""
    name = f"idd-all-gate-{n}.json"
    try:
        dfd = open_state_dir(cwd)
    except Exception as exc:
        print(f"⚠ the previous gate answer may still be there ({exc.__class__.__name__}: {exc})", file=sys.stderr)
        return
    try:
        left = clear_old_gate_answer(dfd, name)
        if left:
            print(f"⚠ the previous gate answer may still be there ({left})", file=sys.stderr)
    except Exception as exc:
        print(f"⚠ the previous gate answer may still be there ({exc.__class__.__name__}: {exc})", file=sys.stderr)
    finally:
        close_dir(dfd)


def clear_old_gate_answer(dfd, name, seen=None, removing=None):
    """After a failed write, relative to the open state directory `dfd`: remove the previous answer, or else empty it, so append
    reads none (#623 r1). Removal goes by name: whatever is at the name then is removed, an entry of this directory
    and never another path's content (#623 r8); emptying changes the file itself, so it is checked first. Returns None when nothing old is left to read, else why it may still be there. A link or
    anything but a regular file at the name is left alone: append does not read those. Emptying opens the file
    first and checks the open file, a regular file with one link (#623 r2: a hard link would empty another path)."""
    # #623 r17: `seen` is what the gate found at the name after its move; the emptying compares against that, not
    # against a new look, so a file put at the name since then is not emptied
    try:
        st = seen if seen is not None else os.lstat(name, dir_fd=dfd)
    except FileNotFoundError:
        return None
    except OSError as exc:      # #623 r2: a state that cannot be read is not "no old answer"
        return f"its state cannot be read: {exc.strerror or exc}"
    if not stat.S_ISREG(st.st_mode):
        return None
    if seen is None:    # #623 r18: a caller that already tried to remove it passes what it saw and why it failed;
        try:            # removing by name again could take a file put at the name since
            os.unlink(name, dir_fd=dfd)
            return None
        except OSError as exc:
            removing = f"not removed: {exc.strerror or exc}"
    removing = removing or "not removed"
    try:
        fd = os.open(name, os.O_WRONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=dfd)
    except OSError as exc:
        return f"{removing}; not emptied: {exc.strerror or exc}"
    try:
        got = os.fstat(fd)
        if not stat.S_ISREG(got.st_mode) or got.st_nlink != 1:
            return f"{removing}; not emptied: it is not a regular file with one link"
        if (got.st_dev, got.st_ino) != (st.st_dev, st.st_ino):     # #623 r7: another file put at the name meanwhile
            return f"{removing}; not emptied: the file at that name changed"
        os.ftruncate(fd, 0)
        return None
    except OSError as exc:
        return f"{removing}; not emptied: {exc.strerror or exc}"
    finally:
        os.close(fd)


class Replaced(Stop):
    """The run state now belongs to another run (#602 verify r1): Phase 4 stops on it and never counts or fixes."""


def lock_path(cwd, n):
    return safe_path(os.path.join(state_dir(cwd), f"idd-all-run-{n}.lock"))


@contextlib.contextmanager
def state_lock(cwd, n):
    """One exclusive lock per issue around every write of its run state (#602): init, the gate's round record and
    next's fix answer. A lock held on an open file is released when the process ends, even on a crash; the file's
    existence is never the lock. O_NOFOLLOW: a planted symlink is not followed. It waits without a limit, on purpose
    (#620): who holds it only reads and writes files of this machine and asks nobody, and a writer that gave up would
    leave a round unrecorded, which stops the merge of the run."""
    path = lock_path(cwd, n)
    make_state_dir(cwd)
    fd = os.open(path, os.O_RDWR | os.O_CREAT | getattr(os, "O_NOFOLLOW", 0), 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        try:
            fcntl.flock(fd, fcntl.LOCK_UN)
        finally:
            os.close(fd)


# ── arguments ──────────────────────────────────────────────────────────────

def parse(argv, spec):
    """spec: {flag: 'value'}. Returns dict or None on a malformed command line."""
    out, i = {}, 0
    while i < len(argv):
        flag = argv[i]
        if flag not in spec or flag in out or i + 1 >= len(argv) or argv[i + 1] == "":
            return None
        out[flag] = argv[i + 1]
        i += 2
    return out


def usage(msg):
    print(f"close-stage: {msg}", file=sys.stderr)
    return 64


def common_ok(a):
    return bool(a.get("--cwd") and os.path.isdir(a["--cwd"])
                and REPO_RE.match(a.get("--repo", ""))
                and re.match(r"^[0-9]+$", a.get("--issue", "")))


# ── init ───────────────────────────────────────────────────────────────────

def rest_state(root):
    """The rest run whose working tree is `root`, by its state file, for a --cwd whose issue names no rest run
    (by_place; by_record does not look at the time, #911): ("off", None) when there is no file or the
    run has written nothing for 24 hours; ("unreadable", None) when a file changed in the last 24 hours is there
    and is not a state rest-queue.py can use for that working tree (scripts/lib/reststate.py decides that for both; a
    symbolic link is never followed, and a state that names paths of another working tree is not usable); ("ok", the
    state) otherwise. Stop when the state folder is reached through a symbolic link."""
    path = os.path.join(state_dir(root), reststate.STATE_NAME)
    kind, rest = reststate.read(path)
    if kind == "none":
        return "off", None
    old = reststate.age(path, now())
    if old is None:
        return "unreadable", None
    recent = old < STATE_TTL
    if kind != "ok" or not reststate.usable(rest, root):   # what rest-queue.py start stops on: the flag in such a file is not taken either
        return ("unreadable" if recent else "off"), None
    if now() - parse_iso(rest["updated_at"]) >= STATE_TTL:
        return "off", None
    return "ok", rest


def flight_of(rest, n):
    return next((a for a in rest["attempts"] if a["issue"] == n and a["outcome"] is None), None)


def at_dir(flight, cwd):
    """True when the issue in flight is recorded as made in exactly this directory, the directory, as recorded, is
    reached through no symbolic link (its real path is the recorded path), and it is bound to the issue: its mark and
    its origin are those stored with the issue (scripts/lib/reststate.py bound)."""
    return bool(flight.get("made")) and reststate.is_handout(flight, cwd)


def by_record(cwd, n, root):
    """(word, the rest state) for an issue whose run names the rest root `root`: on or off when the run at `root` has n
    in flight in exactly this directory, bound to it; unreadable otherwise (the run cannot be read, has ended, or does
    not have n there). This directory is then the place of n below `root`: the state names only paths of the working
    tree that holds it (reststate.belongs), and the directory of n is recorded as this one (at_dir). How long ago the
    run last wrote does not matter (#911): one issue in flight for more than 24 hours writes nothing, and the run is
    there until its report ends it or a new start replaces it (reststate.run_at, as for the token)."""
    rest = reststate.run_at(root)
    flight = flight_of(rest, n) if rest else None
    if not flight or not at_dir(flight, cwd):
        return "unreadable", None
    return ("on" if rest["review"] else "off"), rest


def places_of(cwd):
    """The folders whose rest run this --cwd may belong to: the --cwd itself; the top of the repository that holds it,
    as git names it (on a file system that ignores letter case git gives the case on disk); and, for each of these that
    is the place of a directory of an issue (R/.claude/worktrees/rest-<N>, whatever N is), the working tree R of that
    run. A folder below the top of a working tree, or below the directory of an issue, is in that run's working tree."""
    out = [cwd]
    try:
        top = git(cwd, "rev-parse", "--show-toplevel")
        if top:
            out.append(os.path.realpath(top))
    except Stop:
        pass
    for p in list(out):
        place = reststate.facts(p)["place"]   # the place of a directory of an issue, as reststate reads it for may_write
        if place:
            out.append(place[0])
    return list(dict.fromkeys(out))


def by_place(cwd, n):
    """(word, directory) by the place of this --cwd alone, without the run of the issue recorded here: elsewhere (with
    the directory) when a rest run has n in flight in a directory of its own and this --cwd is in that run's working
    tree or in the directory of one of its issues (places_of); unreadable when such a state was changed in the last 24
    hours and cannot be used; off otherwise."""
    for where in places_of(cwd):
        try:
            word, rest = rest_state(where)
        except Stop:
            return "unreadable", None
        if word == "unreadable":
            return "unreadable", None
        flight = flight_of(rest, n) if word == "ok" else None
        if flight and flight.get("dir"):
            return "elsewhere", flight["dir"]
    return "off", None


def the_record(cwd, n):
    """The run of issue n that init wrote at this --cwd, or None (no file, or one that cannot be read)."""
    try:
        kind, rec = reststate.read(state_path(cwd, n))
    except Stop:
        return None
    return rec if kind == "ok" and isinstance(rec, dict) else None


def rest_reading(cwd, n):
    """(word, directory) — what a rest run says about issue n when the close stage runs at this --cwd (#478).

    A rest run keeps its state below the directory it was started in, R; issue N runs in R/.claude/worktrees/rest-N.
    The run of the issue that init wrote names R (--rest-root) or none. The word is one of four (closed list, the spec's):
      on          the record names R, and the run at R has review on and n in flight in exactly this directory
      off         the record names R whose run has review off and n in flight here; or it names none (or there is no
                  record) and no rest run has n in flight here or at this --cwd
      elsewhere   the record names none (or there is none), and a rest run has n in flight in a directory of its own
                  that this --cwd is not, read as given: this --cwd is that run's working tree, or its place shows the run
      unreadable  the record names R whose run cannot be read, has ended or does not have n in flight here, bound to it,
                  or this --cwd is not the place of n below R; or the record names none (or there is none) and a state
                  file of a rest run that was changed in the last 24 hours is not a usable state"""
    rec = the_record(cwd, n)
    root = rec.get("rest_root") if rec else None
    if isinstance(root, str) and root != "none":
        return by_record(cwd, n, root)[0], None
    return by_place(cwd, n)


def rest_review(cwd, n):
    return rest_reading(cwd, n)[0]


def cmd_rest_review(argv):
    """Print what a rest run says about the issue for this --cwd: on, off, elsewhere or unreadable (rest_reading).
    The skill asks here, so that a PR body and the close stage go by one reading of that state."""
    a = parse(argv, {"--cwd": "value", "--repo": "value", "--issue": "value"})
    if a is None or not common_ok(a):
        return usage("rest-review needs --cwd, --repo and --issue")
    print(rest_review(os.path.realpath(a["--cwd"]), int(a["--issue"])))
    return 0


def cmd_init(argv):
    keys = ["--cwd", "--repo", "--issue", "--path", "--requested-path", "--interaction", "--branch",
            "--default", "--review", "--in-chain", "--stop", "--merged-branch", "--rest-root", "--rest-token", "--questions"]
    a = parse(argv, {k: "value" for k in keys + ["--codex-call"]})   # --codex-call: optional (#629)
    cwd0, issue0 = raw_flag(argv, "--cwd"), raw_flag(argv, "--issue")
    if cwd0 and os.path.isdir(cwd0) and re.match(r"^[0-9]+$", issue0 or ""):
        # The place first (#478): in the directory that a rest run made for this issue nothing is written without the
        # token of that run, whatever else this call gives or lacks (read from the command line as it is, before it is
        # parsed: a value lost on the way, an empty one included, gets 4 here, not 64).
        cwd0, n0 = os.path.realpath(cwd0), int(issue0)
        at = rest_root_of(cwd0, n0)
        if at:
            try:
                with rest_lock(at):
                    why = displaced_in(cwd0, n0, raw_flag(argv, "--rest-token"))
            except Busy as exc:
                why = str(exc)
            except Stop as exc:   # the lock cannot be opened: the decision is read without it, and nothing is written
                if not displaced_in(cwd0, n0, raw_flag(argv, "--rest-token")):   # the token of the run, or no run has this place
                    print(f"close-stage: {exc} — no run state is written", file=sys.stderr)
                    return 3
                why = str(exc)   # 4, as when the lock is held — this invocation does not go on here (#681)
            if why:
                print(f"close-stage: {why} — no run state is written; {ended_here(n0, raw_flag(argv, '--rest-token'))}",
                      file=sys.stderr)
                return 4
            if TEST and os.environ.get("IDD_REST_SLEEP_AFTER_PLACE"):   # a take-over can come here: the write checks again
                time.sleep(float(os.environ["IDD_REST_SLEEP_AFTER_PLACE"]))
    if a is None or not common_ok(a) or any(k not in a for k in keys):
        return usage("init needs every one of: " + " ".join(keys) + " (each with a value)")
    if (a["--rest-root"] == "none") != (a["--rest-token"] == "none"):
        return usage("--rest-root and --rest-token are both given for an issue of a rest run, and are both none otherwise")
    if a["--path"] not in ("PR", "direct-commit") or a["--requested-path"] not in ("PR", "direct-commit"):
        return usage("--path and --requested-path must be PR or direct-commit")
    if a["--interaction"] not in ("attended", "unattended"):
        return usage("--interaction must be attended or unattended")
    if a["--review"] not in ("yes", "no") or a["--in-chain"] not in ("yes", "no"):
        return usage("--review and --in-chain must be yes or no")
    if a["--stop"] not in ("none",) + MODES:
        return usage("--stop must be none, " + ", ".join(MODES))
    if a["--merged-branch"] not in MERGED_BRANCH:
        return usage("--merged-branch must be delete or keep")
    if a["--questions"] not in ("none", "unavailable") and not os.path.isabs(a["--questions"]):
        return usage("--questions is the path that run-questions.py begin printed, unavailable when it printed none, or none")
    if a["--questions"] == "none" and a["--in-chain"] != "yes":
        return usage("--questions none goes with --in-chain yes only: a run has a question list (run-questions.py begin)")
    cwd = os.path.realpath(a["--cwd"])
    n = int(a["--issue"])
    root = a["--rest-root"]
    if root != "none":   # an issue of a rest run: its run is named, not inferred (#478)
        if not os.path.isabs(root):
            return usage("--rest-root is the directory the rest run was started in (an absolute path), or none")
        if os.path.abspath(a["--cwd"]) != cwd:   # as given and as its real path: a directory reached through a link is not the directory
            return usage(f"--cwd {a['--cwd']} is reached through a symbolic link: give the directory that rest-queue.py "
                         "next printed for the issue, as it printed it")
        wrong_place = (f"the rest run at {root} does not have #{n} in flight in this directory ({cwd}), bound to it: "
                                 "run init in the directory that rest-queue.py next printed for the issue, with the directory "
                                 "the run was started in")
        place = reststate.facts(cwd)["place"]   # (R, M, the place), as reststate reads it for may_write
        if not place or place[1] != n or not same_dir(place[0], root) or not same_dir(place[2], cwd):   # not the place of #n below R
            return usage(wrong_place)
        try:
            with rest_lock(root):   # the token, the record and the write under one lock: a take-over cannot come between them
                why = displaced_in(cwd, n, a["--rest-token"])   # the token first, before anything else of the run is read
                if why:
                    print(f"close-stage: {why} — no run state is written; end this invocation: no record, no stop, no report",
                          file=sys.stderr)
                    return 4
                word, rest = by_record(cwd, n, root)
                if word == "unreadable":
                    return usage(wrong_place)
                if (a["--path"], a["--requested-path"], a["--interaction"]) != (rest["path"], rest["path"], reststate.PATHS[rest["path"]]):
                    return usage(f"this rest run is on the {rest['path']} path ({reststate.PATHS[rest['path']]}), and so is every issue "
                                 "of it: give --path and --requested-path the path that rest-queue.py next printed, and "
                                 "--interaction the one that goes with it")
                if a["--path"] == "PR" and not branchname.is_own(n, a["--branch"]):   # #935: the rule of push, asked before the work
                    return usage(f"{a['--branch']} is not the branch of issue #{n} (idd/{n} or idd/{n}-<words>), and close-stage.py "
                                 "push would refuse it after implement and verify: make the branch with the name that "
                                 "scripts/lib/branchname.py make prints, and give that one")
                if a["--review"] == "no" and word == "on":
                    return usage(f"a rest run with review on has #{a['--issue']} in flight at this --cwd: record it with "
                                 "--review yes (the value rest-queue.py next printed); or, when you named this issue yourself "
                                 "while that rest run is unfinished, end the rest run first (give /idd-all without an issue to "
                                 "resume it, or call rest-queue.py report)")
                if TEST and os.environ.get("IDD_REST_SLEEP_LOCKED"):
                    time.sleep(float(os.environ["IDD_REST_SLEEP_LOCKED"]))
                return write_record(a, cwd, root)
        except Busy as exc:
            print(f"close-stage: {exc} — no run state is written; end this invocation: no record, no stop, no report",
                  file=sys.stderr)
            return 4
        except Stop as exc:
            print(f"close-stage: {exc}", file=sys.stderr)
            return 3
    at = rest_root_of(cwd, n)   # with none: the run that made this place, if any, checks its token (none) under its lock
    try:
        with (rest_lock(at) if at else contextlib.nullcontext()):
            why = displaced_in(cwd, n, None)
            if why:
                print(f"close-stage: {why} — no run state is written; {ended_here(n, None)}", file=sys.stderr)
                return 4
            return init_by_place(a, cwd, n, root)
    except Busy as exc:
        print(f"close-stage: {exc} — no run state is written; end this invocation: no record, no stop, no report",
              file=sys.stderr)
        return 4
    except Stop as exc:
        print(f"close-stage: {exc}", file=sys.stderr)
        # at the place of a rest run that has not ended, and without a token: as above (#681)
        return 4 if at and displaced_in(cwd, n, None) else 3


def raw_flag(argv, flag):
    """The value right after `flag` on the command line when the flag is there once; None otherwise. For the place
    check of init, which comes before the command line is parsed."""
    at = [i for i, x in enumerate(argv) if x == flag]
    return argv[at[0] + 1] if len(at) == 1 and at[0] + 1 < len(argv) else None


def ended_here(n, token):
    """What init says to do after it refused at the place of the directory of issue n."""
    if token_given(token):
        return "end this invocation: no record, no stop, no report"
    return ("this folder belongs to a rest run that has not ended (the reason above names the issue it was made for): end "
            "this invocation (no record, no stop, no report). When you named the issue yourself, end that rest run first "
            "(give /idd-all without an issue to resume it, or call rest-queue.py report), or run the issue in another clone")


def cmd_init_and_say(argv):
    """init, and after it one line about the setting of the repository (#460), before the run does anything: it takes no
    lock and changes neither the record nor the exit code. The close stage reads the setting again by itself."""
    rc = cmd_init(argv)
    if rc == 0:
        cwd = os.path.realpath(raw_flag(argv, "--cwd"))
        print(reposettings.line(*reposettings.auto_merge_now(cwd, raw_flag(argv, "--default")), cwd))
        needed = reposettings.platform_line(cwd, raw_flag(argv, "--default"))
        if needed:
            print(needed)
        if raw_flag(argv, "--path") == "direct-commit" and raw_flag(argv, "--in-chain") != "yes":   # a chain opens the PR itself
            why = reposettings.direct_line(cwd, raw_flag(argv, "--default"))
            if why:
                print(why)
    return rc


def init_by_place(a, cwd, n, root):
    """init with --rest-root none: by the place alone — the run of the issue recorded here before is the one this init
    replaces."""
    word, place = by_place(cwd, n)
    if word == "elsewhere":
        # no run state is written: the pipeline of this issue is running in the wrong place (#478)
        return usage(f"a rest run has #{a['--issue']} in flight in a directory of its own: {place} — run the pipeline of the "
                     "issue there (change to that directory and give it as --cwd) and give --rest-root the directory the run "
                     "was started in; or, when you named this "
                     "issue yourself while that rest run is unfinished, end the rest run first (give /idd-all without an "
                     "issue to resume it, or call rest-queue.py report)")
    if a["--review"] == "no" and word == "on":
        # no run state is written: the close stage then finds none and stops at verified (#478)
        return usage(f"a rest run with review on has #{a['--issue']} in flight at this --cwd: record it with --review yes "
                     "(the value rest-queue.py next printed); or, when you named this issue yourself while that rest run "
                     "is unfinished, end the rest run first (give /idd-all without an issue to resume it, or call "
                     "rest-queue.py report)")
    return write_record(a, cwd, root)


def earlier_result_stays(cwd, n, token):
    """Why init may not replace the run of issue n and the result of an earlier close stage at --cwd, or "" (#761: one
    rule for the two looks of write_record)."""
    kind = result_kind(cwd, n)[0]
    if kind == "merged" and not removable(cwd, n, token):
        return (f"close-stage: init writes no run state: #{n} was merged and its close was answered to another "
                f"session, which closes it; its run and its result are kept for that session — run close-stage.py settle-merge "
                f"here, which hands the close to the session that took the run over, or says whose it is; when that session "
                f"has ended and #{n} is still open, run /idd-close #{n}")
    if push_left_open(cwd, n):
        return (f"close-stage: init writes no run state: a push of #{n} was started here and it is not known whether it "
                "landed; its run and its result are kept — run close-stage.py run here (with the token of the rest run while it "
                "goes on, without one after it ended), which reads origin and settles it")
    if kind in ("pending", "unreadable"):
        return (f"close-stage: init writes no run state: the result here may record a merge of #{n} "
                f"(merge-unconfirmed, or a result that cannot be read), and the run it goes with is kept with it — settle it "
                f"first: run close-stage.py settle-merge here (with the token of the rest run while that run goes on, without one "
                f"after it ended), which reads the pull request; then init again")
    return ""


def question_list(path):
    """What the run record keeps of the question list at the path (#918): where it is and the id of its run. A list that is
    not there, cannot be read, has ended or is another session's is recorded without a run, and question_guard then stops the close stage."""
    if path in ("none", "unavailable"):
        return None
    try:
        data = runquestions.load(path)
        why = ("nothing is there" if data is None else
               "it is the list of another session" if data["session"] != os.environ.get("CLAUDE_CODE_SESSION_ID") else
               "" if runquestions.active(data, now()) else "its run has ended, or nobody wrote to it for a day")
    except runquestions.Unreadable as exc:
        why = str(exc)
    if why:
        print(f"close-stage: the question list {path} cannot be used ({why}): this run stays at verified", file=sys.stderr)
    return {"path": path, "run": None if why else data["run"]}


def question_guard(st, n):
    """Stop when a question of this run holds its merge or push (#918). A record without a list (made by an earlier
    version, or where the list could not be written) cannot say that no question waits. The list named at init is not the
    only one: a run taken over by a new session, or a list begun again, asks in a later one."""
    kept = st.get("questions")
    if not isinstance(kept, dict) or not kept.get("path") or not kept.get("run"):
        raise Stop("this run has no question list, so it cannot be told whether a question waits for a person — the run stays at "
                   f"verified; run /idd-all #{n} again: it begins a list and goes on with the same branch")
    why = (runquestions.merge_block(kept["path"], kept["run"], n)
           or runquestions.later_block(kept["path"], os.environ.get("CLAUDE_CODE_SESSION_ID", ""), st["repo"], n, st.get("created_at")))
    if why:
        raise Stop(f"{why} — the run stays at verified")


def write_record(a, cwd, root):
    """Write the run of the issue that init records, and remove the result of an earlier close stage. A result that
    may not be removed — one that may record a merge (pending, unreadable), or a merge answered to another session —
    keeps the run of the issue it goes with too, and init writes nothing and exits 3 (r16 #8, r17 #2): the two are
    kept together until `run` settles the merge, or the session it was answered to closes the issue. Asked twice, before
    init takes the lock of the issue and under it, where the run is written and the result removed (#761); the second
    answer is the one that counts."""
    try:
        spath, rpath = state_path(cwd, a["--issue"]), result_path(cwd, a["--issue"])
    except Stop as exc:
        print(f"close-stage: {exc}", file=sys.stderr)
        return 3
    held_back = earlier_result_stays(cwd, a["--issue"], a.get("--rest-token"))
    if held_back:
        print(held_back, file=sys.stderr)
        return 3
    state = {
        "repo": a["--repo"], "issue": int(a["--issue"]), "path": a["--path"],
        "requested_path": a["--requested-path"], "interaction": a["--interaction"],
        "branch": a["--branch"], "default": a["--default"],
        "review": a["--review"] == "yes" or cloudsession.is_cloud(), "in_chain": a["--in-chain"] == "yes",
        # the rest run of this issue, or none: run stops when that run can no longer be found
        "rest_root": root,
        "verify_stop": None if a["--stop"] == "none" else a["--stop"], "rounds": [], "attempts": [], "last_gate": None,
        "questions": question_list(a["--questions"]),   # #918
        "merged_branch": a["--merged-branch"],   # #644: delete the run's branch after the merge, or keep it
        "created_at": iso(now()), "run_id": secrets.token_hex(8),   # #602: one identity per run, unique within a second
        # #659: where the local CI gate leaves its result for this run to accept (ci_guardrail). Chosen here, not passed in.
        "ci_results": os.path.dirname(spath),
    }
    # #629: the cross-model seat is probed once, before the run does anything. A used-up quota holds for the whole run:
    # the run goes on to the pull request, and no automatic merge follows, also when a later round has the seat again.
    if a.get("--codex-call"):
        code, line = codexprobe.probe(a["--codex-call"], "", codexprobe.SECONDS)
        state["cross_model_quota"] = code == codexprobe.QUOTA
        print(line)
    try:
        make_state_dir(cwd)   # inside: a folder that cannot be made is a run state that was not written (#620)
        with state_lock(cwd, a["--issue"]):
            held_back = earlier_result_stays(cwd, a["--issue"], a.get("--rest-token"))
            if held_back:   # #761: written since the look above, by the close stage of the run that is there
                print(held_back, file=sys.stderr)
                return 3
            write_state(cwd, a["--issue"], state)
            if os.path.lexists(rpath):
                os.unlink(rpath)
            if os.path.lexists(os.path.join(state_dir(cwd), f"idd-all-gate-{a['--issue']}.json")):
                invalidate_gate_answer(cwd, a["--issue"])   # #639: it is of the run this one replaces
    except (Stop, OSError) as exc:
        print(f"close-stage: init failed: {exc}", file=sys.stderr)
        return 3
    if cloudsession.is_cloud() and a["--review"] == "no":   # #416: whatever the caller passed, so that a lost flag cannot merge
        print("close-stage: cloud session — the run is recorded as with --review: it stops at verified and never merges or "
              "closes", file=sys.stderr)
    print(spath)
    print(f"run_id: {state['run_id']}")   # Phase 4 gives it to every gate and next call (#618)
    return 0


class Busy(Stop):
    """The lock of a rest run is held by another command beyond the wait."""


def lock_wait():
    return float(os.environ.get("IDD_REST_LOCK_WAIT", "30")) if TEST else reststate.LOCK_WAIT


@contextlib.contextmanager
def rest_lock(root):
    """Hold the lock of the rest run whose working tree is `root` (scripts/lib/reststate.py lock, the one function of
    both helpers). Busy when another command holds it beyond the wait; Stop when it cannot be taken."""
    try:
        fd = reststate.lock(state_dir(root), lock_wait())
    except reststate.Held:
        raise Busy("the lock of the rest run is held by another command beyond the wait")
    except (OSError, Stop) as exc:
        raise Stop(f"the lock of the rest run cannot be taken ({exc})")
    try:
        yield
    finally:
        os.close(fd)


def same_dir(a, b):
    """True when the two paths name the same folder (however each is spelt)."""
    try:
        x, y = os.stat(a), os.stat(b)
    except (OSError, ValueError):
        return False
    return (x.st_dev, x.st_ino) == (y.st_dev, y.st_ino)


def lock_root_of(cwd, n):
    """The working tree R whose run lock a write at --cwd for issue n takes: the run the folder belongs to by its facts
    (reststate.root_of: its mark, then its place), else the rest root the record of the issue names, when R has a state
    folder; None otherwise."""
    r = reststate.root_of(cwd)
    if r:
        return r
    root = record_root(cwd, n)
    return root if root and os.path.isdir(os.path.join(root, ".claude", ".idd", "state")) else None


def record_root(cwd, n):
    """The rest root the record of issue n at --cwd names, or None."""
    rec = the_record(cwd, int(n)) if n is not None else None
    root = rec.get("rest_root") if rec else None
    return root if isinstance(root, str) and root not in ("", "none") else None


rest_root_of = lock_root_of


@contextlib.contextmanager
def rest_write(cwd, n, token):
    """Around a write of the close stage's own files at --cwd: hold the lock of the rest run the folder belongs to (or
    that the record of the issue names) and decide under it (displaced_in); Stop (Busy when the lock is held beyond the
    wait) when the write is refused. A folder of no rest run is decided too, without a lock."""
    lock_root = lock_root_of(cwd, int(n))
    with (rest_lock(lock_root) if lock_root else contextlib.nullcontext()):
        why = displaced_in(cwd, int(n), token)
        if why:
            raise Stop(why)
        yield


def stopped_run(cwd, n, root):
    """True when the rest run the record names has the issue in flight here and was stopped (rest-queue.py stop)."""
    if root in (None, "none"):
        return False
    word, rest = by_record(cwd, n, root)
    return word != "unreadable" and bool(rest.get("stop"))


def token_given(token):
    return token not in (None, "", "none")


def displaced_in(cwd, n, token):
    """'' when a command for issue n (None: not known yet) that gives `token` may write at this --cwd; otherwise why
    not. The one decision of every writer of the close stage: reststate.may_write reads the facts of the folder (its
    mark, its place, the run, the hand-out it is) and decides by the table of the spec (requirement "One decision says
    who may write in the directory of an issue")."""
    return reststate.may_write(cwd, None if n is None else int(n), token, record=record_root(cwd, n) is not None)


UNATTENDED_SH = os.path.join(HERE, "lib", "unattended-state.sh")   # the plugin's one implementation of the marker


def clear_marker(cwd):
    """Clear the unattended marker of this --cwd through lib/unattended-state.sh (clear_unattended); Stop when it fails."""
    rc, _, err = run_cmd(["bash", "-c", '. "$1" && clear_unattended "$2"', "close-stage", UNATTENDED_SH, cwd])
    if rc != 0:
        raise Stop(f"the unattended marker could not be cleared: {first_line(err) or 'bash exited ' + str(rc)}")


def cmd_push(argv):
    """push --cwd C --repo O/R --issue N --branch B --rest-token K [--base D --pr-title-file T --pr-body-file F]: the
    push of the branch of an issue of a rest run, and the pull request that hands it over (Phase 5), checked and made in
    one command, holding the lock of the run (r15 #5, r16 #5): the one decision lets this session write at C (the
    token, the hand-out, its binding), every fetch and push URL of origin names O/R (check_origin), B is the branch of
    issue N (branchname.is_own), and only then `git push --no-follow-tags origin refs/heads/B:refs/heads/B` (that one ref
    and nothing else, r16 #6) and, with the pull request files, the pull request of B: the open one of this account from
    B is given the body, or one is opened with the title and the body. 0 when done (the URL of the pull request on a
    line `pr: <url>`); 4 when the decision refuses or no token was given (the option left out included, #669); 3 when
    the run does not have N in flight there or was stopped (#669), or a check, the push or the pull request fails. A change to the
    clone while this command runs, or between two commands, is what a rest run does not guard against (a18, a21). An issue
    handed out for its open pull request (#940) is pushed only while that pull request and its branch are there as they
    were (still_there): neither is ever made again. A branch whose pull request is open is not pushed when GitHub may ask
    an owner named in CODEOWNERS for it, unless a person agreed to that for this run (check_open_pr_owners, #982)."""
    keys = {"--cwd": "value", "--repo": "value", "--issue": "value", "--branch": "value", "--rest-token": "value",
            "--base": "value", "--pr-title-file": "value", "--pr-body-file": "value"}
    a = parse(argv, keys)
    if a is None or not common_ok(a) or not a.get("--branch"):
        return usage("push needs --cwd <dir> --repo owner/repo --issue <digits> --branch <name> [--rest-token K, exit 4 without it] "
                     "[--base <default branch> --pr-title-file <file> --pr-body-file <file>]")
    pr = [a.get(k) for k in ("--base", "--pr-title-file", "--pr-body-file")]
    if any(pr) and not all(pr):
        return usage("push: --base, --pr-title-file and --pr-body-file are given together, or not at all")
    if cloudsession.is_cloud():
        print(f"close-stage: {cloudsession.NO_REST} — not pushing", file=sys.stderr)
        return 3
    n, branch = int(a["--issue"]), a["--branch"]
    if not (token_given(a.get("--rest-token")) and reststate.TOKEN_RE.match(a["--rest-token"])):
        # the writer of a rest run only: a run that names an issue pushes with git push (r17 #4). The option left out is
        # the same refusal as none (#669): the skill reads 4 as "end this invocation", and 64 as a call to correct
        print("close-stage: push is the push of a rest issue and takes the token of its rest run (--rest-token K); "
              "none was given — not pushing; a run that names an issue pushes with git push", file=sys.stderr)
        return 4
    if not branchname.is_own(n, branch):   # init asked the same of a rest run, before the work (#935)
        return usage(f"push: {branch} is not the branch of issue #{n} (idd/{n} or idd/{n}-<words>)")
    cwd = os.path.realpath(a["--cwd"])
    root = lock_root_of(cwd, n)
    try:
        with (rest_lock(root) if root else contextlib.nullcontext()):
            why = displaced_in(cwd, n, a["--rest-token"])
            if why:
                print(f"close-stage: {why} — not pushing; {ended_here(n, a['--rest-token'])}", file=sys.stderr)
                return 4
            # #669: the token says whose directory this is; a new write to the remote also needs the work to be going on:
            # the issue in flight in this directory, in a run that was not stopped. A directory the run recorded stays
            # the run's (displaced_in), and nothing is pushed from it any more.
            rest = reststate.run_at(root) if root else None
            flight = flight_of(rest, n) if rest else None
            if not flight or not at_dir(flight, cwd):
                raise Stop(f"the rest run does not have #{n} in flight in this directory any more (it recorded the issue, "
                           "or the run cannot be read): nothing of a recorded issue is pushed")
            if rest.get("stop"):
                raise Stop("the rest run was stopped (rest-queue.py stop): nothing is pushed after that")
            check_origin(cwd, a["--repo"])
            view, lease = still_there(cwd, a["--repo"], flight, branch, rest["default"]) if flight.get("pr") else (None, [])
            check_open_pr_owners(cwd, a["--repo"], rest["default"], branch, reststate.owners_agreed(rest), flight.get("pr"))
            rc, out, err = run_cmd([GIT, "-C", cwd, "push", "--no-follow-tags", "--recurse-submodules=no", *lease,
                                    "--set-upstream", "origin",
                                    f"refs/heads/{branch}:refs/heads/{branch}"])
            if rc != 0:
                raise Stop(f"git push failed: {first_line(err) or 'git exited ' + str(rc)}")
            if all(pr):
                url = refreshed(a["--repo"], view["html_url"], pr[2]) if view else pull_request_of(cwd, a["--repo"], branch, pr[0], pr[1], pr[2])
                print(f"pr: {url}")
    except Busy as exc:
        print(f"close-stage: {exc} — not pushing; end this invocation: no record, no stop, no report", file=sys.stderr)
        return 4
    except Stop as exc:
        print(f"close-stage: {exc} — not pushing, or no pull request", file=sys.stderr)
        return 3
    return 0


def still_there(cwd, repo, flight, branch, default):
    """For an issue handed out for its open pull request (#940): (that pull request, the options of the push), or Stop. The
    push may only go on with what was handed out. So the pull request has to be there as it was, and nobody may have objected
    to it since (as_handed_out): one that a person closed is not opened anew. The branch has to be on origin, at a commit
    this branch contains: one that a person deleted is not made again. The lease has git hold the second against the very
    push: origin takes it only while the branch is at that commit. Nothing is overwritten by it, since that commit is part
    of what is pushed."""
    if branch != flight["branch"]:
        raise Stop(f"#{flight['issue']} was handed out for PR #{flight['pr']} from {flight['branch']}, not from {branch}")
    view = as_handed_out(repo, flight["issue"], flight, default, session_login())
    ref = f"refs/heads/{branch}"
    tip = next((line.split("\t")[0] for line in git(cwd, "ls-remote", "origin", ref).splitlines() if line.endswith("\t" + ref)), "")
    if not SHA_RE.match(tip):
        raise Stop(f"{branch} is not on origin any more: someone deleted the branch of PR #{flight['pr']}")
    if run_cmd([GIT, "-C", cwd, "merge-base", "--is-ancestor", tip, ref])[0] != 0:
        raise Stop(f"{branch} on origin has commits that this directory does not have ({tip[:7]}): someone else pushed to PR #{flight['pr']}")
    return view, [f"--force-with-lease={ref}:{tip}"]


def as_handed_out(repo, n, took, default, me, comments=None):
    """The pull request that issue n was handed out for (#940), or Stop: it is open and as next looked at it, and since it was
    opened (or since the Diagnosis before that) nobody touched it or said something on it or on the issue (lib/openpr.py)."""
    view = openpr.read(repo, took["pr"])
    openpr.check_open(view, took["branch"], default, me)
    openpr.check_people(repo, took["pr"], me)
    openpr.check_talk(repo, took["pr"], me, parse_iso(took["opened"]), parse_iso(took["since"]), took["diagnosis"],
                      issue_comments(repo, n) if comments is None else comments, issue_meta(repo, n))
    return view


def refreshed(repo, url, body_file):
    """Give the open pull request at `url` the body; its URL, or Stop."""
    rc, out, err = run_cmd([GH, "pr", "edit", url, "--repo", repo, "--body-file", body_file])
    if rc != 0:
        raise Stop(f"the body of {url} could not be refreshed: {first_line(err) or 'gh exited ' + str(rc)}")
    return url


def open_prs_of(repo, branch, author=None):
    """The open pull requests from `branch` of the repository (not a fork's), each with its url and base; of `author` alone when given."""
    prs = gh_json(["pr", "list", "--repo", repo, "--head", branch, "--state", "open",
                   "--json", "url,isCrossRepository,baseRefName,author"],
                  "the open pull requests of the branch")
    return [p for p in (prs if isinstance(prs, list) else []) if isinstance(p, dict) and p.get("isCrossRepository") is False
            and (author is None or (p.get("author") or {}).get("login") == author) and p.get("url")]


def pull_request_of(cwd, repo, branch, base, title_file, body_file):
    """The pull request that hands the branch over: the open one of this account from `branch` (not a fork's) is
    given the body; otherwise one is opened with the title and the body. Its URL; Stop when either fails."""
    me = session_login()
    own = open_prs_of(repo, branch, me)
    if own:
        return refreshed(repo, own[0]["url"], body_file)
    with open(title_file, encoding="utf-8") as fh:
        title = fh.read().strip()
    rc, out, err = run_cmd([GH, "pr", "create", "--repo", repo, "--title", title, "--body-file", body_file,
                            "--base", base, "--head", branch])
    if rc != 0:
        raise Stop(f"gh pr create failed: {first_line(err) or 'gh exited ' + str(rc)} — the branch is pushed")
    return out.strip().splitlines()[-1] if out.strip() else ""


def cmd_place(argv):
    """place --cwd C --issue N [--rest-token K]: 4, with the reason, where init, reset, gate and run would refuse for the
    token at C (displaced_in); 0 otherwise. It writes nothing."""
    a = parse(argv, {"--cwd": "value", "--issue": "value", "--rest-token": "value"})
    if a is None or not a.get("--cwd") or not os.path.isdir(a["--cwd"]) or ("--issue" in a and not re.match(r"^[0-9]+$", a["--issue"])):
        return usage("place needs --cwd <dir> [--issue <digits>] [--rest-token K] (no --issue: the issue is not known yet)")
    n = int(a["--issue"]) if "--issue" in a else None
    why = displaced_in(os.path.realpath(a["--cwd"]), n, a.get("--rest-token"))
    if why:
        print(f"close-stage: {why} — {ended_here(n, a.get('--rest-token'))}", file=sys.stderr)
        return 4
    return 0


def stopped_to_resume(cwd, n):
    """True for a run whose record Phase 6 leaves in place (#517): a run that names its issue, can reach the close stage
    (no --review, no --in-chain, not an issue of a rest run), and merged or pushed nothing. The next /idd-all of the issue
    removes it (reset without --keep-stopped, and init)."""
    st = the_record(cwd, n)
    if not st or st.get("review") or st.get("in_chain") or st.get("rest_root") not in (None, "none"):
        return False
    kind, r = result_kind(cwd, n)
    return kind == "none" or (kind == "other" and r.get("status") == "stopped" and r.get("push_attempted") is not True)


def reset_files(cwd, n, token, keep_stopped):
    """(the files of issue n that reset removes, what it says about the ones it keeps): the run and the result that are
    there, by the one rule of removal (removable). Asked twice, before reset takes the lock of the issue and under it
    (#761); the second answer is the one that counts."""
    if os.path.lexists(result_path(cwd, n)) and not removable(cwd, n, token):
        # it may record a merge, or it is the merge another session closes: kept, and the run record with it —
        # settling it or closing the issue needs both (r15 #2, #7)
        return [], ("close-stage: reset kept the result and the run of the issue: the result may record a merge "
                    "(merge-unconfirmed), or another session closes the merge it records")
    if push_left_open(cwd, n):   # #583: the only record by which a push that may have landed can be settled
        return [], (f"close-stage: reset kept the result and the run of #{n}: a push was started and it is not known whether it "
                    "landed; close-stage.py run settles it")
    if keep_stopped and stopped_to_resume(cwd, n):
        return [], (f"close-stage: reset kept the run of #{n} and its result: nothing was merged, and the close stage can run "
                    "again for the same commit while the run is not older than 24 hours (counted from its last verify round)")
    return [p for p in (state_path(cwd, n), result_path(cwd, n)) if os.path.lexists(p)], ""


def cmd_reset(argv):
    a = parse(argv, {"--cwd": "value", "--issue": "value", "--rest-token": "value", "--finish": "value",
                     "--keep-stopped": "value", "--run-id": "value"})
    if a is None or not a.get("--cwd") or not os.path.isdir(a["--cwd"]) or not re.match(r"^[0-9]+$", a.get("--issue", "")) \
            or a.get("--finish", "yes") != "yes" or a.get("--keep-stopped", "yes") != "yes":
        return usage("reset needs --cwd <dir> --issue <digits> [--rest-token K] [--run-id R] [--finish yes] [--keep-stopped yes]")
    finish = "--finish" in a   # also the unattended marker: the whole clean-up of the issue, in one command
    cwd, n = os.path.realpath(a["--cwd"]), int(a["--issue"])
    root = rest_root_of(cwd, n)
    try:
        with (rest_lock(root) if root else contextlib.nullcontext()):   # the token and the removal under one lock
            why = displaced_in(cwd, n, a.get("--rest-token"))
            if why:   # the run of the issue belongs to the session that holds the rest run: nothing is removed
                print(f"close-stage: {why} — nothing is removed; end this invocation: no record, no stop, no report", file=sys.stderr)
                return 4
            mine = a.get("--run-id")   # #634: a run that stops removes its own record only
            if mine and os.path.lexists(state_path(a["--cwd"], a["--issue"])) and run_identity(cwd, n)["run_id"] != mine:
                print(f"close-stage: the run state of #{n} is of another /idd-all (this run was {mine}) — nothing is removed",
                      file=sys.stderr)
                return 4
            paths, kept = reset_files(cwd, a["--issue"], a.get("--rest-token"), "--keep-stopped" in a)
            answer = os.path.join(state_dir(cwd), f"idd-all-gate-{a['--issue']}.json")
            if os.path.lexists(answer) or (finish and os.path.isdir(state_dir(cwd))):
                paths.append(None)   # the gate's answer (#639) and the marker are removed below, under the same locks
            if TEST and os.environ.get("IDD_RESET_PAUSE"):   # another run can take the issue over here (#634)
                open(os.environ["IDD_RESET_PAUSE"] + ".checked", "w").close()
                while not os.path.exists(os.environ["IDD_RESET_PAUSE"] + ".go"):
                    time.sleep(0.05)
            if finish and not paths:   # #620: no state folder, but the marker can be in the git directory (#404)
                if os.path.isdir(state_dir(cwd)):   # there now: another run made it, and what is in it is that run's
                    print(f"close-stage: another /idd-all made the state folder of {cwd} meanwhile — nothing is removed", file=sys.stderr)
                    return 4
                clear_marker(cwd)
            if not paths:
                if kept:
                    print(kept, file=sys.stderr)
                return 0           # #602 r2: nothing to delete — no state directory and no lock file are created
            try:
                lock = state_lock(a["--cwd"], a["--issue"])     # #602 r1: a gate holding the lock cannot write it back
                lock.__enter__()
            except (Stop, OSError) as exc:
                if root:   # an issue of a rest run: the clean-up is made under both locks or not at all (r14 #10)
                    print(f"close-stage: reset: the run-state lock could not be taken ({exc}); nothing is removed",
                          file=sys.stderr)
                    return 3
                # #602 r2: a lock that cannot be used must not keep an earlier run's state alive
                print(f"close-stage: reset: the run-state lock could not be taken ({exc}); deleting without it",
                      file=sys.stderr)
                lock = None
            try:
                if mine and os.path.lexists(state_path(a["--cwd"], a["--issue"])) and run_identity(cwd, n)["run_id"] != mine:
                    # #634: looked at again under the lock; another run that came between the two looks keeps its record
                    # and its marker
                    print(f"close-stage: the run state of #{n} is of another /idd-all (this run was {mine}) — nothing is "
                          "removed", file=sys.stderr)
                    return 4
                # #761: decided again under the lock — a close stage that wrote a result since the look above may have
                # merged, and that result is kept
                paths, kept = reset_files(cwd, a["--issue"], a.get("--rest-token"), "--keep-stopped" in a)
                if kept:
                    print(kept, file=sys.stderr)
                for path in paths:
                    if os.path.lexists(path):
                        os.unlink(path)
                if finish or os.path.lexists(answer):   # #639: looked at again under the lock; removed as the gate does (#623)
                    invalidate_gate_answer(a["--cwd"], a["--issue"])
                if finish:   # the marker's own clear (#123)
                    clear_marker(cwd)
            finally:
                if lock is not None:
                    lock.__exit__(None, None, None)
    except Busy as exc:
        print(f"close-stage: {exc} — nothing is removed; end this invocation: no record, no stop, no report", file=sys.stderr)
        return 4
    except (Stop, OSError) as exc:
        print(f"close-stage: reset failed: {exc}", file=sys.stderr)
        return 3
    return 0


# ── handover ───────────────────────────────────────────────────────────────

IDD_CLONE = os.path.join(HERE, "idd-clone.py")
MARKER = "unattended.json"   # the name lib/unattended-state.sh uses


def made_clone_of(cwd, to, n):
    """True when `to` is the top of the clone idd-clone.py made for issue n, and its main folder is the one that holds
    `cwd` (the main working tree itself, or a linked worktree of it)."""
    rc, root, _ = run_cmd([sys.executable, IDD_CLONE, "in-clone", "--cwd", to, "--issue", str(n)])
    root = root.strip("\n")
    if rc != 0 or not root:
        return False
    common = git(cwd, "rev-parse", "--git-common-dir")
    common = os.path.realpath(common if os.path.isabs(common) else os.path.join(cwd, common))
    return same_dir(git(cwd, "rev-parse", "--show-toplevel"), root) \
        or (os.path.basename(common) == ".git" and same_dir(os.path.dirname(common), root))


def left_behind(cwd, to, default):
    """True when the branch `cwd` is on has commits that origin's default branch does not have and the branch of `to`
    does not hold either: the phases after this would verify and push without them."""
    head = git(cwd, "rev-parse", "HEAD")
    if git(cwd, "rev-list", "--count", head, f"^refs/remotes/origin/{default}") == "0":
        return False
    return run_cmd([GIT, "-C", to, "merge-base", "--is-ancestor", head, "HEAD"])[0] != 0


def handover_refused(cwd, to, n, rec, branch):
    """Why the run of issue n at `cwd` cannot go on in its clone `to`, which is on `branch`, or "" (a closed list)."""
    if rest_root_of(cwd, n):
        return "an issue of a rest run stays in the directory rest-queue.py next gave"
    if rec and rec.get("in_chain"):
        return f"the run is part of a chain, whose commits belong on the chain's branch in {cwd}"
    if rec and rec.get("path") == "direct-commit":
        if rec.get("branch") != branch:   # a commit meant for one branch must not be pushed as another
            return f"the run commits directly to {rec.get('branch')}, and the clone is on {branch or 'no branch'}"
    elif not re.match(rf"^idd/{n}(?:-|$)", branch):   # Phase 5 pushes this branch: never the default branch
        return f"the clone is on {branch or 'no branch'}, not on a branch of #{n} (idd/{n}-…)"
    default = (rec or {}).get("default") or git(to, "symbolic-ref", "--short", "refs/remotes/origin/HEAD").split("/", 1)[-1]
    if left_behind(cwd, to, default):
        return f"{cwd} has commits that are neither on origin's default branch nor in the clone, and verify would not see them"
    if not removable(to, n):
        return (f"an earlier run of #{n} left a result in {to} that may record a merge; "
                f"close-stage.py settle-merge --cwd {to} settles it")
    return ""


def cmd_handover(argv):
    a = parse(argv, {"--cwd": "value", "--issue": "value", "--to": "value"})
    if a is None or len(a) != 3 or not os.path.isdir(a["--cwd"]) or not os.path.isdir(a["--to"]) \
            or not re.match(r"^[1-9][0-9]*$", a["--issue"]):
        return usage("handover needs --cwd <dir> --issue <digits> --to <dir>")
    cwd, to, n = os.path.realpath(a["--cwd"]), os.path.realpath(a["--to"]), int(a["--issue"])
    try:
        if same_dir(cwd, to):
            print(json.dumps({"cwd": a["--cwd"], "branch": git(to, "branch", "--show-current"), "run_state": "kept",
                              "left_on": None}, ensure_ascii=False))
            return 0
        why = "" if made_clone_of(cwd, to, n) else f"{to} is neither {cwd} nor the standalone clone made for #{n} from it"
        branch = "" if why else git(to, "branch", "--show-current")
        rec = the_record(cwd, n)
        why = why or handover_refused(cwd, to, n, rec, branch)
        if why:
            print(f"close-stage: handover refused: {why} — nothing is changed", file=sys.stderr)
            return 4
        left_on = git(cwd, "branch", "--show-current")
        with state_lock(to, n):
            for path in (state_path(to, n), result_path(to, n)):   # of an earlier run in this clone
                if os.path.lexists(path):
                    os.unlink(path)
            if rec:
                write_state(to, n, dict(rec, branch=branch, ci_results=state_dir(to)))
        marker = safe_path(os.path.join(state_dir(cwd), MARKER))
        if os.path.isfile(marker):
            with open(marker, encoding="utf-8") as src, \
                    open(safe_path(os.path.join(state_dir(to), MARKER)), "w", encoding="utf-8") as dst:
                dst.write(src.read())
        # only now is anything taken away at the old place: a failure above leaves the run there whole
        if rec:
            with state_lock(cwd, n):
                os.unlink(state_path(cwd, n))
        clear_marker(cwd)
    except (Stop, OSError) as exc:
        print(f"close-stage: handover failed: {exc}", file=sys.stderr)
        return 3
    print(json.dumps({"cwd": to, "branch": branch, "run_state": "moved" if rec else "none", "left_on": left_on or None},
                     ensure_ascii=False))
    return 0


# ── gate ───────────────────────────────────────────────────────────────────


VERIFY_HEADING_RE = re.compile(r"^#{1,6}[ \t]*(?:[^\w\s#]+[ \t]*)?Verify\b")   # an emoji in front of the word still counts


def buried_report(body, n):
    """True when a line of the comment, outside a code fence and not its opening line, is a `## Verify: #N` heading:
    a report posted with text in front of it (#790)."""
    own = re.compile(rf"^ {{0,3}}#{{1,6}}[ \t]*(?:[^\w\s#]+[ \t]*)?Verify: #{n}(?![0-9])")
    if VERIFY_HEADING_RE.match(opening_line(body)):
        return False
    fence = ""
    for line in (body or "").splitlines():
        mark = re.match(r"^ {0,3}(`{3,}|~{3,})(.*)$", line)
        if fence:
            if mark and mark.group(1)[0] == fence[0] and len(mark.group(1)) >= len(fence) and not mark.group(2).strip():
                fence = ""
        elif mark and not (mark.group(1)[0] == "`" and "`" in mark.group(2)):
            fence = mark.group(1)
        elif own.match(line):
            return True
    return False


def latest_report(n, me, since, comments):
    """(the newest verify comment THIS account posted since the run began, why there is none).

    Only this account: anyone else's comment after the run began stops the
    close stage on its own (check_others), so a teammate's report is never
    weighed here. Every verify heading counts when picking the newest, and the
    newest must be the branch-mode `## Verify: #N` report: a PR-mode report or
    its `## Verify (via PR #P)` pointer, posted later by someone running
    /idd-verify --pr with this account, is not read past (r4 #22), nor is a
    comment that holds the heading further down (#790: an older report would be
    judged in its place). Reports older than the run's state are an earlier
    run's (r3 #6; no slack, r4 #8).
    """
    found = [c for c in comments if c.get("login") == me and (since is None or ts(c.get("created_at")) >= since)
             and (VERIFY_HEADING_RE.match(opening_line(c.get("body"))) or buried_report(c.get("body"), n))]
    when = f" since {iso(since)}" if since is not None else ""
    if not found:
        return None, f"no verify report by this account{when}"
    newest = found[-1]
    opening = opening_line(newest.get("body"))
    if re.match(rf"^## Verify: #{n}(?![0-9])", opening):
        return newest, ""
    if VERIFY_HEADING_RE.match(opening):
        return None, f"the newest verify comment by this account{when} is '{opening[:60]}', not a '## Verify: #{n}' report"
    return None, (f"the newest verify report by this account{when} (comment {newest.get('id')}) does not open with "
                  f"'## Verify: #{n}': text stands in front of that heading (only HTML comments may) — post it again without it")


def run_report_ids(n, me, since, comments):
    """The ids of every `## Verify: #N` report this account posted since the run began (#602 r2). A round is a
    report: one that is not in the round record is a round that was not recorded, and the record then undercounts
    the rounds, whatever Phase 4 remembers."""
    own = re.compile(rf"^## Verify: #{n}(?![0-9])")
    return [c.get("id") for c in comments if c.get("login") == me and own.match(opening_line(c.get("body")))
            and (since is None or ts(c.get("created_at")) >= since)]


def judge_report(repo, n, sha, base, since):
    me = session_login()
    comments = issue_comments(repo, n)
    report, why = latest_report(n, me, since, comments)
    if report is None:
        return 2, {"status": "unparseable", "reason": why}
    # A verdict changes only with a new verify round: a report edited after it was posted is not read (r5 #14),
    # nor one a maintainer hid as outdated or off-topic.
    named = {"comment_id": report.get("id"), "verify_url": report.get("html_url")}
    if ts(report.get("updated_at")) != ts(report.get("created_at")):
        return 2, dict(named, status="unparseable", reason="the verify report was edited after it was posted — run verify again")
    if not report.get("node_id"):
        return 2, dict(named, status="unparseable", reason="could not tell whether the verify report is hidden (no node id)")
    if comment_hidden(report):
        return 2, dict(named, status="unparseable", reason="the verify report is hidden on GitHub — a person set it aside")
    html = report.get("body_html")
    if not html:
        return 2, dict(named, status="unparseable", reason="GitHub returned no rendered HTML for the verify report")
    with tempfile.NamedTemporaryFile("w", suffix=".html", delete=False, encoding="utf-8") as fh:
        fh.write(html)
        tmp = fh.name
    try:
        cmd = [sys.executable, "-I", os.path.join(HERE, "verify-gate.py"), "--html-file", tmp, "--expect-sha", sha]
        if base:
            cmd += ["--expect-base", base]
        rc, out, err = run_cmd(cmd)
    finally:
        os.unlink(tmp)
    try:
        result = json.loads(out)
    except ValueError:
        return 2, dict(named, status="unparseable", reason=f"verify-gate.py gave no JSON (exit {rc})")
    result["comment_id"] = report.get("id")
    result["verify_url"] = report.get("html_url")
    result["reports_since"] = run_report_ids(n, me, since, comments)   # #602 r2: the ledger merge_gate checks
    result["report_author"] = report.get("login")
    return (rc if rc in (0, 1, 2) else 2), result


def seat_way(st, gate):
    """How a person can have a round merged that lacks only the cross-model seat, for the reason of the stop; "" for any
    other round: one that is not clean (a Blocking or In-scope fix finding is left, the coverage is not complete), one with
    a stop mode and any In-scope fix finding, severities that were not compared, a finding no decision sets aside; and for a
    run whose merge cannot rest on a decision (accept_request: direct-commit, an issue of a rest run) (#890)."""
    if gate.get("only_quota_gap") is not True or gate.get("status") != "clean" or gate.get("coverage_complete") is not True \
            or gate.get("severity_checked") is not True or (st.get("verify_stop") and gate.get("in_scope")) \
            or gate.get("needs_decision") or gate.get("rejected") \
            or gate.get("max_severity") not in ACCEPT_LIMITS["MEDIUM"] or st.get("path") != "PR" \
            or st.get("rest_root") not in (None, "none"):
        return ""
    return ("; only the cross-model seat is missing, because its quota was used up: a person may decide to merge without that "
            "seat, and the close stage then merges (references/close-stage-rerun.md, #890)")


def gate_stop(rc, gate, way=""):
    """The one predicate every merge and push of a run without a stop mode passes (r6 #1): clean, and nothing
    a person has to settle. A clean result without these fields stops too. `way`: as in settled_stop."""
    if rc != 0:
        raise Stop(f"guardrail 1 (verify gate) — {gate.get('status')}: {gate.get('reason')}")
    settled_stop(gate, way)


def settled_stop(gate, way=""):
    """Nothing in the report that a person has to settle (shared by the clean merge and the stop-mode merge). `way`: what
    seat_way says, for the reason of a degraded round."""
    for field in ("rejected", "high_follow_up", "process_gaps", "needs_decision"):
        if field not in gate or gate[field] is None:
            raise Stop(f"guardrail 1 (verify gate) — the gate did not report {field}")
    if gate["needs_decision"]:   # #676
        raise Stop(f"guardrail 1 (verify gate) — {waiting_rows(gate)} of the report waits for a maintainer's decision")
    if gate["rejected"]:
        raise Stop(f"guardrail 1 (verify gate) — the report marks {gate['rejected']} finding(s) Rejected: the run judged "
                   "a reviewer wrong about its own code; a person decides whether they stand")
    if gate["high_follow_up"]:
        raise Stop(f"guardrail 1 (verify gate) — {gate['high_follow_up']} serious finding(s) filed as Follow-up; "
                   "a person agrees before they are left for later")
    if gate["process_gaps"]:
        raise Stop("guardrail 1 (verify gate) — the verify ran degraded (a reviewer or the cross-model pass is missing); "
                   "a person reviews this one" + way)
    # #632, #537: written by verify-round.py check, not by the coordinator. A report without it, or one whose
    # severities were not compared, is not read as complete.
    if gate.get("cross_model") != "completed":
        raise Stop("guardrail 1 (verify gate) — the report has no readable 'Round check:' line (verify-round.py check "
                   "writes it before the report is posted), so nothing says the cross-model pass completed")
    if gate.get("severity_checked") is not True:
        raise Stop("guardrail 1 (verify gate) — the report's severities were not compared with what the reviewers "
                   "returned; a person compares them")


def settled(gate):
    """`settled` in the gate's answer: clean, and nothing a person has to settle. keep-commits.sh asks for it."""
    try:
        settled_stop(gate)
    except Stop:
        return False
    return gate.get("status") == "clean"


def run_since(cwd, n):
    return run_identity(cwd, n)["created_at"]


def run_identity(cwd, n):
    """The run a gate reads for: its start time and its run_id (#602), both None when there is no readable record."""
    try:
        with open(state_path(cwd, n), encoding="utf-8") as fh:
            st = json.load(fh)
        return {"created_at": parse_iso(st["created_at"]), "run_id": st.get("run_id")}
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return {"created_at": None, "run_id": None}


RUN_ID_RE = re.compile(r"^[0-9a-f]{16}$")


def other_run(a, found):
    """Why the record on disk is not the run the call names with --run-id, or "" (no --run-id: not asked). `found` is the
    run_id of the one read the caller goes on with (None: no record): a second look could meet another record. Another
    /idd-all that started between two rounds wrote a record of its own, and this run's rounds do not go into it (#618)."""
    if "--run-id" not in a or found == a["--run-id"]:
        return ""
    return ("another /idd-all replaced the run state of this run" if found else "the run state of this run is gone") \
        + f" (run {a['--run-id']}); nothing is read or recorded for it"


def cmd_gate(argv):
    a = parse(argv, {"--cwd": "value", "--repo": "value", "--issue": "value", "--sha": "value", "--base": "value",
                     "--run-id": "value", "--read-only": "value", "--write-answer": "value", "--rest-token": "value"})
    if a is None or not common_ok(a) or not SHA_RE.match(a.get("--sha", "")) \
            or ("--base" in a and not SHA_RE.match(a["--base"])) or a.get("--read-only", "yes") != "yes" \
            or a.get("--write-answer", "yes") != "yes" or not RUN_ID_RE.match(a.get("--run-id", "0" * 16)):
        # #623 r4: refused arguments write no answer, but the previous round's must not be read as this one's. An
        # empty value makes parse() refuse the whole line, so the three flags this needs are read on their own.
        # r5: in flag/value pairs, as parse() reads them, so a value is never taken for a flag; a flag given twice
        # with the same value is one, with two values it is ambiguous and not used
        seen = {}
        for i in range(0, len(argv) - 1, 2):
            if argv[i] in ("--cwd", "--issue", "--write-answer", "--rest-token"):
                seen.setdefault(argv[i], set()).add(argv[i + 1])
        one = {k: next(iter(v)) for k, v in seen.items() if len(v) == 1}
        if one.get("--write-answer") == "yes" and one.get("--cwd") and os.path.isdir(one["--cwd"]) \
                and re.match(r"^[0-9]+$", one.get("--issue", "")):
            try:   # an issue of a rest run: only with the token of the run, under its lock (#478)
                with rest_write(os.path.realpath(one["--cwd"]), one["--issue"], one.get("--rest-token")):
                    invalidate_gate_answer(one["--cwd"], one["--issue"])
            except Stop as exc:
                print(f"close-stage: the previous gate answer is left as it is: {exc}", file=sys.stderr)
        return usage("gate needs --cwd --repo --issue and --sha (40 lowercase hex digits), optionally --base, "
                     "--run-id <16 hex digits>, --read-only yes and --write-answer yes")
    try:
        ident = run_identity(a["--cwd"], a["--issue"])   # the run this gate reads for; the record is written for it only
    except Stop:   # a path the stage refuses: said below, as an unparseable answer
        ident = None
    why = other_run(a, ident["run_id"] if ident else None)
    if why:   # before the answer file is touched: it belongs to the other run by now
        print(json.dumps({"status": "unparseable", "reason": why, "replaced": True, "settled": False}, ensure_ascii=False))
        return 2
    if "--write-answer" in a:     # #623 r19: the previous answer goes before the report is read, so a gate that ends
        try:                      # before its write (interrupted, killed) leaves none
            with rest_write(os.path.realpath(a["--cwd"]), a["--issue"], a.get("--rest-token")):   # an issue of a rest run (#478)
                invalidate_gate_answer(a["--cwd"], a["--issue"])
        except Stop as exc:
            print(f"close-stage: the previous gate answer is left as it is: {exc}", file=sys.stderr)
    since = run_id = None
    try:
        ident = ident or run_identity(a["--cwd"], a["--issue"])
        since, run_id = ident["created_at"], ident["run_id"]
        rc, result = judge_report(a["--repo"], a["--issue"], a["--sha"], a.get("--base"), since)
    except Stop as exc:
        rc, result = 2, {"status": "unparseable", "reason": str(exc)}
    except Exception as exc:  # fail closed: any surprise is unparseable, never "not clean"
        rc, result = 2, {"status": "unparseable", "reason": f"internal error: {exc.__class__.__name__}: {exc}"}
    try:
        # --read-only (Phase 5's PR body, verify r3 #1): judge, but leave the round record as Phase 4 left it
        if "--read-only" not in a:
            with rest_write(os.path.realpath(a["--cwd"]), a["--issue"], a.get("--rest-token")):   # an issue of a rest run (#478)
                record_round(a["--cwd"], a["--repo"], a["--issue"], result, a["--sha"], since, run_id)
    except Exception as exc:  # fail closed: a round that was not recorded must not read as a judged round
        rc, result = 2, {"status": "unparseable", "reason": f"the round record could not be written: "
                         f"{exc.__class__.__name__}: {exc}", "comment_id": result.get("comment_id")}
        if isinstance(exc, Replaced):
            result["replaced"] = True     # #602 r1: Phase 4 stops; this is not a write that failed
    result["settled"] = settled(result)
    if "--write-answer" in a:             # #623: the Phase 4 gate block, for its next block
        try:
            with rest_write(os.path.realpath(a["--cwd"]), a["--issue"], a.get("--rest-token")):   # an issue of a rest run (#478)
                write_gate_answer(a["--cwd"], a["--issue"], result)
        except Stop as exc:   # a session that was taken over writes no answer: its next block reads none and stops
            print(f"close-stage: the gate's answer was not written for the next block: {exc}", file=sys.stderr)
    print(json.dumps(result, ensure_ascii=False))
    return rc


def write_state(cwd, n, st):
    """Replace the run state in one step: a crash halfway leaves the old record, never half of a new one.
    The temporary file is created exclusively (mkstemp), so a planted symlink is never written through."""
    path = state_path(cwd, n)
    fd, tmp = tempfile.mkstemp(prefix=os.path.basename(path) + ".", suffix=".tmp", dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(st, fh, ensure_ascii=False)
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def read_state(cwd, repo, n):
    """The run state as a dict with list-valued `rounds` and `attempts`, or Stop. One reader for gate, next and run."""
    try:
        with open(state_path(cwd, n), encoding="utf-8") as fh:
            st = json.load(fh)
    except OSError:
        raise Stop("no run state for this issue")
    except ValueError:
        raise Stop("the run state is not valid JSON")
    if not isinstance(st, dict):
        raise Stop("the run state is not a JSON object")
    if st.get("repo") != repo or str(st.get("issue")) != str(n):
        raise Stop("the run state names another repo or issue")
    for key in ("rounds", "attempts", "fix_answers"):
        if not isinstance(st.get(key) or [], list) or not all(isinstance(r, dict) for r in st.get(key) or []):
            raise Stop(f"the run state's {key} is not a list of records")
    # #602: a missing verify_stop is not "no stop mode" — init has always written it; without it the record is unusable
    if "verify_stop" not in st:
        raise Stop("the run state has no verify_stop field (written by an older close-stage, or edited); rerun /idd-all")
    if st["verify_stop"] is not None and st["verify_stop"] not in MODES:
        raise Stop(f"the run state's verify_stop is {st['verify_stop']!r}, not null or one of {', '.join(MODES)}")
    return st


def record_round(cwd, repo, n, result, sha, since=None, run_id=None):
    """#595/#591: the latest gate result; one attempt per verify round — a new commit, or a new report on the same
    commit (a round whose report is missing or unreadable still counts); and one round per verify report this run
    has not read yet. An unparseable
    report's counts are not kept. No run state (gate run outside /idd-all): nothing is recorded."""
    if not os.path.exists(state_path(cwd, n)):
        if since is not None:   # #602 r2: the record this gate read for was deleted (a reset by another /idd-all)
            raise Replaced("the run state this gate read for is gone; the result is not recorded")
        return
    with state_lock(cwd, n):
        _record_round_locked(cwd, repo, n, result, sha, since, run_id)


def _record_round_locked(cwd, repo, n, result, sha, since, run_id):
    if not os.path.exists(state_path(cwd, n)) and since is not None:
        raise Replaced("the run state this gate read for is gone; the result is not recorded")
    st = read_state(cwd, repo, n)
    # The report was picked with this run's start time (`since`). If another /idd-all replaced the run state while the
    # gate was reading (or there was none then), the result belongs to no round of this run (verify r4 #1). The check
    # and the write below hold the same lock as init, and the run_id tells two runs started in the same second apart
    # (#602).
    try:
        created = parse_iso(st["created_at"])
    except (KeyError, ValueError, TypeError):
        created = None
    if since is None or created != since or st.get("run_id") != run_id:
        raise Replaced("the run state was replaced while the gate was reading; the result is not recorded")
    rid = result.get("comment_id")
    rounds, attempts = list(st.get("rounds") or []), list(st.get("attempts") or [])
    at = iso(now())
    judged = judged_now = result.get("status") != "unparseable"
    # #607 r4: the latest read is what next answered from; before it is replaced, a line it left incomplete (a value it
    # does not carry, as from a gate before #607, included) goes into the round of its report, as a re-read would, so
    # the comparison next made stays (an unparseable read is not folded: next stopped on it)
    prev = st.get("last_gate") or {}
    if prev.get("report_id") is not None and prev.get("status") != "unparseable":
        for k, r in enumerate(rounds):
            if r.get("report_id") == prev["report_id"]:
                rounds[k] = dict(r, **{field: r.get(field) is True and prev.get(field) is True
                                       for field in ("coverage_complete", "reviewers_complete")})
    # #607 r1: the latest read carries the two lines too, so next sees a report read again with a line now incomplete
    st["last_gate"] = {"status": result.get("status"), "report_id": rid, "sha": sha, "reason": result.get("reason"),
                       "coverage_complete": result.get("coverage_complete") if judged else None,
                       "reviewers_complete": result.get("reviewers_complete") if judged else None,
                       # #607 r8: and its Rejected count, which a read of the same report again can add
                       "rejected": result.get("rejected") if judged else None,
                       "needs_decision": result.get("needs_decision") if judged else None,   # #676
                       "needs_decision_rows": result.get("needs_decision_rows") if judged else None, "at": at}
    seen = [r.get("report_id") for r in rounds]
    # An attempt is a verify round: a new commit, or on the same commit a report id (or no report id: the round's
    # report is missing or could not be fetched, verify r2 #2) not read on it before. A fix pass that made no
    # commit still counts, so the limit holds; reading the same result again on the same commit adds nothing.
    on_sha = [a.get("report_id") for a in attempts if a.get("sha") == sha]
    if not attempts or attempts[-1].get("sha") != sha or rid not in on_sha:
        attempts.append({"sha": sha, "report_id": rid, "at": at})
    if rid is not None and rid not in seen:
        rounds.append({"round": len(rounds) + 1, "sha": sha, "status": result.get("status"),
                       "blocking": result.get("blocking") if judged else None,
                       "in_scope": result.get("in_scope") if judged else None,
                       "low_in_scope": result.get("low_in_scope") if judged else None,
                       "loop": result.get("loop") if judged else None,   # #782: what next reads to ask for the spec first
                       "high_in_scope": result.get("high_in_scope") if judged else None,
                       "rejected": result.get("rejected") if judged else None,
                       "needs_decision": result.get("needs_decision") if judged else None,
                       "needs_decision_rows": result.get("needs_decision_rows") if judged else None,
                       # #607: next counts an incomplete coverage line and a degraded verify as merge_gate does
                       "coverage_complete": result.get("coverage_complete") if judged else None,
                       "reviewers_complete": result.get("reviewers_complete") if judged else None,
                       "report_id": rid, "at": at})
        seen.append(rid)
    elif rid is not None and judged_now:
        # #607 r3: the same report read again adds no round, but a line it now finds incomplete stays incomplete in
        # that round's record (complete only while every read of the report says so), so later rounds compare against
        # it; the round's counts are not changed. r5: an unparseable read finds nothing about either line and leaves
        # the record as it was; it is only the latest gate result, on which next stops
        k = seen.index(rid)
        rounds[k] = dict(rounds[k], **{field: rounds[k].get(field) is True and (judged_now and result.get(field) is True)
                                       for field in ("coverage_complete", "reviewers_complete")})
    st["rounds"], st["attempts"] = rounds, attempts
    if rid is not None:
        result["round"] = seen.index(rid) + 1
    result["attempt"] = len(attempts)
    write_state(cwd, n, st)


# ── next ───────────────────────────────────────────────────────────────────

def cmd_next(argv):
    a = parse(argv, {"--cwd": "value", "--repo": "value", "--issue": "value", "--read-only": "value", "--rest-token": "value",
                     "--run-id": "value"})
    if a is None or not common_ok(a) or a.get("--read-only", "yes") != "yes" or not RUN_ID_RE.match(a.get("--run-id", "0" * 16)):
        return usage("next needs --cwd <dir> --repo owner/repo --issue <digits>, optionally --run-id <16 hex digits> and --read-only yes")
    unknown = {"decision": "stop", "merge": False, "mode": None, "rounds": [], "decided": False}
    try:
        try:
            st = read_state(a["--cwd"], a["--repo"], a["--issue"])
            why = other_run(a, st.get("run_id"))
        except Stop:
            why = other_run(a, None) if not os.path.lexists(state_path(a["--cwd"], a["--issue"])) else ""
            if not why:
                raise
        if why:
            raise Replaced(why)
        answer = decide(st)
        if answer["decision"] == "fix" and "--read-only" not in a:
            # Remember the result this fix answer is about: asked again with no new report or commit, it is a stop.
            # Not recorded means no fix: a loop whose stop cannot be guaranteed does not run another round.
            try:
                with rest_write(os.path.realpath(a["--cwd"]), a["--issue"], a.get("--rest-token")):   # an issue of a rest run (#478)
                    with state_lock(a["--cwd"], a["--issue"]):   # #602: re-read under the lock; a replaced run is not written
                        if not os.path.exists(state_path(a["--cwd"], a["--issue"])):
                            raise Replaced("the run state was deleted while next was deciding")
                        now_st = read_state(a["--cwd"], a["--repo"], a["--issue"])
                        if (now_st.get("run_id"), now_st.get("created_at")) != (st.get("run_id"), st.get("created_at")):
                            raise Replaced("the run state was replaced while next was deciding")
                        now_st["fix_answers"] = list(now_st.get("fix_answers") or []) + [
                            dict(fix_key(st), **({"spec_first": True} if answer.get("spec_first") else {}))]   # #782
                        write_state(a["--cwd"], a["--issue"], now_st)
            except Exception as exc:
                answer = dict(answer, decision="stop", merge=False, decided=False,
                              reason=f"the fix answer could not be recorded ({exc.__class__.__name__}: {exc})")
                if isinstance(exc, Replaced):
                    answer["replaced"] = True
    except Replaced as exc:
        answer = dict(unknown, reason=str(exc), replaced=True)
    except Stop as exc:
        answer = dict(unknown, reason=f"no readable run state: {exc}")
    except Exception as exc:  # fail closed: a surprise is a stop without a merge, never "fix"
        answer = dict(unknown, reason=f"internal error: {exc.__class__.__name__}: {exc}")
    decided = answer.pop("decided", True)
    answer["decided"] = bool(decided)   # #602: printed too, so Phase 4 can take its fallback without the exit code
    print(json.dumps(answer, ensure_ascii=False))
    return 0 if decided else 3


def ledger_check(gate, rounds):
    """#602 r2: every verify report of this run is a round of the record. One that is not is a round the gate could
    not record, so the record undercounts the rounds: such a run is not merged, with or without a stop mode, also
    when only one read of the gate failed and a later one passed (#620: the limit of rounds cannot be shown to have
    held; a person merges, or runs the command again). Run after the checks on the newest report, which name the more
    specific cause."""
    ids = gate.get("reports_since")
    if not isinstance(ids, list):
        raise Stop("guardrail 1 (verify rounds) — the gate did not list this run's verify reports")
    missing = [i for i in ids if i not in [r.get("report_id") for r in rounds]]
    if missing:
        raise Stop(f"guardrail 1 (verify rounds) — {len(missing)} verify report(s) of this run are not in the round "
                   "record: a round was not recorded, so the rounds cannot be counted — not merging")


# Severities a person can name as the limit of --accept-report (a closed list), each with what it lets through.
ACCEPT_LIMITS = {"LOW": {"NONE", "INFO", "P3", "LOW"}, "MEDIUM": {"NONE", "INFO", "P3", "LOW", "P2", "MEDIUM"}}


def unattended_here(cwd):
    """Whether an unattended run is going on at `cwd`; also True when it could not be told."""
    rc, _, _ = run_cmd(["bash", "-c", '. "$1" && is_unattended "$2"', "close-stage", UNATTENDED_SH, cwd])
    return rc != 1


def quota_seat(cwd, commit, report, what):
    """What the probe said, when verify-round.py recorded here that this report of this commit lacks only its cross-model
    seat, for its quota (#890). Stop otherwise: what the report itself says of it is no proof."""
    try:
        return quotaseat.read(cwd, commit, report.get("body") or "")
    except ValueError as exc:
        raise Stop(f"{what}: a merge without the cross-model seat needs the record that its quota was used up: {exc}")


def check_decider(decision):
    """Stop unless the Decision comment is one that can approve a merge (#890): by the account of a person (never a GitHub
    App), which may write to the repository or is the one this run uses. The rule is lib/commentauthor.py."""
    where = f"--accept-report: the Decision comment {decision.get('html_url')}"
    if decision.get("type") != "User":
        raise Stop(f"{where} is not by a person: {decision.get('login') or 'an unknown account'} is a GitHub App, or GitHub does "
                   "not say what it is")
    if not commentauthor.Rule(session_login).counts(decision):
        raise Stop(f"{where} is by {decision.get('login') or 'an unknown account'}, who cannot write to the repository and is not "
                   "the account of this run")


def accept_request(cwd, n, st, a, comments):
    """What --accept-report asks for, once a person's decision stands behind it (#641); Stop otherwise. A run that nobody
    attends cannot use it: its marker is there. The decision is on the issue: the newest Decision comment after the report
    approves the merge of this report and commit (approval_of). Asked when the stage starts and again right before the
    merge, so an approval that was deleted, edited or taken back meanwhile does not count."""
    rid, limit = int(a["--accept-report"]), a["--max-severity"]
    if unattended_here(cwd):
        raise Stop("--accept-report: an unattended run is going on here (its marker is set, or cannot be read) — only a person "
                   "who is there can merge a round by their decision")
    if st.get("path") != "PR" or st.get("rest_root") not in (None, "none"):
        raise Stop("--accept-report merges the pull request of a run that names its issue; this run has none")
    report = next((c for c in comments if c.get("id") == rid), None)
    if report is None:
        raise Stop(f"--accept-report: comment {rid} is not on the issue")
    said = [c for c in comments if is_decision(c) and ts(c.get("created_at")) > ts(report.get("created_at"))]
    if not said:
        raise Stop(f"--accept-report: no Decision comment was posted after report {rid}, so nothing says that a person decided to "
                   "merge it")
    # The newest one decides, whoever wrote it: a later Decision without the line takes the approval back, and one by an
    # account that cannot decide does not leave the approval before it standing.
    check_decider(said[-1])
    found = dict(approval_of(said[-1], report), max_severity=limit)
    if "without_cross_model" in found:
        found["without_cross_model"] = quota_seat(cwd, found["commit"], report, "--accept-report")
    return found


APPROVAL_LABEL = "Merge decision"
WITHOUT_SEAT = "without the cross-model seat (its quota was used up)"   # #890: the end of the line that names that gap
APPROVAL_RE = re.compile(r"^Merge decision\s*[:：]\s*merge verify report (\S+) of commit ([0-9a-f]{40})"
                         rf"( {re.escape(WITHOUT_SEAT)})?$")


def approval_of(decision, report):
    """The approval a Decision comment states (#641): exactly one line of its own that opens with bold `Merge decision`, in
    the one form approval-line prints, naming this report (its id or its address), the full commit and the merge; and the
    words of the person, quoted. The line can also end in WITHOUT_SEAT (#890), and the answer then has
    `without_cross_model`. Stop when anything of it is missing, or the comment was edited or hidden."""
    where = f"--accept-report: the Decision comment {decision.get('html_url')}"
    if decision.get("updated_at") != decision.get("created_at"):
        raise Stop(f"{where} was edited after it was posted — record the decision again")
    if comment_hidden(decision):
        raise Stop(f"{where} is hidden on GitHub")
    body = (decision.get("body") or "").splitlines()
    at = next((k for k, l in enumerate(body) if re.match(r">[ \t]*\*\*Original", l)), len(body))
    quote = []
    for line in body[at:]:
        if not line.startswith(">"):
            break
        quote.append(line[1:])
    words = re.sub(r"\*\*Original[^*]*\*\*\s*(?:[(（][^)）]*[)）])?\s*[:：]?", "", " ".join(quote))
    if not re.search(r"\w", words.replace("{quote}", "")):
        raise Stop(f"{where} quotes no words of the person who decided (the `> **Original**` line)")
    lines = [(rendered.line_text(run), top) for _, run, top in rendered.lines(html_root(decision.get("body_html"), decision.get("body")))
             if (rendered.opening_strong(run) or "").rstrip(":： ").lower() == APPROVAL_LABEL.lower()]
    if len(lines) != 1:
        raise Stop(f"{where} has {len(lines)} '{APPROVAL_LABEL}' lines, not the one that approves the merge (approval-line prints it)")
    said = APPROVAL_RE.match(lines[0][0])
    if not said or not lines[0][1]:
        raise Stop(f"{where}: its '{APPROVAL_LABEL}' line does not read: {lines[0][0][:120]}")
    if said.group(1) not in (str(report.get("id")), report.get("html_url")):
        raise Stop(f"{where} names report {said.group(1)[:120]}, not {report.get('id')}")
    return {"report": report["id"], "commit": said.group(2), "decision": decision.get("html_url"), "decision_id": decision.get("id"),
            **({"without_cross_model": True} if said.group(3) else {})}


def cmd_approval_line(argv):
    """approval-line --repo O/R --issue N --report ID: print the line with which a Decision comment approves the merge of
    that verify report. It reads the commit from the report, so that nobody copies it by hand; it decides nothing.
    --without-cross-model yes --cwd C: the line that goes without the cross-model seat, where `run` could take it (#890)."""
    a = parse(argv, {"--repo": "value", "--issue": "value", "--report": "value", "--without-cross-model": "value", "--cwd": "value"})
    if a is None or not {"--repo", "--issue", "--report"} <= set(a) or a.get("--without-cross-model", "yes") != "yes" \
            or ("--without-cross-model" in a) != ("--cwd" in a) or not REPO_RE.match(a["--repo"]) or not re.match(r"^[0-9]+$", a["--issue"]) \
            or not re.match(r"^[0-9]+$", a["--report"]):
        return usage("approval-line needs --repo owner/repo --issue <digits> --report <comment id>, and --without-cross-model yes "
                     "only with --cwd <dir>")
    if "--cwd" in a and cloudsession.is_cloud():   # as `run`, which merges nothing there (#416)
        print(f"close-stage: {cloudsession.NO_MERGE}", file=sys.stderr)
        return 3
    try:
        report = next((c for c in issue_comments(a["--repo"], a["--issue"]) if str(c.get("id")) == a["--report"]), None)
        if report is None or not re.match(rf"^## Verify: #{a['--issue']}(?![0-9])", opening_line(report.get("body"))):
            raise Stop(f"comment {a['--report']} is not a verify report of #{a['--issue']}")
        texts = [rendered.line_text(run) for _, run, _ in rendered.lines(html_root(report.get("body_html"), report.get("body")))
                 if (rendered.leading_strong(run) or "") == "Reviewed"]
        found = [m.group(1) for m in (re.match(r"^Reviewed\s*[:：]\s*(?:[0-9a-f]+\.\.)?([0-9a-f]{40})$", x) for x in texts) if m]
        if len(texts) != 1 or len(found) != 1:
            raise Stop("the report names no single full commit in its **Reviewed** line")
        if "--cwd" in a:
            if unattended_here(a["--cwd"]):
                raise Stop("an unattended run is going on here, or it cannot be told: only a person decides to merge without the "
                           "cross-model seat")
            quota_seat(a["--cwd"], found[0], report, "approval-line")
    except Stop as exc:
        print(f"close-stage: {exc}", file=sys.stderr)
        return 3
    print(f"**{APPROVAL_LABEL}**: merge verify report `{a['--report']}` of commit `{found[0]}`"
          + (f" {WITHOUT_SEAT}" if "--cwd" in a else ""))
    return 0


def accepted_gate(st, rc, gate, sha, accept):
    """Guardrail 1 for a round a person decided to merge (#641). Set aside are only these rules (a closed list), and the
    ones that would have stopped this merge are returned in words: the answer of the loop for the round (the stop mode's
    answer, or the clean verdict and the two-round limit), the fix answer `next` gave for it, the coverage line, and, when
    the decision names it, the gap of the cross-model seat whose quota was used up (#890). Every other rule of merge_gate
    and settled_stop stands."""
    if rc == 2:
        raise Stop(f"guardrail 1 (verify gate) — unparseable: {gate.get('reason')}")
    if gate.get("comment_id") != accept["report"]:
        raise Stop(f"guardrail 1 (verify gate) — report {accept['report']} is not the newest verify report of this run "
                   f"({gate.get('comment_id')} is)")
    if accept["commit"] != sha:
        raise Stop(f"guardrail 1 (verify gate) — the decision names commit {accept['commit'][:12]}, and the commit to merge is {sha[:12]}")
    if gate.get("max_severity") not in ACCEPT_LIMITS[accept["max_severity"]]:
        raise Stop(f"guardrail 1 (verify gate) — the report has a finding of severity {gate.get('max_severity')}, above "
                   f"{accept['max_severity']}, the limit of the decision")
    rounds = st.get("rounds") or []
    if not rounds or rounds[-1].get("report_id") != gate.get("comment_id") or rounds[-1].get("sha") != sha:
        raise Stop("guardrail 1 (verify rounds) — the newest verify report is not the last round of the record; run "
                   "close-stage.py gate again")
    ledger_check(gate, rounds)
    aside = []
    if accept.get("without_cross_model"):
        # accept_request found the record of verify-round.py for this report and commit; the gate says there is no other gap
        if gate.get("only_quota_gap") is not True:
            raise Stop("guardrail 1 (verify gate) — the decision goes without the cross-model seat, and the report shows another "
                       "gap as well, or does not say that this seat is missing for its quota")
        aside.append("the missing cross-model seat (its quota was used up)")
        gate = dict(gate, process_gaps=False, cross_model="completed", reviewers_complete=True)   # that one gap, and no other field
    elif gate.get("only_quota_gap") is True:
        raise Stop("guardrail 1 (verify gate) — the verify ran without the cross-model seat (its quota was used up), and the "
                   "decision does not say that the merge goes without it: its line comes from approval-line "
                   "--without-cross-model yes")
    settled_stop(gate)
    if gate.get("reviewers_complete") is not True:
        raise Stop("guardrail 1 (verify gate) — the report lacks a complete reviewers line (X / X reviewers completed)")
    if answered_fix(st, {"sha": sha, "report_id": gate.get("comment_id")}):
        aside.append("the fix answer next gave for this report")
    answer = _loop_answer(st)
    if not answer["merge"]:
        aside.append(f"the answer of the verify loop ({answer['reason']})")
    if gate.get("coverage_complete") is not True:
        aside.append("the coverage line")
    return aside


def _loop_answer(st):
    """What `next` would say of the newest round if it had not been asked yet."""
    return decide(dict(st, fix_answers=[]))


def merge_gate(st, rc, gate, sha, accept=None):
    """Guardrail 1 for every merge and push. `accept`: a person decided to merge this round (accepted_gate). Without a stop mode: a clean round, and no more than 2 recorded
    rounds when unattended (#591). With one (#595): the newest report is the round `next` judged, and its
    answer is stop with a merge."""
    if accept:
        accept["set_aside"] = accepted_gate(st, rc, gate, sha, accept)
        return
    if st.get("cross_model_quota") is True:   # #629: written by init; only a person's recorded decision merges such a run
        raise Stop("guardrail 1 (cross-model seat) — the quota of the cross-model seat was used up when this run started: "
                   "the run opens the pull request and does not merge by itself" + seat_way(st, gate))
    mode = st.get("verify_stop")
    rounds = st.get("rounds") or []
    # A result `next` answered with fix is never merged as it stands (verify r2 #3), with or without a stop mode.
    if answered_fix(st, {"sha": sha, "report_id": gate.get("comment_id")}):
        raise Stop("guardrail 1 (verify rounds) — next gave a fix answer for this report on this commit, and no new "
                   "commit or report followed it")
    if mode is None:
        gate_stop(rc, gate, seat_way(st, gate))
        if gate.get("comment_id") not in [r.get("report_id") for r in rounds]:   # an empty record too
            raise Stop("guardrail 1 (verify rounds) — the newest verify report was never judged in Phase 4 "
                       "(it is not in the round record)")
        attempts = st.get("attempts") or []
        # every round the gate recorded is also an attempt: fewer attempts than rounds is a record that cannot be
        # counted (verify r3 #2), never "no rounds yet"
        if not attempts or len(attempts) < len(rounds):
            raise Stop(f"guardrail 1 (verify rounds) — the round record is inconsistent ({len(rounds)} round(s), "
                       f"{len(attempts)} attempt(s)); the verify rounds cannot be counted")
        if st.get("interaction") == "unattended" and len(attempts) > 2:
            raise Stop(f"guardrail 1 (verify rounds) — {len(attempts)} verify rounds are recorded and a run without a stop "
                       "mode allows 2 verify rounds; a person reviews the fixes after the second")
        ledger_check(gate, rounds)
        return
    if rc == 2:
        raise Stop(f"guardrail 1 (verify gate) — unparseable: {gate.get('reason')}")
    if not rounds or rounds[-1].get("report_id") != gate.get("comment_id") or rounds[-1].get("sha") != sha:
        raise Stop(f"guardrail 1 (stop mode {mode}) — the newest verify report is not the round the stop mode judged; "
                   "run close-stage.py gate and next again")
    ledger_check(gate, rounds)
    # The table is applied to the counts the gate just re-read, not only to the record (verify r2 #1).
    for field in ("blocking", "in_scope", "low_in_scope"):
        if rounds[-1].get(field) != gate.get(field):
            raise Stop(f"guardrail 1 (stop mode {mode}) — the round record's {field} ({rounds[-1].get(field)}) does not "
                       f"match the report the close stage re-read ({gate.get(field)}); run close-stage.py gate and next again")
    answer = decide(st)
    if answer["decision"] != "stop" or not answer["merge"]:
        raise Stop(f"guardrail 1 (stop mode {mode}) — {answer['reason']}; the stop mode does not merge this round "
                   f"(answer: {answer['decision']})" + (seat_way(st, gate) if answer["decision"] == "stop" else ""))
    settled_stop(gate)
    # A serious In-scope fix finding is not left behind by a merge (verify round 1 #1): the close stage checks it
    # itself, whatever Phase 4 did about security findings.
    high = gate.get("high_in_scope")
    if not isinstance(high, int) or high:
        left = "an unknown number of" if not isinstance(high, int) else str(high)
        raise Stop(f"guardrail 1 (stop mode {mode}) — the report leaves {left} In-scope fix finding(s) of severity "
                   "CRITICAL, HIGH, P0 or P1; a stop mode merges only when none is left")
    # The clean merge requires a complete coverage line and reviewers line; verify-gate reads them for every verdict.
    for field, what in (("coverage_complete", "a complete coverage line (X / X requirements addressed)"),
                        ("reviewers_complete", "a complete reviewers line (X / X reviewers completed)")):
        if gate.get(field) is not True:
            raise Stop(f"guardrail 1 (stop mode {mode}) — the report lacks {what}; a merge needs it as a clean one does")


# ── run: shared checks ─────────────────────────────────────────────────────

def check_age(st, n):
    """Stop when the run is too old to merge or push for (#576). Asked when the stage starts and again right before the
    merge or the push: the CI wait in between can last an hour and more."""
    try:
        created = last = parse_iso(st["created_at"])
    except (KeyError, ValueError, TypeError):
        raise Stop("the run state has no readable creation time — not merging")
    # A run can be long (several verify rounds, a wait for a person), so its age counts from the last verify round it
    # recorded (#595 for stop modes, #576 for every run). What came after the run began is still read from its start.
    if st.get("rounds"):
        try:
            last = parse_iso(st["rounds"][-1]["at"])
        except (KeyError, ValueError, TypeError):
            raise Stop("the run state has no readable time for its last verify round — not merging")
    again = f"run the same /idd-all command for #{n} again, with the flags you used"
    # A run without a stop mode has two rounds at most: one created this long ago is an earlier run's record that a
    # gate call touched.
    if not st.get("verify_stop") and now() - created > RUN_MAX:
        raise Stop(f"the run state is older than 7 days (an earlier run's) — not merging; {again}")
    age = now() - last
    if age > STATE_TTL or age < -300:
        raise Stop(f"the run state is older than 24 hours (an earlier run's) — not merging; {again}")


def before_landing(cwd, repo, n, st, sha, partial):
    """The last look at the run itself, right before the merge or the push: its record is still this run's, it is not too
    old by now, and no failure of CI on this commit was recorded since this call looked (#517)."""
    cur = read_state(cwd, repo, n)
    if (cur.get("run_id"), cur.get("created_at")) != (st.get("run_id"), st.get("created_at")):
        raise Stop("the run state was replaced while the close stage ran — not merging or pushing")
    check_age(cur, n)
    question_guard(cur, n)   # again: a person can have answered while CI ran (#918)
    if ci_failed(cur, sha) != (partial.get("ci_earlier_failures") or []):
        partial["rerun"] = "person"
        raise Stop(f"guardrail 2 (CI) — a failure of {sha[:7]} was recorded while the close stage ran; it is run again only when "
                   "a person asks for it (close-stage.py run --retry yes)")


def load_state(cwd, repo, n):
    try:
        st = read_state(cwd, repo, n)
    except Stop as exc:
        raise Stop(f"{exc} (Step 0.7 records the run's flags) — not merging")
    check_age(st, n)
    return st


def check_origin(cwd, repo):
    """Every fetch and push URL of origin must be github.com/<repo> (ghread.origin_mismatch, the one check of both
    helpers)."""
    urls = git(cwd, "remote", "get-url", "--all", "origin").splitlines() \
        + git(cwd, "remote", "get-url", "--push", "--all", "origin").splitlines()
    bad = origin_mismatch(urls, repo)
    if bad:
        url, why = bad
        raise Stop(f"origin URL {url} is not a GitHub URL — not pushing or merging" if why == "is not a GitHub URL"
                   else f"origin ({url}) {why} — not pushing or merging")


def workflow_files(cwd, ref):
    rc, out, err = run_cmd([GIT, "-C", cwd, "ls-tree", "--full-tree", "-r", "-z", "--name-only", ref, "--", ".github/workflows"])
    if rc != 0:
        raise Stop(f"could not list the workflows at {ref[:12]}: {err.strip()[:200]}")
    files = []
    for path in [p for p in out.split("\0") if p]:
        rc, text, err = run_cmd([GIT, "-C", cwd, "show", f"{ref}:{path}"])
        if rc != 0:
            raise Stop(f"could not read {path} at {ref[:12]}")
        files.append((path, text))
    return files


def read_at(cwd, ref, path):
    rc, out, err = run_cmd([GIT, "-C", cwd, "show", f"{ref}:{path}"])
    return out if rc == 0 else None


def releases_on_push(cwd, ref, default):
    """Workflows at `ref` that publish when `default` moves (scripts/lib/workflows.py; unknown counts as yes)."""
    return workflows.publishing(workflow_files(cwd, ref), lambda path: read_at(cwd, ref, path), default)


def expects_pr_checks(cwd, ref, default):
    """A workflow that runs on every pull_request into the default branch will report a check."""
    return any(workflows.runs_on_every_pr(text, default) for _, text in workflow_files(cwd, ref))


def touches_ci(cwd, base, head):
    return sorted(p for p in changed_paths(cwd, base, head) if re.match(r"\.github/(workflows|actions)(/|$)", p))


def changed_paths(cwd, old, new):
    """The paths that differ between the trees of two commits; a renamed file counts under both names, and a submodule when
    the commit it names differs. The trees are compared (`git diff-tree`) and submodules asked for by name: `git diff`
    follows diff.ignoreSubmodules of the clone and can leave one out."""
    return {p for p in git(cwd, "diff-tree", "-r", "--name-only", "--no-renames", "--ignore-submodules=none", "-z", old, new).split("\0") if p}


def adds_nothing(cwd, oid, base, landed):
    """True when a commit of the branch brings nothing of its own into the squash of base..head, so that it need not
    name the issue (#589; a closed list): it is a merge commit and every parent after the first is already in `base`,
    the default branch (the branch was updated from it; what the merge settled is in the diff the report reviewed); or
    none of the paths it changed, against its first parent, differs between base and head (`landed`): the work of
    another issue that reached the default branch by its own pull request."""
    parents = git(cwd, "rev-list", "--parents", "-n", "1", oid).split()[1:]
    if not parents:
        return False
    if len(parents) > 1 and all(run_cmd([GIT, "-C", cwd, "merge-base", "--is-ancestor", p, base])[0] == 0 for p in parents[1:]):
        return True
    return not changed_paths(cwd, parents[0], oid) & landed


def scan_commits(cwd, base, head, n=None):
    """(commits, foreign, trapped), the last two as short SHAs, for base..head, from local git (no list cap)."""
    log = git(cwd, "log", "--format=%H%x00%s%x00%b%x1e", f"{base}..{head}")
    commits = [c.strip("\n") for c in log.split("\x1e") if c.strip()]
    ref = re.compile(rf"#{n}(?![0-9])") if n is not None else None
    foreign, trapped = [], []
    for entry in commits:
        oid, subj, body = (entry.split("\x00") + ["", ""])[:3]
        text = subj + "\n" + body
        if ref is not None and not ref.search(text):
            foreign.append(oid[:7])
        if trap_hits(text):
            trapped.append(oid[:7])
    return commits, foreign, trapped


def not_named(cwd, default_tip, base, head, n):
    """(foreign, known, hits) for the commits of default_tip..head: those that do not name #n, without `known`, those of them
    that bring nothing of their own into the squash of base..head (adds_nothing); and those with a close keyword."""
    _, foreign, hits = scan_commits(cwd, default_tip, head, n)
    landed = changed_paths(cwd, base, head) if foreign else set()
    known = [c for c in foreign if adds_nothing(cwd, c, default_tip, landed)]
    return [c for c in foreign if c not in known], known, hits


def trap_hits(text):
    return [m.group(0) for m in TRAP_RE.finditer(text or "")]


# ── run: PR ────────────────────────────────────────────────────────────────

class CIStop(Stop):
    """Guardrail 2 did not pass. `result` is its word when the commit failed a check (recorded, and only a person asks for
    another try, #517), None when the checks gave no answer yet or could not run (the stage can run again by itself,
    #811); `pending` names the checks that were still running."""

    def __init__(self, reason, result=None, pending=()):
        super().__init__(reason)
        self.result, self.pending = result, list(pending)


def ci_failed(st, sha):
    """The failures of guardrail 2 the run state holds for this commit."""
    return [f for f in st.get("ci_failures") or [] if isinstance(f, dict) and f.get("sha") == sha]


def note_run(cwd, n, st, **change):
    """Write fields into the record of this run, under its lock. An issue of a rest run is left out: it is not run again
    here, and its run state is written under the lock of that run only. A record that is another run's is not touched."""
    if st.get("rest_root") not in (None, "none"):
        return
    with state_lock(cwd, n):
        cur = the_record(cwd, int(n))
        if cur and cur.get("run_id") == st.get("run_id"):
            write_state(cwd, n, dict(cur, **{k: v(cur) if callable(v) else v for k, v in change.items()}))


def ci_step(cwd, n, st, sha, retry, partial, check):
    """Run guardrail 2 (`check`) for this commit with its record in the run state (#517). A commit that failed it before is
    not checked again until a person asks (`retry`): the run never repeats a failed check until it passes. The person's
    word is for one answer: it is kept in the record (`ci_retry`), so that an attempt that only ran out of time goes on
    without asking again, and the next failure uses it up. The result names the attempt and the earlier failures."""
    failed = ci_failed(st, sha)
    partial["ci_attempt"] = len(failed) + 1
    if failed:
        partial["ci_earlier_failures"] = failed
    asked = {"sha": sha, "after": len(failed)}   # the word given after this many failures
    if failed and retry:
        note_run(cwd, n, st, ci_retry=asked)
    elif failed and st.get("ci_retry") != asked:
        partial.update(ci_attempt=len(failed), rerun="person")
        raise Stop(f"guardrail 2 (CI) — this commit failed it already ({failed[-1].get('result')}, {failed[-1].get('at')}); "
                   "it is run again only when a person asks for it (close-stage.py run --retry yes)")
    try:
        return check()
    except CIStop as exc:
        partial["rerun"] = "person" if exc.result else "anytime"
        if exc.pending:
            partial["remote_ci_pending"] = exc.pending
        if exc.result:
            partial["ci_failed_commit"] = sha
            note_run(cwd, n, st, ci_failures=lambda cur: list(cur.get("ci_failures") or [])
                     + [{"sha": sha, "result": exc.result, "at": iso(now())}])
        raise


def ci_tries(partial):
    """What a merge or push reports about guardrail 2: which attempt on this commit passed, and the earlier failures."""
    return {k: partial[k] for k in ("ci_attempt", "ci_earlier_failures") if k in partial}


def remote_wait(cwd, asked):
    """Seconds to wait for remote checks: what the call asked (--ci-timeout), else ci.remote_wait_seconds as the CI gate
    reads it (`status`, the one reader of the ci field, #811), else an hour."""
    if asked is not None:
        return asked
    rc, out, err = run_cmd(CI_GATE + ["status", "--cwd", cwd])
    found = re.findall(r"(?m)^REMOTE_WAIT_SECONDS=([0-9]+)$", out)
    return float(found[0]) if rc == 10 and len(found) == 1 else float(REMOTE_WAIT)


def sort_failed(repo, sha, checks, known, seen):
    """The failed and cancelled checks of a list of `gh pr checks`, in four lists (#888): those that count as failed;
    [name, what GitHub says, workflow run, job] of those whose job never started (ghread.never_started); the names of
    which an earlier run is still going; and those of which GitHub did not say what decides it, each with what could not
    be read: a failed read is no failure of the check, and it is no pass either. A list with a job that never started is
    not taken at its word: it holds the newest run of each check, and that run can hide the failure somebody ran the job
    again for. So a check that has neither passed nor is running now counts as failed when an earlier run of it on this
    commit failed (ghread.earlier_failures), when this stage itself recorded that it failed (`seen`: the results of the
    earlier failures of the commit). When the earlier runs cannot be read, a job that never started is in the last list. A
    check that passed can hide another job of the same name: a run of that name that failed or never started counts,
    unless the pass is shown to be of the same job run again (ghread.not_cleared). `known` keeps what was read, so that a
    wait asks GitHub once for each state of the checks."""
    ran, idle, unread = [], [], []
    for c in checks:
        if c.get("bucket") in ("fail", "cancel"):
            try:
                why = never_started_once(repo, sha, c, known)
            except Stop as exc:
                unread.append(f"{c.get('name')} (whether its job started cannot be read: {why_unread(exc)})")
                continue
            if why:
                idle.append([str(c.get("name")), *why])
            else:
                ran.append(str(c.get("name")))
    if not idle:
        return ran, [], [], unread
    names = {str(c.get("name")) for c in checks}
    # Judged apart: a name of which everything listed passed, and one that is still running, which is judged when it ends.
    passed = names - {str(c.get("name")) for c in checks if c.get("bucket") != "pass"}
    running = {str(c.get("name")) for c in checks if c.get("bucket") == "pending"}
    state = tuple(sorted(tuple(str(c.get(k)) for k in ("name", "bucket", "link")) for c in checks))
    earlier, going, hidden = known.get(state) or (None, [], [])
    lost, why = [], ""
    if earlier is None:
        try:
            earlier, going, hidden = earlier_failures(repo, sha, passed, running, [job for _, _, _, job in idle], known)
            if not going:   # with one still going this is not the last word: read again at the next look
                known[state] = (earlier, going, hidden)
        except Stop as exc:
            earlier, lost, why = {}, list(dict.fromkeys(name for name, _, _, _ in idle)), why_unread(exc)
    for name in names - passed - running:
        if any(re.search(rf"(?:^failed: |, ){re.escape(name)}(?:, | \(|$)", text) for text in seen):
            earlier.setdefault(name, "a failure that this run recorded")
    ran += [f"{name} ({'another run of that name' if name in passed else 'an earlier run of it'} ended with {ended})"
            for name, ended in sorted(earlier.items()) if name not in ran]
    unread += [f"{name} (its earlier runs cannot be read: {why})" for name in lost if name not in earlier]
    return ran, [i for i in idle + hidden if i[0] not in earlier and i[0] not in lost], going, unread


def unknown_state(checks):
    return [f"{c.get('name')} ({c.get('bucket')})" for c in checks if c.get("bucket") not in ("pass", "skipping", "pending", "fail", "cancel")]


def idle_text(checks, idle):
    """What is said of the jobs that never started, and of the skipped checks of the same workflow run: a job whose `needs`
    did not start is skipped, and GitHub does not say whether a job was skipped for that or by its own `if`. A check whose
    link names no workflow run is named too."""
    runs = {run for _, _, run, _ in idle}
    links = [(str(c.get("name")), JOB_LINK_RE.fullmatch(str(c.get("link") or ""))) for c in checks if c.get("bucket") == "skipping"]
    skipped = [name for name, link in links if not link or link.group(2) in runs]
    return ("did not start: " + ", ".join(f"{name} (GitHub: {said})" for name, said, _, _ in idle)
            + (f"; skipped, perhaps because of that: {', '.join(skipped)}" if skipped else ""))


def rerun_text(repo, idle):
    """How to have GitHub run the jobs of `idle` again. A job that GitHub refused to start (its reason follows "because",
    such as a failed payment) is refused again until that is put right."""
    commands = "; ".join(f"gh run rerun {run} --failed --repo {repo}" for run in dict.fromkeys(run for _, _, run, _ in idle))
    first = "put right what GitHub names, then run them again" if any("started because" in said for _, said, _, _ in idle) else "run them again"
    return f"{first}: {commands}"


def wait_for_checks(repo, pr, sha, expect_pr_event, timeout, grace, seen=()):
    """Accept only a check set that has not changed for `grace` seconds and holds no failed, pending or unknown check.
    Returns (what to report, the checks whose job never started, as sort_failed gives them): those are waited out like
    passed ones, and are no pass: the caller decides (#888). `seen`: as in sort_failed.

    Jobs that depend on other jobs (`needs:`) create their check runs only when
    the earlier job ends; a set that looks complete for one poll can still grow
    (#392 verify r3 #40). The grace window restarts whenever the set changes.
    """
    start = now()
    last_set, stable_since, known = None, start, {}
    while True:
        rc, out, err = run_cmd([GH, "pr", "checks", str(pr), "--repo", repo, "--json", "name,bucket,event,link"])
        checks = None
        if rc in (0, 1, 8):   # 1: a check failed, 8: one is pending — gh still prints the list (verify r8 #12)
            try:
                checks = json.loads(out)
                assert isinstance(checks, list)
            except (ValueError, AssertionError):
                checks = None
        if checks is None:
            if "no checks reported" in (err + out):
                checks = []
            elif rc in (0, 8):
                raise Stop("guardrail 2 (CI checks) — unreadable gh output")
            else:
                raise Stop(f"guardrail 2 (CI checks) — gh pr checks exited {rc}: {err.strip()[:200]}")
        bad, idle, going, unread = sort_failed(repo, sha, checks, known, seen)
        if bad:
            raise CIStop(f"guardrail 2 (CI checks) — failed: {', '.join(bad)}" + (f"; {idle_text(checks, idle)}" if idle else "")
                         + (f"; not known: {', '.join(unread)}" if unread else ""), result=f"failed: {', '.join(bad)}")
        if unread:   # no answer of GitHub is no failure of the check: the stage stops, and nothing is recorded (#888)
            raise CIStop(f"guardrail 2 (CI checks) — not known: {', '.join(unread)}; this is not recorded as a failure of the commit: "
                         + ("check that the token of gh may read Actions and Checks of this repository (403 and 404 are GitHub's "
                            "answers when it may not); running the close stage again does not help before that"
                            if any(refused(u) for u in unread) else "run the close stage again when GitHub answers"))
        strange = unknown_state(checks)
        if strange:   # a state this stage does not know is not a pass (#481 r7 #26)
            raise CIStop(f"guardrail 2 (CI checks) — in a state the close stage does not know: {', '.join(strange)}")
        pending = list(dict.fromkeys([str(c.get("name")) for c in checks if c.get("bucket") == "pending"] + going))
        pr_event = any(c.get("event") in ("pull_request", "pull_request_target") for c in checks)
        current = sorted((str(c.get("name")), str(c.get("bucket"))) for c in checks)
        t = now()
        if current != last_set:
            last_set, stable_since = current, t
        if not pending and (t - stable_since) >= grace and (pr_event or not expect_pr_event):
            if idle:
                return f"the remote checks {idle_text(checks, idle)}", idle
            return (f"{len(checks)} check(s) passed" if checks else "no checks reported and no workflow runs on every pull_request"), []
        if t - start >= timeout:
            if pending:
                what = "pending: " + ", ".join(pending)
            elif expect_pr_event and not pr_event:
                what = "no pull_request check has appeared although a workflow runs on every pull_request"
            else:
                what = "the check set was still changing"
            raise CIStop(f"guardrail 2 (CI checks) — still waiting after {int(timeout // 60)} minute(s): {what}"
                         + (f"; {idle_text(checks, idle)}" if idle else ""), pending=pending)
        time.sleep(20 * SLEEP)


def local_instead(cwd, repo, sha, st, text, idle):
    """Guardrail 2 in remote mode when every remote check that did not pass never started (`idle`, #888): the local CI gate
    decides for the same commit when a ci.command is configured. A pass that it stored on an earlier try of this run
    counts as in ci_guardrail (#659), so that a merge GitHub refused does not cost the whole gate again. Returns what to
    report, or stops. Without a command, and when the gate could not run, nothing is recorded against the commit: no check
    of it has failed."""
    passed = f"{text}; the local CI gate decided in their place and passed"
    if stored_pass(cwd, sha, st, "--mode", "local"):
        return passed
    rc, out, err = run_cmd(CI_GATE + ["status", "--cwd", cwd, "--mode", "local"])
    if rc != 0:
        how = ("or set ci.command in .claude/.idd/local.json, and the local CI gate decides such a commit" if rc == 3 else
               f"the local CI gate cannot take their place ({CI_GATE_RESULTS.get(rc, 'an unknown code')}, exit {rc})")
        raise CIStop(f"guardrail 2 (CI checks) — {text}; no step of them ran, so no check of this commit has failed; "
                     f"{rerun_text(repo, idle)}; {how}")
    rc = local_ci(cwd, sha, "--mode", "local")
    if rc != 0:
        word = CI_GATE_RESULTS.get(rc, "an unknown code")
        raise CIStop(f"guardrail 2 (CI) — {text}; the local CI gate ran in their place and ended with {word} (exit {rc}) "
                     f"for {sha[:7]}; run scripts/idd-ci-gate.sh run --commit {sha[:7]} --mode local to see it",
                     result=word if rc in (1, 2) else None)
    return passed


def remote_checks_once(repo, pr, sha, seen=()):
    """The PR's remote checks read once, without waiting: (failed, pending names, why the local CI gate cannot stand in for
    them, "" when it can, those whose job never started as sort_failed gives them), or (None, None, a reason, []) when
    unreadable. An entry of `failed` is the name of a check, and says so when its job never started or that cannot be
    read. The last two are for a merge that rests on local_instead (#888). `seen`: as in sort_failed."""
    rc, out, err = run_cmd([GH, "pr", "checks", str(pr), "--repo", repo, "--json", "name,bucket,event,link"])
    if rc not in (0, 1, 8):   # 1: a check failed, 8: one is pending — gh still prints the list
        return None, None, "they cannot be read", []
    try:
        checks = json.loads(out)
        assert isinstance(checks, list)
    except (ValueError, AssertionError):
        return ([], [], "none is reported any more", []) if "no checks reported" in (err + out) else (None, None, "they cannot be read", [])
    ran, idle, going, unread = sort_failed(repo, sha, checks, {}, seen)
    pending = list(dict.fromkeys([str(c.get("name")) for c in checks if c.get("bucket") == "pending"] + going))
    changed = "; ".join(f"{word}: {', '.join(names)}" for word, names in
                        (("failed", ran), ("not known", unread), ("pending", pending), ("in a state the close stage does not know", unknown_state(checks))) if names)
    return ran + unread + [f"{name} (did not start; GitHub: {said})" for name, said, _, _ in idle], pending, changed, idle


def stored_pass(cwd, sha, st, *more):
    """Whether the gate left a pass for this commit that this run may use (ghread.stored_ci_pass; `more` goes to the gate's
    `status`). The place is the one this run's state recorded at init and is this clone's state directory; a run state
    without it (written before #659) accepts nothing."""
    try:
        where, since, run_id = st.get("ci_results"), parse_iso(st["created_at"]), st.get("run_id")
    except (KeyError, ValueError, TypeError):
        return False
    return bool(where) and where == state_dir(cwd) and stored_ci_pass(where, cwd, sha, since, run_id, *more)


def ci_guardrail(cwd, sha, st):
    """Guardrail 2: the local CI gate decides (capability local-ci-gate, #465). Returns "pass" or "remote"; anything
    else stops. The gate runs here, in the process that merges or pushes: a result handed over from an earlier
    step could be another commit's. One earlier result is accepted in its place (#659): the pass the gate itself
    stored beside the run state for this commit and the command it would run now, since this run began (stored_pass)
    — Phase 4.5 ran that check on this commit already."""
    if stored_pass(cwd, sha, st):
        return "pass"
    rc = local_ci(cwd, sha)
    if rc == 0:
        return "pass"
    if rc == 10:
        return "remote"
    word = CI_GATE_RESULTS.get(rc, "an unknown code")
    raise CIStop(f"guardrail 2 (CI) — the local CI gate ended with {word} (exit {rc}) "
                 f"for {sha[:7]}; run scripts/idd-ci-gate.sh run --commit {sha[:7]} to see it",
                 result=word if rc in (1, 2) else None)   # not-configured and error say nothing about the commit


def check_merge_queue(repo, branch):
    owner, name = repo.split("/", 1)
    q = "query($o:String!,$r:String!,$b:String!){repository(owner:$o,name:$r){mergeQueue(branch:$b){id}}}"
    data = gh_json(["api", "graphql", "-f", f"query={q}", "-f", f"o={owner}", "-f", f"r={name}", "-f", f"b={branch}"],
                   "whether the default branch uses a merge queue")
    known = (data.get("data") or {}).get("repository") if isinstance(data, dict) else None
    if not isinstance(known, dict) or "mergeQueue" not in known:   # no answer is not "no queue" (#481 r7 #25)
        raise Unread(f"could not tell whether {branch} uses a merge queue (GitHub gave no answer)")
    if known["mergeQueue"]:
        raise Stop(f"{branch} uses a merge queue; the close stage merges only directly — merge it through the queue by hand")


def check_repo_setting(cwd, default, tip=None, doing="merging"):
    """Stop unless the repository lets a run merge (#460), as its file says in `tip`, the commit the default branch of
    origin was just read at; without `tip` origin is read now. Asked when the stage begins, right after the verify gate
    (whose reason comes first: a person is not to merge a round that failed) and before CI runs, and last of all before the
    merge or the push."""
    word, why = reposettings.auto_merge(cwd, tip, default) if tip else reposettings.auto_merge_now(cwd, default)
    if word != reposettings.MERGE:
        raise Stop(f"repository setting — {why}: not {doing}; the run stays at verified, and a person "
                   f"{'merges' if doing == 'merging' else 'pushes'}")


def wait_for_platforms(cwd, repo, n, default, base, sha, timeout, grace):
    """Wait while a check named for a platform is still running and nothing else is missing (#919): a check of the pull request
    the run just opened takes its time. One that has not appeared is waited for while other checks of the commit still run
    (it can need them), and during `grace` after that. Decides nothing."""
    needed, start = reposettings.platforms(cwd, base, default), now()
    ran = start   # when something was last seen running
    if not any(check for _, check in needed):
        return
    limit, checks = remote_wait(cwd, timeout), dict(needed)
    while True:
        try:
            left = platforms.open_ones(platforms.states(repo, sha, needed, issue_comments(repo, n)))
        except Stop:   # check_platforms reads it again, and says what a person can do
            return
        going = [s for s in left if s[1] == platforms.GOING]
        if going:
            ran = now()
        absent = [s for s in left if s not in going and checks[s[0]] and s[1] == platforms.WAITING and now() - ran < grace]
        if not left or len(going) + len(absent) < len(left) or now() - start >= limit:
            return
        time.sleep(20 * SLEEP)


def check_platforms(cwd, repo, n, default, tip, sha, comments, partial, local, direct=False):
    """Stop unless `sha` passed on every platform the file of the repository asks for in `tip` (#919). Returns what it asks for.
    `local`: what the CI gate of this machine said; its pass is no evidence without the record on the issue. `direct`: the
    commit is in this clone alone, so running the stage again helps only when nothing but this machine's record is missing."""
    needed = reposettings.platforms(cwd, tip, default)
    try:
        left = platforms.open_ones(platforms.states(repo, sha, needed, comments))
    except Stop as exc:
        partial["rerun"] = "anytime"
        raise Stop(f"guardrail 2 (platforms) — {exc}")
    if left:
        here = platformname.here()
        partial["platforms_waiting"] = [s[0] for s in left]
        if not direct or all(s[0] == here for s in left):
            partial["rerun"] = "anytime"
        raise Stop(f"guardrail 2 (platforms) — {platforms.reason(left, sha, n, here if local == 'pass' else '', direct)}")
    return needed


def check_platforms_same(cwd, default, needed):
    """Right before the merge or the push, after check_repo_setting fetched origin: the file asks for no other platforms."""
    if reposettings.platforms(cwd, f"refs/remotes/origin/{default}", default) != needed:
        raise Stop("guardrail 2 (platforms) — the platforms the repository asks for changed while the close stage ran; run it again")


def pr_base(cwd, repo, default, sha):
    """Fetch the default branch and check what a merge onto its tip would do; return the tip.

    Run before the CI wait and again after it, right before the merge: the
    wait can last 15 minutes and other PRs land meanwhile (r4 #1, #32, #38, #45).
    """
    tip = default_tip(cwd, default)
    if not holds(cwd, sha, tip):
        raise Stop(f"the branch is behind {default} (new commits landed during the run) — the merged tree was never "
                   "reviewed; update the branch and verify again")
    # Both trees: a change can add publishing to a script a push workflow already runs (r6 #13).
    published = list(dict.fromkeys(releases_on_push(cwd, tip, default) + releases_on_push(cwd, sha, default)))
    if published:
        raise Stop(f"a workflow publishes on push to {default} ({', '.join(published)}): merging is a release — run with --review")
    changed_ci = touches_ci(cwd, tip, sha)
    if changed_ci:
        raise Stop(f"the change edits CI ({', '.join(changed_ci[:3])}) — workflow changes are merged by a person")
    check_merge_queue(repo, default)
    return tip


def write_result(cwd, n, result):
    """Write the result in one step (write_result_atomic): a process that dies halfway leaves no result half written. Under
    the lock of the issue, so that settle-merge removes no result that was written after it looked (#668)."""
    with state_lock(cwd, n):
        write_result_atomic(cwd, n, result)


def result_kind(cwd, n):
    """(kind, the result) of the result file of issue n at --cwd — the states of a result (closed list):
      none         no file
      unreadable   a file that cannot be read as a result: it may be the record of a merge
      pending      a merge may have happened and is not confirmed (merge_attempted true, the status is not merged)
      merged       a merge this close stage made or found
      other        any other result (a stop without a merge call)"""
    try:
        kind, r = reststate.read(result_path(cwd, n))
    except Stop:
        return "unreadable", None
    if kind == "none":
        return "none", None
    if kind != "ok" or not isinstance(r, dict):
        return "unreadable", None
    if r.get("status") == "merged":
        return "merged", r
    if r.get("merge_attempted") is True:
        return "pending", r
    return "other", r


def mine_of(token):
    """What a merged result records as the session it was answered to: the digest of the token, or "" (no token)."""
    return reststate.digest(token) if token_given(token) and reststate.TOKEN_RE.match(token) else ""


def removable(cwd, n, token=None):
    """True when the result of issue n at --cwd may be removed or replaced: the one rule for init, reset and run. A
    result that may record a merge (pending, unreadable) is kept until run reads the pull request and settles it; a
    merged one answered to another session is kept for that session, which closes the issue (r15 #2)."""
    kind, r = result_kind(cwd, n)
    if kind == "merged":
        return r.get("answered_to", "") in ("", mine_of(token)) or "answered_to" not in r
    return kind in ("none", "other")


def earlier_merge(cwd, n, repo, run_id):
    """A merge that this run (`run_id`, the record init wrote) already made, from the result at --cwd: None when the
    result is not this run's or says no merge was made (it is then removed); ("merged", the result) when it says merged,
    or says a merge may have happened (merge_attempted true, written before the merge call) and GitHub has the pull
    request merged at the verified commit; ("unknown", why) when it says a merge may have happened and the pull request
    cannot be read, or is merged at another commit: the result is kept and the run stops."""
    kind, prior = result_kind(cwd, n)
    if kind in ("none", "other"):
        return None
    if kind == "unreadable":   # it may be the record of a merge: kept, and the run stops
        return "unknown", ("the result at this --cwd cannot be read, or its folder cannot be looked at: it may be the record of a merge an earlier close stage "
                           "made — the result is kept; check the pull request of the issue, then remove the result file")
    if kind == "merged":   # a merge answered before: by this run (answered again), or by another one (replaced)
        return ("merged", dict(prior, answered_before=True)) if isinstance(run_id, str) and prior.get("run_id") == run_id else None
    # pending, of this run or of an earlier one: GitHub settles it, for the repository and the issue it names (r15 #8)
    if prior.get("repo") != repo or prior.get("issue") != int(n):
        return "unknown", ("the result at this --cwd says that a merge may have happened, for "
                           f"{prior.get('repo') or 'a repository it does not name'} #{prior.get('issue') or '?'} — not this "
                           "issue: it is kept; check that pull request, then remove the result file")
    pr, sha = prior.get("pr"), prior.get("verified_sha")
    if not isinstance(pr, int) or isinstance(pr, bool) or not SHA_RE.match(str(sha or "")):
        return "unknown", ("the result at this --cwd says that a merge may have happened, but does not name its pull request "
                           "and commit — the result is kept; check the pull request of the issue, then remove the result file")
    for attempt in range(4):   # as run_pr reads a merge it made: GitHub can give the merge commit a moment later
        try:
            view = gh_json(["pr", "view", str(pr), "--repo", repo, "--json", "state,mergeCommit,mergedAt,headRefOid"],
                           f"PR #{pr}")
        except Stop as exc:
            return "unknown", (f"an earlier close stage of this issue started the merge of PR #{pr} and was interrupted, and "
                               f"the PR cannot be read now ({exc}): it may be merged — the result is kept; check the PR")
        merge_sha = (view.get("mergeCommit") or {}).get("oid") or ""
        if not (view.get("state") == "MERGED" and view.get("headRefOid") == sha and not merge_sha):
            break
        time.sleep(5 * SLEEP)
    if view.get("state") == "MERGED" and view.get("headRefOid") == sha and merge_sha:
        found = {k: v for k, v in prior.items() if k not in ("status", "reason", "merge_attempted")}
        return "merged", dict(found, status="merged", merge_sha=merge_sha, merged_at=view.get("mergedAt"), done_at=iso(now()),
                              found_after_interruption=True, run_id=run_id)
    if view.get("state") == "MERGED" and view.get("headRefOid") == sha:
        return "unknown", (f"PR #{pr} is merged at the commit an earlier close stage of this issue verified ({sha[:7]}), but "
                           "GitHub gives no merge commit yet — the result is kept; run the close stage again in a moment")
    if view.get("state") == "MERGED":
        return "unknown", (f"PR #{pr} is merged, but not at the commit an earlier close stage of this issue verified "
                           f"({sha[:7]}) — the result is kept; check the PR")
    if view.get("state") in ("OPEN", "CLOSED"):
        return "settled", None   # the pull request is not merged: no merge happened, and the result may go
    return "unknown", (f"PR #{pr} reads {view.get('state')!r}, which says neither merged nor not merged — the result is "
                       "kept; check the PR (r15 #10)")


def default_tip(cwd, default):
    """Fetch the default branch of origin and return the commit it is at. By full names on both sides: a tag called like
    the branch, here or on origin, is not taken for it (#583). Stop when it cannot be fetched or read."""
    ok, why = fetch_default(cwd, default)
    if not ok:
        raise Stop(f"git fetch failed: {why}")
    return git(cwd, "rev-parse", "--verify", f"refs/remotes/origin/{default}^{{commit}}")


def holds(cwd, tip, sha):
    """True when the commit `tip` is `sha` or comes after it, False when not (two histories with nothing in common
    included); Stop when git cannot tell."""
    rc, _, err = run_cmd([GIT, "-C", cwd, "merge-base", "--is-ancestor", sha, tip])
    if rc not in (0, 1):
        raise Stop(f"git cannot tell whether {tip[:7]} holds {sha[:7]}: {short_err(err) or 'exit ' + str(rc)}")
    return rc == 0


def push_left_open(cwd, n):
    """True when the result of issue n of a rest run on the direct-commit path leaves open whether its push landed
    (reststate.open_push) and the run it goes with is there: reset keeps both, and init does not write over them, until
    run has read origin (earlier_push)."""
    rec = the_record(cwd, int(n)) or {}
    return rec.get("path") == "direct-commit" and rec.get("rest_root") not in (None, "none") and bool(reststate.open_push(cwd, n))


def earlier_push(cwd, n, rec, prior):
    """A push that this run of an issue of a rest run already made (#583), from its result `prior`: the issue is then
    closed, and nothing is pushed again. None: no push was started, or it did not land (the run goes on). ("pushed", the
    result): it says so, or the push was started and origin's default branch holds the commit. ("unknown", why): that
    cannot be read; the result is kept."""
    if rec.get("path") != "direct-commit" or rec.get("rest_root") in (None, "none") or not isinstance(prior, dict) \
            or not isinstance(rec.get("run_id"), str) or prior.get("run_id") != rec["run_id"]:
        return None
    if prior.get("status") == "pushed":
        return "pushed", prior
    sha, default = str(prior.get("push_to") or ""), rec.get("default")
    if prior.get("push_attempted") is not True or not SHA_RE.match(sha):
        return None
    try:
        if not holds(cwd, default_tip(cwd, default), sha):
            return None
        found = {k: v for k, v in prior.items() if k not in ("status", "reason", "push_attempted")}
        found.update(status="pushed", done_at=iso(now()), found_after_interruption=True)
        write_result(cwd, n, found)
    except (Stop, OSError) as exc:
        return "unknown", (f"a push of {sha[:7]} to {default} was started and it is not known whether it landed; the record is "
                           "kept: run close-stage.py run again in this directory (with the token while the rest run goes on, "
                           f"without one after it ended) — {exc}")
    return "pushed", found


def rest_token_guard(cwd, n, root, token):
    """For an issue whose run names a rest root: the check that run_pr makes right before the merge, and run_direct
    right before the push (rest_recheck).
    None for any other run. The token itself was checked when cmd_run began, before anything was written."""
    if root in (None, "none"):
        return None
    return lambda **what: rest_recheck(cwd, n, root, token, **what)


def rest_recheck(cwd, n, root, token, act="merge", doing="merging"):
    """Right before the merge, or the push of the direct-commit path (#583): take the lock of the rest run and read it
    again. The descriptor that holds the lock is returned, to be closed once the merge call or the push has returned; a
    start --take-over meanwhile waits for it. Stop when the
    lock is held beyond the wait, the token is no longer the run's, or the run no longer has the issue in flight in this
    directory, bound to it."""
    if TEST and os.environ.get("IDD_REST_SLEEP_BEFORE_RECHECK"):
        time.sleep(float(os.environ["IDD_REST_SLEEP_BEFORE_RECHECK"]))
    try:
        fd = reststate.lock(state_dir(root), lock_wait())
    except reststate.Held:
        raise Stop("the lock of the rest run is held by another command beyond the wait, so its token cannot be checked "
                   f"again before the {act} — not {doing}; the run stays at verified")
    except (OSError, Stop) as exc:
        raise Stop(f"the lock of the rest run cannot be taken ({exc}) — not {doing}; the run stays at verified")
    try:
        word, rest = by_record(cwd, n, root)
        if word == "unreadable":
            raise Stop("the rest run of this issue cannot be found any more (it has ended, or no longer has this issue in "
                       f"flight in this directory) — not {doing}; the run stays at verified")
        why = displaced_in(cwd, n, token)
        if why:
            raise Stop(f"{why} — found while the close stage ran: not {doing}; the run stays at verified")
        if rest.get("stop"):
            raise Stop(f"the rest run was stopped (rest-queue.py stop) while the close stage ran — not {doing}; the run "
                       "stays at verified")
    except BaseException:
        os.close(fd)
        raise
    return fd


def taken_over(st, cwd, n):
    """The attempt of an issue that a rest run handed out for its open pull request (#940); None for any other issue. Stop
    when the rest run cannot be read: whether there is such a pull request is then not known."""
    if st.get("rest_root") in (None, "none"):
        return None
    word, rest = by_record(cwd, int(n), st["rest_root"])
    if word == "unreadable":
        raise Stop("the rest run of this issue cannot be read, so it is not known whether it was handed out for an open pull request")
    flight = flight_of(rest, int(n))
    return flight if flight.get("pr") else None


def check_taken_over(st, cwd, repo, n, took, base, sha, comments):
    """The rules by which next handed the open pull request out (lib/openpr.py), asked again when the stage begins and right
    before the merge: it was opened before this run, so what a person did to it or said since counts from then on, not
    from the start of the run."""
    asked = st.get("pr_check") if isinstance(st.get("pr_check"), dict) else {}
    if asked.get("status") == "ask":
        raise Stop(f"PR #{took['pr']} was open before this run, and pr-check asks a person: {asked.get('reason')}")
    me, default = session_login(), st["default"]
    view = as_handed_out(repo, n, took, default, me, comments)
    why = pr_check(cwd, default, sha, view["title"], view["body"] or "", agreed_in(cwd, n))
    if why:
        raise Stop(f"PR #{took['pr']} was open before this run, and a person is asked first: {why}")
    openpr.check_accounts(repo, took["pr"], git(cwd, "rev-list", f"{base}..{sha}").split(), me)


def check_no_ci_failure(st, cwd, n, took, sha, comments, earlier, partial):
    """Guardrail 2 for a pull request that was open before the run: a head commit that failed it before is not run again
    (openpr.check_ci, #517). `earlier`: the result an earlier close stage of this run left, which this call removed."""
    try:
        openpr.check_ci(took["pr"], n, sha, comments, [state_dir(cwd), state_dir(st["rest_root"])], earlier)
    except Unread:   # a read of GitHub that failed says nothing about the commit
        raise
    except Stop as why:
        partial.update(rerun="person", ci_failed_commit=sha)
        raise Stop(f"guardrail 2 (CI) — {why}")


def refused_before(cwd, repo, default, sha, n, title, body, agreed=False):
    """'' when nothing that can be seen now would make the close stage refuse to merge `sha`, a commit of an open pull
    request, for issue n; otherwise the first reason (#940). rest-queue.py next asks before a verify is spent; `cwd` is a
    repository that has the commit and origin's default branch; `agreed`: as for owners_asked. The checks
    are those of run_pr and pr-check. Unread when git or GitHub gives no answer."""
    try:
        tip = default_tip(cwd, default)
        base = git(cwd, "merge-base", tip, sha)
        published = list(dict.fromkeys(releases_on_push(cwd, tip, default) + releases_on_push(cwd, sha, default)))
        changed_ci = touches_ci(cwd, base, sha)
        foreign, _, hits = not_named(cwd, tip, base, sha, n)
        owners = owners_asked(cwd, default, sha, agreed)
    except Stop as exc:
        raise Unread(str(exc))
    if published:
        return f"a workflow publishes on push to {default} ({', '.join(published)}): merging is a release"
    if changed_ci:
        return f"it edits CI ({', '.join(changed_ci[:3])}): a person merges workflow changes"
    if foreign:
        return f"commit(s) {', '.join(foreign[:5])} do not name #{n}"
    if hits:
        return f"a close keyword next to an issue reference in commit(s) {', '.join(hits[:5])}"
    if owners or asks(title, body):
        return owners or asks(title, body)
    try:
        check_merge_queue(repo, default)
    except Unread:
        raise
    except Stop as why:
        return str(why)
    return ""


def run_pr(st, cwd, repo, n, timeout, grace, partial, guard=None, retry=False, accept=None, reaccept=None, earlier=None):
    default = st["default"]
    prs = gh_json(["pr", "list", "--repo", repo, "--head", st["branch"], "--state", "open",
                   "--json", "number,headRefName,baseRefName,headRefOid,title,url,isCrossRepository"], "the open PRs")
    prs = [p for p in prs if p.get("headRefName") == st["branch"] and p.get("baseRefName") == default
           and p.get("isCrossRepository") is False]
    took = taken_over(st, cwd, n)   # the open pull request this issue was handed out for (#940), or None
    if took and (st["branch"] != took["branch"] or [p.get("number") for p in prs] != [took["pr"]]):
        raise Stop(f"#{n} was handed out for the open PR #{took['pr']} from {took['branch']} into {default}, and that is not the one "
                   f"open pull request there now ({', '.join('#' + str(p.get('number')) for p in prs) or 'none'}) — not merging another one")
    if len(prs) != 1:
        asked = st.get("pr_check") if isinstance(st.get("pr_check"), dict) else {}   # #484: why the run opened none
        why = f" — the run did not open it: pr-check asked first: {asked.get('reason')}" if not prs and asked.get("status") == "ask" else ""
        raise Stop(f"expected exactly one open PR from {st['branch']} (this repo) into {default}, found {len(prs)}{why}")
    pr = prs[0]
    sha = pr.get("headRefOid") or ""
    local = git(cwd, "rev-parse", "HEAD")
    if local != sha:
        raise Stop(f"the PR head {sha[:7]} is not this run's commit {local[:7]} — not merging")
    base = pr_base(cwd, repo, default, sha)
    since = parse_iso(st["created_at"])
    if took:
        comments = issue_comments(repo, n)
        check_taken_over(st, cwd, repo, n, took, base, sha, comments)
        check_no_ci_failure(st, cwd, n, took, sha, comments, earlier, partial)

    rc, gate = judge_report(repo, n, sha, base, since)
    merge_gate(st, rc, gate, sha, accept)
    check_repo_setting(cwd, default, base)

    # Local CI decides; remote checks are waited for only in remote mode. With a local pass they are read once,
    # right before the merge, and reported (capability local-ci-gate: they do not block the merge decision).
    def seen():   # what the earlier tries of guardrail 2 on this commit recorded (ci_step puts it there before it calls)
        return [str(f.get("result")) for f in partial.get("ci_earlier_failures") or []]

    def ci_check():
        if ci_guardrail(cwd, sha, st) == "pass":
            return "pass", "local CI passed", []
        text, idle = wait_for_checks(repo, pr["number"], sha, expects_pr_checks(cwd, sha, default), remote_wait(cwd, timeout), grace, seen())
        if idle:   # #888: GitHub says nothing about the commit
            return "pass", local_instead(cwd, repo, sha, st, text, idle), idle
        return "remote", text, []
    local, ci, instead = ci_step(cwd, n, st, sha, retry, partial, ci_check)
    wait_for_platforms(cwd, repo, n, default, base, sha, timeout, grace)

    refs = gh_json(["pr", "view", str(pr["number"]), "--repo", repo, "--json", "closingIssuesReferences"],
                   "the PR's closing references").get("closingIssuesReferences") or []
    if refs:
        raise Stop("guardrail 3 (auto-close trap) — the PR body would close: "
                   + ", ".join(str(r.get("url", "?")) for r in refs))
    # The PR's commits, read from local git over the exact range (local HEAD == PR head was checked
    # above): `gh pr view --json commits` is capped and would leave later commits unscanned (r3 #2).
    foreign, known, hits = not_named(cwd, base, base, sha, n)
    if known:
        partial["commits_on_default"] = known
    if foreign:
        # Only this run's changes go into the squash, as on the direct-commit path (r5 #23)
        raise Stop(f"commit(s) {', '.join(foreign)} on the branch do not reference #{n} — they are not this run's; not merging"
                   + (f" (not counted: {', '.join(known)}, whose changes are already on {default})" if known else ""))
    if hits:
        raise Stop("guardrail 3 (auto-close trap) — close keyword next to an issue reference in commit(s): " + ", ".join(hits))

    subject = f"{pr.get('title') or ''} (#{pr['number']})"
    how = f"stop mode {st['verify_stop']}" if st.get("verify_stop") else "a clean verify"
    body = f"Refs #{n}\n\nMerged by /idd-all after {how}: {gate.get('verify_url')}\n"
    if accept:   # the message says so for good: a person decided, and what was set aside for it (#641)
        partial["merged_by_decision"] = dict(accept)
        body = (f"Refs #{n}\n\nMerged by the maintainer's decision ({accept['decision']}) after the verify report "
                f"{gate.get('verify_url')}. Rules set aside: {'; '.join(accept['set_aside']) or 'none'}.\n"
                + ("\nNo cross-model reviewer took part in that verify: its quota was used up.\n"
                   if accept.get("without_cross_model") else ""))
    if trap_hits(subject + "\n" + body):
        raise Stop(f"guardrail 4 (squash message) — close keyword next to an issue reference: {subject[:120]}")

    # The CI wait can take minutes: everything that can change meanwhile is read again right before the merge.
    base = pr_base(cwd, repo, default, sha)
    rc, gate = judge_report(repo, n, sha, base, since)
    merge_gate(st, rc, gate, sha, accept)
    me = session_login()
    comments = issue_comments(repo, n)
    check_others(me, since, comments, issue_meta(repo, n))
    if st.get("rest_root") not in (None, "none"):   # the Diagnosis can have changed during the wait as well (#673)
        check_premise(comments)
    if took:
        check_taken_over(st, cwd, repo, n, took, base, sha, comments)
        check_no_ci_failure(st, cwd, n, took, sha, comments, None, partial)
    check_pr_people(repo, pr["number"], me)
    # #982: whoever agreed that owners are asked, the merge is theirs; GitHub may not list the request yet, or not any more
    owners = owners_asked(cwd, default, sha)
    if owners:
        raise Stop(f"PR #{pr['number']} is left for the owner, whether or not GitHub lists a request for a review: {owners}")
    needed = check_platforms(cwd, repo, n, default, base, sha, comments, partial, local)
    remote, again_first = {}, ""
    if local == "pass":
        failed, pending, changed, idle = remote_checks_once(repo, pr["number"], sha, seen())
        again = [name for name, _, _, job in instead if job not in [i[3] for i in idle]]
        if again and not changed:   # run again since: a job that needs one of them can still read as skipped, before its own new run is there
            changed = "did not start then, and reads otherwise now: " + ", ".join(dict.fromkeys(again))
        if instead and changed:   # #888: run again on GitHub while the local gate ran; the next run of the stage reads the result
            partial["rerun"] = "anytime"
            raise Stop(f"guardrail 2 (CI checks) — {ci}, but the remote checks have changed since ({changed}) — not merging")
        if instead and idle:   # a rule of the branch can require them: said when GitHub refuses the merge
            again_first = ("; this merge rests on the local CI gate: when the branch requires the checks that did not start, "
                           f"{rerun_text(repo, idle)}, and run the close stage again when they have ended")
        remote = {"remote_ci_failed": "not readable" if failed is None else failed,
                  "remote_ci_pending": [] if pending is None else pending}
    if accept:   # the person's word, read again: the same comment, as it was
        again = reaccept(comments)
        if any(again[k] != accept[k] for k in again):
            raise Stop("--accept-report: the decision changed while the close stage ran — not merging")
    before_landing(cwd, repo, n, st, sha, partial)

    held = guard() if guard else None   # the token of the rest run, read again under its lock (#478)
    try:
        check_repo_setting(cwd, default)   # after the wait for that lock, which can be long
        check_platforms_same(cwd, default, needed)
        partial.update({"pr": pr["number"], "pr_url": pr.get("url"), "verified_sha": sha, "reviewed_base": base,
                        "verify_url": gate.get("verify_url"), "ci": ci, "local_ci": local,
                        "low_in_scope": gate.get("low_in_scope") or 0, "default": default, **remote,
                        "merge_attempted": True, "repo": repo, "issue": int(n)})   # what a merge found from it reports (#478)
        # Written before the merge call: if this process dies after GitHub merged, the
        # result still says a merge may have happened (r4 #34).
        write_result(cwd, n, dict(partial, status="stopped",
                                  reason=f"interrupted after the merge call started — PR #{pr['number']} may be merged; check it",
                                  interaction=st.get("interaction", "unknown")))
        rc, out, err = run_cmd([GH, "pr", "merge", str(pr["number"]), "--repo", repo, "--squash",
                                "--subject", subject, "--body", body, "--match-head-commit", sha])
    finally:
        if held is not None:
            os.close(held)
    if rc != 0:
        try:
            after = gh_json(["pr", "view", str(pr["number"]), "--repo", repo, "--json", "state"], "the PR").get("state")
        except Stop:
            after = "unreadable"
        if after != "MERGED":
            partial["merge_attempted"] = "refused" if after == "OPEN" else True
            raise Stop(f"merge — gh pr merge failed (PR #{pr['number']} reads {after}): {err.strip()[:300]}"
                       + (again_first if after == "OPEN" else " — it may have merged; check the PR"))
    view, merge_sha = {}, ""
    for attempt in range(4):
        try:
            view = gh_json(["pr", "view", str(pr["number"]), "--repo", repo, "--json", "state,mergeCommit,mergedAt"],
                           "the PR after merging")
        except Stop:
            view = {}
        merge_sha = ((view.get("mergeCommit") or {}).get("oid")) or ""
        if view.get("state") == "MERGED" and merge_sha:
            break
        time.sleep(5 * SLEEP)
    else:
        state = view.get("state") or "unreadable"
        if state == "OPEN":
            partial["merge_attempted"] = "refused"
            rc2, _, err2 = run_cmd([GH, "pr", "merge", str(pr["number"]), "--repo", repo, "--disable-auto"])
            note = "auto-merge disabled" if rc2 == 0 else f"could not disable auto-merge: {err2.strip()[:120]}"
            raise Stop(f"merge — PR #{pr['number']} is still OPEN after gh pr merge ({note}); not closing — check the PR{again_first}")
        raise Stop(f"merge — gh pr merge succeeded but PR #{pr['number']} reads {state} without a merge commit; "
                   "it may have merged — check the PR before running /idd-close")
    run_cmd([GIT, "-C", cwd, "fetch", "-q", "origin"])
    return {"status": "merged", "pr": pr["number"], "pr_url": pr.get("url"), "merge_sha": merge_sha,
            "merged_at": view.get("mergedAt"),
            "verified_sha": sha, "reviewed_base": base, "verify_url": gate.get("verify_url"), "ci": ci,
            "local_ci": local, "low_in_scope": gate.get("low_in_scope") or 0, "default": default, **remote, **ci_tries(partial),
            **({"merged_by_decision": partial["merged_by_decision"]} if accept else {}),
            **({"commits_on_default": partial["commits_on_default"]} if "commits_on_default" in partial else {})}


# ── run: direct-commit ─────────────────────────────────────────────────────

# Rules a fast-forward push of reviewed commits cannot go past; any other rule of the branch stops the push (#464).
RULES_A_PUSH_KEEPS = {"creation", "deletion", "non_fast_forward"}
# What a classic branch protection can ask for that a direct push by an admin goes past; the second group says so in `enabled`.
PROTECTION_ASKS = ("required_status_checks", "required_pull_request_reviews", "restrictions")
PROTECTION_SWITCHES = ("required_signatures", "required_linear_history", "lock_branch")
NO_RULES_ON_PLAN = "Upgrade to GitHub"   # GitHub's 403 for a private repository whose plan has no rules at all


def check_push_rules(repo, default):
    """Stop when the default branch has a rule that a direct push goes past. GitHub lets an admin's push through a rule
    that asks for a pull request or for passing checks, and says nothing to anybody (#464). Rulesets and the classic
    protection are read both; what cannot be read stops, except where the plan of the repository has no rules."""
    branch = gh_json(["api", f"repos/{repo}/branches/{default}"], f"whether {default} is protected")
    if not isinstance(branch, dict) or not isinstance(branch.get("protected"), bool):
        raise Stop(f"could not read whether {default} is protected — not pushing")
    try:   # every page: one that cannot be read, or is not a list, ends the read with an error
        kinds = set(gh_paginated(f"repos/{repo}/rules/branches/{default}?per_page=100",
                                 'if type == "array" then map(.type) else error("not a list") end', f"the rules of {default}"))
    except Stop as exc:
        if NO_RULES_ON_PLAN not in str(exc):
            raise Stop(f"{exc} — not pushing")
        kinds = set()
    if not all(isinstance(k, str) for k in kinds):
        raise Stop(f"could not read the rules of {default} — not pushing")
    asks = sorted(kinds - RULES_A_PUSH_KEEPS)
    if branch["protected"]:
        rc, out, err = run_cmd([GH, "api", f"repos/{repo}/branches/{default}/protection"])
        if rc == 0:
            try:
                held = json.loads(out)
                asks += [k for k in PROTECTION_ASKS if held.get(k)]
                asks += [k for k in PROTECTION_SWITCHES if (held.get(k) or {}).get("enabled") is not False and k in held]
            except (ValueError, AttributeError):
                raise Stop(f"could not read the protection of {default} — not pushing")
        elif "Branch not protected" not in out + err:   # that answer: the branch is protected by rulesets alone, read above
            raise Stop(f"could not read the protection of {default}: {short_err(err) or 'gh exited ' + str(rc)} — not pushing")
    if asks:
        raise Stop(f"the rules of {default} ask for more than a direct push gives ({', '.join(asks)}), and a push by an admin "
                   "would go past them — not pushing; open a pull request instead (--pr)")


def run_direct(st, cwd, repo, n, partial, guard=None, retry=False):
    default = st["default"]
    cur = git(cwd, "branch", "--show-current")
    if cur != default:
        raise Stop(f"the fix is on '{cur}', not on the default branch '{default}' — not pushing, not closing")
    base = default_tip(cwd, default)
    head = git(cwd, "rev-parse", "HEAD")
    if not holds(cwd, head, base):
        raise Stop(f"origin/{default} has commits this clone does not — not pushing (no automatic rebase)")
    published = list(dict.fromkeys(releases_on_push(cwd, base, default) + releases_on_push(cwd, head, default)))
    if published:
        raise Stop(f"a workflow publishes on push to {default} ({', '.join(published)}): pushing is a release — run with --review")
    check_push_rules(repo, default)
    changed_ci = touches_ci(cwd, base, head)
    if changed_ci:
        raise Stop(f"the change edits CI ({', '.join(changed_ci[:3])}) — workflow changes are pushed by a person")
    rc, gate = judge_report(repo, n, head, base, parse_iso(st["created_at"]))
    merge_gate(st, rc, gate, head)
    check_repo_setting(cwd, default, base, "pushing")
    # Local CI before the push. In remote mode there is no remote result for commits that were never pushed,
    # so the push proceeds and remote CI runs after it (as before #465).
    local = ci_step(cwd, n, st, head, retry, partial, lambda: ci_guardrail(cwd, head, st))
    # The local CI gate can run for up to an hour: what can change meanwhile is read again before the push,
    # as the PR path does after its CI wait (verify r8 #1).
    since = parse_iso(st["created_at"])
    rc, gate = judge_report(repo, n, head, base, since)
    merge_gate(st, rc, gate, head)
    comments = issue_comments(repo, n)
    check_others(session_login(), since, comments, issue_meta(repo, n))
    if st.get("rest_root") not in (None, "none"):   # the Diagnosis can have changed meanwhile too, as in run_pr (#673, #583)
        check_premise(comments)
    needed = check_platforms(cwd, repo, n, default, base, head, comments, partial, local, direct=True)
    # Everything below names `head`, never HEAD: another session can move HEAD
    # or switch the branch while the checks run (#392 verify r2 #1).
    commits, foreign, trapped = scan_commits(cwd, base, head, n)
    if not commits:
        raise Stop(f"nothing to push: {head[:7]} is already on origin/{default}")
    if foreign:
        raise Stop(f"commit(s) {', '.join(foreign)} do not reference #{n} — they are not this run's, not pushing")
    if trapped:
        raise Stop(f"commit(s) {', '.join(trapped)} carry a close keyword next to an issue reference — "
                   "GitHub would close the issue without /idd-close; not pushing")
    if git(cwd, "rev-parse", "HEAD") != head or git(cwd, "branch", "--show-current") != default:
        raise Stop("HEAD or the branch changed while the checks ran — not pushing")
    before_landing(cwd, repo, n, st, head, partial)
    check_push_rules(repo, default)   # again, last of all: a rule can be set while local CI runs
    held = guard(act="push", doing="pushing") if guard else None   # the token of the rest run, read again under its lock (#583)
    try:
        check_repo_setting(cwd, default, doing="pushing")   # and so can this one; after the wait for that lock, which can be long
        check_platforms_same(cwd, default, needed)
        partial.update({"verified_sha": head, "push_attempted": True, "push_from": base, "push_to": head, "count": len(commits),
                        "reviewed_base": base, "verify_url": gate.get("verify_url"), "default": default, "local_ci": local,
                        "low_in_scope": gate.get("low_in_scope") or 0})   # what a push found from it reports (earlier_push)
        write_result(cwd, n, dict(partial, status="stopped",
                                  reason=f"interrupted after the push started — {default} may already be at {head[:7]}; check it",
                                  interaction=st.get("interaction", "unknown")))
        # that one commit to that one branch, whatever push.followTags or push.recurseSubmodules say here
        rc, out, err = run_cmd([GIT, "-C", cwd, "push", "--no-follow-tags", "--recurse-submodules=no", "origin",
                                f"{head}:refs/heads/{default}"])
    finally:
        if held is not None:
            os.close(held)
    if rc != 0:
        # a push that fails here can have landed: the connection can end after origin took the commit. Origin says (#583)
        try:
            there = holds(cwd, default_tip(cwd, default), head)
        except Stop as exc:   # push_attempted stays true: not a refusal, and nothing is closed
            raise Stop(f"git push of {head[:7]} to {default} failed, and origin cannot be read, so it is not known whether it landed "
                       f"— not closing; check {default} on origin ({short_err(err)}; {exc})")
        if not there:
            partial["push_attempted"] = "refused"
            raise Stop(f"push rejected (no automatic rebase) — not closing: {err.strip()[:300]}")
    # Confirm on GitHub that the default branch now points at the verified commit (r3 #9).
    landed = (gh_json(["api", f"repos/{repo}/branches/{default}"], f"{default} on GitHub").get("commit") or {}).get("sha")
    if landed != head:
        raise Stop(f"pushed, but GitHub's {default} is at {str(landed)[:7]}, not {head[:7]} — check the remote before closing")
    return {"status": "pushed", "push_from": base, "push_to": head, "count": len(commits),
            "verified_sha": head, "reviewed_base": base, "verify_url": gate.get("verify_url"), "default": default,
            "local_ci": local, "low_in_scope": gate.get("low_in_scope") or 0, **ci_tries(partial)}


def write_final(cwd, n, result, lock_root, token):
    """Write the result of a call of run by the one rule of removal (removable), and claim the close of a merge once,
    under the lock of a rest run (r15 #1): a merged result already answered to another session stays, and this call
    gets closes false. A result that cannot be written gets result_file."""
    if result.get("status") == "stopped" and result.get("merge_attempted") is True:
        result["status"] = "merge-unconfirmed"   # a merge may have happened: a state of its own, kept until it is settled
    try:
        if result.get("status") not in ("merged", "merge-unconfirmed") and not removable(cwd, n):
            raise Stop("a result that may record a merge is kept here (it is settled by the next run of the close stage)")
        if result.get("status") == "merged" and lock_root:
            # a merge is recorded whatever the token is by now, but the right to close it is claimed once, under the
            # lock: a session that answered it first (a take-over that found it meanwhile) keeps it (r15 #1)
            with rest_lock(lock_root):
                kind, cur = result_kind(cwd, n)
                if kind == "merged" and cur.get("answered_to", "") not in ("", result.get("answered_to", "")):
                    result["closes"], result["claim"] = False, "other"
                    result["result_file"] = "not written: the merge was answered to another session first, which closes it"
                else:
                    write_result(cwd, n, result)
        elif result.get("status") == "merged" or not lock_root:   # a merge is recorded whatever the token is by now
            write_result(cwd, n, result)
        else:
            with rest_lock(lock_root):   # the token and the write under one lock
                why = displaced_in(cwd, int(n), token)
                if why:
                    raise Stop(why)
                write_result(cwd, n, result)
    except (OSError, Stop) as exc:
        result["result_file"] = f"not written: {exc}"
        if result.get("status") == "merged":   # the claim is not on disk: this answer does not close the issue (r16 #7)
            result["closes"], result["claim"] = False, "unwritten"   # nobody holds it: run again claims it (r17 #8)


@contextlib.contextmanager
def one_close_stage(cwd, n, token):
    """Hold the close stage of issue n at --cwd for this process (#517): two that run at once would each check a commit
    without seeing the other's failure. Yields why this one may not go on, or "". The lock is on an open file, as
    state_lock's: it ends with the process. Nothing is made where there is no run, or where the token is refused."""
    fd, why = None, ""
    try:
        if the_record(cwd, int(n)) is not None and not displaced_in(cwd, int(n), token):
            path = safe_path(os.path.join(state_dir(cwd), f"idd-all-close-{n}.lock"))
            fd = os.open(path, os.O_RDWR | os.O_CREAT | getattr(os, "O_NOFOLLOW", 0), 0o600)
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        why = "another close stage of this issue is running here: wait for its result"
    except (OSError, Stop) as exc:
        why = f"the lock of the close stage cannot be taken ({exc})"
    try:
        yield why
    finally:
        if fd is not None:
            os.close(fd)


def cmd_run(argv):
    a = parse(argv, {"--cwd": "value", "--repo": "value", "--issue": "value",
                     "--ci-timeout": "value", "--ci-grace": "value", "--rest-token": "value", "--retry": "value",
                     "--accept-report": "value", "--max-severity": "value"})
    if a is None or not common_ok(a) or a.get("--retry", "yes") != "yes" or ("--accept-report" in a) != ("--max-severity" in a) \
            or not re.match(r"^[0-9]+$", a.get("--accept-report", "0")) or a.get("--max-severity", "LOW") not in ACCEPT_LIMITS:
        return usage("run needs --cwd <dir> --repo owner/repo --issue <digits>, optionally --retry yes, and "
                     f"--accept-report <comment id> with --max-severity {'|'.join(ACCEPT_LIMITS)}")
    try:
        timeout = float(a["--ci-timeout"]) if "--ci-timeout" in a else None   # None: ci.remote_wait_seconds (remote_wait)
        grace = float(a.get("--ci-grace", 90))
        assert (timeout is None or (math.isfinite(timeout) and timeout >= 0)) and math.isfinite(grace) and grace >= 0
    except (ValueError, AssertionError):
        return usage("--ci-timeout and --ci-grace are non-negative seconds")
    if cloudsession.is_cloud():   # #416: before anything is read or written, whatever the run state says
        print(json.dumps({"status": "stopped", "reason": cloudsession.NO_MERGE, "interaction": "unknown"}, ensure_ascii=False))
        return 3
    with one_close_stage(os.path.realpath(a["--cwd"]), a["--issue"], a.get("--rest-token")) as busy:
        if busy:   # nothing is written: the result file is the other one's
            print(json.dumps({"status": "stopped", "reason": f"{busy} — nothing is merged or written by this call",
                              "interaction": "unknown"}, ensure_ascii=False))
            return 3
        return run_locked(a, timeout, grace)


def run_locked(a, timeout, grace):
    """The close stage itself, for a call of `run` that holds it (one_close_stage)."""
    cwd, repo, n = os.path.realpath(a["--cwd"]), a["--repo"], a["--issue"]
    rec = the_record(cwd, int(n))
    root = rec.get("rest_root") if rec else None
    token = a.get("--rest-token")
    lock_root = lock_root_of(cwd, int(n))   # a rest run: every write under its lock
    held = rest_lock(lock_root) if lock_root else contextlib.nullcontext()
    earlier = found_here = None
    try:
        with held:
            why = displaced_in(cwd, int(n), token)
            if not why and (rec is None or rec.get("repo") != repo or rec.get("issue") != int(n)):
                pass   # a result is read only for the run of this repository and issue: load_state stops below (r14 #6)
            elif not why:
                # The result of an earlier call: a merge this run answered (answered again), a merge that may have
                # happened (settled by GitHub, of any run of the issue), or anything else (removed when the one rule of
                # removal allows it: a result that may record a merge is never removed unsettled).
                was = result_kind(cwd, n)
                found_here = was[1]
                earlier = earlier_push(cwd, n, rec, was[1]) or earlier_merge(cwd, n, repo, (rec or {}).get("run_id"))
                if earlier is None or earlier[0] == "settled":
                    changed = False
                    if was[0] != "none" or os.path.lexists(result_path(cwd, n)):
                        # looked at again under the lock of the issue: a result written, or settled and removed, since it was
                        # read is not this call's to go on from (#668). A lock or a removal that fails stops the call below.
                        with state_lock(cwd, n):
                            changed = result_kind(cwd, n) != was
                            if not changed and (earlier is not None or removable(cwd, n)):
                                os.unlink(result_path(cwd, n))
                    earlier = ("unknown", "the result here was changed by another command while the pull request was read: it "
                               "is kept — run the close stage again") if changed else None
                elif earlier[0] == "merged" and earlier[1].get("answered_before"):
                    # answered to an earlier call: that call's session closes the issue, unless this is that session
                    # again (the same token, or no token: a run that names the issue has one session)
                    mine = reststate.digest(token) if token_given(token) and reststate.TOKEN_RE.match(token) else ""
                    ours = earlier[1].get("answered_to", "") == mine
                    earlier = ("merged", dict(earlier[1], closes=ours, claim="mine" if ours else "other"))
                elif earlier[0] == "merged":   # found now: this call is the first to answer it, and closes the issue
                    mine = reststate.digest(token) if token_given(token) and reststate.TOKEN_RE.match(token) else ""
                    found = dict(earlier[1], answered_to=mine, closes=True, claim="mine")
                    try:   # a merge is recorded whatever the token is by then; here it is still the run's
                        if result_kind(cwd, n) != was:   # over the result that was read only (#668): one changed meanwhile stays
                            raise Stop("the result here was changed by another command while the pull request was read")
                        write_result(cwd, n, found)   # under the lock of the issue
                    except Stop as exc:
                        earlier = ("unknown", f"{exc}: it is kept — run the close stage again")
                    except OSError as exc:   # answered merged all the same, but the claim is not on disk (r16 #7)
                        found = dict(found, result_file=f"not written: {exc}", closes=False, claim="unwritten")
                    if earlier[0] == "merged":
                        earlier = ("merged", found)
    except Stop as exc:   # the lock is held beyond the wait, or cannot be taken: nothing is written either
        why = f"{exc}, so the token cannot be checked"
    except OSError as exc:
        why = f"the result of the merge this run made could not be written ({exc.strerror or exc})"
    if why:   # the issue belongs to the session that holds the rest run: nothing is written or removed here
        print(json.dumps({"status": "stopped", "reason": f"{why} — the run stays at verified, and nothing is written here; "
                          "end this invocation: no record, no stop, no report", "interaction": "unattended"}, ensure_ascii=False))
        return 3
    if earlier is not None:   # merged before (0), or a merge that may have happened and cannot be read now (3, result kept)
        word, result = earlier
        if word in ("merged", "pushed"):
            print(json.dumps(result, ensure_ascii=False))
            return 0
        if rec.get("path") == "direct-commit":   # a push that may have landed (earlier_push)
            print(json.dumps({"status": "stopped", "reason": result, "push_attempted": True,
                              "interaction": rec.get("interaction", "unknown")}, ensure_ascii=False))
            return 3
        print(json.dumps({"status": "merge-unconfirmed", "reason": result,
                          "interaction": (rec or {}).get("interaction", "unknown")}, ensure_ascii=False))
        return 3
    # the failed commit an earlier call named stays in every result after it, whatever this call stops on (#940)
    st, partial = {}, {k: v for k, v in (found_here if isinstance(found_here, dict) else {}).items() if k == "ci_failed_commit"}
    try:
        st = load_state(cwd, repo, n)
        partial["run_id"] = st.get("run_id")   # in the result written before the merge call, so that a run started again finds it
        rest = rest_review(cwd, int(n))   # read here too: --review can be added to a rest run after init recorded this issue
        if st.get("review"):
            raise Stop("--review: the run stays at verified (no merge, no close)")
        if rest == "on":
            raise Stop("--review: the run stays at verified (no merge, no close) — the rest run has --review "
                       "and has this issue in flight")
        if rest == "elsewhere":
            raise Stop("a rest run at this --cwd has this issue in flight in a directory of its own: the run stays at "
                       "verified — the pipeline of the issue is to run in that directory, not here")
        if rest == "unreadable" and st.get("rest_root") not in (None, "none"):
            raise Stop("the rest run of this issue cannot be found (its state cannot be read, the run has ended, or it does not "
                       "have this issue in flight in this directory), so its review flag is unknown: the run stays at verified")
        if rest == "unreadable":
            raise Stop("a rest run state at this --cwd cannot be read, so its review flag is unknown: the run stays at verified "
                       "— when no rest run is going on here, delete .claude/.idd/state/idd-all-rest.json")
        guard = rest_token_guard(cwd, int(n), st.get("rest_root"), a.get("--rest-token"))
        if stopped_run(cwd, int(n), st.get("rest_root")):
            raise Stop("the rest run was stopped (rest-queue.py stop): it merges nothing more and pushes nothing more — the run stays at verified")
        if st.get("in_chain"):
            raise Stop("--in-chain: /idd-all-chain owns the cluster PR (no merge, no close)")
        if st.get("path") != st.get("requested_path"):
            raise Stop(f"the run is on the {st.get('path')} path and the {st.get('requested_path')} path was asked for "
                       "— stays at verified; a person decides where the change goes")
        question_guard(st, int(n))
        known = gh_json(["repo", "view", repo, "--json", "viewerPermission,defaultBranchRef"], "the repo permission")
        perm, real = known.get("viewerPermission"), (known.get("defaultBranchRef") or {}).get("name")
        if real != st.get("default"):   # what a push publishes and where it lands is judged by this name (#481 r7 #33)
            raise Stop(f"the default branch of {repo} is {real or 'not readable'}, and the run recorded {st.get('default')} — "
                       "not merging or pushing")
        if perm not in WRITE_PERMS:
            raise Stop(f"this account has {perm or 'no'} permission on {repo}; the close stage runs only where it can write")
        check_origin(cwd, repo)
        me = session_login()
        since = parse_iso(st["created_at"])
        comments = issue_comments(repo, n)
        meta = issue_meta(repo, n)
        issue = issue_view(repo, n)
        check_meeting(comments)
        check_issue_authors(repo, meta)
        check_others(me, since, comments, meta)
        corrections = check_intent(repo, n, st, comments, issue)
        if st.get("rest_root") not in (None, "none"):   # no person named the issue (#673)
            check_premise(comments)
        partial["proposed_corrections"] = corrections   # in the result written before the merge call too
        accept = accept_request(cwd, n, st, a, comments) if "--accept-report" in a else None
        if st.get("path") == "PR":
            result = run_pr(st, cwd, repo, n, timeout, grace, partial, guard, retry="--retry" in a, accept=accept,
                            reaccept=lambda now_comments: accept_request(cwd, n, st, a, now_comments), earlier=found_here)
        elif st.get("path") == "direct-commit":
            result = run_direct(st, cwd, repo, n, partial, guard, retry="--retry" in a)
        else:
            raise Stop("the run state has no path")
        result["done_at"] = iso(now())
        result["proposed_corrections"] = corrections
        if result.get("status") == "merged":   # this call answers the merge first, and its session closes the issue
            result["answered_to"] = reststate.digest(token) if token_given(token) and reststate.TOKEN_RE.match(token) else ""
            result["closes"], result["claim"] = True, "mine"
        code = 0
    except Stop as exc:
        result, code = dict(partial, status="stopped", reason=str(exc)), 3
    except Exception as exc:  # fail closed: a crash is a stop, with whatever was already done
        result, code = dict(partial, status="stopped", reason=f"internal error: {exc.__class__.__name__}: {exc}"), 3
    result["interaction"] = st.get("interaction", "unknown")
    result["run_id"] = st.get("run_id")   # delete-branch acts only on a result of the run its run state names (#644)
    if rec is not None and (rec.get("repo") != repo or rec.get("issue") != int(n)):
        result["result_file"] = "not written: the run of the issue here is not one of this repository and issue (r15 #9)"
        print(json.dumps(result, ensure_ascii=False))
        return code
    write_final(cwd, n, result, lock_root, token)
    print(json.dumps(result, ensure_ascii=False))
    return code


# ── confirm-close ──────────────────────────────────────────────────────────

def keep_the_branch_locked(cwd, n):
    """Write into the run of the issue that its branch is kept. For a caller that holds the lock of the issue: the record
    is read under it, so that no newer one is written over. The other way round the record stays as it is: a branch that
    either call asked to keep is not deleted (#668)."""
    st = the_record(cwd, int(n))
    if st and st.get("merged_branch") != "keep":
        write_state(cwd, n, dict(st, merged_branch="keep"))


def settle_into(cwd, n, seen, found, asked):
    """Write the merged result `found` (None: the one that is there stays) over the result that was read (`seen`: its kind and content), and the branch to keep
    when this call asks for it, all under the lock of the issue. False, and nothing written, when another command changed
    the result or the run of the issue since: `seen` holds the run as well (#668)."""
    with state_lock(cwd, n):
        if (*result_kind(cwd, n), the_record(cwd, int(n))) != seen:
            return False
        if asked == "keep":
            keep_the_branch_locked(cwd, n)
        if found is not None:
            write_result_atomic(cwd, n, found)
        return True


def cmd_settle(argv):
    """settle-merge --cwd C --repo O/R --issue N [--rest-token K]: what an earlier close stage left at C is settled, and
    nothing is merged (#668). The answer is one JSON line; the states are a closed list:
      none        (0) nothing that may record a merge is there: init can write its run
      not-merged  (0) a merge may have happened and GitHub reads the pull request as open or closed: the result and the
                  run it goes with are removed, so the next init starts from the arguments of this call
      merged      (0) the pull request is merged. `closes` true: this session closes the issue (claim mine). `closes`
                  false: another session does (claim other), or the claim could not be written (unwritten)
      unsettled   (3) it cannot be read whether a merge happened: everything is kept
    A merge answered to a session whose token is no longer the run's is handed to the session that gives the run's token
    when GitHub reads the issue as open: a person makes sure the earlier session has stopped before a take-over (what a
    rest run does not guard against, 6), and a claim only says that a session once had the close, not that it made it.
    With --merged-branch keep (the value of this call), a merge this session closes keeps its branch whatever the record
    of the earlier run says. Exit 4, and nothing changed, where the one decision refuses the token at C."""
    a = parse(argv, {"--cwd": "value", "--repo": "value", "--issue": "value", "--rest-token": "value",
                     "--merged-branch": "value"})
    if a is None or not common_ok(a) or a.get("--merged-branch", "keep") not in MERGED_BRANCH:
        return usage("settle-merge needs --cwd <dir> --repo owner/repo --issue <digits> [--rest-token K] "
                     "[--merged-branch delete|keep]")
    cwd, repo, n, token = os.path.realpath(a["--cwd"]), a["--repo"], a["--issue"], a.get("--rest-token")

    changed = ("the result or the run here was changed by another command while the pull request was read: everything is "
               "kept — settle it again")

    def answer(status, exit_code=0, /, **more):   # positional: no field of a result file can set them
        print(json.dumps(dict(more, status=status), ensure_ascii=False))
        return exit_code

    if cloudsession.is_cloud() and result_kind(cwd, n)[0] not in ("none", "other"):   # #416: a merge is not closed from here
        return answer("unsettled", 3, reason=f"the result here may record a merge, and {cloudsession.NO_MERGE}")
    try:
        root = lock_root_of(cwd, int(n))
        with (rest_lock(root) if root else contextlib.nullcontext()):
            why = displaced_in(cwd, int(n), token)
            if why:
                print(f"close-stage: {why} — nothing is settled; {ended_here(n, token)}", file=sys.stderr)
                return 4
            seen = (*result_kind(cwd, n), the_record(cwd, int(n)))
            kind, prior, rec = seen
            mine = mine_of(token)
            if kind in ("none", "other"):
                return answer("none")
            if kind == "merged":
                if prior.get("repo", repo) != repo or prior.get("issue", int(n)) != int(n):
                    return answer("unsettled", 3, reason="the result here records a merge of another repository or issue: it is kept")
                if prior.get("answered_to", "") == mine:
                    if not settle_into(cwd, n, seen, None, a.get("--merged-branch")):
                        return answer("unsettled", 3, reason=changed)
                    return answer("merged", **dict({k: v for k, v in prior.items() if k != "status"}, closes=True, claim="mine"))
                # without a token nobody said that the earlier session stopped, and GitHub is not asked
                state = gh_json(["issue", "view", n, "--repo", repo, "--json", "state"], f"the state of #{n}").get("state") if mine else None
                if state != "OPEN":
                    return answer("merged", **dict({k: v for k, v in prior.items() if k != "status"}, closes=False,
                                                   claim="other", issue_state=state))
                found = dict(prior, answered_to=mine, taken_from=prior.get("answered_to", ""), closes=True, claim="mine")
            else:
                word, found = earlier_merge(cwd, n, repo, (rec or {}).get("run_id")) or ("settled", None)
                if word == "unknown":
                    return answer("unsettled", 3, reason=found)
                if word == "settled":
                    with state_lock(cwd, n):
                        if (*result_kind(cwd, n), the_record(cwd, int(n))) != seen:   # changed while GitHub was read
                            return answer("unsettled", 3, reason=changed)
                        for path in (state_path(cwd, n), result_path(cwd, n)):   # the record of the merge goes last
                            if os.path.lexists(path):
                                os.unlink(path)
                    return answer("not-merged", pr=prior.get("pr"))
                found = dict(found, answered_to=mine, closes=True, claim="mine")
            try:
                if not settle_into(cwd, n, seen, found, a.get("--merged-branch")):
                    return answer("unsettled", 3, reason=changed)
            except (OSError, Stop) as exc:   # merged all the same; nobody holds the close (as run answers it, r16 #7)
                found = dict(found, result_file=f"not written: {exc}", closes=False, claim="unwritten")
            return answer("merged", **{k: v for k, v in found.items() if k != "status"})
    except Busy as exc:
        print(f"close-stage: {exc} — nothing is settled; end this invocation: no record, no stop, no report", file=sys.stderr)
        return 4
    except (Stop, OSError) as exc:
        why = displaced_in(cwd, int(n), token)   # the lock could not be taken: the decision is read without it, as init does
        if why:
            print(f"close-stage: {why} ({exc}) — nothing is settled; {ended_here(n, token)}", file=sys.stderr)
            return 4
        return answer("unsettled", 3, reason=str(exc))


def cmd_confirm(argv):
    a = parse(argv, {"--cwd": "value", "--repo": "value", "--issue": "value"})
    if a is None or not common_ok(a):
        return usage("confirm-close needs --cwd --repo --issue")
    if cloudsession.is_cloud():   # #416
        print(json.dumps({"status": "not_confirmed", "reason": cloudsession.NO_MERGE}, ensure_ascii=False))
        return 3
    cwd, repo, n = a["--cwd"], a["--repo"], a["--issue"]
    try:
        try:
            with open(result_path(cwd, n), encoding="utf-8") as fh:
                res = json.load(fh)
        except (OSError, ValueError):
            raise Stop("no close-stage result for this issue")
        if res.get("status") not in ("merged", "pushed") or not res.get("done_at"):
            raise Stop("the close stage did not merge or push, so there is nothing to confirm")
        # GitHub's own clock where GitHub recorded the event (the merge); the local clock, with slack, for a push.
        since = parse_iso(res["merged_at"]) - 5 if res.get("merged_at") else parse_iso(res["done_at"]) - 300
        state = gh_json(["issue", "view", n, "--repo", repo, "--json", "state"], "the issue state").get("state")
        if state != "CLOSED":
            raise Stop(f"the issue is {state}")
        me = session_login()
        comments = gh_paginated(f"repos/{repo}/issues/{n}/comments",
                                "[.[] | {html_url, login: .user.login, created_at, body}]", f"the comments of #{n}")
        # Positive confirmation, not the audit classifier: that one may only veto
        # (check-closed-without-summary.sh --issue, "MAY VETO. IT MAY NOT PERMIT"),
        # and counts prose mentions. /idd-close writes the canonical heading.
        ok = [c for c in comments if c.get("login") == me
              and (c.get("body") or "").lstrip("\ufeff").lstrip().split("\n", 1)[0].strip() == "## Closing Summary"
              and parse_iso(c.get("created_at", "1970-01-01T00:00:00Z")) >= since]
        if not ok:
            raise Stop("no '## Closing Summary' comment by this account after the merge or push")
        print(json.dumps({"status": "closed", "summary_url": ok[-1].get("html_url")}, ensure_ascii=False))
        return 0
    except Stop as exc:
        print(json.dumps({"status": "not_confirmed", "reason": str(exc)}, ensure_ascii=False))
        return 3
    except Exception as exc:
        print(json.dumps({"status": "not_confirmed", "reason": f"internal error: {exc.__class__.__name__}: {exc}"}))
        return 3


# ── delete-branch: after the merge, the run's branch goes (#644) ───────────
# Every check that guards a deletion runs here, in the process that deletes. Nothing in this section changes the
# result's status: the merge already happened, and a branch that stays is reported, not an error of the run.

def short_err(text):
    return " ".join((text or "").split())[:300]


PR_LIST_LIMIT = 100   # entries asked for per list; a list that holds this many may have been cut


def other_open_prs(repo, branch):
    """Open pull requests of the repository that use the branch as their head or as their base: [(number, role)].
    GitHub closes the first kind when the branch is deleted and changes the base of the second; restoring the branch
    undoes neither. A pull request from a fork whose head branch has the same name is about another branch; one from
    a fork based on this branch is of the second kind. The head list is read first, and a pull request found there
    is enough: the base list is not read then. A list that holds PR_LIST_LIMIT entries, counted before pull requests
    from forks are left out, may have been cut: it stops (Stop) like a list that cannot be read."""
    for flag, role in (("--head", "head"), ("--base", "base")):
        rows = gh_json(["pr", "list", "--repo", repo, "--state", "open", flag, branch, "--limit", str(PR_LIST_LIMIT),
                        "--json", "number,isCrossRepository"], f"the open pull requests with {branch} as their {role}")
        if not isinstance(rows, list):
            raise Stop(f"the list of open pull requests with {branch} as their {role} is not a list")
        if len(rows) >= PR_LIST_LIMIT:
            raise Stop(f"the list of open pull requests with {branch} as their {role} stopped at {PR_LIST_LIMIT} entries")
        found = []
        for row in rows:
            if not isinstance(row, dict) or isinstance(row.get("number"), bool) or not isinstance(row.get("number"), int):
                raise Stop(f"an entry of the open pull requests with {branch} as their {role} has no number")
            if role == "head" and row.get("isCrossRepository") is True:
                continue
            found.append((row["number"], role))
        if found:
            return found
    return []


def remote_tips(cwd, ref):
    """(tips, error): the commits origin has under `ref` (an empty list when it has none), or None and why."""
    rc, out, err = run_cmd([GIT, "-C", cwd, "ls-remote", "origin", ref])
    if rc != 0:
        return None, short_err(err) or f"git ls-remote exited {rc}"
    return [parts[0] for parts in (line.split() for line in out.splitlines()) if parts[1:] == [ref]], None


def fetch_default(cwd, default):
    """Bring refs/remotes/origin/<default> up to the remote's commit, whatever refspec the clone has (#652): with one that
    leaves the default branch out, a plain `git fetch origin <default>` succeeds and moves nothing. (ok, git's message)."""
    rc, out, err = run_cmd([GIT, "-C", cwd, "fetch", "-q", "origin", f"+refs/heads/{default}:refs/remotes/origin/{default}"])
    return rc == 0, short_err(err) or f"exit {rc}"


def runs_on_delete(cwd, default):
    """Why deleting a branch on the remote can start a workflow, or "" (#651). GitHub starts an `on: delete` workflow only
    from a file on the default branch (its documentation of the `delete` event), so that is the one tree read. Which of
    them publish is not judged: any workflow for the event, and any whose events cannot be read, counts."""
    ok, err = fetch_default(cwd, default)
    if not ok:
        return f"could not fetch {default} to see whether a workflow runs when a branch is deleted ({err})"
    try:
        files = workflow_files(cwd, f"refs/remotes/origin/{default}")
    except Stop as exc:
        return f"could not tell whether a workflow runs when a branch is deleted ({exc})"
    for path, text in files:
        events = workflows.on_events(text)
        if events is None:
            return f"the events of {path} cannot be read, so it may run when a branch is deleted"
        if "delete" in events:
            return f"{path} runs when a branch is deleted"
    return ""


def delete_remote_branch(cwd, repo, branch, sha, default, mark, pending=False):
    """(outcome, reason): deleted, absent, unknown, or kept with why. The caller has checked that origin is the
    repository. The open pull requests are listed before the tip is read, so the tip compared is the one read last
    before the deletion. `mark` records the coming deletion in the result record and raises when it cannot.
    When the push exits non-zero the remote is read again: the outcome is what the remote has, not the exit code.
    `pending`: an earlier call recorded this branch as deleting or unknown, so a remote that cannot be read now is
    unknown, not kept (the branch may be gone, and restore keeps the push). The push deletes the branch only while its
    tip is still the verified commit (a lease on that one value, #650): it is the one use of a --force… option here, and
    it makes the deletion stricter. No lock spans the list of pull requests and the deletion (named limit)."""
    ref = f"refs/heads/{branch}"
    tips, err = remote_tips(cwd, ref)
    if tips is None:
        return ("unknown" if pending else "kept"), f"could not read the remote branch: {err}"
    if not tips:
        return "absent", None
    try:
        others = other_open_prs(repo, branch)
    except Stop as exc:
        return "kept", f"could not list the open pull requests that use the branch ({exc})"
    if others:
        number, role = others[0]
        effect = "deleting the branch would close it" if role == "head" else "deleting the branch would change its base"
        return "kept", f"pull request #{number} is open with this branch as its {role} branch: {effect}"
    starts = runs_on_delete(cwd, default)
    if starts:
        return "kept", starts
    tips, err = remote_tips(cwd, ref)
    if tips is None:
        return ("unknown" if pending else "kept"), f"could not read the remote branch: {err}"
    if not tips:
        return "absent", None
    if tips != [sha]:
        return "kept", f"its tip is {tips[0][:7]}, not the pull request's head {sha[:7]}"
    try:
        mark("remote")
    except Exception as exc:
        return "kept", f"could not record the deletion before making it: {exc}"
    rc, out, err = run_cmd([GIT, "-C", cwd, "push", f"--force-with-lease={ref}:{sha}", "origin", "--delete", ref])
    if rc == 0:
        return "deleted", None
    failed = f"git push origin --delete failed: {short_err(err) or 'exit ' + str(rc)}"
    tips, err = remote_tips(cwd, ref)
    if tips is None:
        return "unknown", f"{failed}; the remote could not be read afterwards ({err})"
    if not tips:
        return "deleted", None
    if tips != [sha]:
        return "kept", f"its tip moved to {tips[0][:7]} before the deletion (the pull request's head is {sha[:7]})"
    return "kept", failed


def rebasing(cwd, ref):
    """True when a working tree of this repository is in the middle of a rebase of `ref` (#652). `git worktree list` shows
    it on no branch then; the rebase keeps the branch's name in its folder in the git directory of that tree. Stop when
    one of these files is there and cannot be read."""
    common = git(cwd, "rev-parse", "--git-common-dir")
    common = os.path.realpath(common if os.path.isabs(common) else os.path.join(cwd, common))
    trees = os.path.join(common, "worktrees")
    try:   # only "there is no such file" means no rebase; os.path.lexists and isdir say False for any error
        try:
            dirs = [common] + [os.path.join(trees, d) for d in os.listdir(trees)]
        except FileNotFoundError:
            dirs = [common]
        for d in dirs:
            for kind in ("rebase-merge", "rebase-apply"):
                try:
                    with open(os.path.join(d, kind, "head-name"), encoding="utf-8", errors="replace") as fh:
                        if fh.read().strip() == ref:
                            return True
                except FileNotFoundError:
                    pass
    except OSError as exc:
        raise Stop(f"could not tell whether a worktree is rebasing the branch ({exc.strerror or exc})")
    return False


def local_tip_of(cwd, ref):
    """(the commit of `ref` or "", None), or (None, why) when git cannot say. A name git does not resolve is absent only
    when git also lists no such ref and reports no trouble (#652)."""
    rc, out, err = run_cmd([GIT, "-C", cwd, "rev-parse", "-q", "--verify", ref + "^{commit}"])
    if rc == 0 and out.strip():
        return out.strip(), None
    rc, out, err = run_cmd([GIT, "-C", cwd, "for-each-ref", "--format=%(refname)", ref])
    if rc == 0 and not out.strip() and not err.strip():
        return "", None
    return None, short_err(err) or f"git for-each-ref exited {rc}"


def delete_local_branch(cwd, branch, sha, default, mark, notes):
    """(outcome, reason, default_updated). `notes` gets `config_section` when the branch's section of the clone's git
    config could not be removed. The clone leaves the branch first; the ref is deleted only while its tip is `sha`.
    default_updated: the default branch holds origin/<default> as just fetched (a fast-forward-only merge succeeds
    exactly then, also when it moves nothing). `mark` records the coming deletion and raises when it cannot."""
    ref = f"refs/heads/{branch}"
    rc, out, err = run_cmd([GIT, "-C", cwd, "symbolic-ref", "-q", ref])
    if rc == 0:   # rev-parse and update-ref would both follow it to another branch
        return "kept", "it is a symbolic ref (deleting through it would delete the branch it points to)", False
    tip, why = local_tip_of(cwd, ref)
    if tip is None:
        return "kept", f"could not read the local branch: {why}", False
    if not tip:
        return "absent", None, False
    if tip != sha:
        return "kept", f"its tip is {tip[:7]}, not the pull request's head {sha[:7]}", False
    top = os.path.realpath(git(cwd, "rev-parse", "--show-toplevel"))
    where = None
    for line in git(cwd, "worktree", "list", "--porcelain").splitlines():
        if line.startswith("worktree "):
            where = os.path.realpath(line[len("worktree "):])
        elif line == f"branch {ref}" and where != top:
            return "kept", "it is checked out in another worktree", False
    if rebasing(cwd, ref):
        return "kept", "it is being rebased in a worktree of this repository", False
    updated = False
    if git(cwd, "branch", "--show-current") == branch:
        # "--": a branch, never a path of that name. --no-overwrite-ignore: an ignored file of the working tree at a
        # path the default branch tracks stops the checkout, as an untracked file that is not ignored already does.
        rc, out, err = run_cmd([GIT, "-C", cwd, "checkout", "-q", "--no-overwrite-ignore", default, "--"])
        if rc != 0:
            return "kept", f"could not check out {default}: {short_err(err) or 'exit ' + str(rc)}", False
        if fetch_default(cwd, default)[0]:
            rc, out, err = run_cmd([GIT, "-C", cwd, "merge", "-q", "--ff-only", "--no-overwrite-ignore",
                                    f"refs/remotes/origin/{default}"])
            updated = rc == 0
    try:
        mark("local")
    except Exception as exc:
        return "kept", f"could not record the deletion before making it: {exc}", updated
    rc, out, err = run_cmd([GIT, "-C", cwd, "update-ref", "--no-deref", "-d", ref, sha])   # deletes only while the tip is still sha
    if rc != 0:
        return "kept", f"git update-ref -d failed: {short_err(err) or 'exit ' + str(rc)}", updated
    rc, out, err = run_cmd([GIT, "-C", cwd, "config", "--remove-section", f"branch.{branch}"])
    if rc != 0:   # also when there is no section: only one that is still there is worth a word (#652)
        left, names, _ = run_cmd([GIT, "-C", cwd, "config", "--local", "--name-only", "-z", "--list"])
        if left != 0 or any(name.startswith(f"branch.{branch}.") for name in names.split("\0")):
            notes["config_section"] = f"not removed: {short_err(err) or 'exit ' + str(rc)}"
    return "deleted", None, updated


def restore_commands(cleanup, branch, sha, pr):
    """What brings back what was deleted: the local branch from the pull request's head ref, the remote one from the
    commit. A side recorded as deleting (the deletion is under way) counts as deleted; a remote side recorded as
    unknown counts too: its deletion could not be confirmed either way."""
    remote, local = cleanup.get("remote"), cleanup.get("local")
    remote_gone = remote in ("deleted", "deleting", "unknown")
    cmds = []
    if local in ("deleted", "deleting") or (local == "absent" and remote_gone):
        cmds.append(f"git fetch origin refs/pull/{pr}/head:refs/heads/{branch}")
    if remote_gone:
        cmds.append(f"git push origin {sha}:refs/heads/{branch}")   # the commit, never the local branch: it can hold unpushed commits
    return cmds


def ref_format_ok(cwd, name):
    """True when git accepts `name` as a branch name (`main.lock` passes BRANCH_RE and is not one)."""
    rc, out, err = run_cmd([GIT, "-C", cwd, "check-ref-format", "--branch", name])
    return rc == 0 and out.strip() == name


def write_result_atomic(cwd, n, result):
    """Replace the result file in one step: a crash halfway leaves the record of the merge as it was."""
    path = result_path(cwd, n)
    fd, tmp = tempfile.mkstemp(prefix=os.path.basename(path) + ".", suffix=".tmp", dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(result, fh, ensure_ascii=False)
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def cmd_delete_branch(argv):
    a = parse(argv, {"--cwd": "value", "--repo": "value", "--issue": "value"})
    if a is None or not common_ok(a):
        return usage("delete-branch needs --cwd <dir> --repo owner/repo --issue <digits>")
    if cloudsession.is_cloud():   # #416
        print(json.dumps({"status": "skipped", "reason": f"{cloudsession.NO_MERGE}; no branch is deleted"}, ensure_ascii=False))
        return 3
    cwd, repo, n = os.path.realpath(a["--cwd"]), a["--repo"], a["--issue"]
    try:
        try:
            with open(result_path(cwd, n), encoding="utf-8") as fh:
                res = json.load(fh)
        except (OSError, ValueError):
            raise Stop("no close-stage result for this issue — nothing was merged by this run")
        if not isinstance(res, dict) or res.get("status") != "merged":
            status = res.get("status") if isinstance(res, dict) else None
            raise Stop(f"the close stage did not merge a pull request (result status: {status}) — no branch to delete")
        st = read_state(cwd, repo, n)
        if "merged_branch" not in st:
            raise Stop("the run state has no merged_branch field (written by an older close-stage, or edited) — keeping the branch")
        if st["merged_branch"] not in MERGED_BRANCH:
            raise Stop(f"the run state's merged_branch is {json.dumps(st['merged_branch'], ensure_ascii=False)[:60]}, "
                       "not delete or keep — keeping the branch")
        if st.get("path") != "PR":
            raise Stop(f"the run's path is {st.get('path')}, not PR — it has no branch of its own to delete")
        branch, default = st.get("branch"), st.get("default")
        if not isinstance(default, str) or not BRANCH_RE.match(default) or not ref_format_ok(cwd, default):
            raise Stop("the run state's default branch is not a plain branch name — keeping the branch")
        if not isinstance(branch, str) or not BRANCH_RE.match(branch) or not ref_format_ok(cwd, branch):
            raise Stop("the run state's branch is not a plain branch name — keeping the branch")
        if branch == default:
            raise Stop(f"the run state names the default branch ({default}) as the run's branch — never deleted")
        pr, sha = res.get("pr"), res.get("verified_sha")
        if isinstance(pr, bool) or not isinstance(pr, int) or not isinstance(sha, str) or not SHA_RE.match(sha):
            raise Stop("the result record does not name the pull request and the verified commit — keeping the branch")
        run_id = st.get("run_id")
        if not isinstance(run_id, str) or res.get("run_id") != run_id:
            raise Stop("the result record does not carry this run's run_id (a record of another run, or one written by "
                       "an older close-stage) — keeping the branch")
        # What an earlier call of this run already deleted. The record is about what the run did, not about what this
        # call sees: such a side is not handled again, so `restore` keeps the command that brings it back, and a branch
        # of that name that exists again is no longer the run's.
        prev = res.get("branch_cleanup")
        if not isinstance(prev, dict) or (prev.get("branch"), prev.get("sha"), prev.get("pr")) != (branch, sha, pr):
            prev = {}
        done = {side for side in ("remote", "local") if prev.get(side) == "deleted"}
        # an earlier call ended mid-way (deleting), or could not confirm its remote deletion (unknown)
        deleting = {side for side in ("remote", "local") if prev.get(side) == "deleting"} \
            | ({"remote"} if prev.get("remote") == "unknown" else set())
        if st["merged_branch"] == "keep":
            print(json.dumps({"status": "kept", "branch": branch,
                              "reason": "the run keeps its branch (--keep-branch, or merged_branch: keep in the config)"},
                             ensure_ascii=False))
            return 0
    except Stop as exc:
        print(json.dumps({"status": "skipped", "reason": str(exc)}, ensure_ascii=False))
        return 3
    except Exception as exc:   # nothing was deleted yet: an error here is a skip
        print(json.dumps({"status": "skipped", "reason": f"internal error: {exc.__class__.__name__}: {exc}"}, ensure_ascii=False))
        return 3

    # From here on a branch may already be gone, so nothing below ends as "skipped": every failure is a kept branch.
    why = None
    try:
        view = gh_json(["pr", "view", str(pr), "--repo", repo, "--json", "state,headRefName,headRefOid,isCrossRepository"],
                       f"PR #{pr}")
        if view.get("state") != "MERGED":
            why = f"PR #{pr} reads {view.get('state')}, not MERGED"
        elif view.get("isCrossRepository") is not False:
            why = f"PR #{pr} is from a fork"
        elif view.get("headRefName") != branch:
            why = f"the head branch of PR #{pr} is {view.get('headRefName')}, not the run's branch {branch}"
        elif view.get("headRefOid") != sha:
            why = f"the head commit of PR #{pr} is {str(view.get('headRefOid'))[:7]}, not the verified commit {sha[:7]}"
    except Stop as exc:
        why = str(exc)
    except Exception as exc:
        why = f"could not read PR #{pr}: {exc.__class__.__name__}: {exc}"
    if not why:
        try:
            check_origin(cwd, repo)   # the remote side pushes to it, the local side fetches from it
        except Stop as exc:
            why = str(exc)
        except Exception as exc:
            why = f"could not read the clone's origin: {exc.__class__.__name__}: {exc}"
    out = {"branch": branch, "sha": sha, "pr": pr}
    known = dict(out, **{side: "deleted" for side in done})   # what the record says when the next deletion starts

    def record(cleanup):
        """Write `cleanup` as branch_cleanup, only into this run's merged result record. It is read again and written
        under the lock of the issue, as every other write of a result, so that none written meanwhile is lost (#761)."""
        with state_lock(cwd, n):
            with open(result_path(cwd, n), encoding="utf-8") as fh:
                current = json.load(fh)
            if not isinstance(current, dict) or current.get("status") != "merged" \
                    or (current.get("pr"), current.get("verified_sha"), current.get("run_id")) != (pr, sha, run_id):
                raise Stop("the result record changed while the branches were handled")
            current["branch_cleanup"] = cleanup
            write_result_atomic(cwd, n, current)

    def mark(side):
        pending = dict(known, **{side: "deleting"})
        pending["restore"] = restore_commands(pending, branch, sha, pr)
        record(pending)

    remote, remote_why = ("deleted", None) if "remote" in done else ("kept", why)
    local, local_why, updated = ("deleted", None, prev.get("default_updated") is True) if "local" in done else ("kept", why, False)
    if why and "remote" in deleting:   # it may be gone, and nothing here may be asked of origin
        remote, remote_why = "unknown", f"{why}; an earlier call recorded the branch as being deleted"
    if why and "local" in deleting:
        if local_tip_of(cwd, f"refs/heads/{branch}")[0] == "":
            local, local_why = "deleted", None
    if not why and "remote" not in done:
        try:
            remote, remote_why = delete_remote_branch(cwd, repo, branch, sha, default, mark, pending="remote" in deleting)
        except Exception as exc:
            remote, remote_why = "kept", f"{exc.__class__.__name__}: {exc}" if not isinstance(exc, Stop) else str(exc)
        if remote == "absent" and "remote" in deleting:
            remote = "deleted"
    known["remote"] = remote
    notes = {}
    if not why and "local" not in done:
        try:
            local, local_why, updated = delete_local_branch(cwd, branch, sha, default, mark, notes)
        except Exception as exc:
            local, local_why = "kept", f"{exc.__class__.__name__}: {exc}" if not isinstance(exc, Stop) else str(exc)
        if local == "absent" and "local" in deleting:
            local = "deleted"
    out["remote"] = remote
    if remote in ("kept", "unknown"):
        out["remote_reason"] = remote_why
    out["local"] = local
    if local == "kept":
        out["local_reason"] = local_why
    out.update(notes)
    try:
        out["now_on"] = git(cwd, "branch", "--show-current") or "HEAD"   # HEAD: detached
    except Stop:
        out["now_on"] = "unknown"
    out["default_updated"] = updated
    out["restore"] = restore_commands(out, branch, sha, pr)
    printed = dict(out, status="done")
    try:
        record(out)
    except Exception as exc:   # any error (a record nested too deep to read included) ends here, not in a traceback
        detail = str(exc) if isinstance(exc, (Stop, OSError, ValueError)) else f"{exc.__class__.__name__}: {exc}"
        printed["result_file"] = f"not written: {detail}"
    print(json.dumps(printed, ensure_ascii=False))
    return 0


# ── pr-check: may the run open its pull request without asking? ────────────
# The SKILL's 權限 section: opening the pull request is reversible (it can be closed and edited)
# unless it notifies a person or would close the issue on merge. The privacy self-review of the
# text is the model's; this check covers what a program can decide.

# An @ before a letter or digit, unless a letter or digit comes right before it (an e-mail address, a version
# pin such as pkg@1.2). Wider than what GitHub notifies on (code spans count too): the extra cases only ask.
# An @ written as a character reference is counted whatever follows it.
MENTION_RE = re.compile(r"(?<![A-Za-z0-9])@[A-Za-z0-9][A-Za-z0-9-]*|&#0*64;|&#[xX]0*40;|&commat;")
BRANCH_RE = re.compile(r"^[A-Za-z0-9._/][A-Za-z0-9._/-]*$")


def asks(title, body):
    """The reason in the text of a pull request for which the run must ask first, or None."""
    if not title.strip():
        return "the title is empty — the run did not set the pull request's title"
    text = title + "\n" + body
    mention = MENTION_RE.search(text)
    if mention:
        return f"the title or the body mentions an account ({mention.group(0)[:40]}): a notification cannot be recalled"
    hits = trap_hits(text)
    if hits:
        return "a close keyword next to an issue reference in the title or the body: " + ", ".join(h[:40] for h in hits[:3])
    return None


def owners_asked(cwd, default, sha, agreed=False, person=False):
    """The reason to ask a person because GitHub would ask an owner named in CODEOWNERS to review `sha`, or None; Unread
    when that cannot be told (lib/codeowners.py, #982). The default branch is fetched first: a CODEOWNERS file added
    during the run counts (verify r8 #7). `agreed`: a person agreed that the owners are asked in this rest run; that
    answers this one reason, and not a file that cannot be judged. `person`: the person was told the reason and agreed to
    this push; that answers both, and not a read that failed."""
    ok, why = fetch_default(cwd, default)
    if not ok:
        raise Unread(f"could not fetch origin/{default} — cannot tell whether a CODEOWNERS file exists")
    kind, why = codeowners.judge(cwd, default, sha, session_login)
    return None if not why or person or (agreed and kind == codeowners.ASKS) else why


def agreed_in(cwd, n):
    """True when issue n runs at this --cwd for a rest run in which a person agreed that the owners named in CODEOWNERS are
    asked for a review (rest-queue.py start --codeowners-agreed, #982). False for any other run, and when it cannot be read."""
    root = (the_record(cwd, int(n)) or {}).get("rest_root")
    rest = None if root in (None, "none") else by_record(cwd, int(n), root)[1]
    return reststate.owners_agreed(rest)


def pr_check(cwd, default, sha, title, body, agreed=False, person=False):
    """The reason the run must ask before opening the pull request of `sha`, or None."""
    try:
        return asks(title, body) or owners_asked(cwd, default, sha, agreed, person)
    except Unread as why:
        return str(why)


def check_open_pr_owners(cwd, repo, default, branch, agreed=False, pr=None, person=False):
    """Before a push of `branch`: Stop when a pull request of it is open (`pr`: the one that is known to be) and GitHub
    may ask an owner named in CODEOWNERS to review what is pushed (#982). GitHub does not document whether it asks again
    for later commits, so it is taken to do so. What cannot be told stops as well; so does a pull request into another branch than the
    default one, because the CODEOWNERS file of that branch counts for it. Without an open pull request the push asks
    nobody, and pr-check comes before one is opened. `person`: the person using the session was told the reason and agreed
    to this push; a read that failed stops all the same."""
    if pr is None:
        prs = open_prs_of(repo, branch)
        if not prs:
            return
        other = next((p for p in prs if p.get("baseRefName") != default), None)
        pr = (other or prs[0])["url"].rsplit("/", 1)[-1]
        if other and not person:
            raise Stop(f"PR #{pr} is open and does not go into the default branch; the CODEOWNERS file of its own base counts "
                       "for it, and that one is not read here, so a person is asked first")
    try:
        why = owners_asked(cwd, default, git(cwd, "rev-parse", "--verify", f"refs/heads/{branch}^{{commit}}"), agreed, person)
    except Unread as exc:
        why = str(exc)
    if why:
        raise Stop(f"PR #{pr} is open, and a push to it may ask an owner for a review, so a person is asked first: {why}")


def note_pr_check(a, answer):
    """Leave pr-check's answer in the run state of the issue (--issue), for the reason `run` gives when it finds no pull
    request (#484). The check itself does not depend on it: a record that cannot be written is only said."""
    if "--issue" not in a:
        return
    cwd, n = os.path.realpath(a["--cwd"]), a["--issue"]
    try:
        with rest_write(cwd, n, a.get("--rest-token")), state_lock(cwd, n):
            st = the_record(cwd, int(n))
            if st:
                write_state(cwd, n, dict(st, pr_check=answer))
    except (Stop, OSError) as exc:
        print(f"close-stage: pr-check: its answer is not in the run state ({exc})", file=sys.stderr)


def before_push(a):
    """pr-check --cwd C --repo O/R --before-push B [--person-agreed yes], for a run that names its issue, which pushes with
    git push: may B be pushed without asking, or is its pull request open and a push may ask an owner for a review
    (check_open_pr_owners)?"""
    if set(a) - {"--person-agreed"} != {"--cwd", "--repo", "--before-push"} or a.get("--person-agreed", "yes") != "yes" or not os.path.isdir(a["--cwd"]) or not REPO_RE.match(a["--repo"]) \
            or not ref_format_ok(a["--cwd"], a["--before-push"]):   # any name git takes: the run only reads it
        return usage("pr-check --before-push <branch> needs --cwd <dir> and --repo owner/repo, takes --person-agreed yes, and nothing else")
    try:
        default = (gh_json(["api", f"repos/{a['--repo']}"], f"the default branch of {a['--repo']}") or {}).get("default_branch")
        if not isinstance(default, str) or not BRANCH_RE.match(default):
            raise Stop(f"could not read the default branch of {a['--repo']}")
        check_open_pr_owners(a["--cwd"], a["--repo"], default, a["--before-push"], person="--person-agreed" in a)
    except Exception as exc:   # fail closed, as pr-check does
        reason = str(exc) if isinstance(exc, Stop) else f"internal error: {exc.__class__.__name__}: {exc}"
        print(json.dumps({"status": "ask", "reason": reason}, ensure_ascii=False))
        return 3
    print(json.dumps({"status": "open"}))
    return 0


def cmd_pr_check(argv):
    a = parse(argv, {"--cwd": "value", "--default": "value", "--title-file": "value", "--body-file": "value",
                     "--issue": "value", "--rest-token": "value", "--before-push": "value", "--repo": "value", "--person-agreed": "value"})
    if a is not None and "--before-push" in a:
        return before_push(a)
    if a is None or "--repo" in a or a.get("--person-agreed", "yes") != "yes" or not re.match(r"^[0-9]+$", a.get("--issue", "0")) or not (a.get("--cwd") and os.path.isdir(a["--cwd"])) or not BRANCH_RE.match(a.get("--default", "")) \
            or not all(a.get(k) and os.path.isfile(a[k]) for k in ("--title-file", "--body-file")):
        return usage("pr-check needs --cwd --default (a branch name) --title-file --body-file (existing files), optionally --issue <digits> "
                     "and --person-agreed yes; or --cwd --repo owner/repo --before-push <branch>")
    try:
        with open(a["--title-file"], encoding="utf-8") as fh:
            title = fh.read()
        with open(a["--body-file"], encoding="utf-8") as fh:
            body = fh.read()
        reason = pr_check(a["--cwd"], a["--default"], git(a["--cwd"], "rev-parse", "--verify", "HEAD^{commit}"), title, body,
                          "--issue" in a and agreed_in(os.path.realpath(a["--cwd"]), a["--issue"]), "--person-agreed" in a)
    except Exception as exc:  # fail closed: a surprise means ask, never open
        reason = f"internal error: {exc.__class__.__name__}: {exc}"
    note_pr_check(a, {"status": "ask", "reason": reason} if reason else {"status": "open"})
    if reason:
        print(json.dumps({"status": "ask", "reason": reason}, ensure_ascii=False))
        return 3
    print(json.dumps({"status": "open"}))
    return 0


HANDLERS = {"rest-review": cmd_rest_review, "init": cmd_init_and_say, "reset": cmd_reset, "gate": cmd_gate, "next": cmd_next,
            "place": cmd_place, "push": cmd_push, "handover": cmd_handover,
            "pr-check": cmd_pr_check, "delete-branch": cmd_delete_branch,
            "run": cmd_run, "approval-line": cmd_approval_line, "settle-merge": cmd_settle, "confirm-close": cmd_confirm}
# The commands that take the token of a rest run (closed list): init with a rest root; run for an issue whose record
# names one or whose directory is that of an issue a rest run made; reset in such a directory; gate and next, which
# write the round record and the fix answer of such an issue (#595); settle-merge, which settles an earlier result. They change what the close stage does or holds
# for an issue of the run. rest-review only reads a rest run's state and prints a word, and init and run read it to
# refuse; pr-check does not read it. confirm-close and delete-branch act on a merge the close stage already made, with
# the token of the run and under its lock: the session that made the merge finishes it (requirement "idd-all runs rest
# mode as a loop over the single-issue pipeline").
REST_TOKEN = ("init", "run", "reset", "gate", "next", "settle-merge")


def main(argv):
    if not argv:
        return usage("subcommand required: init | reset | handover | gate | next | pr-check | run | approval-line | settle-merge | confirm-close | delete-branch")
    sub, rest = argv[0], argv[1:]
    if sub not in HANDLERS:
        return usage(f"unknown subcommand '{sub}'")
    return HANDLERS[sub](rest)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
