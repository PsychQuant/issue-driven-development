"""Runs a script of the plugin whose probe of the cross-model seat runs out of time and cannot end the call (#877).

    probe-end.py <how> <script> [arguments of the script]

<how> says what happens between the last look at the call and the signal that ends it:
  ended      the call has just ended and nobody has collected it. The signal is the real one: macOS refuses it (EPERM).
  eperm      the call is over and the system answers "not permitted", on every platform
  esrch      the call is over and the system answers "no such process group"
  refused    the system answers "not permitted" and the call goes on

Only the wait for the call (a program named probe-call) and the signal are replaced; everything else is the script as
it is. The waiting time before the signal is left out, so that a case takes no 35 seconds.
"""
import os
import runpy
import signal
import subprocess
import sys
import time

how, script = sys.argv[1:3]
real_wait, real_killpg, timed_out = subprocess.Popen.wait, os.killpg, set()


def collected_by_nobody(pid):
    said = subprocess.run(["ps", "-o", "stat=", "-p", str(pid)], stdout=subprocess.PIPE).stdout
    return said.strip().startswith(b"Z")


def wait(self, timeout=None):
    ours = isinstance(self.args, list) and os.path.basename(str(self.args[0])) == "probe-call"
    if not ours or self.pid in timed_out:
        return real_wait(self, timeout)
    timed_out.add(self.pid)
    end = time.monotonic() + 60
    while how == "ended" and not collected_by_nobody(self.pid):
        if time.monotonic() > end:
            sys.exit("probe-end.py: the call did not end within 60 s")
        time.sleep(0.02)
    raise subprocess.TimeoutExpired(self.args, timeout)


def killpg(pid, sig):
    if how in ("eperm", "esrch"):
        real_killpg(pid, signal.SIGKILL)
    if how == "esrch":
        raise ProcessLookupError(3, "No such process")
    if how in ("eperm", "refused"):
        raise PermissionError(1, "Operation not permitted")
    return real_killpg(pid, sig)


subprocess.Popen.wait, os.killpg = wait, killpg
sys.argv = [script] + sys.argv[3:]
sys.path[0] = os.path.dirname(os.path.abspath(script))
runpy.run_path(script, run_name="__main__")
