#!/usr/bin/env bash
# Test: hooks/run-question-guard.py (#918): the question windows are denied while this session's run goes on, and only then.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
HOOK="$PLUGIN/hooks/run-question-guard.py"; RQ="$PLUGIN/scripts/run-questions.py"
W=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT
export IDD_RUNS_DIR="$W/runs" CLAUDE_CODE_SESSION_ID=s-1
call() { # tool [session] [event] → ANSWER: "<exit> <decision or nothing> <stderr>"
  local out; out="$(printf '{"hook_event_name":"%s","session_id":"%s","tool_name":"%s","tool_input":{}}' "${3:-PreToolUse}" "${2:-s-1}" "$1" \
    | python3 -I "$HOOK" 2> "$W/err")"; RC=$?
  ANSWER="$RC $(printf '%s' "$out" | python3 -I -c 'import json,sys
s=sys.stdin.read(); print(json.loads(s)["hookSpecificOutput"]["permissionDecision"] if s else "silent")')$(cat "$W/err")"
  TEXT="$out"
}
call AskUserQuestion; assert_eq "no run: silent" "0 silent" "$ANSWER"
LIST="$(python3 -I "$RQ" begin --repo o/r | sed -n 's/^→ questions: //p')"
for t in AskUserQuestion EnterPlanMode; do
  call "$t"; assert_eq "$t in a run: denied" "0 deny" "$ANSWER"
  assert_grep "...and what to do instead" "run-questions.py" "$TEXT"; assert_grep "...and when the run is over" "end" "$TEXT"
  assert_grep "...and that a missing directive is no sign that the run is over" "UNATTENDED MODE line is missing does not show it" "$TEXT"
done
call Bash; assert_eq "another tool" "0 silent" "$ANSWER"
CLAUDE_CODE_SESSION_ID=s-2 call AskUserQuestion s-2; assert_eq "another session" "0 silent" "$ANSWER"
call AskUserQuestion 1b2c; assert_eq "the input names the session in another way than the shell does: the list of the shell's name" "0 deny" "$ANSWER"
CLAUDE_CODE_SESSION_ID=s-3 python3 -I "$RQ" begin --repo o/r > /dev/null; CLAUDE_CODE_SESSION_ID=s-3 python3 -I "$RQ" end > /dev/null
call AskUserQuestion s-3; assert_eq "a session with a list of its own goes by that one only" "0 silent" "$ANSWER"
call AskUserQuestion '../s-1'; assert_eq "a session name that is a path" "0 silent" "$ANSWER"
call AskUserQuestion s-1 PostToolUse; assert_eq "another event" "0 silent" "$ANSWER"
cp "$LIST" "$W/keep"
sed -i.bak -E 's/"(started|updated)_at": "[^"]*"/"\1_at": "2026-01-01T00:00:00Z"/' "$LIST"
call AskUserQuestion; assert_eq "a run nobody wrote to for a day" "0 silent" "$ANSWER"
printf '{' > "$LIST"; call AskUserQuestion; assert_eq "a list that cannot be read" "0 silent" "$ANSWER"
cp "$W/keep" "$LIST"; call AskUserQuestion; assert_eq "the run again" "0 deny" "$ANSWER"
python3 -I "$RQ" end > /dev/null; call AskUserQuestion; assert_eq "the run ended" "0 silent" "$ANSWER"
for bad in '' '[]' '{"hook_event_name":"PreToolUse","tool_name":["AskUserQuestion"]}'; do
  OUT="$(printf '%s' "$bad" | python3 -I "$HOOK" 2>&1)"; assert_eq "input it does not know [$bad]" "0 " "$? $OUT"; done
assert_eq "hooks.json sends both tools to it" "AskUserQuestion|EnterPlanMode" "$(python3 -I -c 'import json,sys
for e in json.load(open(sys.argv[1]))["hooks"]["PreToolUse"]:
    if any("run-question-guard.py" in h["command"] for h in e["hooks"]): print(e["matcher"])' "$PLUGIN/hooks/hooks.json")"
print_summary
