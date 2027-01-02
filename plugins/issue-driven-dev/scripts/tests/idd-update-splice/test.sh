#!/usr/bin/env bash
# Test: idd-update never turns the body's last line into a setext heading (#413).
#
# Step 5 Branch B appended `\n---\n\n## Current Status…`. When the body ended without
# a newline — common for bodies edited on GitHub, and every body read through `$(...)`
# — the body's last line sat directly on the `---`, and CommonMark reads
# "a paragraph line\n---" as a setext h2. That heading then makes `/idd-edit --correct`
# refuse the section above Current Status. 23 bodies in this repo had that shape.
#
# The splice is RUN out of SKILL.md and its output parsed with the same pinned
# CommonMark parser the correction helper uses (markdown-it-py, table rule on). Branch
# A (an existing Current Status) is checked too: per the 2026-10-26 maintainer decision
# it re-joins with a blank line. A setext shape an older Branch B left is kept: it cannot be told from one a person wrote.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-update/SKILL.md"
. "$PLUGIN/scripts/lib/assert-helpers.sh"

python3 -c 'import markdown_it' 2>/dev/null || { echo "✗ markdown-it-py missing (scripts/requirements-egress.txt)" >&2; exit 1; }

SPLICE="$(awk '/^```bash/{buf=""; f=1; next} f&&/^```/{if (index(buf, "current_status_splice.py")) {printf "%s", buf; exit} f=0; next} f{buf=buf $0 "\n"}' "$SKILL")"
assert_true "Step 5 splice block is extractable" '[ -n "$SPLICE" ]'

NEW_STATUS=$'---\n\n## Current Status\n\n**Phase**: diagnosed\n\n### Blocking\n- (none)'
# The block reads the body itself (gh api repos/R/issues/N --jq '.body // ""'); the stub serves STUB_BODY.
TMP=$(mktemp -d "${TMPDIR:-/tmp}/idd-update-splice-XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
[ -n "${STUB_FAIL:-}" ] && { echo "gh: HTTP 502" >&2; exit 1; }
# #364: the block asks whether the user may write to the repository; here they may
[ "$1 $2" = "api repos/o/r" ] && { echo '{"full_name":"o/r","permissions":{"push":true,"pull":true}}'; exit 0; }
[ "$1 $2" = "api repos/o/r/issues/7" ] || { echo "unexpected gh $*" >&2; exit 1; }
printf '%s\n' "$STUB_BODY"
STUB
chmod +x "$TMP/bin/gh"
# the block also sends the result (gh-egress edit) in the same call; the stub records what would be sent
mkdir -p "$TMP/root/scripts/lib"; cp "$PLUGIN/scripts/lib/"*.py "$TMP/root/scripts/lib/"
cp "$PLUGIN/scripts/target-place.py" "$TMP/root/scripts/"
cp "$PLUGIN/scripts/lib/actionability.sh" "$TMP/root/scripts/lib/"
# the local record of a third-party issue is below the home folder (#364): never the real one
export HOME="$TMP/home" IDD_GH_BIN="$TMP/bin/gh"; mkdir -p "$HOME"
cat > "$TMP/root/scripts/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do case "$1" in --body) printf '%s' "$2" > "$SENT"; shift 2 ;; *) shift ;; esac; done
STUB
export SENT="$TMP/sent.txt"
splice() { # $1 = body → UPDATED_BODY on stdout (exact bytes, via a trailing sentinel)
  PATH="$TMP/bin:$PATH" STUB_BODY="$1" NUMBER=7 GITHUB_REPO=o/r NEW_STATUS="$NEW_STATUS" CLAUDE_PLUGIN_ROOT="$TMP/root" SCRUB_LEVEL=warn \
    bash -c "$SPLICE"$'\n''printf "%s<END>" "$UPDATED_BODY"'
}
check() { # $1 = label, $2 = body, $3 = expected prefix that must survive verbatim
  local out; out="$(splice "$2")"; out="${out%<END>}"
  local verdict
  verdict="$(BODY_OUT="$out" PREFIX="$3" python3 - <<'PY'
import os
from markdown_it import MarkdownIt
out, prefix = os.environ["BODY_OUT"], os.environ["PREFIX"]
toks = MarkdownIt("commonmark").enable("table").parse(out)
setext = sum(1 for t in toks if t.type == "heading_open" and t.markup in ("-", "="))
cs = sum(1 for i, t in enumerate(toks) if t.type == "inline" and t.content == "Current Status" and toks[i-1].type == "heading_open" and toks[i-1].level == 0)
hr_before_cs = any(t.type == "hr" for t in toks[:next((i for i, t in enumerate(toks) if t.type == "inline" and t.content == "Current Status" and toks[i-1].level == 0), 0)])
print(f"setext={setext} cs={cs} hr={'yes' if hr_before_cs else 'no'} prefix={'yes' if out.startswith(prefix) else 'no'} old={'yes' if 'old status' in out else 'no'}")
PY
)"
  assert_grep "$1: no setext heading" "setext=0" "$verdict"
  assert_grep "$1: exactly one Current Status heading" "cs=1" "$verdict"
  assert_grep "$1: the --- above it is a thematic break" "hr=yes" "$verdict"
  assert_grep "$1: earlier content survives verbatim" "prefix=yes" "$verdict"
  assert_grep "$1: the old Current Status is gone" "old=no" "$verdict"
}

# Branch B — no Current Status yet
check "B, paragraph, no final newline"   'Some text'                                   'Some text'
check "B, paragraph, one newline"        $'Some text\n'                                'Some text'
check "B, paragraph, blank line at end"  $'Some text\n\n'                              'Some text'
check "B, CRLF"                          $'Some text\r\n'                              'Some text'
check "B, IC_R011 footer, no newline"    $'Body.\n\n---\n**Source**: surfaced during x' $'Body.\n\n---\n**Source**: surfaced during x'
check "B, list"                          $'- a\n- b'                                   $'- a\n- b'
check "B, table"                         $'| a | b |\n|---|---|\n| 1 | 2 |'            $'| a | b |\n|---|---|\n| 1 | 2 |'
check "B, fenced block naming the heading" $'```\n## Current Status\n```'              $'```\n## Current Status\n```'
# Branch A — an existing Current Status is replaced from the --- above it
check "A, normal shape"                  $'Problem.\n\n---\n\n## Current Status\n\nold status' $'Problem.'
check "A, no --- above the heading"      $'Problem.\n\n## Current Status\n\nold status' $'Problem.'
check "A, audit block above is kept"     $'Problem.\n\n---\n\n### Clarity Surface\n\n| t |\n|---|\n| x |\n\n---\n\n## Current Status\nold status' $'Problem.\n\n---\n\n### Clarity Surface\n\n| t |\n|---|\n| x |'

# fences, the CommonMark way (verify r1): a quoted heading inside ~~~ or a 4-backtick fence is not the anchor
check "B, ~~~ fence quoting the heading"   $'Text.\n\n~~~\n## Current Status\nquoted\n~~~'   $'Text.\n\n~~~\n## Current Status\nquoted\n~~~'
check "B, 4-backtick fence holding a 3-backtick line" $'````\n```\n## Current Status\n````'  $'````\n```\n## Current Status\n````'
# a backtick in the info string means "not a fence": read as a fence, the line would hide the heading and the
# later fences would leave it closed, so the old status would be kept and a second one appended
check "A, a line starting with inline triple backticks is not a fence" $'```x``` is inline\n\n## Current Status\nold status\n\n```\ncode\n```' $'```x``` is inline'
# an unclosed fence (#290): repeated runs must not keep appending Current Status blocks
# the block would land inside it, and a heading in it is the user's text: nothing is written (#413 verify)
refused() { # $1 = label, $2 = body → the block exits 1 and sends nothing
  rm -f "$SENT"; splice "$2" > /dev/null 2> "$TMP/err"; local rc=$?
  assert_eq "$1: refused, nothing sent" "1|no" "$rc|$([ -e "$SENT" ] && echo yes || echo no)"
}
refused "an HTML block above the anchor" $'## Problem\n\n<div>\n## Current Status\n</div>\n\nthe real problem'
refused "a <details> block with an example heading and a blank line" $'Problem.\n\n<details>\n\n## Current Status\nexample\n\n</details>\n\nmore text\n\n## Current Status\nold'
refused "a closed HTML comment above the anchor" $'## Problem\n\n<!--\n## Current Status\nhow to fill it\n-->\n\nthe real problem'
refused "a <details> opened inline after text, with an example heading" $'Problem text <details>\n\n## Current Status\nexample\n\n</details>\n\nmore\n\n## Current Status\nold'
refused "a carriage return that is not part of CRLF" $'Problem.\rmore\n\n---\n\n## Current Status\nold'
check "A, HTML only inside the old status is not looked at" $'Problem.\n\n## Current Status\n<details>old</details>' $'Problem.'
refused "unclosed fence" $'Problem.\n\n```\nunclosed fence'
refused "unclosed fence that quotes the heading" $'Problem.\n\nexample:\n```\n## Current Status\n**Phase**: x\n\nrest of the example'
refused "the heading inside an HTML comment that is not closed" $'Problem.\n\n<!--\n## Current Status\nnote'
assert_grep "and it says why" "a person looks at the body" "$(cat "$TMP/err")"
keeps() { # $1 label, $2 body, $3 the part that must stay verbatim → it stays, the old status goes, one `## Current Status`
  local out kept=no; out="$(splice "$2")"; out="${out%<END>}"
  [ "${out:0:${#3}}" = "$3" ] && kept=yes   # bash 3.2 does not take `case` inside $( )
  assert_eq "$1" "yes|1|no" "$kept|$(printf '%s\n' "$out" | grep -c '^## Current Status$')|$(printf '%s' "$out" | grep -q 'old status' && echo yes || echo no)"
}
keeps "A, the setext shape an older Branch B wrote is kept as it is (it cannot be told from a heading a person wrote)" $'Problem line\n---\n\n## Current Status\n\nold status' $'Problem line\n---'
keeps "B, a setext heading named Current Status is text, not the anchor" $'Incident.\n\nCurrent Status\n--------------\nwhat we saw\n\n---\n\n## Current Status\nold status' $'Incident.\n\nCurrent Status\n--------------\nwhat we saw'
keeps "A, a setext heading of the user right above is kept" $'Release notes\n-------------\n\n## Current Status\nold status' $'Release notes\n-------------'
check "B, a heading in a quote is not the anchor" $'Problem.\n\n> ## Current Status\n> quoted\n\nthe rest of the problem' $'Problem.\n\n> ## Current Status\n> quoted\n\nthe rest of the problem'
check "B, a heading in a list is not the anchor" $'Problem.\n\n- ## Current Status\n  item\n\nthe rest of the problem' $'Problem.\n\n- ## Current Status\n  item\n\nthe rest of the problem'
CRLF_BODY=$'line one\r\nline two\r\n\r\n## Current Status\r\nold'
OUT="$(splice "$CRLF_BODY")"; OUT="${OUT%<END>}"
assert_eq "A, CRLF inside the kept part stays as it was" "$(printf 'line one\r\nline two\r')" "$(printf '%s' "$OUT" | head -2)"
check "B, a comment marker in inline code is not a comment" $'Problem with `<!--` in it.\n\n## Current Status\nold status' $'Problem with `<!--` in it.'

# the first Current Status outside fences is the anchor: duplicates an older run left are merged into one
M='<!-- idd:edit mode="correct" backup-id="issue-1-body-20261212T012701Z" date="2026-12-12" reason="r" -->'
keeps "A, the marker /idd-edit --correct leaves does not stop an update" "## Problem"$'\n\n'"$M"$'\n\ntext\n\n---\n\n## Current Status\nold status' "## Problem"$'\n\n'"$M"$'\n\ntext'
refused "a one-line comment followed by a tag on the same line" $'Problem.\n\n<!-- a --><details>\n\n## Current Status\nexample'
refused "two Current Status headings" $'Problem.\n\n---\n\n## Current Status\nold status\n\n---\n\n## Current Status\nold status again'
refused "two Current Status headings with a person's text between them" $'Problem.\n\n## Current Status\nexample\n\n## Impact\nreal text\n\n## Current Status\nold'
refused "a heading with closing hashes (a person wrote it) followed by the rest of the body" $'Problem.\n\n## Current Status ##\nsteps\n\n## Steps to reproduce\n1. a'
refused "the heading with trailing spaces (not the line idd-update writes)" $'Problem.\n\n## Current Status  \nreal text'
refused "a ## heading after the anchor" $'Problem.\n\n---\n\n## Current Status\nold\n\n## Impact\nreal text'
keeps "A, ### sections after the anchor go with the old status" $'Problem.\n\n---\n\n## Current Status\nold status\n\n### Key Decisions\n- d' $'Problem.'
keeps "A, a break written as *** is kept" $'Problem.\n\n***\n\n## Current Status\nold status' $'Problem.\n\n***'

# audit blocks below Current Status (#791): idd-clarify and idd-issue Step 4.7 append to the end of the body, so on an
# issue that has a Current Status their block stands below it, and the block used to be cut away with the old status
# spec-example: append-vs-modify-discipline / audit blocks around Current Status
CLAR=$'### Clarity Surface(idd-clarify run 2026-12-18T07:56:40Z)\n\n| Type | Source | Question for you | Status |\n|---|---|---|---|\n| ambiguity | "x" | which? | surfaced |'
SIBS=$'### Linked-Context Siblings Filed\n\nFiled: #7'
CHAIN=$'### Chain pre-flight: diagnosis bypassed\n\n- **User choice**: proceed anyway'
OLD=$'---\n\n## Current Status\n\nold status\n\n### Key Decisions\n- d'
no_seal() { grep -v '^<!-- idd:status sha256=[0-9a-f]\{64\} -->$'; }
audit_out() { # $1 = label, $2 = body, $3 = the exact text expected above the new status
  local out; out="$(splice "$2")"; out="${out%<END>}"
  # the seal below the heading (#350) is the splice's own; tests/diagnosis-resume looks at it
  assert_eq "$1" "$3"$'\n\n'"$NEW_STATUS" "$(printf '%s\n' "$out" | no_seal)"
}
audit_out "a Clarity Surface below Current Status is kept, above the new block" $'Problem.\n\n'"$OLD"$'\n\n'"$CLAR" $'Problem.\n\n'"$CLAR"
audit_out "two audit blocks below it keep their order" $'Problem.\n\n'"$OLD"$'\n\n'"$CLAR"$'\n\n---\n\n'"$SIBS" $'Problem.\n\n'"$CLAR"$'\n\n'"$SIBS"
audit_out "the chain's audit is kept; a status section after it is not" $'Problem.\n\n'"$OLD"$'\n\n'"$CHAIN"$'\n\n### Commits\n- old status' $'Problem.\n\n'"$CHAIN"
audit_out "one above and one below" $'Problem.\n\n'"$SIBS"$'\n\n'"$OLD"$'\n\n'"$CLAR" $'Problem.\n\n'"$SIBS"$'\n\n'"$CLAR"
audit_out "the heading inside a fence of the old status is not an audit block" $'Problem.\n\n'"$OLD"$'\n\n```\n### Clarity Surface\n```' 'Problem.'
refused "HTML inside an audit block below Current Status" $'Problem.\n\n'"$OLD"$'\n\n'"$CLAR"$'\n\n<details>\n\nmore'
# the gate of idd-diagnose answers the same before and after an update, and a second update changes nothing
gate() { printf '%s\n' "$1" | python3 -I "$PLUGIN/scripts/clarity-gate.py" --issue 7 2>/dev/null; }
BEFORE=$'Problem.\n\n'"$OLD"$'\n\n'"$CLAR"; AFTER="$(splice "$BEFORE")"; AFTER="${AFTER%<END>}"
assert_grep "the gate refuses the surfaced row before the update" "VERDICT=refuse" "$(gate "$BEFORE")"
assert_eq "...and after it" "$(gate "$BEFORE")" "$(gate "$AFTER")"
assert_eq "a second update gives the same body" "$AFTER<END>" "$(splice "$AFTER")"

# #352: a body idd-issue writes has a summary on top and the rest in one fold. A whole fold does not stop an update.
# spectra-scenario: append-vs-modify-discipline / A body whose details are in a fold / which folds stand above Current Status
SUM=$'## 摘要\n\n- **問題**：x\n- **要的結果**：y\n- **要你做的事**：沒有'
FOLD=$'<details>\n<summary>原文與細節</summary>\n\n## Problem\n\n> **Original text**:\n> 「z」\n\n## Impact\n- a\n- b\n\n</details>'
audit_out "fold: a body without a Current Status keeps summary and fold" "$SUM"$'\n\n'"$FOLD" "$SUM"$'\n\n'"$FOLD"
audit_out "fold: the next update replaces the status below it" "$SUM"$'\n\n'"$FOLD"$'\n\n'"$OLD" "$SUM"$'\n\n'"$FOLD"
audit_out "fold: a Clarity Surface between the fold and the old status is kept" "$SUM"$'\n\n'"$FOLD"$'\n\n'"$CLAR"$'\n\n'"$OLD" "$SUM"$'\n\n'"$FOLD"$'\n\n'"$CLAR"
audit_out "fold: a Clarity Surface below the old status moves to below the fold" "$SUM"$'\n\n'"$FOLD"$'\n\n'"$OLD"$'\n\n'"$CLAR" "$SUM"$'\n\n'"$FOLD"$'\n\n'"$CLAR"
audit_out "fold: two whole ones, one after the other" "$FOLD"$'\n\n'"$FOLD"$'\n\n'"$OLD" "$FOLD"$'\n\n'"$FOLD"
MARKED=$'<details>\n<summary>t</summary>\n\n## Problem\n\n'"$M"$'\n\ntext\n\n</details>'
audit_out "fold: a marker of /idd-edit --correct in it" "$MARKED"$'\n\n'"$OLD" "$MARKED"
# the kept lines hold their CR; the new block has none
OUT="$(splice "$(printf '%s\n\n%s\n\n%s' "$SUM" "$FOLD" "$OLD" | sed 's/$/\r/')")"; OUT="${OUT%<END>}"
assert_eq "fold: CRLF, every line of it stays as it was" "$(printf '%s\n\n%s' "$SUM" "$FOLD" | sed 's/$/\r/')"$'\n\n'"$NEW_STATUS" "$(printf '%s\n' "$OUT" | no_seal)"
TIGHT=$'<details>\n<summary>t</summary>\n\n## Impact\n\ntext\n</details>'
audit_out "fold: no blank line above its </details>, which ends it there all the same" "$TIGHT"$'\n\n'"$OLD" "$TIGHT"
audit_out "fold: a tag in a code block of it is text" "$(printf '<details>\n<summary>t</summary>\n\n```html\n</details>\n```\n\n</details>')"$'\n\n'"$OLD" "$(printf '<details>\n<summary>t</summary>\n\n```html\n</details>\n```\n\n</details>')"
folded() { printf '<details>\n<summary>t</summary>\n\n%s\n\n</details>\n\n%s' "$1" "$OLD"; }   # a fold around $1, then the old status
refused "fold: the old Current Status is inside it" $'<details>\n<summary>t</summary>\n\ntext\n\n## Current Status\nold status\n\n</details>'
assert_grep "…and it says which fold does not stop an update" "Only a whole fold is no obstacle" "$(cat "$TMP/err")"
refused "fold: no </details>" $'<details>\n<summary>t</summary>\n\ntext\n\n'"$OLD"
refused "fold: a </details> alone" $'text\n\n</details>\n\n'"$OLD"
refused "fold: a code block in it that is not closed" "$(folded $'```\nx')"
refused "fold: another <details> in it" "$(folded $'<details>\n<summary>u</summary>\n\nx\n\n</details>')"
refused "fold: a tag inside a line of it" "$(folded 'a<br>b')"
refused "fold: another HTML block in it" "$(folded '<div>x</div>')"
refused "fold: text on the line of its </details>" $'<details>\n<summary>t</summary>\n\ntext\n\n</details> more\n\n'"$OLD"
refused "fold: no blank line after its </details>" $'<details>\n<summary>t</summary>\n\ntext\n\n</details>\nmore\n\n'"$OLD"
refused "fold: no <summary>" $'<details>\n\ntext\n\n</details>\n\n'"$OLD"
refused "fold: a tag in the <summary>" $'<details>\n<summary><b>t</b></summary>\n\ntext\n\n</details>\n\n'"$OLD"
refused "fold: text right below the <summary>, without a blank line" $'<details>\n<summary>t</summary>\ntext\n\n</details>\n\n'"$OLD"
refused "fold: open and already spread out" $'<details open>\n<summary>t</summary>\n\ntext\n\n</details>\n\n'"$OLD"
refused "fold: in a list" $'- <details>\n  <summary>t</summary>\n\n  text\n\n  </details>\n\n'"$OLD"
refused "fold: closed inside a list" $'<details>\n<summary>t</summary>\n\n- a\n\n  </details>\n\n'"$OLD"

# #871: the lookup before work starts reads `**PR**:` below Current Status, and every idd-* skill rebuilds that block
# spectra-scenario: idd-existing-work-lookup / Current Status is rebuilt after a PR was named in it / what an update does with the **PR** lines
TEMPLATE="$(awk '/^### Step 4: /{s=1} s&&/^```markdown$/{f=1; next} f&&/^```$/{exit} f' "$SKILL")"
PR_AT="$(printf '%s\n' "$TEMPLATE" | awk '/^## Current Status$/{a=1} /^### /{print "none"; exit} a&&/^\{`\*\*PR\*\*:` 行/{print "head"; exit}')"
assert_eq "the template has the **PR** line in the head of the block, above its first ### section" "head" "$PR_AT"
PR_RULE="$(sed -n '/^#### `\*\*PR\*\*:` 行/,/^#### `### Tasks`/p' "$SKILL")"
assert_grep "an existing line is copied verbatim, every one of them" "有幾行抄幾行，逐字照抄" "$PR_RULE"
assert_grep "...struck-out text and comments with it" "刪除線與 HTML 註解也照抄" "$PR_RULE"
assert_grep "...and none is made where there is none" "沒有就不寫" "$PR_RULE"
assert_grep "the step list names it too" '`**PR**:` 行照抄' "$(grep 'name="assemble_current_status"' "$SKILL")"
NAMED=$'---\n\n## Current Status\n\n**Phase**: planning\n**PR**: #328 (stacked on #327) <!-- ours -->\n\n### Blocking\n- (none)'
OUT="$(NEW_STATUS="$NAMED"; splice $'Problem.\n\n'"$OLD")"
assert_eq "a block with the line is joined as it stands" $'Problem.\n\n'"$NAMED<END>" "$(printf '%s\n' "$OUT" | no_seal)"

# what is sent is exactly the spliced body
: > "$SENT"; OUT="$(splice $'Text\n')"; OUT="${OUT%<END>}"
assert_eq "the body sent through gh-egress is the spliced body" "$OUT" "$(cat "$SENT")"

# #336: "nothing blocks" is written one way; the block does not send another one, and says how to write it
for w_ in '- (none — closed)' '- none' '1. (none)'; do
  : > "$SENT"
  OUT="$(PATH="$TMP/bin:$PATH" STUB_BODY=x NUMBER=7 GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$TMP/root" SCRUB_LEVEL=warn NEW_STATUS="${NEW_STATUS%- (none)}$w_" bash -c "$SPLICE" 2>&1)"; RC=$?
  case "$w_" in
    1.*) assert_exit "a first line the gate reads as a blocker is sent as it is ('$w_')" 0 "$RC" ;;
    *) assert_exit "a Blocking section written as '$w_' stops the splice" 1 "$RC"
       assert_grep "…and the message says what to write ('$w_')" "write exactly '- (none)'" "$OUT"
       assert_eq "…and nothing is sent ('$w_')" "" "$(cat "$SENT")" ;;
  esac
done
: > "$SENT"; OLD_STATUS=$'Text\n\n---\n\n## Current Status\n\n**Phase**: diagnosed\n\n### Blocking\n- (none — ready for /idd-implement)'
splice "$OLD_STATUS" > /dev/null
assert_eq "the next write replaces an annotated value of an open issue" $'Text\n\n'"$NEW_STATUS" "$(no_seal < "$SENT")"
OUT="$(PATH="$TMP/bin:$PATH" STUB_BODY=x NUMBER=7 GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$TMP/nowhere" SCRUB_LEVEL=warn NEW_STATUS="$NEW_STATUS" bash -c "$SPLICE" 2>&1)"; RC=$?
assert_exit "a missing helper stops the splice" 1 "$RC"
assert_grep "…and names its path" "$TMP/nowhere/scripts/lib/actionability.sh" "$OUT"

# the block refuses to write when its inputs are missing or the body cannot be read (shell state lost, #414)
OUT="$(PATH="$TMP/bin:$PATH" STUB_BODY=x NUMBER=7 GITHUB_REPO=o/r NEW_STATUS="" bash -c "$SPLICE" 2>&1)"; RC=$?
assert_exit "an empty NEW_STATUS stops the splice" 1 "$RC"
OUT="$(PATH="$TMP/bin:$PATH" STUB_BODY=x NUMBER= GITHUB_REPO=o/r NEW_STATUS="$NEW_STATUS" bash -c "$SPLICE" 2>&1)"; RC=$?
assert_exit "a lost NUMBER stops the splice" 1 "$RC"
OUT="$(PATH="$TMP/bin:$PATH" STUB_BODY=x NUMBER=7 GITHUB_REPO= NEW_STATUS="$NEW_STATUS" bash -c "$SPLICE" 2>&1)"; RC=$?
assert_exit "a lost GITHUB_REPO stops the splice" 1 "$RC"
OUT="$(PATH="$TMP/bin:$PATH" STUB_FAIL=1 NUMBER=7 GITHUB_REPO=o/r NEW_STATUS="$NEW_STATUS" bash -c "$SPLICE"$'\n''echo "UPDATED=[$UPDATED_BODY]"' 2>&1)"; RC=$?
assert_exit "a failed body read stops the splice (no status-only overwrite)" 1 "$RC"
refute_grep "…before any UPDATED_BODY exists" "UPDATED=[" "$OUT"
# the body is read in this block, never taken from a BODY left over from an earlier call
assert_true "the splice block reads the body itself" 'printf "%s" "$SPLICE" | grep -q "BODY=\$(gh api \"repos/\$GITHUB_REPO/issues/\$NUMBER\""'

refute_output_grep "the bare \\n--- append is gone from Branch B" 'append 新區塊（`\n---\n\n## Current Status...`）' "$SKILL"
print_summary "idd-update-splice (#413)"
