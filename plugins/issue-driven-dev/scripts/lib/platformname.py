"""platformname.py — the platforms a repository can ask a pass of before a merge (#919): their names, which one this machine
is, and how `platforms` in .claude/.idd/repo.json is written. It imports nothing but the standard library: the CI gate loads
it by its file name (idd-ci-gate.sh), and lib/reposettings.py checks the field with it."""

import re
import sys

NAMES = ("linux", "macos", "windows")   # closed list
CHECK_RE = re.compile(r"[^\x00-\x1f\x7f`]{1,200}")   # the name of a check goes into texts, between backticks


def here(system=None):
    """The name of the platform this process runs on; any other one is named as Python does."""
    system = system or sys.platform
    return "macos" if system == "darwin" else "windows" if system in ("win32", "cygwin", "msys") else system


def wrong(value):
    """What is wrong with the value of `platforms`, or "". It is a list of names; an entry can also be an object with `name`
    and `check`, the name of the GitHub check that runs on that platform."""
    if not isinstance(value, list) or not value:
        return "is not a list with at least one platform"
    names = []
    for one in value:
        if isinstance(one, dict):
            if set(one) != {"name", "check"} or not isinstance(one["check"], str) or not CHECK_RE.fullmatch(one["check"]):
                return 'has an entry that is not {"name": …, "check": …}'
            one = one["name"]
        if one not in NAMES:
            return f"has an entry that is none of {', '.join(NAMES)}"
        names.append(one)
    return "names a platform twice" if len(set(names)) < len(names) else ""


def listed(value):
    """[(name, its check or "")] of a value that `wrong` accepts."""
    return [(one["name"], one["check"]) if isinstance(one, dict) else (one, "") for one in value]
