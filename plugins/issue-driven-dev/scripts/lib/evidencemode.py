"""evidencemode.py — which standard of evidence an issue is held to, and what satisfies it (#625).

The text is references/evidence-modes.md: the two modes, the five kinds of source and how each is written, the table
`### Unsourced claims`, and what each skill does. This module is the judgement, shared by scripts/evidence.py (the
command of the skills), close-stage.py (the check before a merge), verify-round.py (the reviewer seat) and
diagnosis-resume.py (the digest of the body).

    resolve(flag, repo, number, cwd, labels)   (mode, the place that named it)
    table(plain) / unsettled(row)              the rows of `### Unsourced claims`, and why one of them is not settled
    pointers(text, cwd)                        every pointer of a text, each `ok`, `broken` or `open it`
"""
import datetime
import importlib.util
import json
import os
import re
import subprocess
import sys
from functools import lru_cache

LIB = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, LIB)
import gh_rest  # noqa: E402
import mainworktree  # noqa: E402
import workdirs  # noqa: E402

MODES = ("credible", "sourced")   # a closed list, and the first one is the default
KEY, KEY_WORDS = "evidence_mode", ("evidencemode",)   # a key whose letters are these is this field, misspelt or not
PREFIX = "evidence:"
LABEL = PREFIX + "sourced"
STATUSES = ("open", "sourced", "withdrawn")   # a closed list: what a row of the table can say
COLUMNS = ("claim", "status")                 # without these two a table cannot be read
REFERENCE = "references/evidence-modes.md"


class Refused(Exception):
    """code 2: a value that is not one of the two, or a field in a place nothing reads. 3: a place that cannot be read."""
    def __init__(self, code, why):
        super().__init__(why)
        self.code = code


@lru_cache(maxsize=None)
def script(name):
    """Another script of the plugin as a module: its reading of a table or of a folder is the only one."""
    spec = importlib.util.spec_from_file_location("idd_" + name.replace("-", "_"), os.path.join(os.path.dirname(LIB), name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# ---- the mode

def valid(value, where):
    if value not in MODES:
        raise Refused(2, f"{where} is {value!r}; the valid values are {' and '.join(MODES)}")
    return value


def read_issue(repo, number):
    """(the names of the labels, the body) of the issue."""
    try:
        host, name = gh_rest.split_repo(repo)
        r = gh_rest.run_gh(["api", f"repos/{name}/issues/{number}"] + (["--hostname", host] if host else []))
        if r.returncode != 0:
            raise ValueError(((r.stderr or "").strip().splitlines() or [f"gh exited {r.returncode}"])[0])
        issue = json.loads(r.stdout)
        return [label["name"] for label in issue["labels"]], issue["body"] or ""
    except (gh_rest.GhError, ValueError, KeyError, TypeError) as exc:
        raise Refused(3, f"#{number} could not be read, so it is not known which evidence mode it has: {exc}")


def label_asks(names):
    """Whether a label asks for `sourced`. GitHub compares label names without regard to case."""
    for name in names:
        if name.lower().startswith(PREFIX) and name.lower() != LABEL:
            print(f"ℹ evidence: the label {name} has no meaning; only {LABEL} has one", file=sys.stderr)
    return LABEL in [name.lower() for name in names]


def own_env():
    """The environment for what asks about a folder: a GIT_DIR of the caller names another repository (#667, #675)."""
    return {k: v for k, v in os.environ.items() if k not in workdirs.GIT_ENV_DROPPED}


def mode_in(cwd, repo):
    """evidence_mode of the configuration in effect in `cwd`, or None. The entry of the repository in candidates wins over
    the top."""
    p = subprocess.run(["bash", os.path.join(os.path.dirname(LIB), "find-idd-config.sh"), "path", "--cwd", cwd],
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=own_env())
    said = p.stderr.decode("utf-8", "replace")
    if p.returncode not in (0, 1):
        raise Refused(3, f"the IDD configuration could not be read, so the mode is not known: {said.strip()}")
    for old in re.findall(r"^ℹ (.*/issue-driven-dev\.local\.md) is the legacy form", said, re.M):
        try:
            with open(old, encoding="utf-8", errors="replace") as fh:
                named = re.search(r"(?m)^\s*[\"']?evidence[_-]?mode\b", fh.read(), re.I)
        except OSError as exc:
            raise Refused(3, f"{old} could not be read ({type(exc).__name__})")
        if named:
            raise Refused(2, f"{KEY} is not read from {old}: write it in .claude/.idd/local.json, as {' or '.join(MODES)}")
    if p.returncode == 1:
        return None
    path = p.stdout.decode("utf-8", "surrogateescape").rstrip("\n")
    try:
        with open(path, encoding="utf-8-sig") as fh:
            conf = json.load(fh)
        for key, read, _ in script("attach-upload").key_places(conf, KEY_WORDS):
            if key != KEY or not read:
                raise Refused(2, f"nothing reads the key {key!r} where it stands in {path}: the field is {KEY!r}, at the top or "
                                 f"in an entry of candidates, and is {' or '.join(MODES)}")
        wanted = "/".join(repo.lower().split("/")[-2:])
        entry = next((c for c in conf.get("candidates") or [] if KEY in c
                      and "/".join(str(c.get("github_repo", "")).lower().split("/")[-2:]) == wanted), conf)
        return valid(entry[KEY], f"{KEY} in {path}") if KEY in entry else None
    except (OSError, ValueError, AttributeError, TypeError) as exc:
        raise Refused(3, f"the IDD configuration {path} could not be read ({type(exc).__name__})")


def config_mode(cwd, repo):
    """evidence_mode of the configuration, or None. The main folder a worktree or a clone of ours was made from is asked
    as well (#420), and `sourced` in either of the two counts: a branch can bring a configuration of its own. A main folder
    that cannot be told (the clone of an older rest run, a folder that moved) is no reason to stop a run that asks for
    nothing: it is like another machine, where the label of the issue names the mode."""
    named = [mode_in(cwd, repo)]
    try:
        for place, _ in script("attach-upload").main_places(cwd):
            named.append(mode_in(place, repo))
    except mainworktree.NoMain as why:
        if "sourced" not in named:
            print(f"ℹ evidence: {KEY} of the main folder is not known, and is taken as not set: {why}", file=sys.stderr)
    return next((m for m in reversed(MODES) if m in named), None)


def resolve(flag=None, repo=None, number=None, cwd=".", labels=None):
    """(mode, `flag`, `label`, `config` or `default`): the first place that names one. `labels` are the names of the labels
    when the caller has read the issue already."""
    if flag:
        return valid(flag, "--evidence"), "flag"
    if number is not None or labels is not None:
        if label_asks(read_issue(repo, number)[0] if labels is None else labels):
            return "sourced", "label"
    mode = config_mode(cwd, repo)
    return (mode, "config") if mode else (MODES[0], "default")


# ---- the table

HEADING = "### Unsourced claims"
HEADING_RE = re.compile(r"^ {0,3}#{1,6}[ \t]+Unsourced claims\b", re.I)   # at any level: a changed heading hides no row
ANY_HEADING = re.compile(r"^ {0,3}#{1,6}(?:[ \t]|$)")
HEADER = "| # | Claim | Why no source yet | Status |\n|---|---|---|---|"
DATED = re.compile(r"[a-z]+ +([0-9]{4}-[0-9]{2}-[0-9]{2})(?![0-9])", re.I)


class Unreadable(Exception):
    """The block has a table that lacks a column or its second line."""


def real_day(text):
    try:
        datetime.date.fromisoformat(text)
    except ValueError:
        return False
    return True


def table(plain):
    """(the lines of the headings of the block, its rows, the lines of its tables) from the lines of a body without line ends.
    A row has line, cells, and the numbers of its columns. A line in a closed code fence is an example; a fence that is
    never closed hides nothing. Raises Unreadable."""
    rows_py = script("clarity-rows")
    hidden, _ = rows_py.fenced(plain)
    heads, inside, runs, run = [], False, [], None
    for k, line in enumerate(plain):
        if k in hidden:
            run = None
        elif ANY_HEADING.match(line):
            inside, run = bool(HEADING_RE.match(line)), None
            heads += [k] if inside else []
        elif inside and rows_py.CELL_BAR.search(line):
            if run is None:
                run = []
                runs.append(run)
            run.append(k)
        else:
            run = None
    rows, drawn = [], []
    for run in runs:
        sep = next((i for i in range(1, len(run)) if all(rows_py.SEPARATOR_CELL.match(c) for c in rows_py.cells_of(plain[run[i]]))), None)
        names = [c.strip("*_` ").lower() for c in rows_py.cells_of(plain[run[sep - 1]])] if sep else []
        if not all(c in names for c in COLUMNS):
            if sep is None and not any(plain[k].lstrip().startswith("|") for k in run):
                continue   # a sentence with a bar in it
            raise Unreadable(f"the table at line {run[0] + 1} of the body cannot be read: it needs a header with the columns "
                             f"{' and '.join(c.capitalize() for c in COLUMNS)}, and the line of dashes below it")
        rows += [{"line": k, "cells": rows_py.cells_of(plain[k]), "claim": names.index("claim"), "status": names.index("status")}
                 for k in run[sep + 1:]]
        drawn += run[sep - 1:]
    return heads, rows, drawn


def without_table(body):
    """The body without the heading and the table of the block, for the digest that says whether an issue asks for something
    new (diagnosis-resume.py): idd-diagnose adds rows after it read the body, and a row that is settled asks for nothing.
    Any other text below the heading stays. A body without the block, or with a table that cannot be read, is returned as
    it is."""
    lines, plain = script("clarity-rows").split_lines(body)
    try:
        heads, _, drawn = table(plain)
    except Unreadable:
        return body
    gone = set(heads + drawn)
    for k in heads + drawn:   # with the blank lines below each, which came with the block
        while k + 1 < len(plain) and not plain[k + 1].strip():
            k += 1
            gone.add(k)
    return "\n".join(x for k, x in enumerate(lines) if k not in gone) if gone else body


def cell(row, name):
    return row["cells"][row[name]] if row[name] < len(row["cells"]) else ""


def unsettled(row):
    """Why the row is not settled, or None. Settled is `sourced <date>: <pointer>` and `withdrawn <date>`, and no more."""
    status = cell(row, "status").strip("*_ ")
    if not status:
        return "has no status"
    word = re.match(r"\w*", status).group(0).lower()
    if word not in STATUSES:
        return f"has a status that is none of {', '.join(STATUSES[:-1])} and {STATUSES[-1]}"
    if word == "open":
        return "is open"
    day = DATED.match(status)
    if not day or not real_day(day.group(1)):
        return f"is {word} without a date (YYYY-MM-DD)"
    if word == "sourced" and not any(form_error(kind, inner) is None for kind, inner, _ in find(status.replace("\\|", "|"))):
        return f"is sourced without a pointer in one of the five forms of {REFERENCE}"
    return None


def open_rows(body):
    """One line for each row of the body that is not settled: what /idd-close and the close stage refuse on."""
    rows_py = script("clarity-rows")
    try:
        _, rows, _ = table(rows_py.split_lines(body)[1])
    except Unreadable as why:
        return [str(why)]
    return [f"row {n} {why}: {rows_py.shown(cell(row, 'claim').replace(chr(92) + '|', '|'), 200)}"
            for n, row, why in ((n, row, unsettled(row)) for n, row in enumerate(rows, 1)) if why]


# ---- the pointers

START = re.compile(r"\[(file|command|document|web|said): ")
DAY = r"(?P<day>[0-9]{4}-[0-9]{2}-[0-9]{2})"
FORMS = {   # closed: the five kinds of the reference, without the bracket and the word in front
    "file": re.compile(r"(?P<path>.*\S)@(?P<commit>[0-9a-f]{7,40}):L(?P<first>[0-9]+)(?:-L?(?P<last>[0-9]+))?"),
    "command": re.compile(r".*\S.*"),
    "document": re.compile(r"(?P<where>.*\S), (?:pp?\. ?[0-9].*|§ ?\S.*)"),
    "web": re.compile(r"(?P<url>https?://\S+), read " + DAY + r", copy: (?P<where>.*\S)"),
    "said": re.compile(r"(?:「.+」|\".+\"), " + DAY),
}
MACHINE = re.compile(r"^(?:[/\\~]|[A-Za-z]:[/\\]|file:)|(?:^|[/\\])\.\.(?:[/\\]|$)")
DOI = re.compile(r"^(?:https?://(?:dx\.)?doi\.org/|doi: ?)?10\.[0-9]{4,}/\S+$", re.I)
ANY_FENCE = re.compile(r"^[ \t>]*(?:`{3,}|~{3,})")


def ends(line, start, stop):
    """Where the pointer that starts at `start` can end: at the bracket that closes it, else at the last one before `stop`
    (a command or a quote can hold a bracket of its own)."""
    depth = 0
    for k in range(start, len(line)):
        depth += {"[": 1, "]": -1}.get(line[k], 0)
        if depth == 0:
            yield k + 1
            break
    last = line.rfind("]", start, stop)
    if last > 0:
        yield last + 1


def find(line):
    """(kind, the text after `kind: ` or None when it never ends, the whole pointer) for every pointer in a line."""
    at = 0
    while True:
        m = START.search(line, at)
        if not m:
            return
        kind, after = m.group(1), START.search(line, m.end())
        tries = list(ends(line, m.start(), after.start() if after else len(line)))
        end = next((e for e in tries if FORMS[kind].fullmatch(line[m.end():e - 1])), tries[0] if tries else None)
        at = end or m.end()
        yield kind, (line[m.end():end - 1] if end else None), line[m.start():end or len(line)]


def form_error(kind, inner):
    """Why a pointer is none as it is written, before anything is opened. None: it has the form of its kind."""
    m = FORMS[kind].fullmatch(inner) if inner is not None else None
    if not m:
        return f"it does not have the form of this kind in {REFERENCE}"
    got = m.groupdict()
    if got.get("day") and not real_day(got["day"]):
        return f"there is no day {got['day']}"
    if got.get("path") and MACHINE.search(got["path"]):
        return "its path is not a path inside the repository"
    if got.get("where") and MACHINE.search(got["where"]):
        return "it is stored at a path of one machine, or out of the repository: give a path inside the repository or an id in a catalogue"
    if kind == "document" and DOI.match(got["where"]):
        return "a DOI says which document it is, not where it is stored"
    return None


def file_error(inner, cwd):
    """Why the lines a file pointer names are not there, or None."""
    got = FORMS["file"].fullmatch(inner).groupdict()
    path, commit, first, last = got["path"], got["commit"], int(got["first"]), int(got["last"] or got["first"])
    span = f"L{got['first']}" + (f"-L{got['last']}" if got["last"] else "")
    if first < 1 or last < first:
        return f"{span} is no range of lines"
    rc, sha, _ = workdirs.git(cwd, "rev-parse", "--verify", "--quiet", commit + "^{commit}")
    if rc != 0 or not sha.startswith(commit):
        return f"this clone has no commit {commit}"
    p = subprocess.run(["git", "-C", cwd, "cat-file", "blob", f"{sha}:{path}"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=own_env())
    if p.returncode != 0:
        return f"there is no file {path} at {commit}"
    count = p.stdout.count(b"\n") + (not p.stdout.endswith(b"\n") and p.stdout != b"")
    return f"the file has {count} lines at {commit}, not {span}" if last > count else None


def output_below(plain, k):
    """Whether a code block comes right below the paragraph of line `k`; a line of HTML (<details>) may stand between."""
    k += 1
    while k < len(plain) and plain[k].strip() and not ANY_FENCE.match(plain[k]):
        k += 1
    while k < len(plain) and (not plain[k].strip() or plain[k].lstrip().startswith("<")):
        k += 1
    return k < len(plain) and bool(ANY_FENCE.match(plain[k]))


def pointers(text, cwd):
    """One dict for each pointer outside code blocks: result, kind, pointer, line, and why when it is broken. `open it` is
    what only a reader can judge. A file that is `ok` has the lines; whether they say what the sentence says is for the
    reader too."""
    rows_py = script("clarity-rows")
    plain = rows_py.split_lines(text)[1]
    hidden, _ = rows_py.fenced(plain)
    out = []
    for k, line in enumerate(plain):
        for kind, inner, whole in find(line) if k not in hidden else ():
            why = form_error(kind, inner)
            if why is None and kind == "file":
                why = file_error(inner, cwd)
            if why is None and kind == "command" and not line.lstrip().startswith("|") and not output_below(plain, k):
                why = "no code block with the output stands right below it"
            out.append({"result": "broken" if why else "ok" if kind == "file" else "open it", "kind": kind, "pointer": whole, "line": k + 1})
            if why:
                out[-1]["why"] = why
    return out
