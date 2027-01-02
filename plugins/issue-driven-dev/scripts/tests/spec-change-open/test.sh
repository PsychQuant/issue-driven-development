#!/usr/bin/env bash
# Test: spec-change.py open-change / tasks — the two reads of Spectra's change list that the wrappers share.
#
# open-change (#500 item 10): "does this issue have an open change?" lived twice, line for line, in the contract's
#   step 3 and in idd-plan Step 2. One implementation; a list of the wrong shape is an error, not "no change".
# tasks (#658): spectra-propose ends by parking the change, so its tasks.md is not in the working tree when
#   idd-implement Step 2 reads it; the plan comment was rewritten with an empty list. tasks unparks first and
#   refuses to answer with no tasks.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
. "$PLUGIN/scripts/lib/version-under-test.sh"  # IDD_TEST_BIN: the Swift version (#744)
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1
RUN_ROOT="$(plugin_under_test "$PLUGIN" "$WORK")" || exit 1
SC="$RUN_ROOT/scripts/spec-change.py"
BIN="$WORK/bin"; mkdir -p "$BIN"
# A stand-in spectra. Lists come from $FAKE_ACTIVE / $FAKE_PARKED (JSON items) or, raw, from $FAKE_RAW /
# $FAKE_RAW_PARKED; $FAKE_FAIL names the call that fails (list | parked | unpark). `unpark NAME` moves
# $PARK_DIR/NAME into openspec/changes/ of the directory it is run in, and every call is logged with that directory.
cat > "$BIN/spectra" <<'SP'
#!/bin/sh
printf '%s|%s\n' "$(pwd -P)" "$*" >> "$CALL_LOG"
case "$1 $2" in
  "list --json") [ "${FAKE_FAIL:-}" = list ] && { echo "Not initialized" >&2; exit 1; }
    if [ "${FAKE_RAW+set}" = set ]; then printf '%s' "$FAKE_RAW"; else printf '{"changes": [%s]}' "${FAKE_ACTIVE:-}"; fi ;;
  "list --parked") [ "${FAKE_FAIL:-}" = parked ] && { echo boom >&2; exit 1; }
    if [ "${FAKE_RAW_PARKED+set}" = set ]; then printf '%s' "$FAKE_RAW_PARKED"; else printf '{"parked": [%s]}' "${FAKE_PARKED:-}"; fi ;;
  "unpark "*) [ "${FAKE_FAIL:-}" = unpark ] && { echo "cannot unpark" >&2; exit 1; }
    mkdir -p openspec/changes && mv "$PARK_DIR/$2" "openspec/changes/$2" ;;
  *) exit 1 ;;
esac
SP
chmod +x "$BIN/spectra"
export CALL_LOG="$WORK/calls.log" PARK_DIR="$WORK/parked"; mkdir -p "$PARK_DIR"
run() { : > "$CALL_LOG"; OUT=$(env PATH="$BIN:$PATH" "$@" 2>"$WORK/err"); RC=$?; }
f() { printf '%s' "$OUT" | jq -r "$1" 2>/dev/null; }

echo "spec-change open-change"
# spec-example: spec-on-every-issue / one lookup of the issue's open change
D="$WORK/plain"; mkdir -p "$D"; DP="$(cd "$D" && pwd -P)"
oc() { local n="$1"; shift; run "$@" python3 "$SC" open-change --cwd "$D" --issue "$n"; }
oc 7 FAKE_ACTIVE='{"name": "idd-7-x"}'
assert_exit "an active change: exit 0" 0 "$RC"; assert_eq "…status open" open "$(f .status)"; assert_eq "…its name" idd-7-x "$(f .change)"; assert_eq "…not parked" false "$(f .parked)"
assert_eq "…spectra ran in --cwd, the two list commands and nothing else" "$DP|list --json;$DP|list --parked --json" "$(paste -s -d ';' "$CALL_LOG")"
oc 7 FAKE_PARKED='{"name": "idd-7-x"}'
assert_eq "a parked change: open" open "$(f .status)"; assert_eq "…parked" true "$(f .parked)"
oc 7; assert_exit "nothing open: exit 0" 0 "$RC"; assert_eq "…status none" none "$(f .status)"
# #496 item 3 (decided in the fix round of PR #853, reversible): two open changes of one issue stop the lookup, naming both;
# until then the active one was taken
oc 7 FAKE_ACTIVE='{"name": "idd-7-a"}' FAKE_PARKED='{"name": "idd-7-b"}'; assert_eq "active and parked: an error that names both" "error|2" "$(f .status)|$RC"
assert_grep "… both names" "idd-7-a" "$(f .reason)"; assert_grep "…" "idd-7-b" "$(f .reason)"
oc 7 FAKE_ACTIVE='{"name": "idd-7-a"}, {"name": "idd-7-c"}'; assert_eq "two active ones: error" error "$(f .status)"
oc 7 FAKE_ACTIVE='{"name": "idd-70-x"}'; assert_eq "issue 7, only idd-70-x: none" none "$(f .status)"
oc 70 FAKE_ACTIVE='{"name": "idd-7-x"}'; assert_eq "issue 70, only idd-7-x: none" none "$(f .status)"
# spectra-scenario: spec-on-every-issue / a change of an issue with a title in Chinese is found again
oc 7 FAKE_ACTIVE='{"name": "idd-7-change"}'; assert_eq "idd-7-change, the name for a title without a slug (#935): found" "open|idd-7-change" "$(f .status)|$(f .change)"
oc 7 FAKE_ACTIVE='{"name": "idd-7"}'; assert_eq "… a bare idd-7 would not be: that is why the contract does not use it" none "$(f .status)"
assert_output_grep "… and the contract writes that name" '名稱寫 `idd-<N>-change`' "$PLUGIN/references/spec-wrapper.md"
for bad in FAKE_FAIL=list FAKE_FAIL=parked "FAKE_RAW=not json" "FAKE_RAW_PARKED=not json" 'FAKE_RAW=[]' 'FAKE_RAW={"changes": {}}' \
           'FAKE_RAW={"items": []}' 'FAKE_RAW={"changes": ["idd-7-x"]}' 'FAKE_RAW={"changes": [{"name": 7}]}' 'FAKE_RAW_PARKED={"parked": null}'; do
  oc 7 "$bad" FAKE_ACTIVE='{"name": "idd-7-x"}'
  assert_exit "$bad: exit 2" 2 "$RC"; assert_eq "…status error, not none and not a name" "error|" "$(f '.status + "|" + (.change // "")')"
done
: > "$WORK/all.log"
for n in abc '#7' '.*' 07 0; do
  run FAKE_ACTIVE='{"name": "idd-7-x"}' python3 "$SC" open-change --cwd "$D" --issue "$n"; cat "$CALL_LOG" >> "$WORK/all.log"
  assert_exit "issue '$n' is an error" 2 "$RC"; assert_eq "…status error" error "$(f .status)"
done
run FAKE_ACTIVE='{"name": "idd-7-x"}' python3 "$SC" open-change --cwd "$D" --issue ""; cat "$CALL_LOG" >> "$WORK/all.log"
refute "an empty issue number is refused" test "$RC" = 0
assert_eq "…and no list command runs for any of them" "" "$(cat "$WORK/all.log")"
: > "$CALL_LOG"; OUT=$(env PATH="/usr/bin:/bin" python3 "$SC" open-change --cwd "$D" --issue 7 2>/dev/null); RC=$?
assert_exit "no Spectra command on PATH: exit 2" 2 "$RC"; assert_eq "…status error" error "$(f .status)"

echo "spec-change tasks"
# spec-example: spec-on-every-issue / the tasks of a change are read after it is unparked
R="$WORK/repo"; mkdir -p "$R"; git_fixture_init "$R" -b main; git -C "$R" commit -q --allow-empty -m base
TOP="$(cd "$R" && pwd -P)"
mk() { mkdir -p "$1"; printf '%b' "$2" > "$1/tasks.md"; }
tk() { local name="$1"; shift; run "$@" python3 "$SC" tasks --cwd "$R" --change "$name"; }
TASKS='## 1. Tests\n\n- [ ] 1.1 write the test\n- [x] 1.2 see it fail\n\n## 2. Code\n\n  - [ ] 2.1 change the code\nnot a task\n'
mk "$R/openspec/changes/idd-7-x" "$TASKS"
tk idd-7-x
assert_exit "a change in the working tree: exit 0" 0 "$RC"; assert_eq "…status ok" ok "$(f .status)"; assert_eq "…not unparked" false "$(f .unparked)"
assert_eq "…the tasks in file order, checkbox removed" "1.1 write the test|1.2 see it fail|2.1 change the code" "$(f '.tasks | join("|")')"
assert_eq "…only the parked list was asked" "$TOP|list --parked --json" "$(paste -s -d ';' "$CALL_LOG")"
mk "$PARK_DIR/idd-7-p" "$TASKS"
tk idd-7-p FAKE_PARKED='{"name": "idd-7-p"}'
assert_exit "a parked change: exit 0" 0 "$RC"; assert_eq "…unparked" true "$(f .unparked)"
assert_eq "…its tasks are read after the unpark" 3 "$(f '.tasks | length')"
assert_eq "…unpark ran at the top of the repository" "$TOP|list --parked --json;$TOP|unpark idd-7-p" "$(paste -s -d ';' "$CALL_LOG")"
require "…and the change is in the working tree now" test -f "$R/openspec/changes/idd-7-p/tasks.md"
mk "$PARK_DIR/idd-7-q" "$TASKS"
tk idd-7-q FAKE_PARKED='{"name": "idd-7-q"}' FAKE_FAIL=unpark
assert_exit "the unpark fails: exit 1" 1 "$RC"; assert_eq "…status stop" stop "$(f .status)"; assert_eq "…no tasks in the answer" null "$(f .tasks)"
tk idd-7-gone
assert_exit "no tasks.md and not parked: exit 1" 1 "$RC"; assert_eq "…status stop" stop "$(f .status)"
mk "$R/openspec/changes/idd-7-empty" '## 1. Tests\n\nnothing yet\n'
tk idd-7-empty
assert_exit "a tasks.md without a task: exit 1" 1 "$RC"; assert_grep "…the reason says so" "no task" "$(f .reason)"
mkdir -p "$R/openspec/changes/idd-7-link"; ln -s ../idd-7-x/tasks.md "$R/openspec/changes/idd-7-link/tasks.md"
tk idd-7-link; assert_exit "tasks.md is a symbolic link: exit 1" 1 "$RC"
tk idd-7-x FAKE_FAIL=parked; assert_exit "the parked list cannot be read: exit 1" 1 "$RC"; assert_eq "…status stop" stop "$(f .status)"
tk idd-7-x 'FAKE_RAW_PARKED={"parked": {}}'; assert_exit "the parked list has the wrong shape: exit 1" 1 "$RC"
tk '../idd-7-x'; refute "a name that is not a change name is refused" test "$RC" = 0
printf 'spec_dir: docs/sp\n' > "$R/.spectra.yaml"; mk "$R/docs/sp/changes/idd-7-y" '- [ ] 1.1 other dir\n'
tk idd-7-y; assert_eq "the spec directory of .spectra.yaml is read" "1.1 other dir" "$(f '.tasks[0]')"
rm "$R/.spectra.yaml"

echo "spec-change tasks: the wrappers call it (#658)"
IMPL="$PLUGIN/skills/idd-implement/SKILL.md"; REF="$PLUGIN/references/spec-wrapper.md"
awk '/^### Step 2: /{f=1} /^### Step 2\.5: /{f=0} f' "$IMPL" > "$WORK/s2.md"
assert_output_grep "idd-implement Step 2 reads the tasks through the helper" 'spec-change.py" tasks --cwd "$CWD" --change' "$WORK/s2.md"
assert_output_grep "…and on any other answer it neither rewrites nor posts" '不改也不貼留言' "$WORK/s2.md"
READ_AT=$(grep -n -F 'spec-change.py" tasks' "$WORK/s2.md" | sed -n '1s/:.*//p'); WRITE_AT=$(grep -n -F '把那則留言的清單改成這個 change 的 tasks' "$WORK/s2.md" | sed -n '1s/:.*//p')
require "…the read comes before the rule that rewrites the plan's list" test "${READ_AT:-999}" -lt "${WRITE_AT:-0}"
awk '/^## 3\. /{f=1} /^## 4\. /{f=0} f' "$REF" > "$WORK/step3.md"
assert_output_grep "the contract's step 3 says a proposed change is parked and names the helper" 'spec-change.py" tasks --cwd "$CWD" --change' "$WORK/step3.md"
assert_output_grep "…and that tasks.md is readable only after the unpark" 'unpark 之後才讀得到' "$WORK/step3.md"

echo "spec-change plan: an approved plan is detected (#500)"
# spec-example: spec-on-every-issue / idd-implement detects an approved plan
pc() { # heading, Spec plan value, [association], [--spec-change NAME] → OUT, RC
  local assoc="${3:-OWNER}"; printf '[{"author_association":"%s","body":"%s\\n\\n**Spec plan**: %s\\n"}]' "$assoc" "$1" "$2" > "$WORK/pc.json"
  shift 2; [ $# -gt 0 ] && shift
  OUT=$(python3 "$SC" plan --comments "$WORK/pc.json" "$@" 2>"$WORK/err"); RC=$?
}
pc '## Implementation Plan (Plan tier)' 'change idd-7-x'
assert_exit "an approved Plan-tier plan: exit 0" 0 "$RC"; assert_eq "…approved_plan is true" true "$(f .approved_plan)"; assert_eq "…the form is still read" "change|idd-7-x" "$(f '.form + "|" + .change')"
pc '## Implementation Plan (Plan tier)' 'no behaviour change (a)'; assert_eq "an approved plan that declares no behaviour change: true" true "$(f .approved_plan)"
pc '## Implementation Plan (Plan tier)' 'third-party clone'; assert_eq "an approved plan in a third-party clone: true" true "$(f .approved_plan)"
pc '## Implementation Plan (Plan tier)' 'proposed (change idd-7-x)'; assert_eq "a Plan-tier plan still proposed (not approved): false" false "$(f .approved_plan)"
pc '## Implementation Plan' 'change idd-7-x'; assert_eq "idd-implement's own plan: false" false "$(f .approved_plan)"
pc '## Implementation Plan (Plan tier) draft' 'change idd-7-x'; assert_eq "another heading that starts the same way: false" false "$(f .approved_plan)"
pc '## Implementation Plan (Plan tier)' 'change idd-7-x' NONE; assert_eq "a Plan-tier plan by an account without write access: false" false "$(f .approved_plan)"
pc '## Implementation Plan (Plan tier)' 'bogus'; assert_exit "an invalid plan line: exit 1" 1 "$RC"; assert_eq "…approved_plan false" false "$(f .approved_plan)"
printf '[]' > "$WORK/pc.json"; OUT=$(python3 "$SC" plan --comments "$WORK/pc.json"); assert_eq "no plan at all: false" false "$(f .approved_plan)"
# #918: a run went on with the plan because nobody answered: the plan to go by, and no person approved it
pc '## Implementation Plan (Plan tier)' 'change idd-7-x'; assert_eq "a person approved: unanswered is false" false "$(f .unanswered)"
pc '## Implementation Plan (Plan tier)' 'change idd-7-x\n**Approval**: nobody answered' OWNER --spec-change idd-7-x
assert_eq "nobody answered: the plan is still the one to go by, and the answer says that nobody approved it" "0 change true true" "$RC $(f '.form + " " + (.approved_plan | tostring) + " " + (.unanswered | tostring)')"
pc '## Implementation Plan (Plan tier)' 'change idd-7-x\n```\n**Approval**: nobody answered\n```'; assert_eq "… not when the line is quoted in a code block" false "$(f .unanswered)"
assert_output_grep "idd-plan writes that very line" '`**Approval**: nobody answered`' "$PLUGIN/skills/idd-plan/SKILL.md"
pc '## Implementation Plan (Plan tier)' 'change idd-7-x' OWNER --spec-change idd-7-x
assert_exit "--spec-change with the name of the plan line: exit 0" 0 "$RC"; assert_eq "…no mismatch reported" "" "$(f .reason)"
pc '## Implementation Plan (Plan tier)' 'change idd-7-x' OWNER --spec-change idd-7-y
assert_exit "--spec-change with another name: exit 1" 1 "$RC"; assert_grep "…the reason names both" "idd-7-y" "$(f .reason)"; assert_eq "…the form is mismatch" mismatch "$(f .form)"
pc '## Implementation Plan (Plan tier)' 'no behaviour change (a)' OWNER --spec-change idd-7-x
assert_exit "--spec-change but the plan declares no behaviour change: exit 1" 1 "$RC"; assert_eq "…mismatch" mismatch "$(f .form)"
pc '## Implementation Plan (Plan tier)' 'change idd-7-x' OWNER --spec-change 'Not A Name'; refute "--spec-change with a value that is not a change name is refused" test "$RC" = 0

echo "spec-change plan: the heading of the comment it read (#510)"
# spectra-scenario: spec-on-every-issue / an outsider posts a newer plan / the heading the plan reader names
pc '## Implementation Plan (Plan tier)' 'change idd-7-x'; assert_eq "an approved plan" '## Implementation Plan (Plan tier)' "$(f .heading)"
pc '  \n\n## Implementation Plan (fix round 2)  ' 'change idd-7-fix2'; assert_eq "blank lines before it, spaces after it" '## Implementation Plan (fix round 2)' "$(f .heading)"
pc '## Implementation Plan' 'bogus'; assert_eq "also when the plan line is invalid" '## Implementation Plan' "$(f .heading)"
printf '[{"author_association":"OWNER","body":"## Implementation Plan (Plan tier)\\n\\n**Spec plan**: change idd-7-x"},{"author_association":"NONE","body":"## Implementation Plan\\n\\n**Spec plan**: change idd-7-y"},{"author_association":"OWNER","body":"## Spec tasks (change idd-7-x)"}]' > "$WORK/pc.json"
OUT=$(python3 "$SC" plan --comments "$WORK/pc.json"); assert_eq "a newer plan by an outsider and the Spec tasks comment are not the one" '## Implementation Plan (Plan tier)' "$(f .heading)"
printf '[]' > "$WORK/pc.json"; OUT=$(python3 "$SC" plan --comments "$WORK/pc.json"); assert_eq "no plan: empty" "" "$(f .heading)"
assert_eq "… and no comment id" "null" "$(f .comment_id)"
# PR #853 review: a run that goes on edits the plan comment by its id, the one the reader chose, not by its heading
printf '[{"id": 11, "author_association":"OWNER","body":"## Implementation Plan\\n\\n**Spec plan**: change idd-7-x"},{"id": 12, "author_association":"OWNER","body":"## Implementation Plan\\n\\n**Spec plan**: change idd-7-x"},{"id": 13, "author_association":"NONE","body":"## Implementation Plan\\n\\n**Spec plan**: change idd-7-y"}]' > "$WORK/pc.json"
OUT=$(python3 "$SC" plan --comments "$WORK/pc.json"); assert_eq "two plans with one heading: the id of the newest by a writer" 12 "$(f .comment_id)"
assert_output_grep "idd-implement edits the comment of that id" '`comment_id`' "$WORK/s2.md"

echo "spec-change: the wrappers after #500"
PLAN_SK="$PLUGIN/skills/idd-plan/SKILL.md"; ALL_SK="$PLUGIN/skills/idd-all/SKILL.md"
assert_output_grep "idd-implement Step 2 detects the approved plan with the helper" '"approved_plan": true' "$WORK/s2.md"
assert_output_grep "…and decides by the heading that the helper prints where the tasks go (#510)" '看上面那段印的 `heading`' "$WORK/s2.md"
assert_output_grep "…and hands --spec-change to it" 'plan --comments "$C_JSON" ${SPEC_CHANGE:+--spec-change} ${SPEC_CHANGE:+"$SPEC_CHANGE"}' "$WORK/s2.md"
assert_grep "idd-implement's argument-hint lists --spec-change" '[--spec-change <name>]' "$(sed -n '/^argument-hint:/p' "$IMPL")"
awk '/^### Step 0\.6: /{f=1} /^### Step 1: /{f=0} f' "$IMPL" > "$WORK/s06.md"
assert_output_grep "a stop at contract step 3 gives back the branch and the lock (item 6)" '還沒有 commit 的 branch' "$WORK/s06.md"
assert_output_grep "…releasing the lock with the id of the acquire" 'idd-tree-lock.sh" release' "$WORK/s06.md"
assert_output_grep "Step 2.5's Plan row says when the question was asked (item 9)" 'attended、直接呼叫、沒有開著的 change 時已在 Step 0.6' "$IMPL"
refute_output_grep "idd-plan no longer says the lookup is a second copy of the contract's lines" '逐行比對兩處' "$PLAN_SK"
assert_output_grep "idd-plan's lookup goes through open-change" 'spec-change.py" open-change' "$PLAN_SK"
assert_output_grep "the contract's step 3 goes through open-change" 'spec-change.py" open-change' "$WORK/step3.md"
assert_output_grep "idd-all says what it does when /idd-plan is aborted or step 3 stops (item 5)" '只有這兩種，不得依性質相似類推' "$ALL_SK"
assert_output_grep "…naming the stop line of step 3" '→ spec step 3: stop:' "$ALL_SK"

print_summary "spec-change-open"
