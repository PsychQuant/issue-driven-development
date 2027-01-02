#!/usr/bin/env python3
"""idd-clone.py — the standalone clone a second session works in (#488).

When `idd-implement` Step 0.4 finds the tree lock held by another live session, it works in a clone of its own, not
in a git linked worktree: Spectra run in a linked worktree writes into the main working tree, and the spec
preflight stops there. The clone is made the way rest mode makes the directory of an issue (`rest-queue.py next`):
`git clone --reference-if-able <main folder> --dissociate` of the origin URL, below `.claude/worktrees/` of the
main folder.

Usage:
  idd-clone.py create <N> --repo-root <dir> [--dir <place>]
      Makes <main folder>/.claude/worktrees/clone-<N>, or reuses the one an earlier call made for the same issue and
      origin. <main folder> is the main working tree of the repository that holds <dir>. The clone is on origin's
      default branch at what origin has: a commit that exists only in the main folder is not in it.
      --dir <place> puts the clone at that path instead, for a session that may not write into the main folder (#880).
      Two kinds of place are taken (a closed list): a path outside every git repository, and
      `.claude/worktrees/clone-<N>` of a linked worktree of this repository that is not inside a clone. Nothing is
      there yet, or the clone of #N. The folders above it are made. In a linked worktree the clone goes when the
      worktree is removed. The place is recorded in the git directory the worktrees share (`idd-clone-places`) and in
      the mark, so that a later create without --dir, list, cleanup and idd-workdirs.py find the clone. An issue has
      one clone: while it has one, another --dir is refused; also when the recorded one is not there now, because the
      folder may be away or moved, and hold commits that are nowhere else. A clone that was moved is taken back with
      --dir <where it is now>.
      In the clone: its submodules, checked out at any depth (without a password prompt; git skips one whose update is
      none), and when one cannot be, no clone is handed out (#842); user.name and user.email of the main folder; an
      exclude file for what the plugin keeps out of git; a mark in its git directory; and a copy of the main folder's
      own `.claude/.idd/local.json`, the whole file, when that file meets the conditions the CI gate sets for it
      (below); in a new clone also core.hooksPath of the main folder, when the clone can run the same hooks (below).
      stdout: the directory, on the last line. stderr: what was done, with one line that begins `config:` and one
      that begins `hooks:`.
  idd-clone.py in-clone --cwd <dir> [--issue <N>]
      Exit 0 and print the main folder when <dir> is inside a clone that `create` made; exit 1 otherwise. With --issue
      only when <dir> is the top of the clone of #N, where `create` put it.
  idd-clone.py hooks --cwd <dir>
      Before a commit or a push from <dir> (#997): one line on stdout when the main folder that <dir> was made from (as
      a clone, a folder of a rest run or a linked worktree) runs a git hook that git does not run in <dir>, or when that
      cannot be told; nothing otherwise. git itself says nothing when there is no hook. It is a notice: exit 0 either way.
  idd-clone.py list --repo-root <dir>
      One line for each clone `create` made for the main folder (#836), tab-separated: `#<N>`, the directory, the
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
     already there;
  5. git ignores the path in the clone: a .gitignore of the repository that un-ignores it wins over the clone's
     exclude file, and the settings could then be committed.
No file in the main folder is `config: none`. The line names the top-level fields the file sets, never a value.

git hooks (#997): `git clone` copies neither core.hooksPath nor the files in the git directory. create sets
core.hooksPath in a clone that it makes, to the value as the main folder has it, only when all of these hold (closed
list):
  1. the main folder has a value, and the clone does not get the same one by itself (a global setting);
  2. the value is a relative path of a folder inside the working tree: not its top, no `~`, no `..`, not in `.git`;
  3. git lists no untracked file in that folder of the main folder, ignored ones included: an older husky has a tracked
     hook that reads a file git ignores, and every commit in the clone would fail;
  4. in the clone git tracks a file in that folder, and no part of the path is a symbolic link.
Nothing in the git directory is copied, and a clone that is used again keeps its setting, also none. The line begins
`hooks: carried`, `hooks: none` (the main folder runs no hook), `hooks: same` (the clone runs the same hooks without a
setting of its own), `hooks: not run in the clone` (with the hooks and the reason) or `hooks: kept` (used again). A hook
is an executable file with a name of HOOKS in the folder git reads; what a newer git reads from its configuration
(`hook.<name>.command`) is not looked at.

cleanup removes the folder only when all of these hold (closed list; anything else, and anything that cannot be
read, keeps it):
  1. the place is `<main folder>/.claude/worktrees/clone-<N>`, or the one `create --dir` recorded while a folder is
     there, reached through no symbolic link, a folder with a git directory of its own that holds the mark of `create`
     for #N and this main folder, with the same origin (otherwise exit 4: the helper does not judge a folder it did
     not make);
  2. neither <dir> nor the directory the command runs in is inside it, and cleanup takes its tree lock for itself
     (idd-tree-lock.sh acquire, this process as the holder; a lock whose holder is gone is reclaimed) and holds it
     until the folder is gone or kept: a session that starts in the clone meanwhile is refused;
  3. HEAD is on a branch; no merge, rebase, cherry-pick, revert or bisect is under way; there is no stash; it has
     no linked worktree of its own and no submodule that was ever checked out;
  4. `git status` shows no change and no untracked file. A file git ignores does not count (build output), except
     under .claude/: .claude/worktrees is empty, and .claude/.idd holds nothing but this closed list, because
     everything else IDD keeps there (the correction archive of /idd-edit --correct, attachments, run state, logs)
     exists only in that folder: local.json with the same bytes as the main folder's own, tree-lock*,
     verify-engine/ (made again by verify-round.py engine-copy), and state/idd-ci-gate-<full commit id>.json. The
     folder idd-discarded-changes of its git directory is absent or empty: leftover-change.py keeps a change there
     that idd-plan discarded (#497). No file below a .claude/.idd/attachments/ in a subfolder is untracked: an attachment
     kept on this machine only is ignored by git, also where a run with --cwd <subfolder> put it (#420);
  5. a fetch of origin's branches and tags into refs/idd-clone-cleanup/<run>/ only (no prune, no tags, no
     remote-tracking refspec: no ref the clone had is pruned, moved or overwritten, whatever fetch.prune and
     fetch.pruneTags say) and `git ls-remote origin` both work, and every ref of the clone other than origin's
     remote-tracking refs is on origin: a ref of origin that is on this machine reaches it, or origin has a ref that
     names exactly that commit (GitHub keeps `refs/pull/<n>/head` after a squash merge deletes the branch). The
     namespace is removed again;
  6. read again after 5, HEAD, the refs and the stash, the index, git status and what is under .claude/.idd,
     .claude/worktrees, that folder of the git directory and the attachments in subfolders are what they were before 3:
     anything else keeps the folder ("it changed while it was checked").
  7. asked with 3 and 4, and again with 6: no other git repository lies below it that may hold something of its own, also
     in a folder git ignores, and it is the main folder of no clone that is there (nested_repositories in
     lib/workdirs.py says which repositories do not count, #880).
Not looked at: commits that only the reflog reaches (after a reset or an amend). No hook of the clone runs meanwhile.

Exit: 0 done (cleanup: removed, or nothing was there) · 1 in-clone: not in such a clone · 2 usage · 3 git could not
do it (no repository, no origin, the clone or its submodules failed; cleanup: the folder could not be removed) · 4 the
place is taken by something this helper did not make, or is reached through a link; #N got a clone meanwhile, or the
recorded one is not there now; with --dir also: #N has its clone elsewhere, or the place is not one of the two kinds ·
5 cleanup: the clone was kept, and the reasons are on stderr.
"""
import contextlib
import fcntl
import json
import os
import re
import secrets
import shlex
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "lib"))
from ghread import no_userinfo  # noqa: E402
import workdirs  # noqa: E402
import configcopy  # noqa: E402
import mainworktree  # noqa: E402
WORKTREES = (".claude", "worktrees")
DISCARDED = (".git", "idd-discarded-changes")   # where leftover-change.py keeps a change that was discarded (#497)
MARK_NAME = "idd-clone-mark"   # in the git directory of the clone: the issue and the main folder it was made for
CARRIED = ("user.name", "user.email")
# The hooks git runs where one commits and pushes (githooks(5)); a closed list. Not in it: those of the side that
# receives a push, those of git-p4, and fsmonitor-watchman, which runs only when core.fsmonitor names it.
HOOKS = ("applypatch-msg", "commit-msg", "post-applypatch", "post-checkout", "post-commit", "post-index-change",
         "post-merge", "post-rewrite", "pre-applypatch", "pre-auto-gc", "pre-commit", "pre-merge-commit", "pre-push",
         "pre-rebase", "prepare-commit-msg", "reference-transaction", "sendemail-validate")
CONFIG_PARTS = configcopy.configsource.CONFIG_PARTS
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
    """The main working tree of the repository that holds `root` (lib/mainworktree.py, #865)."""
    try:
        return mainworktree.find(root, run_git)
    except mainworktree.NoMain as why:
        raise Stop(3, str(why))


def run_git(root, *args):
    """git for lib/configsource.py and lib/mainworktree.py: (exit code, stdout, stderr)."""
    return git(root, *args)


def write_config(clone, raw):
    """Write the bytes as the clone's own untracked config. Returns None, or why it was not written."""
    try:
        fd = os.open(clone, configcopy.FOLDER)
    except OSError as exc:
        return f"the clone cannot be opened ({exc.strerror})"
    try:
        return configcopy.write(fd, raw, lambda _root, *args: git(clone, *args))
    finally:
        os.close(fd)


def copy_config(top, clone):
    """#843: the whole file, so that a run in the clone reads the settings a run in the main folder reads. A copy
    that held `ci` alone hid every other field of the main folder's file from the readers that walk up."""
    kind, value = configcopy.read(top, os.getuid(), run_git)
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


def shown(text):
    """A value or a path in a message: control characters escaped, and cut."""
    return repr(text)[1:-1][:300]


def hooks_of(tree):
    """(core.hooksPath at the top `tree` of a working tree, or None; {name: file} of the hooks git runs there)."""
    rc, value, _ = git(tree, "config", "--get", "core.hooksPath")
    value = value if rc == 0 else None
    rc, folder, _ = git(tree, "rev-parse", "--git-path", "hooks")
    if rc != 0 or value == "":   # an empty value turns the hooks off
        return value, {}
    files = ((name, os.path.join(tree, folder, name)) for name in HOOKS)
    return value, {name: path for name, path in files if os.path.isfile(path) and os.access(path, os.X_OK)}


def not_run(main, here):
    """The hooks the main folder runs and the other folder does not (both as hooks_of gives them). A hook of the same
    name is the same hook when both folders have the same setting, or the files are the same: a template can put
    another pre-push into every clone."""
    (value, theirs), (own, ours) = main, here
    same_setting = value is not None and value == own
    return [name for name, path in theirs.items() if name not in ours
            or not (same_setting or same_dir(path, ours[name]) or same_bytes(path, ours[name]))]


def runs_from(main, names):
    where_from = "its own git directory" if main[0] is None else f"core.hooksPath={shown(main[0])}"
    return f"the main folder runs {', '.join(names)} from {where_from}"


def why_not_carried(top, clone, value):
    """Why core.hooksPath of the main folder is not set in the clone, by lines 2 to 4 of the list in the module text, or
    None when it can be."""
    parts = [p for p in value.split("/") if p not in ("", ".")]
    if value.startswith(("/", "~")) or not parts or {"..", ".git"} & {p.lower() for p in parts}:
        return "that is not the path of a folder inside the working tree"
    folder = "/".join(parts)
    rc, out, _ = git(top, "--literal-pathspecs", "ls-files", "--others", "-z", "--", folder)
    if rc != 0 or out:
        return f"git does not track {shown(out.split(chr(0))[0]) or 'every file'} there, and a clone does not get it"
    path = clone
    for part in parts:
        path = os.path.join(path, part)
        if os.path.islink(path):
            return f"{shown(os.path.relpath(path, clone))} is a symbolic link"
    rc, out, _ = git(clone, "--literal-pathspecs", "ls-files", "-z", "--", folder)
    if rc != 0 or not os.path.isdir(path) or not any(p.startswith(folder + "/") for p in out.split("\0")):
        return "git tracks no file in that folder in the clone, which has what origin has"
    return None


def carry_hooks(top, clone):
    """Let a clone that was made now run the hooks of the main folder when it can, and say in one line what holds (#997)."""
    main, here = hooks_of(top), hooks_of(clone)
    why = "a clone does not get the files of a git directory"
    if main[0] is not None:
        why = why_not_carried(top, clone, main[0])
        if why is None and main[0] != here[0]:
            if git(clone, "config", "core.hooksPath", main[0])[0] != 0:
                raise Stop(3, "could not set core.hooksPath in the clone")
            here = hooks_of(clone)
            left = not_run(main, here)
            say(f"hooks: carried — core.hooksPath={shown(main[0])}, as in the main folder ({', '.join(here[1]) or 'no hook in it'})"
                + (f"; not in the clone: {', '.join(left)}" if left else ""))
            return
    say_hooks(main, here, "same — the clone runs the hooks of the main folder without a setting of its own",
              why or "the clone has what origin has")


def say_hooks(main, here, runs, why):
    left = not_run(main, here)
    if not main[1]:
        say("hooks: none — the main folder runs no git hook")
    elif left:
        say(f"hooks: not run in the clone — {runs_from(main, left)}: {why}")
    else:
        say(f"hooks: {runs} ({', '.join(main[1])})")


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
            and isinstance(mark.get("issue"), int) and not isinstance(mark.get("issue"), bool) \
            and isinstance(mark.get("dir", ""), str):
        return mark
    return None


def default_place(top, n):
    return os.path.join(top, *WORKTREES, f"clone-{n}")


def placed(mark):
    """Where `create` put the clone that carries `mark`: `dir` is there only when the place was given (#880)."""
    return mark.get("dir") or default_place(mark["root"], mark["issue"])


def given_places(top):
    try:
        return workdirs.given_places(top)
    except workdirs.PlacesUnreadable as why:
        raise Stop(3, f"the record of the clones made with --dir could not be read: {why}")


@contextlib.contextmanager
def places_lock(top):
    """One process at a time reads the record, writes it and moves a clone to or from its place (#880): two sessions
    with different places for one issue both succeeded, and the clone of the first was in no record. The lock is on a
    file of its own, `idd-clone-lock` in the git directory the worktrees share; it stays there, empty."""
    try:
        fd = os.open(os.path.join(os.path.dirname(workdirs.places_file(top)), "idd-clone-lock"),
                     os.O_RDWR | os.O_CREAT | NOFOLLOW, 0o644)
    except (OSError, workdirs.PlacesUnreadable) as why:
        raise Stop(3, f"the record of the clones could not be locked: {why}")
    try:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX)
        except OSError as exc:
            raise Stop(3, f"the record of the clones could not be locked: {exc.strerror}")
        yield
    finally:
        os.close(fd)


def forget(top, n):
    """The command that takes the recorded place of #n out, for a person who knows that the clone is gone."""
    return f"git config --file {shlex.quote(workdirs.places_file(top))} --remove-section clone.{n}"


def record_place(top, n, dest):
    """Remember (dest) or forget (None) the given place of the clone of #n. → None, or git's reason."""
    path = workdirs.places_file(top)
    what = ("--remove-section", f"clone.{n}") if dest is None else (f"clone.{n}.dir", dest)
    rc, _, err = git(top, "config", "--file", path, *what)
    return None if rc == 0 else (err.splitlines() or [f"git config exited {rc}"])[-1]


def check_given(top, n, place):
    """The real path of a place given with --dir; nothing is made. Two kinds are taken (a closed list, #880): outside
    every git repository, and `.claude/worktrees/clone-<n>` of a linked worktree of this repository. Anywhere else the
    clone would be somebody's untracked folder, or an ignored one that goes when the folder around it is cleaned."""
    place = os.path.abspath(place)
    dest = os.path.join(os.path.realpath(os.path.dirname(place)), os.path.basename(place))
    if dest == default_place(top, n):
        return dest
    above, repositories = os.path.dirname(dest), []
    # git looks neither in one of these nor above it, and rev-parse below answers by the same rule
    ceilings = [os.path.realpath(c) for c in os.environ.get("GIT_CEILING_DIRECTORIES", "").split(os.pathsep) if os.path.isabs(c)]
    while above not in ceilings:
        if os.path.lexists(os.path.join(above, ".git")) or workdirs.looks_bare(above):
            repositories.append(above)
        if above == os.path.dirname(above):
            break
        above = os.path.dirname(above)
    only = (f"; a clone goes outside every git repository, or to {'/'.join(WORKTREES)}/clone-{n} of a linked worktree "
            "of this repository")
    if not repositories:
        above = os.path.dirname(dest)
        while not os.path.isdir(above):
            above = os.path.dirname(above)
        rc, _, err = git(above, "rev-parse", "--git-dir", LC_ALL="C")
        if rc == 0 or "not a git repository" not in err:
            raise Stop(4, f"it cannot be told whether {dest} is inside a git repository{only}")
        return dest
    for folder in repositories:
        if os.path.lexists(os.path.join(folder, ".git", MARK_NAME)):
            raise Stop(4, f"{dest} is inside the clone {folder} and would go with it{only}")
    tree, tail = dest, os.path.join(*WORKTREES, f"clone-{n}")
    for _ in tail.split(os.sep):
        tree = os.path.dirname(tree)
    if os.path.join(tree, tail) != dest or not linked_worktree(top, tree):
        raise Stop(4, f"{dest} is inside the git repository {repositories[0]}{only}")
    if git(tree, "check-ignore", "-q", "--", dest)[0] != 0:
        raise Stop(4, f"git does not ignore {dest} in the worktree {tree}, so the clone would show there as untracked")
    return dest


def linked_worktree(top, tree):
    """True when the folder `tree` is the top of a working tree of the repository `top` is the main folder of."""
    if not os.path.isdir(tree):
        return False
    rc, got, _ = git(tree, "rev-parse", "--show-toplevel")
    rc2, common, _ = git(tree, "rev-parse", "--git-common-dir")
    rc3, ours, _ = git(top, "rev-parse", "--git-common-dir")
    return rc == rc2 == rc3 == 0 and same_dir(got, tree) \
        and same_dir(os.path.join(tree, common), os.path.join(top, ours))


def make_folders(path):
    """Make `path` and the folders above it that are not there. → those it made, the uppermost first."""
    todo, made = [], []
    while not os.path.lexists(path):
        todo.append(path)
        path = os.path.dirname(path)
    try:
        for folder in reversed(todo):
            try:
                os.mkdir(folder)
                made.append(folder)
            except FileExistsError:
                pass   # another call made it meanwhile
        if todo and not os.path.isdir(todo[0]) or not os.path.isdir(path):
            raise NotADirectoryError(20, "a file is in the way")
    except OSError as exc:
        drop_folders(made)
        raise Stop(3, f"could not make {(todo or [path])[0]}: {exc.strerror}")
    return made


def drop_folders(made):
    for folder in reversed(made):
        try:
            os.rmdir(folder)   # an empty one only
        except OSError:
            return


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


def own_folder(top):
    """.claude/worktrees of the main folder, made when it is not there."""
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
    return parent


def usable(top, n, dest, url):
    """The mark of the clone at `dest` when create may hand it out again, else None: one that create made for this main
    folder. At the usual place, also one whose mark names a main folder that is gone: that folder was moved."""
    mark = made_here(top, n, dest)
    if not mark and dest == default_place(top, n) and workdirs.own_git_dir(dest):
        old = read_mark(os.path.join(dest, ".git"))
        mark = old if old and old["issue"] == n and not os.path.lexists(old["root"]) else None
    rc, got, _ = git(dest, "remote", "get-url", "origin") if mark else (1, "", "")
    return mark if rc == 0 and same_origin(top, url, got) else None


def where(top, n, want):
    """(the place for the clone of #n, whether the clone is there already). `want`: the place given with --dir, or None.
    An issue has one clone (#880): Stop 4 when it has one elsewhere, and when the recorded one is not at its place now,
    because it may be away or moved and hold commits that are nowhere else."""
    known, usual = given_places(top).get(n), default_place(top, n)
    if known and made_here(top, n, known):
        if want and not same_dir(want, known):
            raise Stop(4, f"the clone of #{n} is already at {known}; work there, or remove it with cleanup first")
        return known, True
    dest = want or usual
    if known:
        mark = made_here(top, n, dest)
        if mark and mark.get("dir") == known:
            return dest, True   # that clone, moved by hand
        what = "what is there now is not that clone" if os.path.lexists(known) else "nothing is there now"
        raise Stop(4, f"the clone of #{n} was put at {known}, and {what}. It may hold commits that are nowhere else, so no "
                      f"other one is made. Bring the folder back when it is away for the moment (a disk that is not "
                      f"mounted); when it was moved: create {n} --dir <where it is now>; when it is gone for good, "
                      f"forget it and run this again: {forget(top, n)}")
    if want and want != usual and workdirs.own_git_dir(usual) and read_mark(os.path.join(usual, ".git")):
        raise Stop(4, f"the clone of #{n} is already at {usual}; work there, or remove it with cleanup first")
    return dest, os.path.lexists(dest)


def settle(top, n, dest, mark):
    """The record and the mark of a clone that is used again name the place it is at."""
    given = dest if dest != default_place(top, n) else None
    if given_places(top).get(n) != given:
        why = record_place(top, n, given)
        if why:
            raise Stop(3, f"the place of the clone could not be recorded: {why}")
    if mark.get("dir") != given:
        try:
            write_mark(os.path.join(dest, ".git"), dict({k: v for k, v in mark.items() if k != "dir"},
                                                        **({"dir": given} if given else {})))
        except OSError as exc:
            raise Stop(3, f"the mark of the clone could not be written: {exc.strerror or exc}")


def write_mark(gitdir, mark):
    tmp = os.path.join(gitdir, f"{MARK_NAME}.{secrets.token_hex(4)}")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | NOFOLLOW, 0o644)
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(mark, fh)
    os.replace(tmp, os.path.join(gitdir, MARK_NAME))


def create(n, root, place=None):
    top = main_folder(root)
    rc, url, _ = git(top, "remote", "get-url", "origin")
    if rc != 0 or not url:
        raise Stop(3, f"{top} has no origin to clone from")
    shown = no_userinfo(url)   # the messages below are printed, and the URL can hold a user name and a password
    want = None
    if place is not None:
        ignore_in_main(top)   # the shared exclude file, before git is asked whether it ignores the place
        want = check_given(top, n, place)
    with places_lock(top):
        dest, there = where(top, n, want)
        if there:
            mark = usable(top, n, dest, url)
            if not mark:
                raise Stop(4, f"{dest} exists and is not the clone this helper made for #{n} from {shown}; "
                              "move it away or remove it, then run this again")
            settle(top, n, dest, mark)
    if there:
        init_submodules(dest, n)
        say(f"reusing the clone of #{n}: {dest}")
        ignore_in_main(top)
        if not os.path.lexists(os.path.join(dest, *CONFIG_PARTS)):
            copy_config(top, dest)
        else:
            say("config: kept — the clone already has a .claude/.idd/local.json")
        say_hooks(hooks_of(top), hooks_of(dest), "kept — the clone was there before and runs the hooks of the main folder",
                  "the clone was there before, and its settings stay as they are")
        print(dest)
        return 0
    if dest == default_place(top, n):
        own_folder(top)
        given, made = False, []
    else:
        given, made = True, make_folders(os.path.dirname(dest))
    ignore_in_main(top)
    tmp = os.path.join(os.path.dirname(dest), f".clone-{n}.tmp-{secrets.token_hex(4)}")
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
            write_mark(gitdir, {"issue": n, "root": top, **({"dir": dest} if given else {})})
        except OSError as exc:
            raise Stop(3, f"could not write into the clone: {exc.strerror or exc}")
        copy_config(top, tmp)
        carry_hooks(top, tmp)   # after the submodules: what is done here runs none of them
        with places_lock(top):   # read again: making the clone took time, and another session may have made one (#880)
            now, there = where(top, n, want)
            if there or now != dest or os.path.lexists(dest):
                raise Stop(4, f"{now} appeared while the clone was made; nothing was put there")
            # the record first: a clone no record names would never be cleaned up
            why = record_place(top, n, dest) if given else None
            if why:
                raise Stop(3, f"the place of the clone could not be recorded: {why}")
            try:
                os.rename(tmp, dest)
            except OSError as exc:
                if given:
                    record_place(top, n, None)
                raise Stop(4, f"could not move the clone to {dest}: {exc.strerror}")
            made = []
    finally:
        if os.path.lexists(tmp):
            shutil.rmtree(tmp, ignore_errors=True)
        drop_folders(made)
    say(f"made a clone of its own for #{n}: {dest} (origin {shown}); it starts from what origin has, and its commits "
        "reach the main folder only through origin")
    print(dest)
    return 0


def in_clone(cwd, n=None):
    rc, gitdir, _ = git(cwd, "rev-parse", "--absolute-git-dir")
    mark = read_mark(gitdir) if rc == 0 and gitdir else None
    if not mark or (n is not None and (mark["issue"] != n or not same_dir(cwd, placed(mark)))):
        return 1
    print(mark["root"])
    return 0


def hooks(cwd):
    """The notice before a commit or a push from `cwd` (#997). It never stops one, so the answer is 0 in every case."""
    try:
        step = workdirs.made_from(cwd)
    except mainworktree.NoMain as why:
        print(f"hooks: it cannot be told whether the hooks of the main folder run here: {shown(str(why))}")
        return 0
    if step:
        main = hooks_of(step[1])
        left = not_run(main, hooks_of(step[0]))
        if left:
            print(f"hooks: not run here — {runs_from(main, left)}; a commit or a push from this folder goes without "
                  f"{'it' if len(left) == 1 else 'them'}, and git does not say so")
    return 0


def same_dir(a, b):
    try:
        return os.path.samefile(a, b)
    except OSError:
        return False


def home(root):
    """(the main folder, the clone `root` is in or None). In a clone of `create`, the main folder is the one its mark
    names, when the clone is where `create` put it."""
    top = main_folder(root)
    mark = read_mark(os.path.join(top, ".git")) if os.path.isdir(os.path.join(top, ".git")) else None
    if mark and same_dir(top, placed(mark)):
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
    known, usual = given_places(top).get(n), default_place(top, n)
    if known and os.path.lexists(known) and (made_here(top, n, known) or not os.path.lexists(usual)):
        if os.path.realpath(known) != known:   # create recorded the real path
            raise Stop(4, f"{known} is reached through a symbolic link; nothing is removed through a link")
        return os.path.dirname(known), known
    if known:
        what = "what is there now is not that clone" if os.path.lexists(known) else "it is not there now"
        say(f"create put the clone of #{n} at {known}, and {what}. The place stays recorded; when the clone is gone for "
            f"good, forget it: {forget(top, n)}")
    parent = top
    for part in WORKTREES:
        parent = os.path.join(parent, part)
        if os.path.islink(parent):
            raise Stop(4, f"{parent} is a symbolic link; nothing is removed through a link")
    return parent, os.path.join(parent, f"clone-{n}")


def nested_reasons(dest):
    """Why the clone at `dest` stays, from the other repositories that would go with it (line 7)."""
    why = [f"{path} is {reason}" for path, reason in workdirs.nested_repositories(dest)]
    try:
        own = [f"#{n} at {path}" for n, path in sorted(workdirs.given_places(dest).items()) if os.path.lexists(path)]
    except workdirs.PlacesUnreadable as exc:
        return why + [f"its record of the clones made from it could not be read ({exc})"]
    return why + ([f"it is the main folder of the clones {', '.join(own)}"] if own else [])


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
    kept, shown = os.path.join(dest, *DISCARDED), "/".join(DISCARDED)
    try:
        names = sorted(os.listdir(kept)) if os.path.lexists(kept) else []
    except OSError as exc:
        why.append(f"{shown} could not be read ({exc.strerror})")
    else:
        if names:
            why.append(f"{', '.join(names)} in {shown} exists only in the clone (a change that idd-plan discarded)")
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
    below = attachments_below(dest)
    if below is None:
        why.append("the attachments in its subfolders could not be listed")
    return why + [f"{path} exists only in the clone (an attachment git does not track)" for path in below or []]


def attachments_below(dest):
    """The files below a .claude/.idd/attachments/ of a subfolder that git does not track, ignored or not, as
    idd-worktree.sh asks for them (#420); None when git cannot list them. Those at the top are in `names` above."""
    rc, out, _ = git(dest, "ls-files", "--others", "-z", "--", ":(top,glob)**/.claude/.idd/attachments/**")
    return sorted(p for p in out.split("\0") if p and not p.startswith(".claude/.idd/")) if rc == 0 else None


def same_bytes(a, b):
    try:
        if os.path.islink(a) or os.path.islink(b):
            return False
        with open(a, "rb") as fa, open(b, "rb") as fb:
            return fa.read(configcopy.MAX_BYTES + 1) == fb.read(configcopy.MAX_BYTES + 1)
    except OSError:
        return False


def fingerprint(dest, skip_prefix):
    """What cleanup checked, read again before the delete: HEAD, every ref and the stash, the index, the work tree as
    git status shows it, and the names, sizes and times of what is under .claude/.idd, .claude/worktrees and the folder
    of the discarded changes, and of the attachments in subfolders. The lock files and the refs of this run's own fetch are left out."""
    parts = []
    for args in (("symbolic-ref", "--quiet", "HEAD"), ("rev-parse", "--quiet", "--verify", "HEAD"),
                 ("for-each-ref", "--format=%(objectname) %(refname)"), ("stash", "list"), ("ls-files", "--stage", "-z"),
                 ("status", "--porcelain=v1", "-z", "--untracked-files=all", "--ignore-submodules=none")):
        rc, out, _ = git(dest, "-c", "core.hooksPath=/dev/null", *args)   # git status can run post-index-change
        if args[0] == "for-each-ref":
            out = "\n".join(l for l in out.splitlines() if not l.split(" ", 1)[-1].startswith(skip_prefix))
        parts.append((args[0], rc, out))
    for sub in ((".claude", ".idd"), WORKTREES, DISCARDED):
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
    for path in attachments_below(dest) or []:
        try:
            st = os.lstat(os.path.join(dest, path))
            parts.append((path, st.st_mode, st.st_size, st.st_mtime_ns))
        except OSError:
            parts.append((path, None))
    parts.append(workdirs.nested_repositories(dest))   # git status shows none of those in an ignored folder (#880)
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
        subprocess.run(["git", "-C", dest, "-c", "core.hooksPath=/dev/null", "update-ref", "--stdin"],
                       input=out + "\n", capture_output=True, text=True)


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
        why = local_reasons(dest, root, top) + nested_reasons(dest)
        if not why:
            why = remote_reasons(dest, ns)
        drop_namespace(dest, ns)
        # the remote queries take time: what was checked is read again, and any difference keeps the clone
        if not why and fingerprint(dest, ns) != before:
            why = ["it changed while it was checked (HEAD, a ref, the stash, the index, the work tree or what is "
                   "under .claude/.idd or .git/idd-discarded-changes, or an attachment in a subfolder): a session may be working in it"]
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
    with places_lock(top):
        recorded = given_places(top).get(n) == dest   # the record of another place stays: that clone may be away (#880)
        if os.path.islink(dest) or not made_here(top, n, dest):
            raise Stop(4, f"{dest} changed while it was checked; nothing was removed")
        try:
            os.rename(dest, gone)
        except OSError as exc:
            raise Stop(3, f"could not move {dest} away: {exc.strerror}")
        why = record_place(top, n, None) if recorded else None
        if why:
            say(f"⚠ the record of its place could not be taken out ({why}); take it out with: {forget(top, n)}")
    try:
        shutil.rmtree(gone)
    except OSError as exc:
        raise Stop(3, f"the clone of #{n} was moved to {gone} and could not be removed entirely: {exc.strerror or exc}")
    say(f"removed the clone of #{n}: {dest} (everything in it is on origin)")
    print(f"removed {dest}")
    return 0


def list_clones(root):
    top, _ = home(root)
    for clone in workdirs.clones_under(top, given_places(top)):
        if clone["kind"] != "clone" or not made_here(top, clone["issue"], clone["path"]):
            continue
        row = workdirs.look(clone["path"], standalone=True)
        row.update(kind="clone", path=clone["path"], pr="-", locked=False, prunable=False)
        fields = workdirs.line(row).split("\t")
        print("\t".join([f"#{clone['issue']}", fields[1], fields[2], fields[4], fields[5], fields[7]]))
    return 0


def usage():
    say("usage: idd-clone.py create <N> --repo-root <dir> [--dir <place>] | idd-clone.py in-clone --cwd <dir> [--issue <N>] | "
        "idd-clone.py hooks --cwd <dir> | "
        "idd-clone.py list --repo-root <dir> | idd-clone.py cleanup <N> --repo-root <dir>")
    return 2


def main(argv):
    number = r"[1-9][0-9]{0,9}"
    options = dict(zip(argv[2::2], argv[3::2])) if argv[:1] in (["create"], ["cleanup"]) and len(argv) in (4, 6) else {}
    if options.get("--repo-root") and all(options.values()) and len(options) == len(argv) // 2 - 1 \
            and set(options) <= {"--repo-root", *(["--dir"] if argv[0] == "create" else [])}:
        if not re.fullmatch(number, argv[1]):
            say(f"idd-clone: '{argv[1]}' is not an issue number")
            return 2
        if argv[0] == "create":
            return create(int(argv[1]), options["--repo-root"], options.get("--dir"))
        return cleanup(int(argv[1]), options["--repo-root"])
    if len(argv) == 3 and argv[0] == "list" and argv[1] == "--repo-root" and argv[2]:
        return list_clones(argv[2])
    if len(argv) == 3 and argv[0] == "in-clone" and argv[1] == "--cwd" and argv[2]:
        return in_clone(argv[2])
    if len(argv) == 5 and argv[0] == "in-clone" and argv[1] == "--cwd" and argv[2] and argv[3] == "--issue" \
            and re.fullmatch(number, argv[4]):
        return in_clone(argv[2], int(argv[4]))
    if len(argv) == 3 and argv[0] == "hooks" and argv[1] == "--cwd" and argv[2]:
        return hooks(argv[2])
    return usage()


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Stop as stop:
        say(f"idd-clone: {stop}")
        sys.exit(stop.code)
