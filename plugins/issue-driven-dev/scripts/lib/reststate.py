"""reststate.py — what the state of a rest run is, and how its files are read (#478).

scripts/rest-queue.py writes the state and reads it; scripts/close-stage.py reads the review flag from it. Both
decide here whether a file found at the state's place is a state: a file that one of them takes for a state and the
other does not would let the close stage merge an issue of a run whose review flag nobody can read.

The state is below the directory the run was started in, R, which is the top of its repository. Each issue runs in a
directory of its own at R/.claude/worktrees/rest-<N>; the helpers find the run of a directory by that place (run_of),
and accept the directory only when it is bound to its issue (bound): the mark that next wrote into its git directory,
the URLs git reports for its origin, and the working tree git finds there are those of the issue. Every path a state
names is a path of the run whose working tree holds it (belongs): a state copied from another working tree is not used.

One session runs a run: the one that holds its token. Both helpers compare a token here (owns) and take the lock of a
run here (lock), so that neither can check a token, or wait for the lock, in a way the other does not.
"""
import ctypes
import fcntl
import hashlib
import hmac
import json
import os
import re
import stat
import subprocess
import sys
import time

import folderid
from ghread import CHILD_ENV_DROPPED, GIT_PLACE_VARS, parse_iso

STATE_NAME = "idd-all-rest.json"
LOCK_NAME = "idd-all-rest.lock"
MARK_NAME = "idd-rest-mark"   # in the git directory of the directory of an issue: the value next chose for it
STATE_VERSION = 7   # 2: the path and the default branch · 3: the review flag · 5: each issue in a directory of its own · 6: one token per run · 7: the URL of origin, read at start
STATE_TTL = 24 * 3600   # the same life as the close stage's run state and the unattended marker
PATHS = {"PR": "unattended", "direct-commit": "unattended"}   # the paths a run can be on, each with the interaction that goes with it (#583); no run waits for a person (#918)
LEFT = (None, "none", "left")   # an issue's directory: not recorded yet · it had none · it is left for a person
AT_KEYS = ("head", "branch", "files", "stash")   # what next reads at the directory the run was started in
TOKEN_RE = re.compile(r"^[0-9a-f]{24}$")
DIGEST_RE = re.compile(r"^[0-9a-f]{64}$")
LOCK_WAIT = 30.0


def is_time(value):
    try:
        parse_iso(value)
        return True
    except (TypeError, ValueError):
        return False


def read(path):
    """("none", None) when nothing is at the path · ("ok", value) when a file there holds JSON · ("unreadable", None)
    otherwise. The file is opened without following a symbolic link (O_NOFOLLOW): a link at the path is unreadable,
    whatever it points at, and no check before the open can be outrun by a swap."""
    if looked_at(path) == "absent":   # "unknown" (the path cannot be looked at, #669) is not "none": the open below fails
        return "none", None
    nonblock = getattr(os, "O_NONBLOCK", None)
    if nonblock is None:   # a platform without it: what is not a regular file is not opened at all (a FIFO would wait)
        try:
            if not stat.S_ISREG(os.lstat(path).st_mode):
                return "unreadable", None
        except OSError:
            return "unreadable", None
    try:   # O_NONBLOCK: a FIFO at the path does not make the open wait for a writer
        fd = os.open(path, os.O_RDONLY | (nonblock or 0) | getattr(os, "O_NOFOLLOW", 0))
    except FileNotFoundError:
        return "none", None
    except (OSError, ValueError):   # ValueError: a NUL or a lone surrogate in the path
        return "unreadable", None
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):   # only a regular file is a state
            os.close(fd)
            return "unreadable", None
        with os.fdopen(fd, encoding="utf-8") as fh:
            return "ok", json.load(fh)
    except (OSError, ValueError):
        return "unreadable", None


def looked_at(path):
    """What is at the path, a symbolic link itself included: "there" · "absent" (nothing is there: the path, or a folder
    of it, does not exist) · "unknown" when it cannot be looked at (a folder of the path cannot be searched, or another
    error). os.path.lexists answers False for the last one too, and "this run has ended" was read from that (#669)."""
    try:
        os.lstat(path)
        return "there"
    except FileNotFoundError:
        return "absent"
    except (OSError, ValueError):   # a file where a folder of the path should be (ENOTDIR) is not "nothing was ever there"
        return "unknown"


def age(path, now):
    """Seconds since the file at the path, a symbolic link itself included, was last written; None when nothing is there."""
    try:
        return now - os.lstat(path).st_mtime
    except OSError:
        return None


def run_of(d):
    """(R, N) when the path `d`, as given, is R/.claude/worktrees/rest-<N> — the place of the directory of issue N of the
    run whose working tree is R; None otherwise."""
    d = os.path.abspath(d)
    name, worktrees = os.path.basename(d), os.path.dirname(d)
    if os.path.basename(worktrees) != "worktrees" or os.path.basename(os.path.dirname(worktrees)) != ".claude":
        return None
    if not name.startswith("rest-") or not name[5:].isdigit() or (len(name) > 6 and name[5] == "0"):
        return None
    return os.path.dirname(os.path.dirname(worktrees)), int(name[5:])


def printable(path):
    """True when the path can be printed as it is: every character printable or a space (no control character, no
    byte that is not UTF-8, which reads back as an unprintable surrogate)."""
    return isinstance(path, str) and all(ch.isprintable() or ch == " " for ch in path)


# ── the token of a run ─────────────────────────────────────────────────────

def digest(token):
    return hashlib.sha256(token.encode("ascii")).hexdigest()


def owns(st, token):
    """True when `token` is the token of the run whose state is `st`. The one comparison of a token, for both helpers."""
    if not isinstance(token, str) or not TOKEN_RE.match(token) or not isinstance(st, dict):
        return False
    stored = st.get("token_digest")
    return isinstance(stored, str) and hmac.compare_digest(stored, digest(token))


def held(st, root, token):
    """True when `st` is a state the helpers can use for the run whose working tree is `root`, and `token` is its token:
    the session that gives the token holds the run. How long ago the run last wrote does not matter here: a run that
    has written nothing for 24 hours is still there until a new start replaces it. The one judgment of both helpers."""
    return usable(st, root) and owns(st, token)


# ── the lock of a run ──────────────────────────────────────────────────────

class Held(Exception):
    """The lock of the run is held by another command beyond the wait."""


def lock(folder, wait=LOCK_WAIT):
    """An open descriptor that holds the exclusive lock of the run whose state folder is `folder`; the lock lasts until
    the descriptor is closed (or the process ends). The lock file is opened without following a symbolic link. Held
    when another command keeps it for longer than `wait` seconds; OSError when the file cannot be opened."""
    fd = os.open(os.path.join(folder, LOCK_NAME), os.O_RDWR | os.O_CREAT | getattr(os, "O_NOFOLLOW", 0), 0o600)
    until = time.monotonic() + wait
    while True:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return fd
        except BlockingIOError:
            if time.monotonic() >= until:
                os.close(fd)
                raise Held()
            time.sleep(0.1)


# ── the directory of an issue ──────────────────────────────────────────────

def mark_of(d):
    """The mark in the git directory of `d`, or None: the file is read through read() (no symbolic link, no FIFO, a
    regular file only), and the git directory itself must be a folder, not a link."""
    g = os.path.join(d, ".git")
    if os.path.islink(g) or not os.path.isdir(g):
        return None
    kind, v = read(os.path.join(g, MARK_NAME))
    return v.get("mark") if kind == "ok" and isinstance(v, dict) and isinstance(v.get("mark"), str) else None


def git_env():
    """The environment for git in a directory of an issue: none of the caller's variables that name
    another repository (GIT_PLACE_VARS), and none of the variables no child process of the helpers gets (CHILD_ENV_DROPPED: GIT_CONFIG, #667)."""
    return {k: v for k, v in os.environ.items()
            if k not in GIT_PLACE_VARS + CHILD_ENV_DROPPED}


def _out(cmd):
    try:
        proc = subprocess.run(cmd, capture_output=True, env=git_env())
    except OSError:
        return None
    out = proc.stdout.decode("utf-8", "surrogateescape")
    return (out[:-1] if out.endswith("\n") else out) if proc.returncode == 0 else None


# What git reports for origin, the one reading of both helpers: the fetch URLs and the push URLs, each as git prints
# them (one per line). rest-queue.py start reads it at the working tree a run starts in, next in the clone it made.
ORIGIN_ARGS = (["remote", "get-url", "--all", "origin"], ["remote", "get-url", "--push", "--all", "origin"])


def origins(d):
    """(fetch URLs, push URLs) of origin as git reports them in `d` (git -C d, as the pipeline of an issue asks), or
    None when git reports none."""
    got = [_out(["git", "-C", d] + args) for args in ORIGIN_ARGS]
    return None if None in got or not got[0] else (got[0], got[1])


def bound(flight, d):
    """'' when the directory `d` is bound to the issue of `flight`; otherwise what does not hold (closed list). Bound:
    its mark is the one stored with the issue; the fetch and push URLs git reports for its origin are those next read
    there when it made it; and git, asked in `d` as the pipeline of the issue asks it (no --git-dir, no --work-tree,
    none in the environment), finds `d` as the top of the working tree and `d/.git` as its git directory and its common
    git directory, so that a core.worktree or a commondir file that points elsewhere is not followed by the pipeline
    unnoticed."""
    mark, origin, push = flight.get("mark"), flight.get("origin"), flight.get("push")
    if not isinstance(mark, str) or not mark or not isinstance(origin, str) or not isinstance(push, str):
        return "the run state holds no mark for it"
    if mark_of(d) != mark:
        return "it does not hold the mark next wrote for the issue (another folder is at that place)"
    if origins(d) != (origin, push):
        return "the URLs git reports for its origin are not the ones it was made with"
    top = _out(["git", "-C", d, "rev-parse", "--show-toplevel"])
    gitdirs = _out(["git", "-C", d, "rev-parse", "--path-format=absolute", "--absolute-git-dir", "--git-common-dir"])
    own = os.path.realpath(os.path.join(d, ".git"))
    if top is None or os.path.realpath(top) != os.path.realpath(d) or gitdirs is None \
            or any(os.path.realpath(g) != own for g in gitdirs.split("\n")):   # a commondir file would lead elsewhere
        return "git, asked there, does not take it for the top of its working tree (core.worktree or the like)"
    return ""


def belongs(st, root):
    """True when every path the state names is a path of the run whose working tree is `root`: the directory of each
    issue N is X/.claude/worktrees/rest-<N>, so is what was at its place, and each temporary folder is a .rest-<N>-…
    folder in X/.claude/worktrees, where X is the folder `root` is (the same folder, however its path is spelt: on a file
    system that does not tell letter case apart, another case names it too). A state copied into another working tree
    names the paths of the first one, which is another folder, or none any more."""
    try:
        r = os.stat(root)
    except (OSError, ValueError):
        return False
    seen = {}

    def of_run(path, name_ok):
        wt = os.path.dirname(path)
        if not name_ok(os.path.basename(path)) or os.path.basename(wt) != "worktrees" or os.path.basename(os.path.dirname(wt)) != ".claude":
            return False
        x = os.path.dirname(os.path.dirname(wt))
        if x not in seen:
            try:
                s = os.stat(x)
                seen[x] = (s.st_dev, s.st_ino) == (r.st_dev, r.st_ino)
            except (OSError, ValueError):   # a NUL or a lone surrogate in the path
                seen[x] = False
        return seen[x]

    for a in st["attempts"]:
        own = lambda name: name == f"rest-{a['issue']}"
        tmp = lambda name: name.startswith(f".rest-{a['issue']}-")
        if any(a.get(k) is not None and not of_run(a[k], own) for k in ("dir", "place")):
            return False
        if any(not of_run(t, tmp) for t in a.get("tmps", [])):
            return False
    return True


class NoMove(Exception):
    """The system offers no move that refuses to replace what is at its destination."""


def rename_noreplace(src, dst, dir_fd):
    """Move the entry `src` to `dst`, both names in the folder that `dir_fd` holds open, and fail when anything is at
    `dst`, an empty folder included: macOS renameatx_np with RENAME_EXCL, Linux renameat2 with RENAME_NOREPLACE.
    OSError when the move fails; NoMove when the system has neither (there is no fallback: a plain rename replaces an
    empty folder, which would remove it)."""
    libc = ctypes.CDLL(None, use_errno=True)
    s, d, fd = os.fsencode(src), os.fsencode(dst), ctypes.c_int(dir_fd)
    if sys.platform == "darwin" and hasattr(libc, "renameatx_np"):
        rc = libc.renameatx_np(fd, s, fd, d, ctypes.c_uint(0x00000004))   # RENAME_EXCL
    elif sys.platform.startswith("linux") and hasattr(libc, "renameat2"):
        rc = libc.renameat2(fd, s, fd, d, ctypes.c_uint(1))   # RENAME_NOREPLACE
    else:
        raise NoMove("this system has no move that refuses to replace what is at its destination")
    if rc != 0:
        err = ctypes.get_errno()
        raise OSError(err, os.strerror(err))


def attempt_ok(a):
    """An attempt the helpers can use: every key they read is there and of its type."""
    strings = lambda v: isinstance(v, list) and all(isinstance(x, str) for x in v)
    number = lambda v: isinstance(v, int) and not isinstance(v, bool)
    path = lambda v: isinstance(v, str) and os.path.isabs(v) and printable(v)
    at = a.get("at")
    return (number(a["issue"]) and a["outcome"] in (None, "closed", "stopped") and isinstance(a["reason"], str)
            and (a.get("dir") is None or path(a["dir"])) and (a.get("place") is None or path(a["place"]))
            and isinstance(a.get("tmps", []), list) and all(path(t) for t in a.get("tmps", []))
            and isinstance(a.get("mark", ""), str) and isinstance(a.get("origin", ""), str) and isinstance(a.get("push", ""), str)
            and isinstance(a.get("made", False), bool) and a.get("left") in LEFT and strings(a.get("changed", []))
            # #940: the open pull request taken over for it, when that was opened, since when what is said counts (lib/openpr.py window)
            and (a.get("pr") is None or (number(a["pr"]) and isinstance(a["branch"], str) and is_time(a["opened"]) and is_time(a["since"])
                                         and (a["diagnosis"] is None or number(a["diagnosis"]))))
            and (a.get("ident") is None or (isinstance(a["ident"], list) and len(a["ident"]) == 2 and all(number(x) for x in a["ident"])))
            and (at is None or (isinstance(at, dict) and all(isinstance(at.get(k), str) for k in AT_KEYS))))


def prs_ok(prs):
    """What a run stores about the open pull requests it looks at before the issues (#940). None: a run that began before
    rest mode did that; it goes on with the issues. No new version of the state, so that such a run is still read."""
    return prs is None or (isinstance(prs["done"], bool) and isinstance(prs["left"], list) and all(
        isinstance(p["number"], int) and not isinstance(p["number"], bool) and isinstance(p["reason"], str)
        and isinstance(p.get("updated", ""), str) and isinstance(p.get("head", ""), str) and (p.get("waits") is None or type(p["waits"]) is int) for p in prs["left"]))


def owners_agreed(st):
    """True when a person agreed that GitHub asks the owners named in CODEOWNERS for a review in this run (#982): start
    stored when it was told so. False for a run that stores nothing of it, and for no run."""
    return bool(st) and st.get("codeowners_agreed") is not None


def usable(st, root):
    """True when this is a state of a rest run that the helpers of this version can read, for the run whose working
    tree is `root`: a state that names paths of another working tree is not (belongs)."""
    try:
        return bool(st["version"] == STATE_VERSION and isinstance(st["repo"], str) and st["path"] in PATHS
                    and isinstance(st["default"], str) and st["default"] and isinstance(st["review"], bool)
                    and isinstance(st["origin"], str) and st["origin"]
                    and isinstance(st["token_digest"], str) and DIGEST_RE.match(st["token_digest"])
                    and is_time(st["started_at"]) and is_time(st["updated_at"]) and isinstance(st["attempts"], list)
                    and all(attempt_ok(a) for a in st["attempts"]) and prs_ok(st.get("prs"))
                    and (st.get("codeowners_agreed") is None or is_time(st["codeowners_agreed"]))
                    and (st["stop"] is None or isinstance(st["stop"]["reason"], str))
                    and belongs(st, root))
    except (KeyError, TypeError, AttributeError):
        return False


# ── who may write at the directory of an issue: one decision for every writer (#478, fix round 14) ──────────────
#
# Before, each writer of the close stage judged "whose folder is this" in its own way (by the name of the place, by the
# recorded path, by the token), and every round of verify found a folder that one of them took for another's: another
# spelling, a folder below, a run idle for a day, a clone moved or replaced between two commands, another issue named
# inside a clone. Now the facts of a folder are read in one place (facts) and one pure function decides (decide), and
# every writer of the close stage, and here, use them (may_write, is_handout).

def same_folder(a, b):
    """True when the two paths name the same folder (device and inode), however each is spelt."""
    try:
        x, y = os.stat(a), os.stat(b)
    except (OSError, ValueError, TypeError):
        return False
    return (x.st_dev, x.st_ino) == (y.st_dev, y.st_ino)


def mark_file(d):
    """The mark file in the git directory of the repository at `d` ({"mark", "root", "issue"}), or None."""
    g = os.path.join(d, ".git")
    if os.path.islink(g) or not os.path.isdir(g):
        return None
    kind, v = read(os.path.join(g, MARK_NAME))
    return v if kind == "ok" and isinstance(v, dict) and isinstance(v.get("mark"), str) else None


def run_at(root):
    """The state of the run at `root` when it is there and usable, however long ago it last wrote; None otherwise: no
    file, a file that is not a usable state, or a state folder reached through a symbolic link. A run is there until
    its report ends it or a new start replaces it."""
    if not isinstance(root, str) or not root:
        return None
    p = root
    for part in (".claude", ".idd", "state"):
        p = os.path.join(p, part)
        if os.path.islink(p):
            return None
    kind, st = read(os.path.join(p, STATE_NAME))
    return st if kind == "ok" and usable(st, root) else None


def state_there(root):
    """True when something is at the place of the state of the run at `root` (a file, or a folder of the path reached
    through a symbolic link), usable or not, or when that place cannot be looked at (#669). A run whose state is there
    but cannot be used, or cannot be looked at, has an owner that cannot be read; only one whose state is known not to
    be there has ended (its report deleted it) or never was."""
    if not isinstance(root, str) or not root:
        return False
    p = root
    for part in (".claude", ".idd", "state"):
        p = os.path.join(p, part)
        if os.path.islink(p):
            return True
    return looked_at(os.path.join(p, STATE_NAME)) != "absent"


def open_push(folder, n):
    """The commit of a push that the close stage of issue `n` started at `folder` and whose outcome its result there leaves
    open (#583): a stop with push_attempted true. "" when there is none."""
    kind, r = read(os.path.join(folder, ".claude", ".idd", "state", f"idd-all-result-{n}.json"))
    if kind != "ok" or not isinstance(r, dict) or r.get("status") != "stopped" or r.get("push_attempted") is not True:
        return ""
    return r["push_to"] if isinstance(r.get("push_to"), str) and re.match(r"^[0-9a-f]{40}$", r["push_to"]) else "?"


def recorded_folder(attempt):
    """True when what is at the place of the directory of `attempt` is the folder next recorded there (its `ident`, the
    device and the inode): a copy put back in its place is another. The state is below the working tree R of the run and
    so is the place, R/.claude/worktrees/rest-<N> (belongs), so a device number that changed with the volume, as after a
    restart (#933), is another one for both; a folder of another volume mounted at the place is not the folder. When
    .claude/worktrees was a mount of its own from the start, nothing says that its number changed: it is refused."""
    d = attempt["dir"]
    return folderid.recorded(attempt["ident"], d, os.path.dirname(os.path.dirname(os.path.dirname(d))))


def is_handout(attempt, folder):
    """True when `folder` is the directory the run made for `attempt`: the same folder as the one it recorded, however
    either path is spelt, and bound to it (bound: the mark, the URLs of origin, the git directory). The one judgment of
    "this folder is that hand-out", for the close stage's writers and for here."""
    d = attempt.get("dir") if isinstance(attempt, dict) else None
    if not (isinstance(d, str) and bool(d) and os.path.realpath(d) == d and same_folder(d, folder)):
        return False
    if attempt.get("ident") is not None and not recorded_folder(attempt):   # another folder than the one next made
        return False
    return not bound(attempt, folder)


def facts(cwd):
    """What makes the folder `cwd` a rest run's, read from the file system. A closed list of two ways:
      mark   the repository that holds `cwd` (the nearest folder at or above it with a .git folder) has a rest mark that
             names the working tree R of its run: (R, that folder, the mark) — a clone the run made, wherever it is now
      place  `cwd` or a folder above it is the place R/.claude/worktrees/rest-<m> (compared as folders): (R, m, it)
    Each is None when it does not hold; both None for a folder that is no rest run's."""
    p = os.path.abspath(cwd)
    by_mark, by_place, repo_seen = None, None, False
    while True:
        g = os.path.join(p, ".git")
        if not repo_seen and os.path.isdir(g) and not os.path.islink(g):
            repo_seen = True   # only the nearest repository counts for the mark
            m = mark_file(p)
            if m and isinstance(m.get("root"), str) and m["root"]:
                by_mark = (m["root"], p, m["mark"])
        if by_place is None:
            hit = re.fullmatch(r"rest-([1-9][0-9]*)", os.path.basename(p), re.IGNORECASE)
            if hit:
                r = os.path.dirname(os.path.dirname(os.path.dirname(p)))
                k = int(hit.group(1))
                if r != p and same_folder(os.path.join(r, ".claude", "worktrees", f"rest-{k}"), p):
                    by_place = (r, k, p)
        if os.path.dirname(p) == p:
            return {"mark": by_mark, "place": by_place}
        p = os.path.dirname(p)


def root_of(cwd):
    """The working tree R of the rest run that the folder `cwd` belongs to by its facts (the mark first, then the
    place), when R has a state folder; None otherwise. The lock to take before may_write."""
    f = facts(cwd)
    for r in ((f["place"] or (None,))[0], (f["mark"] or (None,))[0]):   # the place first: the run that has the place now
        if isinstance(r, str) and os.path.isdir(os.path.join(r, ".claude", ".idd", "state")):
            return r
    return None


def decide(rest, record, token, run, attempt, held_it, here, issue, n):
    """'' when a command for issue `n` (None: not known yet) may write at a folder; otherwise why not. Pure: every input
    is a fact read before (may_write). The decision table of the spec (requirement "One decision says who may write in
    the directory of an issue"); the first row that holds decides:
      rest     the folder is a rest run's by its mark or its place      record   the record of the issue names a rest root
      token    a token was given                                         run      the run of the folder can be found
      attempt  the run made a directory that this folder is (by its mark, then by its place); issue: that one's issue
      held_it  the token is that run's                                   here     the folder is that hand-out (is_handout)"""
    if not rest:
        if token or record:
            return ("this folder is not a directory a rest run made (no rest mark names a run, and it is not the place of "
                    "the directory of an issue), but " + ("a token of a rest run was given" if token else
                    "the run of this issue names a rest run") + ": it was moved or its mark was removed")
        return ""
    if not run or attempt is None:
        if token:
            return ("a token of a rest run was given (--rest-token), but the rest run of this directory cannot be found any "
                    "more (it ended with its report, another run replaced it, or its state cannot be read): another "
                    "session has taken the rest run over (start --take-over) and ended it, or the token is of no run")
        return ""
    if not held_it:
        if not token:
            return (f"no token of the rest run was given (--rest-token), and this directory is one a rest run that has not "
                    f"ended made for #{issue}")
        return ("the token is not the one of the rest run of this directory: another session has taken the rest run over "
                "(start --take-over)")
    if not here:
        return (f"this is not the directory the rest run made for #{issue}, bound to it: it was moved, copied or replaced "
                "since (its mark, its place or its origin is not the one recorded)")
    if n is None or issue != n:
        return (f"this directory is the one the rest run made for #{issue}" + ("" if n is None else f", not for #{n}"))
    return ""


def may_write(cwd, n, token, record=False):
    """'' when a command for issue `n` (None: not known yet) that gives `token` (None or "none": no token) may write at
    the folder `cwd`; otherwise why not. The mark and the place are each a source of the facts (facts): each one that
    the folder has is decided by the table (decide), and the command goes on only when every one lets it, so that a
    mark and a place that disagree (a clone of one run put at the place of another) can never let a write through. The
    caller holds the lock of root_of(cwd) when there is one. `record`: the record of the issue at `cwd` names a rest
    root."""
    tok = token if isinstance(token, str) and token not in ("", "none") else None
    f = facts(cwd)
    if not (f["mark"] or f["place"]):
        return decide(False, record, tok is not None, False, None, False, False, None, n)
    top = _out(["git", "-C", cwd, "rev-parse", "--show-toplevel"])
    for source in ("mark", "place"):
        if not f[source]:
            continue
        root = f[source][0]
        own = f["mark"][1] if source == "mark" else f["place"][2]
        if top is None or not same_folder(top, own):   # a repository inside the directory of an issue is another (r17 #6)
            return (f"git, asked at this folder, finds the repository {top!r}, not {own!r}, the folder a rest run made it "
                    "from: a repository inside the directory of an issue is not that directory — give the top of the "
                    "directory as --cwd" if top else f"git finds no repository at this folder, which is in {own!r}, a "
                    "folder a rest run made")
        st = run_at(root)
        if st is None and state_there(root):   # its owner cannot be read: no write goes on unchecked (r17 #3)
            if looked_at(os.path.join(root, ".claude", ".idd", "state", STATE_NAME)) == "unknown":   # #669
                return (f"the state of the rest run at {root!r} cannot be looked at (a folder of its path cannot be "
                        "searched by this account, or cannot be read), so whether a rest run holds this directory cannot "
                        "be read: nothing is written — make .claude/.idd/state there readable again, then run this again")
            return (f"the state of the rest run at {root!r} is there but cannot be used (not a state this helper can "
                    "read, or reached through a symbolic link), so whose directory this is cannot be read: nothing is "
                    "written — when no rest run is going on there, delete .claude/.idd/state/idd-all-rest.json there")
        attempt, folder = None, None
        if st is not None:
            atts = [a for a in st["attempts"] if isinstance(a, dict)]
            if source == "mark":
                attempt = next((a for a in atts if a.get("mark") == f["mark"][2]), None)
                folder = f["mark"][1]
            else:
                attempt = next((a for a in atts if a.get("issue") == f["place"][1]
                                and isinstance(a.get("dir"), str) and same_folder(a["dir"], f["place"][2])), None)
                folder = f["place"][2]
        why = decide(True, record, tok is not None, st is not None, attempt,
                     st is not None and owns(st, tok), attempt is not None and is_handout(attempt, folder),
                     attempt.get("issue") if attempt else None, n)
        if why:
            return why
    return ""
