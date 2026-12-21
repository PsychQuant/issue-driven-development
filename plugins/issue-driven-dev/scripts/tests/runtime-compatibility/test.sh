#!/usr/bin/env bash
# runtime-compatibility suite (#201; written when the change was archived, #482) — the documents that say Claude Code is
# the canonical runtime, and that another runtime marks what it cannot do.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
CC="$PLUGIN/references/claude-code-tools.md"; CX="$PLUGIN/references/codex-tools.md"
heads() { sed -n 's/^## //p' "$1"; }

echo "runtime-compatibility: the mappings"
# spectra-scenario: runtime-compatibility-guidance / maintainer reviews runtime compatibility
assert_true "both references exist" "[ -s '$CC' ] && [ -s '$CX' ]"
assert_eq "they name the same tool contracts, in the same order" "$(heads "$CC")" "$(heads "$CX")"
assert_eq "every contract of the Codex mapping says what is degraded or unavailable" "$(heads "$CX" | wc -l | tr -d ' ')" "$(grep -c '^Degraded or unavailable:' "$CX")"
# spec-example: runtime-compatibility-guidance / structured user choice is unavailable
ASK="$(sed -n '/^## AskUserQuestion/,/^## EnterPlanMode/p' "$CX")"
assert_grep "a choice without AskUserQuestion is marked degraded" "Degraded or unavailable:" "$ASK"
assert_grep "Claude Code stays the reference" "canonical" "$(sed -n '1,6p' "$CX")"

echo "runtime-compatibility: one tree of skills"
# spectra-scenario: runtime-compatibility-guidance / Codex support needs tool interpretation
assert_true "there is no skills-codex tree" "[ ! -e '$PLUGIN/skills-codex' ]"

echo "runtime-compatibility: the README"
# spec-example: runtime-compatibility-guidance / README points to compatibility references
RT="$(sed -n '/^## Runtime support/,/^### /p' "$PLUGIN/README.md")"
assert_grep "Claude Code is the canonical runtime" "canonical runtime" "$RT"
assert_grep "the skills are shared" 'shared `skills/` tree' "$RT"
assert_grep "loading them is not parity" "does not imply full runtime parity" "$RT"
for r in claude-code-tools codex-tools; do assert_grep "it links $r" "(references/$r.md)" "$RT"; done
print_summary runtime-compatibility
