#!/usr/bin/env bash
# compact-skill-note: after a context compaction the session is told which IDD skills to read back (#905).
#
# Claude Code puts back only the beginning of the skills a session used, and the ones used first may be gone altogether,
# so the paragraph at the top of a long skill (suite skill-section) is not enough. hooks/compact-skill-note.py runs on
# SessionStart after a compaction only. What is checked: when it speaks, what it prints, when it is silent, that it
# never fails, and that it is wired. That both SessionStart hooks together stay at five lines is checked in
# session-start-commit-rule.
#
# Not checked here: that Claude Code runs the hook after a real compaction (its contract, matcher `compact`).
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
HOOK="$PLUGIN/hooks/compact-skill-note.py"
W=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT

raw() { printf '%s' "$1" | python3 -I "$HOOK" > "$W/out" 2> "$W/err"; RC=$?; }
run() { # transcript file [source] → RC, stdout in $W/out, stderr in $W/err
  raw "$(printf '{"hook_event_name":"SessionStart","source":"%s","transcript_path":"%s"}' "${2:-compact}" "$1")"
}
# One line of a transcript each, in the forms Claude Code writes
called() { printf '{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"now"},{"type":"tool_use","id":"t1","name":"Skill","input":{"skill":"%s","args":"#5"}}]}}\n' "$1"; }
typed() { printf '{"type":"user","message":{"role":"user","content":"<command-message>%s</command-message>\\n<command-name>%s</command-name>\\n<command-args>#5</command-args>"}}\n' "${1#/}" "$1"; }
said() { printf '{"type":"user","message":{"role":"user","content":"%s"}}\n' "$1"; }
silent() { assert_eq "$1" "0||" "$RC|$(cat "$W/out")|$(cat "$W/err")"; }
names() { # the skills of the printed line, as they stand between the colon and the end of the sentence
  sed -n 's/.*用過的 IDD skill：\([a-z、-]*\)。.*/\1/p' "$W/out"
}

# spectra-scenario: skill-section-reader / a session that used a skill of IDD is compacted / what the hook prints
echo "speaks"
{ said 'hello'; called issue-driven-dev:idd-all; called idd-diagnose; called issue-driven-dev:idd-verify; called idd-diagnose; } > "$W/t"
run "$W/t"
assert_eq "one line, exit 0, nothing on stderr" "0|1|" "$RC|$(grep -c '' "$W/out")|$(cat "$W/err")"
assert_eq "every skill of IDD the session used, the last used one first" "idd-diagnose、idd-verify、idd-all" "$(names)"
CMD=$(sed -n 's/.*`\(python3 -I [^`]*\)`.*/\1/p' "$W/out")
assert_grep "the command holds the folder of the plugin, not a variable that no shell has" "$(cd "$PLUGIN" && pwd)/scripts/skill-section.py" "$CMD"
assert_eq "the whole line: read the section before the step, and how" \
  "IDD（#905）：context 剛壓縮過，只留下每份 skill 的開頭，較早用的可能整份不見。這個 session 用過的 IDD skill：idd-diagnose、idd-verify、idd-all。不要憑摘要的記憶做：做每一步之前，先讀那一節。\`$CMD\` 印目錄，後面加上標題的開頭（用引號包起來）就印那一節；別的 skill 換掉最後的名稱。" "$(cat "$W/out")"
refute_output_grep "...so no variable is left" 'CLAUDE_PLUGIN_ROOT' "$W/out"
(cd "$W" && eval "$CMD") > "$W/toc" 2>&1; assert_exit "the command runs as it is written" 0 $?
assert_output_grep "...and prints the headings of the last used skill" '# /diagnose' "$W/toc"
mkdir -p "$W/my plugin/hooks" "$W/my plugin/scripts" "$W/my plugin/skills/idd-all"
cp "$HOOK" "$W/my plugin/hooks/" 2>/dev/null; cp "$PLUGIN/scripts/skill-section.py" "$W/my plugin/scripts/"; printf '# /idd-all\n' > "$W/my plugin/skills/idd-all/SKILL.md"
printf '{"source":"compact","transcript_path":"%s"}' "$W/t" | python3 -I "$W/my plugin/hooks/compact-skill-note.py" > "$W/out" 2>&1
CMD=$(sed -n 's/.*`\(python3 -I [^`]*\)`.*/\1/p' "$W/out")
(cd "$W" && eval "$CMD") > "$W/toc" 2>&1; assert_eq "...also from a folder with a space in its name" "0|idd-all" "$?|$(names)"

# spectra-scenario: skill-section-reader / a session that used a skill of IDD is compacted / when the hook speaks
for t in /idd-all idd-all /issue-driven-dev:idd-all issue-driven-dev:idd-all; do
  typed "$t" > "$W/t"; run "$W/t"; assert_eq "the user typed [$t]" idd-all "$(names)"
done
printf '{"type":"user","message":{"role":"user","content":[{"type":"text","text":"<command-name>/idd-close</command-name>\\n<command-message>idd-close</command-message>"}]}}\n' > "$W/t"
run "$W/t"; assert_eq "...also in a list of texts, the name first" idd-close "$(names)"
deep() { python3 -I -c 'print("""{"type":"user","text":"<command-name>","deep":""" + "[" * 100000 + "]" * 100000 + "}")'; }
{ printf 'not json "Skill"\n'; deep; called idd-list; deep; printf 'not json "Skill"\n{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Sk'; } > "$W/t"
run "$W/t"; assert_eq "lines it cannot read, before and after: they are left out, the others count" idd-list "$(names)"

echo "silent"
called idd-all > "$W/used"
for s in startup resume clear fork ''; do run "$W/used" "$s"; [ -n "$s" ] || raw "{\"transcript_path\":\"$W/used\"}"; silent "the session starts in another way [$s]"; done
{ said 'hello'; called superpowers:brainstorming; called other-plugin:idd-all; typed /compact; } > "$W/t"; run "$W/t"; silent "no skill of IDD was used"
{ called idd-nosuch; called '../idd-all'; called 'idd-all; rm x'; typed '/idd-all x'; } > "$W/t"; run "$W/t"; silent "a name that is no skill of this plugin is not printed"
{ said 'why does <command-name>/idd-all</command-name> fail?'
  printf '{"type":"attachment","attachment":{"text":"<command-name>/idd-all</command-name>"}}\n'
  printf '{"type":"system","content":"<command-name>/idd-all</command-name>"}\n'
  printf '{"type":"user","message":{"role":"user","content":[{"type":"tool_result","content":"<command-name>/idd-all</command-name>"}]}}\n'
  printf '{"type":"assistant","message":{"content":[{"type":"text","text":"<command-name>/idd-all</command-name>"},{"type":"tool_use","name":"Bash","input":{"skill":"idd-all","command":"Skill"}}]}}\n'
  printf '{"type":"assistant","isSidechain":true,"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"idd-all"}}]}}\n'; } > "$W/t"
run "$W/t"; silent "a text that only mentions a skill, and a skill that a subagent used"

echo "never fails"
if [ -c /dev/full ]; then   # not on macOS
  printf '{"source":"compact","transcript_path":"%s"}' "$W/used" | python3 -I "$HOOK" > /dev/full 2> "$W/err"; RC=$?
  assert_eq "the line cannot be written: exit 0" "0|" "$RC|$(cat "$W/err")"
fi
ln -s "$W/used" "$W/link"; run "$W/link"; silent "the transcript is a symlink"
mkfifo "$W/fifo"; exec 8<>"$W/fifo"; cat "$W/used" >&8; run "$W/fifo"; exec 8>&-; silent "...a pipe, also with text in it"
run "$W"; silent "...a folder"
run "$W/none"; silent "...not there"
: > "$W/empty"; run "$W/empty"; silent "...empty"
printf '\377\376"Skill"\n[]\n7\n{"message":7,"type":"user"}\n{"message":{"content":7},"type":"assistant"}\n{"type":"assistant","message":{"content":[7,{"type":"tool_use","name":"Skill","input":7},{"type":"tool_use","name":"Skill","input":{"skill":["idd-all"]}}]}}\n' > "$W/t"
run "$W/t"; silent "...with lines of another shape"
for bad in '' 'not json' '[]' '{"source":"compact"}' '{"source":"compact","transcript_path":7}' '{"source":"compact","transcript_path":""}' '{"source":["compact"],"transcript_path":"x"}'; do
  raw "$bad"; silent "input it cannot read [$bad]"
done

# A transcript of many megabytes: the beginning, where /idd-all was typed, and the end are read, and not the middle.
python3 -I - "$HOOK" "$W" <<'PY' > "$W/big"
import importlib.util, os, sys
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("note", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
line = '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"%s"}}]}}\n'
filler = ('x' * 99 + '\n') * 20
path = os.path.join(sys.argv[2], "big.jsonl")
open(path, "w").write(line % "idd-all" + filler + line % "idd-list" + filler + line % "idd-verify")
print("small: " + ",".join(m.used(path)))
m.HEAD, m.TAIL = 1000, 1000
print("big: " + ",".join(m.used(path)))
m.HEAD, m.TAIL = 50, os.path.getsize(path) - 50          # the two parts meet inside the first line
print("meet: " + ",".join(m.used(path)))
del os.O_NOFOLLOW, os.O_NONBLOCK                          # Python on Windows has neither
print("bare: " + ",".join(m.used(path)))
PY
assert_output_grep "every line of a small transcript counts" "small: idd-verify,idd-list,idd-all" "$W/big"
assert_output_grep "of a big one the beginning and the end count" "big: idd-verify,idd-all" "$W/big"
assert_output_grep "no line is lost where the two parts meet" "meet: idd-verify,idd-list,idd-all" "$W/big"
assert_output_grep "a Python without the two flags for the transcript reads it too" "bare: idd-verify,idd-list,idd-all" "$W/big"

# spectra-scenario: skill-section-reader / a session that used a skill of IDD is compacted / where the hook is wired
echo "wired"
WIRED=$(python3 -I - "$PLUGIN/hooks/hooks.json" <<'PY'
import json, sys
want = {"type": "command", "command": 'python3 -I "${CLAUDE_PLUGIN_ROOT}/hooks/compact-skill-note.py"', "timeout": 5}
hooks = json.load(open(sys.argv[1]))["hooks"]
print([(event, e.get("matcher"), h == want) for event, entries in hooks.items() for e in entries for h in e.get("hooks", [])
       if "compact-skill-note" in json.dumps(h)])
PY
)
assert_eq "hooks.json runs it on SessionStart after a compaction, and nowhere else" "[('SessionStart', 'compact', True)]" "$WIRED"

print_summary "compact-skill-note (#905)"
exit $?
