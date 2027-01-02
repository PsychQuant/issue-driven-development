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
DISC_QUOTE_FILE="$W/quote" PROVENANCE_SOURCE_LINE='> Source: a discussion' bash -c "$(cat "$W/b.sh")"$'\nprintf "%s\\n" "$BODY"' > "$W/disc.md" 2> "$W/err"
shape '## 摘要' "$W/disc.md"
has "issue from a discussion: nothing above the summary" first "## 摘要"
has "issue from a discussion: the same labels" labels "問題 要的結果 怎麼算完成 要你做的事"
has "issue from a discussion: the fold" fold "原文與細節"
has "issue from a discussion: the quotation is in the fold, above the other sections" within "##_Provenance ##_Problem"
has "issue from a discussion: nothing below the fold" below ""
assert_eq "issue from a discussion: every line of the quotation, in order" 1 "$(python3 -c 'import sys; print(int(open(sys.argv[1]).read() in open(sys.argv[2]).read()))' "$W/quote" "$W/disc.md")"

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
into() { printf '%s' "$1" | IDD_BLOCK="${2-$BLOCK}" python3 -I "$PLUGIN/scripts/lib/diagnosis_fold.py" 2> "$W/err"; }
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

echo "D. what the skills say"
assert_file_exists "the shared rules" "$REF"
for s in idd-issue idd-diagnose idd-verify idd-edit; do
  assert_output_grep "$s points to them" 'references/plain-summary.md' "$SK/$s/SKILL.md"
done
assert_output_grep "the three places are a closed list" "封閉列舉" "$REF"
RULES="$(sed -n '/^\*\*這兩份樣板是/,/^格式（PR mode/p' "$SK/idd-verify/SKILL.md")"
for w in 結論 判定 'Process Gaps' 'cross-model pass incomplete'; do
  assert_grep "idd-verify: the summary does not use '$w'" "$w" "$(printf '%s\n' "$RULES" | grep '^- `### 摘要`')"
done

print_summary "plain-summary (#352)"
