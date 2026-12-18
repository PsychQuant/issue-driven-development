"""Turns one pause of close-stage.py into a wait for the test (#757).

The close-stage suite puts this folder first on PYTHONPATH for one call and sets IDD_TEST_SLEEP_GATE to
"<seconds>:<paused file>:<go file>". In close-stage.py, a time.sleep of exactly those seconds (the pause a test seam
such as IDD_REST_SLEEP_LOCKED asks for) then writes the paused file and waits until the go file exists (at most 300 s)
instead of sleeping. The test knows from the paused file that the program has reached that point, and lets it go on
when it is ready: the order of the two processes no longer depends on how fast the machine starts Python.

Python imports only the first module named sitecustomize it finds, so this one first runs the next one on the path
(the watcher of ../../spawn-audit, which the suite puts on PYTHONPATH for every call).
"""
import os
import sys
import time


def _chain():
    here = os.path.dirname(os.path.abspath(__file__))
    for d in sys.path:
        path = os.path.join(os.path.abspath(d or "."), "sitecustomize.py")
        if os.path.dirname(path) != here and os.path.isfile(path):
            # Not runpy.run_path: it sets sys.argv[0] to the file it runs, and the watcher, which looks at sys.argv[0]
            # for the helper's name, would then watch nothing.
            with open(path, "rb") as fh:
                code = compile(fh.read(), path, "exec")
            exec(code, {"__name__": "sitecustomize", "__file__": path, "__builtins__": __builtins__})
            return


def _install():
    gate = os.environ.get("IDD_TEST_SLEEP_GATE", "")
    script = os.path.basename(sys.argv[0]) if getattr(sys, "argv", None) else ""
    if not gate or script != "close-stage.py":
        return
    seconds, paused, go = gate.split(":", 2)
    seconds = float(seconds)
    real = time.sleep

    def sleep(secs):
        if float(secs) != seconds:
            return real(secs)
        open(paused, "w").close()
        end = time.monotonic() + 300
        while not os.path.exists(go) and time.monotonic() < end:
            real(0.05)

    time.sleep = sleep


_chain()
_install()
