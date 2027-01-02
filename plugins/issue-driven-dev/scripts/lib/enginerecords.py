"""enginerecords.py — what the workflow engine saved of a run, and whether a round can be gone on with (#417).

From 2.26.0 on, each seat of parallel-ai-agents writes down what it finds while it works, one file for each seat, in the folder
it is given; the format is in that plugin's references/checkpoint-protocol.md. Every seat can write into the round's directory,
so what stands there is data: it is shown on the terminal and never posted, and a round is gone on with only when its inputs are
those of the round that was just prepared.
"""
import json
import os
import re
import time

FOLDER = "pai-checkpoint"
CONTEXT, DA_FOCUS = "engine-context.md", "engine-da-focus.md"   # the two inputs of the engine that no other file of a round holds
STOPPED = "engine-stopped"   # the run of this round is over: the next one may go on with it
TAKEN = "engine-taken"       # … and since then another session goes on with it
BUSY = 60                    # minutes without a new record after which a run without the mark counts as over
SEVERITIES = ("CRITICAL", "HIGH", "MEDIUM", "LOW", "INFO")
SIZE_MAX, LINE_MAX = 5_000_000, 300
# What the seats read, and what it is called when it is not the same in two rounds
INPUTS = {"diff.patch": "the diff", "history.json": "the commits under review", "context.md": "the text of the issue",
          "settled.md": "the earlier rounds and decisions", "ew-block.md": "the writes outside the diff",
          "spec-block.md": "the spec checks", CONTEXT: "the context of the reviewers, with the list of attachments",
          DA_FOCUS: "what the devil's advocate is told"}
NEEDED = ("diff.patch", "history.json", "context.md", CONTEXT, DA_FOCUS)   # no round goes to the engine without them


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


def told(x):
    """The lines `partial` prints for one seat."""
    state = "finished" if x["done"] else "not finished" if records(x) else "started, nothing saved yet"
    out = [f"{shown(x['name'])} — {state}: {len(x['findings'])} finding(s), {x['checked']} point(s) checked without one"
           + (f"; {x['bad']} unreadable line(s) skipped" if x["bad"] else "")]
    return out + [f"  {severity}: {shown(title)}" + (f" ({shown(place)})" if place else "") for severity, title, place in x["findings"]]


def plain(d, name):
    """An input of the round at `d` without what is another one in every round: the random marks, numbered by where they first
    stand, and the name of the directory. None when the file is not there."""
    path = os.path.join(d, name)
    if not os.path.isfile(path):
        return None
    with open(path, "rb") as fh:
        raw = fh.read()
    if name == "diff.patch":
        return raw
    text, marks = raw.decode("utf-8", "surrogateescape"), {}
    if name == "history.json":
        try:
            got = json.loads(text)
            return got["base"], got["head"]
        except (ValueError, KeyError, TypeError):
            return None
    text = re.sub(r"_[0-9a-f]{24}(?![0-9a-f])", lambda m: f"_#{marks.setdefault(m.group(0), len(marks))}", text)
    return text.replace(os.path.basename(d), "<round>")


def difference(old, new):
    """The first input that is not the same in both rounds, in words; None when they are all the same."""
    rules = sorted({n for d in (old, new) for n in os.listdir(d) if re.fullmatch(r"rules_[a-z-]+\.md", n)})
    for name in [*INPUTS, *rules]:
        if plain(old, name) != plain(new, name):
            return f"{INPUTS.get(name, 'the review rules')} ({name}) is not the same"
    return None


def quiet_for(d):
    """Minutes since a run of the round last wrote something, or None when the round has the mark that its run is over."""
    if os.path.lexists(os.path.join(d, STOPPED)):
        return None
    place, taken = folder(d), os.path.join(d, TAKEN)
    paths = [place, *(os.path.join(place, n) for n in os.listdir(place))] if place else []
    stamps = [os.lstat(p).st_mtime for p in [*paths, taken] if os.path.lexists(p)]
    return max(0, int((time.time() - max(stamps, default=0)) // 60))
