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

echo "runtime-compatibility: the install commands (#967)"
MANIFEST="$PLUGIN/.claude-plugin/plugin.json"
TEXTS=("$PLUGIN/../../README.md" "$PLUGIN/README.md" "$PLUGIN/skills" "$PLUGIN/references" "$PLUGIN/scripts")
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
# spectra-scenario: runtime-compatibility-guidance / a reader runs an install command from the text / the hint for a missing dependency
OUT="$(python3 "$HERE/install-commands.py" hints "$MANIFEST" "${TEXTS[@]}")"
assert_eq "each names the marketplace of plugin.json" "" "$(printf '%s\n' "$OUT" | sed '$d')"
assert_true "… and there are commands to read" "[ '$(printf '%s\n' "$OUT" | sed -n '$s/^checked //p')' -ge 3 ]"
printf 'Install: claude plugin install parallel-ai-agents@psychquant-claude-plugins\n' > "$W/hint.md"
assert_grep "a wrong marketplace is reported" "parallel-ai-agents@psychquant-claude-plugins, plugin.json says parallel-ai-agents" \
  "$(python3 "$HERE/install-commands.py" hints "$MANIFEST" "$W/hint.md")"
printf 'Install: claude plugin install codex-pro@codex-pro\n' > "$W/hint.md"
assert_grep "a marketplace that the command does not add is reported" "codex-pro@codex-pro, the command does not add the marketplace" \
  "$(python3 "$HERE/install-commands.py" hints "$MANIFEST" "$W/hint.md")"
# spectra-scenario: runtime-compatibility-guidance / a reader runs an install command from the text / the blocks that install the plugin
OUT="$(python3 "$HERE/install-commands.py" blocks "$MANIFEST" "${TEXTS[@]}")"
assert_eq "each block adds every marketplace first" "" "$(printf '%s\n' "$OUT" | sed '$d')"
assert_true "… and there are blocks to read" "[ '$(printf '%s\n' "$OUT" | sed -n '$s/^checked //p')' -ge 4 ]"
{ echo '```bash'; echo 'claude plugin marketplace add anthropics/claude-plugins-official   # Anthropic'
  echo 'claude plugin marketplace add PsychQuant/codex-pro'; echo '# claude plugin marketplace add PsychQuant/issue-driven-development'
  echo 'claude plugin install issue-driven-dev@issue-driven-development'; echo 'claude plugin marketplace add PsychQuant/parallel-ai-agents'; echo '```'; } > "$W/block.md"
assert_eq "a marketplace that is commented out, or added after the install, is reported" \
  "$W/block.md: the block does not add issue-driven-development"$'\n'"$W/block.md: the block does not add parallel-ai-agents" \
  "$(python3 "$HERE/install-commands.py" blocks "$MANIFEST" "$W/block.md" | sed '$d')"
print_summary runtime-compatibility
