#!/usr/bin/env python3
"""leftover-change.py — the open Spectra change that an interrupted run left behind (#497).

`idd-plan` found such a change, named it in the plan, and `idd-implement` applied it once the plan was approved, although
nobody had seen its proposal and its spec delta. idd-plan now asks which of two things to do with it, and this script
does them.

usage:
  leftover-change.py show    --cwd DIR --issue N --out FILE
  leftover-change.py discard --cwd DIR --issue N

Which change it is: the one `spec-change.py open-change` names, and no other. A parked change is unparked first.

show      writes the text of a comment to FILE: every .md file of the change (the proposal, the spec delta, the tasks),
          each in a code fence that nothing in it can end. Changes nothing else. `.openspec.yaml` is left out, since it
          holds the author's address.
discard   moves the directory of the change to `idd-discarded-changes/<change>-<time>/` in the git directory, where it is no
          longer open and can still be read. When HEAD holds files of it, their removal is committed on the current
          branch; when that commit fails, the change is put back. Nothing else of the working tree or the index changes.

stdout — one line of JSON:
  {"status": "ok", "change": NAME, "dir": PATH, "files": […], "out": FILE}               show
  {"status": "ok", "change": NAME, "kept": PATH, "commit": "<sha>" or "", "branch": …}   discard
  {"status": "stop", "reason": "…"}   anything else, no open change included; the change is as it was, unparked perhaps
Exit: 0 ok · 1 stop · 64 usage.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
LIMIT = 60000        # GitHub takes 65536 characters in a comment
TIMEOUT = 120
SKIP = (".git", ".claude", ".spectra", "node_modules")


class Stop(Exception):
    pass


def run(cmd, cwd, check=None):
    """The finished process. check: what to say when it did not end with 0 (None: the caller looks)."""
    try:
        p = subprocess.run(cmd, cwd=cwd, capture_output=True, timeout=TIMEOUT, env=dict(os.environ, GIT_LITERAL_PATHSPECS="1"))
    except (OSError, subprocess.SubprocessError) as exc:
        raise Stop(f"{check or cmd[0]}: {exc}")
    if check and p.returncode != 0:
        raise Stop(f"{check}: {p.stderr.decode('utf-8', 'replace').strip()[:200] or 'exit %d' % p.returncode}")
    return p


def git(top, *args, check=None):
    return run(["git", "-c", "core.quotePath=false", *args], top, check)


def line(p):
    out = os.fsdecode(p.stdout)
    return out[:-1] if out.endswith("\n") else out


def find(cwd, issue):
    """(top of the working tree, name of the change, its directory), the change unparked."""
    if not os.path.isdir(cwd):
        raise Stop(f"{cwd} is not a directory")
    top = line(git(cwd, "rev-parse", "--show-toplevel", check="the repository cannot be read"))
    p = run([sys.executable, os.path.join(HERE, "spec-change.py"), "open-change", "--cwd", top, "--issue", issue], top)
    try:
        got = json.loads(p.stdout.decode("utf-8"))
        status, name = got["status"], got["change"]
    except (ValueError, KeyError, TypeError):
        raise Stop("the lookup of the open change gave no answer")
    if status == "none":
        raise Stop(f"issue {issue} has no open change")
    if status != "open" or not name:
        raise Stop(f"the open change could not be read: {got.get('reason') or status}")
    if got.get("parked"):
        exe = shutil.which("spectra") or shutil.which("spxa")
        if exe is None:
            raise Stop("Spectra's command (spectra or spxa) is not on PATH")
        run([exe, "unpark", name], top, f"`spectra unpark {name}` failed")
    found = []
    for root, dirs, _ in os.walk(top):
        if os.path.basename(root) == "changes" and name in dirs and not os.path.islink(os.path.join(root, name)):
            found.append(os.path.join(root, name))
        # a nested repository (a submodule, another clone) has changes of its own
        dirs[:] = sorted(d for d in dirs if d not in SKIP and not os.path.lexists(os.path.join(root, d, ".git")))
        if os.path.basename(root) == "changes":
            dirs[:] = []
    if len(found) != 1:
        raise Stop(f"the directory changes/{name} is in {len(found)} places of the working tree, not in one")
    return top, name, found[0]


def fenced(text):
    """text in a fence longer than every run of tildes in it."""
    fence = "~" * max([3] + [len(x) + 1 for x in re.findall(r"~+", text)])
    return f"{fence}markdown\n{text.rstrip()}\n{fence}\n"


def show(top, name, where, out):
    files = []
    for root, dirs, names in os.walk(where):
        dirs.sort()
        files += [os.path.join(root, n) for n in names if n.endswith(".md")]
    files = [f for f in files if os.path.isfile(f) and not os.path.islink(f)]
    if not files:
        raise Stop(f"{os.path.relpath(where, top)} holds no .md file")
    shown = [os.path.relpath(f, where) for f in files]
    order = {"proposal.md": 0, "design.md": 1, "tasks.md": 3}
    shown.sort(key=lambda f: (order.get(f, 2), f))
    body = (f"## Open change `{name}`\n\n上次中斷的 run 留下的 Spectra change，還沒有人核准它的內容。"
            "下面是它的 proposal、規格修改與 tasks；核准接下來的 Implementation Plan，就是連同這些內容一起核准。\n")
    for f in shown:
        with open(os.path.join(where, f), encoding="utf-8", errors="replace") as fh:
            body += f"\n### `{f}`\n\n{fenced(fh.read())}"
    if len(body) > LIMIT:
        raise Stop(f"the files of {os.path.relpath(where, top)} hold {len(body)} characters, too many for one comment")
    with open(out, "w", encoding="utf-8") as fh:
        fh.write(body)
    return {"status": "ok", "change": name, "dir": os.path.relpath(where, top), "files": shown, "out": out}


def discard(top, name, where, issue):
    rel = os.path.relpath(where, top)
    in_head = git(top, "ls-tree", "-r", "--name-only", "HEAD", "--", rel).stdout != b""
    in_index = git(top, "ls-files", "--", rel, check="the index cannot be read").stdout != b""
    git_dir = line(git(top, "rev-parse", "--absolute-git-dir", check="the git directory cannot be read"))
    kept = os.path.join(git_dir, "idd-discarded-changes", name + "-" + time.strftime("%Y%m%dT%H%M%SZ", time.gmtime()))
    if os.path.lexists(kept):
        raise Stop(f"{kept} is already there")
    os.makedirs(os.path.dirname(kept), exist_ok=True)
    shutil.move(where, kept)
    sha = ""
    try:
        if in_head:
            git(top, "commit", "-q", "-m", f"chore: discard the unfinished change {name} (#{issue})", "--", rel,
                check=f"the removal of {rel} could not be committed")
            sha = line(git(top, "rev-parse", "HEAD"))
        elif in_index:
            git(top, "rm", "-r", "-q", "--cached", "--", rel, check=f"{rel} could not be taken out of the index")
    except Stop:
        shutil.move(kept, where)
        raise
    return {"status": "ok", "change": name, "kept": kept, "commit": sha,
            "branch": line(git(top, "rev-parse", "--abbrev-ref", "HEAD"))}


def main(argv):
    flags = {"show": ("--cwd", "--issue", "--out"), "discard": ("--cwd", "--issue")}.get(argv[0] if argv else "")
    given = dict(zip(argv[1::2], argv[2::2]))
    if flags is None or len(argv) != 1 + 2 * len(flags) or set(given) != set(flags):
        sys.stderr.write("usage: leftover-change.py show --cwd DIR --issue N --out FILE | discard --cwd DIR --issue N\n")
        return 64
    try:
        top, name, where = find(given["--cwd"], given["--issue"])
        got = show(top, name, where, given["--out"]) if argv[0] == "show" else discard(top, name, where, given["--issue"])
    except (Stop, OSError, shutil.Error) as exc:
        print(json.dumps({"status": "stop", "reason": str(exc)}, ensure_ascii=False))
        return 1
    print(json.dumps(got, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
