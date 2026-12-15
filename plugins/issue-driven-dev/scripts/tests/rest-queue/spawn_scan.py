#!/usr/bin/env python3
"""Every place rest-queue.py, close-stage.py and the modules of lib/ they import (at any depth) can start a process
(#667): each is a call `subprocess.<function>(…, env=child_env(…))` or `…env=git_env()`, where child_env is the
function of lib/ghread.py and git_env the one of lib/reststate.py.

Usage: spawn_scan.py <scripts dir>
Prints `modules <n> calls <m>` and one `BAD <file>:<line> <why>` line for each place that is not allowed.
Exit 0 always: the caller reads the lines.

The scan reads the source; it does not run it. It reports whatever is not on the lists below (verify rounds 2 and 3 of
#667), so that a new way of reaching a module or a function has to be added here by hand, where a person sees it:

imports     only the modules of MODULES and the modules of lib/; `import x`, never `import x as y`; `from m import
            names` only from a module of lib/ or from FROM_OK, never `*`, never a name of GUARDED, never under
            another name when the name is child_env or git_env
names       `os`, `subprocess` and `sys` (GUARDED) occur only as `<name>.<attribute>`, and `os` also as the first
            argument of getattr (below); none is assigned, deleted, defined, a parameter, or passed on
os          `os.<attribute>` where the attribute does not begin with `_` (but `os._exit`, which ends this process and
            starts none), is not a module (MODULE_ATTRS) and is not a function that starts a process (OS_START, and
            any name that begins with exec, spawn or posix_spawn)
sys         `sys.<attribute>` for the attributes of SYS_OK only
subprocess  `subprocess.<function>(…)` for the functions of SUB_START, called, with env= as above; `subprocess.<NAME>`
            for the constants and exception classes of SUB_OTHER; nothing else
attributes  on any value: no attribute named as a module (MODULE_ATTRS: reststate.subprocess, os.sys, sys.modules), and
            no attribute `__x__` outside DUNDER_OK
builtins    no use of the names of NO_NAME (__import__, eval, exec, compile, globals, locals, vars, setattr, delattr,
            breakpoint); `getattr` only as `getattr(<any value>, "__name__"[, default])` (GETATTR_ANY) or as
            `getattr(os, <name>[, default])` where <name> is a string that names no function that starts a process,
            or the variable of a comprehension over a module-level tuple of such strings that is assigned once and
            that no lambda or function between rebinds; no name `__x__` outside DUNDER_NAME_OK
environment `child_env` only as defined in lib/ghread.py and `git_env` only as defined in lib/reststate.py: used
            under that name in the defining module, imported from it under that name, or as `ghread.child_env` /
            `reststate.git_env`; no other definition, assignment or parameter of either name

Not covered, and not claimed: what an allowed module does by itself (ctypes can call any C function; lib/reststate.py
imports it for renameat2), a module outside lib/ that is not on MODULES, and a name built while the program runs by a
form that is not on these lists.
"""
import ast
import os
import sys

MODULES = ("calendar", "contextlib", "ctypes", "errno", "fcntl", "hashlib", "hmac", "html", "json", "math", "os", "re",
           "secrets", "shutil", "stat", "subprocess", "sys", "tempfile", "time", "unicodedata")
FROM_OK = ("html.parser",)   # besides the modules of lib/
GUARDED = ("os", "subprocess", "sys")
MODULE_ATTRS = ("os", "subprocess", "sys", "modules", "pty", "builtins", "importlib")
SUB_START = ("run", "Popen", "call", "check_call", "check_output", "getoutput", "getstatusoutput")
SUB_OTHER = ("PIPE", "DEVNULL", "STDOUT", "TimeoutExpired", "CalledProcessError", "SubprocessError", "CompletedProcess")
OS_START = ("system", "popen", "fork", "forkpty", "startfile")
OS_UNDERSCORE_OK = ("_exit",)   # ends this process, starts none
GETATTR_ANY = ("__name__",)     # an attribute that getattr may read from any value
SYS_OK = ("argv", "dont_write_bytecode", "executable", "exit", "path", "platform", "stderr", "stdin", "stdout")
DUNDER_OK = ("__class__", "__enter__", "__exit__", "__init__", "__name__")
DUNDER_NAME_OK = ("__doc__", "__file__", "__name__", "__slots__")
NO_NAME = ("__import__", "eval", "exec", "compile", "globals", "locals", "vars", "setattr", "delattr", "breakpoint")
ENV_FN = {"child_env": "ghread", "git_env": "reststate"}   # the function → the module of lib/ that defines it
NO_BIND = GUARDED + tuple(ENV_FN) + tuple(ENV_FN.values()) + ("getattr",) + NO_NAME


def starts(name):
    return name in OS_START or name.startswith(("exec", "spawn", "posix_spawn"))


def dunder(name):
    return len(name) > 4 and name.startswith("__") and name.endswith("__")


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
        stores = {}   # name → how many times it is assigned, deleted or bound anywhere in the file
        for node in ast.walk(tree):
            if isinstance(node, ast.Name) and isinstance(node.ctx, (ast.Store, ast.Del)):
                stores[node.id] = stores.get(node.id, 0) + 1
        consts = {}   # module-level NAME = ("a", "b", …): a tuple of strings, assigned once in the whole file
        for stmt in tree.body:
            if isinstance(stmt, ast.Assign) and len(stmt.targets) == 1 and isinstance(stmt.targets[0], ast.Name) \
                    and isinstance(stmt.value, ast.Tuple) and stores.get(stmt.targets[0].id) == 1 \
                    and all(isinstance(e, ast.Constant) and isinstance(e.value, str) for e in stmt.value.elts):
                consts[stmt.targets[0].id] = [e.value for e in stmt.value.elts]
        env_names = {fn for fn, mod in ENV_FN.items() if here == mod}   # the names that are the real functions here

        def report(node, why):
            bad.append(f"{base}:{getattr(node, 'lineno', 0)} {why}")

        def env_ok(call):
            env = [k.value for k in call.keywords if k.arg == "env"]
            if len(env) != 1 or not isinstance(env[0], ast.Call):
                return False
            fn = env[0].func
            if isinstance(fn, ast.Name):
                return fn.id in env_names
            return isinstance(fn, ast.Attribute) and isinstance(fn.value, ast.Name) \
                and ENV_FN.get(fn.attr) == fn.value.id

        def binds(scope, name):
            if isinstance(scope, (ast.Lambda, ast.FunctionDef, ast.AsyncFunctionDef)):
                a = scope.args
                every = a.posonlyargs + a.args + a.kwonlyargs + [x for x in (a.vararg, a.kwarg) if x]
                return any(x.arg == name for x in every)
            return False

        def getattr_ok(call):
            """`getattr(<any value>, "__name__"[, default])`, or `getattr(os, <name>[, default])` with a name that starts no process."""
            if not (isinstance(call, ast.Call) and len(call.args) in (2, 3) and not call.keywords):
                return False
            what = call.args[1]
            if isinstance(what, ast.Constant) and what.value in GETATTR_ANY:
                return True
            if not (isinstance(call.args[0], ast.Name) and call.args[0].id == "os"):
                return False
            if isinstance(what, ast.Constant) and isinstance(what.value, str):
                return not starts(what.value) and not what.value.startswith("_") and what.value not in MODULE_ATTRS
            if not isinstance(what, ast.Name):
                return False
            up = call
            while hasattr(up, "parent"):   # the nearest scope that binds the variable decides
                up = up.parent
                if binds(up, what.id):
                    return False
                for gen in getattr(up, "generators", []):
                    names = [n.id for n in ast.walk(gen.target) if isinstance(n, ast.Name)]
                    if what.id in names:
                        return (isinstance(gen.target, ast.Name) and isinstance(gen.iter, ast.Name)
                                and gen.iter.id in consts
                                and not any(starts(v) or v.startswith("_") or v in MODULE_ATTRS for v in consts[gen.iter.id]))
            return False

        for node in ast.walk(tree):
            parent = getattr(node, "parent", None)
            if isinstance(node, ast.Import):
                for a in node.names:
                    root = a.name.split(".")[0]
                    if a.asname:
                        report(node, f"imports {a.name} as {a.asname}")
                    if lib_file(a.name):
                        todo.append(lib_file(a.name))
                    elif root not in MODULES:
                        report(node, f"imports {a.name}, which is not a module of the scan's list")
            elif isinstance(node, ast.ImportFrom):
                module = node.module or ""
                root = module.split(".")[0]
                if node.level or not (lib_file(module) or module in FROM_OK):
                    report(node, f"imports names from {module or 'a relative module'}")
                for a in node.names:
                    if a.name == "*":
                        report(node, f"imports * from {module}")
                    elif a.name in GUARDED or a.name in MODULE_ATTRS or a.asname in NO_BIND:
                        report(node, f"imports {a.name} from {module}" + (f" as {a.asname}" if a.asname else ""))
                    elif a.name in ENV_FN:
                        if root == ENV_FN[a.name] and a.asname in (None, a.name):
                            env_names.add(a.name)
                        else:
                            report(node, f"imports {a.name} from {module} as {a.asname or a.name}")
                    elif a.name in NO_BIND:
                        report(node, f"imports {a.name} from {module}")
                if lib_file(module):
                    todo.append(lib_file(module))
            elif isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
                if node.name in ENV_FN:
                    if not (here == ENV_FN[node.name] and isinstance(parent, ast.Module)):
                        report(node, f"defines {node.name}")
                elif node.name in NO_BIND:
                    report(node, f"defines {node.name}")
            elif isinstance(node, ast.arg):
                if node.arg in NO_BIND:
                    report(node, f"has a parameter named {node.arg}")
            elif isinstance(node, (ast.Global, ast.Nonlocal)):
                for name in node.names:
                    if name in NO_BIND:
                        report(node, f"declares {name} global or nonlocal")
            elif isinstance(node, ast.Attribute):
                if node.attr in MODULE_ATTRS:
                    report(node, f"reaches a module through the attribute .{node.attr}")
                elif dunder(node.attr) and node.attr not in DUNDER_OK:
                    report(node, f"uses the attribute .{node.attr}")
            elif isinstance(node, ast.Name):
                attr_of = parent if isinstance(parent, ast.Attribute) and parent.value is node else None
                if isinstance(node.ctx, (ast.Store, ast.Del)):
                    if node.id in NO_BIND:
                        report(node, f"assigns {node.id}")
                elif node.id in NO_NAME:
                    report(node, f"uses {node.id}")
                elif dunder(node.id) and node.id not in DUNDER_NAME_OK:
                    report(node, f"uses the name {node.id}")
                elif node.id == "getattr":
                    if not (isinstance(parent, ast.Call) and parent.func is node and getattr_ok(parent)):
                        report(node, "uses getattr other than as getattr(os, <a name that starts no process>)")
                elif node.id == "subprocess":
                    if attr_of is None:
                        report(node, "uses the name subprocess other than as subprocess.<name>")
                    elif attr_of.attr in SUB_START:
                        call = getattr(attr_of, "parent", None)
                        if isinstance(call, ast.Call) and call.func is attr_of:
                            calls += 1
                            if not env_ok(call):
                                report(node, f"subprocess.{attr_of.attr} without env=child_env(...) of lib/ghread.py "
                                             "or env=git_env() of lib/reststate.py")
                        else:
                            report(node, f"uses subprocess.{attr_of.attr} other than by calling it")
                    elif attr_of.attr not in SUB_OTHER:
                        report(node, f"subprocess.{attr_of.attr}")
                elif node.id == "os":
                    if attr_of is not None:
                        if starts(attr_of.attr):
                            report(node, f"os.{attr_of.attr}")
                        elif attr_of.attr.startswith("_") and attr_of.attr not in OS_UNDERSCORE_OK:
                            report(node, f"os.{attr_of.attr}")
                    elif not (isinstance(parent, ast.Call) and parent.args and parent.args[0] is node
                              and isinstance(parent.func, ast.Name) and parent.func.id == "getattr"):
                        report(node, "uses the name os other than as os.<name>")
                elif node.id == "sys":
                    if attr_of is None:
                        report(node, "uses the name sys other than as sys.<name>")
                    elif attr_of.attr not in SYS_OK and attr_of.attr not in MODULE_ATTRS:
                        report(node, f"sys.{attr_of.attr}")
                elif node.id in ENV_FN and node.id not in env_names:
                    report(node, f"{node.id} is not the function of lib/{ENV_FN[node.id]}.py here")
    return len(seen), calls, bad


if __name__ == "__main__":
    modules, calls, bad = scan(sys.argv[1])
    print(f"modules {modules} calls {calls}")
    for line in bad:
        print("BAD", line)
