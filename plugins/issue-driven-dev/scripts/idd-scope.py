#!/usr/bin/env python3
"""Resolve the native idd-all scope before any issue, branch or PR is created.

This router does not authorize execution. The canonical phases and gates still
run. Scope is independent of the runtime, dispatch, and attendance.
"""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE / "lib"))
import cloudsession  # noqa: E402

ROOT = re.compile(r"#[1-9][0-9]{0,8}")
SCOPES = ("chain", "node")
MAX_ROOTS = 10


class Refuse(ValueError):
    pass


def one_scope(value):
    if value not in SCOPES:
        raise Refuse("scope must be chain or node")
    return value


def resolve(argv):
    scope = None
    normalized = []
    positionals = []
    flags = set()
    cwd = None
    bfs = False
    # Treat a leading bare selector as reserved. Description text itself is
    # an opaque single argument, not split or reinterpreted as flags.
    if argv and argv[0] in SCOPES:
        scope, argv = argv[0], argv[1:]
    i = 0
    while i < len(argv):
        arg = argv[i]
        i += 1
        key, delim, val = arg.partition("=")
        if key in ("--scope", "--cwd", "--stop"):
            if key in flags:
                raise Refuse("duplicate option " + key)
            flags.add(key)
            if not delim:
                if i == len(argv) or argv[i].startswith("--"):
                    raise Refuse(key + " needs a value")
                val = argv[i]
                i += 1
            if not val:
                raise Refuse(key + " needs a value")
            if key == "--scope":
                if scope is not None:
                    raise Refuse("choose scope only once")
                scope = one_scope(val)
            elif key == "--cwd":
                cwd = val
                normalized.extend((key, val))
            else:
                normalized.extend((key, val))
        elif arg == "--bfs":
            if bfs:
                raise Refuse("duplicate option --bfs")
            bfs = True
        else:
            normalized.append(arg)
            if arg.startswith("--"):
                flags.add(arg)
            else:
                positionals.append(arg)

    # The existing parser owns supported native flags, rest classification,
    # and cloud internal/rest rejection. Its failure is never ignored.
    p = subprocess.run([sys.executable, str(HERE / "rest-queue.py"), "args", "--", *normalized],
                       capture_output=True, text=True)
    try:
        classified = json.loads(p.stdout)
    except (ValueError, TypeError):
        raise Refuse("canonical argument preflight did not return a result")
    if p.returncode or classified.get("mode") == "refuse":
        raise Refuse(classified.get("reason", "canonical argument preflight refused"))
    if classified.get("mode") not in ("rest", "other"):
        raise Refuse("unknown canonical argument classification")
    result = {"argv": normalized, "roots": [], "chain_args": [], "write_authorized": False}

    if classified["mode"] == "rest":
        if scope == "chain" or bfs:
            raise Refuse("rest is backlog selection, not a cluster; chain rest is not yet supported")
        if not positionals and scope is not None:
            raise Refuse("name an issue or explicitly use rest with scope node")
        return dict(result, route="rest", scope="node", scope_source="rest")
    if "--in-chain" in flags:
        if scope is not None or bfs:
            raise Refuse("internal chain child cannot select a new scope")
        if len(positionals) != 1 or not ROOT.fullmatch(positionals[0]):
            raise Refuse("internal chain child must name exactly one issue")
        return dict(result, route="internal-node", scope="node", scope_source="parent")

    cfg = subprocess.run(["bash", str(HERE / "find-idd-config.sh"), "path",
                          "--cwd", cwd or os.getcwd()], capture_output=True, text=True)
    if cfg.returncode not in (0, 1):
        raise Refuse("target configuration cannot be resolved")
    settings = {}
    if cfg.returncode == 0:
        try:
            settings = json.loads(Path(cfg.stdout.rstrip("\n")).read_text(encoding="utf-8"))
            if not isinstance(settings, dict):
                raise ValueError("expected object")
        except (OSError, ValueError, TypeError) as exc:
            raise Refuse("target configuration cannot be read") from exc
    if scope is None:
        scope = one_scope(settings.get("task_scope", "chain"))
        source = "config" if "task_scope" in settings else "default"
    else:
        source = "flag"
    result.update(scope=scope, scope_source=source)
    if scope == "node":
        if bfs:
            raise Refuse("--bfs is only for chain scope")
        return dict(result, route="node")

    # The native chain runner is local and PR-only. Refuse rather than discard
    # user options it cannot honor or impersonate a cloud capability.
    if cloudsession.is_cloud():
        raise Refuse("native cloud chain is unavailable; choose node explicitly or use a proven portable chain executor")
    if settings.get("pr_policy") in ("never", "ask") and "--pr" not in flags:
        raise Refuse("chain is PR-only but target pr_policy requires a choice; use node or explicitly request --pr")
    if flags & {"--no-pr", "--stop", "--keep-branch"}:
        raise Refuse("chain cannot honor this node option; choose node explicitly")
    roots = [int(a[1:]) for a in positionals if ROOT.fullmatch(a)]
    if roots:
        if len(roots) != len(positionals) or len(set(roots)) != len(roots):
            raise Refuse("chain roots must be distinct issue numbers")
        if len(roots) > MAX_ROOTS:
            raise Refuse("chain is limited to ten roots and members")
    elif len(positionals) != 1 or positionals[0].startswith("#"):
        raise Refuse("chain requires named roots or one new issue description")
    # No opaque positional text passes to the cluster worker. New requests
    # enter canonical idd-issue first, followed by exact issue readback.
    chain_args = [f"#{n}" for n in roots]
    k = 0
    while k < len(normalized):
        token = normalized[k]
        k += 1
        if token == "--cwd":
            chain_args.extend((token, normalized[k]))
            k += 1
        elif token in ("--review", "--accept-no-cross-model"):
            chain_args.append(token)
    if bfs:
        chain_args.append("--bfs")
    return dict(result, route="chain-existing" if roots else "chain-new",
                roots=roots, chain_args=chain_args,
                description=None if roots else positionals[0])


def main():
    try:
        argv = sys.argv[1:]
        if argv[:1] != ["--"]:
            raise Refuse("pass original invocation arguments after --")
        result = resolve(argv[1:])
        code = 0
    except (Refuse, OSError) as exc:
        result = {"route": "refuse", "reason": str(exc), "write_authorized": False}
        code = 1
    print(json.dumps(result, ensure_ascii=True))
    return code


if __name__ == "__main__":
    sys.exit(main())
