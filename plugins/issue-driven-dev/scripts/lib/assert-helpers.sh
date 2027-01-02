#!/usr/bin/env bash
# assert-helpers.sh — shared assertion helpers for IDD test runners.
# (PsychQuant/issue-driven-development#156)
#
# Source this from a test runner:
#   . "$(dirname "${BASH_SOURCE[0]}")/../../lib/assert-helpers.sh"
# then use the assert_* / require / refute helpers, and call print_summary at
# the end (its exit code is the suite's pass/fail).
#
# Two assertion families, because the runners legitimately use both shapes:
#   - value-comparison : assert_eq / assert_exit         (idd-worktree style)
#   - command-success  : require / refute / assert_true  (check-closed style)
# plus the class-closing grep helpers (assert_grep / refute_grep) which bake in
# the `--` end-of-options separator so a `--`-prefixed needle can never be
# misparsed as a grep flag — the #154/#160 bug class, made unrepresentable.
#
# EVAL-CONTENT BAN (#188, detonated in #186 f4b): with the eval family
# (assert_true), never interpolate captured output into the eval string —
# output containing a literal $VAR (e.g. a script printing
# "$CLAUDE_PLUGIN_ROOT/...") gets RE-EXPANDED by eval and explodes under the
# runner's `set -u` (unbound variable → the assertion false-FAILs). Safe forms:
#   - write output to a file, then assert_output_grep / refute_output_grep
#   - or assert_grep "name" "$needle" "$captured"   (string haystack, no eval)
# assert_true is for command CONDITIONS you author, never for data you captured.
#
# Counters are module-level (PASS / FAIL / FAILURES); the sourcing runner does
# not declare them. `set -u`-safe.

PASS=0
FAIL=0
FAILURES=()

pass() { PASS=$((PASS + 1)); printf '  ✓ %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); FAILURES+=("$1"); printf '  ✗ %s\n     %s\n' "$1" "${2:-}"; }

# ── value-comparison family ──
assert_eq() { # name expected actual
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected [$2] got [$3]"; fi
}
assert_exit() { # name expected_code actual_code
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected exit $2 got $3"; fi
}

# ── command-success family ──
# require: the command MUST succeed (exit 0). refute: it MUST fail (non-zero).
# assert_true is kept as a backward-compatible alias of require (idd-worktree).
require()     { local n="$1"; shift; if "$@";      then pass "$n"; else fail "$n" "expected success: $*"; fi; }
refute()      { local n="$1"; shift; if "$@";      then fail "$n" "expected failure: $*"; else pass "$n"; fi; }
assert_true() { local n="$1"; shift; if eval "$@"; then pass "$n"; else fail "$n" "condition false: $*"; fi; }

# ── grep family (`--`-safe by construction — #156 closes the #154/#160 class) ──
# assert_grep   : haystack MUST contain needle (fixed-string).  refute_grep: MUST NOT.
# The `-- "$needle"` is the whole point: a needle like "--state closed" is matched
# as data, never parsed as an option. Pass the haystack as $3 (a string) — it is
# fed to grep on stdin, so no needle/haystack ever reaches the shell as an argv flag.
# The haystack reaches grep as a here-string, not through `printf … |` (#459):
# `grep -q` exits at the first match, and with a haystack larger than a pipe
# buffer the writer is then killed by SIGPIPE. Under `set -o pipefail` the
# pipeline returned 141, which read as "not found" — assert_grep failed on a
# needle that was there, and refute_grep PASSED on it. A here-string has no
# writer process, so the answer does not depend on size or on shell options.
#
# The answer is taken from what grep printed, not from its exit code alone (#784). A
# here-string that bash cannot create (its temporary file) gives status 1, the same as
# "no match", and grep's own read error (status 2) was read as "no match" too: refute_grep
# and refute_output_grep then PASSED without having looked. `grep -c` prints a count
# whenever it ran to the end, so: a count above 0 with status 0 is found, a count of 0
# with status 1 is not found, anything else is "the check could not run", and every
# helper fails on that.
_ah_grep() { # F|E needle [file] — haystack on stdin when no file → prints found | absent | error
  local n rc
  # The status is taken in a conditional: under `set -e` a bare `n=$(grep …)` that gives 1 would end the caller's
  # shell before any assertion ran.
  if [ "$#" -ge 3 ]; then
    if n=$(grep -c"$1" -- "$2" "$3" 2>/dev/null); then rc=0; else rc=$?; fi
  else
    if n=$(grep -c"$1" -- "$2" 2>/dev/null); then rc=0; else rc=$?; fi
  fi
  case "$rc:$n" in
    0:[1-9]*) echo found ;;
    1:0) echo absent ;;
    *) echo error ;;
  esac
}
# A needle is one line (#487). grep takes a pattern that holds a newline as several patterns,
# and one that matches is enough: assert_grep passed on a text of which only the first line was
# there. So every helper fails on such a needle. Compare a text of several lines as a whole:
#   assert_true "name" '[[ "$HAYSTACK" == *"$TEXT"* ]]'
_ah_one_line() { # name needle → 1, and a failure is counted, when the needle holds a newline
  case "$2" in
    *$'\n'*) fail "$1" "the needle holds a newline, and grep would look for any one of its lines: [$2]"; return 1 ;;
  esac
}
_ah_find() { # name kind(F|E) needle haystack want(found|absent) failure-text
  local got; _ah_one_line "$1" "$3" || return 0
  got=$(_ah_grep "$2" "$3" <<<"$4")
  if [ "$got" = "$5" ]; then pass "$1"
  elif [ "$got" = error ]; then fail "$1" "the search could not run (grep or the here-string failed): [$3]"
  else fail "$1" "$6: [$3]"; fi
}
assert_grep() { # name needle haystack
  _ah_find "$1" F "$2" "$3" found "needle not found"
}
refute_grep() { # name needle haystack
  _ah_find "$1" F "$2" "$3" absent "needle unexpectedly found"
}
# Regex variant when the needle is an ERE pattern (still `--`-safe for the pattern).
assert_grep_re() { # name ere_pattern haystack
  _ah_find "$1" E "$2" "$3" found "pattern not matched"
}
# The negative form. Worth having as a helper rather than an inline `! grep`,
# because a fixed-string refutation is the easiest assertion in this repo to get
# wrong: a payload that legitimately appears INSIDE a line makes `refute_grep`
# fail for a reason the test did not intend to check. Anchoring needs a regex.
refute_grep_re() { # name ere_pattern haystack
  _ah_find "$1" E "$2" "$3" absent "pattern unexpectedly matched"
}

# ── output-file grep family (#188 — the safe form for captured output) ──
# assert_output_grep : file MUST contain needle (fixed-string, `--`-safe).
# refute_output_grep : file MUST NOT contain needle.
# Reading via grep FILE (no eval, no interpolation) keeps literal $VAR content
# in the output inert. A missing/unreadable file FAILS loudly on both helpers —
# an unreadable capture is a broken test, never a silent pass.
assert_output_grep() { # name needle file
  if [ ! -r "$3" ]; then fail "$1" "output file missing/unreadable: $3"; return; fi
  _ah_one_line "$1" "$2" || return 0
  case "$(_ah_grep F "$2" "$3")" in
    found) pass "$1" ;;
    absent) fail "$1" "needle not found in $3: [$2]" ;;
    *) fail "$1" "the search of $3 could not run: [$2]" ;;
  esac
}
refute_output_grep() { # name needle file
  if [ ! -r "$3" ]; then fail "$1" "output file missing/unreadable: $3"; return; fi
  _ah_one_line "$1" "$2" || return 0
  case "$(_ah_grep F "$2" "$3")" in
    absent) pass "$1" ;;
    found) fail "$1" "needle unexpectedly found in $3: [$2]" ;;
    *) fail "$1" "the search of $3 could not run: [$2]" ;;
  esac
}

# ── filesystem family ──
assert_file_exists() { # name path
  if [ -e "$2" ]; then pass "$1"; else fail "$1" "missing: $2"; fi
}
assert_file_absent() { # name path
  if [ ! -e "$2" ]; then pass "$1"; else fail "$1" "should not exist: $2"; fi
}

# ── summary ── call at end of suite; exit code = 0 iff all passed.
print_summary() { # [suite-label]
  printf '\n─── %s ───\n' "${1:-Summary}"
  printf 'PASS: %s\nFAIL: %s\n' "$PASS" "$FAIL"
  if [ "$FAIL" -gt 0 ]; then
    printf 'Failed: %s\n' "${FAILURES[*]}"
    return 1
  fi
  return 0
}
