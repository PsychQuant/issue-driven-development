#!/usr/bin/env bash
# test.sh — a bash block that calls `abort` defines it, so the block stops when
# run as written (PsychQuant/issue-driven-development#656)
#
# idd-all, idd-all-chain and idd-implement call `abort "…"` in many bash blocks.
# Where the block did not define it, the shell printed "command not found" and
# went on to the next line: the stop did not happen. Each such block now opens
# with its own definition. This suite reads the three SKILL.md files and checks,
# fence by fence, that a call is never left without a definition above it, then
# runs every definition in bash and zsh to see that it really stops.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS="$HERE/../../../skills"

. "$HERE/../../lib/assert-helpers.sh"

W="$(mktemp -d)" || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT

# scan <SKILL.md> → one line per bash fence that calls abort:
#   <start-line>\t<calls>\t<def-line or 0>\t<first-call-line>
# and the definition lines themselves in $W/<skill>.defs (one per fence that has one).
scan() {
  python3 - "$1" "$2" <<'PY'
import re, sys
path, defs_out = sys.argv[1], sys.argv[2]
CALL = re.compile(r'(^|[;&|({]\s*|\bthen\s+|\belse\s+|\bdo\s+)abort(\s|$)')
DEF = re.compile(r'^\s*abort\(\)\s*\{')
lines = open(path, encoding='utf-8').read().split('\n')
defs = []
i = 0
while i < len(lines):
    m = re.match(r'^\s*```(\w*)', lines[i])
    if not m:
        i += 1
        continue
    j = i + 1
    while j < len(lines) and not re.match(r'^\s*```', lines[j]):
        j += 1
    if m.group(1) == 'bash':
        calls, def_line = [], 0
        for k in range(i + 1, j):
            s = lines[k].strip()
            if DEF.match(s):
                if not def_line:
                    def_line = k + 1
                    defs.append(s)
                continue
            if s.startswith('#'):
                continue
            if CALL.search(s):
                calls.append(k + 1)
        if calls:
            print(f"{i + 1}\t{len(calls)}\t{def_line}\t{calls[0]}")
    i = j + 1
open(defs_out, 'w', encoding='utf-8').write('\n'.join(defs) + ('\n' if defs else ''))
PY
}

require "zsh is installed (the blocks run in the user's shell, usually zsh)" command -v zsh

for skill in idd-all idd-all-chain idd-implement; do
  echo "── $skill"
  f="$SKILLS/$skill/SKILL.md"
  scan "$f" "$W/$skill.defs" > "$W/$skill.tsv"
  assert_exit "$skill: SKILL.md scanned" 0 $?
  n="$(wc -l < "$W/$skill.tsv" | tr -d ' ')"
  assert_true "$skill: at least one bash block calls abort (the scan is not empty)" "[ \"$n\" -ge 1 ]"

  while IFS=$'\t' read -r start calls def first; do
    [ -n "$start" ] || continue
    if [ "$def" != 0 ] && [ "$def" -lt "$first" ]; then
      pass "$skill: block at line $start ($calls abort calls) defines abort above its first call"
    else
      fail "$skill: block at line $start ($calls abort calls) defines abort above its first call" \
        "first call at line $first, definition at line $def (0 = none)"
    fi
  done < "$W/$skill.tsv"

  # Every definition stops the block: message on stderr, a non-zero exit, the next line not reached.
  d=0
  while IFS= read -r def; do
    [ -n "$def" ] || continue
    d=$((d + 1))
    printf '%s\nabort "stop here"\necho REACHED\n' "$def" > "$W/run.sh"
    for sh in bash zsh; do
      command -v "$sh" >/dev/null 2>&1 || continue
      "$sh" "$W/run.sh" > "$W/out" 2> "$W/err"; rc=$?
      assert_true "$skill def $d under $sh: exits non-zero" "[ $rc -ne 0 ] && [ $rc -ne 127 ]"
      assert_output_grep "$skill def $d under $sh: message on stderr" "ABORT: stop here" "$W/err"
      refute_output_grep "$skill def $d under $sh: the line after abort is not reached" "REACHED" "$W/out"
    done
  done < "$W/$skill.defs"
done

# What the bug looked like: without a definition the block goes on (this is the
# behaviour the checks above keep out of the three skills).
printf 'abort "stop here"\necho REACHED\n' > "$W/undefined.sh"
bash "$W/undefined.sh" > "$W/out" 2>/dev/null
assert_output_grep "control: an undefined abort does not stop a bash block" "REACHED" "$W/out"

print_summary "skill-abort-defined"
