#!/usr/bin/env python3
"""rest-queue.py — which open issue /idd-all runs next when no issue was named, and where it runs (#478).

  rest-queue.py args   -- <the arguments /idd-all was called with>
  rest-queue.py list   --repo O/R [--json]
  rest-queue.py start  --cwd C --repo O/R --path PR|direct-commit [--requested-path P] --review yes|no [--take-over]
  rest-queue.py next   --cwd C --repo O/R --token K
  rest-queue.py where  --cwd C --repo O/R --token K
  rest-queue.py here   --cwd D --repo O/R --issue N --token K
  rest-queue.py recheck --cwd C --repo O/R --issue N --token K
  rest-queue.py record --cwd C --repo O/R --issue N --token K [--reason TEXT | --reason-stdin]
  rest-queue.py stop   --cwd C [--repo O/R] --token K --reason TEXT | --reason-stdin
  rest-queue.py report --cwd C --repo O/R --token K
  rest-queue.py dirs   --cwd C --repo O/R

C is the directory the run was started in, the top of its repository; D is the directory of an issue; K is the
token of the run, which start prints once.

args    classifies the invocation: {"mode": "rest" | "other" | "refuse"[, "reason"]}.
list    reads every open issue and prints its class and the run order. Read-only, no run.
start   begins a run and prints the list and the token of the run. A run whose last activity is less than 24 hours
        old and that report did not end is unfinished: start refuses it (exit 4) unless --take-over is given, which
        resumes it with a new token; the earlier token no longer counts. C must be the top of its repository. The
        path is PR or direct-commit (#583), and direct-commit only when it is what the invocation asked for: it takes
        --requested-path too, and refuses a run that was downgraded to it. A run that is resumed keeps its path: another
        one is refused. It stores the path, the default branch, the URL of
        origin at C and the review flag (which a later start can add to the run and cannot drop from it). The working tree at C is not
        used: it can be on any branch, with changes, and worked in while the run goes. It begins no run (exit 3) while a
        git variable that names a repository location (GIT_LOCATION_VARS) or the file git config uses (GIT_CONFIG, #674)
        is set, when a fetch or push URL of origin at
        C does not name O/R (ghread.origin_mismatch, the close stage's check), or when the record of the verify stop
        modes would be written below C (IDD_STOP_LOG there or relative, or unset with the default file there), or when the
        CI gate has no configuration for this repository (idd-ci-gate.sh status, #856); and it writes the state only after its whole output was written, so that a token nobody got never counts.
        The open pull requests are read here too (#940): it prints which of them the run takes over before any issue, and why
        a person is needed for each of the others. A list that cannot be read begins no run, and one of
        PR_LIMIT or more no new run (#955): the existing-work check could say clear of no issue.
next    hands out the open pull requests first (#940), each as the one issue it declares, with "pr" and "resume_branch" beside
        "next": those of this account, from a branch idd/N or idd/N-… of this repository into the default branch, that
        nothing holds back (sorted_out, held_back and lib/openpr.py: closed lists; every other one is kept for the report
        with its reason). When none is left it goes on with the issues. A list, or an answer that decides about one of them, that
        cannot be read ends the command (3): it is never taken for "no pull request".
        It then re-reads the open issues and hands out the first one this run has not handed out yet, in a directory of
        its own: a clone of the URL the run stored, at C/.claude/worktrees/rest-<N>, printed as "dir", made in a
        temporary folder in the folder of the directories, which it holds open, and moved to its place by a move that
        replaces nothing; it is bound to the issue by a mark in its git directory and by the URLs git reports for its
        origin. The clone takes along C's own .claude/.idd/local.json, kept out of its git status (lib/configcopy.py, #856);
        next hands out nothing (exit 3) when it cannot. A candidate with a local branch of its own (idd/N, idd/N-…), with
        a commit on another local idd/ branch that neither the default branch nor the local one of that name has (its subject ends in `(#N)`, or a
        line starts with Refs and names it, #857), with such a commit on the local default branch that origin's, as of the last
        fetch or push there, does not have, not by another commit with the same change either (#976; when there is no origin's to compare with, any such commit), with something at the place of its directory, or for which the existing-work check does not say clear, is recorded as existing work instead and
        not handed out. The check is asked about the first candidate by itself; when that one is not clear, about the others in
        one call (up to 100 at once), and once more about each one before it is handed out (#954); the local branches and commits are read
        once more after that. A local idd/ branch or default branch that git leaves out as broken ends the command (3). Every candidate is written
        into the run state as soon as it is decided. Every answer with an issue holds the path of the run. For an issue in flight on the
        direct-commit path it also says how many commits the default branch there has that origin's, as of the last fetch or
        push there, does not ("ahead"; null: could not be counted), which exist nowhere else, and where the issue is
        continued ("resume": start, phase or close-stage; where_it_stood). The check reads origin's branches in a repository of its own in the state folder
        (rest-check.git): the repository at C is not fetched.
where   prints the directory of the issue in flight, and nothing else; exit 1, with the reason, when that directory
        is not there, a symbolic link is on the way, or it is not bound to the issue (the skill records the issue as
        stopped with that line).
here    exits 0 when D is the directory this run made for issue N, bound to it, N is in flight, K is the token of
        the run, and the process is in D; the pipeline of an issue starts only there. The run of D is found by its
        place, R/.claude/worktrees/rest-<N>. A D that is not there is a reason line (exit 1), not a wrong call.
recheck reads the issue in flight again after it was diagnosed and before it is implemented (#666): exit 0 when its body
        shows no open clarity question and its newest trusted Diagnosis says that its premise still holds (a score
        of 1 to 3, #673); exit 1, with a reason line that holds the questions or the score, when it shows one, when
        the premise may no longer hold or the Diagnosis does not say, or when the body cannot be read as GitHub renders it. The skill then records the issue as stopped with that line.
record  writes the outcome of the issue in flight: closed when GitHub says the issue is closed, stopped otherwise.
        It does nothing to the directory of the issue: rest mode removes no directory, the report names it.
stop    marks the whole run as stopped; next hands out nothing afterwards.
report  prints what the run did (on the direct-commit path with the commits in each directory that were not pushed) and
        deletes its state, once the output was written (exit 3, state kept, when it
        cannot be written).
dirs    lists what is at the place of a directory of an issue below C/.claude/worktrees (rest-<N>, and the temporary
        folders .rest-<N>-… a next left), for a person who decides what to delete (#597). For each: what GitHub says
        now (the state of the issue, the pull requests from its branch) and what the clone holds, by a closed list of
        eight kinds (files changed or untracked; files git ignores, but the configuration next took along while it is what C has; tracked files git is told not to compare; commits
        of local branches that no remote-tracking ref holds; stash entries; tags GitHub does not have; other refs;
        linked working trees), and what was not looked at. No token, no run state, no lock; it fetches nothing, writes
        nothing and does not say whether a directory can be deleted. What cannot be read is said to be unread (exit 0);
        exit 3 when the folder of the directories is behind a symbolic link or cannot be listed.

Every open issue falls into exactly one class, by TABLE (first match wins). Only candidates are run:
those with a Diagnosis first, then the others, each by ascending issue number.

The judgements are not made here: open clarity rows and the accounts that released an issue last (took parking-lot,
epic or north-star off, or reopened it; #571) come from lib/intent.py, the gate group and the Diagnosis type from
lib/actionability.sh, write access and the trusted Diagnosis from lib/ghread.py, existing work from
check-existing-work.sh.

The open issues are read completely or not at all: one failed page, one missing field or one helper
that reports misuse ends the command without a list. One issue whose body GitHub does not render is not
such a failure: it gets the class unreadable and the others are classified as usual. Neither is one issue whose
label removals and reopenings were not all returned, or hold an event without an account: it gets the class outsider.

Run state: <C>/.claude/.idd/state/idd-all-rest.json. start refuses to begin when git would not ignore it. A state
that names a path of another working tree (it was copied or moved) is not used.
In the repository at C this helper writes at three places only: that state folder, <top>/.claude/worktrees/, and
the local exclude file of the git directory (the rule for .claude/worktrees/, when git does not ignore that folder yet);
it does not fetch there.

In a Claude Code cloud session (CLAUDE_CODE_REMOTE=true, #416) args refuses a rest invocation and --in-chain, and every
other subcommand ends with 3 and the reason.

Exit: 0 done · 1 refused (args says refuse; no run; not the issue in flight; where: the directory is gone or not bound;
here: not the directory of that issue; recheck: the issue waits for a person) ·
4 another session has this run, or may have it: a command of it holds the lock, a command was given a token that is
not the run's, or start found an unfinished run without --take-over (end the invocation; no stop, no report, no
next) · 2 usage · 3 GitHub, git or a helper could not be read, the run state could not be written, the clone of an
issue could not be made, C is not the top of its repository, or a failure nobody planned for
"""

import contextlib
import errno
import hashlib
import importlib.util
import json
import os
import re
import secrets
import shlex
import shutil   # read_issues: the temporary folder of the bodies it renders
import stat
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "lib"))
import branchname  # noqa: E402  which branch names are an issue's own, as the push asks it (#935)
import intent  # noqa: E402  open clarity rows, the close stage's reading
import openpr  # noqa: E402  which open pull request a rest run goes on with (#940), shared with the close stage
import issuerefs  # noqa: E402  the one definition of "this text references issue N" (#368)
import configcopy  # noqa: E402  the user's local.json, taken along into the directory of an issue (#856)
import mainworktree  # noqa: E402  where that file is when --cwd is a linked worktree (#865)
import rendered  # noqa: E402  GitHub's rendering of a body
import reststate  # noqa: E402  what a run state is: read here and by the close stage
import workdirs  # noqa: E402  where idd-clone.py create --dir put the clone of an issue (#880)
import tracker  # noqa: E402  what makes an issue a tracker (#357): a label, or Phase: tracking in the body
from reststate import STATE_NAME, STATE_TTL, STATE_VERSION  # noqa: E402
import cloudsession  # noqa: E402  scripts/lib/cloudsession.py (#416)
from ghread import (TEST, Stop, Unread, can_write, gh_json, gh_paginated, html_root, iso, issue_comments, issue_view,  # noqa: E402
                    latest_diagnosis, child_env, no_userinfo, now, origin_mismatch, parse_iso, session_login, ts)

_STEPS = [0]


def step():
    """A point between two changes this helper makes: after every command it runs, every write of the run state,
    and every file it moves or removes. Under the test suite (IDD_CLOSE_STAGE_TEST=1, as for the other test
    hooks) a run can be made to end at the n-th point, as if the process had been killed there
    (IDD_REST_STOP_AFTER_STEP=n), and to write the number of points it passed (IDD_REST_COUNT_STEPS=<file>)."""
    _STEPS[0] += 1
    if not TEST:
        return
    if os.environ.get("IDD_REST_STOP_AFTER_STEP") == str(_STEPS[0]):
        os._exit(99)
    count = os.environ.get("IDD_REST_COUNT_STEPS")
    if count:
        with open(count, "w", encoding="utf-8") as fh:
            fh.write(str(_STEPS[0]))


# git as this helper calls it: no signature lines in a log, no quoted paths, no colours, whatever the person's
# configuration says. (The one `git diff` that lists paths asks for paths from the top itself: --no-relative.)
GIT = ["git", "-c", "log.showSignature=false", "-c", "core.quotePath=false", "-c", "color.ui=false",
       "-c", "core.fsmonitor=false"]   # git status would start an fsmonitor daemon that writes into the git directory
# No optional locks, for every git this helper runs and every program it starts (the existing-work check, a clone):
# git status writes the refreshed index back otherwise. One guard, in the environment, so that its test has teeth.
os.environ["GIT_OPTIONAL_LOCKS"] = "0"
_print = print


def print(*args, **kw):
    """print, with a name that is not UTF-8 shown with its bytes escaped: a reason line is never a failed write."""
    _print(*[a.encode("utf-8", "backslashreplace").decode("utf-8") if isinstance(a, str) else a for a in args], **kw)


def run_cmd(cmd, cwd=None, env=None):
    """(exit code, stdout, stderr) of a command. The output is read as bytes: a carriage return in a file name
    stays one (a pipe read as text turns it into a line feed, and the name then names no file), and bytes that are
    not UTF-8 survive the way back to a path."""
    try:
        proc = subprocess.run(cmd, cwd=cwd, capture_output=True, env=child_env(env))   # no GIT_CONFIG (#667)
    except OSError as exc:
        raise Stop(f"could not run {cmd[0]}: {exc.strerror or exc}")
    step()
    return proc.returncode, proc.stdout.decode("utf-8", "surrogateescape"), proc.stderr.decode("utf-8", "surrogateescape")


REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
STATE_REL = ".claude/.idd/state/" + STATE_NAME
UNATTENDED_REL = ".claude/.idd/state/unattended.json"   # lib/unattended-state.sh
HELPER_PREFIX = "rest-queue: "   # what main() puts before a reason line
PAGE = 50
REASON_MAX = 300
FLAGS = ("--pr", "--no-pr", "--review", "--in-chain", "--keep-branch", "--accept-no-cross-model")   # the flags without a value
VALUED = ("--cwd", "--stop")   # the flags with a value: `--flag value` or `--flag=value`; the value is never a positional argument
TRACKER_LABELS = {"north-star", "epic"}
PARKING_LABEL = "parking-lot"
HELD_LABELS = TRACKER_LABELS | {PARKING_LABEL}   # the labels that keep an issue out of a run: who took one off last counts (#571)
GROUPS = ("actionable", "parked", "blocked", "undiagnosed")

# The decision table: ordered, the first rule whose test holds decides the class.
TABLE = (
    ("outsider", lambda f: not (f["author_writes"] and f["editor_writes"] and f["commenters_write"] and f["releasers_write"])),
    ("tracker", lambda f: f["tracker"]),
    ("unreadable", lambda f: not f["readable"]),
    ("needs-person", lambda f: f["open_clarity"]),
    ("parked", lambda f: f["group"] == "parked"),
    ("blocked", lambda f: f["group"] == "blocked"),
    ("meeting", lambda f: f["meeting"]),
    ("verified", lambda f: f["verified"]),
    ("candidate", lambda f: True),
)
CLASSES = tuple(name for name, _ in TABLE)
LABELS = {
    "candidate": "to run",
    "needs-person": "waiting for a person",
    "blocked": "blocked",
    "verified": "already verified",
    "unreadable": "the body has text but GitHub returned no rendering of it",
    "parked": "parked",
    "meeting": "meeting",
    "tracker": "tracker",
    "outsider": ("holds text from an account without write access (author, last editor or a commenter), or such an account "
                 "was the last to release it (parking-lot, epic or north-star taken off, or the issue reopened)"),
}
NOT_RUN = ("blocked", "verified", "unreadable", "parked", "meeting", "tracker", "outsider")   # the order they are listed in
# What the report adds to a class whose issues go on only when a person names them.
REPORT_NOTES = {"verified": ", continues when it is named (/idd-all #N)"}
EXISTING_WORK = "existing work:"   # how idd-all starts the reason of an issue it did not take over
# The git environment variables that name a repository location (closed list, the spec's "What a rest run does not
# guard against"): start refuses to begin a run while one is set, since the pipeline of an issue would use it.
GIT_LOCATION_VARS = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY",
                     "GIT_ALTERNATE_OBJECT_DIRECTORIES")
# The file `git config` reads and writes in place of a repository's own (#674). The helpers give it to no process they
# start (#667), but the other steps of an issue's pipeline run git in the session's environment.
GIT_CONFIG_FILE_VARS = ("GIT_CONFIG",)


# ── the two tables ─────────────────────────────────────────────────────────

def classify(facts):
    """The class of an issue, from: author_writes, editor_writes, commenters_write, releasers_write, tracker, readable,
    open_clarity, group, meeting, verified."""
    for name, test in TABLE:
        if test(facts):
            return name
    raise Stop("the decision table has no rule for this issue")   # unreachable: the last rule always holds


def classify_args(argv):
    """(mode, reason) for the arguments /idd-all was called with: rest, other or refuse."""
    positionals, in_chain, i = [], False, 0
    while i < len(argv):
        arg = argv[i]
        if arg in VALUED:
            if i + 1 >= len(argv) or argv[i + 1] == "" or argv[i + 1].startswith("--"):
                return "refuse", f"{arg} needs a value"
            i += 2
            continue
        flag = next((f for f in VALUED if arg.startswith(f + "=")), None)
        if flag:
            if arg == flag + "=":
                return "refuse", f"{flag} needs a value"
        elif arg in FLAGS:
            in_chain = in_chain or arg == "--in-chain"
        elif arg.startswith("--"):
            return "refuse", "unknown flag " + one_line(arg, 40)
        elif not arg.strip():
            return "refuse", "an empty argument: give an issue, a description or a file, or nothing at all"
        else:
            positionals.append(arg)
        i += 1
    if len(positionals) >= 2 and "rest" in positionals:
        return "refuse", ("`rest` runs every open issue that is ready and cannot be combined with an issue, a description or a file "
                          "(a description that contains the word rest is one argument: put it in quotes)")
    if not positionals or positionals == ["rest"]:
        if in_chain:
            return "refuse", "--in-chain is for a call that names an issue"
        return "rest", ""
    if positionals == ["last"]:   # the word the request for this mode first used; never the title of a new issue
        return "refuse", "`last` is not a mode: to run every open issue that is ready, call /idd-all with no argument or with `rest`"
    return "other", ""


# ── reading GitHub ─────────────────────────────────────────────────────────

QUERY = ("query($o:String!,$r:String!,$c:String){repository(owner:$o,name:$r){"
         "issues(states:OPEN,first:%d,after:$c,orderBy:{field:CREATED_AT,direction:ASC}){"
         "pageInfo{hasNextPage endCursor} nodes{number author{login} editor{login} lastEditedAt "
         "labels(first:100){totalCount nodes{name}} body bodyHTML "
         "comments(last:100){totalCount nodes{authorAssociation body author{login __typename}}} %s}}}}"
         % (PAGE, intent.timeline_selection(intent.RELEASE_EVENTS)))


def lacks(what, of="the open issues"):
    return Stop(f"could not read {of}: {what}")


def checked(node):
    """The issue node, after checking every field the classification reads."""
    try:
        ok = (isinstance(node["number"], int) and not isinstance(node["number"], bool)
              and all(node[k] is None or isinstance(node[k]["login"], str) for k in ("author", "editor"))
              and (node["lastEditedAt"] is None or isinstance(node["lastEditedAt"], str))
              and isinstance(node["body"], str) and isinstance(node["bodyHTML"], str)
              and isinstance(node["labels"]["totalCount"], int)
              and all(isinstance(l["name"], str) for l in node["labels"]["nodes"])
              and isinstance(node["comments"]["totalCount"], int)
              and all(isinstance(c["authorAssociation"], str) and isinstance(c["body"], str)
                      and (c["author"] is None or (isinstance(c["author"]["login"], str)
                                                   and isinstance(c["author"]["__typename"], str)))
                      for c in node["comments"]["nodes"])
              # the events themselves are read by intent.last_releases: one that cannot be read holds back its issue only
              and isinstance(node["timelineItems"]["filteredCount"], int) and not isinstance(node["timelineItems"]["filteredCount"], bool)
              and isinstance(node["timelineItems"]["nodes"], list))   # an event that is not an object: last_releases
    except (KeyError, TypeError):
        ok = False
    if not ok:
        raise lacks("an issue in the answer lacks an expected field")
    if node["labels"]["totalCount"] > len(node["labels"]["nodes"]):
        raise lacks(f"issue #{node['number']} has more labels than one read returns")
    return node


def read_issues(repo):
    """Every open issue of the repository, oldest first."""
    return read_whole(repo, QUERY, "issues", "the open issues", checked)


def read_whole(repo, query, field, what, check):
    """Every node of the connection `field` of the repository, each checked by `check`; Stop unless every page was read."""
    owner, name = repo.split("/", 1)
    nodes, numbers, cursor, cursors = [], set(), None, set()
    while True:
        args = ["api", "graphql", "-f", f"query={query}", "-f", f"o={owner}", "-f", f"r={name}"]
        if cursor is not None:
            args += ["-f", f"c={cursor}"]
        data = gh_json(args, what)
        try:
            conn = data["data"]["repository"][field]
            page, more, cursor = conn["nodes"], conn["pageInfo"]["hasNextPage"], conn["pageInfo"]["endCursor"]
        except (KeyError, TypeError):
            raise lacks("the answer lacks an expected field", what)
        if not isinstance(page, list) or not isinstance(more, bool):
            raise lacks("the answer lacks an expected field", what)
        for node in page:
            node = check(node)
            if node["number"] not in numbers:   # a page boundary that moved while reading
                numbers.add(node["number"])
                nodes.append(node)
        if not more:
            return nodes
        if not isinstance(cursor, str) or not cursor or cursor in cursors:
            raise lacks("a further page was announced without a usable cursor", what)
        cursors.add(cursor)


# One bash process evaluates the gate for every issue. Bodies and Diagnoses are passed as files:
# one argument of a command line is limited to 128 KB on Linux, and an issue body can be larger.
GATE_SH = r'''
. "$1/lib/actionability.sh" || exit 9
for d in "$2"/*/; do
  n=$(basename "$d")
  body=$(cat "$d/body") || exit 9
  diag=$(cat "$d/diag") || exit 9
  park=$(cat "$d/park") || exit 9
  line=$(idd_blocking_section "$body") || exit 9
  if [ -n "$line" ]; then blocking=yes; else blocking=no; fi
  dtype=$(idd_diagnosis_type "$diag") || exit 9
  if tier=$(idd_parse_complexity "$diag" 2>/dev/null); then cexit=0; else cexit=$?; fi
  case "$cexit" in 0|3|4|5) ;; *) exit 9 ;; esac
  if verdict=$(idd_actionability_verdict --complexity-exit "$cexit" --parking-label "$park" \
       --blocking-section "$blocking" --diagnosis-type "$dtype" 2>&1); then
    group=actionable
  else
    [ $? -eq 1 ] || exit 9
    group=$(idd_actionability_group "${verdict#not-actionable: }") || exit 9
  fi
  printf '%s\t%s\t%s\n' "$n" "$group" "$dtype"
done
'''


def put(path, text):
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)


def comments_of(repo, node):
    """Every comment of the issue as {assoc, body, login, type}: the ones the query returned, or all of them
    (one more read) when it returned only the newest — the Diagnosis the run routes on may be older, and so
    may a comment by an account without write access."""
    got = node["comments"]["nodes"]
    if node["comments"]["totalCount"] > len(got):
        every = issue_comments(repo, node["number"])
        if len(every) < node["comments"]["totalCount"]:   # the second read is not complete either: no class is decided on part of them
            raise Stop(f"the comments of #{node['number']} could not be read completely "
                       f"({len(every)} of {node['comments']['totalCount']})")
        return every
    return [{"assoc": c["authorAssociation"], "body": c["body"],
             "login": (c["author"] or {}).get("login"), "type": (c["author"] or {}).get("__typename")} for c in got]


def gate_groups(nodes, comments, repo):
    """{issue number: (gate group, Diagnosis type)}, from lib/actionability.sh."""
    if not nodes:
        return {}
    work = tempfile.mkdtemp(prefix="idd-rest-queue-")
    try:
        for node in nodes:
            d = os.path.join(work, str(node["number"]))
            os.mkdir(d)
            put(os.path.join(d, "body"), node["body"])
            put(os.path.join(d, "diag"), latest_diagnosis(comments[node["number"]], repo))
            put(os.path.join(d, "park"), "yes" if any(l["name"] == PARKING_LABEL for l in node["labels"]["nodes"]) else "no")
        rc, out, err = run_cmd(["bash", "-c", GATE_SH, "_", HERE, work])
    finally:
        shutil.rmtree(work, ignore_errors=True)
    if rc != 0:
        raise Stop("the actionability gate could not be evaluated (lib/actionability.sh reported misuse or is missing)")
    groups = {}
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) != 3 or not parts[0].isdigit() or parts[1] not in GROUPS:
            raise Stop("the actionability gate printed a line this helper cannot read")
        groups[int(parts[0])] = (parts[1], parts[2])
    if set(groups) != {node["number"] for node in nodes}:
        raise Stop("the actionability gate did not answer for every issue")
    return groups


_NO_ACCOUNT = set()


def writes(repo, login):
    """True when the account can push to the repository. An account GitHub does not know as a
    collaborator (HTTP 404: an outsider on a private repository, or an app's bot account) cannot;
    any other failure to read the permission ends the command."""
    if not login or login in _NO_ACCOUNT:
        return False
    try:
        return can_write(repo, login)
    except Stop as exc:
        if "HTTP 404" in str(exc):
            _NO_ACCOUNT.add(login)
            return False
        if "HTTP 403" in str(exc) and "rate limit" not in str(exc).lower():   # GitHub answers this question only to an account that can write itself
            raise Stop("rest mode needs an account with write access to this repository: GitHub would not say "
                       "who can write to it (HTTP 403)")
        raise


phase_of = tracker.phase_of   # the first Phase line GitHub shows outside code blocks, lower case, or ''


def read_classes(repo):
    """[{number, class, group, questions}] for every open issue."""
    nodes = read_issues(repo)
    comments = {node["number"]: comments_of(repo, node) for node in nodes}
    groups = gate_groups(nodes, comments, repo)
    out = []
    for node in nodes:
        number = node["number"]
        group, dtype = groups[number]
        author = (node["author"] or {}).get("login")
        # GitHub returns no editor both for a body nobody edited and for one edited by an account it cannot
        # return; only the time of the last edit tells them apart. Edited by an unknown account = not trusted.
        edited = node["lastEditedAt"] is not None or node["editor"] is not None
        # Who took parking-lot, epic or north-star off last, and who reopened the issue last (#571): a triage account
        # can do both without write access. None: the events of this issue could not be read completely.
        released = intent.last_releases(node, HELD_LABELS)
        facts = {
            "author_writes": writes(repo, author),
            "editor_writes": not edited or writes(repo, (node["editor"] or {}).get("login")),
            # bots are exempt, as in the close stage: a repository admin installed them
            "commenters_write": all(c.get("type") == "Bot" or writes(repo, c.get("login")) for c in comments[number]),
            "releasers_write": released is not None and all(bot or writes(repo, login) for login, bot in released),
            # by label here; the Phase line of the body is added below, once the rendering is read (#357)
            "tracker": bool(tracker.signal([l["name"] for l in node["labels"]["nodes"]], "")),
            "group": group,
            "meeting": dtype == "meeting",
        }
        # The accounts are judged above without the rendering. A body GitHub does not render (text, but an
        # empty rendering: one HTML comment is enough) is one issue this run cannot read, not a failed read
        # of the repository: anyone who can open an issue could otherwise stop every run.
        try:
            root = html_root(node["bodyHTML"], node["body"])
            rows = intent.open_clarity_rows({"body_html": node["bodyHTML"], "body": node["body"]})
            phase, readable = phase_of(root), True
        except Exception:   # Stop, or anything else the rendering of this one body set off (a nesting too deep, …)
            rows, phase, readable = [], "", False
        facts.update(readable=readable, open_clarity=bool(rows), verified=phase == "verified",
                     tracker=facts["tracker"] or bool(tracker.signal([], phase)))
        out.append({"number": number, "class": classify(facts), "group": group, "questions": rows})
    return out


def listing(repo):
    issues = read_classes(repo)
    classes = {name: sorted(i["number"] for i in issues if i["class"] == name) for name in CLASSES}
    candidates = [i for i in issues if i["class"] == "candidate"]
    diagnosed = sorted(i["number"] for i in candidates if i["group"] == "actionable")
    others = sorted(i["number"] for i in candidates if i["group"] != "actionable")
    return {"repo": repo, "open": len(issues), "classes": classes, "order": diagnosed + others, "diagnosed": diagnosed,
            "questions": {str(i["number"]): [one_line(q) for q in i["questions"]]   # the whole row, so a long Source does not cut off the question
                          for i in issues if i["class"] == "needs-person"}}


# ── run state ──────────────────────────────────────────────────────────────

def state_dir(cwd):
    """<cwd>/.claude/.idd/state, refusing a symlink on the way (the same rule as close-stage.py)."""
    cwd = os.path.realpath(cwd)
    d = os.path.join(cwd, ".claude", ".idd", "state")
    probe = d
    while probe and probe != cwd and probe != os.path.dirname(probe):
        if os.path.islink(probe):
            raise Stop(f"{probe} is a symlink — refusing to read or write run state through it")
        probe = os.path.dirname(probe)
    return d


def state_path(cwd):
    return os.path.join(state_dir(cwd), STATE_NAME)   # a symbolic link there is a file that cannot be used (reststate.read)


class Busy(Stop):
    """Another session has this run, or may have it: exit 4, and the invocation ends (no stop, no report, no next)."""


_LOCK = []


def lock_run(cwd, create):
    """Hold the lock of the run at this --cwd until the process ends: the commands that write the run state do not
    overlap. Without `create`, a working tree that has no state folder has no run, and nothing is locked."""
    folder = state_dir(cwd)
    if not os.path.isdir(folder):
        if not create:
            return
        try:
            os.makedirs(folder, mode=0o700, exist_ok=True)
        except OSError as exc:
            raise Stop(f"could not make the state folder: {exc.strerror or exc}")
    wait = float(os.environ.get("IDD_REST_LOCK_WAIT", "30")) if TEST else reststate.LOCK_WAIT
    try:
        _LOCK.append(reststate.lock(folder, wait))
    except reststate.Held:
        raise Busy("another rest command for this run is going on (its lock is held) — two sessions are not to run "
                   f"the same rest run; when no other session runs it, {AGAIN}")
    except OSError as exc:
        raise Stop(f"could not open the lock of the run ({reststate.LOCK_NAME}): {exc.strerror or exc}")


def displaced(then):
    """Busy: the token is not the one of this run. Another session took the run over with start --take-over and runs
    it now; the session that holds the earlier token ends its invocation, as with a lock it cannot get."""
    return Busy("the token is not the one of this rest run: another session has taken the run over (start --take-over) "
                f"and runs it now — {then}; end this invocation: no stop, no report, no next")


def owned_state(cwd, repo, token, then):
    """The run state at this --cwd (None when there is none), for a command that is given the token of the run; Busy
    (exit 4) when the token is not the run's. The token is compared in reststate.owns, the one comparison of both helpers."""
    st, problem = read_state(cwd, repo)
    if st is None and problem.startswith(OTHER_REPO):   # replaced by a run for another repository, which only start --take-over does
        raise Busy(f"the rest run in this working tree is now one for another repository ({problem}): another session replaced "
                   f"this run with start --take-over — {then}; end this invocation: no stop, no report, no next")
    if st is not None and not reststate.held(st, cwd, token):
        raise displaced(then)
    return st


def test_sleep(name):
    """A pause at a named point, under the test suite only (IDD_REST_SLEEP_<NAME>=seconds): two commands can then be
    made to overlap there."""
    if TEST and os.environ.get("IDD_REST_SLEEP_" + name):
        time.sleep(float(os.environ["IDD_REST_SLEEP_" + name]))


def read_state(cwd, repo=None):
    """(state, problem). The run state of this working tree; or None, with the reason when a state file is
    there and this helper cannot use it ('' when there is no file)."""
    kind, st = reststate.read(state_path(cwd))
    if kind == "none":
        return None, ""
    if kind != "ok":
        return None, "it cannot be read (a symbolic link, not JSON, or in a folder this account cannot search)"
    if not reststate.usable(st, cwd):
        try:
            copied = not reststate.belongs(st, cwd)
        except (KeyError, TypeError, AttributeError, ValueError):
            copied = False
        return None, ("it names directories of a run in another working tree (it was copied or moved here)" if copied
                      else "it is not a run state this helper can read")
    if repo is not None and st["repo"].lower() != repo.lower():   # GitHub does not tell owner/name apart by letter case
        return None, f"{OTHER_REPO} {one_line(st['repo'], 80)}"   # a state this helper can read: start replaces it (--take-over) and says whose it was
    return st, ""


def other_run(cwd, repo):
    """The usable state of a run for another repository in this working tree, or None."""
    kind, st = reststate.read(state_path(cwd))
    if kind == "ok" and reststate.usable(st, cwd) and st["repo"].lower() != repo.lower():
        return st
    return None


def load_state(cwd, repo=None):
    """The run state of this working tree, or None when there is none this helper can use."""
    return read_state(cwd, repo)[0]


def save_state(cwd, st):
    path = state_path(cwd)
    st["updated_at"] = iso(now())
    tmp = None
    try:
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        fd, tmp = tempfile.mkstemp(prefix=STATE_NAME + ".", dir=os.path.dirname(path))
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(st, fh)
        os.replace(tmp, path)
        step()
    except OSError as exc:
        if tmp and os.path.exists(tmp):
            os.unlink(tmp)
        raise Stop(f"could not write the run state: {exc.strerror or exc}")


def in_flight(st):
    return next((a for a in st["attempts"] if a["outcome"] is None), None)


# ── git, and the directory of an issue ─────────────────────────────────────

BRANCH_OF = r"idd/{n}(?:-.*)?"   # an issue's own branch; scripts/check-existing-work.sh own() has the same rule
OTHER_REPO = "it belongs to a run for"
NO_RUN = ("no rest run at this --cwd — before a run has started, call start; after it has, this --cwd is not the "
          "one start was given: give that one, and do not call start again")
AGAIN = "then run the same /idd-all command again (same flags)"
PATHS_KEPT = 10
WORKTREES = ".claude/worktrees"   # at the top of the repository the run was started in: the directories of the issues
DIR_RE = re.compile(r"^rest-(0|[1-9][0-9]*)$")
EXCLUDED_IN_DIR = (".claude/.idd/state/", ".claude/worktrees/", ".claude/.idd/tree-lock*", configcopy.configsource.CONFIG_REL)   # the clone's own exclude file
CARRIED = ("user.name", "user.email")   # the configuration a directory takes from the repository the run was started in
CHECK_SCRIPT = os.path.join(HERE, "check-existing-work.sh")
GATE_SCRIPT = os.path.join(HERE, "idd-ci-gate.sh")


class GitFailed(Stop):
    """A git step failed: what was being done, git's own words, and what a person does next."""

    def __init__(self, what, err, todo=""):
        super().__init__(f"{what} ({err})" + (f" — {todo}" if todo else ""))
        self.what, self.err, self.todo = what, err, todo


def git(cwd, args, what, todo=""):
    """git's stdout in the repository that holds `cwd`; GitFailed naming `what`, git's reason and `todo` when git fails."""
    rc, out, err = run_cmd([*GIT, "-C", cwd] + args)
    if rc != 0:
        raise GitFailed(what, one_line(err, 200) or "git exited " + str(rc), todo)
    return out


def git_ok(cwd, args):
    return run_cmd([*GIT, "-C", cwd] + args)[0] == 0


def git_in(d):
    """git for the directory of an issue. The git directory and the working tree are named, so git never looks
    further up: a folder below the working tree that holds no usable repository would otherwise be answered for by
    the repository the run was started in."""
    return [*GIT, "--git-dir", os.path.join(d, ".git"), "--work-tree", d]


def in_dir(d, args):
    """(exit code, stdout, stderr) of a git command in the directory of an issue."""
    return run_cmd(git_in(d) + args, cwd=d)


def line_of(out):
    """One line of output without its line end, and nothing else taken off: a path may end in a space."""
    return out[:-1] if out.endswith("\n") else out


def ensure_ignored(cwd):
    """Refuse a working tree in which git would not ignore the run state: an untracked state file would show in
    the working tree the run was started in (#564 makes idd-all add the rule itself)."""
    for probe in (STATE_REL, UNATTENDED_REL):   # the folder, not one file: the unattended marker and the close stage's state live there too
        rc, _, err = run_cmd([*GIT, "-C", cwd, "check-ignore", "-q", "--", probe])
        if rc == 1:
            raise Stop("git would not ignore the run state in .claude/.idd/state/ — add the line .claude/.idd/state/ to "
                       ".git/info/exclude (or .gitignore), then start again")
        if rc != 0:
            raise Stop(f"git cannot tell whether .claude/.idd/state/ is ignored here (is this a git working tree?): "
                       f"{one_line(err, 200) or 'git check-ignore exited ' + str(rc)}")


def top_of(cwd):
    return line_of(git(cwd, ["rev-parse", "--show-toplevel"], "could not read the top of the repository",
                       f"check that git can read this working tree, {AGAIN}"))


def ensure_top(cwd):
    """The top of the repository at --cwd, which --cwd must be: the state of a run is then where the directories of
    its issues show it (R/.claude/worktrees/rest-<N> belongs to the run whose state is below R). Called before
    anything is written, the state folder included. The path of the top must be printable as it is: the report names
    directories by their paths, and a path that cannot be shown exactly cannot be looked at and deleted."""
    top = top_of(cwd)
    if not reststate.printable(top):
        raise Stop("the path of this repository holds a character that cannot be printed as it is (a control character, "
                   "or a byte that is not UTF-8): rest mode names the directories of its issues by their paths — move "
                   "the repository to a path without one, then start again")
    if os.path.realpath(cwd) != os.path.realpath(top):
        raise Stop(f"rest mode starts at the top of the repository, {one_line(top, 200)}, not in a folder below it — give "
                   "that directory as --cwd (/idd-all there), then start again")
    return top


def ensure_dirs_ignored(top):
    """Make git ignore the folder of the directories at the top, through the plugin's writer for local runtime
    paths (the local exclude file; no tracked file is changed). Stop when git still would not ignore it."""
    probe = WORKTREES + "/rest-0/x"
    ignored = lambda: run_cmd([*GIT, "-C", top, "check-ignore", "-q", "--", probe])[0] == 0
    if ignored():
        return
    run_cmd(["bash", "-c", '. "$1" && idd_ignore_runtime_paths "$2"', "_", os.path.join(HERE, "lib", "runtime-ignore.sh"), top])
    if not ignored():
        raise Stop(f"git would not ignore {WORKTREES}/ at the top of this repository, where the directory of each issue is "
                   f"made — add the line {WORKTREES}/ to .git/info/exclude, then start again")


def idd_branches(cwd):
    """{issue number: [local branch names idd/N or idd/N-…]} of the repository the run was started in."""
    out = git(cwd, ["for-each-ref", "--format=%(refname)", "refs/heads/idd/"], "could not list the local branches",
              f"check that git can read this working tree, {AGAIN}")
    found = {}
    for ref in out.splitlines():
        m = re.match(r"^refs/heads/idd/(0|[1-9][0-9]*)(?:-.*)?$", ref)   # BRANCH_OF, for any issue number as it is written (no leading zero)
        if m:
            found.setdefault(int(m.group(1)), []).append(ref[len("refs/heads/"):])
    return {n: sorted(b) for n, b in found.items()}


# A commit is the work of an issue when its subject ends in `(#N)` (several groups at the end count, and several numbers
# in one: `(#4, #5)`, `(#9) (#12)`), or a line of its message starts with `Refs` and names `#N` (E6 of the existing-work
# check). Only these two.
SUBJECT_END = re.compile(r"((?:\s*\(#[0-9]+(?:[, ]+#[0-9]+)*\))+)\s*$")


def named_by(subject, message):
    """The issue numbers a commit says it is the work of. `subject` is git's %s: the first paragraph, folded to one line."""
    end = SUBJECT_END.search(subject)
    return set(issuerefs.numbers(end.group(1))[1] if end else []) | set(issuerefs.numbers(message, issuerefs.COMMIT_REFS)[0])


def fetch_default(default):
    """The command that brings origin/<default> of the repository a run was started in up to date, or makes it: the refspec is
    named, as a clone of another single branch would not fetch it. Quoted for a shell."""
    return "git fetch origin " + shlex.quote(f"+refs/heads/{default}:refs/remotes/origin/{default}")


def changes_nothing(cwd, commit, todo):
    """True when the commit has no change of its own (--allow-empty). git takes any two of these for the same change."""
    return not git(cwd, ["log", "-1", "--format=", "--raw", commit, "--"], f"could not read the commit {commit}", todo).strip()


def local_commits(cwd, default):
    """({issue number: [(local branch, abbreviated commit, what does not have it), …]}, what could not be compared) for the
    commits of the repository at --cwd that nobody else may have. Two places, no third: the local idd/* branches (#857: a
    branch that holds the work of several issues carries only one number in its name), against the default branch, which is
    origin's as of the last fetch or push here, or the local one when there is none; and the local default branch (#976: the
    direct-commit way of working leaves its commits there), against origin's only: a commit whose change origin's has by
    another commit (a cherry-pick, a rebase merge) does not count there. A commit an idd/ branch shares with the local default
    branch is that one's. With no origin's, whether a commit of the local one was pushed cannot be told: what does not have
    it is then "". `default` is the name GitHub gives, whatever is checked out. GitFailed when git leaves one of these
    branches out as broken: it only warns, and the work on it would not be seen."""
    theirs, ours = f"refs/remotes/origin/{default}", f"refs/heads/{default}"
    base = next((r for r in (theirs, ours) if git_ok(cwd, ["rev-parse", "--verify", "--quiet", r + "^{commit}"])), None)
    todo = f"check that git can read this working tree, {AGAIN}"
    mine = lambda r: r == ours or r.startswith("refs/heads/idd/")   # a pattern of for-each-ref also names what is below it, and it warns of its neighbours
    rc, out, err = run_cmd([*GIT, "-C", cwd, "for-each-ref", "--format=%(refname)", "refs/heads/idd/", ours], env=dict(os.environ, LC_ALL="C"))
    if rc != 0 or any(mine(r) for r in re.findall(r"ref (refs/\S+)$", err, re.M)):
        raise GitFailed("could not list the local branches", one_line(err, 200) or f"git exited {rc}", todo)
    refs = [r for r in out.splitlines() if mine(r)]
    short, notes = one_line(default, 60), []
    if base is None and refs:
        notes.append(f"the commits of the local idd/ branches were not looked at: this repository has no {short} to compare them with")
        refs = [r for r in refs if r == ours]
    if base != theirs and ours in refs:
        notes.append(f"this repository has no origin/{short}: whether the commits of the local branch {short} were pushed cannot be told, "
                     f"and an issue one of them names is recorded as existing work — run {fetch_default(default)} there")
    found = {}
    for ref in sorted(refs, key=lambda r: (r == ours, r)):   # the default branch last: what an idd/ branch says stays the reason
        lacks_it = default if ref != ours else f"origin/{default}" if base == theirs else ""
        which = ([ref, "--not", base, *(r for r in refs if r == ours)] if ref != ours else
                 ["--cherry-mark", "--right-only", f"{theirs}...{ours}"] if lacks_it else [ref])
        out = git(cwd, ["log", "--format=%m%h%x00%s%x00%B%x1e", *which, "--"],
                  f"could not read the commits of {one_line(ref, 120)}", todo)
        for entry in out.split("\x1e"):
            sha, subject, message = (entry.strip("\n").split("\0", 2) + ["", ""])[:3]
            mark, sha = sha[:1], sha[1:]
            named = named_by(subject, message)
            if mark == "=" and named and not changes_nothing(cwd, sha, todo):   # origin's has the same change by another commit
                continue
            for n in named:
                found.setdefault(n, []).append((ref[len("refs/heads/"):], sha, lacks_it))
    return found, notes


STATUS = ["status", "--porcelain=v1", "-z", "--untracked-files=all", "--ignore-submodules=none", "--no-renames"]


def entries_of(out):
    """[(XY, path)] of git status -z: one entry per file (an untracked folder is not folded into one entry; a
    rename is a deletion and an addition). This is the one way the helper reads a working tree: what git is
    configured to show (untracked files, renames, a branch line) does not change the answer."""
    return [(e[:2], e[3:]) for e in out.split("\0") if len(e) > 3 and e[2] == " " and not e.startswith("## ")]


def current_branch(cwd):
    return line_of(run_cmd([*GIT, "-C", cwd, "symbolic-ref", "--quiet", "--short", "HEAD"])[1])


def branch_name_ok(cwd, name):
    """A name that can only be a branch: not an option, and well formed as refs/heads/<name> (the --branch form
    of check-ref-format would also expand @{-1})."""
    return bool(name) and not name.startswith("-") and git_ok(cwd, ["check-ref-format", "refs/heads/" + name])


def listed(paths):
    """At most ten of the names, each on one line, then the number of the others."""
    return (", ".join(one_line(p, 120) for p in paths[:PATHS_KEPT])
            + (f" and {len(paths) - PATHS_KEPT} more" if len(paths) > PATHS_KEPT else ""))


def dir_of(top, n):
    return os.path.join(top, ".claude", "worktrees", f"rest-{n}")


def link_on_the_way(top, path):
    """The first symbolic link among `path` and the folders above it, up to (not including) `top`; '' when none."""
    probe = path
    while probe and probe != top and probe != os.path.dirname(probe):
        if os.path.islink(probe):
            return probe
        probe = os.path.dirname(probe)
    return ""


def own_top(d):
    """True when `d` is a folder (not a link) that holds a git directory of its own which git can use."""
    g = os.path.join(d, ".git")
    if os.path.islink(d) or not os.path.isdir(d) or os.path.islink(g) or not os.path.isdir(g):
        return False
    return in_dir(d, ["rev-parse", "--git-dir"])[0] == 0


def kept_dirs(top):
    """{issue number: path} of what is at the place of a directory, whatever it is (read by name)."""
    base = os.path.join(top, ".claude", "worktrees")
    try:
        names = os.listdir(base)
    except OSError:
        return {}
    return {int(m.group(1)): os.path.join(base, name) for name in names for m in [DIR_RE.match(name)] if m}


class Taken(Stop):
    """The place of the directory of an issue is taken: rest mode removes no directory."""


def taken(d, n, why):
    return Taken(f"its directory could not be made: {why} {d} (an earlier next was ended part of the way, or a person or "
                 "another program put it there) — rest mode removes no directory: look at it, delete it, and a later "
                 "rest run starts the issue over")


def adopt(flight):
    """True when the place of the directory holds the folder an earlier next of this run moved there (the move into
    the place is the last step of make_dir): a repository of its own that is the folder recorded before the move
    (reststate.recorded_folder) and holds the mark next wrote. The URLs of origin and the binding are checked at the place by
    finish_dir afterwards, as for a folder this next moves: URLs read in the temporary folder are not asked of it, so
    that a configuration that applies only at the place does not turn it away (r17 #7)."""
    d, ident = flight["dir"], flight.get("ident")
    if not (isinstance(ident, list) and len(ident) == 2 and own_top(d)):
        return False
    return reststate.recorded_folder(flight) and reststate.mark_of(d) == flight.get("mark")


def origin_url(top, repo):
    """The URL of origin at the top of the repository a run starts in, as git reports it there (reststate.ORIGIN_ARGS,
    the one reading of both helpers). Stop when git reports none or more than one, or when a fetch or push URL of
    that origin does not name `repo` (ghread.origin_mismatch, the check the close stage makes before a merge): the
    issues are read from `repo`, and every directory would be cloned from, and pushed to, that origin."""
    got = reststate.origins(top)
    urls = got[0].split("\n") if got else []
    if len(urls) != 1 or not urls[0]:
        raise Stop("git reports " + ("no URL" if not urls else f"{len(urls)} URLs") + " for origin in this repository: rest mode "
                   f"makes the directory of every issue from one — give origin one URL, then start again")
    bad = origin_mismatch(urls + got[1].split("\n"), repo)
    if bad:
        raise Stop(f"origin of this repository does not name {repo}, the repository whose issues the run reads: {bad[0]} "
                   f"{bad[1]} — no run is begun; give the command in a clone of {repo}, or set its origin, then start again")
    return urls[0]   # it names `repo`: a URL of GitHub, or under the test suite an absolute path (ghread.origin_mismatch)


STOP_LOG_DEFAULT = os.path.join("~", ".claude", ".idd", "stop-mode-runs.jsonl")   # scripts/stop-mode-log.py, when unset


def below(path, top):
    """True when a folder on `path`, as it is written or with its links followed, is the folder `top`: compared as folders
    (device and inode), so that another spelling of that folder — letter case on a file system that does not tell it
    apart — counts too. The file itself need not be there."""
    try:
        t = os.stat(top)
    except (OSError, ValueError):
        return False
    for p in (os.path.abspath(path), os.path.realpath(path)):
        while True:
            try:
                s = os.stat(p)
                if (s.st_dev, s.st_ino) == (t.st_dev, t.st_ino):
                    return True
            except (OSError, ValueError):
                pass
            if os.path.dirname(p) == p:
                break
            p = os.path.dirname(p)
    return False


def pinned_run(fd, cmd, **extra_env):
    """(exit code, stdout, stderr) of a command run in the folder that `fd` holds open: what it writes by its own
    directory lands in that folder, whatever is at the folder's path by then."""
    try:
        proc = subprocess.run(cmd, capture_output=True, env=dict(child_env(), **extra_env),   # no GIT_CONFIG (#667)
                              preexec_fn=lambda: os.fchdir(fd))   # fd is closed in the child after it
    except OSError as exc:
        raise Stop(f"could not run {cmd[0]}: {exc.strerror or exc}")
    step()
    return proc.returncode, proc.stdout.decode("utf-8", "surrogateescape"), proc.stderr.decode("utf-8", "surrogateescape")


def in_pinned(fd, args):
    """git for the clone in the folder that `fd` holds open (its git directory and working tree named, as git_in)."""
    return pinned_run(fd, [*GIT, "--git-dir", ".git", "--work-tree", "."] + args)


FOLDER = os.O_RDONLY | getattr(os, "O_DIRECTORY", 0) | getattr(os, "O_NOFOLLOW", 0)


def same_folder(fd, path):
    """True when the folder that `fd` holds open is the folder at `path`, and that is no symbolic link."""
    try:
        a, b = os.fstat(fd), os.lstat(path)
    except OSError:
        return False
    return stat.S_ISDIR(b.st_mode) and (a.st_dev, a.st_ino) == (b.st_dev, b.st_ino)


def clone_into(cwd, top, st, flight, tfd, todo):
    """Make the clone of the issue in flight in the folder that `tfd` holds open, and write the configuration, the
    exclude lines and the mark there, by folders held open (no path is followed again); store with the issue the URLs
    git reports for its origin."""
    n, url = flight["issue"], st["origin"]
    test_sleep("BEFORE_CLONE")
    rc, _, err = pinned_run(tfd, [*GIT, "clone", "--quiet", "--reference-if-able", top, "--dissociate", "--branch", st["default"],
                                  "--", url, "."])
    if rc != 0:
        raise GitFailed(f"could not make the directory of #{n} (git clone)", one_line(err, 200) or "git exited " + str(rc), todo)
    try:
        gfd = os.open(".git", FOLDER, dir_fd=tfd)
    except OSError:
        raise Stop(f"the clone of #{n} was made but has no git directory of its own — {todo}")
    try:
        if in_pinned(tfd, ["rev-parse", "--git-dir"])[0] != 0 \
                or line_of(in_pinned(tfd, ["symbolic-ref", "--quiet", "--short", "HEAD"])[1]) != st["default"]:
            raise Stop(f"the clone of #{n} was made but is not a repository of its own on {one_line(st['default'], 60)} — {todo}")
        try:
            os.stat(".gitmodules", dir_fd=tfd, follow_symlinks=False)
        except FileNotFoundError:
            pass
        else:   # #842: without its submodules the directory does not build; no password prompt, no hook
            rc, _, err = pinned_run(tfd, [*GIT, "-c", "core.hooksPath=/dev/null", "submodule", "--quiet", "update", "--init",
                                          "--recursive"], GIT_TERMINAL_PROMPT="0")
            if rc != 0:
                raise GitFailed(f"could not check out the submodules in the directory of #{n}",
                                one_line(err, 300) or "git exited " + str(rc), todo)
        for key in CARRIED:
            rc, value, _ = run_cmd([*GIT, "-C", cwd, "config", "--get", key])
            if rc == 0 and line_of(value):
                if in_pinned(tfd, ["config", key, line_of(value)])[0] != 0:
                    raise Stop(f"could not set {key} in the clone of #{n} — {todo}")
        try:   # the two files the helper writes into the clone's git directory: the exclude lines, and the mark that binds it to the issue
            try:
                ifd = os.open("info", FOLDER, dir_fd=gfd)
            except FileNotFoundError:
                os.mkdir("info", 0o755, dir_fd=gfd)
                ifd = os.open("info", FOLDER, dir_fd=gfd)
            try:
                fd = os.open("exclude", os.O_WRONLY | os.O_APPEND | os.O_CREAT | getattr(os, "O_NOFOLLOW", 0), 0o644, dir_fd=ifd)
            finally:
                os.close(ifd)
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                fh.write("\n# rest mode (#478): what the plugin keeps out of git in the directory of an issue\n"
                         + "".join(line + "\n" for line in EXCLUDED_IN_DIR))
            step()
            fd = os.open(reststate.MARK_NAME, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0), 0o644, dir_fd=gfd)
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                json.dump({"mark": flight["mark"], "root": top, "issue": n}, fh)   # the run of the clone, wherever it goes (reststate.facts)
            step()
        except OSError as exc:
            raise Stop(f"could not write into the clone of #{n}: {exc.strerror or exc} — {todo}")
        # The user's local.json (#856): untracked, so the clone does not have it, and the CI gate reads no folder above
        # the clone. The conditions are those of the clone of a second session (lib/configcopy.py, #841, #843), and it is copied after the exclude lines
        # are there: a file git would not ignore is not written. Then the gate is asked in the clone, about the file that was
        # copied: the one it was copied from can have changed since gate_configured (review of PR #869).
        top_main, run = main_of(cwd)
        kind, got = configcopy.read(top_main, os.getuid(), run)
        why = ("there is none any more" if kind == "none" else got if kind == "refused" else
               configcopy.write(tfd, got[0], lambda _root, *args: in_pinned(tfd, list(args))))
        step()
        if why:
            raise Stop(f"the configuration ({configcopy.configsource.CONFIG_REL}) could not be taken along into the clone of "
                       f"#{n}: {why} — its CI gate would have none; {todo}")
        rc, _, err = pinned_run(tfd, ["bash", GATE_SCRIPT, "status", "--cwd", "."])
        gate_answer(rc, err, "nothing is handed out")
        got = [in_pinned(tfd, list(args)) for args in reststate.ORIGIN_ARGS]
        if any(g[0] != 0 for g in got) or line_of(got[0][1]) != url:
            raise Stop(f"the clone of #{n} does not name the origin it was cloned from — {todo}")
        flight["origin"], flight["push"] = line_of(got[0][1]), line_of(got[1][1])
    finally:
        os.close(gfd)


def make_dir(cwd, top, st, flight, save):
    """Make the directory of the issue in flight: a clone of its own, of the URL the run stored, on the default branch
    as origin has it.

    The folder of the directories is opened first, without following a symbolic link, and everything below is made in
    the folders this process holds open. git, though, turns its folder into a path when it starts and writes by that
    path: a folder or a link put on the way before the clone starts receives nothing, one put there while git runs is
    found by the checks before and after the move, and the issue is then stopped (what git wrote meanwhile is not
    undone). The clone is made
    in a temporary folder whose name only this process knows and which is recorded with the issue before it is made, so
    that the report names it when this next is ended. The configuration, the exclude lines and the mark are written
    there. Then the clone is moved to the place of the directory by a move that fails when anything is at the place, an
    empty folder included (reststate.rename_noreplace), so that nothing a person or another program put there is
    replaced. Taken when the place is taken, or when the folder of the directories was moved or replaced meanwhile; the
    temporary folder is left as it is."""
    d, n = flight["dir"], flight["issue"]
    todo = f"look at {one_line(d, 200)} and at what git says, {AGAIN}"
    test_sleep("BEFORE_MAKE")
    base = os.path.dirname(d)
    link = link_on_the_way(top, base)
    if link:
        raise Stop(f"{one_line(link, 200)} is a symbolic link: the directory of #{n} is not made through it")
    if os.path.lexists(d):   # rest mode removes no directory: an earlier next that was ended part of the way left something there
        raise taken(d, n, "something is at")
    try:
        os.makedirs(base, exist_ok=True)
        pfd = os.open(base, FOLDER)
    except OSError as exc:
        raise Stop(f"could not open the folder {WORKTREES}/: {exc.strerror or exc}")
    try:
        if not same_folder(pfd, base) or link_on_the_way(top, base):
            raise Stop(f"{one_line(base, 200)} changed while it was opened: the directory of #{n} is not made — {todo}")
        name = f".rest-{n}-{secrets.token_hex(8)}"   # never a directory name (DIR_RE): kept_dirs does not take it for one
        tmp = os.path.join(base, name)
        flight.setdefault("tmps", []).append(tmp)
        save()   # recorded before it is made: an interrupted next leaves no folder the report does not name
        try:
            os.mkdir(name, 0o700, dir_fd=pfd)
            tfd = os.open(name, FOLDER, dir_fd=pfd)
        except OSError as exc:
            raise Stop(f"could not make a folder in {WORKTREES}/: {exc.strerror or exc}")
        step()
        try:
            clone_into(cwd, top, st, flight, tfd, todo)
            t = os.fstat(tfd)   # the folder that is moved to the place keeps its device and inode: a later next knows it
            flight["ident"] = [t.st_dev, t.st_ino]   # by them, not by URLs read in the temporary folder (r17 #7)
            save()
            # the clone is in the temporary folder, wherever that is now: the reason names it first, so that the cut of
            # a reason (REASON_MAX) keeps it and the report shows it (its recorded path no longer leads to it)
            moved = Taken(f"the folder of the directories ({WORKTREES}/) or the temporary folder of the clone was moved or "
                          f"replaced while the clone of #{n} was made: the clone is in its temporary folder {name}, which "
                          "moved with it — rest mode removes no directory: find that folder, look at it, and delete it")
            if not same_folder(pfd, base) or not same_folder(tfd, tmp):
                raise moved
            try:
                reststate.rename_noreplace(name, os.path.basename(d), pfd)
            except reststate.NoMove as exc:
                raise Stop(f"{exc}: the directory of #{n} is not made")
            except OSError as exc:
                if exc.errno in (errno.EEXIST, errno.ENOTEMPTY):
                    raise taken(d, n, "something was put at the place while the clone was made:")
                raise Stop(f"the clone of #{n} could not be moved to its place ({exc.strerror or exc}): this file system may "
                           f"offer no move that replaces nothing — the directory of #{n} is not made; {todo}")
            step()
            if not same_folder(pfd, base) or not same_folder(tfd, d):
                raise moved
        finally:
            os.close(tfd)
    finally:
        os.close(pfd)
    flight["tmps"].remove(tmp)


def main_of(cwd):
    """The folder whose local.json the CI gate reads for --cwd: its main working tree."""
    run = lambda where, *args: run_cmd([*GIT, "-C", where, *args])
    try:
        return mainworktree.find(cwd, run), run
    except mainworktree.NoMain as why:
        raise Stop(f"{one_line(why, 200)}: the CI gate has no configuration to read here")


def gate_configured(cwd, then):
    """Stop unless the CI gate has a configuration for this repository (idd-ci-gate.sh status: 0 a command, 10 remote):
    without one every issue of the run would stop at the same place (#856). The gate is asked, nothing is run."""
    rc, _, err = run_cmd(["bash", GATE_SCRIPT, "status", "--cwd", cwd])
    gate_answer(rc, err, then)


def gate_answer(rc, err, then):
    """Stop unless the exit code of idd-ci-gate.sh status says that a command is configured or remote CI decides. A change
    from one of the two to the other between two calls is no reason to stop."""
    if rc in (0, 10):
        return
    said = one_line(re.sub(r"(?m)^idd-ci-gate: ", "", err), 500) or f"the gate exited {rc} without a reason"
    what = "the CI gate is not configured for this repository" if rc == 3 else "the CI gate cannot run here"
    raise Stop(f"{what}, so every issue would stop before it is implemented — {then}; settle this, then start again: {said}")


def digest(text):
    return hashlib.sha256(text.encode("utf-8", "surrogateescape")).hexdigest()


def root_now(cwd):
    """What a helper can see of the working tree the run was started in: the commit and the branch checked out,
    what git lists as changed or untracked, and the stash."""
    out = lambda args: run_cmd([*GIT, "-C", cwd] + args)[1]
    return {"head": line_of(out(["rev-parse", "-q", "--verify", "HEAD"])), "branch": current_branch(cwd),
            "files": digest(git(cwd, STATUS, "could not read the working tree", f"check that git can read this working tree, {AGAIN}")),
            "stash": digest(out(["stash", "list", "--format=%H"]))}


CHANGED = {"head": "the checked-out commit", "branch": "the branch", "files": "the files", "stash": "the stash"}


CHECK_REPO = "rest-check.git"   # in the state folder: the repository in which the existing-work check reads origin


def check_repo(cwd, url):
    """The repository of the existing-work check, in the state folder of the run: made when it is not there (git init
    keeps one that is), with origin set to the URL the run stored and its one fetch refspec, the branches. The check
    fetches there; the repository the run was started in is not fetched, whatever its configuration says."""
    path = os.path.join(state_dir(cwd), CHECK_REPO)
    if os.path.islink(path) or (os.path.lexists(path) and not os.path.isdir(path)):
        raise Stop(f"{one_line(path, 200)} is not a folder: the existing-work check runs in a repository there — delete it, {AGAIN}")
    todo = f"look at {one_line(path, 200)}, {AGAIN}"
    for args, what in ((["init", "--quiet", "--bare", path], "could not make the repository of the existing-work check"),
                       (["--git-dir", path, "config", "remote.origin.url", url], "could not set its origin"),
                       (["--git-dir", path, "config", "--replace-all", "remote.origin.fetch", "+refs/heads/*:refs/remotes/origin/*"],
                        "could not set what it fetches")):
        rc, _, err = run_cmd([*GIT] + args)
        if rc != 0:
            raise GitFailed(what, one_line(err, 200) or "git exited " + str(rc), todo)
    return path


def asked(where, repo, numbers, *more):
    """(what the existing-work check answers for the issues in one call, or {}; its exit code; its first line on standard
    error), run in the repository `where` (check_repo), with the options `more`."""
    env = {k: v for k, v in os.environ.items() if k not in ("GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE")}
    env["GIT_DIR"] = where   # git finds no other repository, whatever it would discover from the path or the caller set
    rc, out, err = run_cmd(["bash", CHECK_SCRIPT, "--cwd", where, *more, repo, *map(str, numbers)], env=env)
    try:
        return json.loads(out), rc, err
    except ValueError:
        return {}, rc, err


def said_of(answer, n):
    """(verdict or None, reason) for the issue in what `asked` gave. None: there is nothing there that can be read."""
    got, rc, err = answer
    try:
        found = got["issues"][str(n)]
        return (found["verdict"] if rc == 0 else None), str(found.get("reason") or "")
    except (KeyError, TypeError, AttributeError):
        return None, one_line(err, 200) or f"the check exited {rc} without an answer"


def looked_up(where, repo, n, *more):
    """(verdict or None, reason, the whole answer) of the existing-work check for one issue."""
    answer = asked(where, repo, [n], *more)
    verdict, reason = said_of(answer, n)
    return verdict, one_line(reason, 200), answer[0] if isinstance(answer[0], dict) else {}


def why_not(verdict, reason):
    """'' for a verdict of clear; otherwise the reason the issue is not handed out."""
    if verdict == "clear":
        return ""
    reason = one_line(reason, 200)
    if verdict in ("resume", "blocked"):
        return f"{EXISTING_WORK} {reason or verdict}"
    return f"{EXISTING_WORK} could not be determined ({reason or verdict or 'no answer'}) — look at the issue's pull requests and branches"


def existing_work(where, repo, n):
    """'' when the existing-work check says clear for the issue; otherwise the reason it is not handed out."""
    return why_not(*looked_up(where, repo, n)[:2])


def blocks_for_sure(answer, n):
    """Whether the check found a pull request that blocks the issue whatever a read that failed would have said: an open one
    that is not the issue's own (E1, E7), or a merged one (E3) when the reopenings of the issue were read. Closed list."""
    return any((e.get("kind") in ("E1", "E7") and e.get("own") is False and e.get("trusted", True))
               or (e.get("kind") == "E3" and e.get("excused") is False and not e.get("events_unread"))
               for e in answer["issues"][str(n)].get("evidence") or [])


ASKED_AT_ONCE = 100   # issues in one call of the check: its command line stays short, and a next that is ended loses one call at most


def existing_work_of_all(where, repo, numbers):
    """{issue: the reason it is not handed out, or '' when it is to be asked about by itself}, from one call of the check
    (#954). By itself: an issue it says clear for, since a pull request can be opened until its turn comes, and one it could
    not read something about, since the next read may answer. An `unknown` that only limits of the check explain
    (`limits`, #940) is settled: reading again changes nothing. When a read of the call failed, a branch to resume may be a
    leftover the check could not tell, so only a pull request that blocks for sure is settled."""
    answer, out = asked(where, repo, numbers), {}
    failed = isinstance(answer[0], dict) and [e for e in answer[0].get("errors") or [] if e not in (answer[0].get("limits") or [])]
    for n in numbers:
        verdict, reason = said_of(answer, n)
        limits, left = answer[0].get("limits") or [] if verdict == "unknown" else [], reason
        for limit in limits:
            left = left.replace(limit, "")
        settled = (verdict == "resume" and not failed) or (verdict == "blocked" and (not failed or blocks_for_sure(answer[0], n))) \
            or (limits and reason and (not failed or not left.strip("; ")))
        out[n] = why_not(verdict, reason) if settled else ""
    return out


# ── the open pull requests, before the issues (#940) ───────────────────────
#
# Rest mode merges nothing itself. A pull request it may take over is handed out as the issue it declares, with the number
# and the branch of the pull request: the skill goes on from there at the verify step, and the one close stage merges it,
# with every guardrail of any other issue. What is decided here is only which pull requests that is worth doing for.

PR_FIELDS = ("number", "title", "body", "isDraft", "baseRefName", "headRefName", "headRefOid", "isCrossRepository", "mergeable", "createdAt", "updatedAt")
PR_QUERY = ("query($o:String!,$r:String!,$c:String){repository(owner:$o,name:$r){"
            "pullRequests(states:OPEN,first:%d,after:$c,orderBy:{field:CREATED_AT,direction:ASC}){"
            "pageInfo{hasNextPage endCursor} nodes{%s author{login}}}}}" % (PAGE, " ".join(PR_FIELDS)))
MERGEABLE_ASKS = 5   # GitHub works out `mergeable` after it was asked for it
PR_LIMIT = 1000      # open and merged pull requests the existing-work check reads at most (of each), without --pr-limit too


def checked_pr(node):
    """The node of a pull request, after checking every field the decision reads."""
    try:
        ok = (isinstance(node["number"], int) and not isinstance(node["number"], bool)
              and (node["author"] is None or isinstance(node["author"]["login"], str))
              and all(isinstance(node[k], str) for k in PR_FIELDS if k not in ("number", "isDraft", "isCrossRepository"))
              and all(isinstance(node[k], bool) for k in ("isDraft", "isCrossRepository")) and ts(node["createdAt"]) > 0)
    except (KeyError, TypeError):
        ok = False
    if not ok:
        raise lacks("a pull request in the answer lacks an expected field", "the open pull requests")
    return node


def read_prs(repo):
    """Every open pull request of the repository, by number. A list that was not read whole is no list (Stop)."""
    return sorted(read_whole(repo, PR_QUERY, "pullRequests", "the open pull requests", checked_pr), key=lambda p: p["number"])


def sorted_out(st, prs, lst, me):
    """[(pull request, the issue it is for or None, why a person or an order is needed)] by what the two lists say; the
    reason is '' when they say nothing against taking it over (closed list, the first rule that holds)."""
    stacked_on = {p["baseRefName"] for p in prs if not p["isCrossRepository"]}
    classes = {n: name for name, numbers in lst["classes"].items() for n in numbers}
    out = []
    for p in prs:
        declared = issuerefs.numbers(p["body"])[0]
        n = declared[0] if len(declared) == 1 else None
        author = (p["author"] or {}).get("login")
        head, base = one_line(p["headRefName"], 80), one_line(p["baseRefName"], 80)
        waits = openpr.title_waits(p["title"]) or openpr.waits(p["body"])
        cls = classes.get(n)
        out.append((p, n, next((why for holds, why in (
            (st["path"] != "PR", "this run is on the direct-commit path, which takes no pull request over"),
            (p["isCrossRepository"], "its branch is in a fork"),
            (p["baseRefName"] != st["default"], f"it is stacked: it goes into {base}, not into {one_line(st['default'], 80)}"),
            (p["headRefName"] in stacked_on, f"another open pull request is stacked on its branch {head}"),
            (p["isDraft"], "it is a draft"),
            (author != me, f"it was opened by {one_line(author or 'an account GitHub does not name', 80)}, not by the account of this run"),
            (bool(waits), waits),
            (n is None, f"it declares {len(declared)} issues ({nums(declared[:PATHS_KEPT])}), and the close stage takes one"
                        if declared else "it declares no issue (a line that starts with Refs and names one)"),
            (issuerefs.numbers(p["body"], issuerefs.COMMIT_REFS)[0] != declared,
             "its merge would close its issue by itself (a line that starts with Closes, Fixes or Resolves)"),
            (n is not None and not branchname.is_own(n, p["headRefName"]),   # as close-stage.py push takes it
             f"its branch {head} is not one of #{n} (idd/{n} or idd/{n}-…)"),
            (cls is None, f"#{n}, which it declares, is not an open issue"),
            # verified is no obstacle here: an issue stands there because its pull request was not merged
            (cls not in ("candidate", "verified"), f"#{n}, which it declares, is not to be run: {LABELS.get(cls)}"),
        ) if holds), "")))
    return out


def conflicts(repo, p):
    """'' when GitHub says that the pull request can be merged without a conflict; otherwise what it says."""
    asked = 0
    said = {"MERGEABLE": True, "CONFLICTING": False}.get(p["mergeable"])
    while said is None and asked < MERGEABLE_ASKS:
        time.sleep(0 if TEST else 3)
        said = gh_json(["api", f"repos/{repo}/pulls/{p['number']}"], f"PR #{p['number']}").get("mergeable")
        asked += 1
    return "" if said is True else "it conflicts with its base branch" if said is False else "GitHub did not say whether it conflicts with its base branch"


def worked_on_here(cwd, top, where, n, p):
    """'' when nothing in the repository the run was started in says that the issue is being worked on there, or holds work
    that the pull request does not have; otherwise the first sign of it (closed list). A run on another machine is not seen."""
    own = idd_branches(cwd).get(n, [])
    trees = git(cwd, ["worktree", "list", "--porcelain"], "could not list the working trees", f"check that git can read this working tree, {AGAIN}")
    for name in own:
        if f"branch refs/heads/{name}" in trees.splitlines():
            return f"a working tree of this repository has {one_line(name, 80)} checked out: someone may be working there"
    held = lambda commit: git_ok(where, ["merge-base", "--is-ancestor", commit, p["headRefOid"]])
    for name in own:
        tip = line_of(git(cwd, ["rev-parse", "--verify", f"refs/heads/{name}^{{commit}}"], f"could not read {one_line(name, 80)}",
                          f"check that git can read this working tree, {AGAIN}"))
        if not held(tip):
            return f"the local branch {one_line(name, 80)} has commits that the pull request does not have"
    for name, commit, _ in local_commits(cwd, p["baseRefName"])[0].get(n, []):
        if not held(commit):
            return f"the local branch {one_line(name, 80)} has a commit of #{n} ({commit}) that the pull request does not have"
    main = main_of(top)[0]   # idd-clone.py makes its clones there, also when this run was started in a linked one
    for place, what in ((dir_of(top, n), "a directory an earlier rest run left"),
                        *((os.path.join(folder, *WORKTREES.split("/"), f"clone-{n}"), "a clone another session made for it")
                          for folder in dict.fromkeys((top, main)))):
        if os.path.lexists(place):
            return Whole(f"{what} is there: {place} — rest mode removes no directory")
    try:   # or at the place create --dir was given, anywhere on this machine; its record goes when the clone is cleaned up (#880)
        given = workdirs.given_places(main).get(n)
    except workdirs.PlacesUnreadable as why:
        return f"the record of the clones idd-clone.py put elsewhere cannot be read ({one_line(why, 120)}): one of #{n} may be there"
    if given and os.path.lexists(given):
        return Whole(f"a clone another session made for it (idd-clone.py cleanup {n} removes it once nothing in it would be lost) "
                     f"is there: {given} — rest mode removes no directory")
    if given:
        return Whole("a clone another session made for it is not at its place now and may hold commits that are nowhere else; when "
                     f"it is gone for good, forget it with: {workdirs.forget(main, n)} (it was put at {given}; when it was moved, "
                     f"idd-clone.py create {n} --dir <where it is now> takes it back)")
    began = reststate.age(os.path.join(state_dir(cwd), f"idd-all-run-{n}.json"), now())
    if began is not None and began < STATE_TTL and not os.path.lexists(os.path.join(state_dir(cwd), f"idd-all-result-{n}.json")):
        return f"an /idd-all run of #{n} wrote its record in this working tree less than 24 hours ago and no result: it may be going on"
    return ""


def state_dirs(cwd):
    """The state folder of every working tree of the repository at `cwd`: an /idd-all run that named its issue may have run
    in any of them. One whose folder is behind a symbolic link holds no record: the helpers write through none."""
    trees = git(cwd, ["worktree", "list", "--porcelain"], "could not list the working trees", f"check that git can read this working tree, {AGAIN}")
    found = [state_dir(cwd)]
    for line in trees.splitlines():
        if line.startswith("worktree "):
            with contextlib.suppress(Stop):
                found.append(state_dir(line[len("worktree "):]))
    return list(dict.fromkeys(found))


_CLOSE_STAGE = []


def close_stage():
    """close-stage.py as a module: what it would stop on is asked with its own functions, not with a copy of them."""
    if not _CLOSE_STAGE:
        spec = importlib.util.spec_from_file_location("close_stage", os.path.join(HERE, "close-stage.py"))
        _CLOSE_STAGE.append(importlib.util.module_from_spec(spec))
        spec.loader.exec_module(_CLOSE_STAGE[0])
    return _CLOSE_STAGE[0]


@contextlib.contextmanager
def bare_allowed():
    """git -C <the repository of the existing-work check, a bare one this helper made> also works where the configuration
    allows a bare repository only when it is named (safe.bareRepository=explicit)."""
    count = os.environ.get("GIT_CONFIG_COUNT")
    at = int(count) if re.fullmatch(r"[0-9]{1,6}", count or "") else 0
    one_more = {f"GIT_CONFIG_KEY_{at}": "safe.bareRepository", f"GIT_CONFIG_VALUE_{at}": "all"}
    os.environ.update(one_more, GIT_CONFIG_COUNT=str(at + 1))
    try:
        yield
    finally:
        for k in one_more:
            os.environ.pop(k, None)
        if count is None:
            os.environ.pop("GIT_CONFIG_COUNT", None)
        else:
            os.environ["GIT_CONFIG_COUNT"] = count


def held_back(cwd, top, repo, where, p, n, me, default):
    """(why a person is needed for the pull request, None), or ('', what the attempt keeps of it) when this run may take it
    over now. Stop (Unread among them) when what decides it cannot be read. The judgements are the close stage's own
    (lib/intent.py, lib/openpr.py, close-stage.py), asked before a verify is spent on a pull request that it would refuse."""
    number, opened = p["number"], ts(p["createdAt"])
    try:
        openpr.check_people(repo, number, me)
        view = openpr.read(repo, number)
        openpr.check_open(view, p["headRefName"], default, me)
        comments, meta = issue_comments(repo, n), intent.issue_meta(repo, n)
        since, known = openpr.window(comments, opened, repo)
        openpr.check_talk(repo, number, me, opened, since, known, comments, meta)
        openpr.check_ci(number, n, p["headRefOid"], comments, state_dirs(cwd))
        intent.check_issue_authors(repo, meta)
        intent.check_intent(repo, n, {}, comments, issue_view(repo, n))
        intent.check_premise(comments, repo)
    except Unread:
        raise
    except Stop as why:
        return str(why), None
    why = conflicts(repo, p)
    if why:
        return why, None
    why = other_work(where, repo, n, p)   # it fetches the branches of origin into `where`
    if why:
        return why, None
    with bare_allowed():
        head = line_of(run_cmd([*GIT, "-C", where, "rev-parse", "-q", "--verify", f"refs/remotes/origin/{p['headRefName']}^{{commit}}"])[1])
        if head != p["headRefOid"] or view["head"]["sha"] != head:   # the fetch just now, the list and the one read say one commit
            return "its branch was moved or deleted while it was looked at: someone may be working on it", None
        why = close_stage().refused_before(where, repo, default, head, n, view["title"], view["body"] or "")
        if why:
            return why, None
        commits = git(where, ["rev-list", f"refs/remotes/origin/{default}..{head}"], "could not list its commits",
                      f"look at {one_line(where, 200)}, {AGAIN}").split()
        try:
            openpr.check_accounts(repo, number, commits, me)
        except Unread:
            raise
        except Stop as why:
            return str(why), None
        why = worked_on_here(cwd, top, where, n, p)
    return why, None if why else {"opened": iso(opened), "since": iso(since), "diagnosis": known}


def other_work(where, repo, n, p):
    """'' when the existing-work check finds this pull request and its branch for the issue and nothing else; otherwise what
    else there is, or the limit of the check that hides it. A read of the check that failed is no reason to leave the pull
    request: Unread."""
    verdict, reason, answer = looked_up(where, repo, n, "--pr-limit", str(PR_LIMIT))
    errors, limits = answer.get("errors") or [], answer.get("limits") or []
    failed = [e for e in errors if e not in limits]
    if verdict != "blocked" and (failed or verdict is None or (verdict == "unknown" and not limits)):
        raise Unread(f"could not read whether there is other work on #{n}: {one_line('; '.join(failed) or reason or 'no answer', 200)}")
    if verdict == "blocked" or verdict == "resume":
        others = [e["ref"] for e in answer["issues"][str(n)]["evidence"]
                  if (e["kind"] in ("E1", "E3", "E4") or e["kind"] == "E7" and e["trusted"]) and not e.get("excused") and e.get("pr") != p["number"] and e.get("branch") != p["headRefName"]]
        if verdict == "blocked" or others:
            return f"there is other work on #{n}: {one_line(', '.join(others) or reason, 200)}"
    if limits:
        return f"other work on #{n} could not be ruled out: {one_line('; '.join(limits), 200)}"
    return "" if verdict == "resume" else f"the existing-work check does not find it for #{n}"


class Whole(str):
    """A reason with a path or a command in it, which is wrong when it is cut or when two spaces in it become one."""


def left_because(why):
    """The reason a pull request is left for a person with, on one line: a Whole one with every character it has (a control
    character reads as a space), any other as a reason of an issue."""
    return "".join(ch if ch.isprintable() else " " for ch in why) if isinstance(why, Whole) else one_line(why, REASON_MAX)


def left_before(st, p):
    """Why this run left the pull request for a person already; '' when it did not, or when the pull request has another head
    commit or was updated since (as the list says that is read anyway): it is judged once more then."""
    return next((Whole(x["reason"]) for x in st["prs"]["left"] if x["number"] == p["number"]   # written by left_because
                 and x.get("updated") == p["updatedAt"] and x.get("head") == p["headRefOid"]), "")


def next_pr(cwd, top, repo, st, lst):
    """(pull request, its issue, what the attempt keeps of it) for the first open pull request this run takes over now, or
    None when there is none. Every pull request before it that a person is needed for is written into the state with the
    reason as soon as that is known, and no later call judges it again (left_before)."""
    prs, where = read_prs(repo), None
    me = session_login() if prs else ""
    attempted = {x["issue"] for x in st["attempts"]}
    done = {x.get("pr") for x in st["attempts"]}
    there = {p["number"] for p in prs} - done   # one that is not open any more is nothing to list
    st["prs"]["left"] = [x for x in st["prs"]["left"] if x["number"] in there]
    for p, n, why in sorted_out(st, prs, lst, me):
        if p["number"] in done or left_before(st, p):   # this run had it already: the report says what became of it
            continue
        if not why and n in attempted:
            why = f"this run attempted #{n} already, for another pull request"
        if not why:
            where = where or check_repo(cwd, st["origin"])
            why, kept = held_back(cwd, top, repo, where, p, n, me, st["default"])
        if not why:
            return p, n, kept
        one = {"number": p["number"], "reason": left_because(why), "updated": p["updatedAt"], "head": p["headRefOid"]}
        st["prs"]["left"] = sorted([x for x in st["prs"]["left"] if x["number"] != one["number"]] + [one], key=lambda x: x["number"])
        save_state(cwd, st)
        print(f"→ PR #{one['number']} is left for a person: {one['reason']}", file=sys.stderr)
    return None


def pr_lines(st, repo, lst):
    """What start says about the open pull requests: read before the run state is written, so that a list that cannot be
    read leaves no run behind."""
    if st.get("prs") is None:
        return ["this run began before rest mode looked at open pull requests: it goes on with the issues, and an issue with a pull request is existing work"]
    if st["prs"]["done"]:
        return ["open pull requests: this run has looked at them already; it goes on with the issues"]
    prs, done = read_prs(repo), {x.get("pr") for x in st["attempts"]}   # those the run had already are in the report
    # one the check does not read can be for any issue: each would be recorded as tried, and none run (#955). Only a new run is
    # refused (its state was never written): one that goes on can have an issue in flight
    if len(prs) >= PR_LIMIT and not st["updated_at"]:
        raise Stop(f"{repo} has {len(prs)} open pull requests, and the existing-work check reads no more than {PR_LIMIT}: one it "
                   "does not see could be for any issue, so nothing could be handed out — no run is begun; merge or close "
                   "some of them, or name the issues: /idd-all #N")
    rows = [(p, n, left_before(st, p) or why) for p, n, why in sorted_out(st, prs, lst, session_login() if prs else "") if p["number"] not in done]
    take = [f"PR #{p['number']} (#{n})" for p, n, why in rows if not why]
    return [f"open pull requests not handled yet ({len(rows)}), handled before any other issue is handed out",
            f"  to take over, each unless a check at its turn finds a reason not to ({len(take)}): {', '.join(take) or '-'}"
            ] + [f"  left for a person: PR #{p['number']} — {left_because(why)}" for p, n, why in rows if why]


def write_out(text, what, then):
    """Write `text` to standard output and flush it. Stop when it cannot be written (standard output closed, full, or
    its reader gone), saying what was not written and what was kept: start writes its state only after this, and
    report deletes it only after this, so that a token or a report nobody got never counts. What is left in the buffer
    goes nowhere, so that the exit does not fail on it again."""
    try:
        if sys.stdout is None:
            raise OSError("standard output is closed")
        print(text)
        sys.stdout.flush()
    except (OSError, ValueError) as exc:
        if sys.stdout is not None:
            try:
                os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
            except (OSError, ValueError):
                pass
        raise Stop(f"{what} could not be written ({one_line(exc, 120)}): {then} — {AGAIN}")


def one_line(text, limit=None):
    """The text on one line, without control characters; cut to `limit` characters when one is given."""
    text = " ".join("".join(ch if ch.isprintable() else " " for ch in str(text)).split())
    return text if limit is None or len(text) <= limit else text[:limit - 1] + "…"


def nums(numbers):
    return " ".join(f"#{n}" for n in numbers) or "-"


def emit(obj, code=0):
    print(json.dumps(obj, ensure_ascii=False))
    return code


def refuse(msg):
    print(f"rest-queue: {msg}", file=sys.stderr)
    return 1


def usage(msg):
    print(f"rest-queue: {msg}\n{__doc__.split(chr(10) + chr(10))[1]}", file=sys.stderr)
    return 2


def list_lines(lst, attempted=(), branches=None, dirs=None, commits=None):
    """`commits`: {issue: [(local branch, commit, …), …]} of local_commits; `branches`: {issue: [local branch names]} of the repository the run was started in; `dirs`: {issue: what is
    at the place of its directory}; both when there is a working tree to look at."""
    there = set(branches or {}) | set(dirs or {}) | set(commits or {})
    local = [n for n in lst["order"] if n not in attempted and n in there]
    todo = [n for n in lst["order"] if n not in attempted and n not in there]
    diagnosed = sum(1 for n in todo if n in lst["diagnosed"])
    lines = [f"open issues: {lst['open']}",
             f"to run ({len(todo)}): {nums(todo)}",
             f"  diagnosed {diagnosed}, not diagnosed {len(todo) - diagnosed}"]
    if local:
        lines.append(f"candidates with a local branch or a directory an earlier run kept, recorded as existing work when their turn comes ({len(local)}): {nums(local)}"
                     + "".join(f"; #{n} has commits on {one_line(commits[n][0][0], 120)}" for n in local if n in (commits or {}) and n not in (branches or {})))
    if attempted:
        lines.append(f"already attempted in this run ({len(attempted)}): {nums(sorted(attempted))}")
    for name in ("needs-person",) + NOT_RUN:
        lines.append(f"{LABELS[name]} ({len(lst['classes'][name])}): {nums(lst['classes'][name])}")
    return lines


# ── commands ───────────────────────────────────────────────────────────────

EMPTY_OK = {"--reason"}   # an empty reason reads as none given; every other value must be there


def repo_ok(repo):
    """owner/name, each part of the characters GitHub allows and neither `.` nor `..` (the value goes into API paths)."""
    return bool(REPO_RE.match(repo)) and all(part not in (".", "..") for part in repo.split("/"))


def parse(argv, valued, switches=()):
    """{flag: value} for the flags in `valued`, True for those in `switches`; None on a malformed command line."""
    out, i = {}, 0
    while i < len(argv):
        flag = argv[i]
        if flag in switches and flag not in out:
            out[flag] = True
            i += 1
        elif flag in valued and flag not in out and i + 1 < len(argv) and (argv[i + 1] != "" or flag in EMPTY_OK):
            out[flag] = argv[i + 1]
            i += 2
        else:
            return None
    return out


def common(argv, valued, need, switches=(), cwd_there=True):
    """The arguments, checked; None for a wrong call. `cwd_there`: --cwd must be a folder (here takes one that is not
    there: a directory that was moved or removed is a reason line, not a wrong call)."""
    a = parse(argv, valued, switches)
    if a is None or any(k not in a for k in need):
        return None
    if "--cwd" in a and ((cwd_there and not os.path.isdir(a["--cwd"])) or not a["--cwd"]):
        return None
    if "--repo" in a and not repo_ok(a["--repo"]):
        return None
    if "--issue" in a and not re.match(r"^[0-9]{1,9}$", a["--issue"]):
        return None
    if "--token" in a and not reststate.TOKEN_RE.match(a["--token"]):   # the form start prints: 24 hexadecimal digits
        return None
    return a


def cmd_args(argv):
    given = argv[1:] if argv[:1] == ["--"] else argv
    mode, reason = classify_args(given)
    if cloudsession.is_cloud() and mode != "refuse":   # #416: what a cloud session cannot run is refused at the first step
        if mode == "rest":
            mode, reason = "refuse", cloudsession.NO_REST
        elif "--in-chain" in given:
            mode, reason = "refuse", cloudsession.NO_CHAIN
    return emit({"mode": mode, "reason": reason} if mode == "refuse" else {"mode": mode}, 1 if mode == "refuse" else 0)


def cmd_list(argv):
    a = common(argv, {"--repo"}, ["--repo"], {"--json"})
    if a is None:
        return usage("list --repo O/R [--json]")
    lst = listing(a["--repo"])
    if a.get("--json"):
        return emit(lst)
    print("\n".join(list_lines(lst)))
    return 0


def cmd_start(argv):
    a = common(argv, {"--cwd", "--repo", "--path", "--requested-path", "--review"}, ["--cwd", "--repo", "--path", "--review"], {"--take-over"})
    if a is None or a["--review"] not in ("yes", "no"):
        return usage("start --cwd C --repo O/R --path PR|direct-commit [--requested-path P] --review yes|no [--take-over]")
    cwd, repo, path, review = a["--cwd"], a["--repo"], a["--path"], a["--review"] == "yes"
    # the steps of an issue's pipeline would use them, whichever directory they run in (kind 2 of the spec's closed list);
    # every one that is set is named in one answer, so that the user unsets them once (#674)
    why = [f"{', '.join(found)} is set in the environment: {what}" for found, what in (
        ([v for v in GIT_LOCATION_VARS if v in os.environ], "git would use the repository it names"),
        ([v for v in GIT_CONFIG_FILE_VARS if v in os.environ], "git config would read and write the file it names"))
        if found]
    if why:
        raise Stop("; ".join(why) + ", not those of the directory of an issue — no run is begun; "
                   "unset what is named here, then start again")
    if path not in reststate.PATHS:
        raise Stop(f"rest mode runs on the PR path or the direct-commit path, not on {one_line(path, 40)!r}")
    if a.get("--requested-path", path) != path:   # nobody chose this path: its close stage would push nothing
        raise Stop(f"this run asked for the {one_line(a['--requested-path'], 40)} path and was downgraded to {path} (the "
                   "ralph-loop plugin is missing) — no run is begun: install that plugin and give the same command again; "
                   "or, when the issues are to be pushed to the default branch with a person present, give it with --no-pr "
                   "(in place of --pr when the command has it) and the other flags kept")
    if path == "direct-commit" and "--requested-path" not in a:   # said, not assumed: a downgrade looks the same here
        return usage("start --path direct-commit takes --requested-path too: the path of the line '→ requested path:'")
    top = ensure_top(cwd)   # before anything is written, the state folder included
    log = os.environ.get("IDD_STOP_LOG")
    if log and not os.path.isabs(log):   # the close stage of each issue resolves it in the directory of the issue
        raise Stop(f"IDD_STOP_LOG is a relative path ({one_line(log, 120)}): the close stage of each issue would resolve it "
                   "in the directory of the issue, below this working tree — no run is begun; give it an absolute path "
                   "outside the repository, then start again")
    if below(log or os.path.expanduser(STOP_LOG_DEFAULT), top):
        what = (f"IDD_STOP_LOG names a file below this working tree ({one_line(log, 120)})" if log else
                f"the default record of the verify stop modes ({STOP_LOG_DEFAULT}) is below this working tree")
        raise Stop(f"{what}: the record of the verify stop modes would be written there — no run is begun; point "
                   "IDD_STOP_LOG outside the repository, then start again")
    ensure_ignored(cwd)   # before anything is read or written
    lock_run(cwd, True)
    st, problem = read_state(cwd, repo)
    again = "then give the same command again (same flags)"
    if st is None and problem and not problem.startswith(OTHER_REPO) and state_written_within(cwd, STATE_TTL):
        # the review flag of that run cannot be read: a new run in its place would drop it
        raise Stop(f"a run state file is in this working tree and cannot be used ({problem}): {STATE_REL} — it was written in "
                   "the last 24 hours, so it is not replaced; delete it when no rest run is going on in this working tree, "
                   f"{again}")
    resumed = st is not None and now() - ts(st["updated_at"]) < STATE_TTL
    if resumed and not a.get("--take-over"):   # a session may be running it: taking it over is said, not done by default
        raise Busy(f"an unfinished rest run is in this working tree (started {one_line(st['started_at'], 40)}, last active "
                   f"{one_line(st['updated_at'], 40)}) and a session may be running it — when no other session runs it, take it "
                   "over with start --take-over and the same flags; the session that ran it then ends at its next command")
    other = other_run(cwd, repo) if st is None else None
    if other and now() - ts(other["updated_at"]) < STATE_TTL and not a.get("--take-over"):
        raise Busy(f"an unfinished rest run for {one_line(other['repo'], 80)} is in this working tree (last active "
                   f"{one_line(other['updated_at'], 40)}) and a session may be running it — when no other session runs it, "
                   "start --take-over replaces it with a run for this repository; the session that ran it then ends at its next command")
    if resumed and st["path"] != path:   # the two paths end differently (a pull request, a push): the flags of a run are its own
        raise Stop(f"the unfinished rest run in this working tree is on the {st['path']} path, and this command resolved to "
                   f"{path}: nothing is changed — take it over with the flags it was started with; ending it with its "
                   "report is the way to change the path")
    unreported = [] if resumed else forgotten(st if st is not None else other) if (st or other) else []   # a run nobody ended with its report
    gate_configured(cwd, "no run is begun" if not resumed else "nothing is changed")   # before the list and before any issue (#856)
    lst = listing(repo)   # before anything is written: a failed read leaves no run behind
    branches = idd_branches(cwd)
    differs = ""
    if resumed:
        if st["review"] and not review:
            differs = "the review flag differs: this run was started with --review and keeps it (ending the run with its report is the way to drop it)"
        elif review and not st["review"]:
            flight = in_flight(st)
            differs = ("the review flag differs: --review is added to this run, every issue handed out from here on stops at verified"
                       + (f"; a close stage that is already running for #{flight['issue']} is not stopped by it (it read the flag "
                          "when it started)" if flight else ""))
        st["review"] = st["review"] or review
    else:
        default = gh_json(["repo", "view", repo, "--json", "defaultBranchRef"],
                          f"the default branch of {repo}").get("defaultBranchRef") or {}
        default = default.get("name") if isinstance(default, dict) else None
        if not isinstance(default, str) or not branch_name_ok(cwd, default):
            raise Stop(f"could not read the default branch of {repo} from GitHub")
        st = {"version": STATE_VERSION, "repo": repo, "path": path, "default": default, "origin": origin_url(top, repo),
              "review": review, "started_at": iso(now()), "updated_at": "", "attempts": [], "stop": None,
              "prs": {"done": False, "left": []}}   # the open pull requests come before the issues (#940)
    pulls = pr_lines(st, repo, lst)
    token = secrets.token_hex(12)   # printed once, below; the state keeps only its digest
    st["token_digest"] = reststate.digest(token)
    ensure_dirs_ignored(top)   # the directory of each issue is made below the top: git is not to list it there
    out = []
    attempted = [x["issue"] for x in st["attempts"]]
    head = f"rest run for {repo} — "
    head += (f"resumed (started {one_line(st['started_at'], 40)}, {len(attempted)} attempt(s) so far)" if resumed
             else f"new (started {one_line(st['started_at'], 40)})")
    out.append(head)
    out.append(f"token: {token}")
    out.append("keep the token with the run (the task list): every command of this run takes it as --token, and it is printed "
               "only here; a start --take-over gives a new one, and this one then no longer counts")
    if resumed:
        out.append("taken over: the token of the session that ran this run no longer counts; that session ends its invocation "
                   "at its next command")
    direct = st["path"] == "direct-commit"
    out.append("review: " + ("yes — every issue stops at verified, nothing is " + ("pushed" if direct else "merged") if st["review"]
                             else "no — an issue whose verify is clean is " + ("pushed to the default branch" if direct else "merged") + " and closed"))
    if direct:
        out.append(f"path: direct-commit — no pull request; every issue commits on {one_line(st['default'], 60)} in its own directory, the "
                   "questions of its steps are asked, and the commits of an issue that stops stay in its directory")
    out.append(f"each issue runs in a directory of its own below {WORKTREES}/; this working tree is not used and can be worked in meanwhile")
    if differs:
        out.append(differs)
    if problem.startswith(OTHER_REPO):   # said, not silent: the attempts of that state are not carried over
        out.append(f"a run state was found in this working tree, and {problem}; this is a new run, and it replaces that file")
    elif problem:
        out.append(f"a run state was found in this working tree but cannot be used ({problem}) — it is older than 24 hours; this is a new run, and it replaces that file")
    if unreported:
        out.append("an earlier rest run in this working tree was never ended with its report; what it kept and nobody was told:")
        out.extend(unreported)
    if st["stop"]:
        out.append(f"this run stopped earlier: {one_line(st['stop']['reason'], REASON_MAX)} — next hands out nothing; call report to end it")
    flight = in_flight(st)
    if flight:
        out.append(f"in flight, no result recorded yet: #{flight['issue']}" + (f" in {flight['dir']}" if flight.get("dir") else ""))
    mine = {x["issue"] for x in st["attempts"] if x.get("dir")}   # the directories of this run are not existing work
    commits, not_compared = local_commits(cwd, st["default"])
    out.append("\n".join(list_lines(lst, attempted, branches, {n: p for n, p in kept_dirs(top).items() if n not in mine}, commits)))
    out += pulls
    out += not_compared
    out.append("a candidate with a pull request or a branch on GitHub is not run either: it is recorded as existing work when its turn comes"
               + (", unless the run took its pull request over before" if st.get("prs") else ""))
    # The output first, the state after it: a token that was not written out is no token of the run, and the token of
    # the start before (or of the session a take-over would replace) still counts (write_out).
    write_out("\n".join(out), "the output of start", "the run state is as it was, and the token it would have printed "
              "does not count")
    save_state(cwd, st)   # a resumed run too: starting is activity, and the 24 hours count from the last one
    return 0


def state_written_within(cwd, seconds):
    """True when the run state file was written less than `seconds` ago (by the file's own time)."""
    old = reststate.age(state_path(cwd), now())
    return old is not None and old < seconds


def paths_of(x):
    """[(label, path)] of the closed list the report names for an attempt, each only while something is at it: the
    directory of the issue; what was at its place when next found the place taken; a temporary folder of its clone."""
    out = []
    if x.get("dir") and x.get("made") and x.get("mark") and os.path.lexists(x["dir"]) and not reststate.is_handout(x, x["dir"]):
        # something else is at the place now: not the clone the run made (r15 #11); the report does not offer it as one
        out.append(("at the place of its directory now, something that is not the clone the run made", x["dir"]))
    elif x.get("dir") and (x.get("made") or not x.get("place")) and os.path.lexists(x["dir"]):
        out.append(("its directory" if x.get("made") else "its directory, not finished", x["dir"]))
    elif x.get("dir") and x.get("made"):   # handed out, and moved or removed since: where it was, said so (r14 #11)
        out.append(("where its directory was made, not there any more", x["dir"]))
    if x.get("place") and os.path.lexists(x["place"]):
        out.append(("what is at the place of its directory", x["place"]))
    out += [("a temporary folder of its clone, left by a next that was ended", t)
            for t in x.get("tmps", []) if os.path.lexists(t)]
    return out


def forgotten(st):
    """What a run that was never ended with its report left, as lines: only its report would have said it. The paths
    are printed as they are (a state with a path that cannot be printed is not usable)."""
    lines = []
    for x in st["attempts"]:
        found = paths_of(x)
        if found:
            lines.append(f"  #{x['issue']} — " + ("handed out, no outcome recorded" if x["outcome"] is None else x["outcome"]))
            lines += [f"    {label}: {p}" for label, p in found] + not_pushed(st, x)
    return lines


def stopped_attempt(n, reason, place=None):
    stamp = iso(now())
    return {"issue": n, "handed_at": stamp, "outcome": "stopped", "recorded_at": stamp,
            "reason": one_line(reason, REASON_MAX), "dir": None, "made": False, "left": "none", "place": place}


def finish_dir(cwd, top, st, flight):
    """Make (or take up) the directory of the issue in flight and mark it as made. False when its place is taken:
    the issue is then recorded as stopped, with the place, and nothing is removed."""
    save = lambda: save_state(cwd, st)
    try:
        if os.path.lexists(flight["dir"]) and adopt(flight):   # an earlier next moved it there and was ended before it said so
            pass
        else:
            make_dir(cwd, top, st, flight, save)
    except Taken as exc:
        flight.update({"outcome": "stopped", "reason": one_line(exc, REASON_MAX), "recorded_at": iso(now()), "left": "none",
                       "place": flight["dir"]})
        save()
        print(f"→ #{flight['issue']} is not handed out: {one_line(exc, REASON_MAX)}", file=sys.stderr)
        return False
    d = flight["dir"]   # at its place now: the folder itself, and the push URL git gives it there (r15 #4, #6)
    try:
        ident = os.stat(d)
    except OSError as exc:
        raise Stop(f"the directory of #{flight['issue']} cannot be read at its place ({exc.strerror or exc})")
    got = reststate.origins(d)
    bad = origin_mismatch([u for u in (got[1].split("\n") if got else []) if u.strip()] or [""], st["repo"])
    if not got or bad:
        raise Stop(f"git gives the directory of #{flight['issue']} at its place a push URL that does not name {st['repo']}"
                   + (f" ({bad[0]} {bad[1]})" if bad else " (it reports none)") + ": a configuration that applies to that "
                   "folder would push elsewhere — nothing is handed out; remove that configuration, then call next again")
    if line_of(got[0]) != st["origin"]:   # the fetch URL at the place is the one the run cloned from (r16 #3)
        shown = ", ".join(no_userinfo(u) for u in got[0].split("\n") if u.strip())   # without user parts (r17 #10)
        raise Stop(f"git gives the directory of #{flight['issue']} at its place a fetch URL that is not the one the run "
                   f"cloned from ({one_line(shown, 120)}): a configuration that applies to that folder would read "
                   "elsewhere — nothing is handed out; remove that configuration, then call next again")
    flight["ident"] = [ident.st_dev, ident.st_ino]
    flight["origin"], flight["push"] = line_of(got[0]), line_of(got[1])   # as git gives them at the place, checked above
    why = reststate.bound(flight, d)   # what here and where will ask, asked once before it is handed out (r16 #3)
    if why:
        raise Stop(f"the directory of #{flight['issue']} is not bound to it at its place: {why} — nothing is handed out")
    flight["made"] = True
    save()
    return True


def hand_out(cwd, top, st, n, **more):
    """Record issue `n` as handed out and make its directory: the attempt, or None when its place was taken meanwhile
    (it is then recorded as stopped)."""
    gate_configured(cwd, "nothing is handed out")   # it can have changed since start
    flight = {"issue": n, "handed_at": iso(now()), "outcome": None, "reason": "", "recorded_at": None,
              "dir": dir_of(top, n), "made": False, "left": None, "at": root_now(cwd), "mark": secrets.token_hex(16),
              "origin": "", "tmps": [], **more}
    st["attempts"].append(flight)
    save_state(cwd, st)   # the directory is named before it is made
    return flight if finish_dir(cwd, top, st, flight) else None


def taken_over(x):
    """What next prints for an issue handed out for its open pull request (#940): nothing for any other."""
    return {"pr": x["pr"], "resume_branch": x["branch"]} if x.get("pr") else {}


def cmd_next(argv):
    a = common(argv, {"--cwd", "--repo", "--token"}, ["--cwd", "--repo", "--token"])
    if a is None:
        return usage("next --cwd C --repo O/R --token K")
    cwd, repo = a["--cwd"], a["--repo"]
    top = ensure_top(cwd)
    lock_run(cwd, False)
    st = owned_state(cwd, repo, a["--token"], "nothing is handed out")
    if st is None:
        return refuse(NO_RUN)
    if st["stop"]:
        return emit({"next": None, "stopped": one_line(st["stop"]["reason"], REASON_MAX)})
    review = "yes" if st["review"] else "no"   # from the run state, so that it does not depend on anyone remembering it
    path = st["path"]                          # likewise (#583)
    root = os.path.realpath(cwd)
    flight = in_flight(st)
    if flight and not flight.get("made"):   # an earlier next was ended before the directory was complete
        flight = flight if finish_dir(cwd, top, st, flight) else None
    if flight:
        print(f"→ #{flight['issue']} is still in flight: finish it in its directory and call record", file=sys.stderr)
        on = line_of(in_dir(flight["dir"], ["symbolic-ref", "--quiet", "--short", "HEAD"])[1]) if own_top(flight["dir"]) else ""
        mine = bool(re.fullmatch(BRANCH_OF.format(n=flight["issue"]), on))   # none: the issue had not reached the step that creates it
        return emit({"next": flight["issue"], "in_flight": True, "dir": flight["dir"], "root": root,
                     "branch": on if mine else None, "path": path, "review": review, **taken_over(flight),
                     **(where_it_stood(flight, st["default"]) if path == "direct-commit" else {})})
    lst = listing(repo)
    while st.get("prs") and not st["prs"]["done"]:   # the open pull requests first (#940); a list that cannot be read ends the command
        found = next_pr(cwd, top, repo, st, lst)
        if found is None:
            st["prs"]["done"] = True
            save_state(cwd, st)
            break
        p, n, kept = found
        flight = hand_out(cwd, top, st, n, pr=p["number"], branch=p["headRefName"], **kept)
        if flight:
            test_sleep("AFTER_MAKE")
            print(f"→ next: PR #{p['number']} of #{n} in {one_line(flight['dir'], 200)}", file=sys.stderr)
            return emit({"next": n, "in_flight": False, "dir": flight["dir"], "root": root, "path": path, "review": review,
                         **taken_over(flight)})
    attempted = {x["issue"] for x in st["attempts"]}
    todo = [n for n in lst["order"] if n not in attempted]
    read_here = lambda: (idd_branches(cwd), local_commits(cwd, st["default"])[0])
    branches, commits = read_here()

    def kept_here(n):
        """(the reason, the place it names or None) when the repository at --cwd holds work on the issue; else ('', None)"""
        if n in branches:
            return f"{EXISTING_WORK} local branch {branches[n][0]}", None
        if n in commits:   # a branch that holds the work of several issues (#857), or the default branch before its push (#976)
            name, commit, lacks_it = commits[n][0]
            has = f"local branch {name} has a commit of it ({commit})"
            fetch = fetch_default(st["default"])
            if not lacks_it:
                return (f"{EXISTING_WORK} could not be determined ({has}, and this repository has no origin/{st['default']} to tell whether it was "
                        f"pushed) — run {fetch} there, or look at that commit"), None
            return f"{EXISTING_WORK} {has} that {lacks_it} does not have" + (
                f" — push it; or, when origin has it by now, run {fetch} there and rebase ({lacks_it} is as of the last fetch)"
                if name == st["default"] else ""), None
        place = dir_of(top, n)
        if os.path.lexists(place):
            return f"{EXISTING_WORK} directory {place} — rest mode removes no directory: look at it and delete it", place
        return "", None

    where = None    # the repository of the existing-work check, made once for this call
    looked = None   # {issue: what the check said when it was asked about many at once}; None: it was not asked yet (#954)
    while todo:
        n = todo.pop(0)
        # work that exists is for a person: four questions, in this order (closed list, the spec's)
        found, place = kept_here(n)
        if not found:
            where = where or check_repo(cwd, st["origin"])
            if looked is None:   # the first by itself: when it is clear, the others need no look now
                looked = {n: ""}
            elif n not in looked:
                others = [n] + [m for m in todo if not kept_here(m)[0]][:ASKED_AT_ONCE - 1]
                looked.update(existing_work_of_all(where, repo, others) if len(others) > 1 else {n: ""})
            found = looked[n] or existing_work(where, repo, n)   # by itself and right before it is handed out
            if not found:   # the check takes its time, and someone may work at --cwd meanwhile (#976): what is there is read once more
                branches, commits = read_here()
                found, place = kept_here(n)
        if found:
            st["attempts"].append(stopped_attempt(n, found, place))
            save_state(cwd, st)
            print(f"→ #{n} is not handed out: {one_line(found, REASON_MAX)}", file=sys.stderr)
            continue
        flight = hand_out(cwd, top, st, n)
        if not flight:   # its place was taken while it was made: the following candidate
            continue
        test_sleep("AFTER_MAKE")
        print(f"→ next: #{n} in {one_line(flight['dir'], 200)} ({len(todo)} more after it)", file=sys.stderr)
        return emit({"next": n, "in_flight": False, "dir": flight["dir"], "root": root, "remaining": len(todo),
                     "path": path, "review": review})
    save_state(cwd, st)
    return emit({"next": None, "done": True})


def cmd_where(argv):
    a = common(argv, {"--cwd", "--repo", "--token"}, ["--cwd", "--repo", "--token"])
    if a is None:
        return usage("where --cwd C --repo O/R --token K")
    st = owned_state(a["--cwd"], a["--repo"], a["--token"], "do not change to the directory of the issue")
    if st is None:
        return refuse(NO_RUN)
    flight = in_flight(st)
    if not flight or not flight.get("made"):
        return refuse("no issue of this run is in flight with a directory that was made — call next first")
    gone = dir_gone(os.path.realpath(a["--cwd"]), flight)
    if gone:   # the skill records the issue as stopped with this line: no step of its pipeline runs, nothing is removed
        return refuse(gone)
    print(flight["dir"])   # the path and nothing else: the skill takes it from here, not by writing it into a command
    return 0


def dir_gone(top, flight):
    """'' when the directory of the issue in flight is at its place, a repository of its own bound to the issue;
    otherwise the reason line for the issue (record it as stopped with it): the directory is not there, a symbolic link
    is on the way to it, or it is not the one the run made (reststate.bound)."""
    d, n = flight["dir"], flight["issue"]
    if not os.path.lexists(d):
        return (f"the directory of #{n} is not there ({one_line(d, 200)}): it was moved or removed — record #{n} as "
                "stopped with this line; the run goes on with the next issue")
    link = link_on_the_way(top, d)
    if link:
        return f"a symbolic link is on the way to the directory of #{n}: {one_line(link, 200)} — record #{n} as stopped with this line"
    if not own_top(d):
        return f"the directory of #{n} is not a repository of its own ({one_line(d, 200)}) — record #{n} as stopped with this line"
    if not reststate.is_handout(flight, d):   # the one judgment of "this folder is that hand-out" (here's, the close stage's)
        unbound = reststate.bound(flight, d) or "it is not the folder the run recorded"
        return f"the directory of #{n} is not bound to #{n}: {unbound} — record #{n} as stopped with this line"
    return ""


def cmd_here(argv):
    a = common(argv, {"--cwd", "--repo", "--issue", "--token"}, ["--cwd", "--repo", "--issue", "--token"], cwd_there=False)
    if a is None:
        return usage("here --cwd D --repo O/R --issue N --token K")
    d, repo, n = os.path.abspath(a["--cwd"]), a["--repo"], int(a["--issue"])   # as given: a symbolic link is not resolved away
    place = reststate.run_of(d)
    if place is None:
        st = load_state(d, repo) if os.path.isdir(d) else None
        flight = in_flight(st) if st else None
        if flight and flight["issue"] == n and flight.get("dir"):
            return refuse(f"{one_line(d, 200)} is not the directory of #{n}, which is {one_line(flight['dir'], 200)}: change to "
                          "that directory and use it as the working directory of the issue")
        return refuse(f"no rest run has #{n} in flight there ({one_line(d, 200)})")
    root_dir, m = place
    if m != n:
        return refuse(f"{one_line(d, 200)} is not the directory of #{n}")
    st = load_state(root_dir, repo) if os.path.isdir(root_dir) else None
    flight = in_flight(st) if st else None
    if st is not None and not reststate.owns(st, a["--token"]):   # before anything else of the run is looked at
        raise displaced("stop working on the issue here")
    if not flight or flight["issue"] != n or not flight.get("made") or flight["dir"] != d:
        return refuse(f"no rest run has #{n} in flight there ({one_line(d, 200)})")
    if not os.path.lexists(d):
        return refuse(f"the directory of #{n} is not there ({one_line(d, 200)}): it was moved or removed — do not run the "
                      "pipeline of the issue")
    link = link_on_the_way(root_dir, d)
    if link:
        return refuse(f"a symbolic link is on the way to the directory of #{n}: {one_line(link, 200)}")
    if not own_top(d):
        return refuse(f"the directory of #{n} is not a repository of its own")
    if not reststate.is_handout(flight, d):   # the one judgment of "this folder is that hand-out" (the close stage's too)
        unbound = reststate.bound(flight, d) or "it is not the folder the run recorded"
        return refuse(f"the directory of #{n} is not bound to #{n}: {unbound} — do not run the pipeline of the issue there")
    try:
        here_now = os.path.realpath(os.getcwd())
    except OSError:
        here_now = ""
    if here_now != d:   # what writes by the shell's directory writes there
        return refuse(f"the current directory is {one_line(here_now or 'unknown', 200)}, not the directory of #{n}: the shell "
                      "does not keep its directory between commands, or it was changed — do not run the pipeline of the issue")
    return emit({"here": n, "root": root_dir})


def cmd_recheck(argv):
    """The issue in flight, read again: does its body show an open clarity question now (#666). The class of an issue is
    decided before it is handed out; a question its diagnosis wrote into it comes after that. And does its Diagnosis say
    that its premise still holds (#673)."""
    a = common(argv, {"--cwd", "--repo", "--issue", "--token"}, ["--cwd", "--repo", "--issue", "--token"])
    if a is None:
        return usage("recheck --cwd C --repo O/R --issue N --token K")
    repo, n = a["--repo"], int(a["--issue"])
    st = owned_state(a["--cwd"], repo, a["--token"], "do not go on with the issue")
    if st is None:
        return refuse(NO_RUN)
    flight = in_flight(st)
    if not flight or flight["issue"] != n:
        return refuse(f"#{n} is not the issue in flight")
    issue = issue_view(repo, n)   # a read that fails goes up: exit 3, and nothing is taken to be answered
    try:
        rows = intent.open_clarity_rows(issue)
    except Exception as exc:   # Stop, or anything else the rendering of this body set off (as in read_classes)
        return refuse(f"the body of #{n} cannot be read as GitHub renders it, so whether it has an open question is not "
                      f"known ({one_line(exc, 120)}) — it is not implemented")
    if rows:
        return refuse(f"#{n} has {len(rows)} open question(s) for a person, so it is not implemented: "
                      + " ‖ ".join(one_line(row, 600) for row in rows))
    said = intent.premise(issue_comments(repo, n), repo)   # #673: what the diagnosis says of the premise of the issue
    if said is None:   # not read as "it holds"
        return refuse(f"the Diagnosis of #{n} does not say whether the premise of the issue still holds (### Premise, "
                      "idd-diagnose Step 2.5) — it is not implemented; a person decides")
    if said[0] >= intent.PREMISE_STOPS:
        return refuse(f"the premise of #{n} may no longer hold ({said[0]} of 6: {one_line(said[1], 600)}) — it is not "
                      "implemented; a person decides whether it is still worth doing")
    return emit({"recheck": n, "questions": 0, "premise": said[0]})


def reason_given(a):
    """The reason of record or stop: the value of --reason, or all of standard input with --reason-stdin (text
    from outside does not have to pass through a shell argument). None when both forms are given."""
    if "--reason" in a and a.get("--reason-stdin"):
        return None
    if a.get("--reason-stdin"):   # bytes that are not UTF-8 become replacement characters, not a failure
        return sys.stdin.buffer.read().decode("utf-8", "replace")
    return a.get("--reason", "")


def cmd_record(argv):
    a = common(argv, {"--cwd", "--repo", "--issue", "--reason", "--token"}, ["--cwd", "--repo", "--issue", "--token"], {"--reason-stdin"})
    reason = None if a is None else reason_given(a)
    if reason is None:
        return usage("record --cwd C --repo O/R --issue N --token K [--reason TEXT | --reason-stdin]")
    cwd, repo, n = a["--cwd"], a["--repo"], int(a["--issue"])
    lock_run(cwd, False)
    st = owned_state(cwd, repo, a["--token"], "nothing is recorded")
    if st is None:
        return refuse(NO_RUN)
    test_sleep("AFTER_READ")
    x = in_flight(st)
    last = st["attempts"][-1] if st["attempts"] else None
    again = x is None and last and last["issue"] == n and last["outcome"] is not None and last.get("dir")
    if again:   # this issue was recorded last, and nothing was handed out since: what was recorded is printed again
        x = last
    elif x is None or x["issue"] != n:
        return refuse(f"#{n} is not the issue in flight" + (f" (#{x['issue']} is)" if x else " (none is)"))
    if not again:
        state = gh_json(["issue", "view", str(n), "--repo", repo, "--json", "state"], f"the state of #{n}").get("state")
        if state not in ("OPEN", "CLOSED"):
            raise Stop(f"could not read the state of #{n}")
        seen = root_now(cwd) if x.get("at") else None   # what a helper can see of this working tree, against the hand-out
        x["changed"] = [CHANGED[k] for k in reststate.AT_KEYS if seen and seen[k] != x["at"][k]]
        x["outcome"] = "closed" if state == "CLOSED" else "stopped"
        # a closed issue keeps the reason too: closed while its run reported a stop is not a finished run
        x["reason"] = one_line(reason, REASON_MAX) or ("" if state == "CLOSED" else "no reason given")
        x["recorded_at"] = iso(now())
        x["left"] = "left" if x.get("dir") and x.get("made") else "none"   # rest mode removes no directory
        save_state(cwd, st)
    return emit({"issue": n, "outcome": x["outcome"], "reason": x["reason"],
                 **({"dir": x["dir"]} if x.get("left") == "left" else {})})


def cmd_stop(argv):
    a = common(argv, {"--cwd", "--repo", "--reason", "--token"}, ["--cwd", "--token"], {"--reason-stdin"})
    reason = None if a is None or ("--reason" not in a and not a.get("--reason-stdin")) else reason_given(a)
    if reason is None:
        return usage("stop --cwd C [--repo O/R] --token K --reason TEXT | --reason-stdin")
    lock_run(a["--cwd"], False)
    st = owned_state(a["--cwd"], a.get("--repo"), a["--token"], "the run is not stopped")
    if st is None:
        return refuse("no rest run in this working tree")
    if not st["stop"]:   # the first reason stands
        reason = one_line(reason)
        if reason.startswith(HELPER_PREFIX):   # a line copied from this helper: without the prefix its end fits the limit
            reason = reason[len(HELPER_PREFIX):]
        st["stop"] = {"reason": one_line(reason, REASON_MAX) or "no reason given", "at": iso(now())}
        save_state(a["--cwd"], st)
    return emit({"stopped": one_line(st["stop"]["reason"], REASON_MAX)})


def ahead_of_origin(d, default):
    """How many commits the default branch of the clone at `d` has that origin's, as this clone last saw it, does not;
    None when git cannot count them. Nothing is fetched."""
    if not own_top(d):
        return None
    rc, n, _ = in_dir(d, ["rev-list", "--count", f"refs/remotes/origin/{default}..refs/heads/{default}"])
    return int(n) if rc == 0 and n.strip().isdigit() else None


def where_it_stood(flight, default):
    """What next adds for an issue in flight on the direct-commit path, which has no branch of its own to tell by (#583):
    `ahead` (ahead_of_origin), and `resume`, where the skill goes on (closed list):
      close-stage   the result there says that a push was made or started: close-stage.py run again settles it
      start         no commit that origin lacks and no run of the issue recorded there: from Step 0.4
      phase         anything else, a count or a file that cannot be read included: the interrupted phase, on those commits"""
    ahead = ahead_of_origin(flight["dir"], default)
    state = os.path.join(flight["dir"], ".claude", ".idd", "state")
    kind, result = reststate.read(os.path.join(state, f"idd-all-result-{flight['issue']}.json"))
    if kind == "ok" and isinstance(result, dict) and (result.get("status") == "pushed" or result.get("push_attempted") is True):
        return {"ahead": ahead, "resume": "close-stage"}
    recorded = reststate.read(os.path.join(state, f"idd-all-run-{flight['issue']}.json"))[0] != "none"
    return {"ahead": ahead, "resume": "start" if ahead == 0 and not recorded and kind == "none" else "phase"}


def not_pushed(st, x):
    """The line about the commits of an attempt of a run on the direct-commit path that are only in its directory (#583),
    as a list: they have no branch and no pull request that would show them. Every local branch counts, and the commit
    checked out. Empty for a run on the PR path and for a directory that is not the clone the run made."""
    d = x.get("dir")
    if st["path"] != "direct-commit" or not x.get("made") or not d or not os.path.lexists(d) or not reststate.is_handout(x, d):
        return []
    rc, out, _ = in_dir(d, ["rev-list", "--abbrev-commit", "HEAD", "--branches", "--not", "--remotes"])
    if rc != 0:
        return ["    commits there that were not pushed: could not be read"]
    found, begun = out.split(), reststate.open_push(d, x["issue"])
    if begun:   # neither pushed nor not pushed: said as what it is, with how it is settled
        return [f"    a push of {begun[:7]} from there was started, and it is not known whether it landed; its record is kept there: "
                "ask for the close stage of this issue to be run again in that directory, which reads origin and closes the "
                "issue only when the commit is there"]
    return [f"    commits there that were not pushed: {len(found)} — {listed(found)}"] if found else []


def about(st, x):
    """The lines under the entry of an attempt: every path of the closed list the report names (paths_of), each as it
    is on a line of its own, the commits that are only there (not_pushed), and the working tree the run was started in when it changed while the issue ran."""
    lines = [f"    {label}: {p}" for label, p in paths_of(x)] + not_pushed(st, x)
    if x.get("changed"):
        lines.append(f"    while it ran, this working tree changed ({', '.join(x['changed'])}); rest mode does not write "
                     "there: when that was neither you nor another session, look at it")
    return lines


def cmd_report(argv):
    a = common(argv, {"--cwd", "--repo", "--token"}, ["--cwd", "--repo", "--token"])
    if a is None:
        return usage("report --cwd C --repo O/R --token K")
    cwd, repo = a["--cwd"], a["--repo"]
    lock_run(cwd, False)
    st = owned_state(cwd, repo, a["--token"], "no report is printed and the run goes on")
    if st is None:
        return refuse("no rest run in this working tree")
    try:
        lst, unread = listing(repo), ""
    except Exception as exc:   # whatever went wrong, the attempts below are what this run did
        lst, unread = None, str(exc) if isinstance(exc, Stop) else f"{type(exc).__name__}: {exc}"
    pulls = [x for x in st["attempts"] if x.get("pr")]   # taken over for their pull request (#940): a part of their own
    issues = [x for x in st["attempts"] if not x.get("pr")]
    closed = [x for x in issues if x["outcome"] == "closed"]
    stopped = [x for x in issues if x["outcome"] == "stopped"]
    flight = [x for x in issues if x["outcome"] is None]
    out = [f"rest run report — {repo}",
           f"started {one_line(st['started_at'], 40)}, "
           + (f"{len(pulls)} open pull request(s) taken over, " if st.get("prs") else "") + f"{len(issues)} issue(s) attempted"]
    # An issue this run handed out is named once, here, with the questions it now waits on.
    asked = lst["questions"] if lst else {}
    rows_of = lambda n: [f"    - {q}" for q in asked.get(str(n), [])]
    open_now = {n for numbers in lst["classes"].values() for n in numbers} if lst else set()
    if st.get("prs"):
        out.append(f"pull requests taken over ({len(pulls)}):" + ("" if pulls else " -"))
        for x in pulls:
            out.append(f"  PR #{x['pr']}, for #{x['issue']} — " + (
                "handed out, no outcome recorded" if x["outcome"] is None else
                f"stopped: {one_line(x['reason'], REASON_MAX)}" if x["outcome"] == "stopped" else
                "the issue is closed" + (f"; its run reported: {one_line(x['reason'], REASON_MAX)}" if x["reason"] else "")))
            if x["outcome"] == "closed" and x["issue"] in open_now:
                out.append("    open again")
            out += about(st, x) + rows_of(x["issue"])
        if st["prs"]["done"] or st["prs"]["left"]:
            out.append(f"pull requests left for a person ({len(st['prs']['left'])}):" + ("" if st["prs"]["left"] else " -"))
            out += [f"  PR #{p['number']} — {left_because(Whole(p['reason']))}" for p in st["prs"]["left"]]
        if not st["prs"]["done"]:
            out.append("the run ended before it had looked at every open pull request; no other issue was begun")
    out.append(f"closed ({len(closed)}):" + ("" if closed else " -"))
    for x in closed:   # each entry on a line of its own, the issue named once; the lines below belong to it
        out.append(f"  #{x['issue']}" + (f" — its run reported: {one_line(x['reason'], REASON_MAX)}" if x["reason"] else ""))
        if x["issue"] in open_now:   # recorded as closed by this run, and someone reopened it since
            out.append("    open again")
            out += rows_of(x["issue"])
        out += about(st, x)
    out.append(f"stopped ({len(stopped)}):" + ("" if stopped else " -"))
    for x in stopped:
        out.append(f"  #{x['issue']} — {one_line(x['reason'], REASON_MAX)}")
        out += about(st, x)
        out += rows_of(x["issue"])
    if any(paths_of(x) for x in st["attempts"]):
        out.append("  rest mode removes no directory. A directory may hold work that exists nowhere else: commits that were not "
                   "pushed, changes that were not committed, a stash, a tag, records of the plugin. Look at a directory and "
                   "delete it; a later rest run does not take up an issue whose directory is still there. To see what each "
                   "directory holds before you decide, ask for the list of the rest directories")
    if any(x["reason"].startswith(EXISTING_WORK) for x in st["attempts"] if x["outcome"]):
        out.append("  an issue stopped with existing work is left for a person: its reason names the pull request, the branch or the directory to look at")
    if flight:
        out.append(f"handed out, no outcome recorded ({len(flight)}):")
        for x in flight:
            out.append(f"  #{x['issue']}")
            out += about(st, x)
            out += rows_of(x["issue"])
    if lst is None:
        out.append(f"the open issues could not be read, so the issues that were not run are not listed: {one_line(unread, REASON_MAX)}")
    else:
        attempted = {x["issue"] for x in st["attempts"]}   # these are listed above, with what happened to them
        waiting = [n for n in lst["classes"]["needs-person"] if n not in attempted]
        out.append(f"{LABELS['needs-person']} ({len(waiting)}):" + ("" if waiting else " -"))
        for n in waiting:
            out.append(f"  #{n}")
            out += rows_of(n)
        for name in NOT_RUN:
            rest = [n for n in lst["classes"][name] if n not in attempted]
            out.append(f"not run — {LABELS[name]}{REPORT_NOTES.get(name, '')} ({len(rest)}): {nums(rest)}")
        left = [n for n in lst["order"] if n not in attempted]
        if left:
            out.append(f"still to run ({len(left)}): {nums(left)}")
    if st["stop"]:
        out.append(f"run stopped: {one_line(st['stop']['reason'], REASON_MAX)}")
    # the state goes only once the report is out: a report that was not written is not a run that ended
    write_out("\n".join(out), "the report", "the run state is kept")
    try:
        os.unlink(state_path(cwd))
    except OSError as exc:
        raise Stop(f"the report is printed, but the run state could not be deleted: {exc.strerror or exc}")
    return 0


# ── the directories, listed for a person (#597) ────────────────────────────

TMP_RE = re.compile(r"^\.rest-(0|[1-9][0-9]*)-[0-9a-f]+$")   # the temporary folder make_dir clones into
# What dirs looks at in a clone, and what it does not (two closed lists; the spec has the same two). It reads; it
# draws no conclusion from what it read.
DIRS_NOT_READ = ("commits and stashes that no ref names any more (the reflog, objects nothing points to)",
                 "the files of the git directory other than its refs (its configuration, its hooks, a change Spectra parked there)",
                 "the repository of a submodule, beyond what git status says of the submodule",
                 "whether origin still has a branch (a remote-tracking ref is as old as the last fetch of the directory)",
                 "hard links to files elsewhere")
PRS_JQ = ('[.[] | select((.head.ref // "") | startswith("idd/")) | {number, state, merged_at, ref: .head.ref, '
          'repo: (.head.repo.full_name // "")}]')
TAGS_JQ = "[.[] | {ref, sha: .object.sha}]"


def attempt_read(read):
    """(value, '') of a read of GitHub, or (None, the reason on one line) when it cannot be made."""
    try:
        return read(), ""
    except Stop as exc:
        return None, one_line(exc, 200)


def github_prs(repo):
    """{issue number: [(PR number, branch, 'open' | 'merged' | 'closed without a merge')]} for the pull requests of
    `repo` whose branch, in `repo` itself, is an issue's own (BRANCH_OF)."""
    found = {}
    for pr in gh_paginated(f"repos/{repo}/pulls?state=all&per_page=100", PRS_JQ, "the pull requests"):
        m = re.match(r"^idd/(0|[1-9][0-9]*)(?:-.*)?$", str(pr.get("ref") or ""))
        if not m or not isinstance(pr.get("number"), int) or str(pr.get("repo") or "").lower() != repo.lower():
            continue
        state = "merged" if pr.get("merged_at") else "open" if pr.get("state") == "open" else "closed without a merge"
        found.setdefault(int(m.group(1)), []).append((pr["number"], pr["ref"], state))
    return {n: sorted(prs) for n, prs in found.items()}


def github_tags(repo):
    """{refs/tags/<name>: the object GitHub has it at} for every tag of `repo`."""
    got = gh_paginated(f"repos/{repo}/git/matching-refs/tags/", TAGS_JQ, "the tags")
    if not all(isinstance(t, dict) and isinstance(t.get("ref"), str) and isinstance(t.get("sha"), str) for t in got):
        raise Stop("could not read the tags: an entry of the answer lacks its name or its object")
    return {t["ref"]: t["sha"] for t in got}


def github_issue(repo, n):
    """What GitHub says #n of `repo` is: 'open', 'closed', the same for a pull request, or that there is none."""
    try:
        got = issue_view(repo, n)
    except Stop as exc:
        if "HTTP 404" in str(exc):
            return f"GitHub has no issue #{n} in {repo}"
        raise
    state = got.get("state") if isinstance(got, dict) else None
    if state not in ("open", "closed"):
        raise Stop(f"could not read issue #{n}: the answer has no state")
    return f"#{n} is a pull request, {state}" if "pull_request" in got else f"issue #{n} is {state}"


def said(d, args, what):
    """(git's output in the clone `d`, '') or (None, a line that says `what` could not be read and why)."""
    rc, out, err = in_dir(d, args)
    if rc != 0:
        return None, f"{what}: could not be read ({one_line(err, 160) or 'git exited ' + str(rc)})"
    return out, ""


def counted(what, names):
    return f"{what}: {len(names)}" + (f" — {listed(names)}" if names else "")


def config_bytes(path):
    """The bytes of the configuration at `path`, or None when it is no plain file that can be read."""
    try:
        with os.fdopen(os.open(path, os.O_RDONLY | configcopy.NOFOLLOW | getattr(os, "O_NONBLOCK", 0)), "rb") as fh:
            return fh.read(configcopy.MAX_BYTES + 1)
    except OSError:
        return None


def clone_lines(d, tags, tags_unread, config=None):
    """What the clone at `d` holds, one line per kind of the closed list (eight kinds), each read with git's own
    reading commands: nothing is fetched, written or refreshed there. A kind git cannot read says so."""
    lines = []
    head = line_of(in_dir(d, ["rev-parse", "-q", "--verify", "HEAD"])[1])
    rc, out, _ = in_dir(d, ["symbolic-ref", "--quiet", "--short", "HEAD"])
    branch = line_of(out) if rc == 0 else ""
    lines.append("checked out: " + (f"branch {one_line(branch, 120)}" if branch else "no branch")
                 + (f", at commit {head[:12]}" if head else ", no commit"))
    # 1 and 2: what git status lists, and what it lists as ignored
    out, bad = said(d, STATUS + ["--ignored=matching"], "files changed or untracked, and files git ignores")
    if bad:
        lines.append(bad)
    else:
        entries = entries_of(out)
        lines.append(counted("files changed or untracked", [p for xy, p in entries if xy != "!!"]))
        lines.append(counted("files and folders git ignores", [p for xy, p in entries if xy == "!!" and not (
            # the configuration next took along is no work of the issue, while it is still what the main folder has (#856)
            p == configcopy.configsource.CONFIG_REL and config is not None and config_bytes(os.path.join(d, p)) == config)]))
    # 3: the files git was told not to compare (a change in one is not in the line above)
    out, bad = said(d, ["ls-files", "-v", "-z"], "tracked files git is told not to compare (assume-unchanged, skip-worktree)")
    if bad:
        lines.append(bad)
    else:
        lines.append(counted("tracked files git is told not to compare (assume-unchanged, skip-worktree), whose changes do not show above",
                             [e[2:] for e in out.split("\0") if len(e) > 2 and e[1] == " " and (e[0].islower() or e[0] == "S")]))
    # 4 to 7: every ref, by its kind
    out, bad = said(d, ["for-each-ref", "--format=%(objectname) %(refname)"], "branches, tags and other refs")
    if bad:
        lines.append(bad)
    else:
        refs = [tuple(l.split(" ", 1)) for l in out.splitlines() if " " in l]
        ahead, unread = [], []
        tips = [(name[len("refs/heads/"):], name) for _, name in refs if name.startswith("refs/heads/")]
        if head and not branch:
            tips.append(("the commit checked out (no branch)", "HEAD"))
        for label, ref in tips:
            rc, n, _ = in_dir(d, ["rev-list", "--count", ref, "--not", "--remotes"])
            if rc != 0 or not n.strip().isdigit():
                unread.append(label)
            elif int(n) > 0:
                ahead.append(f"{label} ({int(n)})")
        lines.append(counted("local branches with commits that no remote-tracking ref of the directory holds", ahead)
                     + (f"; could not be counted for: {listed(unread)}" if unread else ""))
        stash, bad = said(d, ["stash", "list", "--format=%gd"], "stash entries")   # stash@{0}, stash@{1}, …
        lines.append(bad or counted("stash entries", [l for l in stash.splitlines() if l]))
        local_tags = [(oid, name) for oid, name in refs if name.startswith("refs/tags/")]
        if tags is None:
            lines.append(f"tags: {len(local_tags)} here, not compared with GitHub ({tags_unread})")
        else:
            lines.append(counted(f"tags GitHub does not have, or has at another object (of {len(local_tags)} here)",
                                 [name[len("refs/tags/"):] for oid, name in local_tags if tags.get(name) != oid]))
        lines.append(counted("other refs (git notes and the like)",
                             [name for _, name in refs if not name.startswith(("refs/heads/", "refs/remotes/", "refs/tags/"))
                              and name != "refs/stash"]))
    # 8: working trees elsewhere that use this git directory
    out, bad = said(d, ["worktree", "list", "--porcelain"], "linked working trees")
    if bad:
        lines.append(bad)
    else:
        trees = [l[len("worktree "):] for l in out.splitlines() if l.startswith("worktree ")]
        lines.append(counted("linked working trees elsewhere that use its git directory",
                             [t for t in trees if os.path.realpath(t) != os.path.realpath(d)]))
    return lines


def not_a_clone(path):
    """What is at `path` when it is not a clone this helper reads, in words."""
    if os.path.islink(path):
        try:
            return f"a symbolic link (to {os.readlink(path)}); it is not followed"
        except OSError:
            return "a symbolic link; it is not followed"
    if not os.path.isdir(path):
        return "not a folder"
    try:
        return f"a folder without a git directory of its own that git can use ({len(os.listdir(path))} entries at its top)"
    except OSError as exc:
        return f"a folder that cannot be listed ({exc.strerror or exc})"


def cmd_dirs(argv):
    """List what is at the places of the directories of issues, for a person who decides what to delete (#597).
    No token, no run state, no lock: report has ended the run by the time a person asks. Nothing is written."""
    a = common(argv, {"--cwd", "--repo"}, ["--cwd", "--repo"])
    if a is None:
        return usage("dirs --cwd C --repo O/R")
    repo = a["--repo"]
    top = line_of(git(a["--cwd"], ["rev-parse", "--show-toplevel"], "could not read the top of the repository at --cwd",
                      "give a directory of the repository as --cwd"))
    base = os.path.join(top, ".claude", "worktrees")
    link = link_on_the_way(top, base)
    if link:
        raise Stop(f"{one_line(link, 200)} is a symbolic link: the directories are not read through it")
    try:   # only a place where nothing is counts as none: a file there, or a folder that cannot be read, is not listed
        names = sorted(os.listdir(base))
    except FileNotFoundError:
        names = []
    except OSError as exc:
        raise Stop(f"could not list {WORKTREES}/: {exc.strerror or exc}")
    found = sorted((int(m.group(1)), kind, name) for name in names
                   for kind, m in (("dir", DIR_RE.match(name)), ("tmp", TMP_RE.match(name))) if m)
    out = [f"rest directories — {repo}", f"below {base}: {len(found)}"]
    if len(names) > len(found):
        out.append(f"entries there that are not named as rest mode names a directory, and are not listed: {len(names) - len(found)}")
    if not found:
        print("\n".join(out))
        return 0
    out.append("What GitHub says is read now. What a directory holds is read from the directory as it is: nothing is "
               "fetched there, so its remote-tracking refs are as old as its last fetch.")
    main, _ = attempt_read(lambda: main_of(top)[0])
    config = config_bytes(os.path.join(main, *configcopy.configsource.CONFIG_PARTS)) if main else None
    prs, prs_unread = attempt_read(lambda: github_prs(repo))
    tags, tags_unread = attempt_read(lambda: github_tags(repo))
    for n, kind, name in found:
        path = os.path.join(base, name)
        out.append(path)
        if kind == "tmp":
            out.append(f"  a temporary folder that a next made for the clone of #{n} and that was ended before it moved "
                       "the clone to its place: the clone in it may be incomplete")
        if not own_top(path):
            out.append(f"  not a clone: {not_a_clone(path)}")
            continue
        got = [l for args in reststate.ORIGIN_ARGS for l in in_dir(path, list(args))[1].split("\n") if l]
        bad = origin_mismatch(got, repo) if got else ("origin", "has no URL")
        if bad:
            out.append(f"  its origin is not {repo} ({one_line(bad[0], 200)} {bad[1]}): what GitHub says of #{n} in {repo} is not about this clone and is not shown")
        else:
            state, unread = attempt_read(lambda: github_issue(repo, n))
            out.append("  " + (state or f"issue #{n}: could not be read ({unread})"))
            if prs is None:
                out.append(f"  pull requests from its branch: could not be read ({prs_unread})")
            else:
                mine = prs.get(n, [])
                out.append(f"  pull requests of {repo} from a branch idd/{n} or idd/{n}-…: {len(mine)}"
                           + (" — " + ", ".join(f"#{num} ({one_line(ref, 80)}) {became}" for num, ref, became in mine) if mine else ""))
        out += ["  " + l for l in clone_lines(path, None if bad else tags, "its origin is not this repository" if bad else tags_unread, config)]
    out.append("Not looked at in any directory: " + "; ".join(DIRS_NOT_READ) + ".")
    out.append("Nothing was changed. This list does not say whether a directory can be deleted: a person decides that, for each directory.")
    print("\n".join(out))
    return 0


COMMANDS = {"args": cmd_args, "list": cmd_list, "start": cmd_start, "next": cmd_next, "where": cmd_where, "here": cmd_here,
            "recheck": cmd_recheck, "record": cmd_record, "stop": cmd_stop, "report": cmd_report, "dirs": cmd_dirs}
# The commands that do not take the token of a run (closed list): every other command is given it and refuses another.
# dirs reads no run state and changes nothing: a person asks for it after report has ended the run (#597).
NO_TOKEN = ("args", "list", "start", "dirs")


def main(argv):
    if not argv or argv[0] not in COMMANDS:
        return usage("unknown or missing subcommand")
    try:
        if cloudsession.is_cloud() and argv[0] != "args":   # #416: one reason, not GitHub's 403 halfway through a run
            raise Stop(cloudsession.NO_REST)
        return COMMANDS[argv[0]](argv[1:])
    except Busy as exc:
        print("rest-queue: " + one_line(exc, 400), file=sys.stderr)
        return 4
    except Stop as exc:
        print("rest-queue: " + one_line(exc, 400), file=sys.stderr)   # one reason line, whatever gh printed
        return 3
    except Exception as exc:   # not a wrong call (1, 2): one reason line and 3, never a traceback
        print("rest-queue: unexpected failure — " + one_line(f"{type(exc).__name__}: {exc}", 400), file=sys.stderr)
        return 3


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
