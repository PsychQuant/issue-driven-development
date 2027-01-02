#!/usr/bin/env bash
# plain-summary suite (#352): an issue body, a Diagnosis and a verify report open with three to five plain lines, and
# everything else stands word for word in one fold below them.
#
# The templates are taken out of the three SKILL.md files as they are written; the two that are built by a bash block are
# RUN. What the readers of these texts do with the fold is checked where each reader has its suite: idd-update-splice,
# residue-prepend-note, verify-gate, in-place-correction.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
SK="$PLUGIN/skills"
REF="$PLUGIN/references/plain-summary.md"
W=$(mktemp -d "${TMPDIR:-/tmp}/plain-summary-XXXXXX") || exit 1
trap 'rm -rf "$W"' EXIT
python3 -c 'import markdown_it' 2>/dev/null || { echo "✗ markdown-it-py missing (scripts/requirements-egress.txt)" >&2; exit 1; }

# The shape of a text: what stands above the fold, in it and below it. One line for each heading, bold label of a list item
# and line of interest.
cat > "$W/shape.py" <<'PY'
import re, sys
title, text = sys.argv[1], open(sys.argv[2], encoding="utf-8").read().rstrip("\n")
lines = text.split("\n")
start = lines.index("<details>")
name = re.fullmatch(r"<summary>([^<>]+)</summary>", lines[start + 1])
end = len(lines) - 1 - lines[::-1].index("</details>")
assert name and lines[start - 1] == "" and lines[start + 2] == "" and lines[end - 1] == "", "the blank lines of the fold"
assert end == len(lines) - 1 or lines[end + 1] == "", "a blank line after the fold"
above, within, below = lines[:start], lines[start + 2:end], lines[end + 1:]
top = above.index(title)
rest = above[top + 1:]
items = rest[1:next((k for k, l in enumerate(rest) if k and not l.startswith("- ")), len(rest))]
def heads(part):
    return " ".join(re.sub(r"[^\w#]+$", "", l.split(" — ")[0].split("（")[0]).replace(" ", "_") for l in part if re.match(r"#{2,6} ", l))
print("first=" + next(l for l in above if l.strip()))
print("items=%d" % len(items))
print("labels=" + " ".join(re.match(r"- \*\*(.+?)\*\*：", l).group(1) for l in items))
print("above=" + heads(rest))
print("fold=" + name.group(1))
print("within=" + heads(within))
print("below=" + heads(below))
print("details=%d" % sum("<details" in l for l in lines))
PY
shape() { python3 "$W/shape.py" "$1" "$2" > "$W/shape" 2> "$W/err" || cat "$W/err" >> "$W/shape"; }   # heading of the summary, file
has() { assert_eq "$1" "$3" "$(sed -n "s/^$2=//p" "$W/shape")"; }   # name, field, expected
three_to_five() { case "$(sed -n 's/^items=//p' "$W/shape")" in 3|4|5) pass "$1" ;; *) fail "$1" "items: $(cat "$W/shape")" ;; esac; }
bash_after() { # file, heading → the first bash block below it that holds the text $3
  awk -v h="$2" -v t="$3" 'index($0, h) && !on { on = 1; next } on && /^```bash/ { f = 1; buf = ""; next } f && /^```/ { if (index(buf, t)) { printf "%s", buf; exit } f = 0; next } f { buf = buf $0 "\n" }' "$1"
}
md_after() { # file, text of a line → the first markdown block below it, without the comments of the template
  awk -v h="$2" 'index($0, h) && !on { on = 1; next } on && /^```markdown/ { f = 1; next } f && /^```/ { exit } f' "$1"
}

echo "A. the templates"
# spectra-scenario: plain-summary / A person opens an issue that went through the pipeline / what each template holds
bash_after "$SK/idd-issue/SKILL.md" '#### 3.A — Single repo creation' 'BODY="$(cat' > "$W/a.sh"
bash -c "$(cat "$W/a.sh")"$'\nprintf "%s\\n" "$BODY"' > "$W/issue.md" 2> "$W/err"
shape '## 摘要' "$W/issue.md"
has "issue body: nothing above the summary" first "## 摘要"
three_to_five "issue body: three to five lines"
has "issue body: their labels" labels "問題 要的結果 怎麼算完成 要你做的事"
has "issue body: nothing between the summary and the fold" above ""
has "issue body: the name of the fold" fold "原文與細節"
has "issue body: the sections as they were, in the fold" within "##_Problem ##_Type ##_Expected ##_Actual ##_Impact"
has "issue body: nothing below the fold" below ""
has "issue body: one fold" details 1
assert_output_grep "issue body: the verbatim quote is in it" '> **Original text**:' "$W/issue.md"

printf '> the first line\n>\n> - [ ] a box\n' > "$W/quote"
bash_after "$SK/idd-issue/SKILL.md" '**`--from-discussion`（#372）**' 'PROVENANCE_SOURCE_LINE' > "$W/b.sh"
disc() { # quote file → the body, its exit status
  DISC_QUOTE_FILE="$1" PROVENANCE_SOURCE_LINE='> Source: a discussion' bash -c "$(cat "$W/b.sh")"$'\nprintf "%s\\n" "$BODY"' 2> "$W/err"
}
disc "$W/quote" > "$W/disc.md"
shape '## 摘要' "$W/disc.md"
has "issue from a discussion: nothing above the summary" first "## 摘要"
has "issue from a discussion: the same labels" labels "問題 要的結果 怎麼算完成 要你做的事"
has "issue from a discussion: the fold" fold "原文與細節"
has "issue from a discussion: the other sections are in the fold" within "##_Problem"
# the text of somebody else cannot end the fold, whatever it holds: it stands below it (PR #1012, rounds 1 and 2)
# spectra-scenario: plain-summary / An issue from a discussion / where the quotation goes
has "issue from a discussion: the quotation stands below the fold" below "##_Provenance"
FRAME="$(python3 -c 'import sys; body, post = (open(p, encoding="utf-8").read() for p in sys.argv[1:]); assert body.endswith(post); sys.stdout.write(body[:-len(post)] + "|")' "$W/disc.md" "$W/quote")"
n=0
for post in '> write `</details>` below it' $'> a\n> </details>\n>\n> ## Problem\n> b' $'> <details>\n> <summary>log</summary>\n>\n> x' $'> <!--\n> x' $'>     </details>\n>\n> x' \
  $'> - - - - - - - - - - - - </details>\n>\n> ## Problem' '> >>>>>>>>>>>>>>>>>>> </details>' $'> <source "\n> `x>\n> y </details>`\n>\n> ## Problem'; do
  n=$((n + 1)); printf '%s\n' "$post" > "$W/post$n"
  assert_eq "another post ($n): the same text above it, and the post word for word" "${FRAME%|}$post" "$(disc "$W/post$n")"
done
printf '> no line end' > "$W/post"; assert_eq "a quote file without a line end at its end: the same" "${FRAME%|}> no line end" "$(disc "$W/post")"

md_after "$SK/idd-diagnose/SKILL.md" '### Step 3: 輸出 Diagnosis Report' > "$W/diag.md"
shape '### 摘要' "$W/diag.md"
has "Diagnosis: its heading stays the first line" first "## Diagnosis"
three_to_five "Diagnosis: three to five lines"
has "Diagnosis: nothing between the summary and the fold" above ""
has "Diagnosis: the labels" labels "原因 做法 風險 要你做的事"
has "Diagnosis: the name of the fold" fold "完整診斷"
has "Diagnosis: every section as it was, in the fold" within "###_Type ###_Root_Cause_/_Analysis ###_Existing_work ###_Premise ###_Impact ###_Strategy ###_Conflict_Class ###_Complexity ###_Risks ###_Residue"
has "Diagnosis: nothing below the fold" below ""

md_after "$SK/idd-verify/SKILL.md" '格式（本地 / branch mode）' > "$W/local.md"
md_after "$SK/idd-verify/SKILL.md" '格式（PR mode' > "$W/pr.md"
for v in local pr; do
  shape '### 摘要' "$W/$v.md"
  three_to_five "verify report ($v): three to five lines"
  has "verify report ($v): the labels" labels "結果 還要修的 要你做的事"
  has "verify report ($v): the name of the fold" fold "審查細節"
  has "verify report ($v): nothing below the fold" below ""
  for l in 'R / T reviewers completed' '**PASS / FAIL**' '**Reviewed**:' 'X / Y requirements addressed'; do
    assert_eq "verify report ($v): '$l' stands above the fold" above "$(awk -v l="$l" '/^<details>/ { f = 1 } index($0, l) == 1 { print f ? "in the fold" : "above"; exit }' "$W/$v.md")"
  done
done
shape '### 摘要' "$W/local.md"
has "verify report (local): the title stays the first line" first "## Verify: #NNN"
has "verify report (local): between the summary and the fold" above "###_Engine ###_Aggregate ###_要求覆蓋率"
has "verify report (local): in the fold" within "###_Findings ###_Scope_Check"
shape '### 摘要' "$W/pr.md"
has "verify report (PR): the title stays the first line" first "## Verify Report — PR #PPP"
has "verify report (PR): between the summary and the fold" above "###_Engine ###_Aggregate ###_Scope_coverage"
has "verify report (PR): the section of every issue, in the fold" within "###_#98 ###_#105"

echo "B. idd-update writes Current Status below the fold of both issue templates"
for v in issue disc; do
  IDD_NEW_STATUS=$'---\n\n## Current Status\n\n**Phase**: created' python3 "$PLUGIN/scripts/lib/current_status_splice.py" < "$W/$v.md" > "$W/out" 2> "$W/err"; rc=$?
  assert_eq "$v: written, the body above it unchanged" "0|$(cat "$W/$v.md")" "$rc|$(sed -n '/^## Current Status$/q;p' "$W/out" | sed '$d' | sed '$d' | sed '$d')"
done

echo "C. the block idd-diagnose Step 3.4 adds goes into the fold"
# spectra-scenario: plain-summary / The Vagueness Pre-check of a folded Diagnosis / where the block goes
BLOCK=$'\n### Vagueness Pre-check\n\n- **V1**: 2\n'
IN=$'\n\n### Vagueness Pre-check\n\n- **V1**: 2'
into() { printf '%s' "$1" | IDD_BLOCK="${2-$BLOCK}" python3 -I "$PLUGIN/scripts/lib/summary_fold.py" put 2> "$W/err"; }
TOP=$'## Diagnosis\n\n### 摘要\n\n- **原因**：x\n\n<details>\n<summary>完整診斷</summary>\n\n### Residue\n(none)'
END=$'\n\n</details>'
FOOT=$'\n\n---\n_Generated by [Claude Code](https://example.com/x)_'
assert_eq "C1 above the end of the fold" "$TOP$IN$END" "$(into "$TOP$END")"
assert_eq "C2 … with the two lines of a cloud session below it" "$TOP$IN$END$FOOT" "$(into "$TOP$END$FOOT")"
OWN=$'\n\n<details><summary>the table</summary>\n\n| a |\n|---|\n\n</details>'
assert_eq "C3 … with a <details> of its own in the fold" "$TOP$OWN$IN$END" "$(into "$TOP$OWN$END")"
AFTER=$'\n\n### Proposed Corrections\n| a |\n|---|\n\n<details>\n<summary>text</summary>\n\nx\n\n</details>'
assert_eq "C4 … with a section and a <details> after it" "$TOP$IN$END$AFTER" "$(into "$TOP$END$AFTER")"
CODE=$'\n\n```html\n<details>\n```\n\nwrite `<details>` above it'
assert_eq "C5 a <details> in code opens nothing" "$TOP$CODE$IN$END" "$(into "$TOP$CODE$END")"
assert_eq "C6 in English" "${TOP/完整診斷/Full diagnosis}$IN$END" "$(into "${TOP/完整診斷/Full diagnosis}$END")"
assert_eq "C7 CRLF: the lines that were there keep theirs" "$(printf '%s' "$TOP" | sed 's/$/\r/')$IN"$'\n\n</details>\r' "$(into "$(printf '%s' "$TOP$END" | sed 's/$/\r/')")"
OLD=$'## Diagnosis\n\n### Residue\n(none)'
assert_eq "C8 no fold: at the end, as before" "$OLD$IN" "$(into "$OLD")"
assert_eq "C9 … with the two lines of a cloud session" "$OLD$FOOT$IN" "$(into "$OLD$FOOT")"
assert_eq "C10 a <details> that is not the fold: at the end, as a heading of its own" "$OLD$OWN$IN" "$(into "$OLD$OWN")"
QUOTED=$'## Diagnosis\n\n```markdown\n<details>\n<summary>完整診斷</summary>\n\nx\n\n</details>\n```'
assert_eq "C11 a fold shown in a code block is not the fold" "$QUOTED$IN" "$(into "$QUOTED")"
assert_eq "C12 a fold that is never closed: at the end" "$TOP$IN" "$(into "$TOP")"
assert_eq "C13 an empty comment" "### Vagueness Pre-check"$'\n\n- **V1**: 2' "$(into "")"
OUT=$(into "$TOP$END" " "); RC=$?
assert_eq "C14 no block: exit 2, nothing printed" "2|" "$RC|$OUT"
TWO="$(into "$(into "$TOP$END")" $'\n### Vagueness Pre-check\n\n- **V1**: 1')"
assert_eq "C15 a second one goes below the first" "$TOP$IN"$'\n\n### Vagueness Pre-check\n\n- **V1**: 1'"$END" "$TWO"
# code that is not at the left edge of the comment is code too (PR #1012, round 1)
while IFS='|' read -r name text; do
  text=$'\n\n'"$(printf '%b' "$text")"
  assert_eq "C16 $name" "$TOP$text$IN$END" "$(into "$TOP$text$END")"
done <<'EOF'
a </details> in a code block of a list item|- a\n\n    ```html\n    </details>\n    ```
a code block that opens right behind the mark of the list item|- ```\n  </details>\n  ```\n- b
… with nothing of the kind in it|- ```\n  x\n  ```\n- b
a code block in a quote|> ```html\n> </details>\n> ```
a code span over two lines|write `a\nb </details>` here
EOF
assert_eq "C17 no blank line above the </details>" "$TOP$IN$END" "$(into "$TOP"$'\n</details>')"
# #580: a python3 without the parser at the front of PATH, from a project's .venv/bin for example. The whole step, as its block
# runs it with the real scripts; gh is a stand-in that keeps the one comment in $W/comment
# spectra-scenario: mention-markdown-safety / A project's virtual environment stands first on PATH / what the steps write then
mkdir "$W/bin" "$W/nopy"; export W
cat > "$W/bin/gh" <<'STUB'
#!/usr/bin/env bash
case " $* " in *" PATCH "*) jq -j .body > "$W/sent" && mv "$W/sent" "$W/comment"; echo "https://github.com/o/r/issues/7#issuecomment-9"; exit ;; esac
while [ $# -gt 1 ]; do [ "$1" != --jq ] || { jq -Rsr '{body: ., html_url: "https://github.com/o/r/issues/7#issuecomment-9"} | '"$2" < "$W/comment"; exit; }; shift; done
exit 1
STUB
chmod +x "$W/bin/gh"
for d in $(printf '%s' "$PATH" | tr ':' ' '); do for f in "$d"/*; do case "${f##*/}" in python*) ;; *) [ -e "$W/nopy/${f##*/}" ] || ln -s "$f" "$W/nopy/${f##*/}" ;; esac; done; done
python3 -m venv --without-pip "$W/venv" || exit 1
VENV="$W/venv/bin:$W/bin"
bash_after "$SK/idd-diagnose/SKILL.md" '#### E. Audit trail PATCH' 'AUDIT_BLOCK' | sed 's/^COMMENT_ID=<.*/COMMENT_ID=9/' \
  | awk '{ print } /^fi$/ && !done { print "AUDIT_BLOCK=\"$AUDIT_BLOCK\"$REC"; done = 1 }' > "$W/step34.sh"   # Step 3.4 F: the record goes behind the audit
step34() { # PATH, comment → the exit status, and the comment after it
  printf '%s' "$2" > "$W/comment"
  PATH="$1" CLAUDE_PLUGIN_ROOT="$PLUGIN" IDD_CLAUDE_JSON="$W/none" GITHUB_REPO=o/r SCRUB_LEVEL=warn trigger=true V1=5 REC=$'\n#### Layer V Deferred Record\n\n- **Reason**: unattended-auto-Step-3.4-layerV-deferred\n' \
    "$BASH" "$W/step34.sh" > "$W/out" 2> "$W/err"; echo "$?"; cat "$W/comment"
}
FOLDED="${TOP/- \*\*原因\*\*：x/- **原因**：x$'\n'- **要你做的事**：沒有}"$'\n\nsee @alice and @bob-2'"$END"
ASKED="$(step34 "$W/bin:$PATH" "$FOLDED")"
assert_eq "C18 Step 3.4 with a deferred record: the audit ends the fold, and the summary asks" "0|### V|####|</d|0" \
  "${ASKED%%$'\n'*}|$(printf '%s\n' "$ASKED" | grep -oE '^(### V|####|</d)' | paste -sd '|' -)|$(printf '%s\n' "$ASKED" | grep -c '：沒有$')"
assert_eq "C18 … the first python3 has no Markdown parser, a later one on PATH has: the same" "$ASKED" "$(step34 "$VENV:$PATH" "$FOLDED")"
for body in "$FOLDED" "$OLD"; do
  assert_eq "C18 … no python3 on PATH has it: the step stops, and the comment is as it was" "1"$'\n'"$body" "$(step34 "$VENV:$W/nopy" "$body")"
  assert_eq "C18 … it says what is missing" "1|1" "$(grep -c 'no python3 on PATH has markdown-it-py' "$W/err")|$(grep -c '^✗ audit 沒有寫進' "$W/err")"
done
bare() { printf '%s' "$TOP$END" | PATH="$1" IDD_BLOCK="$BLOCK" python3 -I "$PLUGIN/scripts/lib/summary_fold.py" put 2> "$W/err"; }   # the PATH it looks at
OUT=$(bare "$VENV:$W/nopy"); RC=$?
assert_eq "C19 summary_fold.py alone, no python3 on PATH has one: exit 4, nothing printed, and the reason" "4||1" "$RC|$OUT|$(grep -c 'no python3 on PATH has markdown-it-py' "$W/err")"
# a parser of another version counts as none: it may find other folds (this one finds nothing)
python3 -m venv --without-pip "$W/venv3" && SITE="$("$W/venv3/bin/python3" -c 'import site; print(site.getsitepackages()[0])')" && mkdir "$SITE/markdown_it" || exit 1
printf '__version__ = "3.0.0"\nclass MarkdownIt:\n    def __init__(self, *a): pass\n    def enable(self, *a): return self\n    def parse(self, *a): return []\n' > "$SITE/markdown_it/__init__.py"
assert_eq "C21 Step 3.4, the first python3 has the parser in another version, a later one the pinned one: as C18" "$ASKED" "$(step34 "$W/venv3/bin:$W/bin:$PATH" "$FOLDED")"
cp -R "$PLUGIN/scripts/lib" "$W/lib"; rm -rf "$W/lib/__pycache__"
printf '%s' "$TOP$END" | PATH="$VENV:$PATH" IDD_BLOCK="$BLOCK" python3 -I "$W/lib/summary_fold.py" put > "$W/out" 2>&1
assert_eq "C22 asking another python3 leaves no compiled file behind" "$TOP$IN$END|" "$(cat "$W/out")|$(ls "$W/lib/__pycache__" 2>/dev/null)"
# text anybody can write takes no time that grows with its square (PR #1012, round 2)
python3 - "$PLUGIN/scripts" > "$W/out" 2>&1 <<'PY2'; rc=$?
import os, subprocess, sys
top = "## 摘要\n\n- **要你做的事**：y%sz\n\n<details>\n<summary>原文與細節</summary>\n\n%s\n\n</details>\n\n### Clarity Surface\n\n| Status |\n|---|\n| surfaced |\n"
for text in ("<" + "a" * 60000, "<!--" * 15000):
    for command, body in (("clarity-rows.py summary", top % (" ", "<div>\n" + text)), ("clarity-rows.py summary", top % (" " * 60000, "x")), ("lib/current_status_splice.py", "<div>\n" + text)):
        name, *rest = command.split()
        subprocess.run([sys.executable, sys.argv[1] + "/" + name] + rest, input=body.encode(), env=dict(os.environ, IDD_NEW_STATUS="## Current Status"), timeout=20, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY2
assert_eq "C20 a long tag, many open comments, many blanks: done in a few seconds" "0|" "$rc|$(tail -n 1 "$W/out")"

echo "D. what the summary asks of a person after a later step"
# spectra-scenario: plain-summary / A later step leaves something to do / what the summary asks then
item() { grep -E '^- \*\*(要你做的事|What you need to do)\*\*' | sed -E 's/^- \*\*[^*]*\*\*(：|:) *//'; }
with_item() { printf '%s' "${TOP/- \*\*原因\*\*：x/- **原因**：x$'\n'$1}$END"; }   # a Diagnosis whose summary has the item $1
REC="$BLOCK"$'\n#### Layer V Deferred Record\n\n- **Reason**: unattended-auto-Step-3.4-layerV-deferred\n'
OUT="$(into "$(with_item '- **要你做的事**：沒有')" "$REC")"
assert_grep "D1 a deferred record: the item asks a person to look at it" "要補充就用 \`/idd-clarify\`" "$(printf '%s\n' "$OUT" | item)"
refute_grep "D2 … and no longer says that there is nothing" "；沒有" "$(printf '%s\n' "$OUT" | item)"
assert_eq "D3 … the record is the last section of the fold" "#### Layer V Deferred Record|</details>" "$(printf '%s\n' "$OUT" | grep -E '^(#|</d)' | tail -n 2 | paste -sd '|' -)"
assert_eq "D4 … and nothing else changed" "" "$(diff <(into "$(with_item '- **要你做的事**：沒有')" $'\n### Vagueness Pre-check\n\n- **V1**: 2\n\n#### Another\n\n- **Reason**: unattended-auto-Step-3.4-layerV-deferred\n' | grep -v '^- \*\*要你\|^####') <(printf '%s\n' "$OUT" | grep -v '^- \*\*要你\|^####'))"
assert_grep "D5 what was asked before is kept, behind it" "；選一個做法。" "$(into "$(with_item '- **要你做的事**：選一個做法。')" "$REC" | item)"
for word in Nothing. None; do
  assert_eq "D6 in English, in place of $word" "Part of the request is unclear|to add to it" "$(into "$(with_item "- **What you need to do**: $word")" "$REC" | item | sed -E 's/^(Part of the request is unclear).*(to add to it)$/\1|\2/')"
done
assert_eq "D7 a block without the record leaves the item" "沒有" "$(into "$(with_item '- **要你做的事**：沒有')" | item)"
assert_eq "D8 a second time changes nothing" "$(printf '%s\n' "$OUT" | item)" "$(into "$OUT" "$REC" | item)"
assert_eq "D9 an older Diagnosis without a summary gets the record, and no summary" "$OLD"$'\n\n'"$(printf '%s' "$REC" | sed '1d')" "$(into "$OLD" "$REC")"
todo() { printf '%s' "$1" | IDD_TODO="$2" python3 -I "$PLUGIN/scripts/lib/summary_fold.py" todo 2> "$W/err"; }
assert_eq "D10 a sentence of the caller (Proposed Corrections)" "看那張表" "$(todo "$(with_item '- **要你做的事**：沒有')" '看那張表' | item)"
assert_eq "D11 a line of that form in the fold is not the item" "$(with_item '- y')" "$(todo "$(with_item '- y')" '看那張表')"
IN_FOLD="$TOP"$'\n\n- **要你做的事**：沒有'"$END"
assert_eq "D12 … also when there is no other" "$IN_FOLD" "$(todo "$IN_FOLD" '看那張表')"
assert_grep "D13 idd-diagnose Step 3.8 does it for the table nobody was asked about" 'summary_fold.py" todo' "$(grep 'unattended 只列不做' "$SK/idd-diagnose/SKILL.md")"
# what it cannot find it does not change, and it says so; what is there is not lost
NOT='the summary was not changed'
for body in "$(with_item '- **要你做的事：**沒有')" "$(with_item '* **要你做的事**：沒有')" "$(with_item '- **要你做的事**：沒有' | sed 's/^### Residue/use <details> here\n\n&/')"; do
  OUT="$(into "$body" "$REC")"; RC=$?
  assert_eq "D14 a summary that cannot be changed: the record is added, and one line says so" "0|1|1|1" "$RC|$(printf '%s\n' "$OUT" | grep -c '^#### Layer V Deferred Record')|$(printf '%s\n' "$OUT" | grep -c '沒有$')|$(grep -c "$NOT" "$W/err")"
done
into "$OLD" "$REC" > "$W/out"; assert_eq "D15 … a Diagnosis without a summary is none of them" "" "$(cat "$W/err")"
assert_eq "D16 None is nothing too" "see the table" "$(todo "$(with_item '- **What you need to do**: None')" 'see the table' | item)"

echo "E. random texts, through what the skills run (references/spec-wrapper.md step 7)"
awk '/^(FOLD_END|RESIDUE_CONTENT)=\$\(printf/ { on = 1 } on { print; if ($0 !~ /\\[[:space:]]*$/) on = 0 }' "$SK/idd-close/SKILL.md" > "$W/residue.sh"
for mode in put residue; do
  OUT=$(python3 "$HERE/random_folds.py" "$mode" --plugin "$PLUGIN" --script "$W/residue.sh" 2>&1); rc=$?
  assert_eq "E $mode: ${OUT%%$'\n'*}" "0" "$rc$([ "$rc" = 0 ] || printf '\n%s' "$OUT")"
done

echo "F. what the skills say"
assert_file_exists "the shared rules" "$REF"
for s in idd-issue idd-diagnose idd-verify idd-edit; do
  assert_output_grep "$s points to them" 'references/plain-summary.md' "$SK/$s/SKILL.md"
done
assert_output_grep "the three places are a closed list" "封閉列舉" "$REF"
RULES="$(sed -n '/^\*\*這兩份樣板是/,/^格式（PR mode/p' "$SK/idd-verify/SKILL.md")"
for w in 結論 判定 'Process Gaps' 'cross-model pass incomplete' 'N / M reviewers' 'N / M requirements addressed'; do
  assert_grep "idd-verify: the summary does not use '$w'" "$w" "$(printf '%s\n' "$RULES" | grep '^- `### 摘要`')"
done

print_summary "plain-summary (#352)"
