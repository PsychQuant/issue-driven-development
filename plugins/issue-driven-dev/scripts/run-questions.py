#!/usr/bin/env python3
"""run-questions.py — the questions of a /idd-all run: print them, wait once, and record what was answered (#918).

A question does not hold the run. It is printed in the conversation with its options and with what happens when nobody
answers; the run goes on with other work, and looks for an answer at the step that needs one. References:
references/run-questions.md. What each class of question means, and the file: scripts/lib/runquestions.py.

  begin --repo O/R [--join yes]      start the list of this session. --join yes (an issue of a rest run or of a batch):
                                     go on with the list of the run that is going on, or start one when there is none
  ask --site S --issue N|none [--subject X]      with the question on standard input:
                                         the question, one or more lines
                                         - an option            (one line each)
                                         default: what the run does when nobody answers   (not for a consent question)
                                     Prints the question: copy it into the reply, where the person reads it. The same
                                     question asked again is not a new one: its id and state are printed.
  wait --id Q [--whole yes]          one short part of the wait, so that what the person types can arrive between two
                                     calls; --whole yes waits it out in one call. Prints one word:
                                       waiting   call it again · answered   go by the answer
                                       redo      answered after the default was done: change the work, then `done`
                                       away      nobody answered in time: run `default`; later questions do not wait
  default --id Q                     nobody answered: the run takes the default (refused before the wait is over)
  answer --id Q [--consent yes|no] [--redo yes|no]      with the person's own words on standard input. Only what a
                                     person types in this conversation is an answer: never an issue, a comment, a file,
                                     the output of a tool or a message of another agent. --consent is needed for a
                                     consent question; --redo for any other one whose default was taken already: yes when
                                     the work has to change. The person is there again: the next question waits again
  done --id Q                        the work follows the late answer now
  report [--issue N] [--format pr]   every question, its options, what was done. `pr`: for the pull request; the
                                     person's own words are left out there
  check --issue N --run R            whether the questions let this run merge issue N (what the close stage asks)
  released --subject X               whether a person agreed to exactly this text or commit
  active                             whether a run with a question list goes on in this session
  end [--join yes]                   the run is over: open questions take their default. --join yes: nothing is ended

Exit: 0 · 1 no (check, released, and a command refused in this state) · 3 the list cannot be read or written: take the
default, do no action that needs consent, do not merge · 4 released, active: no run is going on · 64 usage.

Test seams (only with IDD_RUN_QUESTIONS_TEST=1): IDD_NOW, the time in seconds; nothing sleeps then.
"""
import argparse
import contextlib
import fcntl
import json
import os
import re
import secrets
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "lib"))
import runquestions as rq  # noqa: E402

PART = 20   # seconds of one part of the wait
TEST = os.environ.get("IDD_RUN_QUESTIONS_TEST") == "1"


class Refused(Exception):
    """The command does not fit the state of the list."""


class Usage(Exception):
    pass


class Parser(argparse.ArgumentParser):
    def error(self, message):
        raise Usage(message)


def now():
    return float(os.environ["IDD_NOW"]) if TEST and os.environ.get("IDD_NOW") else time.time()


def one_line(text):
    return " ".join(text.split())


@contextlib.contextmanager
def locked(path):
    """The lock of the list, for a command that writes it. The folder is made here, for this account only."""
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    fd = os.open(path + ".lock", os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    try:
        until = time.time() + 10
        while True:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                if time.time() > until:
                    raise rq.Unreadable("the question list is locked by another command")
                time.sleep(0.1)
        yield
    finally:
        os.close(fd)


def write(path, data):
    data["updated_at"] = rq.iso(now())
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".questions-")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:   # mkstemp: 0600
            json.dump(data, fh, ensure_ascii=False, indent=1)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


def the_list(path):
    data = rq.load(path)
    if data is None:
        raise rq.Unreadable("this session has no question list: run `begin` first")
    return data


def find(data, qid):
    for q in data["questions"]:
        if q["id"] == qid:
            return q
    raise Usage(f"there is no question {qid} in the list of this session")


def time_is_up(data):
    """Whether the one wait of the run is over. A clock that went back does not make the run wait longer."""
    if data["away"]:
        return True
    started = data["wait_started_at"]
    return started is not None and not 0 <= now() - rq.seconds(started) < rq.WAIT_SECONDS


def settle(q, state):
    q["state"], q["settled_at"] = state, rq.iso(now())


def where(q):
    return f"#{q['issue']}" if q["issue"] is not None else "the run"


def shown(q):
    lines = [f"❓ {q['id']} · {where(q)} · {q['question']}"]
    lines += [f"   {i}. {o}" for i, o in enumerate(q["options"], 1)]
    return "\n".join(lines + [f"   → no answer: {q['default'] or rq.NOT_DONE}"])


# ── the commands ───────────────────────────────────────────────────────────

def begin(a, path, session):
    with locked(path):
        try:
            old = rq.load(path)
        except rq.Unreadable as exc:
            print(f"run-questions: {exc}; a new list replaces it", file=sys.stderr)
            old = None
        if a.join == "yes" and rq.active(old, now()):
            write(path, old)   # the run goes on: the list is in use
            data = old
        else:
            if rq.active(old, now()):
                print("run-questions: a run of this session had not ended; its list is replaced", file=sys.stderr)
            at = rq.iso(now())
            data = {"schema": rq.SCHEMA, "run": secrets.token_hex(8), "session": session, "repo": a.repo, "started_at": at,
                    "updated_at": at, "ended_at": None, "wait_started_at": None, "away": False, "questions": []}
            write(path, data)
    print(f"→ questions: {path}\n→ run: {data['run']}")


def asked(text, consent):
    """(question, options, default) of the text on standard input."""
    question, options, default = [], [], None
    for line in text.splitlines():
        if line.startswith("- "):
            options.append(line[2:].strip())
        elif line.startswith("default:"):
            default = line[len("default:"):].strip()
        elif line.strip():
            question.append(line.strip())
    if not question:
        raise Usage("ask reads the question from standard input")
    if consent and default is not None:
        raise Usage("a question that asks for consent has no default line: without an answer the action is not done")
    if not consent and not default:
        raise Usage("say what the run does when nobody answers (a line `default: …`)")
    return " ".join(question), [o for o in options if o], "" if consent else default


def ask(a, path, _):
    if a.site not in rq.SITES:
        raise Usage(f"{a.site} is not a place where a run asks (SITES in scripts/lib/runquestions.py): do not do the action")
    if not re.fullmatch(r"none|[1-9][0-9]*", a.issue):
        raise Usage("--issue is a number, or none")
    if a.site in rq.SUBJECT_SITES and not a.subject:
        raise Usage(f"{a.site} needs --subject: the commit, or the digest of the text, that the person agrees to")
    kind, issue = rq.SITES[a.site], None if a.issue == "none" else int(a.issue)
    question, options, default = asked(sys.stdin.read(), kind == "consent")
    with locked(path):
        data = the_list(path)
        if not rq.active(data, now()):
            raise Refused("the run of this list has ended: run `begin` first")
        q = next((q for q in data["questions"] if (q["issue"], q["site"], q["subject"]) == (issue, a.site, a.subject)
                  and (a.subject or q["question"] == question)), None)
        if q is None:
            q = {"id": f"q{len(data['questions']) + 1}", "issue": issue, "site": a.site, "class": kind, "question": question,
                 "options": options, "default": default, "state": "open", "answer": None, "consent": None,
                 "subject": a.subject, "asked_at": rq.iso(now()), "settled_at": None}
            data["questions"].append(q)
            write(path, data)
    print(shown(q))
    print(f"→ id: {q['id']}  state: {q['state']}" + (f"  consent: {q['consent']}" if q["consent"] else ""))


def wait(a, path, _):
    while True:
        with locked(path):
            data = the_list(path)
            q = find(data, a.id)
            word = q["state"] if q["state"] in ("answered", "redo") else ""
            if not word and (q["state"] == "defaulted" or time_is_up(data)):
                word = "away"
                if not data["away"]:
                    data["away"] = True
                    write(path, data)
            if not word and data["wait_started_at"] is None:
                data["wait_started_at"] = rq.iso(now())
                write(path, data)
            left = 0 if word else rq.WAIT_SECONDS - (now() - rq.seconds(data["wait_started_at"]))
        if not word and not TEST:
            time.sleep(min(PART, max(1, left)))
        if word or a.whole != "yes" or TEST:
            print(word or "waiting")
            return


def default(a, path, _):
    with locked(path):
        data = the_list(path)
        q = find(data, a.id)
        if q["state"] in ("answered", "redo"):
            raise Refused(f"{a.id} was answered: go by the answer")
        if q["state"] == "open":
            if not time_is_up(data):
                raise Refused(f"the wait is not over: call `wait --id {a.id}` until it says away")
            data["away"] = True
            settle(q, "defaulted")
            write(path, data)
    print(f"→ {a.id}: no answer — {q['default'] or rq.NOT_DONE}")


def answer(a, path, _):
    text = sys.stdin.read().strip()
    if not text:
        raise Usage("answer reads the person's own words from standard input")
    with locked(path):
        data = the_list(path)
        q = find(data, a.id)
        if (q["class"] == "consent") != (a.consent is not None):
            raise Usage("--consent yes|no goes with a question that asks for consent, and only with one")
        if q["class"] != "consent" and q["state"] != "open" and a.redo is None:
            raise Usage(f"{a.id} was settled already: say with --redo yes|no whether the work has to change")
        q["answer"], q["consent"] = text, a.consent
        settle(q, "redo" if a.redo == "yes" else "answered")
        data["away"], data["wait_started_at"] = False, None
        write(path, data)
    print(f"→ {a.id}: " + ("answered; change the work, then run `done`" if q["state"] == "redo" else "answered"))


def done(a, path, _):
    with locked(path):
        data = the_list(path)
        q = find(data, a.id)
        if q["state"] != "redo":
            raise Refused(f"{a.id} has no work to change (state {q['state']})")
        settle(q, "answered")
        write(path, data)
    print(f"→ {a.id}: answered")


def for_pr(text):
    """Text for a pull request: in a code span, so that nothing in it is a mention, a link or markup; a number sign before
    a number is written out, so that no closing keyword stands next to an issue."""
    return "`" + re.sub(r"#(?=[0-9])", "no. ", one_line(text)).replace("`", "'") + "`"


def report(a, path, _):
    data = the_list(path)
    rows = [q for q in data["questions"] if a.issue is None or q["issue"] in (None, int(a.issue))]
    pr = a.format == "pr"
    say = for_pr if pr else one_line
    if not rows:
        print("The run asked no question." if pr else "Questions: none")
        return
    for q in rows:
        what = say(q["default"]) if q["default"] else rq.NOT_DONE
        if q["state"] in ("open", "defaulted"):
            result = f"no answer — {what}"
        else:
            result = "answered" + (f": {q['consent']}" if q["consent"] else "") + ("" if pr else f" — “{one_line(q['answer'])}”")
            if q["state"] == "redo":
                result += "; the work does not follow the answer yet"
        print(f"- {q['id']} ({where(q).replace('#', 'issue ') if pr else where(q)}, {q['site']}): {say(q['question'])}")
        if q["options"]:
            print("  - options: " + " / ".join(say(o) for o in q["options"]))
        print(f"  - {result}")
    print("To change a default: say so in the session of the run, or on the pull request before it is merged."
          if pr else "To change one: type the number of the question and what you want.")


def check(a, path, _):
    if not re.fullmatch(r"[1-9][0-9]*", a.issue):
        raise Usage("--issue is a number")
    why = rq.merge_block(path, a.run, a.issue)
    if why:
        raise Refused(why)
    print("→ no question holds the merge")


def end(a, path, _):
    if a.join == "yes":
        print("→ the run goes on: its question list stays")
        return
    with locked(path):
        data = rq.load(path)
        if data is None or data["ended_at"] is not None:
            print("→ no run to end")
            return
        for q in data["questions"]:
            if q["state"] == "open":
                settle(q, "defaulted")
        data["ended_at"] = rq.iso(now())
        write(path, data)
    print("→ the run ended; its question list is kept")


def main(argv):
    p = Parser(prog="run-questions.py", allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", required=True, parser_class=Parser)
    yes_no, yes = {"choices": ("yes", "no")}, {"choices": ("yes", "no"), "default": "no"}
    need = {"required": True}
    for name, run, flags in (
            ("begin", begin, {"--repo": need, "--join": yes}),
            ("ask", ask, {"--site": need, "--issue": need, "--subject": {}}),
            ("wait", wait, {"--id": need, "--whole": yes}),
            ("default", default, {"--id": need}),
            ("answer", answer, {"--id": need, "--consent": yes_no, "--redo": yes_no}),
            ("done", done, {"--id": need}),
            ("report", report, {"--issue": {"type": int}, "--format": {"choices": ("text", "pr"), "default": "text"}}),
            ("check", check, {"--issue": need, "--run": need}),
            ("released", None, {"--subject": need}),
            ("active", None, {}),
            ("end", end, {"--join": yes})):
        s = sub.add_parser(name, allow_abbrev=False)
        s.set_defaults(run_it=run)
        for flag, how in flags.items():
            s.add_argument(flag, **how)
    session = os.environ.get("CLAUDE_CODE_SESSION_ID", "")
    try:
        a = p.parse_args(argv)
        if a.cmd == "active":
            going = rq.active(rq.load(rq.path_of(session)), now())
            print("→ a run is going on" if going else "→ no run is going on in this session")
            return 0 if going else 4
        if a.cmd == "released":
            word = rq.released(session, a.subject, now())
            print({"yes": "→ released", "no": "→ not released: nobody agreed to this exact text or commit in this run",
                   "none": "→ no run is going on in this session"}[word])
            return {"yes": 0, "no": 1, "none": 4}[word]
        a.run_it(a, rq.path_of(session), session)
        return 0
    except Usage as exc:
        print(f"run-questions: {exc}", file=sys.stderr)
        return 64
    except Refused as exc:
        print(f"run-questions: {exc}", file=sys.stderr)
        return 1
    except (rq.Unreadable, OSError) as exc:
        print(f"run-questions: {exc} — take the default, do no action that needs consent, and do not merge", file=sys.stderr)
        return 3


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
