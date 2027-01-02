#!/usr/bin/env bash
# test.sh — aggregator self-tests (#217): pass / fail / timeout branches.
# NOTE: lives OUTSIDE the aggregator's default sweep only logically — the
# aggregator WILL run this suite too; the fixtures below use IDD_TESTS_DIR to
# point the aggregator at a sandbox, so no recursion occurs.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AGG="$HERE/../../run-all-tests.sh"
. "$HERE/../../lib/assert-helpers.sh"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
# the runs below make their log directories inside the sandbox, so they go with it (#518)
mkdir -p "$W/tmp"; export TMPDIR="$W/tmp"

mk_suite() { # name body
  mkdir -p "$W/tests/$1"
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$W/tests/$1/test.sh"
}

# all-pass → exit 0
mk_suite ok 'exit 0'
IDD_TESTS_DIR="$W/tests" bash "$AGG" > "$W/out1" 2>&1
assert_exit "all-pass → 0" 0 $?
assert_grep "summary lists suite" "ok" "$(cat "$W/out1")"

# one failing → exit 1 + tail surfaced
mk_suite bad 'echo boom-detail; exit 1'
IDD_TESTS_DIR="$W/tests" bash "$AGG" > "$W/out2" 2>&1
assert_exit "any-fail → 1" 1 $?
assert_grep "failing tail surfaced" "boom-detail" "$(cat "$W/out2")"

# hung suite → timeout branch, aggregator still completes
rm -rf "$W/tests/bad"
mk_suite hang 'sleep 30'
IDD_TESTS_DIR="$W/tests" IDD_SUITE_TIMEOUT=2 bash "$AGG" > "$W/out3" 2>&1
assert_exit "hung suite → 1 (timeout)" 1 $?
assert_grep "timeout verdict shown" "TIMEOUT" "$(cat "$W/out3")"

# a suite's own `timeout` file raises its limit above the global one (#399)
rm -rf "$W/tests/hang"
mk_suite slow 'sleep 3'
printf '20\n' > "$W/tests/slow/timeout"
IDD_TESTS_DIR="$W/tests" IDD_SUITE_TIMEOUT=1 bash "$AGG" > "$W/out5" 2>&1
assert_exit "suite timeout file raises the limit → 0" 0 $?
# ...and never lowers it below the global one
printf '1\n' > "$W/tests/slow/timeout"
IDD_TESTS_DIR="$W/tests" IDD_SUITE_TIMEOUT=20 bash "$AGG" > "$W/out6" 2>&1
assert_exit "suite timeout file never lowers the limit → 0" 0 $?

# #527: on a machine with no `timeout` command the runner times suites itself. The sleep
# that counts the limit must stop when the suite ends, not run on to the limit. PATH here
# holds the tools the runner and the stand-in suites use, and no `timeout`.
NT="$W/no-timeout-bin"; mkdir -p "$NT"
for tool in bash sh sleep date basename dirname tr tail cat ps grep kill env printf mktemp rm rmdir; do
  src="$(command -v "$tool" 2>/dev/null)"
  case "$src" in /*) ln -s "$src" "$NT/$tool" ;; esac
done
assert_true "#527: the PATH built for this check has no timeout command" \
  '! PATH="$NT" bash -c "command -v timeout" >/dev/null 2>&1'
# a limit no other process is likely to be sleeping for, so the sleep can be found by its arguments
LIMIT=$((20000 + RANDOM % 9000))
# #784: a ps that fails or lists nothing (it always lists at least itself) is "cannot tell", never 0.
sleeping() { # [limit] → how many `sleep <limit>` processes run now, or "ps failed"
  local list
  list=$(ps -A -o args= 2>/dev/null) && [ -n "$list" ] || { echo "ps failed"; return; }
  printf '%s\n' "$list" | grep -cx "sleep ${1:-$LIMIT}"
}
# the count sees a sleep that does run (a number of its own, so this one is the only one)
sleep $((LIMIT + 1)) & LIVE=$!
# the child may not have become `sleep` yet when ps first looks: look again, for at most 10 s
n_live=$(sleeping $((LIMIT + 1))); tries=0
while [ "$n_live" != 1 ] && [ "$tries" -lt 100 ]; do sleep 0.1; tries=$((tries + 1)); n_live=$(sleeping $((LIMIT + 1))); done
assert_eq "#527: the check counts a sleep that is running" "1" "$n_live"
kill "$LIVE" 2>/dev/null; wait "$LIVE" 2>/dev/null
# …and a ps that cannot list the processes is not read as "none left"
mkdir -p "$W/no-ps"; printf '#!/bin/sh\nexit 1\n' > "$W/no-ps/ps"; /bin/chmod u+x "$W/no-ps/ps"
assert_eq "#784: a ps that fails is not counted as no sleep left" "ps failed" "$(PATH="$W/no-ps:$PATH" sleeping)"
mkdir -p "$W/nt-tests/quick"
printf '#!/usr/bin/env bash\nsleep 1\nexit 0\n' > "$W/nt-tests/quick/test.sh"
PATH="$NT" IDD_TESTS_DIR="$W/nt-tests" IDD_SUITE_TIMEOUT="$LIMIT" bash "$AGG" > "$W/out7" 2>&1
assert_exit "#527: no timeout command, suite passes → 0" 0 $?
assert_eq "#527: no sleep for the limit is left running after the suite ends" "0" "$(sleeping)"
# the limit still cuts a hung suite off on this path, and the runner still finishes
mkdir -p "$W/nt-hang/hang"
printf '#!/usr/bin/env bash\nsleep 30\n' > "$W/nt-hang/hang/test.sh"
PATH="$NT" IDD_TESTS_DIR="$W/nt-hang" IDD_SUITE_TIMEOUT=2 bash "$AGG" > "$W/out8" 2>&1
assert_exit "#527: no timeout command, hung suite → 1" 1 $?
assert_grep "#527: no timeout command, timeout verdict shown" "TIMEOUT(2s)" "$(cat "$W/out8")"

# empty dir → non-zero (zero suites must not read as success)
mkdir -p "$W/empty"
IDD_TESTS_DIR="$W/empty" bash "$AGG" > "$W/out4" 2>&1
assert_exit "zero suites → non-zero" 1 $?

# #518: each run keeps its logs in a directory of its own, named in the summary.
logs_of() { sed -n 's/^logs: //p' "$1" | tail -1; }
S518="s518-$$"                      # a suite name no real suite has
mkdir -p "$W/t518/$S518"
printf '#!/usr/bin/env bash\necho first-run-detail\nexit 1\n' > "$W/t518/$S518/test.sh"
IDD_TESTS_DIR="$W/t518" bash "$AGG" > "$W/o518a" 2>&1
assert_exit "#518: failing run → 1" 1 $?
DIR_A="$(logs_of "$W/o518a")"
assert_true "#518: the summary names a log directory that exists" '[ -n "$DIR_A" ] && [ -d "$DIR_A" ]'
assert_true "#518: the directory is under TMPDIR, made for this run" 'case "$DIR_A" in "$TMPDIR"/idd-suites.*) true ;; *) false ;; esac'
assert_eq "#518: only its owner can read the directory" "drwx------" "$(ls -ld "$DIR_A" 2>/dev/null | cut -c1-10)"
assert_grep "#518: the suite's log is in it" "first-run-detail" "$(cat "$DIR_A/$S518.log" 2>/dev/null)"
assert_grep "#518: the failing tail is read from it" "first-run-detail" "$(cat "$W/o518a")"
# a second run of a suite with the same name leaves the first run's log as it was
printf '#!/usr/bin/env bash\necho second-run-detail\nexit 1\n' > "$W/t518/$S518/test.sh"
IDD_TESTS_DIR="$W/t518" bash "$AGG" > "$W/o518b" 2>&1
DIR_B="$(logs_of "$W/o518b")"
assert_true "#518: a second run gets another directory" '[ -n "$DIR_B" ] && [ "$DIR_B" != "$DIR_A" ] && [ -d "$DIR_B" ]'
assert_eq "#518: the first run's log is untouched by the second run" "first-run-detail" "$(cat "$DIR_A/$S518.log" 2>/dev/null)"
assert_eq "#518: the second run's log holds its own output" "second-run-detail" "$(cat "$DIR_B/$S518.log" 2>/dev/null)"
# nothing is written under the old fixed name, in TMPDIR or in /tmp
assert_true "#518: no log under the old fixed name" '[ ! -e "$TMPDIR/idd-suite-$S518.log" ] && [ ! -e "/tmp/idd-suite-$S518.log" ]'
# a run where every suite passed removes its directory and says so
printf '#!/usr/bin/env bash\nexit 0\n' > "$W/t518/$S518/test.sh"
BEFORE="$(ls -d "$TMPDIR"/idd-suites.* 2>/dev/null | wc -l | tr -d ' ')"
IDD_TESTS_DIR="$W/t518" bash "$AGG" > "$W/o518c" 2>&1
assert_exit "#518: passing run → 0" 0 $?
assert_grep "#518: a passing run says its logs were removed" "logs: removed (every suite passed)" "$(cat "$W/o518c")"
assert_eq "#518: a passing run leaves no log directory behind" "$BEFORE" "$(ls -d "$TMPDIR"/idd-suites.* 2>/dev/null | wc -l | tr -d ' ')"

# #361: a SKIP line printed by a suite shows in the summary, pass or fail.
mkdir -p "$W/t361"
mk361() { mkdir -p "$W/t361/$1"; printf '#!/usr/bin/env bash\n%s\n' "$2" > "$W/t361/$1/test.sh"; }
mk361 skippy 'echo "  ✓ a check that ran"
echo "SKIP live schema check (set SOME_VAR=1 to run it)"
echo "  SKIP #9: indented reason"
echo "  - SKIP dashed reason"
echo "this line mentions SKIP in the middle"
echo "SKIPPED is another word"
echo "NOSKIP either"
exit 0'
mk361 plain 'echo "  ✓ nothing skipped here"; exit 0'
IDD_TESTS_DIR="$W/t361" bash "$AGG" > "$W/o361a" 2>&1
assert_exit "#361: skipped checks do not change the exit code → 0" 0 $?
O361="$(cat "$W/o361a")"
assert_grep "#361: a SKIP line at column 0 is listed with its suite" "skippy: SKIP live schema check (set SOME_VAR=1 to run it)" "$O361"
assert_grep "#361: an indented SKIP line is listed, without the indentation" "skippy: SKIP #9: indented reason" "$O361"
assert_grep "#361: a SKIP line after a list dash is listed" "skippy: SKIP dashed reason" "$O361"
assert_grep "#361: the heading gives the count and says PASS does not cover them" "── skipped checks: 3 (a PASS above does not cover these) ──" "$O361"
assert_grep_re "#361: the suite's row carries its own count" "^skippy +PASS +[0-9]+s  \(3 skipped\)$" "$O361"
assert_grep_re "#361: a suite with no SKIP line has a plain row" "^plain +PASS +[0-9]+s$" "$O361"
refute_grep "#361: SKIP in the middle of a line is not a skipped check" "mentions SKIP" "$O361"
refute_grep "#361: SKIPPED is not SKIP" "another word" "$O361"
refute_grep "#361: NOSKIP is not SKIP" "NOSKIP" "$O361"
assert_true "#361: the list comes after the table and before the totals" \
  'awk "/^plain +PASS/ { a = NR } /^── skipped checks:/ { b = NR } /^suites: / { c = NR } END { exit !(a && b && c && a < b && b < c) }" "$W/o361a"'
# a failing suite's SKIP lines are listed too
mk361 skipfail 'echo "SKIP before the failure"; echo boom; exit 1'
IDD_TESTS_DIR="$W/t361" bash "$AGG" > "$W/o361b" 2>&1
assert_exit "#361: a failing suite still fails the run → 1" 1 $?
assert_grep "#361: a failing suite's SKIP line is listed" "skipfail: SKIP before the failure" "$(cat "$W/o361b")"
assert_grep_re "#361: ...and its row shows the failure and the count" "^skipfail +FAIL\(rc=1\) +[0-9]+s  \(1 skipped\)$" "$(cat "$W/o361b")"
# no SKIP line anywhere: no heading
rm -rf "$W/t361/skippy" "$W/t361/skipfail"
IDD_TESTS_DIR="$W/t361" bash "$AGG" > "$W/o361c" 2>&1
assert_exit "#361: run with nothing skipped → 0" 0 $?
refute_grep "#361: a run with nothing skipped prints no heading for it" "skipped checks" "$(cat "$W/o361c")"

# #532: CI shares the suites among jobs. Together the shards run every suite once; a value that is not k/n stops.
for n in a b c d e f g; do mkdir -p "$W/t532/$n"; printf 'echo x >> "%s/ran-%s"\n[ -z "${IDD_SUITE_SHARD:-}" ]\n' "$W" "$n" > "$W/t532/$n/test.sh"; done
for k in 1 2 3; do
  IDD_SUITE_SHARD="$k/3" IDD_TESTS_DIR="$W/t532" bash "$AGG" > "$W/o532-$k" 2>&1
  assert_exit "#532: shard $k/3 passes, and its suites do not inherit the variable → 0" 0 $?
done
assert_eq "#532: the three shards ran each of the seven suites once" "7 7" "$(ls "$W"/ran-* | wc -l | tr -d ' ') $(cat "$W"/ran-* | wc -l | tr -d ' ')"
assert_eq "#532: shard 2 of 3 is the second suite and every third after it" "b e" "$(sed -nE 's/^([a-z]) +PASS.*/\1/p' "$W/o532-2" | tr '\n' ' ' | sed 's/ $//')"
assert_grep "#532: a shard says how many suites it left to the others" "shard 1/3: 3 of 7 suites ran here" "$(cat "$W/o532-1")"
rm -f "$W"/ran-*
for bad in '' 1/100 0/3 4/3 3 1/0 a/b '1/3 ' 01/3 -1/3; do
  IDD_SUITE_SHARD="$bad" IDD_TESTS_DIR="$W/t532" bash "$AGG" > "$W/o532-bad" 2>&1
  assert_exit "#532: shard [$bad] is refused → 2" 2 $?
done
assert_eq "#532: ...and no suite ran" "0" "$(find "$W" -maxdepth 1 -name 'ran-*' | wc -l | tr -d ' ')"
IDD_SUITE_SHARD=3/3 IDD_TESTS_DIR="$W/t361" bash "$AGG" > "$W/o532-empty" 2>&1
assert_exit "#532: a shard with no suite in it fails, it does not pass on nothing → 1" 1 $?

# #744: with IDD_TEST_BIN only the suites that can run the Swift version of their program run; without it all do.
rm -rf "$W/tests"
mk_suite python-only 'exit 0'
mk_suite both '. "$LIB/lib/version-under-test.sh" && echo "bin is [${IDD_TEST_BIN:-}]" > "$W/ran-both"'
mk_suite names-it 'echo lib/version-under-test.sh'
export W LIB="$HERE/../.."
IDD_TEST_BIN=/some/idd IDD_TESTS_DIR="$W/tests" bash "$AGG" > "$W/o744" 2>&1
assert_exit "#744: with IDD_TEST_BIN → 0" 0 $?
assert_grep "#744: one of the three suites ran" "suites: 1, failed: 0" "$(cat "$W/o744")"
assert_grep "#744: it says how many did not run" "2 other suites have no Swift version to run and did not run" "$(cat "$W/o744")"
assert_eq "#744: and it got the executable" "bin is [/some/idd]" "$(cat "$W/ran-both")"
IDD_TEST_BIN='' IDD_TESTS_DIR="$W/tests" bash "$AGG" > "$W/o744" 2>&1
assert_grep "#744: without it the three suites ran" "suites: 3, failed: 0" "$(cat "$W/o744")"

# #466: suites run at the same time, except one with a file `alone`. The stand-ins write down when they start and end;
# `meet` waits until two suites have started, so it can only pass when a second one runs beside it.
J="$W/t466"; mkdir -p "$J"; export J
mk466() { mkdir -p "$J/tests/$1"; printf '#!/usr/bin/env bash\necho "start %s" >> "$J/log"\n%s\nrc=$?\necho "end %s" >> "$J/log"\nexit "$rc"\n' "$1" "$2" "$1" > "$J/tests/$1/test.sh"; }
MEET='n=0; while [ "$(grep -c "^start" "$J/log")" -lt 2 ] && [ "$n" -lt 200 ]; do sleep 0.1; n=$((n + 1)); done; [ "$n" -lt 200 ]'
run466() { : > "$J/log"; IDD_TESTS_DIR="$J/tests" bash "$AGG" > "$J/out" 2>&1; }
most466() { awk '$1 == "start" { n++; if (n > m) m = n } $1 == "end" { n-- } END { print m + 0 }' "$J/log"; }   # the most that ran at once
mk466 b-meet "$MEET"; mk466 c-meet "$MEET"
IDD_SUITE_JOBS=2 run466
assert_exit "#466: with 2 jobs two suites run at the same time → 0" 0 $?
assert_grep "#466: the summary says so" "jobs: up to 2 suites at the same time, 0 of them alone" "$(cat "$J/out")"
mk466 b-meet 'sleep 0.5'; mk466 c-meet 'sleep 0.5'; mk466 d 'sleep 0.5'; mk466 e 'echo "[${IDD_SUITE_JOBS-unset}]" > "$J/jobs"; echo tail-of-e; (exit 3)'
mk466 a-solo 'sleep 0.5'; echo "a reason" > "$J/tests/a-solo/alone"
mk466 f-solo 'sleep 0.5'; echo "a reason" > "$J/tests/f-solo/alone"
IDD_SUITE_JOBS=2 run466
assert_exit "#466: a failing suite among them → 1" 1 $?
assert_eq "#466: never more than IDD_SUITE_JOBS at once" "2" "$(most466)"
assert_eq "#466: the suites do not inherit the variable" "[unset]" "$(cat "$J/jobs")"
assert_eq "#466: a suite with a file alone runs after the others, with nothing beside it" \
  "start a-solo|end a-solo|start f-solo|end f-solo|" "$(tail -4 "$J/log" | tr '\n' '|')"
assert_eq "#466: the table is in the order of the names, whatever ended first" "a-solo PASS|b-meet PASS|c-meet PASS|d PASS|e FAIL(rc=3)|f-solo PASS|" \
  "$(sed -nE 's/^([a-f][a-z-]*) +(PASS|FAIL\(rc=[0-9]+\)) +[0-9]+s$/\1 \2/p' "$J/out" | tr '\n' '|')"
assert_eq "#466: the end of the failed suite's output is printed once, before the table" "── e output tail ──|start-of-table" \
  "$(sed -n -e '/^── e output tail/p' -e 's/^══════ run-all-tests summary ══════$/start-of-table/p' "$J/out" | tr '\n' '|' | sed 's/|$//')"
IDD_SUITE_JOBS=1 run466
assert_eq "#466: with 1 job one after another" "1" "$(most466)"
refute_grep "#466: ...and no line about jobs" "jobs: up to" "$(cat "$J/out")"
for bad in '' 0 100 -1 two '2 ' 02; do
  IDD_SUITE_JOBS="$bad" run466
  assert_exit "#466: jobs [$bad] is refused → 2" 2 $?
  assert_eq "#466: ...and no suite ran" "" "$(cat "$J/log")"
done
# the default: the number of cores, at most 8, and 1 when nothing gives it
default466() { printf '#!/bin/sh\n%s\n' "$1" > "$J/bin/getconf"; chmod +x "$J/bin/getconf"; : > "$J/log"
  PATH="$J/bin:$PATH" IDD_TESTS_DIR="$J/tests" bash "$AGG" 2>&1 | sed -n 's/^jobs: up to \([0-9]*\) .*/\1/p'; }
mkdir -p "$J/bin"; rm -rf "$J/tests"; mk466 a 'exit 0'
assert_eq "#466: without the variable, the number of cores" "3" "$(default466 'echo 3')"
assert_eq "#466: ...but not more than 8" "8" "$(default466 'echo 64')"
assert_eq "#466: ...and one after another when it cannot be read" "" "$(default466 'exit 1')"
# the runner's process for a suite is killed: a failed suite, and the run still ends
rm -rf "$J/tests"; mk466 a 'exit 0'
mk466 b 'p=$(ps -o ppid= -p $$ | tr -d " "); p=$(ps -o ppid= -p "$p" | tr -d " "); kill -KILL "$p"'
if command -v timeout > /dev/null 2>&1; then   # without it the process is this suite's parent, not its grandparent
  IDD_SUITE_JOBS=2 run466
  assert_exit "#466: a suite that left no result → 1" 1 $?
  assert_grep_re "#466: ...is listed as failed" "^b +FAIL\(rc=none\) +\?s$" "$(cat "$J/out")"
fi
# a signal to the runner ends the suites that run
rm -rf "$J/tests"; for n in a b; do mk466 $n 'echo $$ >> "$J/pids"; exec sleep 60'; done
: > "$J/log"; : > "$J/pids"
IDD_SUITE_JOBS=2 IDD_TESTS_DIR="$J/tests" bash "$AGG" > "$J/out" 2>&1 & RUNNER=$!
n=0; while [ "$(wc -l < "$J/pids")" -lt 2 ] && [ "$n" -lt 200 ]; do sleep 0.1; n=$((n + 1)); done
kill -TERM "$RUNNER"; wait "$RUNNER" 2>/dev/null
assert_exit "#466: the runner ends on TERM → 143" 143 $?
still=0; while read -r p; do n=0; while kill -0 "$p" 2>/dev/null && [ "$n" -lt 50 ]; do sleep 0.1; n=$((n + 1)); done; kill -0 "$p" 2>/dev/null && still=$((still + 1)); done < "$J/pids"
assert_eq "#466: ...and both suites that ran have ended" "2 0" "$(wc -l < "$J/pids" | tr -d ' ') $still"
# what a suite started goes with it: a program that is its child, with a `timeout` command and without one, when a signal
# ends the run and when the limit of the suite ends it
gone466() { local p n=0; read -r p < "$J/pids"; while kill -0 "$p" 2>/dev/null && [ "$n" -lt 50 ]; do sleep 0.1; n=$((n + 1)); done
  if [ -n "$p" ] && ! kill -0 "$p" 2>/dev/null; then echo gone; else echo "still there"; kill "$p" 2>/dev/null; fi; }
rm -rf "$J/tests"; mk466 a 'sleep 97 & echo $! > "$J/pids"; wait; exit 0'
for bin in "$PATH" "$NT"; do
  what="with a timeout command"; [ "$bin" != "$NT" ] || what="without one"
  : > "$J/log"; : > "$J/pids"
  PATH="$bin" IDD_SUITE_JOBS=2 IDD_TESTS_DIR="$J/tests" bash "$AGG" > "$J/out" 2>&1 & RUNNER=$!
  n=0; while [ ! -s "$J/pids" ] && [ "$n" -lt 200 ]; do sleep 0.1; n=$((n + 1)); done
  kill -TERM "$RUNNER"; wait "$RUNNER" 2>/dev/null
  assert_eq "#466: $what, a signal to the runner: 143, and the child of the suite has ended" "143 gone" "$? $(gone466)"
  : > "$J/pids"; PATH="$bin" IDD_SUITE_TIMEOUT=2 IDD_TESTS_DIR="$J/tests" bash "$AGG" > "$J/out" 2>&1
  assert_eq "#466: $what, the limit of the suite: 1, and the child of the suite has ended" "1 gone" "$? $(gone466)"
done
# the suites that put a file into the real checkout for a moment are marked: one that scans it at that time reads the file
for t in "$HERE"/../*/test.sh; do
  d="$(dirname "$t")"; [ "$d" = "$HERE/../run-all-tests-self" ] && continue
  grep -qE '="\$(PLUGIN|SCOPE_DIR|SCOPE_ROOT)/[^"]*canary|="\$HERE/\.[a-z]' "$t" || continue
  assert_true "#466: $(basename "$d") writes into the checkout and has a file alone" "[ -s '$d/alone' ]"
done

print_summary "run-all-tests-self"
