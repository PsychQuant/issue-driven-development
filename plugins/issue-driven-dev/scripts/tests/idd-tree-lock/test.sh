#!/usr/bin/env bash
# test.sh — fixtures for idd-tree-lock.sh (PsychQuant/issue-driven-development#183)
#
# Cross-terminal scope (#183 verify rescope): the lock records a PERSISTENT
# process pid (the harness shell, `$PPID`) — NOT the ephemeral helper `$$`. A
# separate `claude` instance has a different live pid; when its instance exits,
# that pid dies and the lock is reclaimed. The lock answers "is the holder's
# session process still LIVE?" (kill -0), never "is the holder done?".
#
# These fixtures deliberately use REAL background processes as holders (whose
# life the test controls), so an alive/dead holder is a genuine separate
# process — not the always-alive test runner `$$`, which was the false-assurance
# that hid the original no-op (verify B1/M3).
#
#   acquire → 0 acquired / 3 held-by-live-other / 4 lock infra unwritable / 2 usage
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$HERE/../../idd-tree-lock.sh"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

mk_repo() { local d; d="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$d"; printf '%s\n' "$d"; }
acq()  { bash "$HELPER" acquire --repo "$1" --id "$2" --pid "$3"; }   # repo id pid
rel()  { bash "$HELPER" release --repo "$1" --id "$2"; }
lockpid()        { sed -n 's/^pid=//p'    "$1/.claude/.idd/tree-lock" | head -1; }
lockpid_holder() { sed -n 's/^holder=//p' "$1/.claude/.idd/tree-lock" | head -1; }

echo "idd-tree-lock (cross-terminal, $PPID-keyed)"

# ── Fixture 1 (Example): acquire / held / release / re-acquire over a LIVE holder ──
# spec-example: concurrent-session-tree-lock / acquire / held / release lifecycle
R="$(mk_repo)" || exit 1; sleep 60 & HOLD=$!     # a real, controllable "session" process
acq "$R" A "$HOLD" >/dev/null 2>&1; assert_exit "f1a A acquires (live holder pid)"     0 $?
acq "$R" B "$HOLD" >/dev/null 2>&1; assert_exit "f1b B sees live holder -> held"        3 $?
rel "$R" A         >/dev/null 2>&1; assert_exit "f1c A releases"                        0 $?
acq "$R" B "$HOLD" >/dev/null 2>&1; assert_exit "f1d B re-acquires after release"       0 $?
kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null; rm -rf "$R"

# ── Fixture 2: holder process EXITS (instance closed) -> reclaim ──
R="$(mk_repo)" || exit 1; sleep 60 & HOLD=$!
acq "$R" A "$HOLD" >/dev/null 2>&1; assert_exit "f2a A acquires (live holder)"          0 $?
kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null    # holder's instance exits → pid dead
acq "$R" B "$$"    >/dev/null 2>&1; assert_exit "f2b dead holder -> reclaimed"          0 $?
rm -rf "$R"

# ── Fixture 3: live holder -> NOT reclaimed (the real isolation guarantee) ──
R="$(mk_repo)" || exit 1; sleep 60 & HOLD=$!
acq "$R" A "$HOLD" >/dev/null 2>&1; assert_exit "f3a A acquires (live)"                 0 $?
acq "$R" B "$$"    >/dev/null 2>&1; assert_exit "f3b live holder -> held, not stolen"   3 $?
kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null; rm -rf "$R"

# ── Fixture 4 (B1 REGRESSION): default acquire records a PERSISTENT pid, not the
#    ephemeral helper $$. This is the fixture that would have caught the no-op:
#    after the acquire subprocess exits, the recorded pid MUST still be alive. ──
R="$(mk_repo)" || exit 1
bash "$HELPER" acquire --repo "$R" --id A >/dev/null 2>&1   # NO --pid → default $PPID (this test shell)
REC="$(lockpid "$R")"
require "f4a default-pid acquire recorded a numeric pid"  bash -c "printf '%s' '$REC' | grep -qE '^[0-9]+$'"
require "f4b recorded pid is still ALIVE after helper exited (not ephemeral \$\$)"  kill -0 "$REC"
# The helper defaults pid to its OWN $PPID = the invoking shell = this test script ($$).
# In production that invoker is the persistent harness shell (stable across Bash calls).
assert_eq "f4c recorded pid == invoking persistent shell (helper's \$PPID)" "$$" "$REC"
rm -rf "$R"

# ── Fixture 5: unwritable lock location -> exit 4 (caller fails open) ──
R="$(mk_repo)" || exit 1; touch "$R/.claude" # cannot be a directory, even as root
bash "$HELPER" acquire --repo "$R" --id A --pid "$$" >/dev/null 2>&1; rc=$?
rm -rf "$R"
assert_exit "f5 unwritable lock dir -> exit 4 (fail-open signal)" 4 "$rc"

# ── Fixture 6: release is holder-scoped — B cannot release A's live lock ──
R="$(mk_repo)" || exit 1; sleep 60 & HOLD=$!
acq "$R" A "$HOLD" >/dev/null 2>&1
rel "$R" B         >/dev/null 2>&1               # B is not the holder → must not remove A's lock
acq "$R" C "$$"    >/dev/null 2>&1; assert_exit "f6 non-holder release leaves lock held" 3 $?
kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null; rm -rf "$R"

# ── Fixture 7 (S-1): a planted pid=0 must NOT wedge the lock (kill -0 0 is special) ──
R="$(mk_repo)" || exit 1; mkdir -p "$R/.claude/.idd"
printf 'holder=X\npid=0\nheartbeat=z\nepoch=100\n' > "$R/.claude/.idd/tree-lock"   # old/stale epoch
acq "$R" A "$$"    >/dev/null 2>&1; assert_exit "f7 planted pid=0 + stale -> reclaimable" 0 $?
rm -rf "$R"

# ── Fixture 8 (B2): a half-written / unreadable-pid lock that is FRESH is treated
#    as held (mid-acquire), not stolen — closes the create/write window. ──
R="$(mk_repo)" || exit 1; mkdir -p "$R/.claude/.idd"
: > "$R/.claude/.idd/tree-lock"                   # empty (fresh mtime) = mid-acquire window
acq "$R" A "$$"    >/dev/null 2>&1; assert_exit "f8 fresh unreadable lock -> held (not stolen)" 3 $?
rm -rf "$R"

# ── Fixture 9 (R2 F1): same-id re-acquire (aborted issue, sequential same instance)
#    must RE-OWN the lock, not see its own live pid as a "live other" and escalate. ──
R="$(mk_repo)" || exit 1; sleep 60 & HOLD=$!
acq "$R" same "$HOLD" >/dev/null 2>&1; assert_exit "f9a acquires (id=same)"                        0 $?
acq "$R" same "$HOLD" >/dev/null 2>&1; assert_exit "f9b re-acquire same id (no release) -> re-own" 0 $?
kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null; rm -rf "$R"

# ── Fixture 10 (R2-1): reclaiming a stale lock leaves exactly ONE valid lock and no
#    orphan reclaim-mutex dir (the mkdir-mutex critical section cleans up). ──
R="$(mk_repo)" || exit 1; mkdir -p "$R/.claude/.idd"
printf 'holder=ghost\npid=999999\nheartbeat=z\nepoch=100\n' > "$R/.claude/.idd/tree-lock"   # dead + stale
acq "$R" new "$$" >/dev/null 2>&1; assert_exit "f10a stale lock reclaimed"                  0 $?
assert_eq "f10b exactly one holder after reclaim" "new" "$(lockpid_holder "$R")"
require   "f10c no orphan reclaim mutex left"  bash -c "[ ! -d '$R/.claude/.idd/tree-lock.reclaim' ]"
rm -rf "$R"

# ── Fixture 11 (#245 REGRESSION): file_mtime() must resolve mtime under GNU stat
#    semantics. `stat -f %m` is BSD "format"; on GNU/Linux `-f` = --file-system, so
#    a BSD-first chain leaks a multi-line filesystem block into holder_is_live()'s
#    freshness arithmetic — a FRESH empty lock is then wrongly reclaimed (f8 passes
#    on macOS, fails on the Linux CI runner). We shim a GNU-semantics `stat` onto
#    PATH so the Linux-only failure reproduces on ANY host: RED while file_mtime
#    tries `-f` first, GREEN once it tries `-c %Y` first. ──
R="$(mk_repo)" || exit 1; mkdir -p "$R/.claude/.idd"
: > "$R/.claude/.idd/tree-lock"                   # empty + fresh = mid-acquire window (as f8)
SHIMDIR="$(git_fixture_mktemp)" || exit 1
cat > "$SHIMDIR/stat" <<'SHIM'
#!/bin/sh
# GNU-coreutils `stat` semantics, for the #245 regression only:
#   -f  → --file-system (NOT BSD's "format"); handed a bogus %m operand it prints a
#         multi-line fs block for the real file and exits nonzero.
#   -c  → format string ($2=%Y = mtime); prints a bare epoch integer, exit 0.
case "$1" in
  -f) printf 'File: "%s"\nID: 0 Namelen: 255 Type: apfs\nBlock size: 4096\n' "${3:-$2}"; exit 1 ;;
  -c) date +%s; exit 0 ;;
  *)  exit 1 ;;
esac
SHIM
chmod +x "$SHIMDIR/stat"
( export PATH="$SHIMDIR:$PATH"; bash "$HELPER" acquire --repo "$R" --id A --pid "$$" ) >/dev/null 2>&1
assert_exit "f11 GNU-stat shim: fresh empty lock still held (BSD-first file_mtime regression #245)" 3 $?
rm -rf "$R" "$SHIMDIR"

# ── Fixture 12 (#346/#396): per-clone excludes, no tracked-file writes ──
R="$(mk_repo)" || exit 1
printf '.claude/.idd/*\n!.claude/.idd/local.json\n' > "$R/.gitignore"
cp "$R/.gitignore" "$R/original-ignore"
printf '# custom rule\n*.local-only\n' > "$R/.git/info/exclude"
acq "$R" A "$$" >/dev/null 2>&1
require "f12a acquire preserves host ignore policy byte-for-byte" cmp -s "$R/.gitignore" "$R/original-ignore"
require "f12b lock is ignored" git -C "$R" check-ignore -q .claude/.idd/tree-lock
refute "f12c local config exception survives" git -C "$R" check-ignore -q .claude/.idd/local.json
require "f12d existing local excludes survive" git -C "$R" check-ignore -q example.local-only
acq "$R" A "$$" >/dev/null 2>&1
assert_eq "f12e shared exclude block is idempotent" 1 "$(grep -cxF '.claude/.idd/tree-lock' "$R/.git/info/exclude")"
# spec-example: concurrent-session-tree-lock / what release reports
# --pid does not select a release identity. The explicit acquire id must match.
bash "$HELPER" release --repo "$R" --pid "$$" --id B > "$R/out" 2> "$R/err"
require "f12f mismatched release reports preserved owner" grep -q 'held by A, not B' "$R/err"
require "f12g mismatched release leaves lock present" test -f "$R/.claude/.idd/tree-lock"
rel "$R" A > "$R/out" 2> "$R/err"
assert_exit "f12h matched release succeeds" 0 $?
require "f12i matched release reports outcome" grep -q 'released' "$R/err"
refute "f12j matched release removes lock" test -e "$R/.claude/.idd/tree-lock"
rel "$R" A > "$R/out" 2> "$R/err"
require "f12k no-op release reports already free" grep -q 'already free' "$R/err"
rm -rf "$R"

# ── Fixture 13: an rm failure must not be reported as successful release ──
R="$(mk_repo)" || exit 1; acq "$R" A "$$" >/dev/null 2>&1
SHIMDIR="$(git_fixture_mktemp)" || exit 1
printf '#!/bin/sh\nexit 1\n' > "$SHIMDIR/rm"; chmod +x "$SHIMDIR/rm"
PATH="$SHIMDIR:$PATH" bash "$HELPER" release --repo "$R" --id A > "$R/out" 2> "$R/err"
assert_exit "f13a failed removal returns infrastructure error" 4 $?
require "f13b failed removal is reported" grep -q 'could not release' "$R/err"
require "f13c failed removal leaves lock available for inspection" test -f "$R/.claude/.idd/tree-lock"
rm -rf "$R" "$SHIMDIR"

# ── Fixture 14: the actual close snippet must preserve release diagnostics ──
R="$(mk_repo)" || exit 1; acq "$R" A "$$" >/dev/null 2>&1
CLOSE_SNIPPET="$(python3 - "$HERE/../../../skills/idd-close/SKILL.md" <<'PY'
import pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text().split('### Step 6.8: Tree-lock Release', 1)[1]
print(re.search(r'```bash\n(.*?)\n```', text, re.S).group(1))
PY
)"
require "f14a close release snippet is present" test -n "$CLOSE_SNIPPET"
CLAUDE_PLUGIN_ROOT="$HERE/../../.." CWD="$R" IDD_SESSION_ID=B bash -e -c "$CLOSE_SNIPPET" > "$R/out" 2> "$R/err"
assert_exit "f14b different holder remains best-effort" 0 $?
require "f14c close displays the different holder" grep -q 'held by A, not B' "$R/err"
SHIMDIR="$(git_fixture_mktemp)" || exit 1
printf '#!/bin/sh\nexit 1\n' > "$SHIMDIR/rm"; chmod +x "$SHIMDIR/rm"
PATH="$SHIMDIR:$PATH" CLAUDE_PLUGIN_ROOT="$HERE/../../.." CWD="$R" IDD_SESSION_ID=A bash -e -c "$CLOSE_SNIPPET" > "$R/out" 2> "$R/err"
assert_exit "f14d failed release does not abort an already completed close" 0 $?
require "f14e close displays removal failure" grep -q 'release failed (exit 4)' "$R/err"
rm -rf "$R" "$SHIMDIR"

# ── Fixtures 15-21 (#540): a live pid alone does not prove the holder is alive —
#    the OS may have given the dead holder's pid to an unrelated process. The lock
#    also records the holder's start time (`pid_start=`, from `ps -o lstart=`), and
#    acquire compares it. The decision table (closed list, 5 rows):
#      pid dead                                     -> stale
#      pid alive, lock records no start time        -> live (old format)
#      pid alive, no start time, started over an hour after the lock was written -> stale (#612)
#      pid alive, its source gives nothing now      -> live (fail closed)
#      pid alive, same start time                   -> live
#      pid alive, different start time              -> stale (pid reused)
#    A `ps` shim on PATH drives each row; the holder pid is a real sleep process. ──
NOPROC=/nonexistent-idd-proc   # these fixtures are about ps: no /proc for the helper, also on Linux (#612)
lockstart() { sed -n 's/^pid_start=//p' "$1/.claude/.idd/tree-lock" | head -1; }
mk_ps_shim() {   # dir output|FAIL — a ps that prints a fixed start time, or fails
  if [ "$2" = FAIL ]; then printf '#!/bin/sh\nexit 1\n' > "$1/ps"
  else printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "$2" > "$1/ps"; fi
  chmod +x "$1/ps"
}
plant() {   # repo pid start-line — an existing lock held by "ghost"
  mkdir -p "$1/.claude/.idd"
  printf 'holder=ghost\npid=%s\nheartbeat=z\nepoch=%s\n%s' "$2" "$(date +%s)" "$3" > "$1/.claude/.idd/tree-lock"
}
shim_run() { ( PATH="$1:$PATH"; IDD_TREE_LOCK_PROC="${PROCDIR:-$NOPROC}"; export PATH IDD_TREE_LOCK_PROC; shift; bash "$HELPER" "$@" ) >/dev/null 2>&1; }
shim_acq() { shim_run "$1" acquire --repo "$2" --id "$3" --pid "$4"; }
NL='
'

# spec-example: concurrent-session-tree-lock / acquire against a running recorded PID
R="$(mk_repo)" || exit 1; SHIMDIR="$(git_fixture_mktemp)" || exit 1; sleep 60 & HOLD=$!
mk_ps_shim "$SHIMDIR" 'Mon Jan  5 09:00:00 2026'
plant "$R" "$HOLD" "pid_start=Sun Jan 4 08:00:00 2026$NL"
shim_acq "$SHIMDIR" "$R" new "$$"; assert_exit "f15a live pid, different start time -> reclaimed" 0 $?
assert_eq "f15b the reclaiming session now holds the lock" "new" "$(lockpid_holder "$R")"
plant "$R" "$HOLD" "pid_start=Mon Jan 5 09:00:00 2026$NL"
shim_acq "$SHIMDIR" "$R" new "$$"; assert_exit "f16 live pid, same start time -> held" 3 $?
plant "$R" "$HOLD" "pid_start=  Mon  Jan 5   09:00:00 2026 $NL"
shim_acq "$SHIMDIR" "$R" new "$$"; assert_exit "f17 same start time, different spacing -> held" 3 $?
plant "$R" "$HOLD" ""
shim_acq "$SHIMDIR" "$R" new "$$"; assert_exit "f18a old-format lock (no pid_start), live pid -> held" 3 $?
plant "$R" "$HOLD" "pid_start=$NL"
shim_acq "$SHIMDIR" "$R" new "$$"; assert_exit "f18b empty pid_start, live pid -> held" 3 $?
# spec-example: concurrent-session-tree-lock / a lock without a start time and a running PID
NOW="$(date +%s)"
aged() {   # name, what `ps -o etime=` prints, seconds since the lock was written ("" = no epoch), exit
  mk_ps_shim "$SHIMDIR" "$2"
  { printf 'holder=ghost\npid=%s\nheartbeat=z\n' "$HOLD"; [ -z "$3" ] || printf 'epoch=%s\n' "$((NOW - $3))"; } > "$R/.claude/.idd/tree-lock"
  shim_acq "$SHIMDIR" "$R" new "$$"; assert_exit "$1" "$4" $?
}
aged "f18c no start time, the process is 5 minutes old, the lock two weeks -> reclaimed" "      05:00" 1209600 0
aged "f18d … 3 days old -> reclaimed" "3-00:00:00" 1209600 0
aged "f18e … older than the lock -> held" "20-01:02:03" 1209600 3
aged "f18f … younger than the lock by less than an hour -> held" "05:00" 3000 3
aged "f18g … its age cannot be read -> held" "-" 1209600 3
aged "f18j … its age reads as 0, as where ps cannot tell -> held" "00:00" 1209600 3
aged "f18h … the lock has no epoch -> held" "05:00" "" 3
printf 'holder=ghost\npid=%s\nheartbeat=z\nepoch=%s\n' "$HOLD" "$((NOW - 1209600))" > "$R/.claude/.idd/tree-lock"
IDD_TREE_LOCK_PROC="$NOPROC" bash "$HELPER" reclaim-stale --repo "$R"
refute "f18i the real ps: reclaim-stale drops such a lock" test -e "$R/.claude/.idd/tree-lock"
mk_ps_shim "$SHIMDIR" FAIL
plant "$R" "$HOLD" "pid_start=Sun Jan 4 08:00:00 2026$NL"
shim_acq "$SHIMDIR" "$R" new "$$"; assert_exit "f19a ps fails -> held (fail closed)" 3 $?
mk_ps_shim "$SHIMDIR" ''
shim_acq "$SHIMDIR" "$R" new "$$"; assert_exit "f19b ps prints nothing -> held (fail closed)" 3 $?
# reclaim-stale follows the same table.
mk_ps_shim "$SHIMDIR" 'Mon Jan  5 09:00:00 2026'
shim_run "$SHIMDIR" reclaim-stale --repo "$R"
refute "f20a reclaim-stale drops a lock whose pid was reused" test -e "$R/.claude/.idd/tree-lock"
plant "$R" "$HOLD" "pid_start=Mon Jan 5 09:00:00 2026$NL"
shim_run "$SHIMDIR" reclaim-stale --repo "$R"
require "f20b reclaim-stale keeps a lock whose start time matches" test -e "$R/.claude/.idd/tree-lock"
rm -f "$R/.claude/.idd/tree-lock"
# acquire records the normalized start time of the recorded pid; ps failing -> empty field.
# spec-example: concurrent-session-tree-lock / what pid_start holds
mk_ps_shim "$SHIMDIR" '  Mon Jan  5 09:00:00 2026  '
shim_acq "$SHIMDIR" "$R" A "$HOLD"
assert_eq "f21a acquire records the normalized start time" "Mon Jan 5 09:00:00 2026" "$(lockstart "$R")"
shim_acq "$SHIMDIR" "$R" A "$HOLD"
assert_eq "f21b re-entrant refresh keeps the pid_start field" "Mon Jan 5 09:00:00 2026" "$(lockstart "$R")"
rm -f "$R/.claude/.idd/tree-lock"
mk_ps_shim "$SHIMDIR" FAIL
shim_acq "$SHIMDIR" "$R" A "$HOLD"; assert_exit "f21c acquire still succeeds when ps fails" 0 $?
require "f21d ps failing still writes a pid_start line" grep -q '^pid_start=' "$R/.claude/.idd/tree-lock"
assert_eq "f21e ps failing records an empty pid_start" "" "$(lockstart "$R")"
kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null; rm -rf "$R" "$SHIMDIR"

# ── Fixture 22 (#540): round trip with the real ps — the recorded start time
#    matches on re-read (held), and a rewritten one is treated as a reused pid. ──
R="$(mk_repo)" || exit 1; sleep 60 & HOLD=$!; export IDD_TREE_LOCK_PROC="$NOPROC"
acq "$R" A "$HOLD" >/dev/null 2>&1
require "f22a real ps: acquire recorded a start time" test -n "$(lockstart "$R")"
acq "$R" B "$$" >/dev/null 2>&1; assert_exit "f22b real ps: same live holder -> held" 3 $?
sed 's/^pid_start=.*/pid_start=Thu Jan 1 00:00:00 1970/' "$R/.claude/.idd/tree-lock" > "$R/lock.new"
mv "$R/lock.new" "$R/.claude/.idd/tree-lock"
acq "$R" B "$$" >/dev/null 2>&1; assert_exit "f22c real ps: start time differs -> reclaimed" 0 $?
unset IDD_TREE_LOCK_PROC
kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null; rm -rf "$R"

# ── Fixture 24 (#612): on Linux the start time is field 22 of /proc/<pid>/stat, which a step of the wall clock does
#    not move. A stand-in /proc drives it on any host. A value is compared with the same source only. ──
startline() { sed -n 's/^start=//p' "$1/.claude/.idd/tree-lock" | head -1; }
boot() { mkdir -p "$PROCDIR/sys/kernel/random"; printf '%s\n' "$1" > "$PROCDIR/sys/kernel/random/boot_id"; }
BOOT=0f1e2d3c-0000-4000-8000-00000000000a
mk_stat() {   # pid name start-ticks — $PROCDIR/<pid>/stat: field 21 is 21, field 23 is 23
  mkdir -p "$PROCDIR/$1"
  printf '%s (%s) S 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 %s 23 24 25\n' "$1" "$2" "$3" > "$PROCDIR/$1/stat"
}
R="$(mk_repo)" || exit 1; SHIMDIR="$(git_fixture_mktemp)" || exit 1; PROCDIR="$(git_fixture_mktemp)" || exit 1; sleep 60 & HOLD=$!
# spectra-scenario: concurrent-session-tree-lock / the lock records the holder's start time / what the lock records where /proc can be read
mk_ps_shim "$SHIMDIR" 'Mon Jan  5 09:00:00 2026'; boot "$BOOT"
for name in 'claude' 'my tool (v2) S 1' 'a) b' "two
lines) *"; do
  rm -f "$R/.claude/.idd/tree-lock"; mk_stat "$HOLD" "$name" 4711
  shim_acq "$SHIMDIR" "$R" A "$HOLD"; assert_eq "f24a field 22 after the last parenthesis ($name)" "proc:$BOOT:4711" "$(startline "$R")"
done
assert_eq "f24b pid_start stays empty beside it, so an earlier version goes by the pid" "" "$(lockstart "$R")"
shim_acq "$SHIMDIR" "$R" A "$HOLD"; assert_eq "f24c the re-entrant refresh writes the same" "proc:$BOOT:4711|" "$(startline "$R")|$(lockstart "$R")"
for bad in '4 (x) S 1 2' 'no parenthesis' ''; do
  rm -f "$R/.claude/.idd/tree-lock"; printf '%s\n' "$bad" > "$PROCDIR/$HOLD/stat"; shim_acq "$SHIMDIR" "$R" A "$HOLD"
  assert_eq "f24d a stat that cannot be read ('$bad'): ps instead" "|Mon Jan 5 09:00:00 2026" "$(startline "$R")|$(lockstart "$R")"
done
mk_stat "$HOLD" claude 4711
for bad in '' 'not a boot id' missing; do
  rm -f "$R/.claude/.idd/tree-lock"; boot "$bad"; [ "$bad" = missing ] && rm "$PROCDIR/sys/kernel/random/boot_id"; shim_acq "$SHIMDIR" "$R" A "$HOLD"
  assert_eq "f24n the ticks of a boot that has no name ('$bad') are no start time: ps instead" "|Mon Jan 5 09:00:00 2026" "$(startline "$R")|$(lockstart "$R")"
done
# spectra-scenario: concurrent-session-tree-lock / a reused PID does not keep a stale lock / acquire where the two sources differ
boot "$BOOT"
row() { plant "$R" "$HOLD" "$2"; shim_acq "$SHIMDIR" "$R" new "$$"; assert_exit "$1" "$3" $?; }
row "f24e the same ticks -> held, whatever ps prints" "pid_start=${NL}start=proc:$BOOT:4711$NL" 3
row "f24o the same ticks of another boot -> reclaimed" "pid_start=${NL}start=proc:${BOOT%a}b:4711$NL" 0
boot ''; row "f24p the boot cannot be read now: unknown -> held" "pid_start=${NL}start=proc:${BOOT%a}b:4711$NL" 3; boot "$BOOT"
row "f24f other ticks -> reclaimed" "pid_start=${NL}start=proc:$BOOT:4710$NL" 0
row "f24g a lock with a ps value goes by ps: the same -> held" "pid_start=Mon Jan 5 09:00:00 2026$NL" 3
row "f24h … another -> reclaimed" "pid_start=Sun Jan 4 08:00:00 2026$NL" 0
rm -rf "$PROCDIR/$HOLD"
row "f24i a /proc value and no /proc now: unknown, not compared with ps -> held" "pid_start=${NL}start=proc:$BOOT:4710$NL" 3
mk_stat "$HOLD" claude 4711; mk_ps_shim "$SHIMDIR" FAIL
row "f24j a ps value and no ps now: unknown, not compared with /proc -> held" "pid_start=Sun Jan 4 08:00:00 2026$NL" 3
plant "$R" "$HOLD" "pid_start=${NL}start=proc:$BOOT:4710$NL"; shim_run "$SHIMDIR" reclaim-stale --repo "$R"
refute "f24k reclaim-stale follows the same table" test -e "$R/.claude/.idd/tree-lock"
unset PROCDIR; rm -rf "$SHIMDIR"
if [ -r "/proc/$HOLD/stat" ] && [ -r /proc/sys/kernel/random/boot_id ]; then
  acq "$R" A "$HOLD" >/dev/null 2>&1
  assert_eq "f24l the real /proc: the value python reads" \
    "proc:$(cat /proc/sys/kernel/random/boot_id):$(python3 -c 'import sys; print(open("/proc/%s/stat" % sys.argv[1]).read().rpartition(")")[2].split()[19])' "$HOLD")" "$(startline "$R")"
  acq "$R" B "$$" >/dev/null 2>&1; assert_exit "f24m … and its holder is live" 3 $?
fi
kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null; rm -rf "$R"

# ── Fixture 23 (#680): --session-of names a session the same way whatever shell the block runs in. ──
# spec-example: concurrent-session-tree-lock / who a lock belongs to
R="$(mk_repo)" || exit 1; sleep 120 & CLA=$!; sleep 120 & CLB=$!
L="$R/.claude/.idd/tree-lock"
# in <claude pid> <session id> <idd session id> <command> — the block as a skill hands it to a shell of its own
in_session() {
  local cp="$1" sid="$2" idd="$3"; shift 3
  env -u CLAUDE_PID -u CLAUDE_CODE_SESSION_ID -u IDD_SESSION_ID ${cp:+"CLAUDE_PID=$cp"} ${sid:+"CLAUDE_CODE_SESSION_ID=$sid"} \
    ${idd:+"IDD_SESSION_ID=$idd"} bash -c 'bash "$0" "$1" --repo "$2" --session-of "$PPID"; exit $?' "$HELPER" "$1" "$R" >/dev/null 2>&1
}
in_session "$CLA" s1 "" acquire; assert_exit "f23a the first acquire" 0 $?
assert_eq "f23b the holder is the session" "session-s1" "$(lockpid_holder "$R")"
assert_eq "f23c the pid is the one Claude Code names" "$CLA" "$(lockpid "$R")"
in_session "$CLA" s1 "" acquire; assert_exit "f23d the same session from another shell -> its own lock" 0 $?
in_session "$CLB" s2 "" acquire; assert_exit "f23e another live session -> held" 3 $?
in_session "$CLA" s9 "" acquire; assert_exit "f23f the same process after a change of session id -> its own lock" 0 $?
in_session "$CLB" s2 "" release; require "f23g another session does not release it" test -e "$L"
# `mine` asks the same question and changes nothing (#497): idd-plan gives back only a lock it took itself
BEFORE="$(cat "$L")"
in_session "$CLA" s1 "" mine; assert_exit "f23g1 mine: the session's own lock" 0 $?
in_session "$CLB" s2 "" mine; assert_exit "f23g2 mine: another session's" 1 $?
assert_eq "f23g3 the lock is as it was" "$BEFORE" "$(cat "$L")"
in_session "$CLA" s1 "" release; refute "f23h the same process releases it" test -e "$L"
in_session "$CLA" s1 "" mine; assert_exit "f23h1 mine: no lock" 1 $?
bash "$HELPER" acquire --repo "$R" --id "tree-$CLA" --pid "$CLA" >/dev/null 2>&1
in_session "$CLA" s1 "" acquire; assert_exit "f23i a lock an earlier version wrote as tree-<pid> -> its own lock" 0 $?
rm -f "$L"; bash "$HELPER" acquire --repo "$R" --id A --pid "$CLA" >/dev/null 2>&1
in_session "$CLA" s1 B acquire; assert_exit "f23j IDD_SESSION_ID set: the id alone decides" 3 $?
rm -f "$L"; printf 'holder=x\npid=%s\npid_start=\n' "$CLA" > "$L"
in_session "$CLA" s1 "" acquire; assert_exit "f23k an unknown start time is not an equal one" 3 $?
rm -f "$L"; in_session 999999 s1 "" acquire
refute "f23l a CLAUDE_PID that is no live process is not recorded" test "$(lockpid "$R")" = 999999
assert_eq "f23m without a session id the process names the holder" "tree-$CLB" \
  "$(rm -f "$L"; in_session "$CLB" "" "" acquire; lockpid_holder "$R")"
bash "$HELPER" acquire --repo "$R" --session-of >/dev/null 2>&1; assert_exit "f23n --session-of without a value is usage" 2 $?
# without a live CLAUDE_PID the pid handed in may be a wrapper shell that ends with the command
for cp in "" 999999; do rm -f "$L"; in_session "$cp" s1 "" acquire
  assert_eq "f23o CLAUDE_PID='$cp': no short-lived pid is recorded" "" "$(lockpid "$R")"
  in_session "$CLB" s2 "" acquire; assert_exit "f23p … and the lock outlives that shell" 3 $?
  in_session "$cp" s1 "" acquire; assert_exit "f23q … its own session renews it" 0 $?
done
rm -f "$L"; in_session "" "" "" acquire; assert_exit "f23r a session that cannot be named takes no lock, and goes on" 4 $?
refute "f23s … so its next call is not stopped by its own" test -e "$L"
in_session "$CLB" s2 "" acquire; in_session "" "" "" acquire; assert_exit "f23t … another session's lock still holds" 3 $?
kill "$CLA" "$CLB" 2>/dev/null; wait "$CLA" "$CLB" 2>/dev/null; rm -rf "$R"

print_summary "idd-tree-lock"
