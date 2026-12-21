#!/usr/bin/env bash
# Test: hooks/permission-mode-note.py (#341).
#
# An unattended /idd-all run needs the session in `auto` permission mode: `allowed-tools` cannot approve
# the multi-line Bash blocks of the skills (references/actionability-gate.md). A skill cannot read the
# mode, a hook can. The hook adds one line of context when /idd-all starts in another mode. What is
# checked: when it speaks, when it is silent, that it never fails or blocks, and that it is wired.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
HOOK="$PLUGIN/hooks/permission-mode-note.py"
W=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT

run() { # the JSON on stdin → RC; stdout in $W/out, stderr in $W/err
  printf '%s' "$1" | python3 -I "$HOOK" > "$W/out" 2> "$W/err"; RC=$?
}
typed() { printf '{"hook_event_name":"UserPromptSubmit","prompt":"%s","permission_mode":"%s"}' "$1" "$2"; }
skill() { printf '{"hook_event_name":"PreToolUse","tool_name":"Skill","tool_input":{"skill":"%s"},"permission_mode":"%s"}' "$1" "$2"; }
context() { # → the additionalContext of $W/out, or nothing
  python3 -I -c 'import json,sys
s=open(sys.argv[1]).read()
print(json.loads(s)["hookSpecificOutput"]["additionalContext"] if s.strip() else "")' "$W/out"
}
event() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["hookSpecificOutput"]["hookEventName"])' "$W/out"; }

# spec-example: actionability-gate / what the hook prints
echo "speaks"
for mode in default acceptEdits plan dontAsk; do
  run "$(typed '/idd-all #5' "$mode")"
  assert_eq "typed /idd-all in $mode: exit 0" 0 "$RC"
  assert_grep "typed /idd-all in $mode: the line names the mode" "\`$mode\`" "$(context)"
  assert_grep "typed /idd-all in $mode: ...and how to get auto mode" "--permission-mode auto" "$(context)"
done
run "$(typed '/idd-all #5' default)"
assert_eq "the event name of the answer is the event that asked" "UserPromptSubmit" "$(event)"
assert_eq "the answer is one line" 1 "$(wc -l < "$W/out" | tr -d ' ')"
assert_grep "outside dontAsk the run stops at a prompt" "停在權限詢問" "$(context)"
run "$(typed '/idd-all #5' dontAsk)"
assert_grep "in dontAsk the call is denied" "被拒絕" "$(context)"
for p in '/idd-all' '  /idd-all rest' '/issue-driven-dev:idd-all #7 --pr'; do
  run "$(typed "$p" default)"; assert_grep "typed [$p]" "permission-mode note" "$(context)"
done
for s in idd-all issue-driven-dev:idd-all; do
  run "$(skill "$s" default)"
  assert_grep "the Skill tool with $s" "permission-mode note" "$(context)"
  assert_eq "the Skill tool with $s: the event name" "PreToolUse" "$(event)"
done

echo "silent"
for mode in auto bypassPermissions; do
  run "$(typed '/idd-all #5' "$mode")"; assert_eq "typed /idd-all in $mode" "0|" "$RC|$(cat "$W/out")"
  run "$(skill idd-all "$mode")";        assert_eq "the Skill tool in $mode" "0|" "$RC|$(cat "$W/out")"
done
for p in '/idd-list' '/idd-all-chain #5' 'please run /idd-all #5' '/idd-allx' 'idd-all'; do
  run "$(typed "$p" default)"; assert_eq "another prompt [$p]" "0|" "$RC|$(cat "$W/out")"
done
for s in idd-list idd-all-chain issue-driven-dev:idd-verify; do
  run "$(skill "$s" default)"; assert_eq "another skill [$s]" "0|" "$RC|$(cat "$W/out")"
done
run '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"/idd-all"},"permission_mode":"default"}'
assert_eq "another tool" "0|" "$RC|$(cat "$W/out")"
run '{"hook_event_name":"SessionStart","prompt":"/idd-all","permission_mode":"default"}'
assert_eq "another event" "0|" "$RC|$(cat "$W/out")"

echo "never fails, never blocks"
run '{"hook_event_name":"UserPromptSubmit","prompt":"/idd-all #5"}'
assert_eq "no permission_mode: silent" "0|" "$RC|$(cat "$W/out")"
run '{"hook_event_name":"UserPromptSubmit","prompt":"/idd-all #5","permission_mode":7}'
assert_eq "a mode that is not text: silent" "0|" "$RC|$(cat "$W/out")"
run "$(typed '/idd-all #5' 'new-mode_2')"
assert_grep "a mode this version does not know gets the line" "`new-mode_2`" "$(context)"
run "$(typed '/idd-all #5' 'x`; rm -rf ~ #')"
assert_eq "a mode that is not a name is not echoed" "0|" "$RC|$(cat "$W/out")"
for bad in '' 'not json' '[]' '{"hook_event_name":"UserPromptSubmit","prompt":["/idd-all"],"permission_mode":"default"}' \
           '{"hook_event_name":"PreToolUse","tool_name":"Skill","tool_input":"idd-all","permission_mode":"default"}'; do
  run "$bad"; assert_eq "input it cannot read [$bad]: exit 0, nothing printed" "0||" "$RC|$(cat "$W/out")|$(cat "$W/err")"
done
run "$(typed '/idd-all #5' default)"
refute_grep "the answer carries no decision: it cannot deny or block" "permissionDecision" "$(cat "$W/out")"
refute_grep "...nor a block" '"decision"' "$(cat "$W/out")"

echo "wired"
WIRED=$(python3 -I - "$PLUGIN/hooks/hooks.json" <<'PY'
import json, sys
h = json.load(open(sys.argv[1]))["hooks"]
cmd = 'python3 "${CLAUDE_PLUGIN_ROOT}/hooks/permission-mode-note.py"'
def has(entries, matcher):
    return any(e.get("matcher") == matcher and any(x.get("type") == "command" and x.get("command") == cmd for x in e.get("hooks", []))
               for e in entries)
print("yes" if has(h.get("UserPromptSubmit", []), None) and has(h.get("PreToolUse", []), "Skill") else "no")
PY
)
assert_eq "hooks.json runs it on a typed prompt and on the Skill tool" "yes" "$WIRED"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
# The line is printed before any tool call: the paragraph that says so stands before Step 0 of the execution.
NOTE_AT=$(grep -n -F 'IDD permission-mode note (#341)' "$ALL" | head -1 | cut -d: -f1)
STEP0_AT=$(grep -n -F '### Step 0: Bootstrap' "$ALL" | head -1 | cut -d: -f1)
assert_true "idd-all prints the line before its first step" '[ -n "$NOTE_AT" ] && [ -n "$STEP0_AT" ] && [ "$NOTE_AT" -lt "$STEP0_AT" ]'
PARA=$(sed -n "${NOTE_AT:-1}p" "$ALL")
assert_grep "...before the first tool call" "第一個工具呼叫之前" "$PARA"
assert_grep "...and only the line of this invocation, not one left by an earlier turn" "之前的輪次" "$PARA"
assert_grep "the reference records the decision" "an unattended run is run in \`auto\` mode" "$(cat "$PLUGIN/references/actionability-gate.md")"

print_summary "permission-mode-note (#341)"
exit $?
