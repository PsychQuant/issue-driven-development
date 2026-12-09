#!/usr/bin/env python3
"""Every place rest-queue.py, close-stage.py and the modules of lib/ they import (at any depth) can start a process
(#667): each is a call `subprocess.<function>(…, env=child_env(…))` or `…env=git_env()`, where child_env is the
function of lib/ghread.py and git_env the one of lib/reststate.py. The scan fails closed: what is not on its list of
allowed forms is reported (verify round 2 of #667).

Usage: spawn_scan.py <scripts dir>
Prints `modules <n> calls <m>` and one `BAD <file>:<line> <why>` line for each place that is not allowed.
Exit 0 always: the caller reads the lines.

Allowed, and nothing else:
- `import subprocess` and `import os`, without another name;
- the name `subprocess` only as `subprocess.<function>(…)` with env= as above, or as `subprocess.<NAME>` for the
  constants and exception classes of SUB_OTHER;
- the name `os` only as `os.<attribute>` where the attribute is not a function that starts a process (OS_START, and
  any name that starts with exec, spawn or posix_spawn), or as the first argument of `getattr(os, <name>[, default])`
  where <name> is a string that is not such a function, or the variable of a comprehension over a module-level tuple
  of such strings;
- `from os import <names>` only for names that do not start a process; never `from os import *`;
- no `from subprocess import …`; no import of a module of NO_MODULE; no call of `__import__`, `eval` or `exec`;
- `child_env` only as defined in lib/ghread.py and `git_env` only as defined in lib/reststate.py: used under that
  name in the defining module, imported from it under that name, or as `ghread.child_env` / `reststate.git_env`;
  no other definition or assignment of either name.
Not covered: a process started through ctypes (lib/reststate.py imports it for renameat2), or by a module outside
lib/ that these modules import.
"""
import ast
import os
import sys

SUB_START = ("run", "Popen", "call", "check_call", "check_output", "getoutput", "getstatusoutput")
SUB_OTHER = ("PIPE", "DEVNULL", "STDOUT", "TimeoutExpired", "CalledProcessError", "SubprocessError", "CompletedProcess")
OS_START = ("system", "popen", "fork", "forkpty", "startfile")
NO_MODULE = ("pty", "asyncio", "multiprocessing", "importlib", "runpy", "concurrent", "_posixsubprocess", "imp",
             "pkgutil", "zipimport", "code", "codeop")
ENV_FN = {"child_env": "ghread", "git_env": "reststate"}   # the function → the module of lib/ that defines it


def starts(name):
    return name in OS_START or name.startswith(("exec", "spawn", "posix_spawn"))


def scan(scripts):
    lib = os.path.join(scripts, "lib")
    todo = [os.path.join(scripts, "rest-queue.py"), os.path.join(scripts, "close-stage.py")]
    seen, bad, calls = set(), [], 0

    def lib_file(module):
        path = os.path.join(lib, (module or "").split(".")[0] + ".py")
        return path if os.path.isfile(path) else None

    while todo:
        path = todo.pop()
        if path in seen:
            continue
        seen.add(path)
        base = os.path.basename(path)
        here = base[:-3] if os.path.dirname(path) == lib else None   # the lib module this file is, if any
        tree = ast.parse(open(path, encoding="utf-8").read(), path)
        for node in ast.walk(tree):
            for child in ast.iter_child_nodes(node):
                child.parent = node
        consts = {}   # module-level NAME = ("a", "b", …)
        for stmt in tree.body:
            if isinstance(stmt, ast.Assign) and len(stmt.targets) == 1 and isinstance(stmt.targets[0], ast.Name) \
                    and isinstance(stmt.value, (ast.Tuple, ast.List)) \
                    and all(isinstance(e, ast.Constant) and isinstance(e.value, str) for e in stmt.value.elts):
                consts[stmt.targets[0].id] = [e.value for e in stmt.value.elts]
        env_names = {fn for fn, mod in ENV_FN.items() if here == mod}   # the names that are the real functions here

        def report(node, why):
            bad.append(f"{base}:{getattr(node, 'lineno', 0)} {why}")

        def env_ok(call):
            env = [k.value for k in call.keywords if k.arg == "env"]
            if not env or not isinstance(env[0], ast.Call):
                return False
            fn = env[0].func
            if isinstance(fn, ast.Name):
                return fn.id in env_names
            return isinstance(fn, ast.Attribute) and isinstance(fn.value, ast.Name) \
                and ENV_FN.get(fn.attr) == fn.value.id

        def getattr_ok(name_node):
            call = name_node.parent
            if not (isinstance(call, ast.Call) and isinstance(call.func, ast.Name) and call.func.id == "getattr"
                    and call.args and call.args[0] is name_node and len(call.args) in (2, 3)):
                return False
            what = call.args[1]
            if isinstance(what, ast.Constant) and isinstance(what.value, str):
                return not starts(what.value)
            if not isinstance(what, ast.Name):
                return False
            up = call
            while hasattr(up, "parent"):   # the comprehension that binds the variable
                up = up.parent
                for gen in getattr(up, "generators", []):
                    if isinstance(gen.target, ast.Name) and gen.target.id == what.id and isinstance(gen.iter, ast.Name):
                        return gen.iter.id in consts and not any(starts(v) for v in consts[gen.iter.id])
            return False

        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for a in node.names:
                    root = a.name.split(".")[0]
                    if root in NO_MODULE:
                        report(node, f"imports {a.name}")
                    if root in ("os", "subprocess") and a.asname and a.asname != root:
                        report(node, f"imports {a.name} as {a.asname}")
                    if lib_file(a.name):
                        todo.append(lib_file(a.name))
            elif isinstance(node, ast.ImportFrom):
                root = (node.module or "").split(".")[0]
                if root in NO_MODULE:
                    report(node, f"imports from {node.module}")
                if root == "subprocess":
                    report(node, "imports names from subprocess")
                if root == "os" and node.module == "os":
                    for a in node.names:
                        if a.name == "*" or starts(a.name):
                            report(node, f"imports {a.name} from os")
                for a in node.names:
                    if a.name in ENV_FN:
                        if root == ENV_FN[a.name] and (a.asname in (None, a.name)):
                            env_names.add(a.name)
                        else:
                            report(node, f"imports {a.name} from {node.module} as {a.asname or a.name}")
                    elif a.asname in ENV_FN:
                        report(node, f"imports {a.name} as {a.asname}")
                if lib_file(node.module):
                    todo.append(lib_file(node.module))
            elif isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
                if node.name in ENV_FN and not (here == ENV_FN[node.name] and isinstance(node.parent, ast.Module)):
                    report(node, f"defines {node.name}")
                if node.name in ("os", "subprocess"):
                    report(node, f"defines {node.name}")
            elif isinstance(node, ast.arg):
                if node.arg in ENV_FN or node.arg in ("os", "subprocess"):
                    report(node, f"has a parameter named {node.arg}")
            elif isinstance(node, ast.Name):
                parent = getattr(node, "parent", None)
                if isinstance(node.ctx, (ast.Store, ast.Del)):
                    if node.id in ENV_FN or node.id in ("os", "subprocess", "ghread", "reststate"):
                        report(node, f"assigns {node.id}")
                elif node.id in ("__import__", "eval", "exec"):
                    report(node, f"uses {node.id}")
                elif node.id == "subprocess":
                    if not (isinstance(parent, ast.Attribute) and parent.value is node):
                        report(node, "uses the name subprocess other than as subprocess.<name>")
                    elif parent.attr in SUB_START:
                        call = getattr(parent, "parent", None)
                        if isinstance(call, ast.Call) and call.func is parent:
                            calls += 1
                            if not env_ok(call):
                                report(node, f"subprocess.{parent.attr} without env=child_env(...) of lib/ghread.py "
                                             "or env=git_env() of lib/reststate.py")
                        else:
                            report(node, f"uses subprocess.{parent.attr} other than by calling it")
                    elif parent.attr not in SUB_OTHER:
                        report(node, f"subprocess.{parent.attr}")
                elif node.id == "os":
                    if isinstance(parent, ast.Attribute) and parent.value is node:
                        if starts(parent.attr):
                            report(node, f"os.{parent.attr}")
                    elif not getattr_ok(node):
                        report(node, "uses the name os other than as os.<name>")
                elif node.id in ENV_FN and node.id not in env_names:
                    report(node, f"{node.id} is not the function of lib/{ENV_FN[node.id]}.py here")
    return len(seen), calls, bad


if __name__ == "__main__":
    modules, calls, bad = scan(sys.argv[1])
    print(f"modules {modules} calls {calls}")
    for line in bad:
        print("BAD", line)
