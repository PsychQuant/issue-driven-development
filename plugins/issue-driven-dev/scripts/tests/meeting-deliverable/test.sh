#!/usr/bin/env bash
# test.sh — #386: a `## Meeting Plan` only counts when a trusted account wrote it.
#
# Two halves:
#   1. scripts/meeting-deliverable.py — the selector /idd-close's meeting gate
#      runs. Real input, real output.
#   2. The three skills that read `## Meeting Plan` (idd-close, idd-update,
#      idd-list) say the author rule. Those are prose, so the check is on wording.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
SCRIPT="$PLUGIN_ROOT/scripts/meeting-deliverable.py"
CLOSE="$PLUGIN_ROOT/skills/idd-close/SKILL.md"
UPDATE="$PLUGIN_ROOT/skills/idd-update/SKILL.md"
LIST="$PLUGIN_ROOT/skills/idd-list/SKILL.md"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

assert_file_exists "meeting-deliverable.py exists" "$SCRIPT"

# run <name> <json> : writes $TMP/<name>.{json,out,err}, sets RC
run() {
    printf '%s' "$2" > "$TMP/$1.json"
    python3 "$SCRIPT" --comments-file "$TMP/$1.json" > "$TMP/$1.out" 2> "$TMP/$1.err"
    RC=$?
}
# get <name> <python expression over d>
get() {
    python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$TMP/$1.out" "$2" 2>/dev/null
}

PLAN_REAL='## Meeting Plan: Issue #9\n\n### Phase C\n- [ ] book the room'
PLAN_EMPTY='## Meeting Plan\n\n### Phase C\n(nothing)'

# ── 1. The case in the issue: a later outside comment must not replace the plan ──
run outsider '[
 {"id": 1, "author_association": "MEMBER", "created_at": "2026-10-01T00:00:00Z", "user": {"login": "maintainer"}, "body": "'"$PLAN_REAL"'"},
 {"id": 2, "author_association": "NONE",   "created_at": "2026-10-02T00:00:00Z", "user": {"login": "drive-by"},   "body": "'"$PLAN_EMPTY"'"}
]'
assert_eq "outsider posts later: exit 0" 0 "$RC"
assert_eq "outsider posts later: the member's plan is chosen" "1" "$(get outsider 'd["comment_id"]')"
assert_eq "outsider posts later: source is meeting-plan" "meeting-plan" "$(get outsider 'd["source"]')"
assert_eq "outsider posts later: one Meeting Plan is counted as ignored" "1" "$(get outsider 'd["ignored_untrusted"]["meeting_plan"]')"
assert_output_grep "outsider posts later: stderr says a comment was ignored" "ignored 1" "$TMP/outsider.err"
assert_eq "outsider posts later: the body is the member's" "True" "$(get outsider '"book the room" in d["body"]')"
assert_eq "outsider posts later: the author is reported" "maintainer" "$(get outsider 'd["author"]')"

# ── 2. Every trusted association counts; the others do not ──
for assoc in OWNER MEMBER COLLABORATOR; do
    run "t-$assoc" '[{"id": 7, "author_association": "'"$assoc"'", "created_at": "2026-10-01T00:00:00Z", "body": "'"$PLAN_REAL"'"}]'
    assert_eq "$assoc is trusted: exit 0" 0 "$RC"
    assert_eq "$assoc is trusted: chosen" "7" "$(get "t-$assoc" 'd["comment_id"]')"
done
for assoc in CONTRIBUTOR FIRST_TIME_CONTRIBUTOR FIRST_TIMER MANNEQUIN NONE; do
    run "u-$assoc" '[{"id": 7, "author_association": "'"$assoc"'", "created_at": "2026-10-01T00:00:00Z", "body": "'"$PLAN_REAL"'"}]'
    assert_eq "$assoc is not trusted: exit 3" 3 "$RC"
    assert_eq "$assoc is not trusted: source none" "none" "$(get "u-$assoc" 'd["source"]')"
    assert_eq "$assoc is not trusted: no comment id" "None" "$(get "u-$assoc" 'd["comment_id"]')"
done
run noassoc '[{"id": 7, "created_at": "2026-10-01T00:00:00Z", "body": "'"$PLAN_REAL"'"}]'
assert_eq "no association field: not trusted, exit 3" 3 "$RC"

# ── 3. Recency among trusted plans, and the Strategy fallback ──
run two '[
 {"id": 5, "author_association": "OWNER", "created_at": "2026-10-03T00:00:00Z", "body": "## Meeting Plan: round 2\n- [ ] b"},
 {"id": 4, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## Meeting Plan: round 1\n- [ ] a"}
]'
assert_eq "two trusted plans: the later one by time, not by position" "5" "$(get two 'd["comment_id"]')"

run sametime '[
 {"id": 4, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## Meeting Plan: a"},
 {"id": 5, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## Meeting Plan: b"}
]'
assert_eq "same time: the one listed last" "5" "$(get sametime 'd["comment_id"]')"

run planwins '[
 {"id": 1, "author_association": "MEMBER", "created_at": "2026-10-01T00:00:00Z", "body": "## Meeting Plan\n- [ ] a"},
 {"id": 2, "author_association": "MEMBER", "created_at": "2026-10-05T00:00:00Z", "body": "## Diagnosis\n\n### Strategy (meeting deliberation)\n- [ ] b"}
]'
assert_eq "a plan and a later Strategy: the plan is the deliverable" "1" "$(get planwins 'd["comment_id"]')"

run fallback '[
 {"id": 1, "author_association": "MEMBER", "created_at": "2026-10-01T00:00:00Z", "body": "## Diagnosis\n\n### Strategy (meeting deliberation)\n- [ ] b"},
 {"id": 2, "author_association": "NONE",   "created_at": "2026-10-02T00:00:00Z", "body": "## Meeting Plan\n\n### Phase C\n"}
]'
assert_eq "only an outsider's plan: falls back to the trusted Strategy" "1" "$(get fallback 'd["comment_id"]')"
assert_eq "only an outsider's plan: source is strategy" "strategy" "$(get fallback 'd["source"]')"
assert_eq "only an outsider's plan: exit 0" 0 "$RC"

run stratout '[
 {"id": 1, "author_association": "NONE", "created_at": "2026-10-01T00:00:00Z", "body": "### Strategy (meeting deliberation)\n- [x] done"}
]'
assert_eq "only an outsider's Strategy: exit 3" 3 "$RC"
assert_eq "only an outsider's Strategy: counted" "1" "$(get stratout 'd["ignored_untrusted"]["strategy"]')"

run nothing '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## Diagnosis\nplain"}]'
assert_eq "no deliverable at all: exit 3" 3 "$RC"
assert_eq "no deliverable at all: nothing ignored" "0" "$(get nothing 'd["ignored_untrusted"]["meeting_plan"]')"
assert_eq "no deliverable at all: stderr is empty" "" "$(cat "$TMP/nothing.err")"

run empty '[]'
assert_eq "no comments: exit 3" 3 "$RC"

# ── 4. What counts as the heading ──
run quoted '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "As the template says:\n> ## Meeting Plan\n> - [ ] x"}]'
assert_eq "a quoted heading is not a plan" 3 "$RC"
run fenced '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "Template:\n```\n## Meeting Plan\n- [ ] x\n```\nend"}]'
assert_eq "a fenced heading is not a plan" 3 "$RC"
run afterfence '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "```\ncode\n```\n## Meeting Plan: Issue #3\n- [ ] x"}]'
assert_eq "a heading after a closed fence is a plan" 0 "$RC"
run marker '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "<!-- idd:comment type=plan -->\n## Meeting Plan: Issue #3\n- [ ] x"}]'
assert_eq "a heading under a marker line is a plan" 0 "$RC"
run prefix '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## Meeting Planning notes"}]'
assert_eq "prefix match is kept, as the gate has always had it" 0 "$RC"
run other '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## Implementation Plan\n- [ ] x"}]'
assert_eq "an Implementation Plan is not a Meeting Plan" 3 "$RC"

# ── 5. Input shapes ──
printf '%s' '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## Meeting Plan\n- [ ] a"}][{"id": 2, "author_association": "OWNER", "created_at": "2026-10-02T00:00:00Z", "body": "## Meeting Plan\n- [ ] b"}]' > "$TMP/pages.json"
python3 "$SCRIPT" --comments-file "$TMP/pages.json" > "$TMP/pages.out" 2>/dev/null; RC=$?
assert_eq "concatenated pages (gh api --paginate): exit 0" 0 "$RC"
assert_eq "concatenated pages: the plan on the second page is seen" "2" "$(get pages 'd["comment_id"]')"

run slurped '[[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## Meeting Plan\n- [ ] a"}], [{"id": 2, "author_association": "OWNER", "created_at": "2026-10-02T00:00:00Z", "body": "## Meeting Plan\n- [ ] b"}]]'
assert_eq "array of pages: the later plan" "2" "$(get slurped 'd["comment_id"]')"

run graphql '[
 {"id": "IC_a", "authorAssociation": "MEMBER", "createdAt": "2026-10-01T00:00:00Z", "author": {"login": "m"}, "body": "## Meeting Plan\n- [ ] a"},
 {"id": "IC_b", "authorAssociation": "NONE",   "createdAt": "2026-10-02T00:00:00Z", "author": {"login": "x"}, "body": "## Meeting Plan\n"}
]'
assert_eq "gh issue view field names: the member's plan" "IC_a" "$(get graphql 'd["comment_id"]')"
assert_eq "gh issue view field names: the author is read" "m" "$(get graphql 'd["author"]')"

run nullbody '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": null}, {"id": 2, "author_association": "OWNER", "created_at": "2026-10-02T00:00:00Z", "body": "## Meeting Plan\n- [ ] b"}]'
assert_eq "a comment without a body is skipped, not fatal" "2" "$(get nullbody 'd["comment_id"]')"

run unicode '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## Meeting Plan: 議程\n- [ ] 訂會議室"}]'
assert_eq "non-ASCII body comes back as written" "True" "$(get unicode '"訂會議室" in d["body"]')"

# ── 6. Bad input never looks like "no deliverable" or like success ──
printf 'not json' > "$TMP/bad.json"
python3 "$SCRIPT" --comments-file "$TMP/bad.json" > "$TMP/bad.out" 2> "$TMP/bad.err"; RC=$?
assert_eq "not JSON: exit 65" 65 "$RC"
assert_eq "not JSON: nothing on stdout" "" "$(cat "$TMP/bad.out")"
printf '{"message": "Not Found"}' > "$TMP/obj.json"
python3 "$SCRIPT" --comments-file "$TMP/obj.json" > /dev/null 2>&1; RC=$?
assert_eq "an API error object: exit 65" 65 "$RC"
: > "$TMP/zero.json"
python3 "$SCRIPT" --comments-file "$TMP/zero.json" > /dev/null 2>&1; RC=$?
assert_eq "an empty file: exit 65" 65 "$RC"
python3 "$SCRIPT" --comments-file "$TMP/does-not-exist.json" > /dev/null 2>&1; RC=$?
assert_eq "a missing file: exit 65" 65 "$RC"
python3 "$SCRIPT" > /dev/null 2>&1; RC=$?
assert_eq "no arguments: exit 64" 64 "$RC"
printf '[1, 2]' > "$TMP/nums.json"
python3 "$SCRIPT" --comments-file "$TMP/nums.json" > /dev/null 2>&1; RC=$?
assert_eq "an array of non-comments: exit 65" 65 "$RC"

# ── 7. The three skills say the rule ──
C="$(cat "$CLOSE" 2>/dev/null || echo "")"
U="$(cat "$UPDATE" 2>/dev/null || echo "")"
L="$(cat "$LIST" 2>/dev/null || echo "")"

assert_grep "close: the Meeting Plan source names the trusted associations" "**由 OWNER / MEMBER / COLLABORATOR 寫的**、**heading 以 \`## Meeting Plan\` 開頭**" "$C"
assert_grep "close: the Strategy fallback names them too" "同樣**由 OWNER / MEMBER / COLLABORATOR 寫的**、**heading 以 \`### Strategy (meeting deliberation)\` 開頭**" "$C"
assert_grep "close: the gate runs the selector from the plugin root" 'python3 "${CLAUDE_PLUGIN_ROOT}/scripts/meeting-deliverable.py" --comments-file "$MEETING_COMMENTS"' "$C"
assert_grep "close: comments are fetched page by page" 'gh api "repos/$GITHUB_REPO/issues/$NUMBER/comments" --paginate > "$MEETING_COMMENTS"' "$C"
assert_grep "close: a failed read blocks the close" "回報讀取失敗；不退回用眼睛挑" "$C"
assert_grep "close: exit 3 blocks the close" "沒有受信任帳號寫的 deliverable" "$C"
assert_grep "close: an outsider's plan is never patched" "也**不會**被 PATCH" "$C"

assert_grep "update: the phase table says the Meeting Plan row has an author rule" "Meeting Plan 那一列只算作者是 OWNER / MEMBER / COLLABORATOR 的 comment（#386，見下）" "$U"
assert_grep "update: an untrusted Meeting Plan is skipped" "也**不算** Meeting Plan" "$U"
assert_grep "update: Step 1 says where the association comes from" "\`comments\` 的每一則都帶 \`authorAssociation\`" "$U"
assert_grep "update: a missing association is treated as untrusted" "當成不受信任" "$U"

assert_grep "list: the heading fallback carries the author rule" "\`## Meeting Plan\` → \`planning\`（#383）（只算 \`authorAssociation\` 是 OWNER / MEMBER / COLLABORATOR 的 comment，其他帳號貼的 \`## Meeting Plan\` 跳過，#386）" "$L"

# ── the heading as models write it (#295), and fences of other lengths ──
n=0
for h in '## Meeting plan' '## 🎯 Meeting Plan: Issue #9' '### MEETING PLAN' '##   Meeting Plan'; do n=$((n + 1))
    run "drift-$n" '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "### Strategy (meeting deliberation)\nold"},
 {"id": 2, "author_association": "OWNER", "created_at": "2026-10-02T00:00:00Z", "body": "'"$h"'\n\n- [ ] real item"}]'
    assert_eq "'$h' is the Meeting Plan, not the older Strategy" "meeting-plan 2" "$(get "drift-$n" 'd["source"]+" "+str(d["comment_id"])')"
done
run long-fence '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## Meeting Plan\n- [ ] a"},
 {"id": 2, "author_association": "OWNER", "created_at": "2026-10-02T00:00:00Z", "body": "````\n```\n## Meeting Plan\n```\n````"}]'
assert_eq "a template inside a longer fence is not a plan" "1" "$(get long-fence 'd["comment_id"]')"
run prose '[{"id": 1, "author_association": "OWNER", "created_at": "2026-10-01T00:00:00Z", "body": "## About the Meeting Plan\nx"}]'
assert_eq "a heading that only mentions it is not a plan" "none" "$(get prose 'd["source"]')"
assert_output_grep "idd-list reads the author of the comments it fetches again" 'authorAssociation: .author_association' "$LIST"

# ── #457: /idd-plan stops on a trusted Meeting Plan that is still in force, not on the phase word ──
# The block of idd-plan Step 1, cut out of the skill and run as written, with a stand-in for gh. An `## Implementation Plan`
# of a stranger makes idd-update write `planning` as well, so the phase says nothing about a Meeting Plan.
PLAN_SKILL="$PLUGIN_ROOT/skills/idd-plan/SKILL.md"
awk '/^```bash$/ { buf = ""; on = 1; next }
     on && /^```$/ { if (index(buf, "meeting-deliverable.py")) { printf "%s", buf; exit } on = 0; next }
     on { buf = buf $0 "\n" }' "$PLAN_SKILL" | sed -e "s|'<N>'|'9'|" -e "s|'<OWNER/REPO>'|'o/r'|" > "$TMP/plan-check.sh"
require "idd-plan: the block that looks for a Meeting Plan was found" test -s "$TMP/plan-check.sh"
mkdir -p "$TMP/bin"
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
[ "$*" = "api repos/o/r/issues/9/comments --paginate" ] || { echo "gh: unexpected: $*" >&2; exit 1; }
cat "$GH_COMMENTS"; exit "${GH_RC:-0}"
STUB
chmod +x "$TMP/bin/gh"
c() { # id, association, body → one comment, a day later for each id
  printf '{"id": %s, "author_association": "%s", "created_at": "2026-10-0%sT00:00:00Z", "user": {"login": "u%s"}, "body": "%s"}' "$1" "$2" "$1" "$1" "$3"; }
asked() { # comments → exit code, and the id the block names
  printf '[%s]' "$1" > "$TMP/c.json"
  OUT=$(PATH="$TMP/bin:$PATH" GH_COMMENTS="$TMP/c.json" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" "$SH" "$TMP/plan-check.sh" 2> "$TMP/plan-check.err"); RC=$?
  echo "$RC $(printf '%s' "$OUT" | sed -n 's/.*comment \([0-9]*\).*/\1/p')"; }
D="$(c 1 OWNER '## Diagnosis\n\n### Type\nmeeting')"
for SH in bash zsh; do
  command -v "$SH" > /dev/null 2>&1 || { echo "SKIP: $SH is not installed" >&2; continue; }
  # spectra-scenario: skill-entry-points / A meeting has an Implementation Plan of a stranger / what stops a second Meeting Plan
  assert_eq "$SH, idd-plan: a stranger's Implementation Plan does not stop it" "0 " "$(asked "$D,$(c 2 NONE '## Implementation Plan\n- x')")"
  assert_eq "$SH, idd-plan: … nor a member's: it is no Meeting Plan" "0 " "$(asked "$D,$(c 2 MEMBER '## Implementation Plan\n- x')")"
  assert_eq "$SH, idd-plan: a stranger's Meeting Plan does not stop it" "0 " "$(asked "$D,$(c 2 NONE "$PLAN_REAL")")"
  assert_eq "$SH, idd-plan: a trusted Meeting Plan does, and is named" "3 2" "$(asked "$D,$(c 2 MEMBER "$PLAN_REAL")")"
  assert_eq "$SH, idd-plan: … aborted since: it does not" "0 " "$(asked "$D,$(c 2 MEMBER "$PLAN_REAL"),$(c 3 OWNER '## Plan Aborted\nx')")"
  assert_eq "$SH, idd-plan: … a stranger cannot abort it" "3 2" "$(asked "$D,$(c 2 MEMBER "$PLAN_REAL"),$(c 3 NONE '## Plan Aborted\nx')")"
  assert_eq "$SH, idd-plan: a new plan after the abort does" "3 4" "$(asked "$D,$(c 2 MEMBER "$PLAN_REAL"),$(c 3 OWNER '## Plan Aborted\nx'),$(c 4 OWNER "$PLAN_REAL")")"
  assert_eq "$SH, idd-plan: only the Strategy of the Diagnosis: it does not" "0 " "$(asked "$(c 1 OWNER '### Strategy (meeting deliberation)\n- [ ] x')")"
  export GH_RC=1; assert_eq "$SH, idd-plan: the comments cannot be read: it stops, no answer" "1 " "$(asked "$D")"; unset GH_RC
  assert_eq "$SH, idd-plan: what was read is no list of comments: the same" "1 " "$(asked '1')"
done
MEETING=$(grep -F '| `TYPE=meeting` · `VEXIT=0` |' "$PLAN_SKILL")
refute_grep "idd-plan: the phase that idd-update prints does not decide" '它印的 phase 是 `planning`' "$MEETING"
run aborted "[$(c 2 MEMBER "$PLAN_REAL"),$(c 3 OWNER '## Plan Aborted\nx')]"
assert_eq "the close gate: an abort is reported, the choice is as before" "0 2 True" "$RC $(get aborted 'str(d["comment_id"])+" "+str(d["plan_aborted"])')"

print_summary "meeting-deliverable"
