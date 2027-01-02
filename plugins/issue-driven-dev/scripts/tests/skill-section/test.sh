#!/usr/bin/env bash
# skill-section: one section of a skill can be read on its own after a context compaction (#905).
#
# Claude Code puts back only the beginning of a skill when it compacts the context, so the later steps of the long
# skills were gone. scripts/skill-section.py prints one section, and each long skill says so at its top. This suite runs
# the script on a made-up skill in a plugin of its own, and then on every section of every skill of this plugin and of
# many random ones (every-section.py, random-skills.py). Which headings a file has is read by a CommonMark parser there,
# and not by the script under test. The command in the text of the long skills is run as it is written there.
#
# Not checked here: whether a session follows the paragraph, and what Claude Code keeps of a skill.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
W=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT
python3 -c 'import markdown_it' 2>/dev/null || { echo "✗ markdown-it-py missing (scripts/requirements-egress.txt)" >&2; exit 1; }

# A plugin of its own, in a folder with a space in its name. No copy, no suite: every check below would fail alike.
DEMO="$W/my plugin"; mkdir -p "$DEMO/scripts" "$DEMO/skills/demo" "$DEMO/skills/long"
assert_file_exists "the script exists" "$PLUGIN/scripts/skill-section.py"
cp "$PLUGIN/scripts/skill-section.py" "$DEMO/scripts/" 2>/dev/null
SECTION="$DEMO/scripts/skill-section.py"
run() { (cd "$W" && python3 -I "$SECTION" "$@") > "$W/out" 2> "$W/err"; RC=$?; }
first() { head -1 "$W/out"; }
# The headings that stderr offers, without the numbers in front of them, with / between them
offered() { sed -n 's/^ *[0-9][0-9]* *[0-9,][0-9,]*  \(#.*\)$/\1/p' "$W/err" | paste -s -d / -; }

cat > "$DEMO/skills/demo/SKILL.md" <<'DEMO_END'
---
name: demo
description: |
  A made-up skill.
# a comment in the frontmatter
---

# /demo: a made-up skill

Before the first step.

## Phase 1: read

The text of phase 1.

```bash
# a comment in a code block
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/x.py"
```

### Step 0.5: the first

- in a list

  ```
  # in a code block that is indented
  ```

~~~~text
# in a block of tildes
```
# still in it: the line above is of another kind
~~~
# still in it: the line above is too short
~~~~

```markdown
> ```
# a quoted line does not end it either
```

### Step 0.5.1: the second

> ```
> # quoted, in a code block
> ```

> ```
> # the quotation ends below, and the code block with it

> ## quoted, outside a code block

### Step 0.6 the third

## Phase 2b

## Phase 2

### Output

the first output

### Output

the second output

## Phase 3: work

### Phase 3 in rest mode

the text in rest mode

## Phase 5c: push

## Phase 5: release

## Report

## Report and close

## 核心原則

沒有寫下來就不算。

## Tail

```
## in a code block that nothing ends
DEMO_END
cat > "$W/headings" <<'EOH'      # all headings of it
# /demo: a made-up skill
## Phase 1: read
### Step 0.5: the first
### Step 0.5.1: the second
### Step 0.6 the third
## Phase 2b
## Phase 2
### Output
### Output
## Phase 3: work
### Phase 3 in rest mode
## Phase 5c: push
## Phase 5: release
## Report
## Report and close
## 核心原則
## Tail
EOH
line_of() { grep -n -x -F -e "$1" "$DEMO/skills/demo/SKILL.md" | tail -1 | cut -d: -f1; }

# ── which section ───────────────────────────────────────────────────────────
# spectra-scenario: skill-section-reader / a later step is needed after a compaction / which section a text names
echo "which section"
picks() { # text, the heading that is printed first
  run demo "$1"; assert_eq "[$1] gives: $2" "0|$2|" "$RC|$(first)|$(cat "$W/err")"
}
picks 'Step 0.5' '### Step 0.5: the first'
picks 'Step 0.5.1' '### Step 0.5.1: the second'
picks 'Step 0.6' '### Step 0.6 the third'
picks 'Phase 2' '## Phase 2'
picks 'Phase 3: work' '## Phase 3: work'
picks 'Phase 5' '## Phase 5: release'
picks '## Phase 3:' '## Phase 3: work'
picks '### Phase 3' '### Phase 3 in rest mode'
picks 'Report' '## Report'
picks '核心' '## 核心原則'

run demo 'Phase 1'
assert_output_grep "the section holds the headings below its own" '### Step 0.6 the third' "$W/out"
refute_output_grep "...and ends before the next heading of its level" 'Phase 2b' "$W/out"
run demo 'Step 0.5'
refute_output_grep "a section ends before the next heading of the same level" 'the second' "$W/out"
run demo '核心'
assert_eq "the text is printed as it is in the file" "$(printf '## 核心原則\n\n沒有寫下來就不算。')" "$(cat "$W/out")"
(cd "$W" && LC_ALL=C python3 -I "$SECTION" demo '核心') > "$W/out" 2> "$W/err"
assert_grep "...in the C locale too" '沒有寫下來就不算。' "$(cat "$W/out")"

run demo 'Phase'
assert_eq "several headings begin with the text: exit 1, no section" "1|" "$RC|$(cat "$W/out")"
assert_eq "...and they are listed" '## Phase 1: read/## Phase 2b/## Phase 2/## Phase 3: work/### Phase 3 in rest mode/## Phase 5c: push/## Phase 5: release' "$(offered)"
run demo 'Phase 3'
assert_eq "two headings with the same number: both are listed" '1|## Phase 3: work/### Phase 3 in rest mode' "$RC|$(offered)"
run demo 'Step 0'
assert_eq "no heading begins with the text: exit 1, no section" "1|" "$RC|$(cat "$W/out")"
assert_eq "...and every heading is listed" "$(paste -s -d / - < "$W/headings")" "$(offered)"

run demo 'Output'
assert_eq "two headings with the same text: both are listed" '1|### Output/### Output' "$RC|$(offered)"
run demo 'Output' --from "$(line_of '### Output')"
assert_eq "...and --from with its line picks one" "0|the second output" "$RC|$(sed -n 3p "$W/out")"
OUTER=$(line_of '## Phase 3: work'); INNER=$(line_of '### Phase 3 in rest mode')
run demo 'Phase 3' --from "$OUTER"
assert_eq "one heading in the section of the other: the line of the outer one picks it" "0|## Phase 3: work/the text in rest mode" "$RC|$(first)/$(tail -2 "$W/out" | head -1)"
run demo 'Phase 3' --from "$INNER"
assert_eq "...and the line of the inner one picks that one" "0|### Phase 3 in rest mode" "$RC|$(first)"

# spectra-scenario: skill-section-reader / a later step is needed after a compaction / where a page begins
run demo 'Phase 3' --from "$((INNER + 2))"
assert_eq "a line inside both: the inner one, from that line on, and the first line printed says so" \
  "0|── skill-section: this page begins at line $((INNER + 2)), inside the section that starts at line $INNER|the text in rest mode" "$RC|$(first)|$(sed -n 2p "$W/out")"
run demo 'Phase 1' --from "$(line_of '## Phase 1: read')"
assert_eq "the line of the heading: nothing stands before the heading" "0|## Phase 1: read" "$RC|$(first)"

# The command in a section is run as it stands: the plugin's folder is filled in, as Claude Code does when it loads a skill.
run demo 'Phase 1'
assert_output_grep "the folder of the plugin is filled in" "python3 \"$DEMO/scripts/x.py\"" "$W/out"
refute_output_grep "...everywhere" 'CLAUDE_PLUGIN_ROOT' "$W/out"

# ── what counts as a heading ────────────────────────────────────────────────
# spectra-scenario: skill-section-reader / a later step is needed after a compaction / what counts as a heading
echo "what counts as a heading"
run demo
assert_eq "without a text the path of the file and the headings are printed" "0|$DEMO/skills/demo/SKILL.md" "$RC|$(first)"
sed -n 's/^ *[0-9][0-9]* *[0-9,][0-9,]*  \(#.*\)$/\1/p' "$W/out" > "$W/got"
assert_eq "...only the real ones: not the frontmatter, not a quotation, not a line of a code block" "" "$(diff "$W/headings" "$W/got")"
assert_grep_re "...and the ones a CommonMark parser finds in the same file" '^demo: .*, 0 wrong$' "$(python3 "$HERE/every-section.py" "$DEMO")"
sized() { assert_grep_re "...with its line and its size in characters: $1, $2" "^ *$(line_of "$1") +$2  $1\$" "$(cat "$W/out")"; }
sized '## Phase 2b' 13
sized '## Phase 3: work' 67                                 # with the section inside it
sized '## 核心原則' 20                                      # characters, not bytes

# ── pages ───────────────────────────────────────────────────────────────────
# spectra-scenario: skill-section-reader / a later step is needed after a compaction / a section longer than a page
echo "pages"
python3 -I - "$DEMO/skills/long/SKILL.md" <<'PY'
import sys
text = "規則" * 40                                          # 240 bytes: a page counts bytes, not characters
out = ["# /long", "", "## Text", ""]
out += ["%d %s" % (n, text) for n in range(100)]            # about 24,000 bytes, then a block that fills a page
out += ["```bash"] + ["# %d %s" % (n, text) for n in range(110)] + ["```", "after the block", "## Block `now`", "~~~"]
out += ["%d %s" % (n, text) for n in range(150)] + ["~~~"]  # one block, longer than a page
out += ["## One line", "before it", "x" * 27900] + ["after it"] * 20       # a line that a page has no room beside
open(sys.argv[1], "w", encoding="utf-8").write("\n".join(out) + "\n")
PY
GOES_ON='the section goes on. Next page: '
pages() { # heading → $W/pages with the text of all pages, $W/p1 $W/p2 …; N is how many
  N=0; : > "$W/pages"
  local cmd; cmd="$(printf 'python3 -I %q long %q' "$SECTION" "$1")"
  while [ -n "$cmd" ] && [ "$N" -lt 9 ]; do
    N=$((N + 1)); (cd "$W" && eval "$cmd") > "$W/p$N" 2>> "$W/err" || break
    cmd=$(sed -n "\$s/^.*$GOES_ON//p" "$W/p$N")          # the last line of a page names the next command
    grep -v '^── skill-section: ' "$W/p$N" >> "$W/pages"
  done
}
long_lines() { sed -n "$1" "$DEMO/skills/long/SKILL.md"; }
: > "$W/err"
pages 'Text'
assert_eq "a long section: every page is read with the command at the end of the one before" "$(long_lines '/^## Text/,/^after the block/p')" "$(cat "$W/pages")"
assert_eq "...in two pages, without an error" "2|" "$N|$(cat "$W/err")"
assert_eq "...the first ends before the code block that does not fit" '```bash' "$(sed -n 2p "$W/p2")"
pages 'Block'
assert_eq "a code block longer than a page is cut at the end of a line" "$(long_lines '/^## Block/,/^## One line/p' | sed '$d')" "$(cat "$W/pages")"
assert_eq "...in two pages" 2 "$N"
assert_grep_re "...and the next page says that it begins inside it" "this page begins at line [0-9]+, inside the section that starts at line [0-9]+ and the code block that starts at line [0-9]+\$" "$(sed -n 1p "$W/p2")"
for p in p1 p2; do assert_true "no page is longer than 28,000 bytes ($p)" '[ "$(wc -c < "$W/$p" | tr -d " ")" -le 28000 ]'; done
assert_grep "the heading in the next command cannot run anything: single quotes" "'## Block \`now\`'" "$(tail -1 "$W/p1")"
refute_output_grep "the last page names no next one" "$GOES_ON" "$W/p2"
pages 'One line'
assert_eq "a line that does not fit beside the lines of the script is printed whole" "$(long_lines '/^## One line/,$p')" "$(cat "$W/pages")"
assert_eq "...on a page of its own" "3|3" "$N|$(grep -c '' "$W/p2")"

# ── what it refuses ─────────────────────────────────────────────────────────
# spectra-scenario: skill-section-reader / a later step is needed after a compaction / what is refused
echo "refuses"
run nosuch; assert_eq "a skill the plugin does not have: exit 1" "1|" "$RC|$(cat "$W/out")"
assert_grep "...and the skills are listed" "demo, long" "$(cat "$W/err")"
mkdir -p "$W/skills/other"; printf '# other\n' > "$W/skills/other/SKILL.md"
run other; assert_eq "a skill of the working directory is not read" "1|skill-section: the plugin has no skill other. It has: demo, long" "$RC|$(cat "$W/err")"
for bad in '../demo' 'demo/../demo' '/etc' 'Demo' ''; do
  run "$bad"; assert_eq "not a skill name [$bad]: exit 2" "2|" "$RC|$(cat "$W/out")"
done
run; assert_exit "no skill: exit 2" 2 "$RC"
run demo ''; assert_exit "an empty heading: exit 2" 2 "$RC"
run demo 'Phase 1' --from; assert_exit "--from without a line: exit 2" 2 "$RC"
run demo 'Phase 1' --from ''; assert_exit "--from with an empty line: exit 2" 2 "$RC"
run demo 'Phase 1' --from x; assert_exit "--from with something else: exit 2" 2 "$RC"
run demo --from 3; assert_exit "--from without a heading: exit 2" 2 "$RC"
run demo 'Phase 2b' --from 1; assert_eq "--from with a line outside the section: exit 1, no text" "1|" "$RC|$(cat "$W/out")"
assert_eq "...and the reason and the section are named" "skill-section: line 1 is not in the section. Line, characters, heading:|## Phase 2b" "$(head -1 "$W/err")|$(offered)"

# ── every section ───────────────────────────────────────────────────────────
# spectra-scenario: skill-section-reader / a later step is needed after a compaction / every section of every skill
echo "every section of every skill"
every() { # plugin: one line for each of its skills in $W/every
  python3 "$HERE/every-section.py" "$1" > "$W/every"; assert_exit "the check ran" 0 $?
  assert_eq "...on every skill" "$(ls "$1"/skills/*/SKILL.md | grep -c .)" "$(grep -c . "$W/every")"
}
every "$PLUGIN"
while IFS= read -r line; do assert_grep_re "$line" ', 0 wrong$' "$line"; done < "$W/every"

# spectra-scenario: skill-section-reader / a later step is needed after a compaction / random skills
SEED=905; COUNT=300
mkdir -p "$W/random/scripts"; cp "$PLUGIN/scripts/skill-section.py" "$W/random/scripts/" 2>/dev/null
python3 -I "$HERE/random-skills.py" "$W/random/skills" "$SEED" "$COUNT"
every "$W/random"
BAD=$(grep -v ', 0 wrong$' "$W/every" | head -1)
assert_eq "$COUNT random skills: every section can be read (seed $SEED)" "$COUNT|" "$(grep -c . "$W/every")|$BAD"
[ -z "$BAD" ] || { echo "seed $SEED, $BAD:"; cut -c1-60 "$W/random/skills/${BAD%%:*}/SKILL.md"; }

# spectra-scenario: skill-section-reader / a step shows a comment that has a code block in it / the code blocks of every skill
echo "the code blocks of every skill"
python3 - "$PLUGIN" > "$W/blocks" <<'PY'
import glob, os, re, sys
from markdown_it import MarkdownIt
count = 0
for path in sorted(glob.glob(os.path.join(sys.argv[1], "skills/*/SKILL.md"))):
    with open(path, encoding="utf-8") as f:
        raw = f.read().split("\n")
    skill, body = os.path.basename(os.path.dirname(path)), raw.index("---", 1) + 1      # the frontmatter is no Markdown
    for t in MarkdownIt("commonmark").parse("\n" * body + "\n".join(raw[body:])):
        if t.type != "fence":
            continue
        (first, end), fence, count = t.map, r"[\s>]*" + re.escape(t.markup) + t.markup[0] + "*", count + 1
        if end - first < 2 or not re.fullmatch(fence + r"\s*", raw[end - 1]):
            print("%s: nothing ends the block of line %d" % (skill, first + 1))
        for i in range(first + 1, end - 1):
            if re.match(fence + r"\s*\w", raw[i]):
                print("%s: line %d begins a block in the block of line %d, and the end of it ends both" % (skill, i + 1, first + 1))
print("read: %s" % (count > 0))
PY
assert_eq "each is closed, and one that shows another has a longer fence" "read: True" "$(cat "$W/blocks")"

# spectra-scenario: skill-section-reader / the later steps are gone / the skills longer than 50,000 characters
echo "what the long skills say"
python3 -I - "$PLUGIN" > "$W/notes" <<'PY'
import glob, os, re, sys
COMMAND = 'python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/skill-section.py" %s "%s"'
NOTE = ("> **context 壓縮過之後（#905）**：這份檔案只剩開頭，後面步驟的規則不見了。不要憑摘要的記憶做：做每一步之前，先讀那一節。"
        "`" + COMMAND + "` 印出 %s；不給標題時印目錄。")
for path in sorted(glob.glob(os.path.join(sys.argv[1], "skills/*/SKILL.md"))):
    name, text = os.path.basename(os.path.dirname(path)), open(path, encoding="utf-8").read()
    if len(text) <= 50000:
        continue
    title = re.search(r"^# .*\n\n", text, re.M)
    note = text[title.end():].split("\n", 1)[0] if title else ""          # the first paragraph under the title
    step = re.search(r" \"([^\"`]+)\"`", note)
    step = step.group(1) if step else ""
    ok = step and note == NOTE % (name, step, step) and title.end() + len(note) <= 5000
    print("%s|%s|%s" % (name, "yes" if ok else "no", COMMAND % (name, step)))
PY
assert_true "some skills are that long" '[ -s "$W/notes" ]'
while IFS='|' read -r name ok command; do
  assert_eq "$name: the first paragraph under the title says how to read a step back" yes "$ok"
  (cd "$W" && export CLAUDE_PLUGIN_ROOT="$PLUGIN" && eval "$command") > "$W/out" 2>&1 < /dev/null; RC=$?
  assert_eq "$name: its command runs" 0 "$RC"
  assert_grep "$name: ...and prints a section" '## ' "$(first)"
done < "$W/notes"

print_summary "skill-section (#905)"
exit $?
