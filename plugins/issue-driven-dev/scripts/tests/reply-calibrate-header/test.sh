#!/usr/bin/env bash
# reply-calibrate-header suite (#476) — idd-comment --type=reply reads the
# header that perspective-writer's calibrate mode returns.
#
# From perspective-writer 4.13.0 the header can carry `disclosures=<kinds>`
# next to `status=`. R4 read only `status=`, so `status=person` with
# disclosures was taken as fully calibrated and the user was told nothing.
#
# The reading is a fixed bash block in skills/idd-comment/SKILL.md, between
# the lines `# PW_HEADER_PARSE_BEGIN` and `# PW_HEADER_PARSE_END`. This suite
# lifts that block and runs it on headers, so the check is on the text a run
# executes, and then reads the wording around it.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
SKILL="$HERE/../../../skills/idd-comment/SKILL.md"
W=$(mktemp -d "${TMPDIR:-/tmp}/idd-pwh.XXXXXX"); trap 'rm -rf "$W"' EXIT

sed -n '/^# PW_HEADER_PARSE_BEGIN$/,/^# PW_HEADER_PARSE_END$/p' "$SKILL" > "$W/block.sh"
echo "reply-calibrate-header: the block"
assert_true "the skill carries the block between its two marker lines" "[ \"\$(wc -l < '$W/block.sh')\" -ge 5 ]"
if [ ! -s "$W/block.sh" ]; then
  fail "the block is missing, so no header can be read"
  print_summary reply-calibrate-header
  exit 1
fi
require "the block is valid bash" bash -n "$W/block.sh"

read_header() { # shell header — the one line the block prints
  PW_HEADER="$2" "$1" "$W/block.sh" 2>&1
}
row() { # name header expected-status expected-disclosures
  assert_eq "$1" "→ calibrate header: status=$3 disclosures=$4" "$(read_header bash "$2")"
}

echo "reply-calibrate-header: status and disclosures"
row "status=person alone"                      '<!-- pw:calibrate v1 status=person -->'  person  none
row "status=generic alone"                     '<!-- pw:calibrate v1 status=generic -->' generic none
row "two spaces before the closer"             '<!-- pw:calibrate v1 status=person  -->' person  none
row "status=person with one disclosure"        '<!-- pw:calibrate v1 status=person disclosures=include-unresolved -->' person include-unresolved
row "status=generic with a disclosure"         '<!-- pw:calibrate v1 status=generic disclosures=import-stale -->' generic import-stale
row "all four kinds"                           '<!-- pw:calibrate v1 status=person disclosures=include-unresolved,include-nested,import-stale,redirect-unresolved -->' person import-stale,include-nested,include-unresolved,redirect-unresolved
row "a kind named twice is listed once"        '<!-- pw:calibrate v1 status=person disclosures=import-stale,import-stale -->' person import-stale
row "disclosures before status"                '<!-- pw:calibrate v1 disclosures=include-nested status=person -->' person include-nested
row "an empty disclosures value is no disclosure" '<!-- pw:calibrate v1 status=person disclosures= -->' person none

echo "reply-calibrate-header: what is not understood"
row "an unknown attribute is ignored"          '<!-- pw:calibrate v1 status=person future=1 -->' person none
row "… also between the two that are read"     '<!-- pw:calibrate v1 status=person x=y disclosures=import-stale z -->' person import-stale
row "a kind outside the closed set is reported as other, not printed" '<!-- pw:calibrate v1 status=person disclosures=include-nested,weird-kind -->' person include-nested,other
OUT="$(read_header bash '<!-- pw:calibrate v1 status=person disclosures=/Users/someone/rules.md -->')"
refute_grep "a path written as a kind is not echoed" '/Users/someone' "$OUT"
assert_grep "… it is reported as other" 'disclosures=other' "$OUT"

echo "reply-calibrate-header: not a header"
row "the first line is prose"                  'Hi Sam,' unread none
row "empty first line"                         '' unread none
row "another version of the header is not read" '<!-- pw:calibrate v2 status=person -->' unread none
row "a header inside a longer line is not read" 'note <!-- pw:calibrate v1 status=person -->' unread none
assert_eq "PW_HEADER not set at all" "→ calibrate header: status=unread disclosures=none" "$(env -u PW_HEADER bash "$W/block.sh" 2>&1)"

echo "reply-calibrate-header: the version that is compared with the floor"
awk '/^MIN_PW_CONTRACT=/{f=1} f&&/^else$/{print "fi"; exit} f' "$SKILL" > "$W/pick.sh"
PW=perspective-writer; CACHE=".claude/plugins/cache/$PW/$PW"
pick() { # home [IDD_PLUGIN_DIRS] → the reason, or ok
  HOME="$1" IDD_PLUGIN_DIRS="${2:-}" CLAUDE_PLUGIN_ROOT="$HERE/../../.." CALIBRATED=yes PW_REASON=ok bash -c '. "$1"; printf "%s %s" "$CALIBRATED" "$PW_REASON"' _ "$W/pick.sh" 2>/dev/null; }
plugin_at() { mkdir -p "$1/.claude-plugin"; printf '{"name":"%s"%s}' "$PW" "${2:+,\"version\":\"$2\"}" > "$1/.claude-plugin/plugin.json"; }
# spec-example: superpowers-integration / where a plugin's files and version are read
for v in 4.9.0 4.13.1 4.2.0; do plugin_at "$W/home/$CACHE/$v"; done
plugin_at "$W/old/$CACHE/4.9.0"; plugin_at "$W/decl/new" 4.13.0; plugin_at "$W/decl/old" 4.12.9; plugin_at "$W/decl/bare"; mkdir -p "$W/none"
assert_eq "the newest version in the cache counts, not the last one by name" "yes ok" "$(pick "$W/home")"
assert_eq "only an old version in the cache" "no too-old" "$(pick "$W/old")"
assert_eq "not installed" "no absent" "$(pick "$W/none")"
assert_eq "declared, new enough, and not in the cache" "yes ok" "$(pick "$W/none" "$W/decl/new")"
assert_eq "declared and old: the cache is not asked" "no too-old" "$(pick "$W/home" "$W/decl/old")"
assert_eq "declared without a version: said as it is, not as too old" "no version-unknown" "$(pick "$W/none" "$W/decl/bare")"
assert_eq "declared directories without this plugin: the cache" "yes ok" "$(pick "$W/home" "$W/none")"

echo "reply-calibrate-header: the same under zsh"
if command -v zsh >/dev/null 2>&1; then
  assert_eq "zsh: status=person with two disclosures" "→ calibrate header: status=person disclosures=import-stale,include-nested" \
    "$(read_header zsh '<!-- pw:calibrate v1 status=person disclosures=include-nested,import-stale -->')"
  assert_eq "zsh: unknown attribute and unknown kind" "→ calibrate header: status=generic disclosures=other" \
    "$(read_header zsh '<!-- pw:calibrate v1 status=generic future=1 disclosures=weird -->')"
  assert_eq "zsh: not a header" "→ calibrate header: status=unread disclosures=none" "$(read_header zsh 'Hi Sam,')"
else
  echo "  - SKIP zsh is not installed: the three zsh rows were not run"
fi

echo "reply-calibrate-header: the wording around the block"
R4="$(sed -n '/^\*\*R4 — perspective-writer soft integration/,/^\*\*R5 /p' "$SKILL")"
[ -n "$R4" ] || R4="$(cat "$SKILL")"
assert_grep "the floor is 4.13.0 in the code"          'MIN_PW_CONTRACT=4.13.0' "$R4"
refute_grep "… and 4.2.0 is no longer assigned"        'MIN_PW_CONTRACT=4.2.0' "$R4"
assert_grep "the notice names the new floor"           '版本低於 4.13.0' "$R4"
assert_grep "the table has a row for disclosures"      '| `disclosures=` 有值（不論 status，#476） |' "$R4"
assert_grep "the row says the user must be told"       '部分對象規則沒有照原樣套用' "$R4"
assert_grep "… and where to see which file"            '直接跑 perspective-writer 可以看到是哪個檔' "$R4"
assert_grep "below the floor a missing attribute is not read as nothing to disclose" '不是「沒有東西要揭露」' "$R4"
assert_grep "a too-old version still degrades instead of refusing" '照常 post — **不拒絕**' "$R4"

print_summary reply-calibrate-header
