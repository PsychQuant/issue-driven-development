#!/usr/bin/env python3
"""idd-clone.py — the standalone clone a second session works in (#488).

When `idd-implement` Step 0.4 finds the tree lock held by another live session, it works in a clone of its own, not
in a git linked worktree: Spectra run in a linked worktree writes into the main working tree, and the spec
preflight stops there. The clone is made the way rest mode makes the directory of an issue (`rest-queue.py next`):
`git clone --reference-if-able <main folder> --dissociate` of the origin URL, below `.claude/worktrees/` of the
main folder.

Usage:
  idd-clone.py create <N> --repo-root <dir>
      Makes <main folder>/.claude/worktrees/clone-<N>, or reuses the one an earlier call made for the same issue and
      origin. <main folder> is the main working tree of the repository that holds <dir>. The clone is on origin's
      default branch at what origin has: a commit that exists only in the main folder is not in it.
      In the clone: its submodules, checked out at any depth (without a password prompt; git skips one whose update is
      none), and when one cannot be, no clone is handed out (#842); user.name and user.email of the main folder; an
      exclude file for what the plugin keeps out of git; a mark in its git directory; and `.claude/.idd/local.json`
      holding only the `ci` field of the main folder's own, when that file meets the conditions the CI gate sets for it
      (below).
      stdout: the directory, on the last line. stderr: what was done, with one line that begins `ci:`.
  idd-clone.py in-clone --cwd <dir>
      Exit 0 and print the main folder when <dir> is inside a clone that `create` made; exit 1 otherwise.

The `ci` field is copied only when all of these hold (closed list; anything else is "not copied", and the gate in
the clone answers not-configured as it does in any fresh clone):
  1. `.claude`, `.claude/.idd` and `.claude/.idd/local.json` of the main folder are no symbolic links, belong to
     the user who runs this, and are not writable by group or others;
  2. `local.json` is a regular file that git does not track, and neither folder holds a `.git` entry or is a
     submodule;
  3. the file reads as a JSON object whose `ci` is an object;
  4. in the clone, `.claude` and `.claude/.idd` are real folders (or absent) and `local.json` is neither tracked nor
     already there.
A file without a `ci` field, or no file, is `ci: none`.

Exit: 0 done · 1 in-clone: not in such a clone · 2 usage · 3 git could not do it (no repository, no origin, the
clone or its submodules failed) · 4 the place is taken by something this helper did not make, or is reached through a
link.
"""
import json
import os
import re
import secrets
import shutil
import stat
import subprocess
import sys
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "lib"))
from ghread import no_userinfo  # noqa: E402
WORKTREES = (".claude", "worktrees")
MARK_NAME = "idd-clone-mark"   # in the git directory of the clone: the issue and the main folder it was made for
CARRIED = ("user.name", "user.email")
CONFIG_PARTS = (".claude", ".idd", "local.json")
# The clone's own exclude file: rest mode's three lines (rest-queue.py EXCLUDED_IN_DIR), and the copied config.
EXCLUDED = (".claude/.idd/state/", ".claude/worktrees/", ".claude/.idd/tree-lock*", ".claude/.idd/local.json")
GIT_ENV_DROPPED = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY", "GIT_PREFIX")
NOFOLLOW = getattr(os, "O_NOFOLLOW", 0)


class Stop(Exception):
    def __init__(self, code, why):
        super().__init__(why)
        self.code = code


def say(text):
    print(text, file=sys.stderr)


def git(cwd, *args, **extra_env):
    env = dict({k: v for k, v in os.environ.items() if k not in GIT_ENV_DROPPED}, **extra_env)
    try:
        p = subprocess.run(["git", "-C", cwd, *args], capture_output=True, text=True, errors="surrogateescape", env=env)
    except OSError as exc:
        raise Stop(3, f"could not run git: {exc.strerror or exc}")
    return p.returncode, p.stdout.strip("\n"), p.stderr.strip()


def main_folder(root):
    """The main working tree of the repository that holds `root`."""
    rc, top, _ = git(root, "rev-parse", "--show-toplevel")
    if rc != 0 or not top:
        raise Stop(3, f"{root} is not inside a git working tree")
    rc1, gitdir, _ = git(root, "rev-parse", "--absolute-git-dir")
    rc2, common, _ = git(root, "rev-parse", "--git-common-dir")
    if rc1 != 0 or rc2 != 0:
        raise Stop(3, f"{root}: cannot read the git directory")
    common = os.path.realpath(common if os.path.isabs(common) else os.path.join(root, common))
    if os.path.realpath(gitdir) == common:
        return top
    if os.path.basename(common) == ".git":
        return os.path.dirname(common)   # a linked worktree: its main working tree
    raise Stop(3, f"{root} is a linked worktree of a repository without a main working tree")


def norm(path):
    return unicodedata.normalize("NFC", path).casefold()


def tracked_reason(folder):
    """Why the config of `folder` cannot be an untracked file of its own, or None."""
    rc, out, _ = git(folder, "ls-files", "-s", "-z")
    if rc != 0:
        return "git could not say whether the config is tracked"
    target, links = norm("/".join(CONFIG_PARTS)), {norm(".claude"), norm(".claude/.idd")}
    for entry in out.split("\0"):
        meta, _, name = entry.partition("\t")
        if norm(name) == target:
            return "it is tracked by git"
        if meta.startswith("160000") and norm(name) in links:
            return f"{name} is a submodule"
    return None


def read_ci(top):
    """('none', None) | ('refused', reason) | ('ok', the ci object) for the config of the main folder."""
    uid, current = os.getuid(), top
    for i, part in enumerate(CONFIG_PARTS):
        current = os.path.join(current, part)
        try:
            st = os.lstat(current)
        except FileNotFoundError:
            return "none", None
        except OSError as exc:
            return "refused", f"{'/'.join(CONFIG_PARTS[:i + 1])} cannot be read ({exc.strerror})"
        name = "/".join(CONFIG_PARTS[:i + 1])
        if stat.S_ISLNK(st.st_mode):
            return "refused", f"{name} is a symbolic link"
        if st.st_uid != uid:
            return "refused", f"{name} belongs to another user"
        if st.st_mode & 0o022:
            return "refused", f"{name} is writable by group or others"
        last = i == len(CONFIG_PARTS) - 1
        if last and not stat.S_ISREG(st.st_mode):
            return "refused", f"{name} is not a regular file"
        if not last and (not stat.S_ISDIR(st.st_mode) or os.path.lexists(os.path.join(current, ".git"))):
            return "refused", f"{name} is not a plain folder of this repository"
    why = tracked_reason(top)
    if why:
        return "refused", why
    try:
        fd = os.open(current, os.O_RDONLY | NOFOLLOW)
        with os.fdopen(fd, encoding="utf-8") as fh:
            cfg = json.load(fh)
    except (OSError, ValueError):
        cfg = None
    if not isinstance(cfg, dict):
        return "refused", "it cannot be read as a JSON object"
    if "ci" not in cfg:
        return "none", None
    if not isinstance(cfg["ci"], dict):
        return "refused", "ci is not an object"
    return "ok", cfg["ci"]


def write_ci(clone, ci):
    """Write {"ci": ci} as the clone's own untracked config. Returns None, or why it was not written."""
    why = tracked_reason(clone)
    if why:
        return why + " in the clone"
    current = clone
    for part in CONFIG_PARTS[:-1]:
        current = os.path.join(current, part)
        try:
            os.mkdir(current, 0o700)
        except FileExistsError:
            st = os.lstat(current)
            if not stat.S_ISDIR(st.st_mode) or os.path.lexists(os.path.join(current, ".git")):
                return f"{part} in the clone is not a plain folder"
            if st.st_mode & 0o022:
                os.chmod(current, stat.S_IMODE(st.st_mode) & ~0o022)   # the gate refuses a folder others can write
        except OSError as exc:
            return f"could not make {part} in the clone ({exc.strerror})"
    try:
        fd = os.open(os.path.join(current, CONFIG_PARTS[-1]), os.O_WRONLY | os.O_CREAT | os.O_EXCL | NOFOLLOW, 0o600)
    except FileExistsError:
        return "the clone already has a .claude/.idd/local.json"
    except OSError as exc:
        return f"could not write the clone's config ({exc.strerror})"
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump({"ci": ci}, fh, indent=2, sort_keys=True)
        fh.write("\n")
    return None


def copy_ci(top, clone):
    kind, value = read_ci(top)
    if kind == "none":
        say("ci: none — the main folder has no ci field in an untracked .claude/.idd/local.json; "
            "the CI gate in the clone answers not-configured")
    elif kind == "refused":
        say(f"ci: not copied — the main folder's .claude/.idd/local.json: {value}")
    else:
        why = write_ci(clone, value)
        say(f"ci: not copied — {why}" if why else "ci: copied — the ci field of the main folder's .claude/.idd/local.json")


def same_origin(top, url, got):
    """True when `got`, the origin of the clone, is the origin `url` of the main folder `top`. git takes a local path
    in a remote from the top of its repository and writes the absolute path into a clone, so the two are compared as
    the folders they name. An address with a scheme, or host:path, is compared as it is written."""
    def real(base, address):
        if "://" in address or (":" in address.split("/", 1)[0] and not os.path.exists(os.path.join(base, address))):
            return address
        return os.path.realpath(os.path.join(base, address))
    return bool(got) and real(top, url) == real("/", got)


def read_mark(gitdir):
    try:
        fd = os.open(os.path.join(gitdir, MARK_NAME), os.O_RDONLY | NOFOLLOW)
        with os.fdopen(fd, encoding="utf-8") as fh:
            mark = json.load(fh)
    except (OSError, ValueError):
        return None
    if isinstance(mark, dict) and isinstance(mark.get("root"), str) \
            and isinstance(mark.get("issue"), int) and not isinstance(mark.get("issue"), bool):
        return mark
    return None


def ignore_in_main(top):
    """`.claude/worktrees/` out of the main folder's status, through the shared exclude writer (no tracked .gitignore)."""
    lib = os.path.join(HERE, "lib", "runtime-ignore.sh")
    p = subprocess.run(["bash", "-c", '. "$1" && idd_ignore_runtime_paths "$2"', "idd-clone", lib, top],
                       capture_output=True, text=True)
    if p.returncode != 0:
        say(f"⚠ could not add .claude/worktrees/ to the main folder's exclude file; it may show as untracked there")


def init_submodules(clone, n):
    """Check out the submodules of the clone that have no content. A clone without them does not build, so a failure
    is said and the folder is not handed out. In a clone that was there before, a submodule with content is left."""
    if not os.path.lexists(os.path.join(clone, ".gitmodules")):
        return
    def missing():
        rc, out, err = git(clone, "-c", "core.quotePath=false", "submodule", "status", "--recursive")
        if rc != 0:
            fail(rc, err)
        return [line[1:].split(" ", 1)[1] for line in out.splitlines() if line.startswith("-")]

    def fail(rc, err):
        why = no_userinfo((err.splitlines() or ["git exited " + str(rc)])[-1])
        raise Stop(3, f"the submodules of the clone for #{n} could not be checked out: {why[:300]}")

    empty = missing()
    for path in empty:   # a nested one belongs to the repository of the submodule above it
        full = os.path.join(os.path.realpath(clone), path)
        above = os.path.dirname(full)
        while not os.path.isdir(above):
            above = os.path.dirname(above)
        rc, top, err = git(above, "rev-parse", "--show-toplevel")
        if rc == 0:
            rc, _, err = git(top, "-c", "core.hooksPath=/dev/null", "submodule", "--quiet", "update", "--init", "--recursive",
                             "--", os.path.relpath(full, top), GIT_TERMINAL_PROMPT="0")
        if rc != 0:
            fail(rc, err)
    if empty:
        say(f"submodules: {len(empty)} checked out in the clone")
        skipped = missing()   # update=none in the configuration: git leaves them and reports success
        if skipped:
            say(f"⚠ git skipped submodules the configuration turns off: {', '.join(skipped)}")


def create(n, root):
    top = main_folder(root)
    rc, url, _ = git(top, "remote", "get-url", "origin")
    if rc != 0 or not url:
        raise Stop(3, f"{top} has no origin to clone from")
    shown = no_userinfo(url)   # the messages below are printed, and the URL can hold a user name and a password
    parent = top
    for part in WORKTREES:
        parent = os.path.join(parent, part)
        if os.path.islink(parent):
            raise Stop(4, f"{parent} is a symbolic link; the clone is not made through a link")
        try:
            os.mkdir(parent, 0o755)
        except FileExistsError:
            if not os.path.isdir(parent):
                raise Stop(4, f"{parent} is not a folder")
        except OSError as exc:
            raise Stop(3, f"could not make {parent}: {exc.strerror}")
    dest = os.path.join(parent, f"clone-{n}")
    if os.path.lexists(dest):
        gitdir = os.path.join(dest, ".git")
        mark = read_mark(gitdir) if os.path.isdir(gitdir) and not os.path.islink(gitdir) and not os.path.islink(dest) else None
        rc, got, _ = git(dest, "remote", "get-url", "origin") if mark else (1, "", "")
        if not mark or mark["issue"] != n or rc != 0 or not same_origin(top, url, got):
            raise Stop(4, f"{dest} exists and is not the clone this helper made for #{n} from {shown}; "
                          "move it away or remove it, then run this again")
        init_submodules(dest, n)
        say(f"reusing the clone of #{n}: {dest}")
        ignore_in_main(top)
        if not os.path.lexists(os.path.join(dest, *CONFIG_PARTS)):
            copy_ci(top, dest)
        else:
            say("ci: kept — the clone already has a .claude/.idd/local.json")
        print(dest)
        return 0
    ignore_in_main(top)
    tmp = os.path.join(parent, f".clone-{n}.tmp-{secrets.token_hex(4)}")
    try:
        # As rest-queue.py clone_into: objects are taken from the main folder when it has them, then copied in, so the
        # clone does not depend on it. No --branch: the clone is on the branch origin's HEAD names, its default branch.
        rc, _, err = git(top, "clone", "--quiet", "--reference-if-able", top, "--dissociate", "--", url, tmp)
        if rc != 0:
            why = no_userinfo((err.replace(url, shown).splitlines() or ["git exited " + str(rc)])[-1])
            raise Stop(3, f"git clone of {shown} failed: {why[:200]}")
        gitdir = os.path.join(tmp, ".git")
        if not os.path.isdir(gitdir) or os.path.islink(gitdir) \
                or git(tmp, "symbolic-ref", "--quiet", "--short", "HEAD")[0] != 0 \
                or git(tmp, "rev-parse", "--verify", "--quiet", "HEAD^{commit}")[0] != 0:
            raise Stop(3, f"the clone of {shown} is not a repository of its own on a branch with a commit")
        init_submodules(tmp, n)
        for key in CARRIED:
            rc, value, _ = git(top, "config", "--get", key)
            if rc == 0 and value and git(tmp, "config", key, value.splitlines()[0])[0] != 0:
                raise Stop(3, f"could not set {key} in the clone")
        try:
            os.makedirs(os.path.join(gitdir, "info"), exist_ok=True)
            fd = os.open(os.path.join(gitdir, "info", "exclude"), os.O_WRONLY | os.O_APPEND | os.O_CREAT | NOFOLLOW, 0o644)
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                fh.write("\n# idd-clone (#488): what the plugin keeps out of git in a clone of its own\n"
                         + "".join(line + "\n" for line in EXCLUDED))
            fd = os.open(os.path.join(gitdir, MARK_NAME), os.O_WRONLY | os.O_CREAT | os.O_EXCL | NOFOLLOW, 0o644)
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                json.dump({"issue": n, "root": top}, fh)
        except OSError as exc:
            raise Stop(3, f"could not write into the clone: {exc.strerror or exc}")
        copy_ci(top, tmp)
        if os.path.lexists(dest):
            raise Stop(4, f"{dest} appeared while the clone was made; nothing was put there")
        try:
            os.rename(tmp, dest)
        except OSError as exc:
            raise Stop(4, f"could not move the clone to {dest}: {exc.strerror}")
    finally:
        if os.path.lexists(tmp):
            shutil.rmtree(tmp, ignore_errors=True)
    say(f"made a clone of its own for #{n}: {dest} (origin {shown}); it starts from what origin has, and its commits "
        "reach the main folder only through origin")
    print(dest)
    return 0


def in_clone(cwd):
    rc, gitdir, _ = git(cwd, "rev-parse", "--absolute-git-dir")
    mark = read_mark(gitdir) if rc == 0 and gitdir else None
    if not mark:
        return 1
    print(mark["root"])
    return 0


def usage():
    say("usage: idd-clone.py create <N> --repo-root <dir> | idd-clone.py in-clone --cwd <dir>")
    return 2


def main(argv):
    if len(argv) == 4 and argv[0] == "create" and argv[2] == "--repo-root" and argv[3]:
        if not re.fullmatch(r"[1-9][0-9]{0,9}", argv[1]):
            say(f"idd-clone: '{argv[1]}' is not an issue number")
            return 2
        return create(int(argv[1]), argv[3])
    if len(argv) == 3 and argv[0] == "in-clone" and argv[1] == "--cwd" and argv[2]:
        return in_clone(argv[2])
    return usage()


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Stop as stop:
        say(f"idd-clone: {stop}")
        sys.exit(stop.code)
