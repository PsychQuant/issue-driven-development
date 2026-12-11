#!/usr/bin/env bash
# Test: no skill says "unattended → skip the IC_R011 follow-up filing" without
# the condition the canonical reference attaches to it (#367).
#
# WHY THIS EXISTS
#
# references/ic-r011-checkpoint.md §5.4 says an unattended run applies
# implicit (a) skip only when a bypass is ALSO set (`AI_LOW_BAR_ISSUE_FILING=false`);
# without one it files by default. idd-diagnose restated that from memory as
# "unattended mode falls back to implicit (a) skip per §5.4". A /idd-all batch
# took the sentence at its word: four Diagnosis comments recorded
# "Sister Concerns Filed: (none — unattended mode, implicit skip per IC_R011
# §5.4)" with no bypass set, and real sister concerns went unfiled until a
# verify lens read the reference.
#
# A rule restated in a skill has to carry the reference's condition. This suite
# reads every sentence of the skills that puts "unattended" next to "implicit
# (a) skip" and requires the bypass to be named in that sentence.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

REF="$PLUGIN/references/ic-r011-checkpoint.md"
TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# Sentences under $1 that restate the unattended skip without naming a bypass.
# Sentence by sentence, not line by line: a skill paragraph is one long line,
# and the sentence of #367 sat on a line that named the bypass for a DIFFERENT
# clause. A sentence ends at `;`, `；`, `。` or `. `.
unconditioned() { # dir
  grep -rhE --include='*.md' 'implicit \(a\) skip|implicit skip' "$1" 2>/dev/null \
    | sed -e 's/;/\n/g' -e 's/；/\n/g' -e 's/。/\n/g' -e 's/\. /\n/g' \
    | grep -E 'implicit \(a\) skip|implicit skip' \
    | grep -iE 'unattended' \
    | grep -viE 'AI_LOW_BAR_ISSUE_FILING=false|# Disable IC_R011|bypass' || true
}

echo "A. the canonical reference still says what this suite holds the skills to"
SEC=$(awk '/^### 5\.4 /{on=1; print; next} on && /^### /{exit} on' "$REF")
require "§5.4 exists in ic-r011-checkpoint.md" test -n "$SEC"
assert_grep "§5.4: the skip needs unattended AND the bypass" "AND \`AI_LOW_BAR_ISSUE_FILING=false\`" "$SEC"
assert_grep "§5.4: unattended without the bypass files by default" "Default file path proceeds" "$SEC"

echo "B. no skill restates the skip without the condition"
HITS=$(unconditioned "$PLUGIN/skills")
assert_eq "every 'unattended … implicit (a) skip' sentence in skills/ names the bypass" "" "$HITS"

echo "C. idd-diagnose, the sentence of #367"
PARA=$(grep -m1 '^\*\*Default behavior (v2.72.0+)\*\*' "$PLUGIN/skills/idd-diagnose/SKILL.md")
require "idd-diagnose has its 'Default behavior (v2.72.0+)' paragraph" test -n "$PARA"
refute_grep "it no longer says unattended mode falls back to skip, full stop" "unattended mode falls back to implicit (a) skip per §5.4." "$PARA"
assert_grep "it says unattended alone does not skip" "Unattended mode by itself does not skip" "$PARA"
assert_grep "it says an unattended run files by default" "files by default" "$PARA"
assert_grep "it gives the audit line of §5.4 verbatim" \
  "Skipped (unattended mode + AI_LOW_BAR_ISSUE_FILING=false → implicit (a) skip)" "$PARA"
assert_grep "…which is the reference's own line" \
  "Skipped (unattended mode + AI_LOW_BAR_ISSUE_FILING=false → implicit (a) skip)" "$(cat "$REF")"

echo "D. the scan sees the sentence it exists to stop"
mkdir -p "$TMP/skills/x"
printf '%s\n' 'Legacy ask preserved only under `AI_LOW_BAR_ISSUE_FILING=false` (per §5 escape hatches);unattended mode falls back to implicit (a) skip per §5.4.' > "$TMP/skills/x/SKILL.md"
assert_eq "the old sentence is reported" "1" "$(unconditioned "$TMP/skills" | grep -c .)"
printf '%s\n' 'Unattended and AI_LOW_BAR_ISSUE_FILING=false: implicit (a) skip.' > "$TMP/skills/x/SKILL.md"
assert_eq "a sentence that names the bypass is not reported" "" "$(unconditioned "$TMP/skills")"

print_summary
