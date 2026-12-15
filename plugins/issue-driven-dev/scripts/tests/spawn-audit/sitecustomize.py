"""Watches every process rest-queue.py and close-stage.py start while the suites run them (#667).

Python imports a module named sitecustomize when it starts. The rest-queue and close-stage suites put this folder on
PYTHONPATH and name a log in IDD_SPAWN_AUDIT; in a process whose script is one of the two helpers, this file then adds
an audit hook (sys.addaudithook), which the interpreter calls for each process the program starts, however the code
that starts it is written. The hook writes one line to the log for each start:

    OK <helper> <event>          the process was given an environment, and it has no GIT_CONFIG
    BAD <helper> <event> <why>   anything else: no environment given (the caller's would be inherited), an environment
                                 that has GIT_CONFIG, or a start that takes no environment at all (os.system, a fork)

The hook only writes; it never stops the helper. The suites read the log: a BAD line fails them.

What it does not see: a path of the helpers no scenario runs, and a process started without the interpreter knowing
(ctypes calling the C library). It replaces the scan of the source that verify rounds 2 to 4 of #667 kept finding
ways past: what is checked here is what the process got, not how the code reads.
"""
import os
import sys

HELPERS = ("rest-queue.py", "close-stage.py")
DROPPED = ("GIT_CONFIG",)
NO_ENV = ("os.system", "os.fork", "os.forkpty", "os.startfile", "pty.spawn")   # starts that take no environment
WITH_ENV = {"subprocess.Popen": 3, "os.exec": 2, "os.posix_spawn": 2, "os.spawn": 3}   # event → where its env is


def _install():
    log = os.environ.get("IDD_SPAWN_AUDIT")
    script = os.path.basename(sys.argv[0]) if getattr(sys, "argv", None) else ""
    if not log or script not in HELPERS:
        return

    def note(line):
        try:
            fd = os.open(log, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
            try:
                os.write(fd, (line + "\n").encode("utf-8", "replace"))
            finally:
                os.close(fd)
        except OSError:
            pass

    def hook(event, args):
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
