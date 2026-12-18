"""Watches every process rest-queue.py and close-stage.py start while the suites run them (#667).

Python imports a module named sitecustomize when it starts. The rest-queue and close-stage suites put this folder on
PYTHONPATH and name a log in IDD_SPAWN_AUDIT; in a process whose script is one of the two helpers, this file then adds
an audit hook (sys.addaudithook), which the interpreter calls when the program starts a process, however the code
that starts it is written (but see the end for what raises no event). The hook writes one line to the log for each start:

    OK <helper> <event>          the process was given an environment, and it has no GIT_CONFIG
    BAD <helper> <event> <why>   anything else: no environment given (the caller's would be inherited), an environment
                                 that has GIT_CONFIG, or a start that takes no environment at all (os.system, a fork)

When the caller of a helper has no GIT_CONFIG, this file sets one (a file in a folder that is never made, next to the
log) in the helper's own environment, so that every start which passes that environment on is seen, on every path the
suites run, and not only in the few cases that set GIT_CONFIG themselves (verify round 5 of #667). What the helpers
start goes without it. `rest-queue.py start` looks for GIT_CONFIG in its environment and begins no run when it is
there (#674); for that command the file sets it when the first process starts, which is after that look. So, for
`start` alone, an environment copied before the first process starts is not seen, whichever of its processes it is
then given to.

The hook does not stop a start that is not allowed: it writes the line, and the suites, which read the log, fail on it.
When it cannot write the line it raises, which stops the start, so that a missing line is not read as a clean run.

What it does not see: what is said of `start` above; a path of the helpers no scenario runs; the code of a helper that a test runs under another script
name or imports into a process of its own; and a process started without an audit event (ctypes calling the C library;
the spawn and forkserver ways of multiprocessing, which call _posixsubprocess directly, seen on Python 3.12 and 3.13).

It checks what a process got, not how the code that starts it reads.
"""
import os
import sys

HELPERS = ("rest-queue.py", "close-stage.py")
DROPPED = ("GIT_CONFIG",)
# The GIT_CONFIG this file sets: a file in a folder that is never made, next to the log (in the suite's temporary folder,
# #756), so git config fails on it and a start that gets it cannot write anywhere. A fixed absolute path such as
# /nonexistent/… is not sure to be unwritable on every machine.
CANARY_DIR = "idd-spawn-audit-canary-folder-never-made"
NO_ENV = ("os.system", "os.fork", "os.forkpty", "os.startfile", "pty.spawn")   # starts that take no environment
WITH_ENV = {"subprocess.Popen": 3, "os.exec": 2, "os.posix_spawn": 2, "os.spawn": 3}   # event → where its env is


def _install():
    log = os.environ.get("IDD_SPAWN_AUDIT")
    script = os.path.basename(sys.argv[0]) if getattr(sys, "argv", None) else ""
    if not log or script not in HELPERS:
        return

    canary = os.path.join(os.path.dirname(os.path.abspath(log)), CANARY_DIR, "config")
    late = script == "rest-queue.py" and sys.argv[1:2] == ["start"]   # start refuses a GIT_CONFIG it finds (#674)
    if not late:
        os.environ.setdefault("GIT_CONFIG", canary)

    def note(line):
        data = (line + "\n").encode("utf-8", "replace")
        fd = os.open(log, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)   # an error here goes up: the start fails
        try:
            written = os.write(fd, data)
        finally:
            os.close(fd)
        if written != len(data):   # half a line (a full disk) could hide a BAD: the start fails as well (#756)
            raise OSError(f"the watcher wrote {written} of the {len(data)} bytes of its line to {log}")

    def hook(event, args):
        if late and (event in NO_ENV or event in WITH_ENV):
            os.environ.setdefault("GIT_CONFIG", canary)
        if event in NO_ENV:
            note(f"BAD {script} {event} starts a process without an environment of its own")
        elif event in WITH_ENV:
            at = WITH_ENV[event]
            env = args[at] if len(args) > at else None
            if env is None:
                note(f"BAD {script} {event} no environment given: the process inherits the caller's")
                return
            try:
                keys = [os.fsdecode(k) for k in env]
            except (TypeError, ValueError):
                note(f"BAD {script} {event} the environment cannot be read")
                return
            had = [k for k in keys if k in DROPPED]
            note(f"BAD {script} {event} the environment has {', '.join(had)}" if had else f"OK {script} {event}")

    sys.addaudithook(hook)


_install()
