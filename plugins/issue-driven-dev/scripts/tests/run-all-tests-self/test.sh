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
sleeping() { ps -A -o args= 2>/dev/null | grep -cx "sleep $LIMIT"; }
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

print_summary "run-all-tests-self"
