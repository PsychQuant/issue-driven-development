"""chainstate.py — the state of the chain of one /idd-all run (#457): where it is, and what it says.

/idd-all #N solves the issues its run derived, and the children of an epic, on the branch of #N and in its pull request.
scripts/chain-queue.py is the only writer. close-stage.py reads the state before it merges, keeps what a sub-run recorded
while the chain goes on, and removes the files of the chain together with the run of #N.

The files, all in <clone>/.claude/.idd/state/:
  idd-all-chain-<N>.json          the chain of root #N (fields: see new())
  chain-spawned-issues.json       the spawn manifest (references/spawn-manifest.md), there while issues may still join
  idd-all-run-<M>.json, …         the run of each member, made by /idd-all #M --in-chain
Every step reads the state from disk: nothing of a chain lives in a shell variable, and a compacted session goes on.
"""

import json
import os
import re
import time

STATE_REL = os.path.join(".claude", ".idd", "state")
MANIFEST = "chain-spawned-issues.json"
MAX_ISSUES = 10   # the hard limit (#457, 2026-12-17): the issues one chain runs, its root counted, an epic not
MAX_DEPTH = 3     # a derived issue is one level below the issue whose run filed it; a child of an epic is at level 1
DERIVED = ("sister-bug", "follow-up-finding", "tangential", "sister-concern")   # the kinds that join; upstream-tracking never does
OUTCOMES = ("verified", "meeting", "open", "failed")   # scripts/chain-outcome.sh
SHA_RE = re.compile(r"^[0-9a-f]{40}$")


class Unusable(Exception):
    """The state is there and cannot be used. Nobody may read that as "no chain"."""


def folder(cwd):
    """The state folder; Unusable when a part of it is a symbolic link (the rule of close-stage.py)."""
    path = os.path.realpath(cwd)
    for part in (".claude", ".idd", "state"):
        path = os.path.join(path, part)
        if os.path.islink(path):
            raise Unusable(f"{path} is a symbolic link")
    return path


def path_of(cwd, n):
    return os.path.join(folder(cwd), f"idd-all-chain-{int(n)}.json")


def new(repo, root, run_id, branch, epic):
    return {"schema": 1, "repo": repo, "root": int(root), "run_id": run_id, "branch": branch,
            "epic": bool(epic),      # the root is an epic: it is not implemented or verified, its children are
            "epics": [],             # [{issue, since, read}]: every epic whose list was read (read: in this run); its people count as those of an issue
            "root_to": "",           # the commit up to which the verify of the root reaches: HEAD when the chain began
            "queue": [],             # [{issue, parent, depth, kind, since}], the next one first
            "seen": [int(root)],     # every issue that was queued, run or left out once
            "absorbed": 0,           # entries of the manifest that were read
            "begun": False, "done": False, "halted": "",
            "in_flight": None,       # the entry of the queue, with before (where its verify begins) and from (HEAD when it was given out)
            "members": [],           # in the order they ran: the same, with after, outcome, phase, note, body and ranges: [from, to] of
                                     # the commits its own runs made; more than one when a later run of the root took it up again
            "left_out": []}          # [{issue, parent, why}]: filed, and not solved here


def read(cwd, n):
    """The chain of root n, or None when there is none."""
    path = path_of(cwd, n)
    if os.path.islink(path):
        raise Unusable(f"{path} is a symbolic link")
    try:
        with open(path, encoding="utf-8") as fh:
            st = json.load(fh)
    except FileNotFoundError:
        return None
    except (OSError, ValueError) as exc:
        raise Unusable(f"{path} cannot be read ({exc.__class__.__name__})")
    want = new("", 0, "", "", False)
    if not isinstance(st, dict) or st.get("schema") != 1 or st.get("root") != int(n) \
            or any(k not in st or (v is not None and not isinstance(st[k], type(v))) for k, v in want.items() if k != "run_id") \
            or any(not good(m) for m in st["members"]) or (st["in_flight"] is not None and not in_order(st["in_flight"])):
        raise Unusable(f"{path} is not a chain state this version wrote")
    return st


def in_order(m):
    return isinstance(m, dict) and isinstance(m.get("issue"), int) and bool(SHA_RE.match(str(m.get("before"))))


def good(m):
    return in_order(m) and bool(SHA_RE.match(str(m.get("after")))) and m.get("outcome") in OUTCOMES \
        and isinstance(m.get("ranges"), list) and all(isinstance(r, list) and len(r) == 2 for r in m["ranges"])


def holds(st):
    """Whether a later run of the root has something to take up: issues it ran, or issues that waited for their turn."""
    return bool(st) and bool(st["members"] or st["in_flight"] or st["queue"] or any(x.get("waiting") for x in st["left_out"]))


def worked(m):
    """Whether the runs of this member made a commit."""
    return any(a != b for a, b in m["ranges"])


def ran(st):
    """How many issues the chain ran or runs: the count MAX_ISSUES is about."""
    beside = {m["issue"] for m in st["members"]} | ({st["in_flight"]["issue"]} if st["in_flight"] else set())
    return (0 if st["epic"] else 1) + len(beside)


def active(st):
    """Whether the run is a chain: an issue joined it, its root is an epic, or nobody knows yet, because the chain is on and
    did not end. Only a chain that ended without an issue is a run like one without a chain."""
    return bool(st) and bool(st["epic"] or st["members"] or st["in_flight"] or not st["done"])


def why_not(st):
    """Why the chain is not one that passed, from its own record; '' when every issue it ran is verified. What GitHub
    says now is asked by close-stage.py on top of this."""
    if st["in_flight"]:
        return f"the run of #{st['in_flight']['issue']} did not end"
    if st["halted"]:
        return st["halted"]
    if not st["done"]:
        return "the chain did not end: issues may still be waiting in its queue"
    if st["epic"] and not st["members"]:
        return "no child of the epic was solved"
    read = [e["issue"] for e in st["epics"] if e.get("read")]
    lost = [m for m in st["members"] if m["kind"] == "child" and m["parent"] not in read]
    if lost:   # a run took them over from an earlier one, and did not read again that they still belong to the epic
        return ", ".join(f"#{m['issue']} came from the list of #{m['parent']}" for m in lost) + \
            ", which this run did not read as an open epic of its chain: a person decides"
    bad = [f"#{m['issue']} ended as {m['outcome']}" for m in st["members"] if m["outcome"] != "verified"]
    return ", ".join(bad)


def issues(st):
    """The issues whose work is on the branch, in the order they ran: the root unless it is an epic, and every member that
    made a commit and is no meeting."""
    return ([] if st["epic"] else [st["root"]]) + [m["issue"] for m in st["members"] if m["outcome"] != "meeting" and worked(m)]


def chains(cwd):
    """Every usable chain state at cwd."""
    d, out = folder(cwd), []
    names = sorted(os.listdir(d)) if os.path.isdir(d) else []
    for name in names:
        m = re.match(r"^idd-all-chain-([0-9]+)\.json$", name)
        if m:
            try:
                out.append(read(cwd, m.group(1)))
            except Unusable:
                pass
    return [st for st in out if st]


def run_id_of(cwd, n):
    """The run_id in the run record of issue n, '' when there is none that can be read."""
    try:
        with open(os.path.join(folder(cwd), f"idd-all-run-{int(n)}.json"), encoding="utf-8") as fh:
            return str(json.load(fh).get("run_id") or "")
    except (OSError, ValueError, AttributeError):
        return ""


def holding(cwd, issue, branch=None):
    """The chain that runs the issue now, or None. The state of a chain whose root has no run with its run_id any more is a
    leftover and never an answer. Of several, the one on `branch`."""
    found = [st for st in chains(cwd) if st["in_flight"] and st["in_flight"]["issue"] == int(issue)
             and st["run_id"] and run_id_of(cwd, st["root"]) == st["run_id"]]
    return next((st for st in found if st["branch"] == branch), found[0] if found else None)


LIVE_SECONDS = 24 * 3600   # a chain nobody touched for so long is over, as a run is for the close stage


def live_elsewhere(cwd, n):
    """The root of another chain that the spawn manifest at cwd belongs to and that has not ended, or None."""
    path = os.path.join(folder(cwd), MANIFEST)
    try:
        with open(path, encoding="utf-8") as fh:
            root = json.load(fh)["root_issues"][0]
        st = read(cwd, root) if root != int(n) else None
    except (OSError, ValueError, LookupError, TypeError, Unusable):
        return None
    if not st or st["done"] or run_id_of(cwd, root) != st["run_id"]:
        return None
    names = [path, path_of(cwd, root)] + [os.path.join(folder(cwd), f"idd-all-run-{i}.json") for i in
                                          [root] + ([st["in_flight"]["issue"]] if st["in_flight"] else [])]
    touched = max(os.path.getmtime(p) for p in names if os.path.exists(p))
    return root if time.time() - touched < LIVE_SECONDS else None


def manifest_path(cwd, n):
    """The spawn manifest when it is the one of root n, else None."""
    path = os.path.join(folder(cwd), MANIFEST)
    try:
        with open(path, encoding="utf-8") as fh:
            mine = json.load(fh).get("root_issues") == [int(n)]
    except (OSError, ValueError, AttributeError):
        return None
    return path if mine and not os.path.islink(path) else None


def files(cwd, n):
    """The files that go with the run of root n when it is cleaned up: its chain, its manifest, the records of its
    members. A state that cannot be used names no member; it goes too, with the run it belongs to."""
    out, members = [], []
    path = path_of(cwd, n)
    if os.path.lexists(path):
        out.append(path)
        try:
            st = read(cwd, n)
            members = [m["issue"] for m in st["members"]] + ([st["in_flight"]["issue"]] if st["in_flight"] else [])
        except Unusable:
            pass
    spawned = manifest_path(cwd, n)
    if spawned:
        out.append(spawned)
    for m in members:
        run = os.path.join(folder(cwd), f"idd-all-run-{m}.json")
        try:   # only what a sub-run of a chain wrote: a run that names the issue has a record of its own
            with open(run, encoding="utf-8") as fh:
                if json.load(fh).get("in_chain") is not True:
                    continue
        except (OSError, ValueError, AttributeError):
            continue
        out += [p for p in (run, os.path.join(folder(cwd), f"idd-all-gate-{m}.json")) if os.path.lexists(p)]
    return out


def move(cwd, to, n, branch):
    """The run of root n goes on in another clone (close-stage.py handover): its chain goes along, with its manifest and the
    records of its issues, which the merge asks for."""
    if read(cwd, n) is None:
        return
    todo = []
    for path in files(cwd, n):
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
        if isinstance(data, dict) and "branch" in data:
            data["branch"] = branch
        todo.append((path, os.path.join(folder(to), os.path.basename(path)), data))
    for _, new_place, data in todo:
        with open(new_place, "w", encoding="utf-8") as fh:
            json.dump(data, fh, ensure_ascii=False, indent=1)
    for old_place, _, _ in todo:
        os.unlink(old_place)
