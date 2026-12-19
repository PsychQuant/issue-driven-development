#!/usr/bin/env bash
# spec-wrapper-renamed suite (#617) — the wrapper tells whoever writes a delta
# how a requirement is renamed so that Spectra applies it.
#
# With the names in backticks (`- FROM: \`### Requirement: old\``), Spectra 3.0.0
# validates the change and its archive then reports `renamed: 0`: the heading in
# the main spec stays, and nothing says so. The form that is applied has no
# backticks and puts TO, indented, under the FROM item. A MODIFIED entry for
# the same requirement in the same delta uses the old name under Spectra 3.0.0 and the new one under 3.1.0.
#
# This suite checks the text of the contract and of idd-all's own propose
# arguments. It does not run Spectra.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
REF="$PLUGIN/references/spec-wrapper.md"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
W=$(mktemp -d "${TMPDIR:-/tmp}/idd-swr.XXXXXX"); trap 'rm -rf "$W"' EXIT

echo "spec-wrapper-renamed: the contract's step 3"
awk '/^## 3\. /{f=1} /^## 4\. /{f=0} f' "$REF" > "$W/step3.md"
assert_true "step 3 is found" "[ -s '$W/step3.md' ]"
ITEM="$(awk '/^- 要替 requirement 改名時/{f=1; print; next} f && /^- /{exit} f && /^[^ ]/{exit} f {print}' "$W/step3.md")"
assert_grep "step 3 has an item on renaming a requirement" '## RENAMED Requirements' "$ITEM"
assert_grep "… it says the names carry no backticks" '不包反引號' "$ITEM"
assert_eq "… it shows the FROM item without backticks" 1 "$(printf '%s\n' "$ITEM" | grep -c '^  - FROM: ### Requirement: ')"
assert_eq "… and TO on the next line, indented under it" "    TO: ### Requirement: 新名" \
  "$(printf '%s\n' "$ITEM" | grep -A1 '^  - FROM: ### Requirement: ' | sed -n '2p')"
assert_grep "… it says what the backtick form does" 'renamed: 0' "$ITEM"
assert_grep "… and that MODIFIED uses the old name" 'MODIFIED 底下寫**舊名**' "$ITEM"
assert_grep "… or the new one, by version" '3.1.0 反過來，要寫**新名**' "$ITEM"
assert_grep "… with the Spectra version the behaviour was seen on" 'Spectra 3.0.0' "$ITEM"
assert_eq "the item sits in the list of what the propose args state" 1 \
  "$(awk '/並在 args 寫明：$/{f=1; next} f && /^- 要替 requirement 改名時/{n++} f && /^[^- ]/{f=0} END{print n+0}' "$W/step3.md")"

echo "spec-wrapper-renamed: idd-all's propose arguments, evaluated"
# The lines of Step 3b.3's block that build PROPOSE_ARGS, up to the call of the skill (which is not shell).
awk '/^#### Step 3b\.3: /{s=1} /^#### Step 3b\.4/{s=0} s && /^```bash$/{b=1; next} b && /^Skill\(/{exit} b && /^```$/{exit} b {print}' "$ALL" > "$W/args.sh"
assert_true "Step 3b.3 has a block that builds PROPOSE_ARGS" "grep -q '^PROPOSE_ARGS=' '$W/args.sh'"
for mode in attended unattended; do
  OUT="$(N=7 ISSUE_TITLE=t INTERACTION=$mode bash --norc --noprofile -c '. "$1"; printf "%s\n" "$PROPOSE_ARGS"' _ "$W/args.sh" 2>"$W/err")"
  assert_eq "$mode: the block runs without an error" "" "$(cat "$W/err")"
  assert_grep "$mode: the args give the FROM item" "'- FROM: ### Requirement: <old name>'" "$OUT"
  assert_grep "$mode: … and the TO line" "'TO: ### Requirement: <new name>'" "$OUT"
  assert_grep "$mode: … say neither is wrapped in backticks" 'Neither name is wrapped in backticks' "$OUT"
  assert_grep "$mode: … and which name MODIFIED uses" "uses the old name under Spectra 3.0.0 and the new name under 3.1.0" "$OUT"
  assert_grep "$mode: the Example rule is still there" 'Spec rules (#480' "$OUT"
done
assert_grep "unattended: the unattended directive still follows" 'UNATTENDED MODE' "$OUT"

print_summary "spec-wrapper-renamed"
