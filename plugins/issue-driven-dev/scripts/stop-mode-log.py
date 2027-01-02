#!/usr/bin/env python3
"""stop-mode-log.py — a record of how each /idd-all verify loop with a stop mode ended (#603, #622).

A finished run leaves nothing to measure otherwise: the per-round counts live only in the run state
(.claude/.idd/state/, read for 24 hours, deleted by the next reset of the same issue) and the run report's
`stop mode:` line is printed to the conversation only. Spec: openspec idd-pr-hitl-modes, "A run with a stop
mode leaves a record of how its verify loop ended" and "The stop-mode record counts every run that started".

  append  --cwd <dir> --repo owner/repo --issue <n> --answer <next's JSON> [--run-id <id>]
          [--gate <JSON> | --gate-file <path>]
          Append one JSON line to the record for a run with a stop mode. With --run-id (the id init printed) the line
          is about that run and no other: `fix`, `end` or `replaced`, as next answered. When another /idd-all has
          taken over the run state on disk by then, or it cannot be read, the line is made from next's answer and the
          run's own start line. The gate's answer is not read.
          A start line of another repository or issue than the call names: says so and writes nothing.
          Without it: only an ending is written, a run another /idd-all replaced (`replaced` in next's or the gate's
          answer, #602) writes nothing, and a gate's answer that cannot be used says so and writes nothing.
          A run without a stop mode, and a run nothing is known of, writes nothing. Exit 0; exit 1 when the line could
          not be written (or the record not read); idd-all Phase 4 only warns then.
  summary [--json] [--hours <n>]
          Per mode: how many runs started, and of these how many ended clean, ended otherwise, or have no recorded
          ending (with how many of them were replaced, or found their run state gone). `clean` is an ending where next found
          nothing left to fix and the newest round's gate result is clean. That leaves out two things: early and
          exhaustive-blocking do not count a LOW finding as one to fix, and a reviewer may not have reported (such a run
          does not merge). The share of clean endings is given of all starts, with the number it can be at most while runs
          have no ending; a run that was broken off is never counted as a failure, and stays in that number. Then, of the
          endings: how many `next` answered merge, rounds per run, the to-fix sequences and the stop reasons. A merge
          answer is not a merged PR: the close stage can still stop the run (#607), so the record says what `next` answered.
          --hours compares runs over the same time: only starts at least n hours old, and only what was recorded within
          n hours of them. Runs without a start are left out then.
          Exit 1 when the record cannot be read.

The lines: `event` is `start` (written by close-stage.py init), `fix`, `end` or `replaced`, and `run_id` names the run.
Of a run's `fix` and `end` lines the last one counts. A line without `event` and `run_id` is from before #622: an ending
without a start, listed apart.

The record file is ~/.claude/.idd/stop-mode-runs.jsonl, or IDD_STOP_LOG. It is outside every repository, so
it never dirties a working tree; it holds repository names and issue numbers of this machine's runs and is
never posted anywhere.

Not derived here: how many findings a round fixed versus newly found (each round's report_id is kept, so it
can be derived from the verify reports), how long a run took, and whether a merged run later needed a follow-up.
"""
import datetime
import importlib.util
import json
import os
import re
import stat
import sys

sys.dont_write_bytecode = True      # before any import from lib/ or close-stage.py: no __pycache__ in the plugin
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import stoplog  # noqa: E402  (where the record is, and how a line is added to it)
from stopmode import MODES, _brief, fixes_blocking_only  # noqa: E402  (one definition of a round's to-fix count)

EVENTS = ("start", "fix", "end", "replaced")
STAMP = "%Y-%m-%dT%H:%M:%SZ"        # every time in the record, UTC


def close_stage():
    """close-stage.py as a module: its run-state reader is the only one (no second parser)."""
    spec = importlib.util.spec_from_file_location("close_stage", os.path.join(HERE, "close-stage.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def now():
    return datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)


def when(text):
    """A time of the record, or None when it is not one."""
    try:
        return datetime.datetime.strptime(text, STAMP)
    except (TypeError, ValueError):
        return None


def usage(msg):
    print(f"stop-mode-log: {msg}", file=sys.stderr)
    return 64


def parse(argv, flags):
    out, i = {}, 0
    while i < len(argv):
        if argv[i] not in flags or argv[i] in out or i + 1 >= len(argv):
            return None
        out[argv[i]] = argv[i + 1]
        i += 2
    return out


def gate_answer(a):
    """The gate's answer, or (None, why) when one was asked for and cannot be used. Neither --gate nor --gate-file:
    a direct call, no gate check ({}). #603 r3: an answer given but empty, unreadable, not a JSON object, or from
    another round than next's cannot tell a replaced run apart, so it is not used."""
    if "--gate-file" in a:
        # #623: only this issue's gate file in its state directory, as a regular file, never through a symbolic link
        shown = json.dumps(a["--gate-file"], ensure_ascii=True)
        cs = close_stage()          # r9: one instance, so the Stop it raises is the one caught below
        try:
            here = cs.state_dir(a["--cwd"])
        except Exception as exc:
            return None, f"the state directory cannot be used ({exc.__class__.__name__})"
        name = f"idd-all-gate-{a['--issue']}.json"
        not_this = f"the gate's answer file {shown} is not this issue's gate file in {json.dumps(here)}"
        if os.path.basename(a["--gate-file"]) != name:
            return None, not_this
        try:
            # #623 r1: open the checked name in the checked directory, not the argument again (after a linked
            # component, `..` leads somewhere else than the string says); without blocking, so a FIFO there cannot
            # hold the open before its type is checked
            try:
                dfd = cs.open_state_dir(a["--cwd"])     # r2: no link anywhere on the way to it
            except Exception as exc:    # r9: the directory changed after the check (a Stop or an OSError)
                return None, f"the state directory cannot be used ({exc.__class__.__name__})"
            try:
                # r3, r4, r6: the directory part, resolved once by the system with every link in it followed (`..`
                # after a link, a missing directory), must be the guarded directory itself: compared by identity
                part = os.path.dirname(a["--gate-file"]) or "."
                try:
                    given = os.stat(part)
                except OSError:
                    return None, f"the gate's answer file {shown} cannot be read"
                mine = os.fstat(dfd)
                if (given.st_dev, given.st_ino) != (mine.st_dev, mine.st_ino):
                    return None, not_this
                fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK,     # r22: open_state_dir has checked both exist
                             dir_fd=dfd)
            finally:
                cs.close_dir(dfd)   # #639: a close that fails only warns, so the answer just opened is read and closed
            try:
                mode = os.fstat(fd).st_mode
            except BaseException:
                os.close(fd)        # r10: fdopen does not own it yet
                raise
            if not stat.S_ISREG(mode):      # before fdopen, which refuses a directory itself
                os.close(fd)
                return None, f"the gate's answer file {shown} is not a regular file"
            with os.fdopen(fd, encoding="utf-8") as fh:
                text = fh.read()
        except (OSError, ValueError):
            return None, f"the gate's answer file {shown} cannot be read"
    elif "--gate" in a:
        text = a["--gate"]
    else:
        return {}, None
    if not text.strip():
        return None, "no gate's answer was given (it is empty)"
    try:
        gate = json.loads(text)
    except ValueError:
        return None, "the gate's answer is not JSON"
    if not isinstance(gate, dict):
        return None, "the gate's answer is not a JSON object"
    return gate, None


def gate_agrees(a, answer):
    """Whether the gate's answer lets an ending be recorded by a call without the run's own id; says why when it cannot be
    used."""
    gate, why = gate_answer(a)
    if gate is None:
        # a missing line is better than one under another run's key; next's answer is not asked again
        print(f"stop-mode-log: {why}; the record is not written (the run goes on as next answered)", file=sys.stderr)
        return False
    if "round" in gate and gate["round"] != answer.get("round"):   # #639: also a next answer that names no round
        theirs = "names no round" if "round" not in answer else f"is from round {shown(answer['round'])}"
        print(f"stop-mode-log: the gate's answer is from round {shown(gate['round'])}, next's {theirs}; "
              "the record is not written", file=sys.stderr)
        return False
    # #603 r1: after a replaced gate, next reads the new run's state and its answer carries no flag
    return not gate.get("replaced")


def started(run_id):
    """What the start line of run `run_id` says about it (stoplog.about), or None when the record has no such line."""
    for rec in read_lines(stoplog.record_path())[0]:
        if rec.get("event") == "start" and rec.get("run_id") == run_id:
            return {k: v for k, v in rec.items() if k != "event"}
    return None


def cmd_append(argv):
    a = parse(argv, ("--cwd", "--repo", "--issue", "--answer", "--run-id", "--gate", "--gate-file"))
    if (a is None or not {"--cwd", "--repo", "--issue", "--answer"} <= set(a) or not a["--issue"].isdigit()
            or not re.fullmatch("[0-9a-f]{16}", a.get("--run-id", "0" * 16)) or {"--gate", "--gate-file"} <= set(a)):
        return usage("append needs --cwd <dir> --repo owner/repo --issue <digits> --answer <json>"
                     " [--run-id <16 hex digits>] [--gate <json> | --gate-file <path>]")
    try:
        answer = json.loads(a["--answer"])
    except ValueError:
        return usage("--answer is not JSON")
    if not isinstance(answer, dict):
        return 0
    run_id = a.get("--run-id")
    event = "replaced" if answer.get("replaced") else "fix" if answer.get("decision") == "fix" else "end"
    # #603 r3: first every case that writes nothing whatever the gate said, silently. Without the run's own id nothing
    # tells which run a fix or a replaced answer belongs to (#602).
    if run_id is None and event != "end":
        return 0
    cs = close_stage()
    try:
        st = cs.read_state(a["--cwd"], a["--repo"], a["--issue"])
    except cs.Stop:
        st = None
    if run_id and st and st.get("run_id") != run_id:
        st = None                                  # #622: another run's by now; nothing of it goes into this run's line
    try:
        run = stoplog.about(st) if st else started(run_id) if run_id else None
    except OSError as exc:
        print(f"stop-mode-log: could not read {stoplog.record_path()}: {exc}", file=sys.stderr)
        return 1
    if run is None or run["mode"] not in MODES:
        return 0                                   # nothing known of the run, or no stop mode: nothing to record
    if (run["repo"], str(run["issue"])) != (a["--repo"], a["--issue"]):     # a start line; read_state has asked the same
        print(f"stop-mode-log: run {run_id} is of issue {shown(run['issue'])} of {shown(run['repo'])} in the record, not of "
              f"issue {a['--issue']} of {shown(a['--repo'])}; the record is not written", file=sys.stderr)
        return 0
    # With the run's own id the gate's answer is not needed: next with the id answered for this run or said `replaced`.
    # And it is gone when it would matter: the init of the other run removes it (#639).
    if run_id is None and not gate_agrees(a, answer):
        return 0
    line = dict({"event": event}, **run)
    if event != "replaced":
        rounds = [_brief(r, fixes_blocking_only(st)) for r in st.get("rounds") or []] if st else answer.get("rounds") or []
        line.update({
            "decision": answer.get("decision"), "next_merge": bool(answer.get("merge")),     # next's answer, not the outcome
            "decided": answer.get("decided", True) is not False, "reason": answer.get("reason"),
            # both: next also stops when the gate result after a clean round cannot be read, when a LOW finding is left and no
            # new report followed, and on a Rejected row; and a sub-run of a chain counts no In-scope fix finding to fix
            "clean": answer.get("to_fix") == 0 and bool(rounds) and rounds[-1].get("status") == "clean",
            "rounds": rounds,
        })
    line["written_at"] = now().strftime(STAMP)
    try:
        stoplog.add(line)
    except OSError as exc:
        print(f"stop-mode-log: could not write {stoplog.record_path()}: {exc}", file=sys.stderr)
        return 1
    return 0


def read_lines(path):
    """The lines init and append wrote, in the order of the file, and how many lines are none of theirs. OSError when the
    record is there and cannot be read."""
    lines, bad = [], 0
    try:
        with stoplog.reading(path) as fh:          # bytes: one line that is not UTF-8 must not stop the rest
            for raw in fh:
                try:
                    rec = json.loads(raw.decode("utf-8"))
                    hash(run_of(rec))
                except (ValueError, KeyError, TypeError, RecursionError):  # UnicodeDecodeError is a ValueError
                    bad += 1
                    continue
                if not well_formed(rec):       # parses, but not a line of theirs
                    bad += 1
                    continue
                lines.append(rec)
    except FileNotFoundError:
        pass
    return lines, bad


def run_of(rec):
    """The run a line is about: its run_id, or repository, issue and start time in a line from before #622."""
    key = (rec["repo"], rec["issue"], rec["created_at"])
    return rec.get("run_id") or key


def well_formed(rec):
    rounds = rec.get("rounds", [])
    return (isinstance(rec, dict) and isinstance(rec.get("mode"), str)
            and rec.get("event", "end") in EVENTS and isinstance(rec.get("run_id"), (str, type(None)))
            and (rec.get("event") != "start" or when(rec["created_at"]) is not None)
            and isinstance(rounds, list) and all(isinstance(r, dict) for r in rounds)
            and (rec.get("reason") is None or isinstance(rec.get("reason"), str)))


def runs_of(lines, span=None):
    """Each run of the record: its `start` line, its `last` fix or end line and its `replaced` line (None: not there).
    With `span`, a line written later than that after the start of its run is left out."""
    runs = {}
    for rec in lines:
        run = runs.setdefault(run_of(rec), {"start": None, "last": None, "replaced": None})
        event = rec.get("event", "end")
        if span is not None and run["start"] and event != "start":
            written = when(rec.get("written_at"))
            if written is None or written - when(run["start"]["created_at"]) > span:
                continue
        run["last" if event in ("fix", "end") else event] = rec
    return list(runs.values())


def shown(value):
    """A value read from a JSON answer as it can be printed: as JSON, with everything but ASCII escaped (#639)."""
    return json.dumps(value, ensure_ascii=True)[:120]


def printable(text):
    """Stored text that cannot drive the terminal: control characters (C0 and C1) are shown escaped."""
    return "".join(c if c.isprintable() else c.encode("unicode_escape").decode("ascii") for c in str(text))


def sequence(rec):
    counts = [r.get("to_fix") for r in rec.get("rounds") or []]
    return " → ".join("?" if c is None else str(c) for c in counts) or "(no round)"


def count_modes(runs):
    """The runs of the record by mode. Of the runs with a start: `clean` + `other_end` + `no_end` = `starts`, `replaced`
    is part of `no_end`, and `clean_at_most` is `clean` with every run of `no_end` that has no `replaced` line: also one that
    was broken off long ago, which nothing here can tell. `no_end_to_fix` is of every run without an ending, with a start or
    without one. `runs` and what follows it is about the endings."""
    modes = {}
    for run in runs:
        start, last = run["start"], run["last"]
        end = last if last and last.get("event", "end") == "end" else None
        m = modes.setdefault((start or last or run["replaced"])["mode"], {
            "starts": 0, "clean": 0, "other_end": 0, "no_end": 0, "replaced": 0, "clean_at_most": 0, "no_end_to_fix": [],
            "without_start": 0, "runs": 0, "next_merge": 0, "rounds": [], "to_fix": [], "reasons": {}})
        if not end:
            m["no_end_to_fix"].append(sequence(last or {}))
        if not start:
            m["without_start"] += 1
        else:
            m["starts"] += 1
            m["no_end" if not end else "clean" if end.get("clean") is True else "other_end"] += 1
            m["replaced"] += 1 if run["replaced"] and not end else 0
            m["clean_at_most"] = m["clean"] + m["no_end"] - m["replaced"]
        if end:
            m["runs"] += 1
            m["next_merge"] += 1 if end.get("next_merge") else 0
            m["rounds"].append(len(end.get("rounds") or []))
            m["to_fix"].append(sequence(end))
            reason = end.get("reason") or "(none)"
            m["reasons"][reason] = m["reasons"].get(reason, 0) + 1
    return modes


def cmd_summary(argv):
    a = parse([x for x in argv if x != "--json"], ("--hours",))
    if a is None or argv.count("--json") > 1 or not re.fullmatch("[1-9][0-9]{0,4}", a.get("--hours", "1")):
        return usage("summary takes an optional --json and an optional --hours <n>")
    path, hours = stoplog.record_path(), int(a["--hours"]) if "--hours" in a else None
    try:
        lines, bad = read_lines(path)
    except OSError as exc:
        print(f"stop-mode-log: could not read {path}: {exc}", file=sys.stderr)
        return 1
    too_recent = 0
    if hours is None:
        runs = runs_of(lines)
    else:       # over the same time for every run: a run that began a moment ago has had no chance to end
        span = datetime.timedelta(hours=hours)
        begun = [r for r in runs_of(lines, span) if r["start"]]
        runs = [r for r in begun if now() - when(r["start"]["created_at"]) >= span]
        too_recent = len(begun) - len(runs)
    modes = count_modes(runs)
    if "--json" in argv:
        out = json.dumps({"record": path, "unreadable_lines": bad, "hours": hours, "too_recent": too_recent, "modes": modes},
                         ensure_ascii=False)
        # #639: json.dumps escapes C0 only; C1, DEL, bidi controls and the like become \u…, which reads back the same
        print("".join(c if c.isprintable() else json.dumps(c)[1:-1] for c in out))
        return 0
    print(f"stop-mode record: {path} ({len(runs)} run(s){f', {bad} unreadable line(s)' if bad else ''})")
    if hours is not None:
        print(f"only starts at least {hours} hour(s) old, and what was recorded within {hours} hour(s) of them; "
              f"{too_recent} more recent start(s) left out")
    for mode in sorted(modes):
        m = modes[mode]
        print(f"{printable(mode)}: {m['starts']} start(s), {m['clean']} ended clean, {m['other_end']} ended otherwise, "
              f"{m['no_end']} without a recorded ending"
              + (f" ({m['replaced']} of them replaced by another run, or its run state gone)" if m["replaced"] else ""))
        if m["clean_at_most"] > m["clean"]:     # said, not guessed: a run without an ending may have ended clean
            print(f"  ended clean: {m['clean']} of {m['starts']} known, at most {m['clean_at_most']} of {m['starts']}")
        elif m["starts"]:
            print(f"  ended clean: {m['clean']} of {m['starts']}")
        if m["without_start"]:
            print(f"  {m['without_start']} run(s) without a recorded start, in none of the numbers above")
        for seq in m["no_end_to_fix"]:
            print(f"  without an ending, to-fix so far {printable(seq)}")
        print(f"  {m['runs']} ending(s), next answered merge in {m['next_merge']}; rounds {m['rounds']}")
        for seq in m["to_fix"]:
            print(f"  to-fix {printable(seq)}")
        for reason, k in sorted(m["reasons"].items(), key=lambda kv: -kv[1]):
            print(f"  stopped {k}×: {printable(reason)}")
    return 0


def main(argv):
    if not argv:
        return usage("append … | summary [--json] [--hours <n>]")
    cmd, rest = argv[0], argv[1:]
    if cmd == "append":
        return cmd_append(rest)
    if cmd == "summary":
        return cmd_summary(rest)
    return usage(f"unknown command {cmd!r}")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
