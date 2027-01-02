#!/usr/bin/env bash
# test.sh — a bash block that calls `abort` defines it, so the block stops when
# run as written (PsychQuant/issue-driven-development#656)
#
# Many bash blocks of the skills call `abort "…"`, or a function of their own whose
# name begins with `abort_`. Where the block did not define it, the shell printed
# "command not found" and went on to the next line: the stop did not happen. Each
# such block opens with its own definition. This suite reads every
# skills/*/SKILL.md and references/*.md (#437: a new file is covered without a
# list to keep) and checks, fence by fence, that a call is never left without a
# definition of the same name above it, then runs every definition in bash and
# zsh to see that it really stops.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS="$HERE/../../../skills"

. "$HERE/../../lib/assert-helpers.sh"

W="$(mktemp -d)" || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT

# scan <file> <defs-dir> → one line per (bash fence, name it calls):
#   <start-line>\t<name>\t<calls>\t<def-line or 0>\t<first-call-line>
# and each definition, its whole text, in <defs-dir>/<line>.<name>.
scan() {
  python3 -B - "$1" "$2" "$HERE/../../lib" <<'PY'
import os, re, sys
path, defs_out = sys.argv[1], sys.argv[2]
sys.path.insert(0, sys.argv[3])
from skillblocks import tool_call
os.makedirs(defs_out, exist_ok=True)
NAME = r'abort(?:_[A-Za-z0-9_]+)?'
# `)` before the name: a call on the same line as a case label (`*) abort "…" ;;`)
CALL = re.compile(r'(?:^|[;&|({)]\s*|\bthen\s+|\belse\s+|\bdo\s+)(' + NAME + r')(?=\s|$)')
DEF = re.compile(r'^\s*(' + NAME + r')\(\)\s*\{')
lines = open(path, encoding='utf-8').read().split('\n')
i = 0
while i < len(lines):
    m = re.match(r'^\s*```(\w*)', lines[i])
    if not m:
        i += 1
        continue
    j = i + 1
    while j < len(lines) and not re.match(r'^\s*```', lines[j]):
        j += 1
    # a block labelled text because it calls a tool of Claude holds shell all the same (#414)
    if m.group(1) == 'bash' or m.group(1) == 'text' and tool_call('\n'.join(lines[i + 1:j])):
        calls, defs, k = {}, {}, i + 1
        while k < j:
            s = lines[k].strip()
            d = DEF.match(s)
            if d:
                end = k
                if not s.endswith('}'):
                    while end < j and lines[end].strip() != '}':
                        end += 1
                defs.setdefault(d.group(1), k + 1)
                with open(os.path.join(defs_out, f'{k + 1}.{d.group(1)}'), 'w', encoding='utf-8') as fh:
                    fh.write('\n'.join(lines[k:end + 1]) + '\n')
                k = end + 1
                continue
            if not s.startswith('#'):
                for c in CALL.findall(s):
                    calls.setdefault(c, []).append(k + 1)
            k += 1
        for name, at in calls.items():
            print(f"{i + 1}\t{name}\t{len(at)}\t{defs.get(name, 0)}\t{at[0]}")
    i = j + 1
PY
}

# The scanner itself, on a file with one block of each shape.
cat > "$W/shapes.md" <<'MD'
```bash
case x in
  a) : ;;
  *) abort "in a case label" ;;
esac
```
```bash
true || abort_other "another name"
```
```bash
abort() { exit 1; }
true || abort_other "defined under another name"
```
```text
abort with: a block that is not bash
```
```text
true || abort "beside a tool call"
Skill(skill="idd-update")
```
MD
assert_eq "the scanner finds a call in a case label, a name of its own and one beside a tool call, and wants a definition of that name" \
  "1:abort:0 7:abort_other:0 10:abort_other:0 17:abort:0" \
  "$(scan "$W/shapes.md" "$W/shapes.defs" | awk -F'\t' '{printf "%s%s:%s:%s", (NR>1?" ":""), $1, $2, $4}')"

require "zsh is installed (the blocks run in the user's shell, usually zsh)" command -v zsh

total=0
for f in "$SKILLS"/*/SKILL.md "$SKILLS"/../references/*.md; do
  case "$f" in */SKILL.md) skill="$(basename "$(dirname "$f")")" ;; *) skill="$(basename "$f")" ;; esac
  scan "$f" "$W/$skill.defs" > "$W/$skill.tsv"; rc=$?
  [ "$rc" = 0 ] || { fail "$skill: scanned" "the scan exited $rc"; continue; }
  [ -s "$W/$skill.tsv" ] || continue
  echo "── $skill"
  while IFS=$'\t' read -r start name calls def first; do
    total=$((total + 1))
    if [ "$def" != 0 ] && [ "$def" -lt "$first" ]; then
      pass "$skill: block at line $start ($calls $name calls) defines $name above its first call"
    else
      fail "$skill: block at line $start ($calls $name calls) defines $name above its first call" \
        "first call at line $first, definition at line $def (0 = none)"
    fi
  done < "$W/$skill.tsv"

  # Every definition stops the block: message on stderr, a non-zero exit, the next line not reached.
  for d in "$W/$skill.defs"/*; do
    [ -f "$d" ] || continue
    at="$(basename "$d")"; name="${at#*.}"
    { cat "$d"; printf '%s "stop here"\necho REACHED\n' "$name"; } > "$W/run.sh"
    for sh in bash zsh; do
      "$sh" "$W/run.sh" > "$W/out" 2> "$W/err"; rc=$?
      assert_true "$skill $at under $sh: exits non-zero" "[ $rc -ne 0 ] && [ $rc -ne 127 ]"
      assert_output_grep "$skill $at under $sh: message on stderr" "stop here" "$W/err"
      refute_output_grep "$skill $at under $sh: the line after the call is not reached" "REACHED" "$W/out"
    done
  done
done
assert_true "the blocks of the skills were found (the scan is not empty)" "[ $total -ge 20 ]"

# #437: the block of idd-issue that checks the plugin of a source, run as written, with a plugin that is missing.
python3 - "$SKILLS/idd-issue/SKILL.md" > "$W/source.sh" <<'PY'
import re, sys
text = open(sys.argv[1], encoding='utf-8').read()
print(next(b for b in re.findall(r'```bash\n(.*?)\n```', text, re.S) if '# Source-type' in b).replace("'<SOURCE_TYPE>'", "'docx'"))
PY
mkdir -p "$W/root/scripts"; ln -s "$(type -P false)" "$W/root/scripts/check-plugin-presence.sh"
printf '\necho REACHED\n' >> "$W/source.sh"
for sh in bash zsh; do
  CLAUDE_PLUGIN_ROOT="$W/root" "$sh" "$W/source.sh" > "$W/out" 2> "$W/err"; rc=$?
  assert_exit "idd-issue under $sh: a .docx source without che-word-mcp stops" 1 "$rc"
  assert_output_grep "idd-issue under $sh: … names the source and the plugin" 'detected as .docx but `che-word-mcp` MCP plugin' "$W/err"
  assert_output_grep "idd-issue under $sh: … gives the install command" 'claude plugin install che-word-mcp@psychquant-claude-plugins' "$W/err"
  refute_output_grep "idd-issue under $sh: … and goes no further" REACHED "$W/out"
done

# What the bug looked like: without a definition the block goes on (this is the
# behaviour the checks above keep out of the skills).
printf 'abort "stop here"\necho REACHED\n' > "$W/undefined.sh"
bash "$W/undefined.sh" > "$W/out" 2>/dev/null
assert_output_grep "control: an undefined abort does not stop a bash block" "REACHED" "$W/out"

print_summary "skill-abort-defined"
