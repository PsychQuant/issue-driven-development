"""Runs the gate's program with the signals to a process group replaced (#884).

    no-signal.py <how> <program on stdin> [arguments of the program]

  refused   the system answers "not permitted", as it does for a process of another user
  lost      the system answers that the signal was sent, and nothing ends

Only os.killpg is replaced; everything else is the gate as it is. The suite puts a python3 that calls this first in PATH.
"""
import os
import sys

how = sys.argv[1]


def killpg(pgid, sig):
    if how == "refused":
        raise PermissionError(1, "Operation not permitted")


os.killpg = killpg
sys.argv = sys.argv[2:]
exec(compile(sys.stdin.read(), "idd-ci-gate.sh", "exec"), {"__name__": "__main__"})
