#!/usr/bin/env bash
# open-corrections — scripts/open-corrections.py and idd-close Step 3.7 (#377): the proposals of a
# `### Proposed Corrections` table that nobody dealt with are listed when the issue is closed.
#
# The table stands in a comment that is not edited afterwards, so its state is read from what came later: the marker of
# a correction in the target, an errata comment, or a line that declines it.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
W=$(mktemp -d "${TMPDIR:-/tmp}/open-corrections-XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT
SCRIPT="$PLUGIN/scripts/open-corrections.py"
SK="$PLUGIN/skills"

# --- a stand-in for gh: `gh api <path>` answers from $W/fx; a list is one page ------------------------------------
cat > "$W/gh" <<'STUB'
#!/usr/bin/env bash
[ "$1" = api ] || { echo "unexpected gh call: $*" >&2; exit 1; }
p="${2%%\?*}"; f="$FX/$(printf '%s' "$p" | tr '/' '_')"
[ -f "$f" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
cat "$f"
STUB
chmod 755 "$W/gh" || exit 1
export FX="$W/fx"
reset() { rm -rf "$FX"; mkdir -p "$FX"; echo '[]' > "$FX/repos_o_r_issues_5_comments"; issue 'text' OWNER; }
issue() { python3 -c 'import json,sys; print(json.dumps({"number": 5, "body": sys.argv[1], "author_association": sys.argv[2]}))' "$1" "$2" > "$FX/repos_o_r_issues_5"; }
add() { # comment id, time, association, body [, issue or pull request number]
  python3 - "$FX/repos_o_r_issues_${5:-5}_comments" "$1" "$2" "$3" "$4" "${5:-5}" <<'PY'
import json, os, sys
path, cid, at, assoc, body, n = sys.argv[1:]
items = json.load(open(path)) if os.path.exists(path) else []
items.append({"id": int(cid), "created_at": at, "author_association": assoc, "body": body,
              "html_url": f"https://github.com/o/r/issues/{n}#issuecomment-{cid}"})
json.dump(items, open(path, "w"))
PY
}
table() { # "target | section" rows → a report with the table
  printf '## Verify: #5\n\n### Proposed Corrections\n| # | Target | Section | 錯在哪 | Command |\n|---|--------|---------|--------|---------|\n'
  local i=0 r; for r in "$@"; do i=$((i + 1)); printf '| %s | %s | wrong file | `/idd-edit x` |\n' "$i" "$r"; done; }
mark() { printf '<!-- idd:edit mode="correct" backup-id="%s" date="2026-10-02" -->' "$1"; }
ask() { OUT=$(IDD_GH_BIN="$W/gh" python3 -I "$SCRIPT" --repo o/r --issue 5 2>"$W/err"); RC=$?; }
T1=2026-10-01T10:00:00Z T2=2026-10-02T10:00:00Z T3=2026-10-03T10:00:00Z
DIAG=$'## Diagnosis\n\n### Root Cause\nin a.py\n\n### Strategy\n- [ ] one\n'

echo "the states of a proposal"
# spectra-scenario: in-place-correction / an issue is closed with a correction nobody applied / the state of a proposed correction
reset; add 10 $T1 OWNER "$DIAG"; ask
assert_eq "no table: one line, exit 0" "0:proposed corrections of #5: none" "$RC:$OUT"
add 11 $T2 OWNER "$(table 'comment:10 | ### Root Cause')"; ask
assert_grep "a proposal nothing followed is open" "proposed corrections of #5: 1 — 0 applied, 0 declined, 1 open, 0 not known" "$OUT"
assert_grep "... named by its target, its section and the comment it is in" \
  "  - open: comment:10 ### Root Cause (proposed: https://github.com/o/r/issues/5#issuecomment-11)" "$OUT"
refute_grep "... and no other text of the table is printed" "wrong file" "$OUT"
state() { # body of comment 10 → the counts for a proposal on its ### Root Cause
  reset; add 10 $T1 "${2:-OWNER}" "$1"; add 11 $T2 OWNER "$(table "comment:10 | ${3-### Root Cause}")"; ask; printf '%s\n' "$OUT" | sed -n '1s/.* — //p'; }
APPLIED="1 applied, 0 declined, 0 open, 0 not known"; OPEN="0 applied, 0 declined, 1 open, 0 not known"
with() { printf '## Diagnosis\n\n### Root Cause\nin b.py\n\n%s\n\n### Strategy\n- [ ] one\n\n%s\n' "$1" "${2-}"; }
AFTER=$(mark comment-10-20261002T110000Z); BEFORE=$(mark comment-10-20261002T090000Z)
assert_eq "the section holds the marker of a later correction → applied" "$APPLIED" "$(state "$(with "$AFTER")")"
assert_eq "... of a second one in the same second too" "$APPLIED" "$(state "$(with "$(mark comment-10-20261002T110000Z-2)")")"
assert_eq "a marker from before the proposal does not count" "$OPEN" "$(state "$(with "$BEFORE")")"
assert_eq "a marker in another section does not count" "$OPEN" "$(state "$(with '' "$AFTER")")"
assert_eq "a proposal for the whole comment: a marker anywhere in it counts" "$APPLIED" "$(state "$(with '' "$AFTER")" OWNER '（整則）')"
assert_eq "a marker in a code fence does not count" "$OPEN" "$(state "$(with $'```\n'"$AFTER"$'\n```')")"
assert_eq "a marker in a comment by an account that cannot write does not count" "$OPEN" "$(state "$(with "$AFTER")" NONE)"
assert_eq "CRLF line ends" "$APPLIED" "$(state "$(with "$AFTER" | sed $'s/$/\r/')")"

then_() { reset; add 10 $T1 OWNER "$DIAG"; add 11 $T2 OWNER "$(table 'comment:10 | ### Root Cause')"; add 12 "$2" "${3:-OWNER}" "$1"; ask; printf '%s\n' "$OUT" | sed -n '1s/.* — //p'; }
ERRATA=$'## ⚠️ Errata\n\nx\n\n<!-- idd:comment type=errata date=2026-10-03 target-comment=10 -->'
assert_eq "an errata comment for the target, posted later → applied" "$APPLIED" "$(then_ "$ERRATA" $T3)"
assert_eq "... for another comment: open" "$OPEN" "$(then_ "${ERRATA/=10/=100}" $T3)"
assert_eq "... by an account that cannot write: open" "$OPEN" "$(then_ "$ERRATA" $T3 NONE)"
NO='- 不採用：comment:10 ### Root Cause — the text is right'
assert_eq "a later line that declines it → declined" "0 applied, 1 declined, 0 open, 0 not known" "$(then_ "$NO" $T3)"
assert_eq "... of another section: open" "$OPEN" "$(then_ '- 不採用：comment:10 ### Strategy — x' $T3)"
assert_eq "... without the section: open" "$OPEN" "$(then_ '- 不採用：comment:10 — x' $T3)"
assert_eq "... by an account that cannot write: open" "$OPEN" "$(then_ "$NO" $T3 NONE)"
assert_eq "... from before the proposal: open" "$OPEN" "$(then_ "$NO" $T1)"

reset; add 11 $T2 OWNER "$(table 'issue:5 | ## Expected' 'issue:6 | ## Expected' 'comment:999 | ### X' 'the body | ## Y')"
issue $'## Expected\nright\n\n'"$(mark issue-5-body-20261002T110000Z)" OWNER; ask
assert_grep "the issue's own body is read; what is not on this issue, and a row without a target, are not known" \
  "4 — 1 applied, 0 declined, 0 open, 3 not known" "$OUT"
assert_grep "... and are listed" "  - not known: issue:6 ## Expected (proposed: " "$OUT"
assert_grep "... the row without a target too" "  - not known: a row without a target (proposed: " "$OUT"

echo "which tables count"
reset; add 10 $T1 OWNER "$DIAG"; add 11 $T2 NONE "$(table 'comment:10 | ### Root Cause')"; ask
assert_eq "a table by an account that cannot write is not a proposal" "proposed corrections of #5: none" "$OUT"
reset; add 10 $T1 OWNER "$DIAG"; add 11 $T2 OWNER "$(printf '```\n%s\n```\n\n### Findings\n| 1 | comment:10 | ### Root Cause | x | y |' "$(table 'comment:10 | ### Root Cause')")"; ask
assert_eq "a table in a code fence or below another heading is not one" "proposed corrections of #5: none" "$OUT"
reset; add 10 $T1 OWNER "$DIAG"; add 11 $T2 OWNER "$(table 'comment:10 | ### Root Cause' '`comment:10` | `### Strategy`')"; add 12 $T3 MEMBER "$(table 'comment:10 | ### Root Cause')"; ask
assert_grep "the same target and section listed again is one proposal, the newest" "2 — 0 applied, 0 declined, 2 open, 0 not known" "$OUT"
assert_grep "... named by the later comment" "### Root Cause (proposed: https://github.com/o/r/issues/5#issuecomment-12)" "$OUT"
# a report on a pull request, which the issue points at
reset; add 10 $T1 OWNER "$DIAG"; add 11 $T2 OWNER $'## Verify (via PR #7)\n\nsee there'; add 70 $T2 OWNER "$(table 'comment:10 | ### Root Cause')" 7; ask
assert_grep "the report on the pull request the issue points at is read" "1 — 0 applied, 0 declined, 1 open, 0 not known" "$OUT"
rm -f "$FX/repos_o_r_issues_7_comments"; ask
assert_grep "... and when it cannot be read, that is said" "  - (the comments of pull request #7 could not be read)" "$OUT"

echo "what cannot be read"
reset; rm -f "$FX/repos_o_r_issues_5_comments"; ask
assert_grep "the comments cannot be read: a note, not 'none'" "note: the proposed corrections of #5 could not be read (" "$OUT"
assert_eq "... exit 0: the close goes on" 0 "$RC"
for a in "" "--repo o/r" "--repo o/r --issue x" "--repo o/r --issue 0" "--repo o --issue 5" "--issue 5 --repo o/r"; do
  # shellcheck disable=SC2086
  U=$(python3 -I "$SCRIPT" $a 2>/dev/null); assert_eq "usage: '$a' → exit 2, nothing on stdout" "2:" "$?:$U"
done

echo "idd-close Step 3.7"
awk '/^# <<< open-corrections$/{f=0} f{print} /^# >>> open-corrections$/{f=1}' "$SK/idd-close/SKILL.md" > "$W/block.sh"
require "the block is in the skill" test -s "$W/block.sh"
reset; add 10 $T1 OWNER "$DIAG"; add 11 $T2 OWNER "$(table 'comment:10 | ### Root Cause')"
OUT=$(CLAUDE_PLUGIN_ROOT="$PLUGIN" IDD_GH_BIN="$W/gh" bash "$W/block.sh" 2>&1); RC=$?
assert_eq "as written, without this close's values, it stops" 1 "$RC"
sed -e "s|'<N>'|'5'|" -e "s|'<OWNER/REPO>'|'o/r'|" "$W/block.sh" > "$W/filled.sh"
for sh in bash "zsh -f"; do
  command -v "${sh%% *}" >/dev/null 2>&1 || { echo "  - no ${sh%% *} here, not run"; continue; }
  OUT=$(CLAUDE_PLUGIN_ROOT="$PLUGIN" IDD_GH_BIN="$W/gh" $sh "$W/filled.sh" 2>&1); RC=$?
  assert_grep "$sh: filled in, it lists the open one" "  - open: comment:10 ### Root Cause" "$OUT"
done
mkdir -p "$W/none/scripts"; ln -s "$PLUGIN/scripts/block-values.py" "$W/none/scripts/block-values.py"
OUT=$(CLAUDE_PLUGIN_ROOT="$W/none" bash "$W/filled.sh" 2>/dev/null)
assert_eq "without the helper: a note" "note: the proposed corrections of #5 could not be read (the helper did not run)" "$OUT"
assert_output_grep "the step is in the task list" 'TaskCreate(name="open_corrections"' "$SK/idd-close/SKILL.md"
S37=$(sed -n '/^### Step 3.7: /,/^### Step 4: /p' "$SK/idd-close/SKILL.md")
assert_grep "the step gives the line the helper reads as declined" '- 不採用：<target> <section> — <理由>' "$S37"
assert_grep "the step asks nothing and stops nothing" "不問人、不擋結案" "$S37"

echo "the two rules beside it"
# spectra-scenario: issue-write-back / A listed correction is applied after the close
R=$(sed -n '/^## 什麼算改變/,/^## 三類分流/p' "$PLUGIN/rules/issue-write-back.md")
assert_grep "a listed correction is applied to a closed issue without a reopen" "不 reopen" "$R"
assert_grep "... with a comment that says so" "/idd-comment #N --type note" "$R"
# spectra-scenario: issue-write-back / The implementer took another way
IC=$(sed -n '/^## Implementation Complete/,/^EOF/p' "$SK/idd-implement/SKILL.md")
assert_grep "the Implementation Complete has the line" "**與 Strategy 不同之處**：" "$IC"
print_summary "open-corrections (#377)"
