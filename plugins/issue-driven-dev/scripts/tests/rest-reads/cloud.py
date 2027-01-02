#!/usr/bin/env python3
"""cloud.py <subcommand> [arguments] — a subcommand of rest-queue.py as a cloud session would run it.

main() of rest-queue.py refuses every subcommand in a cloud session until the rest of #995 is done. The code for a cloud
session behind that refusal is tested by calling the function of the subcommand itself, in a process that is a cloud session
(CLAUDE_CODE_REMOTE=true), so that the product has no switch that goes around the refusal.
"""
import importlib.util
import os
import sys

os.environ["CLAUDE_CODE_REMOTE"] = "true"
spec = importlib.util.spec_from_file_location("rest_queue", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "rest-queue.py"))
rq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rq)
try:
    sys.exit(rq.COMMANDS[sys.argv[1]](sys.argv[2:]))
except rq.Stop as exc:
    print(f"rest-queue: {exc}", file=sys.stderr)
    sys.exit(3)
