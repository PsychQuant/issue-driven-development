#!/usr/bin/env python3
"""target-place.py — what IDD may leave behind for an issue in someone else's repository (#363, #364, #429, #859).

Two questions decide it, and they are separate:
  relation   is the current directory a clone of the repository of the issue?  (where the target is remembered)
  access     may the user write to that repository?                            (where IDD's own notes go)

Usage:
    target-place.py relation --repo R [--cwd DIR]
    target-place.py remember --repo R [--cwd DIR] [--tracking]
    target-place.py access   --repo R
    target-place.py name     --repo R
    target-place.py record   --repo R --number N --name NAME      (the text on stdin)
    target-place.py sweep    --repo R --number N --name NAME [--cwd DIR]      (the audit block on stdin)

R is the repository of the issue: OWNER/REPO, HOST/OWNER/REPO or a repository URL (gh_rest.split_repo).

relation — stdout is one word, exit 0. Only these four; no fifth is inferred:
    same      DIR is inside a git work tree whose remote `origin` names R (letter case aside; `.git` or not)
    fork      `origin` names another GitHub repository, and GitHub says its parent is R
    cross-a   DIR is not inside a git work tree
    cross-b   every other case: no `origin`, a URL that is not a GitHub repository, another repository that is
              not a fork of R, or a repository GitHub does not let us read
  DIR is --cwd, else the current directory.

remember — may idd-issue Step 0.5.F store R as the target in DIR?  stdout `write` or `skip`, exit 0.
    write     relation is `same` or `fork`; or --tracking was given and DIR is inside a git work tree (a
              third-party clone that tracks the user's own repository, #192)
    skip      every other case. One line on stderr says that this target is not remembered.

access — stdout is one word, exit 0:
    write         GitHub reports admin, maintain or push permission on R for the user
    third-party   every other case, and also when R could not be read (the reason goes to stderr)

name — prints R as `OWNER/REPO` (`HOST/OWNER/REPO` when R names a host) and exits 0; nothing is asked of GitHub.
  It is how a skill takes a `--repo` value: a value that is not a repository is a usage error.

record — writes the text on stdin to `<home>/.claude/.idd/<owner>/<repo>/<N>/<NAME>` (owner and repo in lower
  case) and prints that path. The folder is outside every repository. NAME is one of a closed list:
  `current-status.md` (idd-update, #364), `linked-context-siblings.md` (idd-issue Step 4.7, #429), and of #859
  `sister-concerns.md` (idd-diagnose Step 3.6), `clarification.md` (idd-diagnose Step 3.4), `tangential-observations.md`
  (idd-plan Step 2.5), `sister-bugs.md` (idd-implement Step 5.7) and `follow-up-findings.md` (idd-verify Step 5b). The file is
  replaced as a whole. Exit 1: the text is empty, or the folder could not be made or is reached through a
  symbolic link that leaves `<home>/.claude/.idd`.

sweep — asked before a step files sister or follow-up issues, or writes its audit block (#859). The last line of stdout
  is one of three, exit 0:
    sweep: write         the step goes on as in any repository; the text on stdin is not used
    sweep: third-party   `access` is third-party: nothing is filed and no block is written into the repository
    sweep: unattended    the same, and nobody can be asked (lib/unattended-state.sh, for the repository that holds DIR)
  In the last two the text on stdin, when there is any, goes to the local record under NAME; a record that could not be
  written is a warning on stderr. A caller that gets no `sweep:` line takes it for `sweep: third-party`.
  The block can quote an issue: redirect it from a file and never write it into the command. In a here-document a line
  equal to its end mark would end it, and the shell would run what follows.

Exit 2 on a usage error, with nothing on stdout: the caller then takes the careful branch (not remembered,
third-party). Test override: IDD_GH_BIN (gh_rest.gh_bin).
"""
import argparse
import os
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import gh_rest  # noqa: E402
import ghread  # noqa: E402

RECORD_NAMES = ("current-status.md", "linked-context-siblings.md", "sister-concerns.md", "clarification.md",
                "tangential-observations.md", "sister-bugs.md", "follow-up-findings.md")
UNATTENDED_LIB = os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib", "unattended-state.sh")
NOT_REMEMBERED = ("ℹ 此次 target 不會被記住：目前的目錄不是 {repo} 的 clone，也不是它的 fork（{why}）。"
                  "設定檔沒有寫入；下次要再指定 target。")
WHY = {"cross-a": "不在 git work tree 裡", "cross-b": "origin 是別的 repo，或讀不出來"}


def default_host():
    return gh_rest._host(os.environ.get("GH_HOST") or "github.com")


def git(cwd, *args):
    try:
        rc, out, _ = ghread.run_cmd(["git", "-C", cwd, *args])
    except ghread.Stop:
        return None
    return out if rc == 0 else None


def in_work_tree(cwd):
    return (git(cwd, "rev-parse", "--is-inside-work-tree") or "").strip() == "true"


def origin_repo(cwd):
    """(host, 'OWNER/REPO') that remote `origin` names, or None."""
    lines = (git(cwd, "config", "--get", "remote.origin.url") or "").splitlines()
    url = lines[0].strip() if lines else ""
    parsed = gh_rest.parse_repo_url(url) if url else None
    if not parsed:
        return None
    return (gh_rest._ssh_host(parsed[0]) if parsed[2] else parsed[0]), parsed[1]


def relation_of(cwd, spec):
    host, repo = gh_rest.split_repo(spec)
    if not in_work_tree(cwd):
        return "cross-a"
    origin = origin_repo(cwd)
    if not origin:
        return "cross-b"
    origin_host, origin_name = origin
    if origin_host != (host or default_host()):
        return "cross-b"
    if origin_name.lower() == repo.lower():
        return "same"
    try:
        info = gh_rest.api(f"repos/{origin_name}", host, f"reading {origin_name}", origin_name)
    except gh_rest.GhError as exc:
        print(f"target-place: {exc}", file=sys.stderr)
        return "cross-b"
    parent = (info.get("parent") or {}).get("full_name") if isinstance(info, dict) else None
    return "fork" if isinstance(parent, str) and parent.lower() == repo.lower() else "cross-b"


def cmd_relation(a):
    print(relation_of(a.cwd, a.repo))
    return 0


def cmd_remember(a):
    rel = relation_of(a.cwd, a.repo)
    if rel in ("same", "fork") or (a.tracking and rel != "cross-a"):
        print("write")
        return 0
    print(NOT_REMEMBERED.format(repo=gh_rest.split_repo(a.repo)[1], why=WHY[rel]), file=sys.stderr)
    print("skip")
    return 0


def access_of(spec):
    host, repo = gh_rest.split_repo(spec)
    try:
        info = gh_rest.api(f"repos/{repo}", host, f"reading {repo}", repo)
    except gh_rest.GhError as exc:
        print(f"target-place: {exc} — {repo} is treated as a repository without write access", file=sys.stderr)
        return "third-party"
    perms = info.get("permissions") if isinstance(info, dict) else None
    level = gh_rest._permission(perms if isinstance(perms, dict) else None)
    return "write" if level in ("ADMIN", "MAINTAIN", "WRITE") else "third-party"


def cmd_access(a):
    print(access_of(a.repo))
    return 0


def cmd_sweep(a):
    _checked_record(a)
    text = sys.stdin.read()
    if access_of(a.repo) == "write":
        print("sweep: write")
        return 0
    if text.strip():
        try:
            kept = _record(a, text)
        except OSError as exc:
            print(f"target-place: {exc.strerror or exc}", file=sys.stderr)
            kept = 1
        if kept != 0:
            print("target-place: the audit block is in no record: put it in the output of the step", file=sys.stderr)
    top = (git(a.cwd, "rev-parse", "--show-toplevel") or "").rstrip("\n") or os.path.abspath(a.cwd)
    try:
        rc, _, _ = ghread.run_cmd(["bash", "-c", '. "$1" && is_unattended "$2"', "_", UNATTENDED_LIB, top])
    except ghread.Stop:
        rc = 0   # it cannot be told whether anyone is there: nobody is asked
    print("sweep: unattended" if rc == 0 else "sweep: third-party")
    return 0


def cmd_name(a):
    host, repo = gh_rest.split_repo(a.repo)
    print(f"{host}/{repo}" if host else repo)
    return 0


def _checked_record(a):
    if a.name not in RECORD_NAMES:
        raise gh_rest.UsageError(f"--name must be one of: {', '.join(RECORD_NAMES)}")
    if not (a.number.isascii() and a.number.isdigit() and not a.number.startswith("0")):
        raise gh_rest.UsageError(f"--number '{a.number}' is not an issue number")


def cmd_record(a):
    _checked_record(a)
    return _record(a, sys.stdin.read())


def _record(a, text):
    _, repo = gh_rest.split_repo(a.repo)
    if not text.strip():
        print("target-place: the text on stdin is empty — nothing recorded", file=sys.stderr)
        return 1
    owner, name = repo.lower().split("/")
    root = os.path.join(os.path.expanduser("~"), ".claude", ".idd")
    folder = os.path.join(root, owner, name, a.number)
    if os.path.islink(root):   # the record folder itself as a link (to a work tree, say): nothing is made through it
        print("target-place: the record folder is reached through a symbolic link — nothing recorded", file=sys.stderr)
        return 1
    try:
        os.makedirs(root, mode=0o700, exist_ok=True)
        step = root
        for part in (owner, name, a.number):          # one level at a time: a link is found before anything is made below it
            step = os.path.join(step, part)
            if os.path.islink(step):
                print("target-place: the record folder is reached through a symbolic link — nothing recorded",
                      file=sys.stderr)
                return 1
            if not os.path.isdir(step):
                os.mkdir(step, 0o700)
        fd, tmp = tempfile.mkstemp(dir=folder, prefix=".record-")
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                fh.write(text)
            os.replace(tmp, os.path.join(folder, a.name))
        except BaseException:
            if os.path.exists(tmp):
                os.unlink(tmp)
            raise
    except OSError as exc:
        print(f"target-place: the record could not be written ({exc.strerror or exc}) — nothing recorded",
              file=sys.stderr)
        return 1
    print(os.path.join(folder, a.name))
    return 0


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        raise gh_rest.UsageError(message)


def main(argv):
    p = _Parser(prog="target-place.py", allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", parser_class=_Parser)
    for name, fn in (("relation", cmd_relation), ("remember", cmd_remember), ("access", cmd_access),
                     ("name", cmd_name), ("record", cmd_record), ("sweep", cmd_sweep)):
        s = sub.add_parser(name, allow_abbrev=False)
        s.add_argument("--repo", required=True)
        if name in ("relation", "remember", "sweep"):
            s.add_argument("--cwd", default=".")
        if name == "remember":
            s.add_argument("--tracking", action="store_true")
        if name in ("record", "sweep"):
            s.add_argument("--number", required=True)
            s.add_argument("--name", required=True)
        s.set_defaults(fn=fn)
    try:
        a = p.parse_args(argv)
        if not getattr(a, "fn", None):
            raise gh_rest.UsageError("missing subcommand (relation | remember | access | name | record | sweep)")
        if not a.repo:
            raise gh_rest.UsageError("--repo is empty")
        if getattr(a, "cwd", ".") != "." and not os.path.isdir(a.cwd):
            raise gh_rest.UsageError("--cwd is not a directory")
        return a.fn(a)
    except gh_rest.UsageError as exc:
        print(f"target-place: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
