"""enginerecords.py — what the workflow engine saved of a run, and whether a round can be gone on with (#417).

From 2.26.0 on, each seat of parallel-ai-agents writes down what it finds while it works, one file for each seat, in the folder
it is given; the format is in that plugin's references/checkpoint-protocol.md. Every seat can write into the round's directory,
so what stands there is data: it is shown on the terminal and never posted. A round is gone on with only when what its seats could
read is what those of the round just prepared can read: what IDD gives them is compared, and the checkout held nothing else.
"""
import json
import os
import re

from reviewrules import SEATS

FOLDER = "pai-checkpoint"
CONTEXT, DA_FOCUS = "engine-context.md", "engine-da-focus.md"   # the two inputs of the engine that no other file of a round holds
HISTORY = "history.json"     # the commits under review, and whether they are all there was to read; a review of files has none
STOPPED = "engine-stopped"   # the run of this round is over: the next one may go on with it
BUSY = 60                    # minutes without a change in a round after which it counts as over without that mark
SEVERITIES = ("CRITICAL", "HIGH", "MEDIUM", "LOW", "INFO")
SIZE_MAX, LINE_MAX = 5_000_000, 300
# What the seats read, and what it is called when it is not the same in two rounds
INPUTS = {"diff.patch": "the diff", HISTORY: "the commits under review or the earlier rounds", "context.md": "the text of the issue",
          "settled.md": "the earlier rounds and decisions", "ew-block.md": "the writes outside the diff",
          "spec-block.md": "the spec checks", CONTEXT: "the context of the reviewers, with the attachments",
          DA_FOCUS: "what the devil's advocate is told", **{f"rules_{seat}.md": "the review rules" for seat in SEATS}}
NEEDED = ("diff.patch", HISTORY, "context.md", CONTEXT, DA_FOCUS)


def shown(text):
    """A text of a seat for the terminal: on one line, and no character that moves the cursor or turns the text around."""
    text = "".join(c if c.isprintable() else c.encode("unicode_escape").decode("ascii") for c in str(text))
    return text if len(text) <= LINE_MAX else text[:LINE_MAX - 1] + "…"


def folder(d):
    path = os.path.join(d, FOLDER)
    return path if os.path.isdir(path) and not os.path.islink(path) else None


def seat(path):
    """What one file holds: {name, findings: [(severity, title, place)], checked, runs, done, bad}."""
    with open(path, "rb") as fh:
        raw = fh.read(SIZE_MAX + 1)
    lines = raw[:SIZE_MAX].decode("utf-8", "replace").split("\n")
    got = {"name": os.path.basename(path)[:-len(".partial.jsonl")], "findings": [], "checked": 0, "runs": 0, "done": False,
           "bad": int(len(raw) > SIZE_MAX)}
    for line in lines:
        try:
            x = json.loads(line) if line.strip() else {"kind": "empty"}
            kind = x["kind"]
            if kind == "header":
                got["name"] = str(x["label"])
            elif kind == "finding" and x["severity"] in SEVERITIES and str(x["title"]).strip():
                place = str(x["file"]) + (f":{x['line']}" if x.get("line") else "") if x.get("file") else ""
                got["findings"].append((x["severity"], str(x["title"]), place))
            elif kind in ("checked", "codex-run"):
                got["checked" if kind == "checked" else "runs"] += 1
            elif kind == "done":
                got["done"] = True
            elif kind != "empty":
                raise ValueError
        except (ValueError, KeyError, TypeError, AttributeError, RecursionError):
            got["bad"] += 1
    return got


def seats(d):
    """The seats the engine saved something of, in the order of their names. A file kept of an earlier attempt (`.prev-N`) and a
    link are not read."""
    place = folder(d)
    paths = [os.path.join(place, n) for n in sorted(os.listdir(place)) if n.endswith(".partial.jsonl")] if place else []
    return [seat(p) for p in paths if os.path.isfile(p) and not os.path.islink(p)]


def records(x):
    return len(x["findings"]) + x["checked"] + x["runs"]


def comparable(d):
    """Whether two commits say all that the seats of the round at `d` could read of the repository: `history` found nothing else in
    the checkout but IDD's own files. A seat reads the files there, so else one can have changed without a trace in any input."""
    try:
        with open(os.path.join(d, HISTORY), encoding="utf-8") as fh:
            return json.load(fh)["committed"] is True
    except (OSError, ValueError, KeyError, TypeError, RecursionError):
        return False


def unfinished(d, saved):
    """How many of its seats `saved` the next run goes on with. Only a seat with a lens counts: the engine starts one that had
    finished over, with them the devil's advocate, who reads what they found, and whether Codex runs is decided anew. None once the
    round has the findings of the engine, a report, or that of a seat of the manual fan-out, which would count as one of the next run."""
    over = any(n == "master.md" or n.startswith("findings") for n in os.listdir(d))
    return 0 if over else sum(x["name"].startswith("review:") and records(x) > 0 and not x["done"] for x in saved)


def told(x, d):
    """The lines `partial` prints for one seat of the round at `d`. The seat of Codex saves no findings, only that it was called."""
    state = "finished" if x["done"] else "not finished" if records(x) else "started, nothing saved yet"
    found = (f"its answer is not in these records; when it gave one, it is in {os.path.join(d, 'codex.md')}" if x["name"] == "codex"
             else f"{len(x['findings'])} finding(s), {x['checked']} point(s) checked without one")
    out = [f"{shown(x['name'])} — {state}: {found}" + (f"; {x['bad']} unreadable line(s) skipped" if x["bad"] else "")]
    return out + [f"  {severity}: {shown(title)}" + (f" ({shown(place)})" if place else "") for severity, title, place in x["findings"]]


def pieces(d, name):
    """An input of the round at `d`, cut at what is another text in every round: the name of the directory and the random end of the
    marks IDD put around the text of others. A number stands for each, so that no text anyone wrote can be taken for one. None: not there."""
    path = os.path.join(d, name)
    if not os.path.isfile(path):
        return None
    with open(path, "rb") as fh:
        raw = fh.read()
    if name == "diff.patch":
        return raw
    text, own, mark = raw.decode("utf-8", "surrogateescape"), [os.path.basename(d)], None
    for line in (x.strip(" ") for x in text.split("\n")):   # what stands between two marks is data, whatever it looks like
        if mark:
            mark = None if line == mark + ">>>" else mark
        elif re.fullmatch(r"<<<[A-Z_]+_[0-9a-f]{24}", line):
            mark = line[3:]
            own.append(mark[-24:])
    return [own.index(x) if x in own else x for x in re.split("(" + "|".join(map(re.escape, own)) + ")", text)]


def difference(old, new):
    """Why the seats of the one round can have read something else than those of the other, in words; None when they cannot."""
    for d, which in ((old, "kept"), (new, "new")):
        if not comparable(d):
            return (f"nothing says that the checkout held only the commits under review and IDD's own files when the {which} round was "
                    "prepared, so its seats can have read something else there; `git status` shows what is there now, but not a file "
                    "that git was told to pass over")
    for name, what in INPUTS.items():
        if pieces(old, name) != pieces(new, name):
            return f"{what} ({name}) is not the same"
    return None
