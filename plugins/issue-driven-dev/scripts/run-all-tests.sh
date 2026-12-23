#!/usr/bin/env bash
# run-all-tests.sh — aggregate entry for every fixture suite under
# scripts/tests/*/test.sh (#217). This is the missing enforcement link for the
# repo's drift-guard hard locks: suites existed but nothing ran them
# automatically (#214 R2 DA finding 15).
#
# Behavior:
#   - runs EVERY suite (no fail-fast) and prints a per-suite summary table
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

run_with_timeout() { # seconds cmd... — portable watchdog (macOS has no coreutils timeout)
  local secs="$1"; shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "$secs" "$@"
    return $?
  fi
  "$@" &
  local pid=$!
  # The watchdog keeps its sleep as a child it can stop (#527): a TERM to a subshell that
  # runs `sleep` in the foreground ends the subshell and leaves the sleep running to its
  # limit — one stray process per suite, an hour for the longest. Here the sleep runs in
  # the background, the subshell waits on it, and its TERM trap stops the sleep first.
  ( s=""
    trap '[ -n "$s" ] && kill "$s" 2>/dev/null; exit 0' TERM
    sleep "$secs" & s=$!
    wait "$s" && kill -TERM "$pid" 2>/dev/null ) &
  local wd=$!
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
shopt -s nullglob
INDEX=0; LEFT_OUT=0
for t in "$TESTS_DIR"/*/test.sh; do
  if [ -n "${IDD_TEST_BIN:-}" ] && ! grep -q '^\. .*/lib/version-under-test\.sh"' "$t"; then
    LEFT_OUT=$((LEFT_OUT + 1)); continue
  fi
  INDEX=$((INDEX + 1))
  [ $(( (INDEX - 1) % SHARD_N )) -eq $((SHARD_K - 1)) ] || continue
  name="$(basename "$(dirname "$t")")"
  TOTAL=$((TOTAL + 1))
  secs="$SUITE_TIMEOUT"
  if [ -f "$(dirname "$t")/timeout" ]; then
    own="$(tr -cd '0-9' < "$(dirname "$t")/timeout")"
    [ -n "$own" ] && [ "$own" -gt "$secs" ] && secs="$own"
  fi
  start=$(date +%s)
  if run_with_timeout "$secs" bash "$t" > "$LOG_DIR/$name.log" 2>&1; then
    rc=0; verdict="PASS"
  else
    rc=$?; FAILED=$((FAILED + 1))
    if [ "$rc" -ge 124 ]; then verdict="TIMEOUT(${secs}s)"; else verdict="FAIL(rc=$rc)"; fi
  fi
  dur=$(( $(date +%s) - start ))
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
  # surface the tail of failing suites immediately (CI log ergonomics)
  [ "$rc" -ne 0 ] && { echo "── $name output tail ──"; tail -15 "$LOG_DIR/$name.log"; echo; }
done
shopt -u nullglob

echo "══════ run-all-tests summary ══════"
printf '%s\n' "${ROWS[@]:-"(no suites found)"}"
if [ "$SKIPPED" -gt 0 ]; then
  echo "── skipped checks: $SKIPPED (a PASS above does not cover these) ──"
  printf '%s\n' "${SKIPS[@]}"
fi
echo "───────────────────────────────────"
echo "suites: $TOTAL, failed: $FAILED"
[ "$LEFT_OUT" -eq 0 ] || echo "IDD_TEST_BIN: $LEFT_OUT other suites have no Swift version to run and did not run"
[ "$SHARD_N" -eq 1 ] || echo "shard $SHARD_K/$SHARD_N: $TOTAL of $INDEX suites ran here"
# The logs are kept when something failed, which is when they are read; a run where every
# suite passed removes its own directory, so repeated runs do not pile directories up.
if [ "$TOTAL" -gt 0 ] && [ "$FAILED" -eq 0 ]; then
  rm -f "$LOG_DIR"/*.log 2>/dev/null; rmdir "$LOG_DIR" 2>/dev/null
  echo "logs: removed (every suite passed)"
else
  echo "logs: $LOG_DIR"
fi
[ "$TOTAL" -gt 0 ] && [ "$FAILED" -eq 0 ]
