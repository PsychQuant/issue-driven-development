"""runquestions.py — the question list of a run: what it holds, where it is, and what an unanswered question means (#918).

A /idd-all run prints its questions and goes on. The list is the record: one file per Claude Code session, outside
every clone, because some questions come before the clone or the issue number is known. Written by
scripts/run-questions.py only. Read by the close stage (merge_block), by the cloud gates (released) and by
hooks/run-question-guard.py (active). Every reader goes by this module.

What cannot be read counts as not answered: no merge, and no action that needs a person's consent.
"""
import json
import os
import re
import stat
import time
from datetime import datetime, timezone

SCHEMA = 1
WAIT_SECONDS = 120        # how long a run waits for an answer, once (the maintainer's decision of 2027-01-01)
FRESH = 24 * 3600         # the life of the unattended marker: a list nobody wrote to for longer guards nothing
SESSION_RE = re.compile(r"[A-Za-z0-9_-]{1,128}")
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
SUBJECT_SITES = ("cloud-post", "cloud-push", "pr-check")


class Unreadable(Exception):
    """The list cannot be read, or what is there is not one."""


def iso(at):
    return datetime.fromtimestamp(at, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def seconds(text):
    return datetime.strptime(text, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).timestamp()


def folder():
    return os.environ.get("IDD_RUNS_DIR") or os.path.join(os.path.expanduser("~"), ".claude", ".idd", "runs")


def path_of(session):
    """The file of a session; Unreadable when the session has no usable name."""
    if not isinstance(session, str) or not SESSION_RE.fullmatch(session):
        raise Unreadable("the session has no id (CLAUDE_CODE_SESSION_ID)")
    return os.path.join(folder(), session + ".json")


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


def load(path):
    """The list at the path, None when nothing is there; Unreadable for anything else, a list of another version included."""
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
    if not (isinstance(data, dict) and data.get("schema") == SCHEMA and _text(data.get("run"), empty=False)
            and _text(data.get("session"), empty=False) and isinstance(data.get("away"), bool)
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


def released(session, subject, now=None):
    """Whether a person agreed to the exact thing `subject` names in the run of this session: yes, no, or none when no run
    goes on. Unreadable when that cannot be told."""
    data = load(path_of(session))
    if not active(data, now):
        return "none"
    said = [q["consent"] for q in data["questions"] if q["class"] == "consent" and q["state"] == "answered" and q["subject"] == subject]
    return "yes" if subject and "yes" in said and "no" not in said else "no"
