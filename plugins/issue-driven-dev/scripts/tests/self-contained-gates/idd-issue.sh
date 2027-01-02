# Sourced by test.sh once per shell ($sh). Before #414, run as written:
#   idd-issue Step 0.6    GITHUB_REPO was empty and the level was never printed: every write went out at a guess
#   idd-issue Step 1      no pasted image was staged; the plugin a source needs was not looked for
#   idd-issue Step 3.B    the three checks of --parent, --blocked-by and --bundle-mode all passed: each looks at a flag
#   idd-issue Step 3.5    a new label could not be read back: the function was in another block
#   idd-issue Stage 4.5   no arm of the decision ran; "abort" called a function of another block and then said that the
#                         run log was written
I="$SK/idd-issue/SKILL.md"; fill() { new_shell "$sh" "$TMP/work" "$FILL_REPO" "$@"; }

echo "idd-issue Step 0.6: the privacy level ($sh)"
gh_knows_nothing
require "I1 the block was found" block "$I" 'GATE_REPO='
as_written I1 "SCRUB_LEVEL="
fill; assert_eq "I1 the repository cannot be read → enforce" "SCRUB_LEVEL=enforce" "$OUT"
while IFS='|' read -r perm private level; do
  gh_answers "repo view o/r --json viewerPermission,isPrivate" "{\"viewerPermission\":\"$perm\",\"isPrivate\":$private}"
  fill; assert_eq "I1 $perm, private: $private → printed for the blocks that write" "SCRUB_LEVEL=$level" "$OUT"
done <<'ROWS'
ADMIN|true|light
WRITE|false|warn
READ|false|enforce
ROWS

echo "idd-issue Step 1: pasted images ($sh)"
require "I2 the block was found" block "$I" 'declare -a PASTED_IMAGES_STAGED'
as_written I2 "Staged"
printf x > "$TMP/one a.png"; printf y > "$TMP/it's two.png"
paste_in() { new_shell "$sh" "$TMP/work" "s|^PASTED_IMAGE_PATHS=.*|PASTED_IMAGE_PATHS=($1)|"; }
paste_in "'$TMP/one a.png' '$TMP/it'\\\\''s two.png'"
assert_exit "I2 two images → 0" 0 "$RC"
staged="$(printf '%s\n' "$OUT" | sed -n 's/^→ Staged .* → //p')"
assert_eq "I2 … both are staged, with their content" "xy" "$(printf '%s\n' "$staged" | while IFS= read -r f; do cat "$f"; done)"
printf '%s\n' "$staged" | while IFS= read -r f; do case "$f" in */idd-issue-attachments/issue_pending_*) rm -f "$f" ;; esac; done
paste_in "'$TMP/gone.png'"
assert_exit "I2 an image the cache no longer has → a warning, and it goes on" 0 "$RC"; assert_grep "I2 … that names it" "gone.png no longer exists" "$OUT"
assert_grep "I2 … and the end says that there is none" "→ no image was staged" "$OUT"
paste_in "'$TMP/one a.png' ''"
assert_true "I2 an empty entry → stops before any image is staged (exit $RC)" "[ $RC -ne 0 ]"; refute_grep "I2 … none was" "Staged" "$OUT"

echo "idd-issue Step 1: the plugin of the source ($sh)"
require "I3 the block was found" block "$I" '# Source-type'
as_written I3 "→ source type"
PLUGIN_CHECK="$FULL/scripts/check-plugin-presence.sh"; mv "$PLUGIN_CHECK" "$TMP/presence"
source_is() { printf '#!/bin/sh\necho "$*" > "%s"; exit %s\n' "$TMP/asked" "$2" > "$PLUGIN_CHECK"; chmod +x "$PLUGIN_CHECK"
  rm -f "$TMP/asked"; new_shell "$sh" "$TMP/work" "s|'<SOURCE_TYPE>'|'$1'|"; }
for t in "docx che-word-mcp" "doc che-word-mcp" "telegram che-telegram-mcp" "apple-mail che-apple-mail-mcp" "apple-notes che-apple-notes-mcp"; do
  source_is "${t% *}" 0
  assert_eq "I3 ${t% *}, the plugin is there → goes on" "0|psychquant-claude-plugins ${t#* }|→ source type: ${t% *}" "$RC|$(cat "$TMP/asked" 2>/dev/null)|$OUT"
done
source_is docx 1; assert_exit "I3 docx, the plugin is missing → stops" 1 "$RC"; assert_grep "I3 … and names it" 'che-word-mcp@psychquant-claude-plugins' "$OUT"
for t in pdf srt text md mixed; do source_is $t 1; assert_eq "I3 $t needs no plugin" "0|→ source type: $t" "$RC|$OUT"; done
source_is word 0; assert_exit "I3 a word that is no source type → stops" 1 "$RC"; assert_grep "I3 … and the words are listed" "apple-notes" "$OUT"
mv -f "$TMP/presence" "$PLUGIN_CHECK"

echo "idd-issue Step 3.B: the checks before a bundle is made ($sh)"
gh_knows_nothing
require "I4 the block was found" block "$I" 'PARENT_REPO='
as_written I4 "passed"
bundle() { fill "s|^RESOLVED=.*|RESOLVED='$1'; BUNDLE_MODE='$2'; PARENT_NUM='$3'; BLOCKED_BY_LIST='$4'|"; }
Q='--jq if .pull_request then "a pull request" else (.repository_url | sub("^.*/repos/"; "")) end'
gh_answers "api repos/o/r/issues/7 $Q" o/r; gh_answers "api repos/o/r/issues/8 $Q" o/other
bundle o/r none none none; assert_exit "I4 no flag was given → passes" 0 "$RC"
bundle o/r ordered 7 "50, 51,50"
assert_exit "I4 all three flags, all good → passes" 0 "$RC"
assert_grep "I4 … and prints the targets for the two handlers" "BLOCKED_TARGETS='50 51'" "$OUT"
assert_grep "I4 … and the text for the parent" "BLOCKED_BY_LIST_FORMATTED='#50, #51'" "$OUT"
PRE='exec 2>/dev/null'; bundle o/r ordered 7 "50, 51,50"; PRE=""
assert_eq "I4 … nothing is on stdout: CHILD_NUM=\$(…) takes the number of a child from it" "0|" "$RC|$OUT"
while IFS='|' read -r args why; do
  eval "bundle $args"
  assert_true "I4 $args → stops (exit $RC)" "[ $RC -ne 0 ]"; assert_grep "I4 … and says why" "$why" "$OUT"
done <<'ROWS'
group:g ordered none none|group mode 互斥
o/r none 8 none|在 'o/other'
o/r none 9 none|refuse: parent #9
o/r none none 50,x|拿到的是 'x'
o/r both none none|BUNDLE_MODE
o/r none '#7' none|digits only
'' none none none|was not filled in
o/r '' none none|was not filled in
o/r none '' none|was not filled in
o/r none none ''|was not filled in
ROWS

echo "idd-issue Step 3.5: a new label is read back ($sh)"
gh_knows_nothing
require "I5 the block was found" block "$I" 'gh label create "$LABEL_NAME"'
as_written I5 "verified"
label() { fill "s#'<LABEL_NAME>'#'$1'#" "s#'<LABEL_DESC>'#'Open question'#" "s#'<LABEL_COLOR>'#'0E8A16'#"; }
gh_answers "label create to discuss --repo o/r --description Open question --color 0E8A16" ""
gh_answers "api repos/o/r/labels/to%20discuss --jq .name" "to discuss"
label "to discuss"
assert_exit "I5 the label can be read back → 0" 0 "$RC"; assert_grep "I5 … and is verified" "✓ Label 'to discuss' verified in o/r" "$OUT"
label "not made"; assert_exit "I5 it cannot → stops" 1 "$RC"; refute_grep "I5 … and is not called verified" "✓" "$OUT"
label ""; assert_true "I5 an empty name → stops (exit $RC)" "[ $RC -ne 0 ]"; assert_eq "I5 … before gh is called" "" "$(calls)"

echo "idd-issue Stage 4.5: where the run log goes ($sh)"
gh_knows_nothing
G="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$G"; printf '.claude/\n' > "$G/.gitignore"
require "I6 the block that looks was found" block "$I" 'IS_NESTED_GITIGNORE=true  ;;'
PRE='THIRD_PARTY_FINDINGS=0'; new_shell "$sh" "$G"; PRE=""
assert_exit "I6 it ends with 0" 0 "$RC"
RUN="$(printf '%s\n' "$OUT" | sed -n 's/^RUN_ID=//p')"
assert_true "I6 … prints the run id" "printf '%s' '$RUN' | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}\.[0-9]{3}Z$'"
assert_grep "I6 … that the person has to be asked" "JSONL_GITIGNORE_DECISION=ask" "$OUT"
assert_grep "I6 … and what ignores the run log" "IGNORE_SOURCE=.gitignore:1:.claude/" "$OUT"
require "I7 the block of the decision was found" block "$I" '"add-exception")'
as_written I7 "JSONL_GITIGNORE_DECISION="
decide() { new_shell "$sh" "$G" "s|'<DECISION>'|'$1'|" "s|'<RUN_ID or none>'|'$2'|" "s|'<FILE or none>'|'$3'|"; }
for d in committed not-applicable bypass-env-var third-party-local skip-commit; do
  decide $d none none; assert_eq "I7 $d → printed" "0|JSONL_GITIGNORE_DECISION=$d" "$RC|$OUT"
done
for d in whatever ask; do decide $d none none; assert_exit "I7 $d is no decision → stops" 1 "$RC"; done
decide add-exception none none
assert_eq "I7 add-exception → the carve-out is written and the decision stands" "0|JSONL_GITIGNORE_DECISION=add-exception|1" \
  "$RC|$(printf '%s\n' "$OUT" | tail -1)|$(git -C "$G" check-ignore -q .claude/.idd/issue-runs/x.jsonl; echo $?)"
LOG45="$G/.claude/.idd/issue-runs/${RUN:-none}.jsonl"
printf '{"source":"a \\"b\\".srt","source_type":"srt","total_findings":3,"actions":[{"action":"create","number":7}],"started_at":"2027-01-02T00:00:00Z"}' > "$TMP/facts.json"
decide abort none "$TMP/facts.json"; assert_true "I7 abort without the run id → stops (exit $RC)" "[ $RC -ne 0 ]"; refute_grep "I7 … and does not say that it wrote" "written:" "$OUT"
decide abort "$RUN" none; assert_true "I7 abort without the facts of the run → stops (exit $RC)" "[ $RC -ne 0 ]"
printf '{"source":"x"}' > "$TMP/facts-half.json"
decide abort "$RUN" "$TMP/facts-half.json"; assert_true "I7 abort with half the facts → stops (exit $RC)" "[ $RC -ne 0 ]"
assert_file_absent "I7 … and none of the three wrote a file" "$LOG45"
decide abort "$RUN" "$TMP/facts.json"
assert_exit "I7 abort → 0" 0 "$RC"; assert_grep "I7 … says where the file is" "written: .claude/.idd/issue-runs/$RUN.jsonl" "$OUT"
assert_eq "I7 … which is there, one line, marked as aborted" "1|$RUN true a \"b\".srt 3 7" \
  "$(grep -c . "$LOG45")|$(jq -r '"\(.run_id) \(.aborted) \(.source) \(.total_findings) \(.actions[0].number)"' "$LOG45" 2>/dev/null)"
mkdir -p "${LOG45%/*}"; printf 'another run\n' > "$LOG45"; decide abort "$RUN" "$TMP/facts.json"
assert_true "I7 a file of that name is there → stops (exit $RC)" "[ $RC -ne 0 ]"
assert_eq "I7 … is not overwritten, and no file is claimed" "another run|" "$(cat "$LOG45")|$(printf '%s\n' "$OUT" | grep 'written:')"
