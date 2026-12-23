"""Runs a script of the plugin whose probe of the cross-model seat runs out of time and cannot end the call (#877).

    probe-end.py <how> <script> [arguments of the script]

<how> says what happens between the last look at the call and the signal that ends it:
  ended      the call has just ended and nobody has collected it. The signal is the real one: macOS refuses it (EPERM).
  eperm      the call is over and the system answers "not permitted", on every platform
  esrch      the call is over and the system answers "no such process group"
  refused    the system answers "not permitted" and the call goes on
  writes     as refused, and the call writes a file into the folder of the probe in the moment that folder is removed
  in-time    the call ends in time, and a file comes into the folder in that moment

Only the wait for the call (a program named probe-call), the signal and that moment are replaced; everything else is the
script as it is. The waiting time before the signal is left out, so that a case takes no 35 seconds. The limits of the
waits after it and the sleeps are added up, not timed: more than the five seconds of the specification in all ends the
script with an error.
"""
import contextlib
import os
import runpy
import shutil   # noqa: F401 — before os.rmdir is replaced: it looks at the functions of os when it is loaded
import signal
import subprocess
import sys
import tempfile
import time

how, script = sys.argv[1:3]
real_wait, real_killpg, real_rmdir, real_sleep = subprocess.Popen.wait, os.killpg, os.rmdir, time.sleep
timed_out, waited = set(), 0


def count(seconds):
    global waited
    if seconds is None or waited + seconds > 5:
        sys.exit(f"probe-end.py: the script waits {seconds} s after {waited} s, more than 5 s in all")
    waited += seconds


def collected_by_nobody(pid):
    said = subprocess.run(["ps", "-o", "stat=", "-p", str(pid)], stdout=subprocess.PIPE).stdout
    return said.strip().startswith(b"Z")


def wait(self, timeout=None):
    ours = isinstance(self.args, list) and os.path.basename(str(self.args[0])) == "probe-call"
    if not ours or how == "in-time":
        return real_wait(self, timeout)
    if self.pid in timed_out:
        count(timeout)
        time.sleep = real_sleep   # a wait with a limit sleeps itself
        try:
            return real_wait(self, timeout)
        finally:
            time.sleep = count
    timed_out.add(self.pid)
    end = time.monotonic() + 60
    while how == "ended" and not collected_by_nobody(self.pid):
        if time.monotonic() > end:
            sys.exit("probe-end.py: the call did not end within 60 s")
        real_sleep(0.02)
    time.sleep = count
    raise subprocess.TimeoutExpired(self.args, timeout)


def killpg(pid, sig):
    if how in ("eperm", "esrch"):
        with contextlib.suppress(PermissionError, ProcessLookupError):   # it may have ended by itself
            real_killpg(pid, signal.SIGKILL)
    if how == "esrch":
        raise ProcessLookupError(3, "No such process")
    if how in ("eperm", "refused", "writes"):
        raise PermissionError(1, "Operation not permitted")
    return real_killpg(pid, sig)


def rmdir(path, **where):
    name = os.path.basename(path)
    if name.startswith("idd-codex-probe-"):
        time.sleep = real_sleep   # the probe is over
        if how in ("writes", "in-time"):
            open(os.path.join(tempfile.gettempdir(), name, "late"), "w").close()
    return real_rmdir(path, **where)


subprocess.Popen.wait, os.killpg, os.rmdir = wait, killpg, rmdir
sys.argv = [script] + sys.argv[3:]
sys.path[0] = os.path.dirname(os.path.abspath(script))
runpy.run_path(script, run_name="__main__")
