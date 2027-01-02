"""evidencemode.py — which standard of evidence an issue is held to, and what satisfies it (#625).

The text is references/evidence-modes.md: the two modes, the five kinds of source and how each is written, the table
`### Unsourced claims`, and what each skill does. This module is the judgement, shared by scripts/evidence.py (the
command of the skills), close-stage.py (the check before a merge), verify-round.py (the reviewer seat) and
diagnosis-resume.py (the digest of the body).

    resolve(flag, repo, number, cwd, labels)   (mode, the place that named it)
    table(plain) / unsettled(status)           the rows of `### Unsourced claims`, and why one of them is not settled
    pointers(text, cwd)                        every pointer of a text, each `ok`, `broken` or `open it`

One rule for all three: what was asked for and cannot be read is said and counts as open, never as `credible` or settled.
So each has one written form, and what resembles it without being it is refused, not passed over.
"""
import collections
import datetime
import difflib
import importlib.util
import ipaddress
import json
import os
import posixpath
import re
import subprocess
import sys
import urllib.parse
from functools import lru_cache

LIB = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, LIB)
import gh_rest  # noqa: E402
import mainworktree  # noqa: E402
import workdirs  # noqa: E402

MODES = ("credible", "sourced")   # a closed list, and the first one is the default
KEY = "evidence_mode"
PREFIX = "evidence:"
LABEL = PREFIX + "sourced"
STATUSES = ("open", "sourced", "withdrawn")   # a closed list: what a row of the table can say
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


def letters(text):
    return re.sub(r"[^a-z]", "", text.lower())


def meant(key):
    """Whether a key of the configuration is meant as this field. A misspelt one would turn the check off without a word."""
    return letters(key).startswith("evidence") or difflib.SequenceMatcher(None, letters(key), letters(KEY)).ratio() >= 0.8


def named_in(path, repo):
    """(evidence_mode of one configuration file or None, whether an entry of candidates says it for this repository). Such an
    entry wins over the top. The field where nothing reads it, misspelt or not, is refused: in another place, in the legacy
    .md, in a file that is no JSON."""
    try:
        with open(path, encoding="utf-8-sig", errors="replace") as fh:
            text = fh.read()
    except OSError as exc:
        raise Refused(3, f"the IDD configuration {path} could not be read ({type(exc).__name__})")
    head = text.split("\n---")[0]   # the front matter of a .md
    near = [k for k in re.findall(r"(?m)(?:^|[{,])\s*[\"']?([\w-]+)[\"']?\s*:", head) if meant(k)]
    try:
        conf = json.loads(text)
        found = [(k, read) for k, read, _ in script("attach-upload").key_places(conf, {letters(k) for k in near + [KEY]})]
    except ValueError:
        conf, found = {}, [(k, False) for k in near]
    for key, read in found:
        if key != KEY or not read:
            raise Refused(2, f"nothing reads the key {key!r} where it stands in {path}: the field is {KEY!r}, in .claude/.idd/local.json, "
                             f"at the top or in an entry of candidates, and is {' or '.join(MODES)}")
    if not found:
        return None, False
    same = script("attach-upload").same_repo
    places = [c for c in conf.get("candidates") or [] if KEY in c and same(str(c.get("github_repo", "")).lower(), repo.lower())]
    modes = [valid(c[KEY], f"{KEY} in {path}") for c in places or [conf] if KEY in c]
    return strictest(modes), bool(places)


def strictest(modes):
    return next((m for m in reversed(MODES) if m in modes), None)


def config_of(cwd):
    """(every configuration file that speaks for `cwd`, whether the lookup found one in effect) for the nearest folder that has one."""
    p = subprocess.run(["bash", os.path.join(os.path.dirname(LIB), "find-idd-config.sh"), "path", "--cwd", cwd],
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=own_env())
    said = p.stderr.decode("utf-8", "replace")
    if p.returncode not in (0, 1):
        raise Refused(3, f"the IDD configuration could not be read, so the mode is not known: {said.strip()}")
    files = re.findall(r"^ℹ (.*/issue-driven-dev\.local\.md) is the legacy form", said, re.M)
    if p.returncode == 1:
        return files, None
    path, names = p.stdout.decode("utf-8", "surrogateescape").rstrip("\n"), script("attach-upload").CONFIG_FILES
    folder = next(path[:-len(name)] for name in names if path.endswith("/" + name))
    return files + [folder + name for name in names if os.path.lexists(folder + name)], folder


def mode_in(cwd, repo):
    """evidence_mode of the configuration for `cwd`, or None. Not the nearest file alone: `sourced` counts in every file from
    `cwd` up to the top of its repository, since one in between, or one that ranks higher, can come with a pull request
    (as attach-upload.py mode_at). A `sourced` that is said about another repository does not, and one line says so."""
    named, at = [], cwd
    try:
        while at:
            files, folder = config_of(at)
            for path in files:
                mode, entry = named_in(path, repo)
                if mode == "sourced" and not entry and not about(cwd, repo, path):
                    print(f"ℹ evidence: {path} asks for sources, and neither it nor its folder is of {repo}: not applied. The flag "
                          f"--evidence sourced or the label {LABEL} asks for it", file=sys.stderr)
                    mode = None
                named.append(mode)
            top = workdirs.git(folder, "rev-parse", "--show-toplevel")[1] if folder else ""
            at = os.path.dirname(folder.rstrip("/")) if top and os.path.realpath(top) != os.path.realpath(folder) else ""
    except (AttributeError, TypeError) as exc:
        raise Refused(3, f"the IDD configuration {path} could not be read ({type(exc).__name__})")
    return strictest(named)


def about(cwd, repo, path):
    """Whether what a configuration file says at the top is said about this repository. Where no repository is named at
    all, it is."""
    attach = script("attach-upload")
    try:
        with open(path, encoding="utf-8-sig") as fh:
            return attach.find_config("repo", cwd) is None or attach.setting_counts({"--cwd": cwd, "--repo": repo, "config": json.load(fh)})
    except attach.Usage as why:
        raise Refused(3, str(why))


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
    return strictest(named)


def resolve(flag=None, repo=None, number=None, cwd=".", labels=None):
    """(mode, `flag`, `label`, `config` or `default`): the first place that names one. `labels` are the names of the labels
    when the caller has read the issue already. An empty flag is one whose value was lost: refused."""
    if flag is not None:
        return valid(flag, "--evidence"), "flag"
    if number is not None or labels is not None:
        if label_asks(read_issue(repo, number)[0] if labels is None else labels):
            return "sourced", "label"
    mode = config_mode(cwd, repo)
    return (mode, "config") if mode else (MODES[0], "default")


# ---- the table

HEADING = "### Unsourced claims"
HEADER = "| # | Claim | Why no source yet | Status |\n|---|---|---|---|"
DASHES = re.compile(r"(?=.*-)[ \t>:-]*\|[ \t>|:-]*")   # the line below the header of a table
SECTION_END = re.compile(r"^ {0,3}#{1,3}(?:[ \t]|$)")
ANY_HEADING = re.compile(r"^[ \t>]*#{1,6}(?:[ \t]|$)")
SETTLED = re.compile(r"(sourced|withdrawn) ([0-9]{4}-[0-9]{2}-[0-9]{2})(?:: (.+))?")
Block = collections.namedtuple("Block", "head first end rows")   # line numbers: the heading, the header, the one behind the last row


class Unreadable(Exception):
    """Something in the body looks like the block and is not written as IDD writes it."""


def real_day(text):
    """A day of the calendar that has come, here or a time zone ahead."""
    try:
        return datetime.date.fromisoformat(text) <= datetime.date.today() + datetime.timedelta(days=1)
    except ValueError:
        return False


def titled(line):
    """Whether a line is meant as the title: no other word in it, or a heading that holds the two."""
    words = letters(re.sub(r"<[^<>]*>", "", line))
    return words == letters(HEADING) or bool(ANY_HEADING.match(line)) and letters(HEADING) in words


def table(plain):
    """The Block from the lines of a body without line ends; None when nothing in the body looks like one. It has one form:
    the heading, blank lines, the two lines of HEADER, and a row with four cells on every line up to the next blank one. A
    row that stood anywhere else would be read by nobody, so anything that looks like a part of it raises Unreadable: its
    header, any row between it and the next heading, and a row with one of the statuses that is in no table at all. A line
    in a closed code fence is an example; a fence that is never closed hides nothing."""
    rows_py = script("clarity-rows")
    hidden, _ = rows_py.fenced(plain)
    seen = [k for k in range(len(plain)) if k not in hidden]
    barred = [k for k in seen if rows_py.CELL_BAR.search(plain[k])]
    heads, like, top = [k for k in seen if titled(plain[k])], [], 0
    for n, k in enumerate(barred):
        top = top if n and barred[n - 1] == k - 1 else k   # the first of the rows that stand together
        cells, other = rows_py.cells_of(plain[k]), DASHES.fullmatch("".join(plain[top + 1:top + 2]))   # other: they have a header
        if "whynosourceyet" in letters(plain[k]) or not other and len(cells) > 3 and letters(cells[-1]).startswith(STATUSES):
            like.append(k)

    def refuse(k, why):
        raise Unreadable(f"line {k + 1} of the body: {why}. The table has one form, see {REFERENCE}")
    if not heads:
        return refuse(like[0], f"a part of the table, and no heading `{HEADING}`") if like else None
    head = heads[0]
    if plain[head].rstrip() != HEADING:
        refuse(head, f"the heading is not `{HEADING}`")
    if len(heads) > 1:
        refuse(heads[1], f"`{HEADING}` stands there a second time")
    first = next((k for k in range(head + 1, len(plain)) if plain[k].strip()), len(plain))
    if [line.rstrip() for line in plain[first:first + 2]] != HEADER.split("\n"):
        refuse(head, "the header of the table and its line of dashes do not follow the heading")
    end, rows = first + 2, []
    while end < len(plain) and plain[end].strip():
        line = plain[end].rstrip()
        bars = [m.start() for m in rows_py.CELL_BAR.finditer(line)]
        if len(bars) != 5 or bars[0] != 0 or bars[4] != len(line) - 1:
            refuse(end, "this is no row with four cells, and no blank line ends the table above it")
        rows.append(rows_py.cells_of(line))
        end += 1
    close = next((k for k in seen if k >= end and SECTION_END.match(plain[k])), len(plain))
    for k in barred:
        if k not in range(first, end) and (k in like or end <= k < close):
            refuse(k, "it looks like a part of the table and stands outside of it")
    return Block(head, first, end, rows)


def without_table(body):
    """The body without the heading and the table, for the digest that says whether an issue that asks for sources asks for
    something new (diagnosis-resume.py): idd-diagnose adds rows after it read the body, and a row that is settled asks for
    nothing. A body without the block, or with one that is not as IDD writes it, is returned as it is."""
    lines, plain = script("clarity-rows").split_lines(body)
    try:
        block = table(plain)
    except Unreadable:
        return body
    if block is None:
        return body
    end = next((k for k in range(block.end, len(plain)) if plain[k].strip()), len(plain))   # the blank lines came with the block
    return "\n".join(lines[:block.head] + lines[end:])


def source_error(text):
    """Why a text is not one pointer that settles a row, or None. Backticks may stand around it."""
    found = list(find(text))
    if len(found) != 1 or text not in (found[0][2], f"`{found[0][2]}`"):
        return "its source is not one pointer and nothing else"
    if found[0][0] == "command":
        return "a row has no room for the output of a command: keep the output in a file, and name the file"
    return form_error(*found[0][:2])


def unsettled(status):
    """Why the row with this status is not settled, or None. Settled is `sourced <date>: <pointer>` and `withdrawn <date>`,
    written just so and with nothing else."""
    if status == "open":
        return "is open"
    got = SETTLED.fullmatch(status)
    if not got or (got.group(1) == "sourced") != bool(got.group(3)):
        return f"has a status that is none of `{STATUSES[0]}`, `sourced <YYYY-MM-DD>: <pointer>` and `withdrawn <YYYY-MM-DD>`"
    if not real_day(got.group(2)):
        return f"is {got.group(1)} on {got.group(2)}, which is no day that has come"
    why = source_error(got.group(3).replace("\\|", "|")) if got.group(3) else None
    return f"is not settled: {why}" if why else None


def open_rows(body):
    """One line for each row of the body that is not settled: what /idd-close and the close stage refuse on. They read the
    table alone: whether a source is there, and says what the claim says, is asked by the seat of /idd-verify."""
    rows_py = script("clarity-rows")
    try:
        block = table(rows_py.split_lines(body)[1])
    except Unreadable as why:
        return [str(why)]
    left = [(n, cells[1], unsettled(cells[3])) for n, cells in enumerate(block.rows if block else [], 1)]
    return [f"row {n} {why}: {rows_py.shown(claim.replace(chr(92) + '|', '|'), 200)}" for n, claim, why in left if why]


# ---- the pointers

START = re.compile(r"\[\s*(file|command|document|web|said)\s*[:：]", re.I)   # what begins so is meant as one
DAY = r"(?P<day>[0-9]{4}-[0-9]{2}-[0-9]{2})"
FORMS = {   # closed: the five kinds of the reference, without the bracket and the word in front
    "file": re.compile(r"(?P<path>.*\S)@(?P<commit>[0-9a-f]{7,40}):L(?P<first>[0-9]+)(?:-L?(?P<last>[0-9]+))?"),
    "command": re.compile(r"\S.*"),
    "document": re.compile(r"(?P<where>.*\S), (?:pp?\. ?[0-9].*|§ ?\S.*)"),
    "web": re.compile(r"(?P<url>https?://\S+), read " + DAY + r", copy: (?P<where>.*\S)"),
    "said": re.compile(r"(?:「.+」|\".+\"), " + DAY),
}
PLACE = re.compile(r"[\w.][^\\\x00-\x1f]*")   # no `/`, `~`, `$` or quotation mark in front, no `\\` anywhere
OUTSIDE = re.compile(r"^(?:[a-z]|file):|://|(?:^|/)(?:\.\.|\.git)(?:/|$)", re.I)
DOI = re.compile(r"^(?:(?:dx\.)?doi\.org/|doi:\s*)?10\.[0-9]{4,}/", re.I)
STORED = re.compile(r"\.claude/\.idd/attachments/issue-[0-9]+/.+")   # where process-attachments.sh keeps the files of an issue
PRIVATE_NAMES = ("local", "localhost", "internal", "intranet", "lan", "home", "corp", "arpa")
ANY_FENCE = re.compile(r"^[ \t>]*(?:`{3,}|~{3,})")


def find(line):
    """(kind, the text after `kind: `, the whole pointer) for every pointer in a line. It ends at the bracket that closes it.
    The text is None when it is not written so: it never ends, its brackets do not stand in pairs up to the next pointer,
    or its word or the blank behind it differ. Then the line up to the next one is given back, and nothing is left out."""
    starts = list(START.finditer(line))
    for m, stop in zip(starts, [n.start() for n in starts[1:]] + [len(line)]):
        part, kind, depth, whole = line[m.start():stop], m.group(1).lower(), 0, ""
        for k, c in enumerate(part):
            depth += {"[": 1, "]": -1}.get(c, 0)
            if depth == 0:
                whole = part[:k + 1]
                break
        if whole.startswith(f"[{kind}: ") and part.count("[") == part.count("]"):
            yield kind, whole[len(kind) + 3:-1], whole
        else:
            yield kind, None, part


def public(url):
    """Whether an address is one of the public web, as far as its text tells: a reviewer opens it."""
    try:
        host = (urllib.parse.urlsplit(url).hostname or "").rstrip(".")
    except ValueError:
        return False
    try:
        return ipaddress.ip_address(host).is_global
    except ValueError:   # a name. One without a dot, or that ends in a number, is no public one
        last = host.rpartition(".")[2]
        return "." in host and last[:1].isalpha() and last not in PRIVATE_NAMES


def form_error(kind, inner):
    """Why a pointer is none as it is written, before anything is opened. None: it has the form of its kind."""
    m = FORMS[kind].fullmatch(inner) if inner is not None else None
    if not m:
        return f"it is not written in the form of its kind in {REFERENCE}"
    got = m.groupdict()
    if got.get("day") and not real_day(got["day"]):
        return f"{got['day']} is no day that has come"
    if got.get("url") and not public(got["url"]):
        return "its address is not one of the public web"
    if got.get("where") and DOI.match(got["where"]):
        return "a DOI says which document it is, not where it is stored"
    place = got.get("path") or got.get("where")
    if place and (not PLACE.fullmatch(place) or OUTSIDE.search(place)):
        return ("its path is not a path inside the repository" if kind == "file" else
                "it is stored at a path of one machine, at an address or out of the repository: give a path inside the repository or an id in a catalogue")
    return None


def file_result(inner, cwd):
    """(`ok`, None), or another result and why, for the lines a file pointer names."""
    got = FORMS["file"].fullmatch(inner).groupdict()
    path, commit, first, last = got["path"], got["commit"], int(got["first"]), int(got["last"] or got["first"])
    span = f"L{got['first']}" + (f"-L{got['last']}" if got["last"] else "")
    if first < 1 or last < first:
        return "broken", f"{span} is no range of lines"
    rc, sha, _ = workdirs.git(cwd, "rev-parse", "--verify", "--quiet", commit + "^{commit}")
    if rc != 0 or not sha.startswith(commit):
        if workdirs.git(cwd, "rev-parse", "--is-shallow-repository")[1] == "true":
            return "open it", f"this clone is shallow and does not hold {commit}: fetch that commit, then look"
        return "broken", f"this clone has no commit {commit}"
    p = subprocess.run(["git", "-C", cwd, "cat-file", "blob", f"{sha}:{path}"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=own_env())
    if p.returncode != 0:
        return "broken", f"there is no file {path} at {commit}"
    count = p.stdout.count(b"\n") + (not p.stdout.endswith(b"\n") and p.stdout != b"")
    return ("broken", f"the file has {count} lines at {commit}, not {span}") if last > count else ("ok", None)


def place_error(where, cwd):
    """Why what stands at this place in the folder is not for a reviewer to open, or None. Open is what git tracks, and the
    files of an issue. A place that is not there can be an id in a catalogue: the reader looks it up."""
    top = workdirs.git(cwd, "rev-parse", "--show-toplevel")[1] or cwd
    name = posixpath.normpath(where)
    full = os.path.join(os.path.realpath(top), name)
    if not os.path.lexists(full) or STORED.fullmatch(name) and os.path.isfile(full) and os.path.realpath(full) == full:
        return None
    rc, entry, _ = workdirs.git(top, "ls-files", "-s", "-z", "--", ":(top,literal)" + name)
    if rc == 0 and re.fullmatch(r"100[0-7]{3} [0-9a-f]+ 0\t" + re.escape(name) + "\0", entry):
        return None
    return f"git does not track {name} as a file: commit it, or keep it with the attachments of the issue ({REFERENCE})"


def with_output(plain):
    """For each line whether a code block comes right below its paragraph; a line of HTML (<details>) may stand between."""
    n = len(plain)
    gap, below = [False] * (n + 1), [False] * (n + 1)
    for k in range(n - 1, -1, -1):
        fence = bool(ANY_FENCE.match(plain[k]))
        gap[k] = gap[k + 1] if not plain[k].strip() or plain[k].lstrip().startswith("<") else fence
        more = k + 1 < n and plain[k + 1].strip() and not ANY_FENCE.match(plain[k + 1])
        below[k] = below[k + 1] if more else gap[k + 1]
    return below


def pointers(text, cwd):
    """One dict for each pointer outside code blocks: result, kind, pointer, line, and why when it is not just there.
    `open it` is what only a reader can judge. A file that is `ok` has the lines; whether they say what the sentence says
    is for the reader too."""
    rows_py = script("clarity-rows")
    plain = rows_py.split_lines(text)[1]
    hidden, below, out = rows_py.fenced(plain)[0], with_output(plain), []
    for k, line in enumerate(plain):
        for kind, inner, whole in find(line) if k not in hidden else ():
            result, why = "open it", form_error(kind, inner)
            if why is None and kind == "file":
                result, why = file_result(inner, cwd)
            else:
                if why is None and kind == "command" and not below[k]:
                    why = "no code block with the output stands right below it"
                if why is None and kind in ("document", "web"):
                    why = place_error(FORMS[kind].fullmatch(inner).group("where"), cwd)
                result = "broken" if why else result
            out.append({"result": result, "kind": kind, "pointer": whole, "line": k + 1, **({"why": why} if why else {})})
    return out
