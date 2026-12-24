#!/usr/bin/env python3
"""interrupt.py <process|group|ignored> <command…> (#744) — SIGINT for a command once its spectra works.

The spectra of the test writes its process number to $STARTED and goes on until the file $GO is there. The signal goes to
the command alone, or to everything it started as well, as Ctrl-C does. With `ignored` the command inherits a SIGINT that
is ignored, as a shell script gives it to what it starts with `&`; then $GO is made. Prints how the command ended.
"""
import os
import signal
import subprocess
import sys
import time

target, command = sys.argv[1], sys.argv[2:]
started = os.environ["STARTED"]
# The shell that runs the test can ignore SIGINT itself.
signal.signal(signal.SIGINT, signal.SIG_IGN if target == "ignored" else signal.SIG_DFL)
run = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                       start_new_session=True)
number, limit = "", time.monotonic() + 60
while not number.endswith("\n"):
    if time.monotonic() > limit or run.poll() is not None:
        run.kill()
        sys.exit("spectra was not started")
    time.sleep(0.02)
    if os.path.exists(started):
        with open(started) as file:
            number = file.read()
if target == "group":
    os.killpg(run.pid, signal.SIGINT)
else:
    run.send_signal(signal.SIGINT)
if target == "ignored":
    time.sleep(0.5)
    open(os.environ["GO"], "w").close()
try:
    output = run.communicate(timeout=60)[0].decode().strip()
except subprocess.TimeoutExpired:
    os.killpg(run.pid, signal.SIGKILL)
    sys.exit("the command did not end")
try:
    os.kill(int(number), 0)
    spectra = "still runs"
except ProcessLookupError:
    spectra = "has ended"
ended = f"exit {run.returncode}" if run.returncode >= 0 else f"ended by signal {-run.returncode}"
print(f"{ended}, stdout [{output}], spectra {spectra}")
