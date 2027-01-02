"""runquestions.py — the question list of a run: what it holds, where it is, and what an unanswered question means (#918).

A /idd-all run prints its questions and goes on. The list is the record: one file per run, `<session>.<run>.json`, outside
every clone, because some questions come before the clone or the issue number is known. `<session>.json` beside it is the
pointer: which run of that Claude Code session came last. The list of an earlier run stays, so that its close stage can be
run again and an answer after its end has a place. Written by scripts/run-questions.py only. Read by the close stage
(merge_block), by the cloud gates (released) and by hooks/run-question-guard.py (active). Every reader goes by this module.

What cannot be read counts as not answered: no merge, and no action that needs a person's consent.
"""
import json
import os
import re
import stat
import tempfile
import time
from datetime import datetime, timezone

SCHEMA = 1
WAIT_SECONDS = 120        # how long a run waits for an answer, once (the maintainer's decision of 2027-01-01)
FRESH = 24 * 3600         # the life of the unattended marker: a list nobody wrote to for longer guards nothing
SESSION_RE = re.compile(r"[A-Za-z0-9_-]{1,128}")   # no dot: the name of a run comes after one
RUN_RE = re.compile(r"[0-9a-f]{16}")
ID_RE = re.compile(r"q[1-9][0-9]*")
STATES = ("open", "defaulted", "answered", "redo")
NOT_DONE = "the action is not done; the report lists it"

# Where a run asks (a closed list). The class decides what silence means, so it is decided here and never by the caller:
#   intent   go on with the default, and do not merge        flow   go on with the default
#   consent  do not do it
SITES = {
    # what the issue means
    "clarity-row": "intent", "layer-v": "intent", "ambiguity": "intent", "decision-options": "intent",
    # how the run goes on
    "pr-policy": "flow", "batch-overlap": "flow", "codex-quota": "flow", "plan-approval": "flow",
    "spectra-discuss": "flow", "spectra-propose": "flow", "spectra-apply": "flow", "next-step": "flow", "xdist": "flow",
    "verify-scope": "flow", "multi-finding": "flow", "sweep": "flow", "finding-handback": "flow", "follow-up": "flow",
    "residue": "flow",
    # what needs a person to agree
    "existing-work": "consent", "existing-branch": "consent", "ci-command": "consent", "install-spxa": "consent",
    "premise": "consent", "spec-failure": "consent", "cloud-post": "consent", "cloud-push": "consent",
    "pr-check": "consent", "cloud-new-issue": "consent", "pasted-text": "consent", "privacy-redaction": "consent",
    "correction": "consent", "issue-metadata": "consent", "attachment": "consent", "close-warning": "consent",
    "distribution": "consent", "other-action": "consent",
}
# The person agrees to these exact bytes or to this commit: the question names them (--subject), and a change asks again.
RELEASE_SITES = ("cloud-post", "cloud-push", "pr-check")
SUBJECT_SITES = RELEASE_SITES + ("plan-approval",)   # the plan too: a revised plan is another question


class Unreadable(Exception):
    """The list cannot be read, or what is there is not one."""


def iso(at):
    return datetime.fromtimestamp(at, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def seconds(text):
    return datetime.strptime(text, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).timestamp()


def folder():
    return os.environ.get("IDD_RUNS_DIR") or os.path.join(os.path.expanduser("~"), ".claude", ".idd", "runs")


def pointer_of(session):
    """The file that says which run of the session came last; Unreadable when the session has no usable name."""
    if not isinstance(session, str) or not SESSION_RE.fullmatch(session):
        raise Unreadable("the session has no id (CLAUDE_CODE_SESSION_ID)")
    return os.path.join(folder(), session + ".json")


def path_of(session, run):
    """The list of one run of the session."""
    if not RUN_RE.fullmatch(run):
        raise Unreadable("the name of the run is not one that `begin` gives")
    return pointer_of(session)[:-len("json")] + run + ".json"


def path_of_run(session, run):
    """The list of the run, of this session or else of the one that has it: a new session goes on with a rest run."""
    path = path_of(session, run)
    if not os.path.lexists(path) and os.path.isdir(folder()):
        for name in sorted(os.listdir(folder())):
            if name.endswith(f".{run}.json"):
                return os.path.join(folder(), name)
    return path


def last_path(session):
    """The list of the last run of the session; None when the session had none."""
    data = _json(pointer_of(session))
    if data is None:
        return None
    if not (data.get("schema") == SCHEMA and isinstance(data.get("run"), str) and RUN_RE.fullmatch(data["run"])):
        raise Unreadable("the pointer to the question list does not have the shape this version writes")
    return path_of(session, data["run"])


def last(session):
    """The list of the last run of the session; None when the session had none."""
    path = last_path(session)
    if path is None:
        return None
    data = load(path)
    if data is None:
        raise Unreadable("the question list of the last run of this session is gone")
    return data


def paths(session):
    """The list of every run of the session, in no order."""
    start = os.path.basename(pointer_of(session))[:-len("json")]
    try:
        names = os.listdir(folder())
    except FileNotFoundError:
        return []
    except OSError as exc:
        raise Unreadable(f"the folder of the question lists cannot be read ({exc.strerror})")
    return [os.path.join(folder(), n) for n in names
            if n.startswith(start) and n.endswith(".json") and RUN_RE.fullmatch(n[len(start):-len(".json")])]


def failed_mark(session):
    """What `begin` leaves when it could not write a list, so that the cloud gates know of the run from any folder. It is in
    the folder for temporary files: gh-egress.sh and publish-gate.sh post and push nothing when they cannot write there."""
    pointer_of(session)
    return os.path.join(tempfile.gettempdir(), f"idd-run-without-list-{os.getuid()}-{session}")


def began_without_list(session, now=None):
    """Whether the run that goes on could not write its list. `end` takes the mark away; it counts for 24 hours."""
    try:
        return (time.time() if now is None else now) - os.lstat(failed_mark(session)).st_mtime < FRESH
    except FileNotFoundError:
        return False
    except OSError as exc:
        raise Unreadable(f"it cannot be told whether a run goes on without a question list ({exc.strerror})")


def _text(value, empty=True):
    return isinstance(value, str) and (empty or bool(value))


def _time(value, none=True):
    if value is None:
        return none
    try:
        seconds(value)
        return True
    except (TypeError, ValueError):
        return False


def _question_ok(q):
    return (isinstance(q, dict) and isinstance(q.get("id"), str) and bool(ID_RE.fullmatch(q["id"]))
            and (q.get("issue") is None or type(q["issue"]) is int)
            and isinstance(q.get("site"), str) and q["site"] in SITES and q.get("class") == SITES[q["site"]]
            and q.get("state") in STATES and q.get("consent") in (None, "yes", "no")
            and _text(q.get("question"), empty=False) and _text(q.get("default"))
            and isinstance(q.get("options"), list) and all(_text(o) for o in q["options"])
            and (q.get("answer") is None or _text(q["answer"])) and (q.get("subject") is None or _text(q["subject"], empty=False))
            and _time(q.get("asked_at"), none=False) and _time(q.get("settled_at")))


def _json(path):
    """The JSON object at the path, None when nothing is there; Unreadable for anything else."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    except FileNotFoundError:
        return None
    except (OSError, ValueError) as exc:
        raise Unreadable(f"the question list cannot be opened ({getattr(exc, 'strerror', None) or exc})")
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise Unreadable("the question list is not a regular file")
        with os.fdopen(fd, encoding="utf-8", closefd=False) as fh:
            data = json.load(fh)
    except (OSError, ValueError, RecursionError):
        raise Unreadable("the question list is not readable JSON")
    finally:
        os.close(fd)
    if not isinstance(data, dict):
        raise Unreadable("the question list is not a JSON object")
    return data


def load(path):
    """The list at the path, None when nothing is there; Unreadable for anything else, a list of another version included."""
    data = _json(path)
    if data is None:
        return None
    if not (data.get("schema") == SCHEMA and _text(data.get("run"), empty=False)
            and _text(data.get("session"), empty=False) and isinstance(data.get("away"), bool)
            and type(data.get("first")) is int and data["first"] > 0
            and _time(data.get("started_at"), none=False) and _time(data.get("updated_at"), none=False)
            and _time(data.get("ended_at")) and _time(data.get("wait_started_at"))
            and isinstance(data.get("questions"), list) and all(_question_ok(q) for q in data["questions"])
            and len({q["id"] for q in data["questions"]}) == len(data["questions"])):
        raise Unreadable("the question list does not have the shape this version writes")
    return data


def active(data, now=None):
    """Whether the run of this list goes on: not ended, and written to in the last 24 hours."""
    if data is None or data["ended_at"] is not None:
        return False
    return abs((time.time() if now is None else now) - seconds(data["updated_at"])) < FRESH


def merge_block(path, run, issue):
    """Why the run may not merge or push by itself, as far as its questions go; "" when it may. A flow question without an
    answer does not stop it, a consent question only its own action (the maintainer's decision of 2027-01-01)."""
    try:
        data = load(path)
    except Unreadable as exc:
        return f"{exc}, so it cannot be told whether a question of this run waits for a person"
    if data is None:
        return "the question list of this run is gone, so it cannot be told whether a question waits for a person"
    if data["run"] != run:
        return "the question list is the one of another run, so it cannot be told whether a question of this run waits for a person"
    for q in data["questions"]:
        if q["issue"] not in (None, int(issue)):
            continue
        if q["state"] == "redo":
            return f"question {q['id']} ({q['site']}) was answered after the work was done, and the work does not follow the answer yet"
        if q["class"] == "intent" and q["state"] != "answered":
            return f"question {q['id']} ({q['site']}) about what the issue means has no answer: {' '.join(q['question'].split())[:80]}"
    return ""


def _holds(q):
    """Whether this question alone keeps its issue from being merged."""
    return q["state"] == "redo" or (q["class"] == "intent" and q["state"] != "answered")


def later_block(path, session, repo, issue, since):
    """Why a question in another list than the one at `path` holds the merge of the issue; "" when none does. The questions of
    a run can go into another list after its record was made: a new session took a rest run over, or the list was begun again.
    So every list counts, of this session and of any other, that names this repository: a question of it about this issue that
    was asked at `since` or later (the text of a time). A question without a number is none of them: the record
    was made for a known issue. A list written since then that cannot be read holds: it cannot be told what it asks."""
    unknown = "so it cannot be told whether a question about this issue waits for a person"
    if not _time(since, none=False):
        return f"the run record does not say when it was made, {unknown}"
    try:
        names = sorted(os.listdir(folder()))
    except FileNotFoundError:
        return ""
    except OSError as exc:
        return f"the folder of the question lists cannot be read ({exc.strerror}), {unknown}"
    for name in names:
        other, parts = os.path.join(folder(), name), name.split(".")
        if (len(parts) != 3 or parts[2] != "json" or not SESSION_RE.fullmatch(parts[0]) or not RUN_RE.fullmatch(parts[1])
                or os.path.realpath(other) == os.path.realpath(path)):
            continue
        try:
            data = load(other)
        except Unreadable as exc:
            try:
                if os.lstat(other).st_mtime < seconds(since):   # nobody wrote to it since
                    continue
            except OSError:
                pass
            return f"{exc} ({name}), {unknown}"
        if data is None or (isinstance(data.get("repo"), str) and data["repo"].casefold() != repo.casefold()):
            continue
        for q in data["questions"]:
            if q["issue"] == int(issue) and _holds(q) and seconds(q["asked_at"]) >= seconds(since):
                whose = "this session" if parts[0] == session else "another session"
                return (f"question {q['id']} ({q['site']}) in a later question list of {whose} "
                        + ("was answered, and the work does not follow the answer yet" if q["state"] == "redo" else "has no answer"))
    return ""


def released(session, subject, now=None):
    """Whether a person agreed to the exact thing `subject` names: yes, no, or none when no run goes on and no run of this
    session asked about it. Unreadable when that cannot be told. While a run goes on only its own list counts. After it (or
    after 24 hours without a word) the answer of the last run that asked still stands, its silence included: the end of a
    run turns nothing into consent. Every question about the subject has to have a yes."""
    data = last(session)
    going = active(data, now)
    if not going and began_without_list(session, now):
        raise Unreadable("a run goes on whose question list could not be written")
    if going:
        lists = [data]
    else:
        lists = sorted((d for d in map(load, paths(session)) if d), key=lambda d: (d["started_at"], d["first"]), reverse=True)
    for d in lists:
        said = [q for q in d["questions"] if q["site"] in RELEASE_SITES and q["subject"] == subject]
        if said:
            return "yes" if all(q["state"] == "answered" and q["consent"] == "yes" for q in said) else "no"
    return "no" if going else "none"
