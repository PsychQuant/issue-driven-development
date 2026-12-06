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

from ghread import parse_iso

STATE_NAME = "idd-all-rest.json"
LOCK_NAME = "idd-all-rest.lock"
MARK_NAME = "idd-rest-mark"   # in the git directory of the directory of an issue: the value next chose for it
STATE_VERSION = 7   # 2: the path and the default branch · 3: the review flag · 5: each issue in a directory of its own · 6: one token per run · 7: the URL of origin, read at start
STATE_TTL = 24 * 3600   # the same life as the close stage's run state and the unattended marker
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
    if not os.path.lexists(path):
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
    except OSError:
        return "unreadable", None
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):   # only a regular file is a state
            os.close(fd)
            return "unreadable", None
        with os.fdopen(fd, encoding="utf-8") as fh:
            return "ok", json.load(fh)
    except (OSError, ValueError):
        return "unreadable", None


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
    """The environment for git in a directory of an issue: no GIT_DIR, GIT_WORK_TREE or GIT_COMMON_DIR of the caller."""
    return {k: v for k, v in os.environ.items() if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE")}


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
            and (at is None or (isinstance(at, dict) and all(isinstance(at.get(k), str) for k in AT_KEYS))))


def usable(st, root):
    """True when this is a state of a rest run that the helpers of this version can read, for the run whose working
    tree is `root`: a state that names paths of another working tree is not (belongs)."""
    try:
        return bool(st["version"] == STATE_VERSION and isinstance(st["repo"], str) and st["path"] == "PR"
                    and isinstance(st["default"], str) and st["default"] and isinstance(st["review"], bool)
                    and isinstance(st["origin"], str) and st["origin"]
                    and isinstance(st["token_digest"], str) and DIGEST_RE.match(st["token_digest"])
                    and is_time(st["started_at"]) and is_time(st["updated_at"]) and isinstance(st["attempts"], list)
                    and all(attempt_ok(a) for a in st["attempts"])
                    and (st["stop"] is None or isinstance(st["stop"]["reason"], str))
                    and belongs(st, root))
    except (KeyError, TypeError, AttributeError):
        return False
