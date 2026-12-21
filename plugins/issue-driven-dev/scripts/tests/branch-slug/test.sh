#!/usr/bin/env bash
# Test: the branch slug in `idd/<N>-<slug>` never ends in `-` (#388).
#
# WHY THIS EXISTS
#
# The slug is built by a pipeline that is written out three times — idd-all
# Phase 0.5, idd-all-chain's cluster branch, and references/pr-flow.md — and a
# fourth time as `slugify` in scripts/idd-worktree.sh. The three in the docs
# stripped a trailing `-` and THEN cut to 40 characters, so a cut that landed
# on a separator left a new one: #383's run made
# `idd/383-bug-type-meeting-issue-idd-all-idd-plan-`. Nothing ran those
# pipelines, so nothing saw it.
#
# Each pipeline is cut out of its file as written and run here on titles chosen
# so the 40th character falls on a separator, and the four are required to
# agree with one another.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# The `SLUG=$(printf … "$TITLE" | …)` statement of a file: from its first line to
# the first line that does not end in a backslash.
slug_stmt() { # file
  awk '
    !on && /SLUG=\$\(printf .*"\$TITLE"/ { on = 1 }
    on { print; if ($0 !~ /\\[[:space:]]*$/) exit }
  ' "$1"
}

SOURCES=(
  "idd-all:$PLUGIN/skills/idd-all/SKILL.md"
  "idd-all-chain:$PLUGIN/skills/idd-all-chain/SKILL.md"
  "pr-flow:$PLUGIN/references/pr-flow.md"
)

for entry in "${SOURCES[@]}"; do
  name="${entry%%:*}"; file="${entry#*:}"
  slug_stmt "$file" > "$TMP/$name.stmt"
  require "$name: the slug statement was found" test -s "$TMP/$name.stmt"
  assert_output_grep "$name: the statement is the whole pipeline (it has the cut)" "cut -c1-40" "$TMP/$name.stmt"
  { printf 'TITLE=$1\n'; cat "$TMP/$name.stmt"; printf '\nprintf "%%s" "$SLUG"\n'; } > "$TMP/$name.sh"
  require "$name: the statement parses" bash -n "$TMP/$name.sh"
  # `\|` in a basic regex is an alternation in GNU sed and a literal in BSD sed.
  refute_output_grep "$name: no GNU-only \\| in the pipeline" '\|' "$TMP/$name.stmt"
done

# slugify from the helper, for comparison (the function only, not the script).
{
  awk '/^slugify\(\) \{/ { on = 1 } on { print } on && /^\}/ { exit }' "$PLUGIN/scripts/idd-worktree.sh"
  printf 'slugify "$1"\n'
} > "$TMP/helper.sh"
require "helper: slugify was found in idd-worktree.sh" grep -q '^slugify() {' "$TMP/helper.sh"

slug() { bash "$TMP/$1.sh" "$2" 2>/dev/null; }

# title → expected slug. Each line of the first group is cut ON a separator.
check() { # label title expected
  local name got
  for name in idd-all idd-all-chain pr-flow helper; do
    got=$(slug "$name" "$2")
    assert_eq "$name: $1" "$3" "$got"
    case "$got" in
      *-) fail "$name: $1 — no trailing dash" "got [$got]" ;;
      -*) fail "$name: $1 — no leading dash" "got [$got]" ;;
      *--*) fail "$name: $1 — no doubled dash" "got [$got]" ;;
      *) pass "$name: $1 — clean edges" ;;
    esac
    [ "${#got}" -le 40 ] && pass "$name: $1 — at most 40 characters" \
      || fail "$name: $1 — at most 40 characters" "got ${#got}"
  done
}

# 39 characters, then a separator at position 40 (#383's title, as it ran).
check "the 40th character is a separator (#383)" \
  "bug: type meeting issue idd-all idd-plan never runs" \
  "bug-type-meeting-issue-idd-all-idd-plan"
# several separators in a row straddle the cut: collapsed first, so one is left to strip
check "a run of separators at the cut" \
  "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa -- :: bbb" \
  "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
# the cut lands in the middle of a word: nothing to strip, exactly 40 kept
check "the cut lands inside a word" \
  "abcdefghij abcdefghij abcdefghij abcdefghij abcdefghij" \
  "abcdefghij-abcdefghij-abcdefghij-abcdefg"
# short titles are untouched by the cut
check "a short title" "Fix login button race condition" "fix-login-button-race-condition"
check "punctuation at both ends" "  [bug] Fix: the thing!  " "bug-fix-the-thing"
check "upper case and digits" "IDD v2 Step 3.6 FAILS" "idd-v2-step-3-6-fails"
# exactly 40 characters ending in a letter stays whole
check "exactly 40 characters" \
  "abcdefghij abcdefghij abcdefghij abcdefg" \
  "abcdefghij-abcdefghij-abcdefghij-abcdefg"

print_summary "branch-slug"
exit $?
