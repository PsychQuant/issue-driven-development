#!/usr/bin/env python3
"""repo-settings.py — show or write the settings that every run of IDD in a repository follows (#460).

  repo-settings.py show --cwd C [--default BRANCH]
      Read .claude/.idd/repo.json from the default branch of origin (fetched now; BRANCH, or the one origin names) and print
      one line: what it says about merging (and a second one when it asks for platforms, #919). Exit 0 a run may merge, 3 a person merges, 1 it cannot be read (no run merges).
  repo-settings.py set auto_merge true|false --cwd C
      Write the field into the file at the top of the working tree at C, keep its other fields, and print what is left to
      do: the file counts only when it is on the default branch of origin. It commits nothing and pushes nothing.
      Exit 0 written, 1 refused.

Exit 64 for a wrong call. The rules are in lib/reposettings.py. Runs in a cloud session too: git only.
"""

import json
import os
import re
import sys
import tempfile

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import reposettings  # noqa: E402
from ghread import GIT, Stop, git, run_cmd  # noqa: E402


def usage():
    print("repo-settings: show --cwd <dir> [--default <branch>], or set auto_merge true|false --cwd <dir>", file=sys.stderr)
    return 64


def default_of(cwd):
    """The default branch as origin names it."""
    found = re.match(r"ref: refs/heads/(\S+)\tHEAD\n", run_cmd([GIT, "-C", cwd, "ls-remote", "--symref", "origin", "HEAD"])[1])
    if not found:
        raise Stop("origin does not say which branch is its default branch")
    return found.group(1)


def show(cwd, default):
    try:
        default = default or default_of(cwd)
        word, why = reposettings.auto_merge_now(cwd, default)
        top = git(cwd, "rev-parse", "--show-toplevel")
    except Stop as exc:
        word, why, top = reposettings.UNREADABLE, f"{reposettings.PATH} cannot be read: {exc}", cwd
    print(reposettings.line(word, why, top))
    needed = reposettings.platform_line(cwd, default) if default else ""
    if needed and word != reposettings.UNREADABLE:
        print(needed)
    return {reposettings.MERGE: 0, reposettings.HOLD: 3, reposettings.UNREADABLE: 1}[word]


def write(cwd, name, value):
    try:
        top = git(cwd, "rev-parse", "--show-toplevel")
        path = os.path.join(top, *reposettings.PATH.split("/"))
        at = top
        for part in reposettings.PATH.split("/"):
            at = os.path.join(at, part)
            if os.path.islink(at):
                raise Stop(f"{at} is a symbolic link: git would not track the file there")
            if os.path.lexists(os.path.join(at, ".git")):
                raise Stop(f"{at} is a repository of its own: git would not track the file there")
            if git(top, "ls-files", "-s", "--", os.path.relpath(at, top)).startswith("160000 "):
                raise Stop(f"{at} is a submodule: git would not track the file there")
        fields = {}
        if os.path.exists(path):
            with open(path, encoding="utf-8", errors="replace") as fh:
                fields = reposettings.parse(fh.read())
        fields[name] = value
        os.makedirs(os.path.dirname(path), exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".repo.json.")
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(fields, indent=2) + "\n")
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
        ignored = run_cmd([GIT, "-C", top, "check-ignore", "-q", "--", reposettings.PATH])[0] == 0
    except reposettings.Bad as why:
        print(f"repo-settings: {reposettings.PATH} here cannot be used: {why} — nothing is written; correct it first", file=sys.stderr)
        return 1
    except (Stop, OSError) as exc:
        print(f"repo-settings: {exc} — nothing is written", file=sys.stderr)
        return 1
    print(f"written: {path} ({name}: {str(value).lower()})")
    print("It does not count yet. It counts when it is on the default branch of origin:")
    if ignored:
        print("  git ignores this path here, so git status does not show the file, and the first git add needs -f")
    print(f"  git add {'-f ' if ignored else ''}{reposettings.PATH}, commit, and bring the commit to the default branch")
    return 0


def main(argv):
    if argv[:1] == ["show"] and len(argv) in (3, 5) and argv[1] == "--cwd" and os.path.isdir(argv[2]) \
            and (len(argv) == 3 or argv[3] == "--default" and argv[4]):
        return show(argv[2], argv[4] if len(argv) == 5 else None)
    if argv[:2] == ["set", "auto_merge"] and len(argv) == 5 and argv[2] in ("true", "false") and argv[3] == "--cwd" and os.path.isdir(argv[4]):
        return write(argv[4], argv[1], argv[2] == "true")
    return usage()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
