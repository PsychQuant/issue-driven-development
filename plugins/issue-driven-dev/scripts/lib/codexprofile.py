"""codexprofile.py — the model, effort and time limit that codex-pro says to call Codex with (#264, #971).

IDD holds no model name of its own. The values come from the profile contract of codex-pro, one by one, the later layer
over the earlier: references/defaults.json of the plugin, then ~/.codex-pro/profile.yaml, then .codex-pro/profile.yaml in
the directory of the project. This is the one place that reads them: `verify-round.py codex-profile` (the seat),
`verify-round.py probe` and `close-stage.py init` (the two probes) all ask here.

NoProfile, with the reason in one line, when a value cannot be had: a guess would run a model that nobody chose.
"""
import importlib.util
import json
import os
import re
import stat

MIN_CODEX_PRO = "0.7.0"   # the first version with defaults.json and the profile contract (codex-pro#7)
INSTALL = "claude plugin install codex-pro@codex-pro"
FIELDS = {   # what may go into the arguments of codex-call: a file of the project writes it, so never a flag or a blank
    "model": re.compile(r"[A-Za-z0-9][A-Za-z0-9._:/@+-]{0,127}"),
    "effort": re.compile(r"[A-Za-z0-9][A-Za-z0-9_-]{0,31}"),
    "max_time": re.compile(r"[1-9][0-9]{0,5}"),
}
SIZE_MAX = 65536
LINE_RE = re.compile(r"(" + "|".join(FIELDS) + r")[ \t]*:[ \t]*(.*)")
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


def flat(text):
    """The fields of a flat profile.yaml: `name: value` at the start of a line, with quotes and a comment as YAML has them.
    A field without a value is not set."""
    out = {}
    for line in re.split(r"\r\n|\r|\n", text):
        m = LINE_RE.fullmatch(line)
        if not m:
            continue
        quoted = VALUE_RE.fullmatch(m.group(2).strip())
        value = next(g for g in quoted.groups() if g is not None) if quoted else re.split(r"(?:^|[ \t])#", m.group(2))[0].strip()
        out[m.group(1)] = "" if not quoted and value in ("~", "null") else value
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
    text = small_file(os.path.join(found["dir"], "references", "defaults.json"), name)
    if text is None:
        raise NoProfile(f"there is no {name}", install=True)
    try:
        got = json.loads(text)
    except (ValueError, RecursionError):
        got = None
    if not isinstance(got, dict):
        raise NoProfile(f"{name} is not a JSON object")
    return name, {k: str(got[k]) for k in FIELDS if isinstance(got.get(k), (str, int)) and not isinstance(got[k], bool)}


def resolve(cwd, fields=tuple(FIELDS)):
    """{field: value} for the project at `cwd`, each value from the last layer that sets it."""
    layers = [defaults()]
    for name, home in (("~/.codex-pro/profile.yaml", os.path.expanduser("~")), (".codex-pro/profile.yaml of the project", cwd)):
        text = small_file(os.path.join(home, ".codex-pro", "profile.yaml"), name)
        layers.append((name, flat(text) if text is not None else {}))
    out = {}
    for field in fields:
        name, value = next(((n, got[field]) for n, got in reversed(layers) if field in got), (None, ""))
        if name is None:
            raise NoProfile(f"no {field} in {layers[0][0]}, nor in a profile.yaml")
        if not FIELDS[field].fullmatch(value):   # not the layer below it: that would run what this layer meant to replace
            raise NoProfile(f"the {field} in {name} is not a value that can be passed on")
        out[field] = value
    return out


def model_for(cwd):
    """(model, "") for a probe, or ("", why there is none): a probe goes on without one."""
    try:
        return resolve(cwd, ("model",))["model"], ""
    except NoProfile as exc:
        return "", str(exc)
