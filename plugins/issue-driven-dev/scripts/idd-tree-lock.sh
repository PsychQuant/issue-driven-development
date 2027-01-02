#!/usr/bin/env bash
# idd-tree-lock.sh — lock the shared working tree so concurrent IDD sessions in
# SEPARATE terminals/instances isolate instead of colliding
# (PsychQuant/issue-driven-development#183).
#
# Scope (per #183 verify rescope): CROSS-TERMINAL. The lock records a PERSISTENT
# process pid — the harness shell `$PPID`, which is stable across a `claude`
# instance's Bash calls and dies when that instance exits. A separate instance
# has a different live pid; liveness (`kill -0`) answers "is the holder's
# session still alive?", never "is the holder done?" (idle != done). Same-INSTANCE
# concurrency (sub-agents sharing one `$PPID`) is the already-deferred Case A
# (worktree-isolation.md) — out of scope here.
#
# NB the default pid MUST be persistent. Recording `$$` (this helper's own
# subprocess, dead the instant it returns) made the lock a no-op — every later
# acquire saw a dead holder and stole the lock (verify B1). `$PPID` is the fix.
#
# Subcommands:
#   acquire   exit 0 acquired / 3 held-by-live-other / 4 lock infra unwritable
#             (caller fails open) / 2 usage.
#   release   release the lock IF held by --id; report outcome on stderr.
#             exit 0 released / already free / not ours, 4 removal failed.
#   holder    print holder info (exit 0 if held, 1 if free). A lock whose holder is gone is printed too.
#   mine      exit 0 when the lock belongs to the caller, as acquire and release judge it, 1 otherwise (free, or
#             another holder, live or gone). Changes nothing (#497).
#   reclaim-stale  drop the lock iff the recorded holder is not live. exit 0.
#
# Flags: --repo <root> (default git toplevel) --id <session>
#        (default $IDD_SESSION_ID or tree-$PPID) --pid <pid> (default $PPID).
#        --session-of <pid>  the skills' form of acquire, release and mine (#680); <pid>
#        is the caller's $PPID. It replaces --id and --pid.
#
# --session-of (#680): a block run through a shell of its own (`bash <<EOF`, a
# script file) sees that shell as $PPID, so `tree-$PPID` named the same session
# differently from one call to the next, and the session was told its own lock is
# held by another one. Closed list, first match wins:
#   id   IDD_SESSION_ID / session-$CLAUDE_CODE_SESSION_ID / tree-<pid>
#   pid  $CLAUDE_PID when it is a live process / <pid> when ps names it claude, node or bun / none
# A pid that may be a short-lived shell is not recorded: its death would free the lock of a session that lives on. A
# lock without a pid is judged by its age (IDD_TREE_LOCK_TTL), and every acquire of its session renews it.
# A caller with neither an id of its own nor such a pid cannot be told from another session at its next call, so it
# takes no lock: acquire exits 3 when another session holds it, and 4 (go on without it) otherwise.
# With --session-of a lock is also mine when it records my pid with the same
# start time, unless IDD_SESSION_ID names the sessions: one process keeps its
# lock over a change of session id (/clear) and over an update from `tree-<pid>`.
#
# Lock = a FILE (.claude/.idd/tree-lock) created with `set -C` (noclobber) so
# create-with-content is ATOMIC — no two-step mkdir/write window (verify B2).
# Stale reclaim moves the file aside atomically (one winner) before re-creating
# (verify B3). Holder identity / liveness via pid + heartbeat/mtime TTL backup.
#
# PID reuse (#540): a dead holder's pid can be handed to an unrelated process,
# and `kill -0` alone then reports the stale lock as live. The lock also records
# the holder's start time (`pid_start=`, `ps -o lstart=` read with LC_ALL=C and
# TZ=UTC0, whitespace collapsed). A live pid whose start time differs from the
# recorded one is a reused pid -> stale. When either side has no start time (an
# old-format lock, or `ps` fails or prints nothing) the pid alone decides, as
# before: unknown never counts as "different" (fail closed).
#
# Linux (#612): `lstart` there is the boot time plus the process's start ticks,
# and the boot time may move when the wall clock is stepped, so a live holder
# could look like a reused pid. Where /proc/<pid>/stat can be read, the lock
# records its field 22 instead (start time in ticks since boot), with the source
# and the boot the ticks count from (/proc/sys/kernel/random/boot_id) in the
# value: `start=proc:<boot id>:<ticks>`; elsewhere (macOS) `pid_start=` as above. A
# recorded value is compared only with one read now from the same source. The
# value has a line of its own and `pid_start=` stays empty beside it, because an
# earlier version of this helper compares `pid_start=` with ps, and would take a
# live holder's lock; an empty one it leaves to the pid.
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/runtime-ignore.sh"

SUB="${1:-}"; shift 2>/dev/null || true
REPO="" ; ID="${IDD_SESSION_ID:-tree-$PPID}" ; PID="$PPID"
TTL="${IDD_TREE_LOCK_TTL:-1800}"   # staleness window (s) when the pid is unverifiable
PROC="${IDD_TREE_LOCK_PROC:-/proc}"  # where /proc is; the tests put a stand-in here (#612)
SESSION_OF=""
usage() { echo "usage: idd-tree-lock.sh <acquire|release|holder|mine|reclaim-stale> [--repo <root>] [--id <id>] [--pid <pid>] | --session-of <pid>" >&2; exit 2; }

while [ $# -gt 0 ]; do
  case "$1" in
    --repo) REPO="${2:-}"; shift 2 || usage ;;
    --id)   ID="${2:-}";   shift 2 || usage ;;
    --pid)  PID="${2:-}";  shift 2 || usage ;;
    --session-of) SESSION_OF="${2:-}"; [ -n "$SESSION_OF" ] || usage; shift 2 || usage ;;
    *) usage ;;
  esac
done
[ -n "$SUB" ] || usage
if [ -n "$SESSION_OF" ]; then
  case "$SESSION_OF" in *[!0-9]*) echo "bad --session-of (must be a process id)" >&2; exit 2 ;; esac
  PID=""
  case "$(LC_ALL=C ps -o comm= -p "$SESSION_OF" 2>/dev/null | sed 's|.*/||; s| .*||')" in claude|node|bun) PID="$SESSION_OF" ;; esac
  case "${CLAUDE_PID:-}" in ''|*[!0-9]*) ;; *) [ "$CLAUDE_PID" -gt 0 ] && kill -0 "$CLAUDE_PID" 2>/dev/null && PID="$CLAUDE_PID" ;; esac
  UNNAMED=""
  [ -n "$PID" ] || [ -n "${IDD_SESSION_ID:-}" ] || case "${CLAUDE_CODE_SESSION_ID:-}" in ''|*[!A-Za-z0-9._-]*) UNNAMED=yes ;; esac
  ID="${IDD_SESSION_ID:-}"
  [ -n "$ID" ] || case "${CLAUDE_CODE_SESSION_ID:-}" in ''|*[!A-Za-z0-9._-]*) ID="tree-${PID:-$SESSION_OF}" ;; *) ID="session-$CLAUDE_CODE_SESSION_ID" ;; esac
fi

# Sanitize identity inputs. id is written into the lock file; pid is fed to
# `kill -0`. pid MUST be a positive integer — `kill -0 0` probes the caller's own
# process group (always alive → un-reclaimable wedge, verify S-1), and negatives
# signal a whole group.
case "$ID" in ''|*[!A-Za-z0-9._-]*) echo "bad --id (allowed: A-Za-z0-9._-)" >&2; exit 2 ;; esac
[ -n "$SESSION_OF" ] && [ -z "$PID" ] || case "$PID" in ''|*[!0-9]*) echo "bad --pid (must be a positive integer)" >&2; exit 2 ;; esac
[ -n "$SESSION_OF" ] && [ -z "$PID" ] || [ "$PID" -gt 0 ] 2>/dev/null || { echo "bad --pid (must be > 0)" >&2; exit 2; }

if [ -z "$REPO" ]; then
  REPO="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "not a git repo; pass --repo" >&2; exit 2; }
fi
LOCK_PARENT="$REPO/.claude/.idd"
LOCK="$LOCK_PARENT/tree-lock"

now_epoch()  { date +%s; }
now_iso()    { date -u +%Y-%m-%dT%H:%M:%SZ; }
# GNU-first: `stat -c %Y` is GNU "format" (mtime); on Linux it succeeds and the
# `||` short-circuits, so GNU's `-f`=--file-system multi-line output never leaks
# into the mtime. On BSD/macOS `-c` is illegal → clean usage error to stderr, no
# stdout (rc=1) → falls through to `-f %m` (BSD "format"). BSD-first breaks the
# reverse way on Linux and reclaims fresh locks (#245). Regression: test.sh f11.
file_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }
field()      { [ -f "$LOCK" ] && sed -n "s/^$1=//p" "$LOCK" | head -1; }
valid_pid()  { printf '%s' "$1" | grep -qE '^[0-9]+$' && [ "$1" -gt 0 ] 2>/dev/null; }
# Start time of a pid, normalized (one line, single spaces, no leading/trailing
# blanks); empty when ps fails or the pid is gone. Fixed locale and time zone so
# two sessions with different LANG/TZ read the same string for the same process.
pid_start()  { LC_ALL=C TZ=UTC0 ps -o lstart= -p "$1" 2>/dev/null | head -1 | awk '{$1=$1; print}'; }
norm_ws()    { printf '%s\n' "$1" | awk '{$1=$1; print}'; }
# Field 22 of /proc/<pid>/stat as `proc:<boot id>:<ticks>`; empty when either cannot be read. Counted after the LAST `)`: field 2 is
# the command name in parentheses and may hold spaces, parentheses and newlines. What follows it starts at field 3.
proc_start() {
  local stat boot; stat="$(cat "$PROC/$1/stat" 2>/dev/null)" || return 0
  boot="$(cat "$PROC/sys/kernel/random/boot_id" 2>/dev/null)" || return 0
  case "$boot" in ''|*[!0-9a-f-]*) return 0 ;; esac
  case "$stat" in *')'*) ;; *) return 0 ;; esac
  set -f; set -- ${stat##*)}; set +f
  case "${20:-}" in ''|*[!0-9]*) ;; *) printf 'proc:%s:%s\n' "$boot" "${20}" ;; esac
}
# The start time the lock records, with its source; empty when it records none.
lock_start() { local s; s="$(field start)"; [ -n "$s" ] || s="$(field pid_start)"; norm_ws "$s"; }
# The start time of pid $1 now, read from the source of the recorded value $2: never the other one.
start_now()  { case "$2" in proc:*) proc_start "$1" ;; *) pid_start "$1" ;; esac; }

# Did pid $1 start more than an hour after the lock was written (#612)? Only for a lock that records no start time; no when
# either time cannot be read. From `ps -o etime=` ([[dd-]hh:]mm:ss), which Linux and macOS both have. The hour: the wall
# clock may have been set forward since, and a live session's lock must not be taken.
started_after_lock() {
  local written up; written="$(field epoch)"
  case "$written" in ''|*[!0-9]*) return 1 ;; esac
  up="$(LC_ALL=C ps -o etime= -p "$1" 2>/dev/null | head -1 | awk '
    { gsub(/[ \t]/, "") } !/^([0-9]+-)?([0-9]+:)?[0-9]+:[0-9]+$/ { exit }
    { d = 0; if (split($0, p, "-") == 2) { d = p[1]; $0 = p[2] } n = split($0, t, ":"); s = 0
      for (i = 1; i <= n; i++) s = s * 60 + t[i]; printf "%d\n", d * 86400 + s }')"
  [ "${up:-0}" -gt 0 ] || return 1   # 0: a ps that cannot tell the age says so too
  [ $(( $(now_epoch) - up )) -gt $(( written + 3600 )) ]
}

# Is the recorded holder still LIVE? pid liveness is primary; an unverifiable pid
# (missing / non-numeric / 0, incl. the brief atomic-create window) falls back to
# a freshness TTL on the stored epoch, then on the file mtime — a FRESH lock with
# no usable pid is treated as held (someone mid-acquire), a STALE one as reclaimable.
# With a valid pid the decision is this closed table (#540; no other rows):
#   pid dead                                     -> stale
#   pid alive, no start time in the lock (old format), started over an hour after the lock was written -> stale (#612)
#   pid alive, no start time in the lock, any other case                                              -> live
#   pid alive, its source gives nothing now      -> live (fail closed)
#   pid alive, same start time                   -> live
#   pid alive, different start time              -> stale (pid reused)
holder_is_live() {
  local hpid hepoch age mtime hstart cur
  hpid="$(field pid)"
  if valid_pid "$hpid"; then
    kill -0 "$hpid" 2>/dev/null || return 1
    hstart="$(lock_start)"
    [ -n "$hstart" ] || { started_after_lock "$hpid" && return 1; return 0; }
    cur="$(start_now "$hpid" "$hstart")"
    [ -n "$cur" ] || return 0
    [ "$cur" = "$hstart" ] && return 0 || return 1
  fi
  hepoch="$(field epoch)"
  if printf '%s' "$hepoch" | grep -qE '^[0-9]+$'; then
    age=$(( $(now_epoch) - hepoch )); [ "$age" -lt "$TTL" ] && return 0 || return 1
  fi
  mtime="$(file_mtime "$LOCK")"
  if printf '%s' "$mtime" | grep -qE '^[0-9]+$'; then
    age=$(( $(now_epoch) - mtime )); [ "$age" -lt "$TTL" ] && return 0 || return 1
  fi
  return 1
}

# Is the lock mine? Same id; or, with --session-of and no IDD_SESSION_ID, the same process: the recorded pid is
# mine and both start times are known and equal (an unknown one never counts as equal).
lock_is_mine() {
  local hstart
  [ "$(field holder)" = "$ID" ] && return 0
  [ -n "$SESSION_OF" ] && [ -z "${IDD_SESSION_ID:-}" ] && [ "$(field pid)" = "$PID" ] || return 1
  [ -n "$PID" ] || return 1
  hstart="$(lock_start)"
  [ -n "$hstart" ] && [ "$hstart" = "$(start_now "$PID" "$hstart")" ]
}

ensure_parent() { mkdir -p "$LOCK_PARENT" 2>/dev/null; }

# Keep per-machine PID/heartbeat state out of Git without changing host policy.
ensure_ignored() {
  idd_ignore_runtime_paths "$REPO" || \
    echo "⚠ could not install local runtime excludes for $REPO; check untracked state before staging" >&2
}

# The lock content, one definition for both writers. start and pid_start are the
# start time of the RECORDED pid ($PID), not of this helper: one of them at most,
# from /proc or else from ps; both empty when neither can be read.
lock_info() {
  local pstart="" start; start="$(proc_start "$PID")"
  [ -n "$start" ] || pstart="$(pid_start "$PID")"
  printf 'holder=%s\npid=%s\nheartbeat=%s\nepoch=%s\npid_start=%s\nstart=%s\n' \
    "$ID" "$PID" "$(now_iso)" "$(now_epoch)" "$pstart" "$start"
}

# Atomic create-with-content. `set -C` makes `>` fail if the file exists, so the
# create and the content write are one indivisible step. The content is computed
# before the redirect so the file never exists half-written by a slow `ps`.
try_create() {
  local info; info="$(lock_info)"
  ( set -C; printf '%s\n' "$info" > "$LOCK" ) 2>/dev/null
}

# Overwrite the lock with my own current info — only safe when the lock is already
# MINE (re-entrant refresh). Not atomic; never called on another holder's lock.
write_info() {
  local info; info="$(lock_info)"
  printf '%s\n' "$info" > "$LOCK" 2>/dev/null
}

case "$SUB" in
  acquire)
    ensure_parent || { echo "lock dir unwritable: $LOCK_PARENT" >&2; exit 4; }
    ensure_ignored
    if [ -n "${UNNAMED:-}" ]; then
      [ -f "$LOCK" ] && holder_is_live && exit 3
      echo "this session cannot be named (no IDD_SESSION_ID, CLAUDE_CODE_SESSION_ID or Claude process): no tree lock is taken" >&2
      exit 4
    fi
    try_create && exit 0                       # first-come: acquired atomically
    # Re-entrant: the lock is already MINE (same id) — e.g. this instance reusing
    # the tree after an aborted issue that never released. Re-own + refresh; do NOT
    # treat my own live $PPID as a "live other" and spuriously self-escalate (#183 R2 F1).
    lock_is_mine && { write_info; exit 0; }
    holder_is_live && exit 3                    # held by a LIVE other session
    # Stale → reclaim inside an atomic `mkdir` mutex so concurrent reclaimers
    # SERIALIZE. A bare mv-aside has a lap window — a late reclaimer's mv can move
    # the winner's FRESH lock → double-acquire (#183 R2-1). Only one reclaimer
    # enters; it re-checks liveness (a prior reclaimer may have re-created a live
    # lock) before replacing.
    if mkdir "$LOCK.reclaim" 2>/dev/null; then
      if holder_is_live; then RC=3; else rm -f "$LOCK" 2>/dev/null; try_create && RC=0 || RC=1; fi
      rmdir "$LOCK.reclaim" 2>/dev/null
      [ "$RC" = 0 ] && exit 0
      exit 3
    fi
    # Another reclaimer holds the mutex (normal) — or it was orphaned by a killed
    # reclaimer. Clear a clearly-stale mutex (>10s) once; either way back off and
    # re-probe (conservatively held — a later acquire retries the reclaim).
    MX_MTIME="$(file_mtime "$LOCK.reclaim" 2>/dev/null)"
    if printf '%s' "$MX_MTIME" | grep -qE '^[0-9]+$' && [ $(( $(now_epoch) - MX_MTIME )) -gt 10 ]; then
      rmdir "$LOCK.reclaim" 2>/dev/null
    fi
    holder_is_live && exit 3 || exit 3
    ;;
  release)
    [ -f "$LOCK" ] || { echo "tree lock already free: $LOCK" >&2; exit 0; }
    OWNER="$(field holder)"
    if ! lock_is_mine; then
      echo "tree lock unchanged: held by $OWNER, not $ID; release with the same --id used for acquire (--pid does not select the holder)" >&2
      exit 0
    fi
    if ! rm -f "$LOCK" || [ -e "$LOCK" ]; then
      echo "could not release tree lock: $LOCK" >&2
      exit 4
    fi
    echo "tree lock released: $ID" >&2
    exit 0
    ;;
  holder)
    [ -f "$LOCK" ] || exit 1
    cat "$LOCK" 2>/dev/null
    exit 0
    ;;
  mine)
    [ -f "$LOCK" ] && lock_is_mine && exit 0
    exit 1
    ;;
  reclaim-stale)
    [ -f "$LOCK" ] || exit 0
    holder_is_live || rm -f "$LOCK" 2>/dev/null
    exit 0
    ;;
  *) usage ;;
esac
