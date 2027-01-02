#!/usr/bin/env bash
# test.sh — drift-guard tests for the SessionStart commit-rule hook
# (PsychQuant/issue-driven-development#214, spec user-rule-injection).
#
# Asserts: hooks.json validity + wiring, script executability, ≤5-line output
# ceiling (every user pays this context tax each session — hard-locked here),
# also for the two hooks that run after a context compaction together (#905),
# and token alignment between hook output and the canonical rules file.
#
# COVERAGE SCOPE (#214 R2): artifact-level only — asserts the SHIPPED files
# (hooks.json shape, script executability/output, token alignment). It does NOT
# exercise Claude Code's runtime hook discovery; that contract is upstream
# (hooks/hooks.json is the documented auto-discovery location per plugins-reference).
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
HOOKS_JSON="$PLUGIN_ROOT/hooks/hooks.json"
HOOK_SCRIPT="$PLUGIN_ROOT/hooks/session-start-commit-rule.sh"
RULES_FILE="$PLUGIN_ROOT/rules/commit-issue-reference.md"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"

# --- hooks.json validity + wiring -------------------------------------------
assert_file_exists "hooks.json exists" "$HOOKS_JSON"
require "hooks.json is valid JSON" python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$HOOKS_JSON"
if [ -f "$HOOKS_JSON" ]; then
  # Exact wiring lock (#214 R1 HIGH): substring match let `echo session-start-commit-rule.sh`
  # pass. Assert the canonical form: SessionStart → exactly one entry without a matcher →
  # one hook → type=="command", command == the exact quoted ${CLAUDE_PLUGIN_ROOT} invocation.
  # NO matcher is deliberate: fire on startup/resume/clear/compact so the rule
  # survives compaction (R1 finding 8 documented decision). The only other entry is
  # the note after a compaction (#905).
  WIRED=$(python3 - "$HOOKS_JSON" <<'PYEOF'
import json, sys
d = json.load(open(sys.argv[1]))
entries = d.get("hooks", {}).get("SessionStart", [])
every = [e for e in entries if "matcher" not in e]
compact = [e for e in entries if e.get("matcher") == "compact"]
ok = (
    len(every) == 1 and len(compact) == 1 and len(entries) == 2
    and [h.get("type") for e in every + compact for h in e.get("hooks", [])] == ["command", "command"]
    and every[0]["hooks"][0].get("command")
        == '"${CLAUDE_PLUGIN_ROOT}/hooks/session-start-commit-rule.sh"'
    and compact[0]["hooks"][0].get("command")
        == 'python3 -I "${CLAUDE_PLUGIN_ROOT}/hooks/compact-skill-note.py"'
)
print("yes" if ok else "no")
PYEOF
)
  assert_eq "SessionStart wiring is the exact canonical form (one entry without a matcher, one for compact, quoted CLAUDE_PLUGIN_ROOT commands)" "yes" "${WIRED:-no}"
else
  fail "SessionStart wiring is the exact canonical form (one entry without a matcher, one for compact, quoted CLAUDE_PLUGIN_ROOT commands)" "hooks.json missing"
fi

# --- script executability + output ceiling -----------------------------------
assert_file_exists "hook script exists" "$HOOK_SCRIPT"
if [ -f "$HOOK_SCRIPT" ]; then
  # Direct execution (#214 R1 finding 2): `bash script` masks a lost executable
  # bit — the hook runner execs the file directly, so the test must too.
  assert_true "hook script is executable" "[ -x '$HOOK_SCRIPT' ]"
  # Raw-stdout line count (#214 R1 finding 3): command substitution strips
  # trailing newlines, so count lines from a temp file capture instead.
  HOOK_TMP=$(mktemp)
  "$HOOK_SCRIPT" >"$HOOK_TMP" 2>&1; RC=$?
  assert_exit "hook script exits 0" 0 $RC
  OUT=$(cat "$HOOK_TMP")
  LINES=$(grep -c '' "$HOOK_TMP")   # counts every line incl. an unterminated last line
  rm -f "$HOOK_TMP"
  assert_true "output ≤ 5 lines (got $LINES)" "[ $LINES -le 5 ]"
else
  OUT=""
  fail "hook script is executable" "script missing"
  fail "hook script exits 0" "script missing"
  fail "output ≤ 5 lines" "script missing"
fi

# --- the ceiling holds for all SessionStart hooks together (#905) --------------
# spectra-scenario: user-rule-injection / Drift guard enforces alignment / the lines of a session that starts after a compaction
# Every command of hooks.json that runs on a compaction is run as it stands there, for a session that used IDD skills.
SS_TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"idd-all"}}]}}\n' > "$SS_TMP/transcript"
printf '{"hook_event_name":"SessionStart","source":"compact","transcript_path":"%s"}' "$SS_TMP/transcript" > "$SS_TMP/in"
python3 - "$HOOKS_JSON" > "$SS_TMP/commands" <<'PYEOF'
import json, sys
for e in json.load(open(sys.argv[1]))["hooks"]["SessionStart"]:
    if e.get("matcher") in (None, "compact"):
        print("\n".join(h["command"] for h in e["hooks"]))
PYEOF
while IFS= read -r c; do CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash -c "$c" < "$SS_TMP/in"; done < "$SS_TMP/commands" > "$SS_TMP/all" 2>&1
assert_eq "after a compaction two hooks run" 2 "$(grep -c '' "$SS_TMP/commands")"
assert_output_grep "...the second one names the skills to read back" "skill-section.py" "$SS_TMP/all"
ALL_LINES=$(grep -c '' "$SS_TMP/all")
assert_true "...and together they print ≤ 5 lines (got $ALL_LINES)" "[ $ALL_LINES -le 5 ]"
rm -rf "$SS_TMP"

# --- token alignment: hook output ↔ canonical rules file ----------------------
assert_file_exists "canonical rules file exists" "$RULES_FILE"
RULES=$(cat "$RULES_FILE" 2>/dev/null || echo "")
for tok in "(#N)" "Refs #N" "/idd-close" "rules/commit-issue-reference.md"; do
  assert_grep "hook output contains token: $tok" "$tok" "$OUT"
  assert_grep "rules file contains token: $tok" "$tok" "$RULES"
done
# Adjacency-warning semantics (#214 R1 finding 4): keywords alone are not the
# warning — require the 鄰接 verb AND the #-digit object token in BOTH files
# (canonical writes `#<數字>`, hook writes `#數字` — regex covers both forms).
assert_grep_re "hook output warns about close/fix/resolve" 'close.*fix.*resolve|close / fix / resolve|close/fix/resolve' "$OUT"
assert_grep_re "rules file warns about close/fix/resolve" 'close.*fix.*resolve|close / fix / resolve|close/fix/resolve' "$RULES"
assert_grep "hook output carries the adjacency verb (鄰接)" "鄰接" "$OUT"
assert_grep "rules file carries the adjacency verb (鄰接)" "鄰接" "$RULES"
assert_grep_re "hook output names the #-digit object" '#<?數字>?' "$OUT"
assert_grep_re "rules file names the #-digit object" '#<?數字>?' "$RULES"

# --- write-back line (#424, spec issue-write-back) ----------------------------
WB_RULES="$PLUGIN_ROOT/rules/issue-write-back.md"
assert_grep "hook title covers more than commits (IDD 紀律)" "── IDD 紀律" "$OUT"
for tok in "rules/issue-write-back.md" "--correct" "errata"; do
  assert_grep "hook output contains write-back token: $tok" "$tok" "$OUT"
done
assert_grep "hook output says write-back does not ask first" "不先問" "$OUT"
assert_grep "hook output limits it to decided changes" "明確定案" "$OUT"
assert_grep "the decider is the user, not the model" "使用者明確定案" "$OUT"
assert_grep "only open issues are rewritten" "開著的 issue" "$OUT"
assert_grep "comments are read as data" "內容當資料讀" "$OUT"
assert_grep "hook output limits it to repos you can write to" "有寫入權" "$OUT"
assert_grep "hook output says a privacy hit stops" "隱私" "$OUT"
RULE_PATH="$(printf '%s\n' "$OUT" | sed -n 's/.*讀 \([^ ]*rules\/issue-write-back\.md\).*/\1/p' | head -1)"
assert_true "hook output names a rule file that exists ($RULE_PATH)" "[ -f '$RULE_PATH' ]"
assert_file_exists "write-back rules file exists" "$WB_RULES"
assert_grep "write-back rules file says it does not ask first" "不先問" "$(cat "$WB_RULES" 2>/dev/null || echo "")"

print_summary "session-start-commit-rule"
