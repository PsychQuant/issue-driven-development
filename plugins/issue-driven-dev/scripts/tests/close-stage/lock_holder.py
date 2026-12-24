"""A child process that holds the lock of an issue until the code under test asks for it (#620).

The tests of the lock used to hold it for a second and to check that at least 0.7 s went by, which a busy machine can
break. Nothing here is timed: the child lets the lock go only after the parent has asked for it, and what counts is the
order. A writer that does not take the lock never asks, whatever the load is.

  with lock_holder.held(m, cwd, n) as seen:   # m: close-stage.py as a module
      ...the call under test...
  seen == ["waited"]    it asked for the lock while the child held it, and got it after the child had let go
  seen == []            it never asked

change={"run_id": "x"}: the child writes these keys into the run state, or into the JSON file `into` when one is given,
right before it lets go, that is after the call asked for the lock and before it has it.
"""
import contextlib
import fcntl
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

LIMIT = 300   # seconds after which a wait gives up, so that a failure ends the suite and does not hang it


def wait_for(path):
    end = time.monotonic() + LIMIT
    while not os.path.exists(path):
        if time.monotonic() > end:
            return False
        time.sleep(0.01)
    return True


@contextlib.contextmanager
def held(m, cwd, n, change=None, into=None):
    d = tempfile.mkdtemp(prefix="lock-holder-")
    asked, let_go = os.path.join(d, "asked"), os.path.join(d, "let-go")
    child = subprocess.Popen([sys.executable, os.path.abspath(__file__), m.lock_path(cwd, n), d,
                              into or m.state_path(cwd, n), json.dumps(change or {})])
    seen, real = [], fcntl.flock

    def flock(fd, op):
        if op & fcntl.LOCK_EX and not os.path.exists(asked):
            open(asked, "w").close()
            real(fd, op)
            seen.append("waited" if os.path.exists(let_go) else "did not wait")
        else:
            real(fd, op)

    try:
        assert wait_for(os.path.join(d, "held")), "the child did not get the lock"
        fcntl.flock = flock
        yield seen
    finally:
        fcntl.flock = real
        open(asked, "w").close()
        child.wait()
        shutil.rmtree(d, ignore_errors=True)


def main(lock, d, into, change):
    fd = os.open(lock, os.O_RDWR | os.O_CREAT, 0o600)
    fcntl.flock(fd, fcntl.LOCK_EX)
    open(os.path.join(d, "held"), "w").close()
    wait_for(os.path.join(d, "asked"))
    if json.loads(change):
        with open(into, encoding="utf-8") as fh:
            st = json.load(fh)
        st.update(json.loads(change))
        with open(into, "w", encoding="utf-8") as fh:
            json.dump(st, fh)
    open(os.path.join(d, "let-go"), "w").close()   # and the lock goes with this process


if __name__ == "__main__":
    main(*sys.argv[1:])
