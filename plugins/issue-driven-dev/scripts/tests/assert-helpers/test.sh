#!/usr/bin/env bash
# test.sh — self-tests for assert-helpers.sh, focused on the #188 eval-content
# class: captured output containing literal $VAR must be safe to assert on.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

# fixture: output containing a literal unset $VAR (the process-attachments
# message shape that detonated #186's f4b under eval + set -u)
printf 'run %s/scripts/tool.sh to retry\n' '$CLAUDE_PLUGIN_ROOT' > "$WORK/out.txt"

# 1. assert_output_grep finds a needle in a file whose content has literal $VAR
assert_output_grep "output-grep: literal \$VAR content is inert" '$CLAUDE_PLUGIN_ROOT/scripts' "$WORK/out.txt"

# 2. refute_output_grep — absent needle passes
refute_output_grep "refute-output-grep: absent needle" 'no-such-string' "$WORK/out.txt"

# 3. needle starting with -- is data, not a grep flag (inherited #156 discipline)
printf -- '--state closed\n' > "$WORK/dash.txt"
assert_output_grep "output-grep: --needle is data" '--state closed' "$WORK/dash.txt"

# 4. missing file fails loudly (not silently passing)
OUT_BEFORE=$FAIL
refute_output_grep "missing-file probe" 'x' "$WORK/nonexistent.txt" 2>/dev/null || true
if [ "$FAIL" -gt "$OUT_BEFORE" ]; then
  # the probe registered a failure — convert to a pass for THIS meta-assertion
  FAIL=$((FAIL - 1)); unset 'FAILURES[${#FAILURES[@]}-1]' 2>/dev/null
  pass "missing file → loud failure (not silent pass)"
else
  fail "missing file → loud failure (not silent pass)" "helper silently passed on missing file"
fi

# 5. header documents the eval-content ban
assert_output_grep "header carries eval-content warning" 'never interpolate captured output' "$HERE/../../lib/assert-helpers.sh"

# 6. refute_grep_re anchors where refute_grep cannot. The pair below is the
#    whole reason the helper exists: `marker` occurs inside a line, so a
#    fixed-string refutation fails for a reason the test never meant to assert.
HAY='  o/real-repo    o/FORGED-ROW  current'
refute_grep_re "refute_grep_re: an in-line occurrence does not match an anchored pattern" \
  '^  o/FORGED-ROW' "$HAY"
assert_grep_re "assert_grep_re: the same string IS found unanchored" \
  'o/FORGED-ROW' "$HAY"

# 7. and it still fails when the pattern really does match
RG_BEFORE=$FAIL
refute_grep_re "anchored-match probe" '^  o/real-repo' "$HAY" 2>/dev/null || true
if [ "$FAIL" -gt "$RG_BEFORE" ]; then
  FAIL=$((FAIL - 1)); unset 'FAILURES[${#FAILURES[@]}-1]' 2>/dev/null
  pass "refute_grep_re: a genuine anchored match fails loudly"
else
  fail "refute_grep_re: a genuine anchored match fails loudly" "helper passed when it should have failed"
fi

# 8. #459: the four string-haystack helpers give the same answer under
#    `set -o pipefail` with a haystack larger than a pipe buffer. They used to
#    pipe the haystack into `grep -q`; grep left at the first match, the writer
#    died of SIGPIPE, the pipeline returned 141, and that read as "not found":
#    assert_grep failed on a present needle and refute_grep passed on it.
#    Each probe runs one helper in a child shell with pipefail set and prints
#    the child's PASS/FAIL counters; the needle is on the haystack's first line.
cat > "$WORK/probe.sh" <<'PROBE'
set -uo pipefail
. "$1"
BIG="needle-at-the-start
$(head -c 2000000 /dev/zero | tr '\0' 'x' | fold -w 100)"
"$2" "probe" "$3" "$BIG" >/dev/null 2>&1
printf 'size_ok=%s PASS=%s FAIL=%s\n' "$([ "${#BIG}" -gt 1000000 ] && echo yes || echo no)" "$PASS" "$FAIL"
PROBE
probe() { bash "$WORK/probe.sh" "$HERE/../../lib/assert-helpers.sh" "$@" 2>/dev/null; }
assert_eq "pipefail + 2 MB haystack: assert_grep finds a present needle" \
  "size_ok=yes PASS=1 FAIL=0" "$(probe assert_grep 'needle-at-the-start')"
assert_eq "pipefail + 2 MB haystack: refute_grep fails on a present needle" \
  "size_ok=yes PASS=0 FAIL=1" "$(probe refute_grep 'needle-at-the-start')"
assert_eq "pipefail + 2 MB haystack: assert_grep_re matches a present pattern" \
  "size_ok=yes PASS=1 FAIL=0" "$(probe assert_grep_re '^needle-at')"
assert_eq "pipefail + 2 MB haystack: refute_grep_re fails on a present pattern" \
  "size_ok=yes PASS=0 FAIL=1" "$(probe refute_grep_re '^needle-at')"
# and the other direction still holds on the same haystack
assert_eq "pipefail + 2 MB haystack: assert_grep fails on an absent needle" \
  "size_ok=yes PASS=0 FAIL=1" "$(probe assert_grep 'no-such-needle')"
assert_eq "pipefail + 2 MB haystack: refute_grep passes on an absent needle" \
  "size_ok=yes PASS=1 FAIL=0" "$(probe refute_grep 'no-such-needle')"
# a needle that starts with -- is still data
assert_grep "here-string form: --needle is data" '--state closed' 'gh issue list --state closed'
# no helper pipes a string haystack into grep -q any more
if grep -nE "printf .*\| *grep -q" "$HERE/../../lib/assert-helpers.sh" | grep -v '^[0-9]*:#' | grep -q .; then
  fail "no helper pipes a haystack into grep -q" "found a printf | grep -q in assert-helpers.sh"
else
  pass "no helper pipes a haystack into grep -q"
fi

# 9. #784: a search that could not run is a failure for every helper, never a pass.
#    Two stand-ins for grep, each in a child shell that sources the helpers:
#      silent — prints nothing and exits 1: what a caller sees when bash cannot create the
#               here-string's temporary file (grep never runs, the status is 1, as for "no match")
#      broken — prints a message and exits 2: grep's own read error
#    The child prints its PASS/FAIL counters; every helper must count a failure.
mkdir -p "$WORK/silent" "$WORK/broken"
printf '#!/bin/sh\nexit 1\n' > "$WORK/silent/grep"
printf '#!/bin/sh\necho "grep: read error" >&2\nexit 2\n' > "$WORK/broken/grep"
/bin/chmod u+x "$WORK/silent/grep" "$WORK/broken/grep"
printf 'some text\n' > "$WORK/hay.txt"
cat > "$WORK/cannot.sh" <<'CANNOT'
set -u
. "$1"
PATH="$2:$PATH"
"$3" "probe" "needle" "$4" >/dev/null 2>&1
printf 'PASS=%s FAIL=%s\n' "$PASS" "$FAIL"
CANNOT
cannot() { bash "$WORK/cannot.sh" "$HERE/../../lib/assert-helpers.sh" "$@" 2>/dev/null; }
for kind in silent broken; do
  for helper in assert_grep refute_grep assert_grep_re refute_grep_re; do
    assert_eq "$kind grep: $helper fails when the search could not run" "PASS=0 FAIL=1" "$(cannot "$WORK/$kind" "$helper" 'a haystack')"
  done
  for helper in assert_output_grep refute_output_grep; do
    assert_eq "$kind grep: $helper fails when the search could not run" "PASS=0 FAIL=1" "$(cannot "$WORK/$kind" "$helper" "$WORK/hay.txt")"
  done
done
# …and with the real grep the same helpers still answer both ways
assert_eq "real grep: refute_grep passes on an absent needle" "PASS=1 FAIL=0" "$(cannot /nonexistent refute_grep 'a haystack')"
assert_eq "real grep: refute_grep fails on a present needle" "PASS=0 FAIL=1" "$(cannot /nonexistent refute_grep 'the needle')"
assert_eq "real grep: refute_output_grep passes on an absent needle" "PASS=1 FAIL=0" "$(cannot /nonexistent refute_output_grep "$WORK/hay.txt")"
assert_eq "real grep: assert_output_grep fails on an absent needle" "PASS=0 FAIL=1" "$(cannot /nonexistent assert_output_grep "$WORK/hay.txt")"
# …and under `set -e` a no-match and a failed search both reach the assertion, which counts them (#784, PR #793 review)
cat > "$WORK/errexit.sh" <<'ERREXIT'
set -eu
shopt -s inherit_errexit 2>/dev/null || :   # bash 4.4+: command substitutions inherit set -e, as under `set -o posix`
. "$1"
PATH="$2:$PATH"
"$3" "probe" "needle" "$4" >/dev/null 2>&1
printf 'PASS=%s FAIL=%s\n' "$PASS" "$FAIL"
ERREXIT
errexit() { bash "$WORK/errexit.sh" "$HERE/../../lib/assert-helpers.sh" "$@" 2>/dev/null; }
assert_eq "set -e: refute_grep passes on an absent needle" "PASS=1 FAIL=0" "$(errexit /nonexistent refute_grep 'a haystack')"
assert_eq "set -e: assert_grep fails on an absent needle and the shell goes on" "PASS=0 FAIL=1" "$(errexit /nonexistent assert_grep 'a haystack')"
assert_eq "set -e: refute_output_grep passes on an absent needle" "PASS=1 FAIL=0" "$(errexit /nonexistent refute_output_grep "$WORK/hay.txt")"
assert_eq "set -e: a search that fails is a failure and the shell goes on" "PASS=0 FAIL=1" "$(errexit "$WORK/broken" refute_grep 'a haystack')"

# 10. #487: every helper refuses a needle of several lines. grep reads it as several needles, one a line, and one of them is
#     enough to find it: a check of a text of three lines passed as soon as its first line was there.
cat > "$WORK/lines.sh" <<'LINES'
set -eu
. "$1"
"$2" "probe" "$3" "$4" > "$5" 2>&1
printf 'PASS=%s FAIL=%s\n' "$PASS" "$FAIL"
LINES
HAY=$'line one\nline two'; printf '%s\n' "$HAY" > "$WORK/two-lines.txt"
for helper in assert_grep assert_grep_re assert_output_grep refute_grep refute_grep_re refute_output_grep; do
  # the needle each of them used to pass on: one of its lines is there, none of them is there
  case "$helper" in assert_*) NEEDLE=$'line one\nnowhere' ;; *) NEEDLE=$'not here\nnowhere' ;; esac
  case "$helper" in *_output_*) IN="$WORK/two-lines.txt" ;; *) IN="$HAY" ;; esac
  assert_eq "$helper fails on a needle of two lines, also under set -e" "PASS=0 FAIL=1" \
    "$(bash "$WORK/lines.sh" "$HERE/../../lib/assert-helpers.sh" "$helper" "$NEEDLE" "$IN" "$WORK/said" 2>/dev/null)"
  assert_output_grep "… and says why" "the needle holds a newline" "$WORK/said"
done

print_summary "assert-helpers"
