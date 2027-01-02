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
      and the spawn manifest the sub-skills write to. Exit 0 · 3 this run cannot go on: #N is an epic and the chain is off.
  chain-queue.py next   --cwd C --repo R --issue N
      One line of JSON. {"do":"run","issue":M,"args":…}: invoke /idd-all with `args`, then `record`. {"do":"done","why":…}:
      the chain has ended. Asked again before `record`, it gives the same issue with "again": true.
  chain-queue.py record --cwd C --repo R --issue N --member M --security-left yes|no|unknown
      How the run of #M ended, as scripts/chain-outcome.sh judges it: verified, meeting, open or failed. After `failed`
      the queue ends; every commit stays.
  chain-queue.py check  --cwd C --issue M [--field root|before|branch]
      For the sub-run: is #M the issue a chain runs here now, on its branch? Exit 0 and a line (or the field) · 3 no.
  chain-queue.py report --cwd C --issue N
      What the chain did, for the pull request and the report, as JSON (fields: see cmd_report).

When it is off (a closed list, the first that holds is the reason): the run is itself part of a chain · rest mode · a
Claude Code cloud session · --no-chain · the configuration · the run was not recorded · a direct commit. The script finds
the configuration of C itself (find-idd-config.sh), and --no-chain is not optional, so a value that got lost between two
Bash calls never turns the chain on.

The state is on disk (lib/chainstate.py), so a compacted session goes on where it was. Two limits stop a chain that
feeds itself: 10 issues (an epic does not count) and 3 levels. An issue beyond them stays filed and is named.

Exit: 0 done · 1 (epic) not readable · 3 stopped, reason on stderr · 2 usage.
"""

import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import chainstate as cs  # noqa: E402
import cloudsession  # noqa: E402
import tracker  # noqa: E402
from ghread import Stop, html_root, issue_view, run_cmd  # noqa: E402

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
        else off(a, a.get("--in-chain", "no") == "yes", a.get("--rest", "no") == "yes")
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
    if why:
        if run.get("in_chain") is not True:   # the chain this run belongs to keeps its files
            print(f"→ Chain: off — {why}")
            drop(cwd, n)
            if epic:
                raise Stop(f"#{n} is an epic, and with the chain off there is nothing to run: run its children by themselves")
        return 0
    os.makedirs(cs.folder(cwd), exist_ok=True)
    _, _, err = helper("lib/runtime-ignore.sh", "state", cwd)
    if err.strip():
        print(err.strip(), file=sys.stderr)
    st = cs.new(repo, n, run.get("run_id") or "", run.get("branch") or "", epic)
    write(cs.path_of(cwd, n), st)
    write(os.path.join(cs.folder(cwd), cs.MANIFEST),
          {"schema_version": 2, "session_id": run.get("run_id") or "", "root_issues": [n], "traversal": "dfs",
           "in_flight": None, "spawned": []})
    what = "the open children of this epic" if epic else "the issues this run derives"
    print(f"→ Chain: on — {what} are solved on {st['branch']}, in one pull request, at most {cs.MAX_ISSUES} issues; "
          '--no-chain, or "chain": false in the configuration, turns it off')
    return 0


def drop(cwd, n):
    """An earlier chain of root n is not this run's."""
    for path in (cs.path_of(cwd, n), cs.manifest_path(cwd, n)):
        if path and os.path.lexists(path):
            os.unlink(path)


# ── the queue ──────────────────────────────────────────────────────────────

def mine(a):
    """The chain of this run; Stop when it is another run's, or the clone is on another branch."""
    st = cs.read(a["--cwd"], a["--issue"])
    if st is None:
        return None
    run = run_state(a["--cwd"], a["--issue"])
    if st["repo"] != a["--repo"] or run.get("run_id") != st["run_id"]:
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


def absorb(st, manifest, parent, depth):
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
        if kind not in cs.DERIVED:
            st["left_out"].append({"issue": m, "parent": parent, "why": f"{kind}: it does not belong to this change"})
        elif depth + 1 > cs.MAX_DEPTH:
            st["left_out"].append({"issue": m, "parent": parent, "why": f"more than {cs.MAX_DEPTH} levels below #{st['root']}"})
        else:
            found.append({"issue": m, "parent": parent, "depth": depth + 1, "kind": kind})
    st["queue"] = found + st["queue"]


def children(st, repo, n, depth):
    """Queue the open children of epic n: in front, in the order its body lists them."""
    rc, out, err = helper("tracker-check.py", "children", "--repo", repo, n)
    if rc != 0:
        raise Stop(f"the children of #{n} could not be read: {err.strip()[:200]}")
    if err.strip():
        st["left_out"].append({"issue": n, "parent": n, "why": "some of its children were not read: " + err.strip()[:200]})
    found = []
    for m in map(int, out.split()):
        if m in st["seen"]:
            continue
        st["seen"].append(m)
        if depth + 1 > cs.MAX_DEPTH:
            st["left_out"].append({"issue": m, "parent": n, "why": f"more than {cs.MAX_DEPTH} levels below #{st['root']}"})
        else:
            found.append({"issue": m, "parent": n, "depth": depth + 1, "kind": "child"})
    st["queue"] = found + st["queue"]


def taken(cwd, repo, n):
    """Why a child of an epic is not started: a pull request or a branch already has it; '' when none was found."""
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
    if st["in_flight"]:
        m = st["in_flight"]["issue"]
        print(json.dumps({"do": "run", "issue": m, "args": sub_args(cwd, m, run), "again": True}))
        return 0
    manifest = os.path.join(cs.folder(cwd), cs.MANIFEST)
    if not st["done"]:
        if not st["begun"]:
            st["begun"] = True
            no = "" if st["epic"] else root_passed(a, st, run)
            if no:   # the run ends as it would without a chain; what it filed stays filed
                st["done"] = True
                read_manifest(st, manifest, n, 0)
                st["left_out"] += [{"issue": q["issue"], "parent": q["parent"], "why": f"{no}: the chain did not begin"} for q in st["queue"]]
                st["queue"] = []
            elif st["epic"]:
                children(st, repo, n, 0)
            else:
                read_manifest(st, manifest, n, 0)
        pick(st, cwd, repo)
    if st["in_flight"]:
        m = st["in_flight"]["issue"]
        write(path, st)
        flight(manifest, n, m)
        print(json.dumps({"do": "run", "issue": m, "args": sub_args(cwd, m, run)}))
        return 0
    st["done"] = True
    write(path, st)
    old = cs.manifest_path(cwd, n)
    if old:
        os.unlink(old)   # no issue can join any more
    print(json.dumps({"do": "done", "why": st["halted"] or "the queue is empty", "ran": [x["issue"] for x in st["members"]],
                      "left_out": len(st["left_out"])}, ensure_ascii=False))
    return 0


def read_manifest(st, manifest, parent, depth):
    try:
        with open(manifest, encoding="utf-8") as fh:
            data = json.load(fh)
    except (OSError, ValueError) as exc:
        raise Stop(f"the spawn manifest cannot be read ({exc.__class__.__name__})")
    if not isinstance(data, dict) or data.get("root_issues") != [st["root"]]:
        raise Stop("the spawn manifest is of another run")
    absorb(st, data, parent, depth)


def flight(manifest, root, m):
    """Tell the manifest which issue runs: the sub-skills then file under its root (scripts/manifest-append.sh)."""
    with open(manifest, encoding="utf-8") as fh:
        data = json.load(fh)
    data["in_flight"] = m
    write(manifest, data)


def pick(st, cwd, repo):
    """Put the next issue that can run in flight; the others that are met on the way are left out with a reason."""
    while st["queue"] and not st["halted"] and not st["done"]:
        q = st["queue"].pop(0)
        m = q["issue"]

        def leave(why):
            st["left_out"].append({"issue": m, "parent": q["parent"], "why": why})
        if cs.ran(st) >= cs.MAX_ISSUES:
            leave(f"the limit of {cs.MAX_ISSUES} issues")
            continue
        try:
            issue = issue_view(repo, m)
            state = "pull request" if issue.get("pull_request") else str(issue.get("state") or "").lower()
            why, is_epic = epic_signal(repo, m) if state == "open" else ("", False)
        except Stop as exc:
            leave(f"it could not be read: {exc}")
            continue
        if state != "open":
            leave(f"it is {state or 'in an unknown state'}")
        elif why and not is_epic:
            leave(f"it is a roadmap ({why})")
        elif why:
            children(st, repo, m, q["depth"])
            leave("it is an epic: its children are run, not itself")
        else:
            busy = taken(cwd, repo, m) if q["kind"] == "child" else ""
            if busy:
                leave(busy)
            else:
                st["in_flight"] = dict(q, before=git(cwd, "rev-parse", "HEAD"))
                return


def cmd_record(a):
    cwd, repo, n, m = a["--cwd"], a["--repo"], int(a["--issue"]), int(a["--member"])
    st = mine(a)
    now = st and st["in_flight"]
    if not now or now["issue"] != m:
        raise Stop(f"#{m} is not the issue the chain of #{n} runs now")
    head = git(cwd, "rev-parse", "HEAD")
    sec = a["--security-left"] if a["--security-left"] in YES_NO else ""
    run = run_state(cwd, n)
    outcome, phase, note = "failed", "unknown", ""
    if run_cmd(["git", "-C", cwd, "merge-base", "--is-ancestor", now["before"], head])[0] != 0:
        note = f"its run rewrote the branch: {now['before'][:7]} is not in it any more"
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
            git(cwd, "config", "--local", "--add", f"branch.{st['branch']}.iddwithheld", f"#{m}")
    st["in_flight"] = None
    st["members"].append(dict(now, after=head, outcome=outcome, phase=phase, note=note))
    read_manifest(st, os.path.join(cs.folder(cwd), cs.MANIFEST), m, now["depth"])
    if outcome == "failed":
        st["halted"] = f"#{m} did not pass (phase {phase}{'; ' + note if note else ''})"
        st["left_out"] += [{"issue": q["issue"], "parent": q["parent"], "why": f"the chain stopped at #{m}"} for q in st["queue"]]
        st["queue"] = []
    write(cs.path_of(cwd, n), st)
    flight(os.path.join(cs.folder(cwd), cs.MANIFEST), n, None)
    print(f"→ Chain: #{m} {outcome}{' — ' + note if note else ''} ({cs.ran(st)} of at most {cs.MAX_ISSUES} issues, {len(st['queue'])} waiting)")
    return 0


def cmd_check(a):
    st = cs.holding(a["--cwd"], a["--issue"])
    if st is None:
        raise Stop(f"no chain runs #{a['--issue']} here: --in-chain is what /idd-all gives to the issues of its own chain; run /idd-all #{a['--issue']}")
    on = git(a["--cwd"], "branch", "--show-current")
    if on != st["branch"]:
        raise Stop(f"the clone is on {on or 'no branch'}, and the chain of #{st['root']} is on {st['branch']}")
    fields = {"root": st["root"], "before": st["in_flight"]["before"], "branch": st["branch"]}
    print(fields[a["--field"]] if "--field" in a else f"→ Chain: #{a['--issue']} runs in the chain of #{st['root']}, on {st['branch']}, from {fields['before'][:7]}")
    return 0


def cmd_report(a):
    """chain: whether issues beside the root were run · epic · refs: the issues of the Refs line · why: what keeps it from
    being a chain that passed, '' when nothing does · members, left_out, waiting · table: Markdown for the pull request."""
    try:
        st = cs.read(a["--cwd"], a["--issue"])
    except cs.Unusable as exc:   # never read as "no chain": the text of the pull request must not promise a merge
        print(json.dumps({"chain": True, "epic": False, "refs": f"#{a['--issue']}", "why": str(exc), "members": [], "left_out": [], "table": ""}))
        return 0
    if st is None:
        print(json.dumps({"chain": False, "epic": False, "refs": f"#{a['--issue']}", "why": "", "members": [], "left_out": [], "table": ""}))
        return 0
    rows = ["| Issue | From | Kind | Outcome | Commits |", "|---|---|---|---|---|"]
    rows += [] if st["epic"] else [f"| #{st['root']} | — | the issue of this run | verified | up to {(st['members'] or [{'before': ''}])[0]['before'][:7]} |"]
    rows += [f"| #{m['issue']} | #{m['parent']} | {m['kind']} | {m['outcome']} | {m['before'][:7]}..{m['after'][:7]} |" for m in st["members"]]
    print(json.dumps({"chain": cs.active(st), "epic": st["epic"], "refs": " ".join(f"#{i}" for i in cs.issues(st)),
                      "why": cs.why_not(st) if cs.active(st) else "", "members": st["members"], "left_out": st["left_out"],
                      "table": "\n".join(rows) if cs.active(st) else ""}, ensure_ascii=False))
    return 0


COMMANDS = {
    "epic": (cmd_epic, {"--cwd", "--repo", "--issue", "--no-chain"}, {"--in-chain", "--rest"}),
    "start": (cmd_start, {"--cwd", "--repo", "--issue", "--no-chain"}, set()),
    "next": (cmd_next, {"--cwd", "--repo", "--issue"}, set()),
    "record": (cmd_record, {"--cwd", "--repo", "--issue", "--member", "--security-left"}, set()),
    "check": (cmd_check, {"--cwd", "--issue"}, {"--field"}),
    "report": (cmd_report, {"--cwd", "--issue"}, set()),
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
              "--no-chain": "yes|no", "--in-chain": "yes|no", "--rest": "yes|no", "--security-left": "yes|no|unknown"}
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
