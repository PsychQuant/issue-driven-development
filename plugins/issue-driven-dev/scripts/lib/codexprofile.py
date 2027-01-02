"""codexprofile.py — the model, effort and time limit that codex-pro says to call Codex with (#264, #971).

IDD holds no model name of its own. The values come from the profile contract of codex-pro, one by one, the later layer
over the earlier: references/defaults.json of the plugin, then ~/.codex-pro/profile.yaml, then .codex-pro/profile.yaml in
the directory of the project: exactly there, so a subfolder, a linked worktree without the file and the clone of a rest run
see none. That file can come from the commit under review, so every value is given with the layer that set it. This is the one place that reads them: `verify-round.py codex-profile` (the seat),
`verify-round.py probe` and `close-stage.py init` (the two probes) all ask here.

NoProfile, with the reason in one line, when a value cannot be had: a guess would run a model that nobody chose.
"""
import importlib.util
import json
import os
import re
import stat

from ghread import GIT, Stop, run_cmd

MIN_CODEX_PRO = "0.7.0"   # the first version with defaults.json and the profile contract (codex-pro#7)
INSTALL = "claude plugin marketplace add PsychQuant/codex-pro && claude plugin install codex-pro@codex-pro"
FIELDS = {   # what may go into the arguments of codex-call: a file of the project writes it, so never a flag or a blank
    "model": re.compile(r"[A-Za-z0-9][A-Za-z0-9._:/@+-]{0,127}"),
    "effort": re.compile(r"[A-Za-z0-9][A-Za-z0-9_-]{0,31}"),
    "max_time": re.compile(r"[1-9][0-9]{0,5}"),
}
MAX_TIME = 3600   # one hour, six times what defaults.json has: codexprobe ends its own call, but nothing else ends the seat's
SIZE_MAX = 65536
USER, PROJECT = "~/.codex-pro/profile.yaml", ".codex-pro/profile.yaml of the project"
LINE_RE = re.compile(r"(" + "|".join(FIELDS) + r")[ \t]*:[ \t]*(.*)")
COLON_RE = re.compile(r":(?=[ \t]|\Z)")   # what ends a name in YAML
COMMENT_RE = re.compile(r"(?:^|[ \t])#")
NOTHING_RE = re.compile(r"[ \t]*(?:#.*)?|(?:---|\.\.\.)[ \t]*(?:#.*)?|%.*")   # a blank line, a comment, the marks of a document
VALUE_RE = re.compile(r"\"([^\"]*)\"[ \t]*(?:#.*)?|'([^']*)'[ \t]*(?:#.*)?")


class NoProfile(Exception):
    """The reason; `install` when codex-pro itself is what is missing."""

    def __init__(self, why, install=False):
        super().__init__("".join(c if c.isprintable() else "?" for c in why))   # a path in it can hold any byte
        self.install = install


def small_file(path, name):
    """The text of a file, or None when there is none. It is opened without waiting: the path may lead to a pipe."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
    except (FileNotFoundError, NotADirectoryError):
        return None
    except OSError as exc:
        raise NoProfile(f"{name} cannot be read ({exc.__class__.__name__})")
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise NoProfile(f"{name} is not a file")
        raw = os.read(fd, SIZE_MAX + 1)
    except OSError as exc:
        raise NoProfile(f"{name} cannot be read ({exc.__class__.__name__})")
    finally:
        os.close(fd)
    if len(raw) > SIZE_MAX:
        raise NoProfile(f"{name} is longer than {SIZE_MAX} bytes")
    try:
        return raw.decode("utf-8-sig")
    except UnicodeDecodeError:
        raise NoProfile(f"{name} is not UTF-8")


def other_name(line):
    """The name that a line at the left edge gives to a value, when it is not one of ours, or None."""
    line = COMMENT_RE.split(line)[0]
    m = COLON_RE.search(line)
    return line[:m.start()].rstrip() if m and line[0] not in " \t\"'{[?-" else None


def flat(text, name):
    """The fields of a flat profile.yaml: `name: value` at the start of a line, with quotes and a comment as YAML has them.
    A field without a value is not set. YAML has more ways to write the same; NoProfile for one that this does not read, and
    for a line at the left edge that is no `name: value` (`model = x`, a full-width colon), or the layer below would run and
    nobody would know."""
    out, held, own, others = {}, False, False, False   # held: the file has text; own, others: whose value goes on here
    for n, line in enumerate(re.split(r"\r\n|\r|\n", text), 1):
        if NOTHING_RE.fullmatch(line):
            continue
        held = True
        m = LINE_RE.fullmatch(line)
        if not m:
            other = other_name(line)
            like = other and next((f for f in FIELDS if "".join(c for c in other if c.isalnum()).lower() == f.replace("_", "")), None)
            if like:
                raise NoProfile(f"line {n} of {name} is not read: the name is written {like}")
            # without a name it is a line of a block, or the list or the closing bracket of somebody else's value
            if not other and (own or line[0] not in " \t" and not (others and line[0] in "-]}") or line.startswith("---")):
                raise NoProfile(f"line {n} of {name} is not read: a field is `name: value` at the start of a line")
            own, others = False, others or bool(other)
            continue
        own, others = True, False
        quoted = VALUE_RE.fullmatch(m.group(2).strip())
        value = next(g for g in quoted.groups() if g is not None) if quoted else COMMENT_RE.split(m.group(2))[0].strip()
        out[m.group(1)] = "" if not quoted and value in ("~", "null", "Null", "NULL") else value
    if held and not out:
        raise NoProfile(f"{name} holds text and names none of {', '.join(FIELDS)} at the start of a line")
    return {k: v for k, v in out.items() if v}


def defaults():
    """The base layer, from the codex-pro that plugin-dirs.py finds."""
    spec = importlib.util.spec_from_file_location("idd_plugin_dirs", os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "plugin-dirs.py"))
    plugin_dirs = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(plugin_dirs)
    try:
        found = plugin_dirs.locate("codex-pro", "codex-pro", MIN_CODEX_PRO)
    except (OSError, ValueError) as exc:   # it went away, or changed, between two looks
        raise NoProfile(f"codex-pro cannot be looked up ({exc.__class__.__name__})", install=True)
    if found["status"] != "ok":
        raise NoProfile(found["reason"], install=True)
    name = f"references/defaults.json of codex-pro {found['version']}"
    try:
        text = small_file(os.path.join(found["dir"], "references", "defaults.json"), name)
    except NoProfile as exc:
        raise NoProfile(str(exc), install=True)
    if text is None:
        raise NoProfile(f"there is no {name}", install=True)
    try:
        got = json.loads(text)
    except (ValueError, RecursionError):
        got = None
    if not isinstance(got, dict):
        raise NoProfile(f"{name} is not a JSON object", install=True)
    return name, {k: str(got[k]) for k in FIELDS if isinstance(got.get(k), (str, int, float)) and not isinstance(got[k], bool)}


def resolve(cwd, fields=tuple(FIELDS)):
    """({field: value}, {field: the layer it is from}) for the project at `cwd`, each value from the last layer that sets it."""
    base = defaults()
    layers = [base]
    for name, home in ((USER, os.path.expanduser("~")), (PROJECT, cwd)):
        text = small_file(os.path.join(home, ".codex-pro", "profile.yaml"), name)
        layers.append((name, flat(text, name) if text is not None else {}))
    out, source = {}, {}
    for field in fields:
        name, value = next(((n, got[field]) for n, got in reversed(layers) if field in got), (None, ""))
        if name is None:
            raise NoProfile(f"no {field} in {base[0]}, nor in a profile.yaml", install=True)
        if field == "max_time":
            value = re.sub(r"\.0+\Z", "", value)   # 600.0 is a whole number too
        if not FIELDS[field].fullmatch(value):   # not the layer below it: that would run what this layer meant to replace
            raise NoProfile(f"the {field} in {name} is not a value that can be passed on", install=name == base[0])
        if field == "max_time" and int(value) > MAX_TIME:
            raise NoProfile(f"the max_time in {name} is above {MAX_TIME} seconds, and nothing else ends the call of the seat",
                            install=name == base[0])
        out[field], source[field] = value, name
    return out, source


def seat_line(cwd, values, source):
    """What the Engine line of a report says of the seat: the model, the effort, and that a file of the project chose them.
    In code spans: a value can hold an @ or an address, and GitHub would make a mention or a link of it."""
    said = f"`{values['model']}`, effort `{values['effort']}`"
    ours = [f for f in ("model", "effort") if source[f] == PROJECT]
    if not ours:
        return said
    try:
        code = run_cmd([GIT, "-c", "core.fsmonitor=false", "-C", cwd, "ls-files", "--error-unmatch", "--", ".codex-pro/profile.yaml"])[0]
    except Stop:
        code = None
    tracked = {0: "tracked by git: a commit can change it", 1: "not tracked by git"}.get(code, "git cannot say whether it is tracked")
    return f"{said}; {' and '.join(ours)} set by `.codex-pro/profile.yaml` of the project ({tracked})"


def model_for(cwd):
    """(model, the layer it is from) for a probe, or ("", why there is none): a probe goes on without one."""
    try:
        values, source = resolve(cwd, ("model",))
        return values["model"], source["model"]
    except NoProfile as exc:
        return "", str(exc)
