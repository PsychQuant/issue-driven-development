#!/usr/bin/env python3
"""chain-queue.py — the issues a /idd-all run derived are solved on its branch, in its pull request (#457).

/idd-all #N solves #N first. Then it asks this script for the next issue of its chain until there is none: an issue that
its own run filed (sister bug, follow-up finding, tangential, sister concern), or a child of #N when #N is an epic. Each
one is a run of its own, /idd-all #M --in-chain, on the branch of #N. Nobody is asked and no flag is needed. Who does
not want it says `"chain": false` in the IDD configuration, or --no-chain for one run.

  chain-queue.py epic   --cwd C --repo R --issue N --no-chain yes|no [--in-chain yes|no] [--rest yes|no]
      Step 0.4, for a tracker: may this run solve its children? Exit 0 yes · 3 no, with the reason · 1 not readable.
  chain-queue.py start  --cwd C --repo R --issue N --no-chain yes|no
      Step 0.7, after close-stage.py init: says `→ Chain: on|off — why`, and when it is on makes the state of the chain
      and the spawn manifest the sub-skills write to. When an earlier run of #N left a chain that was not merged, this run
      takes up its issues while the branch still holds their commits. Exit 0 · 3 this run cannot go on: #N is an epic and the
      chain is off, or the branch holds commits of an earlier chain that cannot be taken up (the line says what to do).
  chain-queue.py next   --cwd C --repo R --issue N [--run-id ID]
      One line of JSON. {"do":"run","issue":M,"args":…}: invoke /idd-all with `args`, then `record`. {"do":"done","why":…}:
      the chain has ended. Asked again before `record`, it gives the same issue with "again": true.
  chain-queue.py record --cwd C --repo R --issue N --member M --security-left yes|no|unknown [--run-id ID]
      How the run of #M ended, as scripts/chain-outcome.sh judges it: verified, meeting, open or failed. After `failed`
      the queue ends; every commit stays. Anything but `no` withholds the branch first (branch.<B>.iddwithheld), also when
      this call then stops; the record goes when chain-outcome.sh answered and did not ask for it.
  chain-queue.py check  --cwd C --issue M [--field root|before|branch]
      For the sub-run: is #M the issue a chain runs here now, on its branch? Exit 0 and a line (or the field) · 3 no.
  chain-queue.py report --cwd C --issue N [--run-id ID]
      What the chain did, for the pull request and the report, as JSON (fields: see cmd_report).

When it is off (a closed list, the first that holds is the reason): the run is itself part of a chain · rest mode · a
Claude Code cloud session · --no-chain · the configuration · the run was not recorded · a direct commit · the
chain of another root has not ended in this clone. The script finds
the configuration of C itself (find-idd-config.sh), and --no-chain is not optional, so a value that got lost between two
Bash calls never turns the chain on.

--run-id is the run_id close-stage.py init printed: next, record and report refuse the chain of another run of #N. One
clone holds one spawn manifest, so a run that starts while the chain of another issue goes on here runs without a chain.

An epic decides which issues join, and a member is solved and merged without a person, so both have to be written by people
who can write to the repository (lib/intent.py outsider): what fails is left out with its reason.

The state is on disk (lib/chainstate.py), so a compacted session goes on where it was. Two limits stop a chain that
feeds itself: 10 issues (an epic does not count) and 3 levels. An issue beyond them stays filed and is named.

Exit: 0 done · 1 (epic) not readable · 3 stopped, reason on stderr · 2 usage.
"""

import json
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import chainstate as cs  # noqa: E402
import cloudsession  # noqa: E402
import tracker  # noqa: E402
from ghread import Stop, html_root, issue_view, run_cmd, ts  # noqa: E402
from intent import outsider  # noqa: E402

REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
YES_NO = ("yes", "no")
SUBSKILLS = {"idd-implement", "idd-verify", "idd-plan", "idd-diagnose"}


class Usage(Exception):
    pass


def helper(*args):
    """Run a script of this folder: (exit code, stdout, stderr)."""
    first = ["bash"] if args[0].endswith(".sh") else [sys.executable, "-I"]
    return run_cmd([*first, os.path.join(HERE, args[0]), *map(str, args[1:])])


def git(cwd, *args):
    rc, out, err = run_cmd(["git", "-C", cwd, *args])
    if rc != 0:
        raise Stop(f"git {args[0]} failed: {err.strip()[:200]}")
    return out.strip()


def write(path, data):
    """One writer, whole files only: a reader sees the old state or the new one."""
    tmp = f"{path}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=1)
    os.replace(tmp, path)


# ── on or off ──────────────────────────────────────────────────────────────

def off_by_config(cwd):
    """Why the configuration turns the chain off, or ''. The field is `chain`; absent and true are on, and everything that
    is not true — a typo, a file that is not one JSON object — is off: a mistake never makes a run do more."""
    rc, out, err = helper("find-idd-config.sh", "path", "--cwd", cwd)
    path = out.strip()
    if rc == 1 and not path:
        return ""   # there is none
    if rc != 0:
        return f"the configuration cannot be read: {' '.join(err.split())[:200]}"
    try:
        with open(path, encoding="utf-8") as fh:
            conf = json.load(fh)
    except (OSError, ValueError):
        return f"the configuration {path} is not one JSON object that can be read"
    if not isinstance(conf, dict):
        return f"the configuration {path} is not one JSON object that can be read"
    if "chain" not in conf or conf["chain"] is True:
        return ""
    if conf["chain"] is False:
        return 'the configuration says "chain": false'
    return f"chain in {path} is {json.dumps(conf['chain'], ensure_ascii=False)[:40]}, not true or false"


def off(a, in_chain, rest):
    """Why this call does not chain, by what it was given, or ''."""
    if in_chain:
        return "this run is part of a chain itself: what it files joins that chain"
    if rest:
        return ("rest mode has one issue in flight, in a folder and on a branch of its own: an issue that is filed on the way is "
                "picked up when the list is read again, and gets a pull request of its own")
    if cloudsession.is_cloud():
        return "a Claude Code cloud session runs the issue it was given, and never merges (#416)"
    if a["--no-chain"] == "yes":
        return "--no-chain"
    return off_by_config(a["--cwd"])


def epic_signal(repo, n):
    """('', …) when #n is no tracker, else (why, whether it is an epic: a tracker that is not a north-star)."""
    issue = issue_view(repo, n)
    if not isinstance(issue, dict) or "labels" not in issue:
        raise Stop(f"could not read issue #{n}: GitHub's answer is not an issue")
    labels = [(l or {}).get("name") or "" for l in issue.get("labels") or []]
    why = tracker.signal(labels, "") or tracker.signal(labels, tracker.phase_of(html_root(issue.get("body_html"), issue.get("body") or "")))
    return why, bool(why) and "north-star" not in [name.lower() for name in labels]


def cmd_epic(a):
    try:
        why, is_epic = epic_signal(a["--repo"], a["--issue"])
    except Stop as exc:
        print(f"chain-queue: #{a['--issue']} could not be read: {exc}", file=sys.stderr)
        return 1
    no = "it is not a tracker" if not why else f"it is a roadmap ({why}), whose issues are run one at a time" if not is_epic \
        else off(a, a.get("--in-chain", "no") == "yes", a.get("--rest", "no") == "yes") \
        or outsider(a["--repo"], a["--issue"], commenters=False)   # its list says which issues are solved and merged
    if no:
        print(f"→ #{a['--issue']} is not run as an epic: {no}")
        return 3
    print(f"→ #{a['--issue']} is an epic ({why}): it is not implemented itself; its open children are solved on one branch, in one pull request")
    return 0


def run_state(cwd, n):
    try:
        with open(os.path.join(cs.folder(cwd), f"idd-all-run-{n}.json"), encoding="utf-8") as fh:
            st = json.load(fh)
        return st if isinstance(st, dict) else {}
    except (OSError, ValueError):
        return {}


def cmd_start(a):
    cwd, repo, n = a["--cwd"], a["--repo"], int(a["--issue"])
    run = run_state(cwd, n)
    why = off(a, run.get("in_chain") is True, run.get("rest_root") not in (None, "none"))
    if not why and (run.get("issue") != n or run.get("repo") != repo):
        why = "the run was not recorded (Step 0.7)"
    if not why and run.get("path") != "PR":
        why = "a direct commit has no branch and no pull request to put other issues in"
    try:   # a roadmap did not come this far (Step 0.4)
        epic = bool(epic_signal(repo, n)[0]) if run.get("in_chain") is not True else False
    except Stop as exc:   # an epic that reads as an issue here is stopped by idd-diagnose, which asks again
        epic, why = False, why or f"#{n} could not be read: {exc}"
    if run.get("in_chain") is True:   # the chain this run belongs to keeps its files
        return 0
    other = None if why else cs.live_elsewhere(cwd, n)
    if other:   # its sub-skills write to the one manifest of this clone
        why = f"the chain of #{other} has not ended in this clone, and there is one spawn manifest: use a worktree, or wait for it"
    if not why and going_on(cwd, n, run):   # asked a second time by the same run: what it queued and filed stays
        print("→ Chain: on — it began already in this run, and goes on as it is")
        return 0
    usable = run.get("issue") == n and run.get("repo") == repo and run.get("path") == "PR"
    st, said = take_up(cwd, repo, n, run, epic) if usable and not (why and epic) else (None, "")
    if why:
        print(f"→ Chain: off — {why}")
        if epic:
            raise Stop(f"#{n} is an epic, and with the chain off there is nothing to run: run its children by themselves")
        if st:   # their commits are on the branch: the pull request names them, and nothing more is run
            for q in st["queue"]:
                if not q.get("again"):
                    leave(st, q, f"the chain is off ({why})", waiting=True)
            st.update(queue=[], begun=True, done=True)
            write(cs.path_of(cwd, n), st)
            drop(cs.manifest_path(cwd, n))
            print(said)
        else:
            drop(cs.manifest_path(cwd, n), cs.path_of(cwd, n) if not held(cwd, n) else None)
        return 0
    os.makedirs(cs.folder(cwd), exist_ok=True)
    _, _, err = helper("lib/runtime-ignore.sh", "state", cwd)
    if err.strip():
        print(err.strip(), file=sys.stderr)
    st = st or cs.new(repo, n, run.get("run_id") or "", run.get("branch") or "", epic)
    write(cs.path_of(cwd, n), st)
    write(os.path.join(cs.folder(cwd), cs.MANIFEST),
          {"schema_version": 2, "session_id": run.get("run_id") or "", "root_issues": [n], "traversal": "dfs",
           "in_flight": None, "spawned": []})
    what = "the open children of this epic" if epic else "the issues this run derives"
    print(f"→ Chain: on — {what} are solved on {st['branch']}, in one pull request, at most {cs.MAX_ISSUES} issues; "
          '--no-chain, or "chain": false in the configuration, turns it off')
    if said:
        print(said)
    return 0


def going_on(cwd, n, run):
    """Whether the state here is the chain of this very run, with what it still needs."""
    try:
        st = cs.read(cwd, n)
    except cs.Unusable:
        return False   # take_up says what to do
    if not st or not st["run_id"] or (st["run_id"], st["branch"]) != (run.get("run_id"), run.get("branch")):
        return False
    return st["begun"] or cs.manifest_path(cwd, n) is not None


def drop(*paths):
    for path in paths:
        if path and os.path.lexists(path):
            os.unlink(path)


def held(cwd, n):
    """Whether the state of root n holds issues, or cannot be read: a run that is no chain leaves it where it is."""
    try:
        st = cs.read(cwd, n)
    except cs.Unusable:
        return True
    return cs.holds(st)


def is_in(cwd, commit, tip):
    return commit == tip or run_cmd(["git", "-C", cwd, "merge-base", "--is-ancestor", commit, tip])[0] == 0


def names(text, m):
    return bool(re.search(rf"(?<![\w/])#{m}(?!\w)", text))


def take_up(cwd, repo, n, run, epic):
    """(the chain this run goes on with, the line that says so), or (None, …) when it begins with nothing. An earlier run of
    #n left a chain that was not merged: the commits of its issues are on the branch, and belong to no verify of a run
    that knows nothing of them. They are taken up when the branch holds all of them as they were. None of them, or all of
    them merged: this run begins anew. Anything between is for a person: Stop."""
    by_hand = (f"do it by hand: put the branch back as that run left it, or review and merge it by hand, "
               f"or begin on a new branch from {run.get('default')} after you removed {cs.path_of(cwd, n)}")
    try:
        old = cs.read(cwd, n)
    except cs.Unusable as exc:
        raise Stop(f"{exc}, so nobody can say which issues the branch holds; {by_hand}")
    if not cs.holds(old):
        return None, ""
    last, since = old["in_flight"], run.get("created_at") or ""
    if not old["members"] and not last:   # no commit of another issue: only what was filed and did not get its turn
        st = cs.new(repo, n, run.get("run_id") or "", run.get("branch") or "", epic)
        if old["repo"] != repo or not wait_again(st, old, since):
            return None, ""
        return st, f"→ Chain: waited in an earlier run: {listed(q['issue'] for q in st['queue'])}"
    which = {m["issue"] for m in old["members"]} | ({last["issue"]} if last else set())
    head, base = git(cwd, "rev-parse", "HEAD"), f"origin/{run.get('default')}"
    log = git(cwd, "log", "--format=%B", f"{base}..{head}")
    named = [m for m in sorted(which) if names(log, m)]
    made = [b for m in old["members"] for a, b in m["ranges"] if a != b]
    at = made + [c for m in old["members"] + ([last] if last else []) for c in [m["before"], m.get("from") or m["before"]]] \
        + [a for m in old["members"] for a, _ in m["ranges"]]
    # the run of an issue died: what was committed since is its work, whatever the commits say
    loose = bool(last) and is_in(cwd, last["from"], head) and git(cwd, "rev-list", "--count", head, f"^{last['from']}", f"^{base}") != "0"
    if not named and not loose and (all(is_in(cwd, c, base) for c in at) or not any(is_in(cwd, c, head) for c in made or at)):
        if git(cwd, "rev-list", "--count", f"{base}..{head}") == "0":   # the branch holds nothing of its own, in whatever commit
            for m in which:
                release(cwd, run.get("branch"), f"#{m}")
                release(cwd, run.get("branch"), f"#{m} {NO_ANSWER}")
        return None, f"→ Chain: the issues of an earlier run ({listed(which)}) are not on this branch any more: it begins with nothing of them"
    wrong = f"it is on {old['branch']}, and this run on {run.get('branch')}" if old["branch"] != run.get("branch") else \
        "it is of another repository" if old["repo"] != repo else \
        f"#{n} {'is' if epic else 'is not'} an epic now, and it was {'not ' if epic else ''}one then" if old["epic"] != epic else \
        "the branch was rewritten since, or holds a part of them" if not all(is_in(cwd, c, head) for c in at) else ""
    if wrong:
        raise Stop(f"an earlier run of #{n} left a chain with {listed(which)}, and this run cannot take it up: {wrong}; {by_hand}")
    st = cs.new(repo, n, run.get("run_id") or "", run.get("branch") or "", epic)
    st["members"], st["epics"] = [dict(m) for m in old["members"]], [{"issue": e["issue"], "since": e["since"]} for e in old["epics"]]
    if last:   # its run died: what it left is its own as far as its commits name it, and nobody answered for it
        end = last["from"]
        for c in git(cwd, "rev-list", "--reverse", "--first-parent", f"{last['from']}..{head}").split():
            if not names(git(cwd, "log", "-1", "--format=%B", c), last["issue"]):
                break
            end = c
        put(st, last, end, "failed", "unknown", "its run did not end")
        withhold(cwd, st["branch"], f"#{last['issue']} {NO_ANSWER}")
    for m in st["members"]:
        why = doubt(cwd, repo, m, run, epic) if m["outcome"] == "verified" else ""
        if why:   # not verified until it ran again, also when it gets no turn
            m.update(outcome="open", note=why)
    st["queue"] = [dict(entry(m), since=since, before=m["before"], again=True) for m in st["members"] if m["outcome"] in ("failed", "open")]
    wait_again(st, old, since)
    return st, f"→ Chain: {listed(which)} of an earlier run are on this branch: the verify of this run covers their commits too" \
        + (f"; {listed(q['issue'] for q in st['queue'])} run (again) after it" if st["queue"] else "")


def wait_again(st, old, since):
    """Queue what waited when the earlier run ended, behind what runs again. Whether it joins is decided anew, so what people
    wrote counts from this run on. The list of every epic is read again, so no child is taken from here; what other issues
    filed is not: the manifest that said so is gone. Returns the queue."""
    listing = [e["issue"] for e in old["epics"]]
    again = lambda x: x.get("waiting") or x["issue"] in listing
    for q in old["queue"] + [x for x in old["left_out"] if again(x)]:
        if q.get("kind") != "child" and q["issue"] not in [x["issue"] for x in st["queue"]]:
            st["queue"].append(dict(entry(q), since=since, waited=True))
    st["left_out"] = [x for x in old["left_out"] if not again(x) and x.get("kind") != "child"]
    st["seen"] = [st["root"]] + [x["issue"] for x in st["members"] + st["queue"] + st["left_out"]]
    return st["queue"]


def body_of(cwd, repo, m):
    """The digest of the body of #m without its Current Status block (diagnosis-resume.py), '' when it was not told."""
    rc, out, _ = helper("diagnosis-resume.py", "body-digest", "--repo", repo, "--issue", m)
    found = re.search(r"diagnosed-body: ([0-9a-f]{64})$", out.strip())
    return found.group(1) if rc == 0 and found else ""


def doubt(cwd, repo, m, run, epic):
    """Why the verify of a member of an earlier run does not stand for this one, or ''."""
    rec = run_state(cwd, m["issue"])
    if rec.get("in_chain") is not True or rec.get("repo") != repo or rec.get("branch") != run.get("branch"):
        return "the record of its run is gone"
    now = body_of(cwd, repo, m["issue"])
    rc, out, _ = helper("diagnosis-resume.py", "check", "--repo", repo, "--issue", m["issue"], "--cwd", cwd)
    found = re.search(r"\bREASON=([a-z-]+)", out)
    if not now or rc not in (0, 1) or not found:
        raise Stop(f"the text of #{m['issue']} could not be read, so nobody can say whether its verify still holds; run /idd-all again")
    # the digest is of the time the outcome was recorded; the Diagnosis says what the body was before the work began
    if found.group(1) == "closed-before":
        return "it was closed, or opened again, after its diagnosis"
    if now != m.get("body") or found.group(1) in ("body-changed", "status-changed", "clarity-open"):
        return "its text was changed after its verify"
    if epic:   # the root has no verify of its own that is newer, and the close stage takes none that is this old
        try:
            old = time.time() - ts(rec["rounds"][-1]["at"]) >= cs.LIVE_SECONDS
        except (KeyError, IndexError, TypeError, ValueError, Stop):
            old = True
        if old:
            return "its verify is older than 24 hours"
    return ""


def listed(numbers):
    return ", ".join(f"#{m}" for m in sorted(numbers))


def entry(x):
    return {k: x[k] for k in ("issue", "parent", "depth", "kind") if k in x}


def leave(st, q, why, waiting=False):
    """#q is not solved here. waiting: only because the chain ended before it; the next run of the root takes it up."""
    st["left_out"].append(dict(entry(q), why=why, **({"since": q.get("since", ""), "waiting": True} if waiting else {})))


def put(st, now, head, outcome, phase, note, body=""):
    """Write the run of an issue among the members: once, also when it ran again."""
    old = next((m for m in st["members"] if m["issue"] == now["issue"]), None)
    st["members"] = [m for m in st["members"] if m is not old]
    st["members"].append(dict(entry(now), since=now["since"], before=now["before"], after=head, outcome=outcome, phase=phase, note=note, body=body,
                              ranges=(old["ranges"] if old else []) + [[now["from"], head]]))


NO_ANSWER = "(no answer)"   # after #M in branch.<B>.iddwithheld: how its run ended was not judged yet


def withhold(cwd, branch, mark):
    key = f"branch.{branch}.iddwithheld"
    if mark not in run_cmd(["git", "-C", cwd, "config", "--local", "--get-all", key])[1].splitlines():
        git(cwd, "config", "--local", "--add", key, mark)


def release(cwd, branch, mark):
    run_cmd(["git", "-C", cwd, "config", "--local", "--unset-all", f"branch.{branch}.iddwithheld", f"^{re.escape(mark)}$"])


# ── the queue ──────────────────────────────────────────────────────────────

def mine(a):
    """The chain of this run; Stop when it is another run's, or the clone is on another branch."""
    st = cs.read(a["--cwd"], a["--issue"])
    if st is None:
        return None
    run = run_state(a["--cwd"], a["--issue"])
    if st["repo"] != a["--repo"] or run.get("run_id") != st["run_id"] or a.get("--run-id", st["run_id"]) != st["run_id"]:
        raise Stop(f"the chain recorded for #{a['--issue']} is of another run")
    on = git(a["--cwd"], "branch", "--show-current")
    if on != st["branch"]:
        raise Stop(f"the clone is on {on or 'no branch'}, and the chain is on {st['branch']}")
    return st


def root_passed(a, st, run):
    """'' when the newest verify of the root lets it be merged, as far as Phase 4 judged it; else why not."""
    cwd, n = a["--cwd"], a["--issue"]
    head = git(cwd, "rev-parse", "HEAD")
    ask = ("--cwd", cwd, "--repo", a["--repo"], "--issue", n)
    rc, out, err = helper("close-stage.py", "gate", *ask, "--sha", head, "--read-only", "yes")
    try:
        gate = json.loads(out)
    except ValueError:
        return f"the verify gate gave no answer (exit {rc}): {err.strip()[:200]}"
    if gate.get("status") == "clean":
        return ""
    if run.get("verify_stop") and run.get("review") is not True:   # a stop mode can merge a round that is not clean (#595)
        rc, out, _ = helper("close-stage.py", "next", *ask, "--read-only", "yes")
        try:
            if json.loads(out).get("merge") is True:
                return ""
        except ValueError:
            pass
    return f"the verify gate says {gate.get('status')} for #{n}"


def absorb(st, manifest, parent, depth, since):
    """Queue what the run that just ended filed: in front, in the order it was filed."""
    spawned = manifest.get("spawned") if isinstance(manifest, dict) else None
    if not isinstance(spawned, list):
        raise Stop("the spawn manifest cannot be read")
    fresh, st["absorbed"] = spawned[st["absorbed"]:], len(spawned)
    found = []
    for e in fresh:
        m, kind = (e.get("issue_number"), e.get("spawn_kind")) if isinstance(e, dict) else (None, None)
        if not isinstance(m, int) or isinstance(m, bool) or m in st["seen"]:
            continue
        st["seen"].append(m)
        q = {"issue": m, "parent": parent, "depth": depth + 1, "kind": kind, "since": e.get("filed_at") or since}
        if kind not in cs.DERIVED:
            leave(st, q, f"{kind}: it does not belong to this change")
        elif depth + 1 > cs.MAX_DEPTH:
            leave(st, q, f"more than {cs.MAX_DEPTH} levels below #{st['root']}")
        else:
            found.append(q)
    st["queue"] = found + st["queue"]


def children(st, repo, n, depth, since):
    """Queue the open children of epic n: in front of what waits, in the order its body lists them. '' or why its list is not used.
    Halted when an issue that is solved on the branch is no open child any more: a person decides about its commits. Who wrote
    it is asked after it was read, so an edit in between is seen; close-stage.py asks again before it merges."""
    rc, out, err = helper("tracker-check.py", "children", "--repo", repo, n)
    if rc != 0:
        raise Stop(f"the children of #{n} could not be read: {err.strip()[:200]}")
    why = outsider(repo, n, commenters=False)
    if why:
        return why
    # of an earlier run whose commits are merged now: what people wrote on the epic since then still counts
    since_all = min([e["since"] for e in st["epics"] if e["issue"] == n] + [since])
    st["epics"] = [e for e in st["epics"] if e["issue"] != n] + [{"issue": n, "since": since_all, "read": True}]
    if err.strip():
        leave(st, {"issue": n, "parent": n, "kind": "child"}, "some of its children were not read: " + err.strip()[:200])
    found, now = [], [int(m) for m in out.split()]
    gone = [m["issue"] for m in st["members"] if m["kind"] == "child" and m["parent"] == n and m["issue"] not in now]
    if gone:
        halt(st, f"{listed(gone)} of an earlier run {'is no open child' if len(gone) == 1 else 'are no open children'} of #{n} any more, "
                 "and the branch holds the commits: a person decides")
        return ""
    for m in now:
        if m in st["seen"]:
            continue
        st["seen"].append(m)
        q = {"issue": m, "parent": n, "depth": depth + 1, "kind": "child", "since": since}
        if depth + 1 > cs.MAX_DEPTH:
            leave(st, q, f"more than {cs.MAX_DEPTH} levels below #{st['root']}")
        else:
            found.append(q)
    first = [q for q in st["queue"] if q.get("again")]
    st["queue"] = first + found + [q for q in st["queue"] if not q.get("again")]
    return ""


def halt(st, why, short=""):
    """The queue ends here; what waits is taken up by the next run of the root."""
    st["halted"] = why
    for q in st["queue"]:
        if not q.get("again"):
            leave(st, q, f"the chain stopped{short or ': ' + why}", waiting=True)
    st["queue"] = []


def taken(cwd, repo, n):
    """Why a child of an epic, or an issue of an earlier run, is not started: a pull request or a branch already has it; '' when none was found."""
    _, out, _ = helper("check-existing-work.sh", "--cwd", cwd, repo, n)
    try:
        found = json.loads(out)["issues"][str(n)]
    except (ValueError, KeyError, TypeError):
        found = {}
    if found.get("verdict") in (None, "unknown"):   # said, and it goes on: as /idd-all does (Step 0.5.1)
        print(f"→ Existing work for #{n}: unknown — {found.get('reason') or 'the lookup failed'}", file=sys.stderr)
    return f"existing work: {found.get('reason') or found.get('verdict')}" if found.get("verdict") in ("blocked", "resume") else ""


def sub_args(cwd, m, run):
    out = [f"#{m}", "--in-chain", "--cwd", cwd, "--accept-no-cross-model"]   # the seat was asked about once, for the root (#633)
    if run.get("review") is True:
        out.append("--review")
    if run.get("verify_stop"):
        out += ["--stop", run["verify_stop"]]
    return " ".join(out)


def cmd_next(a):
    cwd, repo, n = a["--cwd"], a["--repo"], int(a["--issue"])
    st = mine(a)
    if st is None:
        print(json.dumps({"do": "done", "why": "the chain is off"}))
        return 0
    run, path = run_state(cwd, n), cs.path_of(cwd, n)
    manifest, since = os.path.join(cs.folder(cwd), cs.MANIFEST), run.get("created_at") or ""
    if st["in_flight"]:
        m = st["in_flight"]["issue"]
        flight(manifest, st, m)
        print(json.dumps({"do": "run", "issue": m, "args": sub_args(cwd, m, run), "again": True}))
        return 0
    if not st["done"]:
        if not st["begun"]:
            st["begun"] = True
            no = "" if st["epic"] else root_passed(a, st, run)
            if no:   # the run ends as it would without a chain; what it filed stays filed
                st["done"] = True
                read_manifest(st, manifest, n, 0, since)
                for q in st["queue"]:
                    if not q.get("again"):
                        leave(st, q, f"{no}: the chain did not begin", waiting=True)
                st["queue"] = []
            elif st["epic"]:
                why = children(st, repo, n, 0, since)
                if why:
                    leave(st, {"issue": n, "parent": n, "kind": "child"}, f"its list is not used: {why}")
            else:
                st["root_to"] = git(cwd, "rev-parse", "HEAD")
                read_manifest(st, manifest, n, 0, since)
        pick(st, cwd, repo, since)
    if st["in_flight"]:
        m = st["in_flight"]["issue"]
        write(path, st)
        flight(manifest, st, m)
        print(json.dumps({"do": "run", "issue": m, "args": sub_args(cwd, m, run)}))
        return 0
    if not st["done"] and not st["halted"]:
        read = [e["issue"] for e in st["epics"] if e.get("read")]
        lost = [x for x in st["members"] if x["kind"] == "child" and x["parent"] not in read]
        if lost:
            halt(st, f"{listed(x['issue'] for x in lost)} came from the list of {listed({x['parent'] for x in lost})}, which is no open "
                     "epic of this chain any more, and the branch holds the commits: a person decides")
    st["done"] = True
    write(path, st)
    old = cs.manifest_path(cwd, n)
    if old:
        os.unlink(old)   # no issue can join any more
    print(json.dumps({"do": "done", "why": st["halted"] or "the queue is empty", "ran": [x["issue"] for x in st["members"]],
                      "left_out": len(st["left_out"])}, ensure_ascii=False))
    return 0


def manifest_of(st, manifest):
    """The spawn manifest of this chain; Stop when it cannot be read or is another run's."""
    try:
        with open(manifest, encoding="utf-8") as fh:
            data = json.load(fh)
    except (OSError, ValueError) as exc:
        raise Stop(f"the spawn manifest cannot be read ({exc.__class__.__name__})")
    if not isinstance(data, dict) or data.get("root_issues") != [st["root"]] or data.get("session_id") != st["run_id"]:
        raise Stop("the spawn manifest is of another run")
    return data


def read_manifest(st, manifest, parent, depth, since):
    absorb(st, manifest_of(st, manifest), parent, depth, since)


def flight(manifest, st, m):
    """Tell the manifest which issue runs: the sub-skills then file under its root (scripts/manifest-append.sh)."""
    write(manifest, dict(manifest_of(st, manifest), in_flight=m))


def pick(st, cwd, repo, since):
    """Put the next issue that can run in flight; the others that are met on the way are left out with a reason."""
    while st["queue"] and not st["halted"] and not st["done"]:
        q = st["queue"].pop(0)
        m = q["issue"]
        # an epic of an earlier run is read all the same: its children can be on the branch
        if not q.get("again") and cs.ran(st) >= cs.MAX_ISSUES and m not in [e["issue"] for e in st["epics"]]:
            leave(st, q, f"the limit of {cs.MAX_ISSUES} issues")
            continue
        try:
            issue = issue_view(repo, m)
            state = "pull request" if issue.get("pull_request") else str(issue.get("state") or "").lower()
            why, is_epic = epic_signal(repo, m) if state == "open" else ("", False)
        except Stop as exc:
            leave(st, q, f"it could not be read: {exc}")
            continue
        if state != "open":
            leave(st, q, f"it is {state or 'in an unknown state'}")
        elif why and not is_epic:
            leave(st, q, f"it is a roadmap ({why})")
        elif why:
            no = children(st, repo, m, q["depth"], since)
            leave(st, q, f"it is an epic, and its list is not used: {no}" if no else "it is an epic: its children are run, not itself")
        else:
            no = outsider(repo, m) or (taken(cwd, repo, m) if (q["kind"] == "child" or q.get("waited")) and not q.get("again") else "")
            if no:
                leave(st, q, no)
            else:
                head = git(cwd, "rev-parse", "HEAD")
                st["in_flight"] = dict(entry(q), since=q["since"], before=q.get("before") or head, **{"from": head})
                return


def cmd_record(a):
    cwd, repo, n, m = a["--cwd"], a["--repo"], int(a["--issue"]), int(a["--member"])
    st, mark = cs.read(cwd, n), f"#{m} {NO_ANSWER}"
    if a["--security-left"] != "no" and st and st["in_flight"] and st["in_flight"]["issue"] == m:
        withhold(cwd, st["branch"], mark)   # before anything can stop this call: the answer is not given twice
    st = mine(a)
    now = st and st["in_flight"]
    if not now or now["issue"] != m:
        raise Stop(f"#{m} is not the issue the chain of #{n} runs now")
    head = git(cwd, "rev-parse", "HEAD")
    sec = a["--security-left"] if a["--security-left"] in YES_NO else ""
    run = run_state(cwd, n)
    outcome, phase, note = "failed", "unknown", ""
    if run_cmd(["git", "-C", cwd, "merge-base", "--is-ancestor", now["from"], head])[0] != 0:
        note = f"its run rewrote the branch: {now['from'][:7]} is not in it any more"
    else:
        rc, out, err = helper("chain-outcome.sh", "--cwd", cwd, "--repo", repo, "--issue", m, "--base", f"origin/{run.get('default')}",
                              "--branch", st["branch"], "--before", now["before"], "--security-left", sec)
        words = (out.splitlines() or [""])[0].split()
        if err.strip():
            print(err.strip(), file=sys.stderr)
        if len(words) == 2 and words[0] in cs.OUTCOMES:
            outcome, phase = words
            note = (out.splitlines() + [""])[1][:600] if outcome == "open" else ""
        if rc != 0 or len(words) != 2:   # whether the branch may be published is not known: it is not
            outcome, note = "failed", "chain-outcome.sh gave no answer"
            withhold(cwd, st["branch"], mark)
        else:
            release(cwd, st["branch"], mark)   # chain-outcome.sh wrote its own record when one is due
            if outcome == "verified" and settled(cwd, repo, m, now["before"], head):
                release(cwd, st["branch"], f"#{m}")   # of an earlier run of #m: this verify covers those commits too
    st["in_flight"] = None
    put(st, now, head, outcome, phase, note, body_of(cwd, repo, m) if outcome == "verified" else "")
    read_manifest(st, os.path.join(cs.folder(cwd), cs.MANIFEST), m, now["depth"], run.get("created_at") or "")
    if outcome == "failed":
        halt(st, f"#{m} did not pass (phase {phase}{'; ' + note if note else ''})", f" at #{m}")
    write(cs.path_of(cwd, n), st)
    flight(os.path.join(cs.folder(cwd), cs.MANIFEST), st, None)
    print(f"→ Chain: #{m} {outcome}{' — ' + note if note else ''} ({cs.ran(st)} of at most {cs.MAX_ISSUES} issues, {len(st['queue'])} waiting)")
    return 0


def settled(cwd, repo, m, base, head):
    """Whether the verify of #m covers all of base..head and leaves nothing to a person (close-stage.py gate)."""
    _, out, _ = helper("close-stage.py", "gate", "--cwd", cwd, "--repo", repo, "--issue", m, "--sha", head, "--base", base, "--read-only", "yes")
    try:
        return json.loads(out).get("settled") is True
    except (ValueError, AttributeError):
        return False


def cmd_check(a):
    on = git(a["--cwd"], "branch", "--show-current")
    st = cs.holding(a["--cwd"], a["--issue"], on)
    if st is None:
        raise Stop(f"no chain runs #{a['--issue']} here: --in-chain is what /idd-all gives to the issues of its own chain; run /idd-all #{a['--issue']}")
    if on != st["branch"]:
        raise Stop(f"the clone is on {on or 'no branch'}, and the chain of #{st['root']} is on {st['branch']}")
    fields = {"root": st["root"], "before": st["in_flight"]["before"], "branch": st["branch"]}
    print(fields[a["--field"]] if "--field" in a else f"→ Chain: #{a['--issue']} runs in the chain of #{st['root']}, on {st['branch']}, from {fields['before'][:7]}")
    return 0


def cmd_report(a):
    """chain: whether issues beside the root were run · epic · refs: the issues of the Refs line · why: what keeps it from
    being a chain that passed, '' when nothing does · in_flight: the issue that runs now, null, or "unknown" · members,
    left_out · table: Markdown for the pull request."""
    none = {"chain": False, "epic": False, "refs": f"#{a['--issue']}", "why": "", "in_flight": None, "members": [], "left_out": [], "table": ""}
    run = run_state(a["--cwd"], a["--issue"])
    if run and run.get("path") != "PR":   # a direct commit: a chain that is recorded here is an earlier run's
        print(json.dumps(none))
        return 0
    try:
        st = cs.read(a["--cwd"], a["--issue"])
    except cs.Unusable as exc:   # never read as "no chain": the text of the pull request must not promise a merge
        print(json.dumps(dict(none, chain=True, why=str(exc), in_flight="unknown")))
        return 0
    if st is None:
        print(json.dumps(none))
        return 0
    why = f"the chain recorded for #{st['root']} is of another run" \
        if st["run_id"] != a.get("--run-id", run.get("run_id") or st["run_id"]) else cs.why_not(st)
    rows = ["| Issue | From | Kind | Outcome | Commits |", "|---|---|---|---|---|"]
    rows += [] if st["epic"] else [f"| #{st['root']} | — | the issue of this run | verified | up to {st['root_to'][:7] or 'the tip'} |"]
    rows += [f"| #{m['issue']} | #{m['parent']} | {m['kind']} | {m['outcome']} | {m['before'][:7]}..{m['after'][:7]} |" for m in st["members"]]
    print(json.dumps({"chain": cs.active(st), "epic": st["epic"], "refs": " ".join(f"#{i}" for i in cs.issues(st)),
                      "why": why if cs.active(st) else "", "in_flight": st["in_flight"]["issue"] if st["in_flight"] else None, "members": st["members"], "left_out": st["left_out"],
                      "table": "\n".join(rows) if cs.active(st) else ""}, ensure_ascii=False))
    return 0


COMMANDS = {
    "epic": (cmd_epic, {"--cwd", "--repo", "--issue", "--no-chain"}, {"--in-chain", "--rest"}),
    "start": (cmd_start, {"--cwd", "--repo", "--issue", "--no-chain"}, set()),
    "next": (cmd_next, {"--cwd", "--repo", "--issue"}, {"--run-id"}),
    "record": (cmd_record, {"--cwd", "--repo", "--issue", "--member", "--security-left"}, {"--run-id"}),
    "check": (cmd_check, {"--cwd", "--issue"}, {"--field"}),
    "report": (cmd_report, {"--cwd", "--issue"}, {"--run-id"}),
}


def parse(argv, needs, may):
    a, i = {}, 0
    while i < len(argv):
        if argv[i] not in needs | may or argv[i] in a or i + 1 >= len(argv):
            raise Usage(f"unexpected argument: {argv[i][:40]}")
        a[argv[i]], i = argv[i + 1], i + 2
    missing = [k for k in sorted(needs) if not a.get(k)]
    if missing:
        raise Usage("missing: " + ", ".join(missing))
    checks = {"--issue": r"[1-9][0-9]*", "--member": r"[1-9][0-9]*", "--repo": REPO_RE.pattern, "--field": "root|before|branch",
              "--no-chain": "yes|no", "--in-chain": "yes|no", "--rest": "yes|no", "--security-left": "yes|no|unknown", "--run-id": "[0-9a-zA-Z-]+"}
    for k, rule in checks.items():
        if k in a and not re.fullmatch(rule, a[k]):
            raise Usage(f"{k} '{a[k][:40]}' is not one of its values")
    if "--cwd" in a:
        if not os.path.isdir(a["--cwd"]):
            raise Usage(f"--cwd {a['--cwd']} is not a directory")
        a["--cwd"] = os.path.realpath(a["--cwd"])
    return a


def main(argv):
    if not argv or argv[0] not in COMMANDS:
        print("chain-queue: one of " + ", ".join(COMMANDS) + " is needed", file=sys.stderr)
        return 2
    run, needs, may = COMMANDS[argv[0]]
    try:
        return run(parse(argv[1:], needs, may))
    except Usage as exc:
        print(f"chain-queue: {exc}", file=sys.stderr)
        return 2
    except (Stop, cs.Unusable, OSError, subprocess.SubprocessError) as exc:
        print(f"chain-queue: {exc}", file=sys.stderr)
        return 3


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
