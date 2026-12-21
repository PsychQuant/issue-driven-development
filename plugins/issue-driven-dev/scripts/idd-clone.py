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
      exclude file for what the plugin keeps out of git; a mark in its git directory; and a copy of the main folder's
      own `.claude/.idd/local.json`, the whole file, when that file meets the conditions the CI gate sets for it
      (below).
      stdout: the directory, on the last line. stderr: what was done, with one line that begins `config:`.
  idd-clone.py in-clone --cwd <dir>
      Exit 0 and print the main folder when <dir> is inside a clone that `create` made; exit 1 otherwise.
  idd-clone.py list --repo-root <dir>
      One line for each clone `create` made under the main folder (#836), tab-separated: `#<N>`, the directory, the
      branch, `changes=<tracked>+<untracked>`, `unpushed=<commits no remote-tracking ref reaches, as of the last
      fetch>`, notes. It only reads (lib/workdirs.py). <dir> may be the main folder, a linked worktree or a clone.
  idd-clone.py cleanup <N> --repo-root <dir>
      Remove the clone of #N when nothing in it would be lost (#836). It goes only when every line of the list under
      "cleanup" below holds; otherwise it stays and each reason is printed. stdout: `removed <dir>`, `kept <dir>` or
      `absent <dir>`.

The file is copied, byte for byte, only when all of these hold (closed list; anything else is "not copied", and a
reader in the clone finds the config it finds in any fresh clone):
  1. `.claude`, `.claude/.idd` and `.claude/.idd/local.json` of the main folder are no symbolic links, belong to
     the user who runs this, and are not writable by group or others;
  2. `local.json` is a regular file that git does not track, and neither folder holds a `.git` entry or is a
     submodule (1 and 2 are the answer of lib/configsource.py, the check the CI gate asks);
  3. the file is at most 1 MiB and reads as a JSON object whose `ci`, when it has one, is an object;
  4. in the clone, `.claude` and `.claude/.idd` are real folders (or absent) and `local.json` is neither tracked nor
     already there.
No file in the main folder is `config: none`. The line names the top-level fields the file sets, never a value.

cleanup removes the folder only when all of these hold (closed list; anything else, and anything that cannot be
read, keeps it):
  1. the place is `<main folder>/.claude/worktrees/clone-<N>`, reached through no symbolic link, a folder with a
     git directory of its own that holds the mark of `create` for #N and this main folder, with the same origin
     (otherwise exit 4: the helper does not judge a folder it did not make);
  2. neither <dir> nor the directory the command runs in is inside it, and cleanup takes its tree lock for itself
     (idd-tree-lock.sh acquire, this process as the holder; a lock whose holder is gone is reclaimed) and holds it
     until the folder is gone or kept: a session that starts in the clone meanwhile is refused;
  3. HEAD is on a branch; no merge, rebase, cherry-pick, revert or bisect is under way; there is no stash; it has
     no linked worktree of its own and no submodule that was ever checked out;
  4. `git status` shows no change and no untracked file. A file git ignores does not count (build output), except
     under .claude/: .claude/worktrees is empty, and .claude/.idd holds nothing but this closed list, because
     everything else IDD keeps there (the correction archive of /idd-edit --correct, attachments, run state, logs)
     exists only in that folder: local.json with the same bytes as the main folder's own, tree-lock*,
     verify-engine/ (made again by verify-round.py engine-copy), and state/idd-ci-gate-<full commit id>.json;
  5. a fetch of origin's branches and tags into refs/idd-clone-cleanup/<run>/ only (no prune, no tags, no
     remote-tracking refspec: no ref the clone had is pruned, moved or overwritten, whatever fetch.prune and
     fetch.pruneTags say) and `git ls-remote origin` both work, and every ref of the clone other than origin's
     remote-tracking refs is on origin: a ref of origin that is on this machine reaches it, or origin has a ref that
     names exactly that commit (GitHub keeps `refs/pull/<n>/head` after a squash merge deletes the branch). The
     namespace is removed again;
  6. read again after 5, HEAD, the refs and the stash, the index, git status and what is under .claude/.idd and
     .claude/worktrees are what they were before 3: anything else keeps the folder ("it changed while it was
     checked").
Not looked at: commits that only the reflog reaches (after a reset or an amend).

Exit: 0 done (cleanup: removed, or nothing was there) · 1 in-clone: not in such a clone · 2 usage · 3 git could not
do it (no repository, no origin, the clone or its submodules failed; cleanup: the folder could not be removed) · 4 the
place is taken by something this helper did not make, or is reached through a link · 5 cleanup: the clone was kept,
and the reasons are on stderr.
"""
import json
import os
import re
import secrets
import shutil
import stat
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "lib"))
from ghread import no_userinfo  # noqa: E402
import workdirs  # noqa: E402
import configsource  # noqa: E402
WORKTREES = (".claude", "worktrees")
MARK_NAME = "idd-clone-mark"   # in the git directory of the clone: the issue and the main folder it was made for
CARRIED = ("user.name", "user.email")
CONFIG_PARTS = (".claude", ".idd", "local.json")
CONFIG_MAX_BYTES = 1 << 20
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


def run_git(root, *args):
    """git for lib/configsource.py: (exit code, stdout, stderr)."""
    return git(root, *args)


def tracked_reason(folder):
    """Why the config of `folder` cannot be an untracked file of its own, or None."""
    try:
        configsource.untracked(folder, run_git)
    except configsource.Refused as no:
        return no.text()
    return None


def read_config(top):
    """('none', None) | ('refused', reason) | ('ok', (the file's bytes, its top-level keys)) for the config of the
    main folder. Whether the file is the user's own untracked one is lib/configsource.py's answer, the one the CI
    gate takes (#841)."""
    try:
        current = configsource.check(top, os.getuid(), run_git)
    except configsource.Refused as no:
        return ("none", None) if no.code == "missing" else ("refused", no.text())
    try:
        fd = os.open(current, os.O_RDONLY | NOFOLLOW)
        with os.fdopen(fd, "rb") as fh:
            raw = fh.read(CONFIG_MAX_BYTES + 1)
        cfg = json.loads(raw.decode("utf-8")) if len(raw) <= CONFIG_MAX_BYTES else None
    except (OSError, ValueError):
        cfg = None
    if not isinstance(cfg, dict):
        return "refused", "it cannot be read as a JSON object"
    if "ci" in cfg and not isinstance(cfg["ci"], dict):
        return "refused", "ci is not an object"
    return "ok", (raw, sorted(cfg))


def write_config(clone, raw):
    """Write the bytes as the clone's own untracked config. Returns None, or why it was not written."""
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
    with os.fdopen(fd, "wb") as fh:
        fh.write(raw)
    return None


def copy_config(top, clone):
    """#843: the whole file, so that a run in the clone reads the settings a run in the main folder reads. A copy
    that held `ci` alone hid every other field of the main folder's file from the readers that walk up."""
    kind, value = read_config(top)
    if kind == "none":
        say("config: none — the main folder has no .claude/.idd/local.json of its own; "
            "the CI gate in the clone answers not-configured")
    elif kind == "refused":
        say(f"config: not copied — in the main folder, {value}")
    else:
        raw, keys = value
        why = write_config(clone, raw)
        fields = ", ".join(repr(k)[1:-1] for k in keys) or "no field"
        say(f"config: not copied — {why}" if why else
            f"config: copied — the main folder's .claude/.idd/local.json, whole; it sets {fields}")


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
            copy_config(top, dest)
        else:
            say("config: kept — the clone already has a .claude/.idd/local.json")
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
        copy_config(top, tmp)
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


def same_dir(a, b):
    try:
        return os.path.samefile(a, b)
    except OSError:
        return False


def home(root):
    """(the main folder, the clone `root` is in or None). In a clone of `create`, the main folder is the one its mark
    names, when the clone is where `create` puts the clone of that issue for that folder."""
    top = main_folder(root)
    mark = read_mark(os.path.join(top, ".git")) if os.path.isdir(os.path.join(top, ".git")) else None
    if mark and same_dir(top, os.path.join(mark["root"], *WORKTREES, f"clone-{mark['issue']}")):
        return mark["root"], top
    return top, None


def made_here(top, n, dest):
    """The mark of the clone of #n at `dest`, when it is one `create` made for the main folder `top`; else None."""
    gitdir = os.path.join(dest, ".git")
    if os.path.islink(dest) or not os.path.isdir(dest) or os.path.islink(gitdir) or not os.path.isdir(gitdir):
        return None
    mark = read_mark(gitdir)
    if not mark or mark["issue"] != n or not same_dir(mark["root"], top):
        return None
    rc, got_top, _ = git(dest, "rev-parse", "--show-toplevel")
    rc2, got_dir, _ = git(dest, "rev-parse", "--absolute-git-dir")
    if rc != 0 or rc2 != 0 or not same_dir(got_top, dest) or not same_dir(got_dir, gitdir):
        return None
    return mark


def clone_place(top, n):
    """Where the clone of #n is, with every link of the way refused (Stop 4)."""
    parent = top
    for part in WORKTREES:
        parent = os.path.join(parent, part)
        if os.path.islink(parent):
            raise Stop(4, f"{parent} is a symbolic link; nothing is removed through a link")
    return parent, os.path.join(parent, f"clone-{n}")


def inside(path, folder):
    try:
        path, folder = os.path.realpath(path), os.path.realpath(folder)
    except OSError:
        return True   # cannot tell: the caller keeps the folder
    return path == folder or path.startswith(folder + os.sep)


IN_PROGRESS = ("MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "BISECT_LOG", "rebase-merge", "rebase-apply")


def local_reasons(dest, root, top):
    """Why the clone at `dest` stays, from what is on this machine (lines 2 to 4 of the list in the module text)."""
    why, gitdir = [], os.path.join(dest, ".git")
    try:
        here = os.getcwd()
    except OSError:
        here = dest
    if inside(here, dest) or inside(root, dest):
        why.append("this run works in it (the command was started from inside the clone); run cleanup from the main folder")
    rc, _, _ = git(dest, "symbolic-ref", "--quiet", "HEAD")
    if rc != 0:
        why.append("HEAD is detached: its commits may have no branch")
    if any(os.path.lexists(os.path.join(gitdir, name)) for name in IN_PROGRESS):
        why.append("a merge, rebase, cherry-pick, revert or bisect is under way")
    rc, out, _ = git(dest, "stash", "list")
    if rc != 0:
        why.append("the stash could not be read")
    elif out:
        why.append(f"it has {len(out.splitlines())} stash entr{'y' if len(out.splitlines()) == 1 else 'ies'}")
    rc, out, _ = git(dest, "worktree", "list", "--porcelain")
    if rc != 0 or sum(1 for l in out.splitlines() if l.startswith("worktree ")) != 1:
        why.append("it has linked worktrees of its own, or they could not be listed")
    modules = os.path.join(gitdir, "modules")
    rc, out, _ = git(dest, "submodule", "status", "--recursive")
    if rc != 0:
        why.append("its submodules could not be listed")
    elif any(l and not l.startswith("-") for l in out.splitlines()) or (os.path.isdir(modules) and os.listdir(modules)):
        why.append("it holds submodules that were checked out; whether their commits exist elsewhere is not judged")
    row = workdirs.look(dest)
    if row["tracked"] is None:
        why.append("git status could not be read" + (f" ({row['error']})" if row["error"] else ""))
    elif row["tracked"] or row["untracked"]:
        why.append(f"{row['tracked']} uncommitted change(s) and {row['untracked']} untracked file(s)")
    return why + idd_reasons(dest, top)


# What a clone may hold under .claude/ that git ignores and that goes with the folder (review of PR #860). Closed list;
# anything else there exists only in the clone (the correction archive of /idd-edit --correct, attachments, run state,
# logs) and keeps it:
#   .claude/.idd/local.json             the same bytes as the main folder's own (the copy create made)
#   .claude/.idd/tree-lock*             the lock, which cleanup itself holds while it checks
#   .claude/.idd/verify-engine/         the copy of the workflow engine; verify-round.py engine-copy makes it again
#   .claude/.idd/state/idd-ci-gate-<full commit id>.json   a CI gate result; the gate runs again
GATE_RESULT = re.compile(r"idd-ci-gate-(?:[0-9a-f]{40}|[0-9a-f]{64})\.json")


def idd_reasons(dest, top):
    why = []
    claude = os.path.join(dest, ".claude")
    idd, trees = os.path.join(claude, ".idd"), os.path.join(claude, *WORKTREES[1:])
    for path in (claude, idd, trees):
        if os.path.islink(path):
            return [f"{os.path.relpath(path, dest)} is a symbolic link; what it leads to is not judged"]
    try:
        if os.path.isdir(trees) and os.listdir(trees):
            why.append(".claude/worktrees holds folders of its own")
        names = sorted(os.listdir(idd)) if os.path.isdir(idd) else []
    except OSError as exc:
        return [f".claude/.idd could not be read ({exc.strerror})"]
    for name in names:
        path, shown = os.path.join(idd, name), f".claude/.idd/{name}"
        if name == "local.json":
            if not same_bytes(path, os.path.join(top, *CONFIG_PARTS)):
                why.append(f"{shown} is not the same as the main folder's: it may hold settings that exist only here")
        elif name == "tree-lock" or name.startswith("tree-lock."):
            continue
        elif name == "verify-engine" and os.path.isdir(path) and not os.path.islink(path):
            continue
        elif name == "state" and os.path.isdir(path) and not os.path.islink(path):
            try:
                inner = sorted(os.listdir(path))
            except OSError as exc:
                why.append(f"{shown} could not be read ({exc.strerror})")
                continue
            for entry in inner:
                full = os.path.join(path, entry)
                if not (GATE_RESULT.fullmatch(entry) and os.path.isfile(full) and not os.path.islink(full)):
                    why.append(f"{shown}/{entry} exists only in the clone (git ignores it)")
        else:
            why.append(f"{shown} exists only in the clone (git ignores it)")
    return why


def same_bytes(a, b):
    try:
        if os.path.islink(a) or os.path.islink(b):
            return False
        with open(a, "rb") as fa, open(b, "rb") as fb:
            return fa.read(CONFIG_MAX_BYTES + 1) == fb.read(CONFIG_MAX_BYTES + 1)
    except OSError:
        return False


def fingerprint(dest, skip_prefix):
    """What cleanup checked, read again before the delete: HEAD, every ref and the stash, the index, the work tree as
    git status shows it, and the names, sizes and times of what is under .claude/.idd and .claude/worktrees. The lock
    files and the refs of this run's own fetch are left out."""
    parts = []
    for args in (("symbolic-ref", "--quiet", "HEAD"), ("rev-parse", "--quiet", "--verify", "HEAD"),
                 ("for-each-ref", "--format=%(objectname) %(refname)"), ("stash", "list"), ("ls-files", "--stage", "-z"),
                 ("status", "--porcelain=v1", "-z", "--untracked-files=all", "--ignore-submodules=none")):
        rc, out, _ = git(dest, *args)
        if args[0] == "for-each-ref":
            out = "\n".join(l for l in out.splitlines() if not l.split(" ", 1)[-1].startswith(skip_prefix))
        parts.append((args[0], rc, out))
    for sub in ((".claude", ".idd"), WORKTREES):
        base = os.path.join(dest, *sub)
        for here, dirs, files in os.walk(base):
            dirs.sort()
            for name in sorted(dirs + files):
                if name.startswith("tree-lock"):
                    continue
                try:
                    st = os.lstat(os.path.join(here, name))
                    parts.append((os.path.relpath(os.path.join(here, name), dest), st.st_mode, st.st_size, st.st_mtime_ns))
                except OSError:
                    parts.append((os.path.relpath(os.path.join(here, name), dest), None))
            dirs[:] = [d for d in dirs if not d.startswith("tree-lock")]
    return parts


def remote_reasons(dest, ns):
    """Why the clone stays, from what origin has now (line 5). The fetch writes only refs under `ns`, a namespace of
    this run, and prunes, moves or overwrites no ref the clone had (review of PR #860: `--prune` dropped origin's
    remote-tracking refs, and with fetch.pruneTags it can drop a tag that names the only copy of a commit)."""
    quiet = {"GIT_TERMINAL_PROMPT": "0"}
    rc, _, err = git(dest, "-c", "core.hooksPath=/dev/null", "-c", "fetch.prune=false", "-c", "remote.origin.prune=false",
                     "-c", "fetch.pruneTags=false", "-c", "remote.origin.pruneTags=false",
                     "fetch", "--quiet", "--no-tags", "--no-prune", "--no-recurse-submodules", "--refmap=", "origin",
                     f"+refs/heads/*:{ns}heads/*", f"+refs/tags/*:{ns}tags/*", **quiet)
    if rc != 0:
        return ["origin could not be fetched, so what it has is not known: "
                + no_userinfo((err.splitlines() or [f"git exited {rc}"])[-1])[:200]]
    rc, out, err = git(dest, "ls-remote", "origin", **quiet)
    if rc != 0:
        return ["the refs of origin could not be read: " + no_userinfo((err.splitlines() or [f"git exited {rc}"])[-1])[:200]]
    there = {l.split()[0] for l in out.splitlines() if l.split()}
    # what origin has that is on this machine: the fetched refs, and any other ref of origin whose object is here
    known = sorted(there)
    p = subprocess.run(["git", "-C", dest, "cat-file", "--batch-check=%(objectname) %(objecttype)"],
                       input="\n".join(known) + "\n", capture_output=True, text=True)
    if p.returncode != 0:
        return ["the objects of origin's refs could not be looked up"]
    present = [l.split()[0] for l in p.stdout.splitlines() if l.split()[1:2] and l.split()[1] in ("commit", "tag")]
    rc, out, _ = git(dest, "for-each-ref", "--format=%(objectname) %(*objectname) %(refname)")
    if rc != 0:
        return ["the refs of the clone could not be read"]
    why = []
    for l in out.splitlines():
        parts = l.split(" ")
        if len(parts) != 3:
            return ["a ref of the clone cannot be read"]
        obj, peeled, ref = parts
        if ref.startswith("refs/remotes/origin/") or ref == "refs/stash" or ref.startswith(ns):
            continue
        if obj in there or (peeled and peeled in there):
            continue
        p = subprocess.run(["git", "-C", dest, "rev-list", "--count", peeled or obj, "--stdin"],
                           input="".join(f"^{sha}\n" for sha in present), capture_output=True, text=True)
        n = p.stdout.strip()
        if p.returncode != 0 or not n.isdigit():
            why.append(f"{ref} names something that cannot be compared with origin")
        elif n != "0":
            why.append(f"{ref} has {n} commit(s) that origin does not have")
    return why


def drop_namespace(dest, ns):
    rc, out, _ = git(dest, "for-each-ref", "--format=delete %(refname)", ns)
    if rc == 0 and out:
        subprocess.run(["git", "-C", dest, "update-ref", "--stdin"], input=out + "\n", capture_output=True, text=True)


def take_lock(dest, lock_id):
    """The clone's tree lock, held by this process while it checks and removes: a session that starts in the clone
    meanwhile is refused. → None when taken, or why the clone stays."""
    p = subprocess.run(["bash", os.path.join(HERE, "idd-tree-lock.sh"), "acquire", "--repo", dest, "--id", lock_id,
                        "--pid", str(os.getpid())], capture_output=True, text=True)
    if p.returncode == 0:
        return None
    if p.returncode == 3:
        return "a session that is still alive holds its tree lock (.claude/.idd/tree-lock)"
    return "its tree lock could not be taken (.claude/.idd/tree-lock), so a session could start in it while it was checked"


def drop_lock(dest, lock_id):
    subprocess.run(["bash", os.path.join(HERE, "idd-tree-lock.sh"), "release", "--repo", dest, "--id", lock_id],
                   capture_output=True, text=True)


def cleanup(n, root):
    top, _ = home(root)
    parent, dest = clone_place(top, n)
    if not os.path.lexists(dest):
        say(f"no clone of #{n} at {dest} — nothing to remove")
        print(f"absent {dest}")
        return 0
    mark = made_here(top, n, dest)
    rc, url, _ = git(top, "remote", "get-url", "origin")
    rc2, got, _ = git(dest, "remote", "get-url", "origin") if mark else (1, "", "")
    if not mark or rc != 0 or rc2 != 0 or not same_origin(top, url, got):
        raise Stop(4, f"{dest} is not the clone this helper made for #{n} from this folder's origin; nothing was removed")
    lock_id = f"idd-clone-cleanup-{secrets.token_hex(4)}"
    ns = f"refs/idd-clone-cleanup/{lock_id}/"   # the refs of this run's own fetch; removed before the second look
    refused = take_lock(dest, lock_id)
    if refused:
        return keep(n, dest, [refused])
    try:
        before = fingerprint(dest, ns)
        why = local_reasons(dest, root, top)
        if not why:
            why = remote_reasons(dest, ns)
        drop_namespace(dest, ns)
        # the remote queries take time: what was checked is read again, and any difference keeps the clone
        if not why and fingerprint(dest, ns) != before:
            why = ["it changed while it was checked (HEAD, a ref, the stash, the index, the work tree or what is "
                   "under .claude/.idd): a session may be working in it"]
        if why:
            return keep(n, dest, why)
        return remove(n, top, parent, dest)   # the lock goes with the folder
    finally:
        if os.path.lexists(dest):
            drop_namespace(dest, ns)
            drop_lock(dest, lock_id)


def keep(n, dest, why):
    say(f"the clone of #{n} is kept: {dest}")
    for reason in why:
        say(f"  kept because: {reason}")
    say(f"  when that is settled: python3 {os.path.join(HERE, 'idd-clone.py')} cleanup {n} --repo-root <the main folder>")
    print(f"kept {dest}")
    return 5


def remove(n, top, parent, dest):
    gone = os.path.join(parent, f".clone-{n}.gone-{secrets.token_hex(4)}")
    if os.path.islink(dest) or not made_here(top, n, dest):
        raise Stop(4, f"{dest} changed while it was checked; nothing was removed")
    try:
        os.rename(dest, gone)
    except OSError as exc:
        raise Stop(3, f"could not move {dest} away: {exc.strerror}")
    try:
        shutil.rmtree(gone)
    except OSError as exc:
        raise Stop(3, f"the clone of #{n} was moved to {gone} and could not be removed entirely: {exc.strerror or exc}")
    say(f"removed the clone of #{n}: {dest} (everything in it is on origin)")
    print(f"removed {dest}")
    return 0


def list_clones(root):
    top, _ = home(root)
    for clone in workdirs.clones_under(top):
        if clone["kind"] != "clone" or not made_here(top, clone["issue"], clone["path"]):
            continue
        row = workdirs.look(clone["path"], standalone=True)
        row.update(kind="clone", path=clone["path"], pr="-", locked=False, prunable=False)
        fields = workdirs.line(row).split("\t")
        print("\t".join([f"#{clone['issue']}", fields[1], fields[2], fields[4], fields[5], fields[6]]))
    return 0


def usage():
    say("usage: idd-clone.py create <N> --repo-root <dir> | idd-clone.py in-clone --cwd <dir> | "
        "idd-clone.py list --repo-root <dir> | idd-clone.py cleanup <N> --repo-root <dir>")
    return 2


def main(argv):
    if len(argv) == 4 and argv[0] in ("create", "cleanup") and argv[2] == "--repo-root" and argv[3]:
        if not re.fullmatch(r"[1-9][0-9]{0,9}", argv[1]):
            say(f"idd-clone: '{argv[1]}' is not an issue number")
            return 2
        return (create if argv[0] == "create" else cleanup)(int(argv[1]), argv[3])
    if len(argv) == 3 and argv[0] == "list" and argv[1] == "--repo-root" and argv[2]:
        return list_clones(argv[2])
    if len(argv) == 3 and argv[0] == "in-clone" and argv[1] == "--cwd" and argv[2]:
        return in_clone(argv[2])
    return usage()


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Stop as stop:
        say(f"idd-clone: {stop}")
        sys.exit(stop.code)
