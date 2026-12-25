#!/usr/bin/env bash
# run-all-tests.sh — aggregate entry for every fixture suite under
# scripts/tests/*/test.sh (#217). This is the missing enforcement link for the
# repo's drift-guard hard locks: suites existed but nothing ran them
# automatically (#214 R2 DA finding 15).
#
# Behavior:
#   - runs EVERY suite (no fail-fast) and prints a per-suite summary table
#   - runs several suites at the same time (#466, IDD_SUITE_JOBS). The result does not depend on it: the table stays in
#     the order of the names, and the end of a failed suite's output is printed in one piece when that suite ends.
#   - a suite with a file `alone` next to its test.sh runs when no other suite does, after the rest, one at a time
#     (#466). The file says why. Two reasons so far: the suite puts a file into the real checkout for a moment, which
#     another suite that scans the checkout would read; or it already uses every core itself.
#   - per-suite timeout (default 180s, IDD_SUITE_TIMEOUT to override) so a
#     hung suite (FIFO writer class, #117 incident) cannot wedge CI. A suite that
#     needs longer puts the seconds in a `timeout` file next to its test.sh; the
#     larger of the two applies (#399: the merge-completeness suite uses about seven
#     minutes of CPU, and took 11 minutes of wall time on a Mac, where process start-up
#     is slow, hours at a load of 500, and about two minutes on Linux; #508: the edit-run
#     suite uses about 65 seconds of CPU and took up to 168 s inside full runs on a busy
#     18-core Mac (#512); once it was cut off at the default with no failing check; #478: the
#     rest-queue suite builds about 1,200 temporary repositories and takes four to six minutes of wall
#     time alone on that Mac, and was cut off at the default with no failing check; the close-stage
#     suite took 151 s on the GitHub runner on main and, with the rows of #478, was cut off at the
#     default with no failing check)
#   - lists every `SKIP ...` line a suite printed, under the table (#361): a suite that
#     skipped a check still reads PASS, and PASS must not be read as "every check ran"
#   - exit 0 iff every suite passed; 1 otherwise
#
# Env:
#   IDD_TESTS_DIR      override the suites dir (aggregator self-tests use this)
#   IDD_SUITE_TIMEOUT  per-suite seconds (default 180)
#   IDD_SUITE_SHARD    k/n, 1 <= k <= n <= 99: run only every n-th suite of the sorted list, starting at the k-th (#532).
#                      The shards 1/n … n/n together run every suite once. Any other value stops with exit 2:
#                      a value read as "all" or "none" would hide suites that did not run.
#   IDD_SUITE_JOBS     how many suites run at the same time, 1 to 99 (#466); 1 is one after another. Without it: the number
#                      of cores, 8 at most, and 1 when that number cannot be read. Any other value stops with exit 2.
#   IDD_TEST_BIN       the absolute path of an `idd` executable (#744): run only the suites that can run the Swift version
#                      of their program, and run them with it. Those are the ones that load lib/version-under-test.sh.
#
# Logs: one <suite>.log per suite, in a directory made for this run under $TMPDIR. When a
# suite failed, the summary's last line (`logs: <dir>`) names the directory and it is left
# in place; when every suite passed, the directory is removed.

set -u
# The suites describe a local session; the cloud-session suite sets these two itself (#416). Inherited from a Claude Code
# cloud session they would make every helper refuse what it refuses there.
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TESTS_DIR="${IDD_TESTS_DIR:-$HERE/tests}"
SUITE_TIMEOUT="${IDD_SUITE_TIMEOUT:-180}"

if [ ! -d "$TESTS_DIR" ]; then
  echo "✗ tests dir not found: $TESTS_DIR" >&2
  exit 2
fi

SHARD_K=1; SHARD_N=1
if [ -n "${IDD_SUITE_SHARD+set}" ]; then   # an empty value is refused too: only an unset one means "all"
  if [[ "$IDD_SUITE_SHARD" =~ ^([1-9][0-9]?)/([1-9][0-9]?)$ ]] && [ "${BASH_REMATCH[1]}" -le "${BASH_REMATCH[2]}" ]; then
    SHARD_K="${BASH_REMATCH[1]}"; SHARD_N="${BASH_REMATCH[2]}"
  else
    echo "✗ IDD_SUITE_SHARD is k/n with 1 <= k <= n <= 99, got: [$IDD_SUITE_SHARD]" >&2
    exit 2
  fi
fi
# Not for the suites: one of them runs this script on a directory of its own.
unset IDD_SUITE_SHARD

if [ -n "${IDD_SUITE_JOBS+set}" ]; then
  if [[ "$IDD_SUITE_JOBS" =~ ^[1-9][0-9]?$ ]]; then
    JOBS="$IDD_SUITE_JOBS"
  else
    echo "✗ IDD_SUITE_JOBS is a number from 1 to 99, got: [$IDD_SUITE_JOBS]" >&2
    exit 2
  fi
else
  JOBS="$(getconf _NPROCESSORS_ONLN 2>/dev/null)"
  [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || JOBS=1
  [ "$JOBS" -le 8 ] || JOBS=8
fi
unset IDD_SUITE_JOBS   # not for the suites, as above

KIDS=""   # the processes of the suite this shell runs (-N: the group N), for the TERM trap of start_suite
run_with_timeout() { # seconds cmd... — portable watchdog (macOS has no coreutils timeout)
  local secs="$1"; shift
  # In the background in both branches: bash runs a trap only when no foreground command is running
  if command -v timeout >/dev/null 2>&1; then
    timeout "$secs" "$@" &
    KIDS=$!
    wait "$KIDS"
    return $?
  fi
  # Its own process group, as `timeout` makes one, so that what a suite started ends with it (#466). `set -m` gives a
  # background job a group; without `set -m` its stdin would be /dev/null, so that is said here.
  set -m
  "$@" < /dev/null &
  local pid=$!
  set +m
  # The watchdog keeps its sleep as a child it can stop (#527): a TERM to a subshell that
  # runs `sleep` in the foreground ends the subshell and leaves the sleep running to its
  # limit — one stray process per suite, an hour for the longest. Here the sleep runs in
  # the background, the subshell waits on it, and its TERM trap stops the sleep first.
  ( s=""
    trap '[ -n "$s" ] && kill "$s" 2>/dev/null; exit 0' TERM
    sleep "$secs" & s=$!
    wait "$s" && kill -TERM -- "-$pid" 2>/dev/null ) &
  local wd=$!
  KIDS="-$pid $wd"
  wait "$pid" 2>/dev/null
  local rc=$?
  kill -TERM "$wd" 2>/dev/null; wait "$wd" 2>/dev/null
  return $rc
}

# Each run keeps its suite logs in a directory of its own (#518). A fixed name in the
# shared temp dir let two runs on one machine — or a nested run with a suite of the same
# name — overwrite each other's logs, and the path was predictable in a directory other
# users can write to. `mktemp -d` gives a fresh directory only this user can read.
LOG_DIR="$(mktemp -d "${TMPDIR:-/tmp}/idd-suites.XXXXXX")" || { echo "✗ could not create a log directory" >&2; exit 2; }

TOTAL=0; FAILED=0; SKIPPED=0
declare -a ROWS=()
declare -a SKIPS=()
declare -a SUITES=() NAMES=() LIMITS=() PIDS=()   # by the number of the suite in this run, 0 is the first by name
declare -a FIRST=() THEN=() ALONE=() RUNNING=()   # numbers of suites
shopt -s nullglob
INDEX=0; LEFT_OUT=0
for t in "$TESTS_DIR"/*/test.sh; do
  if [ -n "${IDD_TEST_BIN:-}" ] && ! grep -q '^\. .*/lib/version-under-test\.sh"' "$t"; then
    LEFT_OUT=$((LEFT_OUT + 1)); continue
  fi
  INDEX=$((INDEX + 1))
  [ $(( (INDEX - 1) % SHARD_N )) -eq $((SHARD_K - 1)) ] || continue
  dir="$(dirname "$t")"
  secs="$SUITE_TIMEOUT"
  if [ -f "$dir/timeout" ]; then
    own="$(tr -cd '0-9' < "$dir/timeout")"
    [ -n "$own" ] && [ "$own" -gt "$secs" ] && secs="$own"
  fi
  SUITES[TOTAL]="$t"; NAMES[TOTAL]="$(basename "$dir")"; LIMITS[TOTAL]="$secs"
  # A suite with a limit of its own is a long one: it starts first, so that it is not the last one still running.
  if [ -e "$dir/alone" ]; then ALONE+=("$TOTAL")
  elif [ -f "$dir/timeout" ]; then FIRST+=("$TOTAL")
  else THEN+=("$TOTAL"); fi
  TOTAL=$((TOTAL + 1))
done
shopt -u nullglob

start_suite() { # number — in the background; <name>.log is its output, <name>.rc its exit code and seconds, written last
  (
    trap 'kill -TERM -- $KIDS 2>/dev/null; exit 143' TERM
    start=$(date +%s)
    run_with_timeout "${LIMITS[$1]}" bash "${SUITES[$1]}" > "$LOG_DIR/${NAMES[$1]}.log" 2>&1
    rc=$?
    echo "$rc $(( $(date +%s) - start ))" > "$LOG_DIR/${NAMES[$1]}.rc"
  ) &
  PIDS[$1]=$!
  RUNNING+=("$1")
}

result_of() { # number → rc, dur. Without a result file the runner's own process for the suite was killed: a failure.
  rc=""; dur=""
  read -r rc dur 2>/dev/null < "$LOG_DIR/${NAMES[$1]}.rc"
  [ -n "$dur" ] || { rc="none"; dur="?"; }
}

wait_until_below() { # n — until fewer than n suites run. bash 3.2 has no `wait -n`, so it looks at the list of jobs.
  local n="$1" i alive nl=$'\n'
  local -a still
  while :; do
    alive="$nl$(jobs -rp)$nl"
    still=()
    for i in ${RUNNING[@]+"${RUNNING[@]}"}; do
      case "$alive" in *"$nl${PIDS[$i]}$nl"*) still+=("$i"); continue ;; esac
      # surface the tail of failing suites immediately (CI log ergonomics)
      result_of "$i"
      [ "$rc" = 0 ] || { echo "── ${NAMES[$i]} output tail ──"; tail -15 "$LOG_DIR/${NAMES[$i]}.log"; echo; }
    done
    RUNNING=(${still[@]+"${still[@]}"})
    [ "${#RUNNING[@]}" -ge "$n" ] || return 0
    sleep 0.2
  done
}

stop_all() { # exit code — a signal ends this script: stop the suites that still run too
  local i
  trap '' INT TERM HUP
  for i in ${RUNNING[@]+"${RUNNING[@]}"}; do kill -TERM "${PIDS[$i]}" 2>/dev/null; done
  wait
  echo "✗ stopped by a signal; logs: $LOG_DIR" >&2
  exit "$1"
}
trap 'stop_all 130' INT
trap 'stop_all 143' TERM
trap 'stop_all 129' HUP

BEGAN=$(date +%s)
for i in ${FIRST[@]+"${FIRST[@]}"} ${THEN[@]+"${THEN[@]}"}; do wait_until_below "$JOBS"; start_suite "$i"; done
for i in ${ALONE[@]+"${ALONE[@]}"}; do wait_until_below 1; start_suite "$i"; done
wait_until_below 1
TOOK=$(( $(date +%s) - BEGAN ))

i=0
while [ "$i" -lt "$TOTAL" ]; do
  name="${NAMES[$i]}"
  result_of "$i"
  if [ "$rc" = 0 ]; then verdict="PASS"
  else
    FAILED=$((FAILED + 1))
    if [ "$rc" != none ] && [ "$rc" -ge 124 ]; then verdict="TIMEOUT(${LIMITS[$i]}s)"; else verdict="FAIL(rc=$rc)"; fi
  fi
  # A check a suite skipped (#361). Suites announce one with a line that starts with SKIP,
  # after optional indentation or a list dash, e.g. the live schema check of
  # blocked-by-mutation without IDD_LIVE_GH=1. The log of a passing suite is never shown,
  # so without this the summary said PASS and nothing else. Read here, while the log exists.
  nskip=0
  while IFS= read -r skipline; do
    nskip=$((nskip + 1))
    SKIPS+=("$name: $skipline")
  done < <(sed -n 's/^[[:space:]]*\(-[[:space:]]\{1,\}\)\{0,1\}\(SKIP[[:space:]].*\)$/\2/p' "$LOG_DIR/$name.log" 2>/dev/null)
  SKIPPED=$((SKIPPED + nskip))
  note=""
  [ "$nskip" -gt 0 ] && note="  ($nskip skipped)"
  ROWS+=("$(printf '%-32s %-14s %3ss%s' "$name" "$verdict" "$dur" "$note")")
  i=$((i + 1))
done

echo "══════ run-all-tests summary ══════"
printf '%s\n' "${ROWS[@]:-"(no suites found)"}"
if [ "$SKIPPED" -gt 0 ]; then
  echo "── skipped checks: $SKIPPED (a PASS above does not cover these) ──"
  printf '%s\n' "${SKIPS[@]}"
fi
echo "───────────────────────────────────"
echo "suites: $TOTAL, failed: $FAILED"
[ "$LEFT_OUT" -eq 0 ] || echo "IDD_TEST_BIN: $LEFT_OUT other suites have no Swift version to run and did not run"
[ "$JOBS" -eq 1 ] || echo "jobs: up to $JOBS suites at the same time, ${#ALONE[@]} of them alone; $TOOK s from start to end"
[ "$SHARD_N" -eq 1 ] || echo "shard $SHARD_K/$SHARD_N: $TOTAL of $INDEX suites ran here"
# The logs are kept when something failed, which is when they are read; a run where every
# suite passed removes its own directory, so repeated runs do not pile directories up.
if [ "$TOTAL" -gt 0 ] && [ "$FAILED" -eq 0 ]; then
  rm -f "$LOG_DIR"/*.log "$LOG_DIR"/*.rc 2>/dev/null; rmdir "$LOG_DIR" 2>/dev/null
  echo "logs: removed (every suite passed)"
else
  echo "logs: $LOG_DIR"
fi
[ "$TOTAL" -gt 0 ] && [ "$FAILED" -eq 0 ]
