#!/usr/bin/env python3
"""project-test.py — the command IDD composes for a project's own tests (#467).

When an IDD skill has to run the tests of the project it is working on and the
project has not said how, this helper says which command to run. It runs the
tests in parallel by default, for the two runners below and for no other:

    pytest       <python> -m pytest -n auto [--dist loadfile]     (needs pytest-xdist)
    swift test   swift test --parallel

The helper prints the command. It never runs the tests, never installs
anything and never edits a file. Contract: capability `project-test-policy`
(openspec/specs/project-test-policy); prose: references/project-tests.md.

Three commands, each prints one JSON line on stdout:

    plan --cwd DIR --interaction attended|unattended
         [--runner pytest|swift] [--python PROGRAM] [--without-xdist] [--owner-uid N]
        {"status": "ok", "runner": "pytest" | "swift" | "project",
         "mode": "parallel" | "serial" | "project", "workers": "auto" | N | null,
         "command": [argv…] | null, "shell": "…", "reason": "…", "report": "…"}
        `command` is the argv IDD composed; `shell` is the same command quoted
        for a shell. For the project's own `test_command`, `command` is null
        and `shell` is the configured text, unchanged. `report` is the line for
        the Implementation Complete comment and the verify summary.
        exit 0.
        {"status": "ask", "question": "…", "runner": "pytest"}      exit 5
            attended, and pytest-xdist is not installed: ask the person once,
            then call plan again — after they installed it, or with
            --without-xdist when they chose a serial run.
        {"status": "none" | "ambiguous", "reason": "…"}             exit 3
            no runner of the two was recognised in DIR, or both were: IDD
            composes nothing. Pass --runner, or use the project's own command.

    rerun --cwd DIR --runner pytest|swift [--python PROGRAM] -- TEST…
        the serial command that reruns the tests that failed in a parallel run:
        {"status": "ok", "runner", "mode": "serial", "command": [argv…], "shell"}
        exit 0.

    classify --parallel-failed FILE --serial-failed FILE
        FILE holds one test id per line: the tests that failed in the parallel
        run, and those of them that failed again in the serial rerun.
        {"verdict": "pass" | "warning" | "fail", "real_failures": […],
         "parallel_only": […], "report": "…"}
        exit: pass 0 · fail 1 (a test fails serially too) · warning 2 (every
        failure passed serially: a person has to look; it is not a pass).

Other exits: 4 the config cannot be used (not a regular file, not one JSON
object, or a `project_tests` value outside the table below); 6 a `test_command` was found
that is not accepted (see below). Both print nothing on stdout and one sentence
on stderr. 64 usage.

Config: `project_tests` in the first `.claude/.idd/local.json` (else
`.claude/issue-driven-dev.local.json`) found walking up from DIR, not above the
home directory. Keys, a closed list:

    parallel       true (default) | false     false: serial commands (pytest `-n 0` when xdist is there)
    workers        a positive integer         pytest `-n N`, swift `--num-workers N`
    test_command   a non-empty string         the project's own command; IDD
                                              runs it as written and adds no flag

`test_command` is text a shell will run, so it is accepted from one file only,
under the conditions idd-ci-gate.sh sets for `ci.command`: the file
`.claude/.idd/local.json` at the top of the git work tree that holds DIR (no
directory above or below the top is searched for it), and that file and the two
directories on the way to it are real (no symbolic link), belong to the current
user, are not writable by group or others, and the file is not tracked by git
(`.claude` and `.claude/.idd` hold no `.git` entry and are not submodules). A
`test_command` anywhere else — a config in a parent directory or a
subdirectory, the legacy file name, a directory that is not in a git work tree
— or one that fails a condition, exits 6: nothing is composed in its place.
`parallel` and `workers` are not run by anything and keep the walk-up lookup.
--owner-uid replaces the current user's id; for tests only.

Which runner, when --runner is absent (a closed list; no other file counts):
swift when DIR holds Package.swift; pytest when DIR holds one of pytest.ini,
pyproject.toml, setup.cfg, tox.ini, setup.py, conftest.py.
"""
import json
import os
import re
import shlex
import stat
import subprocess
import sys
import unicodedata

RUNNERS = ("pytest", "swift")
PYTEST_MARKS = ("pytest.ini", "pyproject.toml", "setup.cfg", "tox.ini", "setup.py", "conftest.py")
SWIFT_MARKS = ("Package.swift",)
OWN_PARTS = (".claude", ".idd", "local.json")   # the only file a test_command is accepted from, under the work tree's top
CONFIG_NAMES = (os.path.join(".claude", ".idd", "local.json"), os.path.join(".claude", "issue-driven-dev.local.json"))
KEYS = ("parallel", "workers", "test_command")
SKIP_DIRS = ("node_modules", "venv", "env", "build", "dist", "site-packages", "__pycache__")
SCAN_LIMIT = 5000
MODULE_FIXTURE = re.compile(r"""scope\s*=\s*["']module["']""")


class Usage(Exception):
    pass


class BadConfig(Exception):
    pass


class Refused(Exception):
    pass


def emit(obj, code):
    print(json.dumps(obj, ensure_ascii=False))
    return code


def options(argv, flags, values):
    """Parse `--flag` and `--name VALUE`; everything after `--` is positional."""
    got, rest, i = {}, [], 0
    while i < len(argv):
        a = argv[i]
        if a == "--":
            rest = argv[i + 1:]
            break
        if a in flags:
            got[a] = True
        elif a in values:
            if i + 1 >= len(argv):
                raise Usage(f"{a} needs a value")
            i += 1
            got[a] = argv[i]
        else:
            raise Usage(f"unknown argument {a!r}")
        i += 1
    return got, rest


def need_dir(got):
    cwd = got.get("--cwd")
    if not cwd or not os.path.isdir(cwd):
        raise Usage("--cwd must name a directory")
    return os.path.realpath(cwd)


def need_runner(got, required):
    runner = got.get("--runner")
    if runner is None and not required:
        return None
    if runner not in RUNNERS:
        raise Usage("--runner must be pytest or swift")
    return runner


def read_config(cwd):
    """(path, `project_tests` object) of the first config found walking up from cwd; (None, {}) when there is none."""
    home = os.path.realpath(os.path.expanduser("~"))
    d = cwd
    while True:
        for name in CONFIG_NAMES:
            path = os.path.join(d, name)
            if os.path.isfile(path):
                return path, parse_config(path)
        parent = os.path.dirname(d)
        if d == home or parent == d:
            return None, {}
        d = parent


def git(cwd, *args):
    try:
        return subprocess.run(["git", "-C", cwd, *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                              stdin=subprocess.DEVNULL, timeout=60, encoding="utf-8", errors="surrogateescape")
    except (OSError, subprocess.SubprocessError):
        return None


def work_tree_top(cwd):
    """The top of the git work tree that holds cwd, or None."""
    got = git(cwd, "rev-parse", "--show-toplevel")
    if got is None or got.returncode != 0 or not got.stdout.strip():
        return None
    return os.path.realpath(got.stdout.rstrip("\n"))


def norm(path):
    return unicodedata.normalize("NFC", path).casefold()


def check_own(top, uid):
    """Refuse the work tree's own config as a source of a command unless it is the user's own real file, untracked.

    The conditions are those of check_config in idd-ci-gate.sh for `ci.command` (the two are separate copies: that
    script is a bash file with its Python inline, so nothing can be imported from it)."""
    shown, current = "", top
    for part in OWN_PARTS:
        current = os.path.join(current, part)
        shown = part if not shown else shown + "/" + part
        try:
            st = os.lstat(current)
        except OSError:
            raise Refused(f"{shown} cannot be read")
        if stat.S_ISLNK(st.st_mode):
            raise Refused(f"{shown} is a symbolic link; the config must be a real file in this repository")
        if st.st_uid != uid:
            raise Refused(f"{shown} belongs to another user")
        if st.st_mode & 0o022:
            raise Refused(f"{shown} is writable by group or others")
    if not stat.S_ISREG(st.st_mode):
        raise Refused(f"{shown} is not a regular file")
    for sub in (".claude", ".claude/.idd"):
        if os.path.lexists(os.path.join(top, sub, ".git")):
            raise Refused(f"{sub} holds a .git entry; a command from a nested repository is not accepted")
    listed = git(top, "ls-files", "-s", "-z")
    if listed is None or listed.returncode != 0:
        raise Refused("git could not say whether the config is tracked")
    target = norm("/".join(OWN_PARTS))
    for entry in listed.stdout.split("\0"):
        if not entry:
            continue
        meta, _, name = entry.partition("\t")
        if norm(name) == target:
            raise Refused(f"{shown} is tracked by git; a command in a tracked file is not accepted")
        if meta.startswith("160000") and norm(name) in (norm(".claude"), norm(".claude/.idd")):
            raise Refused(f"{name} is a submodule; a command from a nested repository is not accepted")


def own_test_command(cwd, found_path, found, uid):
    """The test_command of the work tree's own config, or None. Raises Refused for one that is not accepted."""
    top = work_tree_top(cwd)
    own = os.path.join(top, *OWN_PARTS) if top else None
    if "test_command" in found and found_path != own:
        why = ("the directory is not in a git work tree" if top is None else
               "that file is not .claude/.idd/local.json at the top of this work tree")
        raise Refused(f"a config found walking up from the directory sets project_tests.test_command, and {why}")
    if own is None or not os.path.lexists(own):
        return None
    pt = found if found_path == own else parse_config(own)
    if "test_command" not in pt:
        return None
    check_own(top, uid)
    return pt["test_command"]


def parse_config(path):
    where = os.path.join(*path.split(os.sep)[-3:])
    try:
        # O_NONBLOCK: opening a FIFO to read would otherwise wait for a writer. What was opened is checked before it is read.
        fd = os.open(path, os.O_RDONLY | getattr(os, "O_NONBLOCK", 0))
        with os.fdopen(fd, encoding="utf-8") as fh:
            if not stat.S_ISREG(os.fstat(fd).st_mode):
                raise BadConfig(f"{where} is not a regular file")
            data = json.load(fh)
    except (OSError, ValueError) as exc:
        raise BadConfig(f"{where} cannot be read as JSON ({type(exc).__name__})")
    if not isinstance(data, dict):
        raise BadConfig(f"{where} is not one JSON object")
    if "project_tests" not in data:
        return {}
    pt = data["project_tests"]
    if not isinstance(pt, dict):
        raise BadConfig(f"project_tests in {where} is not an object")
    for key in pt:
        if key not in KEYS:
            raise BadConfig(f"project_tests in {where} has the key {key!r}; the keys are {', '.join(KEYS)}")
    if "parallel" in pt and not isinstance(pt["parallel"], bool):
        raise BadConfig(f"project_tests.parallel in {where} is not true or false")
    w = pt.get("workers")
    if "workers" in pt and (isinstance(w, bool) or not isinstance(w, int) or w < 1):
        raise BadConfig(f"project_tests.workers in {where} is not a positive integer")
    tc = pt.get("test_command")
    if "test_command" in pt and (not isinstance(tc, str) or not tc.strip()):
        raise BadConfig(f"project_tests.test_command in {where} is not a non-empty string")
    return pt


def detect(cwd):
    found = []
    if any(os.path.isfile(os.path.join(cwd, m)) for m in PYTEST_MARKS):
        found.append("pytest")
    if any(os.path.isfile(os.path.join(cwd, m)) for m in SWIFT_MARKS):
        found.append("swift")
    return found


def has_xdist(python):
    """Whether the project's python can import xdist. The only program this helper starts."""
    try:
        return subprocess.run([python, "-c", "import xdist"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                              stdin=subprocess.DEVNULL, timeout=60).returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def module_fixture(cwd):
    """True when a .py file of the project has a module-scoped fixture, or when the scan was cut short."""
    seen = 0
    for root, dirs, files in os.walk(cwd):
        dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d not in SKIP_DIRS)
        for name in sorted(files):
            if not name.endswith(".py"):
                continue
            seen += 1
            if seen > SCAN_LIMIT:
                return True   # unknown: grouping by file is the safe side
            try:
                with open(os.path.join(root, name), encoding="utf-8", errors="replace") as fh:
                    if MODULE_FIXTURE.search(fh.read()):
                        return True
            except OSError:
                return True
    return False


def workers_text(workers):
    return "the worker count pytest or swift printed" if workers == "auto" else f"{workers} workers"


def plan(argv):
    got, rest = options(argv, {"--without-xdist"}, {"--cwd", "--interaction", "--runner", "--python", "--owner-uid"})
    if rest:
        raise Usage("plan takes no positional argument")
    cwd = need_dir(got)
    interaction = got.get("--interaction")
    if interaction not in ("attended", "unattended"):
        raise Usage("--interaction must be attended or unattended")
    runner = need_runner(got, required=False)
    python = got.get("--python") or "python3"
    uid = got.get("--owner-uid")
    if uid is not None and not re.fullmatch(r"[0-9]{1,10}", uid):
        raise Usage("--owner-uid must be a number")
    found_path, cfg = read_config(cwd)
    text = own_test_command(cwd, found_path, cfg, os.getuid() if uid is None else int(uid))

    if text is not None:
        return emit({"status": "ok", "runner": "project", "mode": "project", "workers": None, "command": None,
                     "shell": text, "reason": "project_tests.test_command is set; IDD runs it as written and adds no flag",
                     "report": "the project's own test command (project_tests.test_command); IDD added no parallel flag"}, 0)

    if runner is None:
        found = detect(cwd)
        if not found:
            return emit({"status": "none", "reason": "neither a pytest nor a Swift package marker is in the directory; "
                         "IDD composes no test command here — use the project's own, or pass --runner"}, 3)
        if len(found) > 1:
            return emit({"status": "ambiguous", "reason": "both a pytest marker and Package.swift are in the directory; "
                         "pass --runner pytest or --runner swift"}, 3)
        runner = found[0]

    parallel = cfg.get("parallel", True)
    workers = cfg.get("workers", "auto")
    reason = "parallel is the default"
    if runner == "swift":
        command = ["swift", "test"]
        if parallel:
            command.append("--parallel")
            if workers != "auto":
                command += ["--num-workers", str(workers)]
    else:
        command = [python, "-m", "pytest"]
        if parallel and not has_xdist(python):
            if interaction == "attended" and not got.get("--without-xdist"):
                return emit({"status": "ask", "runner": "pytest",
                             "question": "pytest-xdist is not installed for this project's python, so pytest cannot run in "
                                         "parallel. IDD does not install it. Install it yourself and continue, or continue "
                                         "with a serial run?"}, 5)
            parallel = None
            reason = "pytest-xdist is not installed (IDD does not install it)"
        if parallel:
            command += ["-n", str(workers)]
            if module_fixture(cwd):
                command += ["--dist", "loadfile"]
                reason = "parallel is the default; a module-scoped fixture keeps each file on one worker (--dist loadfile)"
        elif parallel is False and has_xdist(python):
            command += ["-n", "0"]   # the project's own pytest options may hold -n (addopts); the last -n is the one used
    if parallel is False:
        reason = "project_tests.parallel is false"
    mode = "parallel" if parallel else "serial"
    shown = shlex.join(command)
    report = (f"parallel ({shown}; {workers_text(workers)})" if parallel else f"serial ({shown}) — {reason}")
    return emit({"status": "ok", "runner": runner, "mode": mode, "workers": workers if parallel else None,
                 "command": command, "shell": shown, "reason": reason, "report": report}, 0)


def rerun(argv):
    got, tests = options(argv, set(), {"--cwd", "--runner", "--python"})
    need_dir(got)
    runner = need_runner(got, required=True)
    python = got.get("--python") or "python3"
    if not tests:
        raise Usage("rerun needs the failed tests after --")
    for t in tests:
        if not t.strip() or t.startswith("-") or "\n" in t or "\r" in t:
            raise Usage("a test id is empty, starts with a dash, or spans lines")
    if runner == "swift":
        command = ["swift", "test", "--no-parallel"]
        for t in tests:
            command += ["--filter", t]
    else:
        command = [python, "-m", "pytest"] + (["-n", "0"] if has_xdist(python) else []) + tests
    return emit({"status": "ok", "runner": runner, "mode": "serial", "command": command, "shell": shlex.join(command)}, 0)


def read_ids(path, what):
    if not path:
        raise Usage(f"{what} is required")
    try:
        with open(path, encoding="utf-8") as fh:
            ids = [line.strip() for line in fh if line.strip()]
    except OSError:
        raise Usage(f"{what}: the file cannot be read")
    return list(dict.fromkeys(ids))


def classify(argv):
    got, rest = options(argv, set(), {"--parallel-failed", "--serial-failed"})
    if rest:
        raise Usage("classify takes no positional argument")
    par = read_ids(got.get("--parallel-failed"), "--parallel-failed")
    ser = read_ids(got.get("--serial-failed"), "--serial-failed")
    if any(t not in par for t in ser):
        raise Usage("--serial-failed lists a test that is not in --parallel-failed: the serial rerun covers only "
                    "the tests that failed in parallel")
    real = [t for t in par if t in ser]
    only = [t for t in par if t not in ser]
    if real:
        verdict, code = "fail", 1
    elif only:
        verdict, code = "warning", 2
    else:
        verdict, code = "pass", 0
    parts = []
    if real:
        parts.append(f"{len(real)} test(s) failed in parallel and failed again when rerun serially: {', '.join(real)}")
    if only:
        parts.append(f"{len(only)} test(s) failed in parallel and passed when rerun serially: {', '.join(only)} — "
                     "not counted as passed; a person has to look (shared state between workers is the usual cause)")
    if not parts:
        parts.append("no test failed in the parallel run")
    return emit({"verdict": verdict, "real_failures": real, "parallel_only": only, "report": ". ".join(parts)}, code)


def main(argv):
    try:
        if not argv or argv[0] not in ("plan", "rerun", "classify"):
            raise Usage("the command is plan, rerun or classify")
        return {"plan": plan, "rerun": rerun, "classify": classify}[argv[0]](argv[1:])
    except Usage as exc:
        print(f"project-test.py: {exc}", file=sys.stderr)
        return 64
    except BadConfig as exc:
        print(f"project-test.py: {exc} — no test command is composed; correct the config", file=sys.stderr)
        return 4
    except Refused as exc:
        print(f"project-test.py: test_command is not accepted: {exc}. It is read only from .claude/.idd/local.json at "
              "the top of the repository, a real file of yours that git does not track and that group and others "
              "cannot write — no test command is composed", file=sys.stderr)
        return 6


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
