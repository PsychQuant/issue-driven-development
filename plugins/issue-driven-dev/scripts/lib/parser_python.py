#!/usr/bin/env python3
"""parser_python.py — a python3 that has the Markdown parser the plugin pins, for a script whose own has not (#580, #352).

The first python3 on PATH can lack the parser, one from a project's .venv/bin for example. The search is that of
gh-egress.sh: the absolute entries of PATH in their order, each asked with `mention_scan_text.py --probe`, which looks at the
versions too. The one that answers yes does the work; when it then fails, no other one is asked.

    find()                         its path. Raises ImportError, with the reason to print, when no python3 has the parser
    call(module, function, *args)  what this function of a module of this directory returns there; the arguments and the
                                   answer travel as JSON. Raises CalledProcessError when the function fails
"""
import json
import os
import subprocess

from mention_scan_text import PINNED

HERE = os.path.dirname(os.path.abspath(__file__))
CALL = """import importlib, json, sys
sys.path.insert(0, sys.argv[1])
from mention_scan_text import add_user_site
add_user_site()
print(json.dumps(getattr(importlib.import_module(sys.argv[2]), sys.argv[3])(*json.load(sys.stdin))))"""


def find():
    for folder in os.environ.get("PATH", "").split(os.pathsep):
        python = os.path.join(folder, "python3")
        if os.path.isabs(folder) and os.path.isfile(python) and os.access(python, os.X_OK):
            try:
                if subprocess.run([python, "-I", "-B", os.path.join(HERE, "mention_scan_text.py"), "--probe"],
                                  stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
                    return python
            except OSError:   # a file that is no program
                pass
    raise ImportError("no python3 on PATH has markdown-it-py %s and linkify-it-py %s (scripts/requirements-egress.txt)"
                      % (PINNED["markdown-it-py"], PINNED["linkify-it-py"]))


def call(module, function, *args):
    done = subprocess.run([find(), "-I", "-B", "-c", CALL, HERE, module, function], input=json.dumps(args).encode(),
                          stdout=subprocess.PIPE, check=True)
    return json.loads(done.stdout.decode())
