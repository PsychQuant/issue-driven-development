#!/usr/bin/env bash
# test.sh — an issue in someone else's repository gets none of IDD's own traces (#363, #364, #429).
#
# The fenced blocks of the skills are cut out of the SKILL.md files and run as written, under bash,
# /bin/bash 3.2 and zsh (the shell of Claude Code's Bash tool), with the real scripts/target-place.py:
#
#   idd-clarify  Step 1 reads --repo; Step 2 takes it without asking for a git repository; Step 6 does not
#                write the Clarity Surface into an issue the user cannot write to, and stores it nowhere
#   idd-issue    Step 0.5.E does not run outside a git work tree; Step 0.5.F asks before it stores the
#                target; Step 4.5 makes no milestone and Step 4.6 leaves no placeholder without write access;
#                Step 4.7 keeps its audit block in the local record and files no sibling issue upstream (#429)
#   idd-update   Step 5 writes Current Status to the local record instead of the issue
#
# `gh` is a stub on PATH that records every call; `gh-egress.sh` is a stub that records what would be
# sent. HOME is a temporary folder: the real home folder is never written.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SK="$PLUGIN/skills"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
TMP="$(git_fixture_mktemp)" || exit 1

python3 -c 'import markdown_it' 2>/dev/null || { echo "✗ markdown-it-py missing (scripts/requirements-egress.txt)" >&2; exit 1; }

# zsh runs without the user's startup files (-f), through a launcher so that every shell is one word
mkdir -p "$TMP/sh"; printf '#!/bin/sh\nexec zsh -f "$@"\n' > "$TMP/sh/zsh"; chmod +x "$TMP/sh/zsh"
SHELLS="bash /bin/bash"; command -v zsh > /dev/null 2>&1 && SHELLS="$SHELLS $TMP/sh/zsh"

# ── a plugin root whose egress is a recorder; every other script is the real one ──
ROOT="$TMP/root"; mkdir -p "$ROOT/scripts" "$TMP/bin" "$TMP/api"
for f in target-place.py find-idd-config.sh git-ignore-block.sh lib; do ln -s "$PLUGIN/scripts/$f" "$ROOT/scripts/$f"; done
cat > "$ROOT/scripts/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$EGRESS_LOG"
STUB
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
case "$1 ${2:-}" in
  "issue view") printf '%s\n' "${STUB_BODY:-the body}"; exit 0 ;;
  "api repos/"*"/milestones") echo '{}'; exit 0 ;;
  "api repos/"*"/issues/"*) printf '%s\n' "${STUB_BODY:-the body}"; exit 0 ;;
  "api repos/"*)
    f="$STUB_API/$(printf '%s' "$2" | tr '/' '_').json"
    [ -f "$f" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    cat "$f"; exit 0 ;;
esac
echo "unexpected gh call: $*" >&2; exit 1
STUB
chmod +x "$TMP/bin/gh"
export GH_LOG="$TMP/gh.log" EGRESS_LOG="$TMP/egress.log" STUB_API="$TMP/api" IDD_GH_BIN="$TMP/bin/gh"
export PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$ROOT" HOME="$TMP/home"
mkdir -p "$HOME"
api() { printf '%s\n' "$2" > "$TMP/api/$(printf '%s' "$1" | tr '/' '_').json"; }
api repos/mine/own   '{"full_name":"mine/own","permissions":{"admin":true,"push":true,"pull":true}}'
api repos/them/up    '{"full_name":"them/up","permissions":{"admin":false,"push":false,"pull":true}}'
api repos/mine/other '{"full_name":"mine/other","fork":false,"permissions":{"push":true}}'
reset() { : > "$GH_LOG"; : > "$EGRESS_LOG"; }
reset

clone() { git_fixture_init "$1"; git -C "$1" commit -q --allow-empty -m x; git -C "$1" remote add origin "$2"; }
PLAIN="$TMP/plain"; mkdir -p "$PLAIN"
clone "$TMP/c-same" "https://github.com/them/up.git"
clone "$TMP/c-other" "https://github.com/mine/other"

block() { # file needle out [extra line] → the first fenced bash block of file that holds needle, or a text one: a
                                   # block with a tool call is labelled text (#414)
  awk -v needle="$2" '
    /^```(bash|text)[[:space:]]*$/ { infence = 1; buf = ""; next }
    infence && /^```[[:space:]]*$/ { if (index(buf, needle)) { printf "%s", buf; found = 1; exit } infence = 0; next }
    infence { buf = buf $0 "\n" }
    END { exit found ? 0 : 1 }' "$1" > "$3" || return 1
  [ -z "${4:-}" ] || printf '%s\n' "$4" >> "$3"
}
none_written() { [ -z "$(find "$HOME" -type f 2> /dev/null)" ]; }

echo "── idd-clarify Step 1: --repo is read ──"
CL="$SK/idd-clarify/SKILL.md"
awk '/^# >>> arg-parse/{f=1; next} /^# <<< arg-parse/{f=0} f' "$CL" > "$TMP/cl1.sh"
printf '%s\n' 'echo "n=$NUMBER repo=$REPO_FLAG cwd=$CWD_FLAG action=$STATUS_ACTION"' >> "$TMP/cl1.sh"
require "the argument block is found" grep -q 'NUMBER=""' "$TMP/cl1.sh"
# spec-example: idd-clarify / --repo names the repository of the issue
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  assert_eq "[$L] --repo VALUE"           "n=8 repo=o/r cwd= action="          "$("$sh" "$TMP/cl1.sh" '#8' --repo o/r 2>&1)"
  assert_eq "[$L] --repo=VALUE first"     "n=8 repo=o/r cwd= action="          "$("$sh" "$TMP/cl1.sh" --repo=o/r '#8' 2>&1)"
  assert_eq "[$L] --repo last, with --status" "n=8 repo=o/r cwd= action=resolved" "$("$sh" "$TMP/cl1.sh" '#8' --status resolved=1,ok --repo o/r 2>&1)"
  assert_eq "[$L] no --repo: empty"       "n=8 repo= cwd=/x action="           "$("$sh" "$TMP/cl1.sh" '#8' --cwd /x 2>&1)"
  OUT=$("$sh" "$TMP/cl1.sh" '#8' --repo 2>&1); RC=$?
  assert_eq "[$L] --repo without a value stops" "64 ABORT" "$RC ${OUT%%:*}"
  OUT=$("$sh" "$TMP/cl1.sh" --repo= '#8' 2>&1); RC=$?
  assert_eq "[$L] --repo= with nothing stops" "64 ABORT" "$RC ${OUT%%:*}"
done

echo "── idd-clarify Step 2: with --repo the current directory need not be a git repository ──"
block "$CL" 'find-idd-config.sh" repo' "$TMP/cl2.sh" 'echo "repo=$GITHUB_REPO"'
assert_exit "the Step 2 block is found" 0 "$?"
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  assert_eq "[$L] --repo in a folder that is not a git repo" "repo=them/up" "$(cd "$PLAIN" && REPO_FLAG=them/up "$sh" "$TMP/cl2.sh" 2>&1)"
  assert_eq "[$L] --repo in a clone of another repository: the clone is not asked" "repo=them/up" "$(cd "$TMP/c-other" && REPO_FLAG=them/up "$sh" "$TMP/cl2.sh" 2>&1)"
  OUT=$(cd "$PLAIN" && REPO_FLAG='not a repo' "$sh" "$TMP/cl2.sh" 2>&1); RC=$?
  assert_true "[$L] a --repo that is not OWNER/REPO stops" '[ "$RC" -ne 0 ] && ! printf "%s" "$OUT" | grep -q "^repo="'
  OUT=$(cd "$PLAIN" && "$sh" "$TMP/cl2.sh" 2>&1); RC=$?
  assert_true "[$L] without --repo a folder that is not a git repo still stops" '[ "$RC" -ne 0 ] && printf "%s" "$OUT" | grep -q "not a git repo"'
  assert_eq "[$L] without --repo a clone answers its own origin, as before" "repo=mine/other" "$(cd "$TMP/c-other" && "$sh" "$TMP/cl2.sh" 2> /dev/null)"
done

echo "── idd-clarify Step 6: no write access, nothing written and nothing stored ──"
block "$CL" 'gh-egress.sh" edit "$NUMBER"' "$TMP/cl6.sh"
assert_exit "the Step 6 block is found" 0 "$?"
NEW_BODY=$'## Problem\n\ntext\n\n### Clarity Surface(idd-clarify run 2026-01-01T00:00:00Z)\n\n| Type | Source | Question for you | Status |\n|---|---|---|---|\n| ambiguity | "x" | which one? | surfaced |\n\n## Current Status\n\nkept out'
# spec-example: third-party-target / the Clarity Surface of an issue the user cannot write to
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  reset
  OUT=$(cd "$PLAIN" && NUMBER=5 GITHUB_REPO=them/up NEW_BODY="$NEW_BODY" SCRUB_LEVEL=enforce "$sh" "$TMP/cl6.sh" 2>&1); RC=$?
  assert_exit "[$L] third-party: the block ends with 0" 0 "$RC"
  assert_eq "[$L] third-party: nothing is sent" "" "$(cat "$EGRESS_LOG")"
  assert_grep "[$L] third-party: the rows are shown in the terminal" "| ambiguity | \"x\" | which one? | surfaced |" "$OUT"
  refute_grep "[$L] third-party: only the block is shown, not the rest of the body" "kept out" "$OUT"
  assert_grep "[$L] third-party: one line says it was not written" "不寫進" "$OUT"
  assert_true "[$L] third-party: nothing is stored below the home folder" none_written
  assert_true "[$L] third-party: nothing is stored in the current directory" '[ -z "$(ls -A "$PLAIN")" ]'
  reset
  (cd "$PLAIN" && NUMBER=5 GITHUB_REPO=mine/own NEW_BODY="$NEW_BODY" SCRUB_LEVEL=warn "$sh" "$TMP/cl6.sh" > /dev/null 2>&1)
  assert_grep "[$L] write access: the body is sent as before" "edit 5 --repo mine/own --body" "$(cat "$EGRESS_LOG")"
  reset
  (cd "$PLAIN" && NUMBER=5 GITHUB_REPO=gone/away NEW_BODY="$NEW_BODY" SCRUB_LEVEL=warn "$sh" "$TMP/cl6.sh" > /dev/null 2>&1)
  assert_eq "[$L] permissions unreadable: nothing is sent" "" "$(cat "$EGRESS_LOG")"
  reset
  (cd "$PLAIN" && NUMBER=5 GITHUB_REPO=mine/own NEW_BODY="$NEW_BODY" SCRUB_LEVEL=warn CLAUDE_PLUGIN_ROOT="$TMP/no-root" "$sh" "$TMP/cl6.sh" > /dev/null 2>&1)
  assert_eq "[$L] the helper cannot run: nothing is sent" "" "$(cat "$EGRESS_LOG")"
done

echo "── idd-issue Step 0.5.E: no detection outside a git work tree ──"
IS="$SK/idd-issue/SKILL.md"
block "$IS" 'ORIGIN=$(git remote get-url origin' "$TMP/e.sh" 'echo "reached third=$IS_THIRD_PARTY"'
assert_exit "the Step 0.5.E block is found" 0 "$?"
# spec-example: third-party-target / a folder that is not a git repository
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  reset
  OUT=$(cd "$PLAIN" && "$sh" "$TMP/e.sh" 2>&1); RC=$?
  assert_exit "[$L] not a git work tree: the block ends with 0" 0 "$RC"
  assert_grep "[$L] and says the target is not remembered" "此次 target 不會被記住" "$OUT"
  refute_grep "[$L] and the detection below it did not run" "reached" "$OUT"
  assert_eq "[$L] and GitHub was not asked" "" "$(cat "$GH_LOG")"
  assert_true "[$L] and nothing was made in the folder" '[ -z "$(ls -A "$PLAIN")" ]'
  OUT=$(cd "$TMP/c-same" && "$sh" "$TMP/e.sh" 2>&1)
  assert_grep "[$L] in a clone the detection runs as before" "reached third=" "$OUT"
done

echo "── idd-issue Step 0.5.F: the target is stored only where it belongs ──"
block "$IS" 'target-place.py" remember' "$TMP/f.sh"
assert_exit "the Step 0.5.F block is found" 0 "$?"
# spec-example: third-party-target / the target is not stored in an unrelated directory
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  OUT=$(cd "$PLAIN" && GITHUB_REPO=them/up "$sh" "$TMP/f.sh" 2>&1)
  assert_grep "[$L] not a git work tree: skip" "remember: skip" "$OUT"
  assert_grep "[$L] with the line for the user" "此次 target 不會被記住" "$OUT"
  assert_grep "[$L] an unrelated repository: skip" "remember: skip" "$(cd "$TMP/c-other" && GITHUB_REPO=them/up "$sh" "$TMP/f.sh" 2>&1)"
  assert_grep "[$L] a clone of the target: write" "remember: write" "$(cd "$TMP/c-same" && GITHUB_REPO=them/up "$sh" "$TMP/f.sh" 2>&1)"
  assert_grep "[$L] a third-party clone that tracks the user's own repository: write (#192)" "remember: write" "$(cd "$TMP/c-same" && GITHUB_REPO=mine/own ETP_TRACKING=1 "$sh" "$TMP/f.sh" 2>&1)"
  assert_grep "[$L] without the tracking choice the same pair is skipped" "remember: skip" "$(cd "$TMP/c-same" && GITHUB_REPO=mine/own "$sh" "$TMP/f.sh" 2>&1)"
  assert_grep "[$L] the helper cannot run: skip" "remember: skip" "$(cd "$TMP/c-same" && GITHUB_REPO=them/up CLAUDE_PLUGIN_ROOT="$TMP/no-root" "$sh" "$TMP/f.sh" 2>&1)"
done
block "$IS" 'IDD third-party clone config' "$TMP/excl.sh"
assert_exit "the exclude block of E-TP is found" 0 "$?"
OUT=$(cd "$PLAIN" && CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$TMP/excl.sh" 2>&1); RC=$?
assert_true "outside a git work tree the exclude writer refuses (no /info/exclude)" '[ "$RC" -ne 0 ]'
assert_true "and makes nothing in the folder" '[ -z "$(ls -A "$PLAIN")" ]'

echo "── idd-issue Step 4.5: a milestone only with write access ──"
block "$IS" '/milestones \' "$TMP/ms.sh"
assert_exit "the Step 4.5 block is found" 0 "$?"
ms() { (cd "$PLAIN" && GITHUB_REPO="$2" MILESTONE_NAME=M SOURCE_FILE=f.docx ISSUE_COUNT=2 ALL_ISSUE_NUMBERS="3 4" SCRUB_LEVEL=warn "$1" "$TMP/ms.sh" 2>&1); }
# spec-example: third-party-target / no milestone in a repository the user cannot write to
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  reset; OUT=$(ms "$sh" them/up)
  refute_grep "[$L] third-party: the milestones API is not called" "milestones" "$(cat "$GH_LOG")"
  assert_eq "[$L] third-party: no issue is edited" "" "$(cat "$EGRESS_LOG")"
  assert_grep "[$L] third-party: one line says why" "不建 milestone" "$OUT"
  reset; ms "$sh" mine/own > /dev/null
  assert_grep "[$L] write access: the milestone is made" "api repos/mine/own/milestones" "$(cat "$GH_LOG")"
  assert_eq "[$L] write access: both issues are assigned" "2" "$(grep -c -- '--milestone M' "$EGRESS_LOG")"
done

echo "── idd-issue Step 4.6: the target is passed on, and no placeholder goes upstream ──"
block "$IS" 'Skill(skill="issue-driven-dev:idd-clarify"' "$TMP/c46.raw"
assert_exit "the Step 4.6 block is found" 0 "$?"
SKILL_LINE=$(grep 'Skill(skill="issue-driven-dev:idd-clarify"' "$TMP/c46.raw")
# spec-example: idd-clarify / the delegation passes the repository of the issue
assert_grep "the delegation passes the repository of the issue" '--repo $GITHUB_REPO' "$SKILL_LINE"
# the Skill call is not shell: it is replaced by its exit code, the rest runs as written
sed 's/^\([[:space:]]*\)Skill(skill="issue-driven-dev:idd-clarify".*$/\1( exit "$SKILL_RC" )/' "$TMP/c46.raw" > "$TMP/c46.sh"
c46() { (cd "$PLAIN" && GITHUB_REPO="$2" SKILL_RC="$3" NEW_ISSUE_NUMBER=9 SCRUB_LEVEL=warn MULTI_FINDING_MODE="${4:-}" "$1" "$TMP/c46.sh" 2>&1); }
# spec-example: third-party-target / idd-clarify failed on an issue the user cannot write to
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  reset; OUT=$(c46 "$sh" them/up 1)
  assert_eq "[$L] clarify failed, third-party: no placeholder is sent" "" "$(cat "$EGRESS_LOG")"
  refute_grep "[$L] clarify failed, third-party: the body is not read for a write" "issue view" "$(cat "$GH_LOG")"
  assert_grep "[$L] clarify failed, third-party: the output says so" "沒有寫入權" "$OUT"
  reset; c46 "$sh" mine/own 1 > /dev/null
  assert_grep "[$L] clarify failed, write access: the placeholder is appended as before" "Clarity Surface (deferred" "$(cat "$EGRESS_LOG")"
  reset; c46 "$sh" them/up 0 > /dev/null
  assert_eq "[$L] clarify succeeded: nothing more is sent" "" "$(cat "$EGRESS_LOG")"
  reset; OUT=$(c46 "$sh" mine/own 1 yes)
  assert_grep "[$L] multi-finding mode still skips the step" "Step 4.6 skipped" "$OUT"
done

echo "── idd-update Step 5: Current Status goes to the local record ──"
UP="$SK/idd-update/SKILL.md"
block "$UP" 'current_status_splice.py' "$TMP/u5.sh"
assert_exit "the Step 5 block is found" 0 "$?"
NEW_STATUS=$'---\n\n## Current Status\n\n**Phase**: diagnosed\n\n### Blocking\n- (none)'
u5() { (cd "$PLAIN" && NUMBER=7 GITHUB_REPO="$2" NEW_STATUS="$NEW_STATUS" SCRUB_LEVEL=warn STUB_BODY=$'## Problem\n\ntext' "$1" "$TMP/u5.sh" 2>&1); }
# spec-example: third-party-target / Current Status of an issue the user cannot write to
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  rm -rf "$HOME/.claude"; reset; OUT=$(u5 "$sh" them/up); RC=$?
  assert_exit "[$L] third-party: the block ends with 0" 0 "$RC"
  assert_eq "[$L] third-party: the body is not edited" "" "$(cat "$EGRESS_LOG")"
  assert_eq "[$L] third-party: the block is in the local record" "$NEW_STATUS" "$(cat "$HOME/.claude/.idd/them/up/7/current-status.md" 2> /dev/null)"
  assert_grep "[$L] third-party: the output names the file" ".claude/.idd/them/up/7/current-status.md" "$OUT"
  assert_true "[$L] third-party: nothing is written in the current directory" '[ -z "$(ls -A "$PLAIN")" ]'
  rm -rf "$HOME/.claude"; reset; u5 "$sh" mine/own > /dev/null
  assert_grep "[$L] write access: the body is edited as before" "edit 7 --repo mine/own --body" "$(cat "$EGRESS_LOG")"
  assert_true "[$L] write access: no local record" none_written
  rm -rf "$HOME/.claude"; reset; u5 "$sh" gone/away > /dev/null
  assert_eq "[$L] permissions unreadable: the body is not edited" "" "$(cat "$EGRESS_LOG")"
  assert_true "[$L] permissions unreadable: the block is in the local record" '[ -f "$HOME/.claude/.idd/gone/away/7/current-status.md" ]'
done
rm -rf "$HOME/.claude"

echo "── the dashboard comment ──"
DASH="$PLUGIN/references/dashboard-comment.md"
# spec-example: third-party-target / no dashboard comment on an issue the user cannot write to
assert_output_grep "the contract asks the helper before a dashboard comment" 'target-place.py" access' "$DASH"
assert_output_grep "and says a third-party issue gets none" "third-party" "$DASH"
for skill in idd-diagnose idd-implement idd-verify idd-close; do
  LINE=$(grep 'Dashboard update（#133）' "$SK/$skill/SKILL.md")
  assert_grep "$skill: the dashboard step says a third-party issue gets no comment" "沒有寫入權" "$LINE"
done

echo "── the documents ──"
REF="$PLUGIN/references/third-party-target.md"
assert_file_exists "references/third-party-target.md is there" "$REF"
for skill in idd-issue idd-clarify idd-update; do
  assert_output_grep "$skill points to the reference" "references/third-party-target.md" "$SK/$skill/SKILL.md"
done
assert_output_grep "the reference states the closed list is not extended by likeness" "不得依性質相似類推" "$REF"
assert_output_grep "the reference names the local record" '.claude/.idd/<owner>/<repo>/<N>' "$REF"
assert_output_grep "config-protocol: write-back asks the helper" "target-place.py" "$PLUGIN/references/config-protocol.md"
assert_output_grep "the inventory of writers names the local record" '.claude/.idd/<owner>/<repo>/<N>' "$PLUGIN/references/working-tree-writers.md"
assert_true "idd-issue: a target named in words counts as --target" 'grep -q "文字點名" "$IS"'

echo "── idd-issue Step 4.7: the sister sweep writes nothing upstream ──"
block "$IS" 'linked-context-siblings.md' "$TMP/s47.sh"
assert_exit "the Step 4.7 block is found" 0 "$?"
AUDIT=$'### Linked-Context Siblings Filed\n\n- not filed (no write access): [bug] the other thing'
s47() { local sh="$1" dir="$2" repo="$3" audit="$4"; shift 4; (cd "$dir" && env "$@" GITHUB_REPO="$repo" NEW_ISSUE_NUMBER=9 SIBLING_AUDIT="$audit" "$sh" "$TMP/s47.sh" 2>&1); }
# spec-example: third-party-target / the sister sweep of an issue the user cannot write to
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  rm -rf "$HOME/.claude"; reset; OUT=$(s47 "$sh" "$PLAIN" them/up "$AUDIT" IDD_ALL_UNATTENDED=)
  assert_grep "[$L] third-party: the block says so" "sweep: third-party" "$OUT"
  refute_grep "[$L] third-party, a person is there: not marked unattended" "sweep: unattended" "$OUT"
  assert_eq "[$L] third-party: the audit block is in the local record" "$AUDIT" "$(cat "$HOME/.claude/.idd/them/up/9/linked-context-siblings.md" 2> /dev/null)"
  assert_eq "[$L] third-party: nothing is sent" "" "$(cat "$EGRESS_LOG")"
  assert_eq "[$L] third-party: GitHub is asked for the permission and nothing else" "api repos/them/up" "$(cat "$GH_LOG")"
  assert_true "[$L] third-party: nothing is written in the current directory" '[ -z "$(ls -A "$PLAIN")" ]'
  rm -rf "$HOME/.claude"; OUT=$(s47 "$sh" "$PLAIN" them/up "" IDD_ALL_UNATTENDED=)
  assert_true "[$L] third-party, no candidate: no record is made" none_written
  assert_grep "[$L] third-party, no candidate: the answer is still printed" "sweep: third-party" "$OUT"
  rm -rf "$HOME/.claude"; OUT=$(s47 "$sh" "$PLAIN" them/up "$AUDIT" IDD_ALL_UNATTENDED=1)
  assert_grep "[$L] third-party, unattended: the block says nothing is asked or filed" "sweep: unattended" "$OUT"
  rm -rf "$HOME/.claude"; reset; OUT=$(s47 "$sh" "$PLAIN" mine/own "$AUDIT" IDD_ALL_UNATTENDED=1)
  assert_grep "[$L] write access: the sweep goes on as before" "sweep: write" "$OUT"
  refute_grep "[$L] write access: the unattended line is not printed" "sweep: unattended" "$OUT"
  assert_true "[$L] write access: no local record" none_written
  rm -rf "$HOME/.claude"; OUT=$(s47 "$sh" "$PLAIN" gone/away "$AUDIT" IDD_ALL_UNATTENDED=)
  assert_grep "[$L] permissions unreadable: third-party" "sweep: third-party" "$OUT"
done
rm -rf "$HOME/.claude"
# spec-example: third-party-target / the rule of the sister sweep is written down
assert_output_grep "the reference has the section of the sister sweep" "## sister sweep" "$REF"
assert_output_grep "the reference: filing upstream needs a confirmation in the same run" "這一次執行裡" "$REF"
assert_output_grep "the reference: never in unattended mode" "無人值守" "$REF"
assert_output_grep "the reference: the closed list has the audit block and the sibling issues" "linked-context-siblings.md" "$REF"
IC="$PLUGIN/references/ic-r011-checkpoint.md"
assert_output_grep "IC_R011: the fifth case in which nothing is filed by default" "exactly five conditions" "$IC"
assert_output_grep "IC_R011: and it points to the rule" "third-party-target.md" "$IC"
# spec-example: idd-ic-r011-checkpoint / filed audit trail entry
assert_output_grep "IC_R011: the audit string of filed issues is written as a list of numbers" 'Filed: #NNN, #MMM' "$IC"
assert_output_grep "the inventory of writers names the second record" "linked-context-siblings.md" "$PLUGIN/references/working-tree-writers.md"

echo "── idd-diagnose, idd-plan, idd-implement, idd-verify: the same rule for their own sweeps (#859) ──"
# spec-example: third-party-target / the sweeps of the other skills
sweep_block() { # shell dir repo skill record text [env…] → the block of that skill, with its values filled in
  local sh="$1" dir="$2" repo="$3" skill="$4" name="$5" text="$6"; shift 6
  block "$SK/$skill/SKILL.md" "--name $name" "$TMP/sw.sh" || { echo "no block"; return; }
  printf '%s' "$text" > "$TMP/audit file.md"
  python3 -I - "$TMP/sw.sh" "$repo" "$dir" "$TMP/audit file.md" <<'PY'
import sys
p, repo, cwd, audit = sys.argv[1:]
s = open(p, encoding="utf-8").read()
for name, value in (("<owner/repo>", repo), ("<N>", "31"), ("<CWD>", cwd), ("<AUDIT_FILE>", audit)):
    s = s.replace(name, value)
open(p, "w", encoding="utf-8").write(s)
PY
  (cd "$dir" && env "$@" "$sh" "$TMP/sw.sh" 2>&1)
}
rec31() { cat "$HOME/.claude/.idd/them/up/31/$1" 2> /dev/null; }
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  for row in idd-diagnose:sister-concerns.md idd-diagnose:clarification.md idd-plan:tangential-observations.md idd-implement:sister-bugs.md idd-verify:follow-up-findings.md; do
    k="${row%%:*}"; f="${row#*:}"; reset; rm -rf "$HOME/.claude"
    OUT=$(sweep_block "$sh" "$PLAIN" them/up "$k" "$f" '- a `candidate` $HOME' IDD_ALL_UNATTENDED=)
    assert_eq "[$L] $k ($f), no write access: the answer" "sweep: third-party" "$(printf '%s\n' "$OUT" | tail -1)"
    assert_eq "[$L] $k ($f): the audit block is in the local record, as written" '- a `candidate` $HOME' "$(rec31 "$f")"
    assert_eq "[$L] $k ($f): the command itself sends nothing" "" "$(cat "$EGRESS_LOG")"
    OUT=$(sweep_block "$sh" "$PLAIN" them/up "$k" "$f" x IDD_ALL_UNATTENDED=1)
    assert_eq "[$L] $k ($f), unattended: nobody is asked" "sweep: unattended" "$(printf '%s\n' "$OUT" | tail -1)"
    rm -rf "$HOME/.claude"
    OUT=$(sweep_block "$sh" "$PLAIN" mine/own "$k" "$f" x IDD_ALL_UNATTENDED=)
    assert_eq "[$L] $k ($f), write access: as before" "sweep: write" "$OUT"
    assert_true "[$L] $k ($f), write access: no local record" none_written
  done
done
OUT=$(sweep_block bash "$PLAIN" gone/away idd-plan tangential-observations.md "" IDD_ALL_UNATTENDED=)
assert_eq "permissions unreadable: third-party" "sweep: third-party" "$(printf '%s\n' "$OUT" | tail -1)"
assert_true "… and an empty block makes no record" none_written
python3 -I - "$SK" <<'PY' > "$TMP/order"
import re, sys
for skill, start, name, later in (
        ("idd-diagnose", "### Step 3.6:", "sister-concerns.md", "**Audit trail target**"),
        ("idd-diagnose", "#### D.1 Choice handlers", "clarification.md", "**`clarify now`**"),
        ("idd-plan", "### Step 2.5:", "tangential-observations.md", "**Audit trail target**"),
        ("idd-implement", "### Step 5.7:", "sister-bugs.md", "**Audit trail target**"),
        ("idd-verify", "#### Step 5b:", "follow-up-findings.md", "**1. ")):
    s = open(f"{sys.argv[1]}/{skill}/SKILL.md", encoding="utf-8").read()
    s = s[s.index(start):]
    print(skill, name, 0 < s.find("--name " + name) < s.find(later))
PY
# spec-example: third-party-target / the audit text is no part of a command
for k in idd-diagnose idd-plan idd-implement idd-verify; do
  python3 -I - "$SK/$k/SKILL.md" <<'PY' > "$TMP/here"
import re, sys
for block in re.findall(r"```bash\n(.*?)```", open(sys.argv[1], encoding="utf-8").read(), re.S):
    if "target-place.py\" sweep" in block:
        print("here-document" if "<<" in block else "from a file" if "< '<AUDIT_FILE>'" in block else "neither")
PY
  assert_eq "$k: every sweep takes the audit text from a file, none from a here-document" "from a file" "$(LC_ALL=C sort -u "$TMP/here")"
done
EVIL=$(printf -- '- quoted:\nIDD_SWEEP\nEOF\ntouch "%s/ran"\n$(touch "%s/ran")' "$TMP" "$TMP"); rm -rf "$HOME/.claude"
OUT=$(sweep_block bash "$PLAIN" them/up idd-diagnose sister-concerns.md "$EVIL" IDD_ALL_UNATTENDED=)
assert_true "text of an issue that holds end marks and commands is not run" '[ ! -e "$TMP/ran" ]'
assert_eq "… and is recorded as it is" "$EVIL" "$(rec31 sister-concerns.md)"
# What the skill does with the answer is prose the model follows; no suite runs it. That prose is held to say it.
for k in idd-diagnose idd-plan idd-implement idd-verify; do
  assert_grep_re "$k: the text says that nothing is filed and no block is posted then" '不是 `sweep: write`.*(不開、.*不加|不開 issue、不貼對照表留言)' "$(grep -E '沒有寫入權（#859）' "$SK/$k/SKILL.md" | tail -1)"
done
assert_eq "each skill asks before it files or writes" "" "$(grep -v 'True$' "$TMP/order")"
REF_LIST="$(cat "$REF")"
for f in sister-concerns.md clarification.md tangential-observations.md sister-bugs.md follow-up-findings.md; do assert_grep "the reference lists $f" "\`$f\`" "$REF_LIST"; done

assert_true "the real home folder was not used" '[ "$(cd "$HOME" && pwd -P)" = "$(cd "$TMP/home" && pwd -P)" ]'
print_summary "third-party-target"
