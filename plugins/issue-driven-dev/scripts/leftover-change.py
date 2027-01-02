#!/usr/bin/env python3
"""leftover-change.py — the open Spectra change that an interrupted run left behind (#497).

`idd-plan` found such a change, named it in the plan, and `idd-implement` applied it once the plan was approved, although
nobody had seen its proposal and its spec delta. idd-plan now asks which of two things to do with it, and this script
does them.

usage:
  leftover-change.py show    --cwd DIR --issue N --out FILE --session-of PID
  leftover-change.py discard --cwd DIR --issue N --session-of PID

Which change it is: the one `spec-change.py open-change` names, and no other. A parked change is unparked first, and
`spec-change.py scrub-authors` then takes the author's address out of its `.openspec.yaml`, as after every unpark (#611).

--session-of  the caller's $PPID, as for idd-tree-lock.sh: the tree lock of DIR is taken first, and kept. Another live
          session that holds it may be implementing this very change, so that is a stop. Without a lock that can be
          written both go on, as idd-implement does.
show      writes the text of a comment to FILE: every .md file of the change (the proposal, the spec delta, the tasks),
          each in a code fence that nothing in it can end. Changes nothing else. `.openspec.yaml` is left out.
discard   moves the directory of the change to `idd-discarded-changes/<change>-<time>/` in the git directory of the
          repository (of a linked worktree: the common one), where it is no longer open and can still be read. When HEAD holds files of it, their removal is committed on the current
          branch, however long the hooks take; when that commit fails, the change is put back. Nothing else of the working
          tree or the index changes. A staged version of a file that is neither in HEAD nor in the working tree would be
          lost, so that is a stop. When this script is itself killed during the commit, the change stays in the git
          directory. `next_name` is a name for the change that comes instead: the `## Spec tasks` comment of a change is
          posted once per name, so the name of a discarded one is not used again.

stdout — one line of JSON:
  {"status": "ok", "change": NAME, "dir": PATH, "files": […], "out": FILE}               show
  {"status": "ok", "change": NAME, "kept": PATH, "commit": "<sha>" or "", "branch": …, "next_name": NAME}   discard
  {"status": "stop", "reason": "…"}   anything else, no open change included; the change is as it was, unparked perhaps,
                                      or in the place that the reason names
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
TIMEOUT = 120        # seconds, for a call that writes nothing; a git that is killed while it writes leaves its index.lock
SKIP = (".git", ".claude", ".spectra", "node_modules")


class Stop(Exception):
    pass


def run(cmd, cwd, check=None, limit=True, literal=True):
    """The finished process. check: what to say when it did not end with 0 (None: the caller looks). literal: git takes
    every pathspec as a path; what git starts, a hook for one, inherits that."""
    env = {k: v for k, v in os.environ.items() if k != "GIT_LITERAL_PATHSPECS"}
    if literal:
        env["GIT_LITERAL_PATHSPECS"] = "1"
    try:
        p = subprocess.run(cmd, cwd=cwd, capture_output=True, timeout=TIMEOUT if limit else None, env=env)
    except (OSError, subprocess.SubprocessError) as exc:
        raise Stop(f"{check or cmd[0]}: {exc}")
    if check and p.returncode != 0:
        raise Stop(f"{check}: {p.stderr.decode('utf-8', 'replace').strip()[:200] or 'exit %d' % p.returncode}")
    return p


def git(top, *args, check=None, limit=True):
    return run(["git", "-c", "core.quotePath=false", *args], top, check, limit)


def line(p):
    out = os.fsdecode(p.stdout)
    return out[:-1] if out.endswith("\n") else out


def answer(verb, cwd, *args):
    """What spec-change.py answers, or {} when that is no JSON object."""
    p = run([sys.executable, os.path.join(HERE, "spec-change.py"), verb, "--cwd", cwd, *args], cwd)
    try:
        got = json.loads(p.stdout.decode("utf-8"))
    except ValueError:
        return {}
    return got if isinstance(got, dict) else {}


def lock(cwd, session):
    p = run(["bash", os.path.join(HERE, "idd-tree-lock.sh"), "acquire", "--repo", cwd, "--session-of", session], cwd)
    if p.returncode == 3:
        raise Stop(f"another live session holds the tree lock of {cwd} and may be working on this change")
    if p.returncode not in (0, 4):   # 4: no lock can be written, or this session cannot be named, and nobody holds it
        raise Stop(f"the tree lock could not be asked for: {p.stderr.decode('utf-8', 'replace').strip()[:200]}")


def find(cwd, issue, session):
    """(top of the working tree, name of the change, its directory), the tree lock taken and the change unparked."""
    if not os.path.isdir(cwd):
        raise Stop(f"{cwd} is not a directory")
    lock(cwd, session)
    top = line(git(cwd, "rev-parse", "--show-toplevel", check="the repository cannot be read"))
    got = answer("open-change", top, "--issue", issue)
    if "status" not in got or "change" not in got:
        raise Stop("the lookup of the open change gave no answer")
    status, name = got["status"], got["change"]
    if status == "none":
        raise Stop(f"issue {issue} has no open change")
    if status != "open" or not name:
        raise Stop(f"the open change could not be read: {got.get('reason') or status}")
    if got.get("parked"):
        exe = shutil.which("spectra") or shutil.which("spxa")
        if exe is None:
            raise Stop("Spectra's command (spectra or spxa) is not on PATH")
        run([exe, "unpark", name], top, f"`spectra unpark {name}` failed")
        got = answer("scrub-authors", top)
        if got.get("status") != "ok":
            raise Stop(f"{name} was unparked, and the author's address could not be taken out of its .openspec.yaml: "
                       f"{got.get('reason') or 'no answer'}")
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


def next_name(name, place):
    """name with the first number that no change in place, the directory of the discarded ones, had."""
    had = {re.sub(r"-[0-9]{8}T[0-9]{6}Z$", "", d) for d in os.listdir(place)} | {name}
    numbered = re.match(r"(.+)-[0-9]+$", name)
    stem = numbered.group(1) if numbered and numbered.group(1) in had else name
    n = 2
    while f"{stem}-{n}" in had:
        n += 1
    return f"{stem}-{n}"


def discard(top, name, where, issue):
    rel = os.path.relpath(where, top)
    # XY of git status: X is the index against HEAD, Y the working tree against the index; with both, a version is
    # in the index only
    entries = git(top, "status", "--porcelain", "-z", "--no-renames", "--untracked-files=no", "--", rel,
                  check="the state of the change cannot be read").stdout.split(b"\0")
    staged_only = [os.fsdecode(e[3:]) for e in entries if e and b" " not in e[:2]]
    if staged_only:
        raise Stop(f"the staged version of {', '.join(staged_only)} is neither in HEAD nor in the working tree and would "
                   "be lost; commit it, or stage the file as it is now, and run again")
    in_head = git(top, "ls-tree", "-r", "--name-only", "HEAD", "--", rel).stdout != b""
    in_index = git(top, "ls-files", "--", rel, check="the index cannot be read").stdout != b""
    # the common one: the git directory of a linked worktree is deleted with it. A relative answer is relative to top
    git_dir = os.path.realpath(os.path.join(top, line(git(top, "rev-parse", "--git-common-dir", check="the git directory cannot be read"))))
    kept = os.path.join(git_dir, "idd-discarded-changes", name + "-" + time.strftime("%Y%m%dT%H%M%SZ", time.gmtime()))
    if os.path.lexists(kept):
        raise Stop(f"{kept} is already there")
    os.makedirs(os.path.dirname(kept), exist_ok=True)
    shutil.move(where, kept)
    sha = ""
    try:
        if in_head:
            # the hooks of the repository see this call's environment: no setting of this script, or their own
            # pathspecs would be read as paths
            run(["git", "commit", "-q", "-m", f"chore: discard the unfinished change {name} (#{issue})", "--",
                 f":(top,literal){rel}"], top, f"the removal of {rel} could not be committed", limit=False, literal=False)
            sha = line(git(top, "rev-parse", "HEAD"))
        elif in_index:
            git(top, "rm", "-r", "-q", "--cached", "--", rel, check=f"{rel} could not be taken out of the index",
                limit=False)
    except Stop as exc:
        if os.path.lexists(where):   # a move would put the change into the directory that is there now
            raise Stop(f"{exc}; {rel} is there again, so the change was not put back: it is in {kept}")
        try:
            shutil.move(kept, where)
        except (OSError, shutil.Error) as again:
            raise Stop(f"{exc}; the change could not be put back ({again}): it is in {kept}")
        raise
    return {"status": "ok", "change": name, "kept": kept, "commit": sha,
            "branch": line(git(top, "rev-parse", "--abbrev-ref", "HEAD")), "next_name": next_name(name, os.path.dirname(kept))}


def main(argv):
    flags = {"show": ("--cwd", "--issue", "--out", "--session-of"), "discard": ("--cwd", "--issue", "--session-of")}.get(argv[0] if argv else "")
    given = dict(zip(argv[1::2], argv[2::2]))
    if flags is None or len(argv) != 1 + 2 * len(flags) or set(given) != set(flags):
        sys.stderr.write("usage: leftover-change.py show --cwd DIR --issue N --out FILE --session-of PID"
                         " | discard --cwd DIR --issue N --session-of PID\n")
        return 64
    try:
        top, name, where = find(given["--cwd"], given["--issue"], given["--session-of"])
        got = show(top, name, where, given["--out"]) if argv[0] == "show" else discard(top, name, where, given["--issue"])
    except (Stop, OSError, shutil.Error) as exc:
        print(json.dumps({"status": "stop", "reason": str(exc)}, ensure_ascii=False))
        return 1
    print(json.dumps(got, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
