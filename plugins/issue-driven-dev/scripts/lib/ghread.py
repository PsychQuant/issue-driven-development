"""ghread.py — read GitHub and git for the close stage, failing closed (#392).

Split out of close-stage.py (r5: the helper passed 800 lines). Everything here
raises Stop on anything it cannot read; nothing here decides a merge.

Test seams (honoured only when IDD_CLOSE_STAGE_TEST=1): IDD_GH / IDD_GIT name
the gh and git executables; IDD_CI_GATE names the local CI gate; IDD_SLEEP=0
makes the wait loops not sleep.
"""

import calendar
import json
import os
import re
import stat
import subprocess
import time

import cloudsession
import diagnosis
import rendered

TEST = os.environ.get("IDD_CLOSE_STAGE_TEST") == "1"
GH = os.environ.get("IDD_GH", "gh") if TEST else "gh"
GIT = os.environ.get("IDD_GIT", "git") if TEST else "git"
SLEEP = 0 if (TEST and os.environ.get("IDD_SLEEP") == "0") else 1
SCRIPTS_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# The local CI gate (#465, capability local-ci-gate): the command, without its arguments.
CI_GATE = [os.environ["IDD_CI_GATE"]] if (TEST and os.environ.get("IDD_CI_GATE")) else ["bash", os.path.join(SCRIPTS_DIR, "idd-ci-gate.sh")]
CI_GATE_RESULTS = {0: "pass", 1: "fail", 2: "timeout", 3: "not-configured", 4: "error", 10: "remote"}
WRITE_ROLES = {"admin", "maintain", "write"}
TRUSTED = {"OWNER", "MEMBER", "COLLABORATOR"}
FULL_JSON = "application/vnd.github.full+json"


class Stop(Exception):
    """A guardrail did not pass; the message is the reason, reported verbatim."""


class Unread(Stop):
    """What a guardrail judges could not be read. The close stage stops on it as on any Stop; rest mode tells the two apart
    before it hands an open pull request out (#940): a judgement is that one's reason, a failed read ends the command."""


def no_userinfo(url):
    """The URL without its user and password part: the messages below are printed and written to the result file.
    Everything up to the last @ before the path goes: a password can hold an @ itself. An SCP-like address
    (user@host:path) loses its user part as well."""
    if "://" in url:
        return re.sub(r"//[^/]*@", "//", url)
    return re.sub(r"^[^/]*@(?=[^/@]*:)", "", url)


def origin_mismatch(urls, repo):
    """None when every URL names github.com/<repo> (letter case aside, with or without .git); otherwise (the URL
    without its user part, what is wrong with it). The one check of origin, for the close stage before it pushes or
    merges (every fetch and push URL: git pushes to each push URL, r4 #33) and for rest-queue.py start before it
    begins a run (#478). Under the test suite an absolute local path stands for a URL of github.com, its last two
    names for <owner>/<name>."""
    for url in [u.strip() for u in urls if u.strip()]:
        if TEST and url.startswith("/"):
            host, path = "github.com", url
        else:
            # userinfo may be empty (`https://@github.com/...`, r4 #19)
            m = re.match(r"^(?:https?://(?:[^@/]*@)?|ssh://(?:[^@/]*@)?|git@)([^/:]+)[:/](.+)$", url)
            if not m:
                return no_userinfo(url), "is not a GitHub URL"
            host, path = m.group(1).lower(), m.group(2)
        m2 = re.search(r"([^/:]+/[^/]+?)(?:\.git)?/?$", path)
        if host != "github.com" or not m2 or m2.group(1).lower() != repo.lower():
            return no_userinfo(url), f"is not github.com/{repo}"
    return None


def now():
    return time.time()


def iso(ts):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(ts))


def parse_iso(text):
    return calendar.timegm(time.strptime(text, "%Y-%m-%dT%H:%M:%SZ"))


def ts(value):
    try:
        return parse_iso(value or "")
    except ValueError:
        return 0


def in_window(value, since):
    """True when a time GitHub gave is at or after `since`, and when it does not read: an event whose time is unknown
    counts as one of the run's time, never as an old one (#481 r7 #28)."""
    at = ts(value)
    return at == 0 or at >= since


# Variables of the caller's environment that no child process of the helpers gets (#667): `git config` takes
# GIT_CONFIG for the file it reads and writes, so with it set a write meant for one repository (`git -C <repo>
# config …`, `git --git-dir <repo> config …`) goes to that file instead, and a read reads only that file.
CHILD_ENV_DROPPED = ("GIT_CONFIG",)

# Variables that make git use another repository than the directory it is given (#675). run_cmd gives them to no child
# process: `git -C <clone> …` would otherwise read and write the repository GIT_DIR names. They are not in
# CHILD_ENV_DROPPED, because rest-queue.py sets GIT_DIR itself for one of its calls.
GIT_PLACE_VARS = ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY",
                  "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE", "GIT_PREFIX")


def child_env(base=None):
    """The environment for a process the helpers start: `base` (the process's own environment when None) without
    the variables of CHILD_ENV_DROPPED. A new dict; `base` is not changed."""
    return {k: v for k, v in (os.environ if base is None else base).items() if k not in CHILD_ENV_DROPPED}


def run_cmd(cmd, cwd=None, stdin=None):
    """Run one command: (exit code, stdout, stderr); Stop when it cannot be started. `stdin` is an open file, or None
    to leave the process's own. In a cloud session a gh call that needs GraphQL is refused here, with the reason,
    before it is sent (#416): GitHub answers it with a bare 403."""
    if cmd[0] == GH and cloudsession.is_cloud() and cloudsession.needs_graphql(cmd[1:]):
        raise Stop(f"gh {' '.join(cmd[1:3])}: {cloudsession.GRAPHQL}")
    try:
        proc = subprocess.run(cmd, cwd=cwd, stdin=stdin, capture_output=True, text=True, encoding="utf-8",
                              errors="replace",
                              env={k: v for k, v in child_env().items() if k not in GIT_PLACE_VARS})
    except OSError as exc:
        raise Stop(f"could not run {cmd[0]}: {exc.strerror or exc}")
    return proc.returncode, proc.stdout, proc.stderr


def why_unread(exc):
    """What GitHub, or this file, said when a read failed, in one short line: the part of an Unread or Stop after what was
    read (`gh: Not Found (HTTP 404)`)."""
    text = str(exc)
    return " ".join((text.split(": ", 1)[1] if text.startswith("could not read ") and ": " in text else text).split())[:300]


def refused(why):
    """Whether a reason of why_unread is GitHub refusing this account (403, or 404 for what it may not see): asking again
    does not help until the token may read it. A 403 for a rate limit is none."""
    return bool(re.search(r"\(HTTP 40[34]\)", why)) and "rate limit" not in why.lower()


def gh_json(args, what):
    rc, out, err = run_cmd([GH] + args)
    if rc != 0:
        raise Unread(f"could not read {what}: {err.strip()[:300] or 'gh exited ' + str(rc)}")
    try:
        return json.loads(out)
    except ValueError:
        raise Unread(f"could not read {what}: gh did not return JSON")


def gh_paginated(path, jq, what, accept=None):
    cmd = [GH, "api", path] + (["-H", f"Accept: {accept}"] if accept else []) + ["--paginate", "--jq", jq]
    rc, out, err = run_cmd(cmd)
    if rc != 0:
        raise Unread(f"could not read {what}: {err.strip()[:300] or 'gh exited ' + str(rc)}")
    items, dec, i = [], json.JSONDecoder(), 0
    out = out.strip()
    try:
        while i < len(out):
            page, j = dec.raw_decode(out, i)
            if not isinstance(page, list):
                raise ValueError
            items.extend(page)
            i = j
            while i < len(out) and out[i].isspace():
                i += 1
    except ValueError:
        raise Unread(f"could not read {what}: gh did not return a JSON list")
    return items


def git(cwd, *args):
    rc, out, err = run_cmd([GIT, "-C", cwd] + list(args))
    if rc != 0:
        raise Stop(f"git {args[0]} failed: {err.strip()[:300]}")
    return out.strip()


def session_login():
    rc, out, err = run_cmd([GH, "api", "user", "--jq", ".login"])
    login = out.strip()
    if rc != 0 or not login:
        raise Unread("could not read the account running this session (gh api user)")
    return login


_WRITE_CACHE = {}


def can_write(repo, login):
    if login not in _WRITE_CACHE:
        data = gh_json(["api", f"repos/{repo}/collaborators/{login}/permission"], f"the permission of {login}")
        _WRITE_CACHE[login] = (data.get("permission") in ("admin", "write")) or (data.get("role_name") in WRITE_ROLES)
    return _WRITE_CACHE[login]


def issue_comments(repo, n):
    """The issue's comments, each with GitHub's own rendering (`body_html`). In a cloud session each also says whether
    it is hidden, as REST has it (#416; comment_hidden reads it)."""
    hidden = ', hidden: (if has("minimized") then .minimized != null else "unknown" end)' if cloudsession.is_cloud() else ""
    return gh_paginated(f"repos/{repo}/issues/{n}/comments",
                        "[.[] | {id, node_id, html_url, login: .user.login, type: .user.type, assoc: .author_association, "
                        f"created_at, updated_at, body, body_html{hidden}}}]",
                        f"the comments of #{n}", accept="application/vnd.github.full+json")


def comment_hidden(comment):
    """Whether a comment of issue_comments is hidden on GitHub. Locally GraphQL says it (isMinimized). A cloud session
    has no GraphQL: there the comment itself carries what REST said (`minimized`: null, or why it was hidden), and an
    answer without that field stops."""
    if cloudsession.is_cloud():
        if not isinstance(comment.get("hidden"), bool):
            raise Stop("could not tell whether the verify report is hidden (GitHub's REST answer has no `minimized` field)")
        return comment["hidden"]
    q = "query($id:ID!){node(id:$id){... on IssueComment{isMinimized}}}"
    node = (gh_json(["api", "graphql", "-f", f"query={q}", "-f", f"id={comment['node_id']}"],
                    "whether the verify report is hidden").get("data") or {}).get("node") or {}
    if not isinstance(node.get("isMinimized"), bool):   # no node, or no such field: not a "no" (#481 r7 #25)
        raise Stop("could not tell whether the verify report is hidden (GitHub gave no answer for it)")
    return node["isMinimized"]


def comment_editor(comment):
    """The login of the last account that edited a comment of issue_comments, or None when nobody did or GitHub names none."""
    q = "query($id:ID!){node(id:$id){... on IssueComment{editor{login}}}}"
    node = (gh_json(["api", "graphql", "-f", f"query={q}", "-f", f"id={comment.get('node_id') or ''}"],
                    "who edited a comment last").get("data") or {}).get("node") or {}
    return (node.get("editor") or {}).get("login")


def issue_view(repo, n):
    """The issue as REST returns it with GitHub's rendering: state, title, labels, body, body_html."""
    return gh_json(["api", f"repos/{repo}/issues/{n}", "-H", f"Accept: {FULL_JSON}"], f"issue #{n}")


def first_line(body):
    return (body or "").lstrip("\ufeff \t\r\n").split("\n", 1)[0]


_OPERATOR = []


def operator_login():
    """The account running this session, for the trust rule of a Diagnosis: asked once when it can be read; "" when it
    cannot, which leaves the comment untrusted (the rule of scripts/latest-diagnosis.py)."""
    if not _OPERATOR:
        try:
            _OPERATOR.append(session_login())
        except Stop:
            return ""
    return _OPERATOR[0]


def latest_diagnosis(comments):
    """The comment idd-all Phase 2 routed on (r5 #11). Which comment is a Diagnosis and whose counts is decided by
    lib/diagnosis.py, the one rule of every reader (#458, #444)."""
    return diagnosis.latest(comments, operator_login)[0]


def html_root(html, raw=""):
    """GitHub's rendering; text without a rendering stops rather than reads as empty (r6 #9)."""
    if not html and (raw or "").strip():
        raise Stop("GitHub returned no rendering for the issue or a comment — not merging")
    try:
        return rendered.parse(html or "")
    except ValueError:
        raise Stop("could not read GitHub's rendering of the issue or a comment — not merging")


def entry_count(conn, name, what):
    """How many entries the connection holds that the read could have returned.

    A timeline read names the event types it wants (`itemTypes`). GitHub's `totalCount` then still counts every
    entry of the timeline — commits and comments too — while the nodes are filtered; the entries that match the
    filter are counted by `filteredCount`. Comparing `totalCount` with the nodes read stopped every PR that had a
    commit (found by the end-to-end run of 2026-11-02; sandbox PR: totalCount 1, filteredCount 0, no nodes).
    An answer without the count stops: the read cannot tell whether it saw everything.

    What this rests on (#484): GitHub's schema says of `filteredCount` only "the count of items after applying `before`
    and `after` filters" (read by introspection, 2026-12-20); that it also leaves out the types not in `itemTypes` is
    seen in the two recorded answers the suite replays (tests/close-stage/fixtures/real-*.json), not documented. A
    recording cannot show that GitHub changed. Should the field come to count every entry, it is larger than the
    nodes read and the stage stops, as it did for `totalCount`: the failure is on the safe side.
    """
    key = "filteredCount" if name == "timelineItems" else "totalCount"
    count = conn.get(key)
    if name == "timelineItems" and (isinstance(count, bool) or not isinstance(count, int)):
        raise Unread(f"{what}: GitHub's answer has no filteredCount — cannot tell whether every event was read; not merging")
    return count or 0


def connection(obj, name, since, field, what):
    """Nodes of a GraphQL connection read once (at most 100; order differs per connection, r6 #20). When it holds more and the oldest node read is
    still after `since`, older events in the window were not read: stop rather than guess (r5 #2)."""
    conn = obj.get(name) or {}
    nodes = conn.get("nodes") or []
    if entry_count(conn, name, what) > len(nodes) and (not nodes or all(in_window(x.get(field), since) for x in nodes)):
        raise Stop(f"{what} has more entries than one read returns — not merging; a person reviews this one")
    return nodes


CI_STORED_SKEW = 300    # seconds a stored end time may lie ahead of this clock


def stored_ci_pass(state_dir, cwd, sha, since, run_id, *more):
    """#659: whether the gate itself left a pass for this commit and for the command it would run now, since this run
    began. The gate writes that file beside the run state when it ends (idd-ci-gate.sh store_result); no path is
    taken from the caller. All of these must hold (a closed list), and anything unreadable or in doubt is "no", after
    which the gate runs as before: the file is a regular file reached through no link — the directory is
    <cwd>/.claude/.idd/state and each of its three parts is a real directory of this user, as the writer requires;
    it names this commit; its result is pass; the run ids it carries (the runs whose state was there when the check
    started) include `run_id`, this run's — a check an earlier run started, ending after this run began, is not this
    run's; its end time is not before `since` and not in the future; and its command hash is the one the gate's
    `status` prints now (`more`: further arguments for it, `--mode local` when the gate would run with it, #888)."""
    path = os.path.join(state_dir, f"idd-ci-gate-{sha}.json")
    try:
        if not isinstance(run_id, str) or not run_id:
            return False
        current = os.path.realpath(cwd)
        for part in (".claude", ".idd", "state"):
            current = os.path.join(current, part)
            st = os.lstat(current)
            if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.getuid():
                return False
        if current != state_dir or os.path.islink(path) or not os.path.isfile(path):
            return False
        with open(path, encoding="utf-8") as fh:
            data = json.loads(fh.read(65536))
        if not isinstance(data, dict) or data.get("commit") != sha or data.get("result") != "pass":
            return False
        runs = data.get("run_ids")
        if not isinstance(runs, list) or run_id not in runs:
            return False
        digest = data.get("command_sha256")
        if not isinstance(digest, str) or not re.match(r"^[0-9a-f]{64}$", digest):
            return False
        ended = parse_iso(data.get("ended_utc"))
        if ended < since or ended > now() + CI_STORED_SKEW:
            return False
        rc, out, err = run_cmd(CI_GATE + ["status", "--cwd", cwd, *more])
    except (OSError, ValueError, TypeError, Stop):
        return False
    return rc == 0 and [l for l in out.splitlines() if l.startswith("COMMAND_SHA256=")] == [f"COMMAND_SHA256={digest}"]


def local_ci(cwd, sha, *more):
    """Run the local CI gate on `sha` and return (its exit code, a part for the reason of a stop) (capability local-ci-gate: 0 pass, 1 fail,
    2 timeout, 3 not-configured, 4 error, 10 remote). The gate decides; nothing here reads its output as a verdict.
    The second is "" or says which process group the gate could not stop (#884): whoever runs the check again must know
    that the last one may still be going.
    `more`: further arguments of the gate (`--mode local`, #888)."""
    rc, out, err = run_cmd(CI_GATE + ["run", "--commit", sha, "--cwd", cwd, *more])
    left = list(dict.fromkeys(re.findall(r"(?m)^idd-ci-gate: process group ([0-9]+) was not stopped", err)))
    return rc, "".join(f"; process group {pgid} was not stopped and may still be running" for pgid in left)


JOB_LINK_RE = re.compile(r"https://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/actions/runs/([0-9]+)/job/([0-9]+)")
# What GitHub writes on the check run of a job that it never started (#888, #900). A closed list: a run that a person or
# a concurrency group cancelled is not on it. Only what matches is passed on: plain words, no link, mention or markup.
NOT_STARTED_RE = re.compile(r"The job was not (?:acquired by Runner of type [A-Za-z0-9_-]+ even after multiple attempts"
                            r"|started because [A-Za-z0-9 ,'-]{1,200})")
JOB_CONCLUSION = {"fail": "failure", "cancel": "cancelled"}   # the bucket of `gh pr checks` and the job's own word


def never_started(repo, sha, check):
    """(what GitHub says, the ids of the workflow run and of the job) when the failed or cancelled `check` (an entry of
    `gh pr checks` with name, bucket, event and link) is a job of GitHub Actions that never started; None when it ran,
    and in every doubt (#888, #900). All of these must hold (a closed list): the check comes from a workflow run (a commit status has no
    event) and links to a job of this repository; that job is the check's (its name, this commit, the run of the link,
    completed, the conclusion the check shows); it has no step at all; and an annotation of its check run says that it was
    not started. How long it took is no evidence. Raises Stop when GitHub did not give the job or its annotations: that is
    neither of the two."""
    link = JOB_LINK_RE.fullmatch(str(check.get("link") or ""))
    if not link or not check.get("event") or link.group(1).lower() != repo.lower():
        return None
    run, job_id = link.group(2), link.group(3)
    job = gh_json(["api", f"repos/{repo}/actions/jobs/{job_id}"], f"the job {job_id}")
    if not isinstance(job, dict) or job.get("steps") != [] \
            or [job.get(k) for k in ("name", "head_sha", "status")] != [check.get("name"), sha, "completed"] \
            or [str(job.get(k)) for k in ("id", "run_id")] != [job_id, run] \
            or job.get("conclusion") != JOB_CONCLUSION.get(check.get("bucket")) \
            or not str(job.get("check_run_url")).endswith(f"/check-runs/{job_id}"):
        return None
    said = gh_paginated(f"repos/{repo}/check-runs/{job_id}/annotations?per_page=100", "map(.message)",
                        f"the annotations of the job {job_id}")
    for message in said:
        found = NOT_STARTED_RE.match(message) if isinstance(message, str) else None
        if found:
            return found.group(0).rstrip(" ,'-"), run, job_id
    return None


def never_started_once(repo, sha, check, known):
    """never_started, asked of GitHub once for each state of a check: `known` keeps the answers."""
    key = tuple(str(check.get(k)) for k in ("name", "bucket", "link"))
    if key not in known:
        known[key] = never_started(repo, sha, check)
    return known[key]


FOUND_NOTHING = ("success", "skipped", "neutral")   # how a check run ends that has nothing against the commit
RUNS_JQ = "[.total_count] + (.check_runs | map({id, name, head_sha, status, conclusion, started_at, link: .details_url, app: .app.id}))"


def ended_badly(run):
    """Whether a check run of earlier_failures ended in a way that has something against the commit."""
    return run.get("status") == "completed" and run.get("conclusion") not in FOUND_NOTHING


def job_link(repo, run):
    """The link of a check run that is a job of GitHub Actions in this repository (a match of JOB_LINK_RE), None for any other."""
    link = JOB_LINK_RE.fullmatch(str(run.get("link") or ""))
    return link if link and link.group(1).lower() == repo.lower() and link.group(3) == str(run["id"]) else None


def passed_later(run, runs):
    """Whether one of `runs` is a later success of the same app (#1031). For a check run that is no job of GitHub Actions: such
    a run has no attempt and no workflow run to compare. Without the app or a time there is no later one."""
    began, app = ts(run.get("started_at")), run.get("app")
    return began > 0 and type(app) is int and any(
        r.get("conclusion") == "success" and r.get("app") == app and ts(r.get("started_at")) > began for r in runs)


def job_attempt(repo, sha, run, known):
    """(the workflow run, its attempt) of a check run of earlier_failures that is a job of GitHub Actions, as the job says
    (`run_attempt`): a second attempt lists every job of the workflow run again, those that did not run again too. Raises
    Stop when it is no such job or the answer is not that job's."""
    link, key = job_link(repo, run), ("attempt", str(run["id"]))
    if key not in known:
        if not link:
            raise Stop(f"the check run {run['id']} links to no job of {repo}")
        job = gh_json(["api", f"repos/{repo}/actions/jobs/{run['id']}"], f"the job {run['id']}")
        if not isinstance(job, dict) or [str(job.get(k)) for k in ("id", "run_id")] != [str(run["id"]), link.group(2)] \
                or [job.get(k) for k in ("name", "head_sha")] != [run["name"], sha] or type(job.get("run_attempt")) is not int:
            raise Stop(f"could not read the attempt of the job {run['id']}")
        known[key] = (link.group(2), job["run_attempt"])
    return known[key]


def workflow_place(repo, sha, run_id, known):
    """((workflow, event, branch), number) of a workflow run: between two runs with the same first part, the one with the
    higher number is the newer. The name of a workflow is no evidence: two files can have the same. Raises Stop in doubt."""
    key = ("workflow run", run_id)
    if key not in known:
        run = gh_json(["api", f"repos/{repo}/actions/runs/{run_id}"], f"the workflow run {run_id}")
        if not isinstance(run, dict) or [str(run.get("id")), run.get("head_sha")] != [run_id, sha] \
                or any(type(run.get(k)) is not int for k in ("workflow_id", "run_number")) \
                or any(not run.get(k) or not isinstance(run[k], str) for k in ("event", "head_branch")):
            raise Stop(f"could not read which workflow the run {run_id} is of")
        known[key] = ((run["workflow_id"], run["event"], run["head_branch"]), run["run_number"])
    return known[key]


def not_cleared(repo, sha, runs, known):
    """The ids of those of `runs`, the check runs of one name, that ended in any way but FOUND_NOTHING and that no pass
    clears (#888). A name does not say which job it is: two jobs of a workflow, a matrix and two workflows can share one,
    and `gh pr checks` then lists one of them. So a pass clears another run only when it is shown to be of the same job run
    again. These count: every job of the name in the newest attempt of a workflow run passed, they are at least as many as
    in the attempt of the run to clear, and that newest attempt is a later one of the same workflow run, or is of a newer
    run of the same workflow, event and branch. A check run that is no job of GitHub Actions is cleared by passed_later, among
    such runs only (#1031): a job clears none of them, and none of them clears a job. An answer that says less clears nothing;
    Unread is raised when GitHub gave none."""
    others = [r for r in runs if not job_link(repo, r)]
    left = {r["id"] for r in others if ended_badly(r) and not passed_later(r, others)}
    runs = [r for r in runs if job_link(repo, r)]
    bad = [r for r in runs if ended_badly(r)]
    if not bad or not any(r.get("conclusion") == "success" for r in runs):   # without a pass there is nothing to ask GitHub
        return left | {r["id"] for r in bad}
    try:
        place = {r["id"]: job_attempt(repo, sha, r, known) for r in runs}
    except Unread:
        raise
    except Stop:
        return left | {r["id"] for r in bad}
    jobs = {}   # workflow run → attempt → how the jobs of the name ended
    for r in runs:
        jobs.setdefault(place[r["id"]][0], {}).setdefault(place[r["id"]][1], []).append(r.get("conclusion"))
    passed = {run_id: (max(tries), len(tries[max(tries)])) for run_id, tries in jobs.items() if set(tries[max(tries)]) == {"success"}}

    def cleared(run_id, attempt):
        wanted = len(jobs[run_id][attempt])
        if run_id in passed and passed[run_id][0] > attempt and passed[run_id][1] >= wanted:
            return True
        others = [r for r, (_, count) in passed.items() if r != run_id and count >= wanted]
        try:
            return any(workflow_place(repo, sha, r, known)[0] == workflow_place(repo, sha, run_id, known)[0]
                       and workflow_place(repo, sha, r, known)[1] > workflow_place(repo, sha, run_id, known)[1] for r in others)
        except Unread:
            raise
        except Stop:
            return False
    return left | {r["id"] for r in bad if not cleared(*place[r["id"]])}


def earlier_failures(repo, sha, settled, running, links, known):
    """What `gh pr checks` does not show (#888): it lists one run of each check, the newest, so a job that failed, was run
    again and then never started reads as never started alone. Every check run of the commit is read (`filter=all`; the
    default of the REST API is the newest of each name as well), except those of the names in `running`. Of the names in
    `settled` (everything listed passed or was skipped), a run that a pass clears (not_cleared) does not count. Returns
    ({name: how it ended} for the names with a run that ended in any way but FOUND_NOTHING and is not one that GitHub
    never started, the names with a run that has not ended, [name, what GitHub says, workflow run, job] of the runs
    of names in `settled` that GitHub never started, and the names in `settled` of which a pass clears every run that ended
    so). `links`: the links of the listed checks that name a job (matches of JOB_LINK_RE); an answer without one
    of them, by the job or by the link, is not whole. Raises Stop when the list, or what GitHub says of a run on it, cannot
    be read whole."""
    what = f"every check run of {sha[:7]}"
    answer = gh_paginated(f"repos/{repo}/commits/{sha}/check-runs?filter=all&per_page=100", RUNS_JQ, what)
    totals, runs = [x for x in answer if not isinstance(x, dict)], [x for x in answer if isinstance(x, dict)]
    ids = {str(r.get("id")) for r in runs}
    shown = ids | {r.get("link") for r in runs}
    if not totals or any(t != len(runs) for t in totals) or len(ids) != len(runs) or any(shown.isdisjoint((m.group(3), m.group(0))) for m in links) \
            or any(r.get("head_sha") != sha or not isinstance(r.get("name"), str) for r in runs):
        raise Stop(f"could not read {what}: the answer is not whole")
    counting = set().union(*(not_cleared(repo, sha, [r for r in runs if r["name"] == name], known) for name in settled))
    cleared = {r["name"] for r in runs if r["name"] in settled and ended_badly(r)} - {r["name"] for r in runs if r["id"] in counting}
    failed, going, idle = {}, [], []
    for run in runs:
        name, ended = run["name"], run.get("conclusion")
        if name in running:
            continue
        if run.get("status") != "completed":
            going.append(name)
        elif ended_badly(run) and (name not in settled or run["id"] in counting):
            link, bucket = JOB_LINK_RE.fullmatch(str(run.get("link") or "")), {"failure": "fail", "cancelled": "cancel"}.get(ended)
            said = link and bucket and link.group(3) == str(run["id"]) and never_started_once(
                repo, sha, {"name": name, "bucket": bucket, "event": "check run", "link": run["link"]}, known)
            if not said:
                failed.setdefault(name, str(ended))
            elif name in settled:
                idle.append([name, *said])
    return {name: ended for name, ended in failed.items() if name not in going}, list(dict.fromkeys(going)), idle, cleared
