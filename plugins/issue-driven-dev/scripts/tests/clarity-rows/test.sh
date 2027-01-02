#!/usr/bin/env bash
# Test: the unanswered rows of a Clarity Surface are asked where a person can answer, and written back at once (#422).
#
# The rule that an enumerable question is asked in an option box (#190) was only text: `/idd-clarify` ended with two
# `--status` commands for the user to complete, and Step 0.5 of `/idd-diagnose` refused with the same two. So the
# question is now part of the blocks: with a person present the gate's block prints the rows to ask and does not pass,
# and the block that writes the answers judges again. Nothing changes where nobody can answer.
#
# A, B  scripts/clarity-rows.py list, and that it names the rows clarity-gate.py refuses
# C     scripts/clarity-rows.py apply
# D     the two blocks of idd-diagnose Step 0.5, cut out of the skill and run as written
# E     the two blocks of idd-clarify Step 6.5, the same way
# F     the three places that ask, and the one text on how to
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
ROWS="$PLUGIN/scripts/clarity-rows.py"; GATE="$PLUGIN/scripts/clarity-gate.py"; SK="$PLUGIN/skills"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
W=$(git_fixture_mktemp) || exit 1
unset IDD_ALL_UNATTENDED IDD_GH_BIN

H4='| Type | Source | Question for you | Status |
|---|---|---|---|'
H5='| Type | Source | Question for you | Status | Reason |
|---|---|---|---|---|'
AUTO='unattended-auto-Step-4.6-deferred'

list() { # body → $OUT, $ERR, $RC
  OUT=$(printf '%s' "$1" | python3 -I "$ROWS" list --issue 42 2>"$W/err"); RC=$?; ERR=$(cat "$W/err"); }
field() { # name → that field of every listed row, one line
  printf '%s\n' "$OUT" | python3 -I -c 'import json, sys
print(" ".join(str(json.loads(x)[sys.argv[1]]) for x in sys.stdin if x.startswith("{")))' "$1"; }
apply() { # body, arguments… → $W/new, $ERR, $RC
  local body="$1"; shift
  printf '%s' "$body" | python3 -I "$ROWS" apply "$@" > "$W/new" 2> "$W/err"; RC=$?; ERR=$(cat "$W/err"); }
changed() { # old body → the lines of $W/new that differ from it, the times written as T
  printf '%s' "$1" > "$W/old"
  python3 -I - "$W/old" "$W/new" <<'PY'
import re, sys
old, new = (open(p, encoding="utf-8", newline="").read().split("\n") for p in sys.argv[1:3])
print("other lines" if len(old) != len(new) else "\n".join(re.sub(r"@ [0-9TZ:-]+", "@ T", b) for a, b in zip(old, new) if a != b))
PY
}

SIX="## Problem

text

### Clarity Surface(idd-clarify run 2026-12-01T00:00:00Z)

$H4
| terminology | \"a\" | one? | surfaced |
| ambiguity | \"b\" | two? | resolved @ 2026-12-02T00:00:00Z (reason: x) |
| missing-context | \"c\" | three? | surfaced |
| ambiguity | \"d\" | four? | open |

### Clarity Surface(idd-clarify run 2026-12-03T00:00:00Z)

$H4
| ambiguity | \"e\" | five? | surfaced |
| ambiguity | \"f\" | six? | deferred |

---

## Current Status

| Task | Status |
|---|---|
| x | surfaced |"

echo "A. list"
# spectra-scenario: idd-clarify / Rows of two blocks are answered in one write / what the helper lists
list "$SIX"
assert_exit "A1 rows to ask → 10, which is not a pass" 10 "$RC"
assert_eq "A2 the first line has the counts" "clarity #42: ASK=5 OTHER=0" "$(printf '%s\n' "$OUT" | head -1)"
assert_eq "A3 the unanswered rows of both blocks, numbered on" "1 3 4 5 6" "$(field row)"
assert_eq "A4 at most four a round" "1 1 1 1 2" "$(field round)"
assert_eq "A5 with their question" "one? three? four? five? six?" "$(field question)"
assert_grep "A6 stderr says what to do with them" "AskUserQuestion" "$ERR"
list "### Clarity Surface

$H4
| ambiguity | \"a\" | ? | resolved |"
assert_eq "A7 nothing to ask → the gate's own answer" "0|clarity #42: VERDICT=proceed BLOCK=yes SURFACED=0 DEFERRED_LEGACY=0 DEFERRED_AUTO=0 UNRECOGNISED=0" "$RC|$OUT"
list "text"
assert_grep "A8 no block → the gate's own answer" "BLOCK=no" "$OUT"; assert_exit "A9 … 0" 0 "$RC"
list "### Clarity Surface

$H5
| ambiguity | \"a\" | ? | deferred | $AUTO |"
assert_eq "A10 a row deferred with the registered reason is not asked: the gate lets it pass" "0|" "$RC|$(field row)"
list "### Clarity Surface

$H5
| ambiguity | \"a\" | ? | deferred | $AUTO |
| ambiguity | \"b\" | ? | surfaced |  |
| ambiguity | \"c\" | ? | deferred | other |"
assert_eq "A11 … and beside others it is left out" "10|2 3" "$RC|$(field row)"
list "### Clarity Surface

| Type | Source | Question for you | State |
|---|---|---|---|
| ambiguity | \"a\" | ? | surfaced |"
assert_exit "A12 only rows nobody can answer (no Status column) → 1" 1 "$RC"
assert_grep "A13 … with the refusal of the gate" "the table has no Status column" "$ERR"
list "### Clarity Surface

$H4
| ambiguity | \"a\" | ? |
| ambiguity | \"b\" | ? | surfaced |"
assert_eq "A14 a row without a Status cell is counted, not listed" "10|clarity #42: ASK=1 OTHER=1|2" "$RC|$(printf '%s\n' "$OUT" | head -1)|$(field row)"
list "### Clarity Surface

$H4
| ambiguity | \"a\" | ? | surfaced |

\`\`\`
### Clarity Surface

$H4
| ambiguity | \"b\" | ? | surfaced |"
assert_eq "A15 a fence that is never closed: its rows are not listed, the gate wants it closed" "10|clarity #42: ASK=1 OTHER=1|1" "$RC|$(printf '%s\n' "$OUT" | head -1)|$(field row)"
list "### Clarity Surface

$H4
| ambiguity | \"$(printf 'x\033[31m')\" | $(printf '%0700d' 0) | surfaced |"
refute_grep "A16 a control character of the issue does not reach the terminal" "$(printf '\033')" "$OUT$ERR"
refute_grep "A17 … nor in another spelling" 'u001b' "$OUT"
assert_true "A18 a long question is cut" "[ $(printf '%s' "$(field question)" | wc -c) -lt 700 ]"
OLDER="### Clarity Surface

| Type | Source | Suggested canonical | Status |
|---|---|---|---|
| terminology | \"a\" | distinguishing variable | surfaced |"
list "$OLDER"
assert_eq "A20 an older block has no question column: what it suggests is listed in its place" "10|distinguishing variable" "$RC|$(field question)"
printf x | python3 -I "$ROWS" list --issue abc >/dev/null 2>&1; assert_exit "A19 a non-numeric issue → 2" 2 $?

echo "B. the listed rows are the ones the gate refuses: answer them, and it proceeds"
n=0
while IFS= read -r -d '^' body; do
  n=$((n + 1)); list "$body"
  for id_row in $(printf '%s\n' "$OUT" | python3 -I -c 'import json, sys
for x in sys.stdin:
    if x.startswith("{"): d = json.loads(x); print("%d:%s" % (d["row"], d["id"]))'); do
    printf '%s{"row": %s, "id": "%s", "action": "resolved", "reason": "r"}' "${sep:-}" "${id_row%%:*}" "${id_row#*:}"; sep=','
  done > "$W/entries"; unset sep
  printf '[%s]' "$(cat "$W/entries")" > "$W/answers.json"
  apply "$body" --answers "$W/answers.json"
  assert_eq "B$n every row answered → the gate proceeds" "0|proceed" "$RC|$(python3 -I "$GATE" --issue 42 < "$W/new" 2>/dev/null | sed -n 's/.*VERDICT=\([a-z]*\) .*/\1/p')"
done <<EOT
$SIX^### Clarity Surface

Type | Source | Question for you | Status
--- | --- | --- | ---
a | x | ? | surfaced
b | x | ? | open
c | x | ? | resolved^### Clarity Surface

| Status | Type | Source | Question for you |
|:---|---|---|---:|
| surfaced | a \\| b | x | ? |
| Surfaced | a | x | ? |
|  | a | x | ? |

Some text.

$H4
| ambiguity | "in a second table of the block" | ? | surfaced |^### Clarity Surface

\`\`\`
$H4
| ambiguity | "an example" | ? | surfaced |
\`\`\`

$H5
| ambiguity | "a" | ? | deferred | $AUTO |
| (deferred) | /idd-clarify invocation failed | run it | deferred |  |
^
EOT
assert_eq "B5 all four bodies were tried" 4 "$n"

# spectra-scenario: idd-diagnose-clarity-gate / A row of a second block with Status open / the number the message gives
NUMBERS="### Clarity Surface

$H4
| ambiguity | \"a\" | ? | resolved |
| ambiguity | \"b\" | ? | done |

| Type | Source | Question for you | State |
|---|---|---|---|
| ambiguity | \"c\" | ? | open |

$H4
| ambiguity | \"d\" | ? | todo |

### Clarity Surface

$H4
| ambiguity | \"e\" | ? | pending |"
printf '%s' "$NUMBERS" | python3 -I "$GATE" --issue 42 > "$W/g.out" 2> "$W/g.err"
assert_eq "B6 the gate counts the rows over the whole body" 'row 2: Status "done"|row 3: Status "todo"|row 4: Status "pending"|' "$(sed -n 's/^  \(row .*\)/\1/p' "$W/g.err" | tr '\n' '|')"
for w in 2:done 3:todo 4:pending; do
  apply "$NUMBERS" --status "resolved=${w%%:*},x"
  refute_grep "B7 … so --status with the number it gives reaches that row (${w#*:})" "| ${w#*:} |" "$(cat "$W/new")"
done
list "$NUMBERS"; assert_eq "B8 … and list gives the same numbers" "2 3 4" "$(field row)"
STATE='| Type | Source | Question for you | State |
|---|---|---|---|'
NONUMBER="### Clarity Surface

$STATE
| ambiguity | \"a\" | ? | open |

### Clarity Surface

$STATE
| ambiguity | \"b\" | ? | open |"
printf '%s' "$NONUMBER" | python3 -I "$GATE" --issue 42 > "$W/g.out" 2> "$W/g.err"
assert_eq "B9 a table --status cannot reach gets no number" 'row 1: (the table has no Status column)|a row of a later block: (the table has no Status column)|' "$(sed -n 's/^  \(a* *row .*\)/\1/p' "$W/g.err" | tr '\n' '|')"
assert_grep "B10 … and the refusal says how the rows are counted" "rows are counted over the whole issue body" "$(cat "$W/g.err")"

echo "C. apply"
apply "$SIX" --status 'resolved=1,the canonical word' --status dismissed=6
assert_exit "C1 two --status in one call → 0" 0 "$RC"
# spectra-scenario: idd-clarify / Update mode does not affect other rows
assert_eq "C2 the Status cells of the two rows change, in both blocks, and nothing else" \
  '| terminology | "a" | one? | resolved @ T (reason: the canonical word) |
| ambiguity | "f" | six? | dismissed @ T |' "$(changed "$SIX")"
assert_grep "C3 one line for each row on stderr" "row 6 status: dismissed @ 20" "$ERR"
for bad in 'resolved=1,x resolved=9,x 4' 'resolved=1,x passed=3 2' 'resolved=1 dismissed=1 2' 'resolved=1 resolved=x,y 2' 'resolved=1 resolved 2'; do
  # shellcheck disable=SC2086
  set -- $bad; apply "$SIX" --status "$1" --status "$2"
  assert_eq "C4 --status $1 --status $2 → $3, and no body" "$3|" "$RC|$(cat "$W/new")"
done
apply "$SIX" --status ''; assert_eq "C5 a --status without a value → 2, and no body" "2|" "$RC|$(cat "$W/new")"
apply "$SIX"; assert_eq "C6 neither --status nor --answers → 2, and no body" "2|" "$RC|$(cat "$W/new")"

# spectra-scenario: idd-clarify / Rows of two blocks are answered in one write / what the helper writes
list "$SIX"
# shellcheck disable=SC2046
set -- $(field id)
ID1=${1:-} ID3=${2:-} ID4=${3:-} ID5=${4:-}
printf '[{"row": 1, "id": "%s", "action": "resolved", "reason": "a | b\\nnext"}, {"row": 3, "id": "%s", "action": "later"}, {"row": 5, "id": "%s", "action": "dismissed", "reason": "不需要"}]' "$ID1" "$ID3" "$ID5" > "$W/a.json"
apply "$SIX" --answers "$W/a.json"
assert_exit "C7 an answers file → 0" 0 "$RC"
assert_eq "C8 the answered rows are written; later leaves its row as it is; a bar and a line break do not end the cell" \
  '| terminology | "a" | one? | resolved @ T (reason: a \| b next) |
| ambiguity | "e" | five? | dismissed @ T (reason: 不需要) |' "$(changed "$SIX")"
OTHER="${SIX/three\?/another question?}"
printf '[{"row": 1, "id": "%s", "action": "resolved", "reason": "x"}, {"row": 3, "id": "%s", "action": "resolved", "reason": "y"}]' "$ID1" "$ID3" > "$W/b.json"
apply "$OTHER" --answers "$W/b.json"
assert_eq "C9 a row that changed after it was listed → 5, and the other answer is not written either" "5|" "$RC|$(cat "$W/new")"
assert_grep "C10 … and stderr names the row" "row 3 is not the row that was listed" "$ERR"
apply "${SIX/| one? | surfaced |/| one? | resolved @ 2026-12-05T00:00:00Z (reason: theirs) |}" --answers "$W/b.json"
assert_eq "C11 a row somebody else answered in the meantime is not overwritten" "5|" "$RC|$(cat "$W/new")"
printf '[{"row": 1, "id": "%s", "action": "later"}, {"row": 4, "id": "%s", "action": "later"}]' "$ID1" "$ID4" > "$W/later.json"
apply "$SIX" --answers "$W/later.json"
assert_true "C12 later for every row → the body is the same, byte for byte" 'printf "%s" "$SIX" | cmp -s - "$W/new"'
while IFS= read -r text; do
  printf '%s' "$text" > "$W/bad.json"; apply "$SIX" --answers "$W/bad.json"
  assert_eq "C13 refused: $text" "2|" "$RC|$(cat "$W/new")"
done <<EOT
[]
{}
not json
[{"row": 1, "action": "resolved", "reason": "no id"}]
[{"row": "1", "id": "$ID1", "action": "resolved", "reason": "x"}]
[{"row": 1, "id": "$ID1", "action": "surfaced", "reason": "x"}]
[{"row": 1, "id": "$ID1", "action": "resolved", "reason": " "}]
[{"row": 1, "id": "$ID1", "action": "resolved"}]
[{"row": 1, "id": "$ID1", "action": "resolved", "reason": "x", "status": "passed"}]
[{"row": 1, "id": "$ID1", "action": "later"}, {"row": 1, "id": "$ID1", "action": "resolved", "reason": "x"}]
EOT
apply "$SIX" --answers "$W/absent.json"; assert_eq "C14 no such file → 2" "2|" "$RC|$(cat "$W/new")"
CRLF=$(printf '%s' "$SIX" | sed "s/$/$(printf '\r')/")
apply "$CRLF" --status resolved=5,x
assert_eq "C15 CRLF line ends stay" "1" "$(printf '%s' "$CRLF" | diff - "$W/new" | grep -c '^>.*'"$(printf '\r')"'$')"

# #352: an issue body opens with a summary whose last item says what a person has to do
# spectra-scenario: idd-clarify / The summary of the body follows the rows / what the summary asks for
SUMMED='## 摘要

- **問題**：x
- **要你做的事**：沒有

<details>
<summary>原文與細節</summary>

## Problem

- **要你做的事**：沒有

</details>

'
ASK='回答下面 Clarity Surface 表裡還沒回答的問題'
QUOTED='## Problem

> 使用者的原話
> - **要你做的事**：沒有

## Expected'
item() { grep -E '^- \*\*(要你做的事|What you need to do)' "$W/new" | head -n 1 | sed -E 's/^- \*\*[^*]*\*\*(：|:) *//'; }
summary() { printf '%s' "$1" | python3 -I "$ROWS" summary > "$W/new" 2> "$W/err"; RC=$?; }   # body → $W/new, $RC
WAITS="$SUMMED${SIX#*text??}"
summary "$WAITS"; assert_eq "C16 rows without an answer: the item asks for them, and nothing else changes" "0|- **要你做的事**：$ASK" "$RC|$(changed "$WAITS")"
cp "$W/new" "$W/asks"; summary "$(cat "$W/asks")"; assert_true "C17 … a second time changes nothing" 'cmp -s "$W/asks" "$W/new"'
apply "$(cat "$W/asks")" --status resolved=1,x --status resolved=3,x; assert_eq "C18 apply, rows are left: it still asks" "$ASK" "$(item)"
apply "$(cat "$W/asks")" --status resolved=1,x --status resolved=3,x --status resolved=4,x --status dismissed=5,x --status resolved=6,x
assert_eq "C19 apply, every row has an answer: nothing is asked any more" "0|沒有" "$RC|$(item)"
assert_eq "C20 … the line in the fold is not the item" 1 "$(tail -n +6 "$W/new" | grep -c '^- \*\*要你做的事\*\*：沒有$')"
apply "$WAITS" --answers "$W/later.json"; assert_true "C21 later for every row → the same body, byte for byte" 'printf "%s" "$WAITS" | cmp -s - "$W/new"'
OWN="${WAITS/：沒有/：選一個做法。}"
summary "$OWN"; assert_eq "C22 what was asked before stays, behind it" "$ASK；選一個做法。" "$(item)"
apply "$(cat "$W/new")" --status resolved=1,x --status resolved=3,x --status resolved=4,x --status dismissed=5,x --status resolved=6,x
assert_eq "C23 … and alone again when every row has an answer" "選一個做法。" "$(item)"
EN="${SUMMED/- \*\*要你做的事\*\*：沒有/- **What you need to do**: Nothing}"; EN="${EN/原文與細節/Original text and details}"
for row in surfaced "deferred | $AUTO" resolved open; do
  summary "$EN### Clarity Surface

$H5
| a | x | ? | $row |"
  want='Answer the open questions in the Clarity Surface table below'; [ "$row" != resolved ] || want=Nothing
  assert_eq "C24 in English, a row that is $row" "$want" "$(item)"
done
for body in "$SIX" "$SUMMED"; do summary "$body"; assert_true "C25 a body without a summary, or without a row: the same, byte for byte" 'printf "%s" "$body" | cmp -s - "$W/new"'; done
# #580: a python3 without the Markdown parser (-S), at the front of PATH from a project's .venv/bin for example
mkdir "$W/nopkg"; printf '#!/bin/sh\nexec "%s" -S "$@"\n' "$(command -v python3)" > "$W/nopkg/python3"; chmod +x "$W/nopkg/python3"
bare() { # the PATH it looks at, body, arguments … → $W/new, $RC
  local path="$1" body="$2"; shift 2; printf '%s' "$body" | PATH="$path" PYTHONNOUSERSITE=1 python3 -I "$ROWS" "$@" > "$W/new" 2> "$W/err"; RC=$?; }
bare "$W/nopkg" "$WAITS" summary; assert_eq "C26 no python3 on PATH has the parser: exit 6, and no body" "6|" "$RC|$(cat "$W/new")"
bare "$W/nopkg" "$SIX" apply --status resolved=1,x
assert_eq "C27 … a body without a summary needs none" "0|yes" "$RC|$(grep -q 'resolved @' "$W/new" && echo yes)"
bare "$W/nopkg:$PATH" "$WAITS" summary; assert_eq "C28 the first python3 has no parser, a later one on PATH has: the summary asks" "0|$ASK" "$RC|$(item)"
bare "$W/nopkg:$PATH" "$(cat "$W/asks")" apply --status resolved=1,x --status resolved=3,x --status resolved=4,x --status dismissed=5,x --status resolved=6,x
assert_eq "C29 … and the answers are written" "0|沒有" "$RC|$(item)"
LIST="${WAITS/：沒有/：$'\n'  - 選 A 或 B}"   # what it asks stands in a list below the item
summary "$LIST"; assert_eq "C30 an item with a list below it: the sentence, and the list as it was" "$ASK|1" "$(item)|$(grep -c '^  - 選 A 或 B$' "$W/new")"
apply "$(cat "$W/new")" --status resolved=1,x --status resolved=3,x --status resolved=4,x --status dismissed=5,x --status resolved=6,x
assert_eq "C31 … and when every row has an answer the item is as it was, not 沒有" "|1" "$(item)|$(grep -c '^  - 選 A 或 B$' "$W/new")"
# /idd-issue --multi-finding drafts such rows itself and does not run Step 4.6 (PR #1012, round 2)
MULTI="$(grep -F 'multi-finding 裡還沒回答的問題怎麼記（#837）' "$SK/idd-issue/SKILL.md" | grep -o 'python3 -I [^`]*clarity-rows\.py" summary')"
printf '%s' "$SUMMED### Clarity Surface

$H4
| ambiguity | \"a\" | one? | surfaced |

---
> **Surfaced via**: /idd-issue multi-finding mode" > "$W/draft"
CLAUDE_PLUGIN_ROOT="$PLUGIN" bash -c "${MULTI:-false}" < "$W/draft" > "$W/new" 2> "$W/err"; RC=$?
assert_eq "C32 a multi-finding draft with a row: the command of that step makes the summary ask for the answer" "0|- **要你做的事**：$ASK" "$RC|$(changed "$(cat "$W/draft")")"
apply "$(cat "$W/new")" --status resolved=1,x; assert_eq "C33 … and after the answer it asks nothing" "0|沒有" "$RC|$(item)"
ALL_ANSWERED=(--status resolved=1,x --status resolved=3,x --status resolved=4,x --status dismissed=5,x --status resolved=6,x)
summary "${WAITS/：沒有/：$'\n\n'  - 選 A 或 B}"; apply "$(cat "$W/new")" "${ALL_ANSWERED[@]}"
assert_eq "C34 … also with a blank line between the item and its list" "|1" "$(item)|$(grep -c '^  - 選 A 或 B$' "$W/new")"
# somebody edited the body so that it has no whole fold any more: the sentence cannot be taken back, and that is said
NOT='the summary was not changed'
for how in 's/^<\/details>$/&\nand more/' 's/^## Problem$/&\n\nuse <details> here/'; do
  sed "$how" "$W/asks" > "$W/edited"; apply "$(cat "$W/edited")" "${ALL_ANSWERED[@]}"
  assert_eq "C35 every row has an answer and the fold is not whole: the answers are written, the sentence stays, and one line says so" "0|$ASK|1" "$RC|$(item)|$(grep -c "$NOT" "$W/err")"
  apply "$(sed "s/$ASK/沒有/" "$W/edited")" "${ALL_ANSWERED[@]}"
  assert_eq "C36 … without the sentence there is nothing to say" "0|沒有|0" "$RC|$(item)|$(grep -c "$NOT" "$W/err")"
done

# spectra-scenario: idd-clarify / Update mode does not affect other rows / what an answer changes
LAST="### Clarity Surface

$H4
| ambiguity | \"a\" | one? | resolved @ 2026-12-01T00:00:00Z |
| ambiguity | \"b\" | two? | surfaced |"
apply "$LAST" --status resolved=2,x; assert_eq "C37 a body without a summary: the Status cell of that row" '0|| ambiguity | "b" | two? | resolved @ T (reason: x) |' "$RC|$(changed "$LAST")"
summary "$SUMMED$LAST"; cp "$W/new" "$W/asks"; apply "$(cat "$W/asks")" --status resolved=2,x
assert_eq "C38 … with a summary, and no row is left: that cell, and the item" '0|- **要你做的事**：沒有
| ambiguity | "b" | two? | resolved @ T (reason: x) |' "$RC|$(changed "$(cat "$W/asks")")"

# ── the blocks, as written, with stand-ins for gh and gh-egress.sh ──
mkdir -p "$W/bin" "$W/root" "$W/home" "$W/clone/sub"
git_fixture_init "$W/clone"
mkdir -p "$W/root/scripts/lib"
cp "$ROWS" "$GATE" "$PLUGIN/scripts/target-place.py" "$PLUGIN/scripts/block-values.py" "$PLUGIN/scripts/idd-edit-helper.py" "$W/root/scripts/"
cp "$PLUGIN/scripts/lib/"*.py "$PLUGIN/scripts/lib/unattended-state.sh" "$W/root/scripts/lib/"
cat > "$W/bin/gh" <<'STUB'
#!/usr/bin/env bash
# the body from `issue view` or `api repos/o/r/issues/42`, the permissions from `api repos/o/r`; every call is logged
printf '%s\n' "$*" >> "$GH_LOG"
case "$*" in
  "api repos/o/r") printf '{"full_name":"o/r","permissions":{"push":%s,"pull":true}}\n' "${PUSH:-true}"; exit 0 ;;
  "issue view 42 "*|"api repos/o/r/issues/42 "*) [ -z "${GH_RC:-}" ] || { echo "gh: HTTP 502" >&2; exit "$GH_RC"; }; cat "$BODY_FILE"; echo; exit 0 ;;
esac
echo "gh: unexpected call: $*" >&2; exit 1
STUB
cat > "$W/root/scripts/gh-egress.sh" <<'STUB'
[ -z "${EGRESS_RC:-}" ] || exit "$EGRESS_RC"
[ -z "${REAL_NET:-}" ] || { shift 4; bash "$REAL_NET" check "$@" || exit; set -- "$@"; }   # the verb, the number and --repo are left out
while [ $# -gt 0 ]; do case "$1" in --body) printf '%s' "$2" > "$SENT"; shift 2 ;; *) printf '%s ' "$1" >> "$SENT.args"; shift ;; esac; done
STUB
chmod +x "$W/bin/gh"
export SENT="$W/sent" BODY_FILE="$W/body" GH_LOG="$W/gh.log"
cut_block() { # skill, heading, n → the n-th bash block below the heading, its placeholders filled in
  awk -v h="$2" -v n="$3" 'index($0, h) == 1 { on = 1; next } on && /^### / { exit }
    on && /^```bash$/ { c++; f = (c == n); next } /^```$/ { f = 0 } on && f' "$SK/$1/SKILL.md" \
    | sed -e "s|'<N>'|'42'|" -e "s|'<OWNER/REPO>'|'o/r'|" -e "s|'<FILE>'|'$W/answers.json'|" -e "s|'<SCRUB>'|'warn'|" \
      -e "s|'<CWD>'|'${CWD_VALUE:-$W/clone}'|"
}
cut_block idd-diagnose '### Step 0.5: Clarity Surface PR Gate' 1 > "$W/gate.sh"
CWD_VALUE="$W/clone/sub" cut_block idd-diagnose '### Step 0.5: Clarity Surface PR Gate' 1 > "$W/gate-sub.sh"
CWD_VALUE="$W/gone" cut_block idd-diagnose '### Step 0.5: Clarity Surface PR Gate' 1 > "$W/gate-gone.sh"
cut_block idd-diagnose '### Step 0.5: Clarity Surface PR Gate' 2 > "$W/gate-answers.sh"
cut_block idd-clarify '### Step 6: ' 1 > "$W/scan.sh"
cut_block idd-clarify '### Step 6.5: ' 1 > "$W/ask.sh"
CWD_VALUE="$W/gone" cut_block idd-clarify '### Step 6.5: ' 1 > "$W/ask-gone.sh"
cut_block idd-clarify '### Step 6.5: ' 2 > "$W/ask-answers.sh"
for f in gate:clarity-gate.py gate:clarity-rows.py gate-answers:gh-egress.sh ask:clarity-rows.py ask-answers:gh-egress.sh; do
  require "the block ${f%%:*} was found (${f#*:})" grep -q "${f#*:}" "$W/${f%%:*}.sh"
done
run() { # shell, block, NAME=value… → $RC, $OUT, $ERR; what was sent is in $SENT. The folder is no git repository,
  # and not the one the skill works on: that is $W/clone.
  local sh="$1" block="$2"; shift 2; rm -f "$SENT" "$SENT.args"; : > "$GH_LOG"
  if [ "$sh" = zsh ]; then set -- "$@" zsh -f; else set -- "$@" "$sh"; fi
  (cd "$W/home" && env PATH="$W/bin:$PATH" HOME="$W/home" GIT_CEILING_DIRECTORIES="$W" CLAUDE_PLUGIN_ROOT="$W/root" "$@" "$W/$block.sh") > "$W/out" 2> "$W/err"; RC=$?
  OUT=$(cat "$W/out"); ERR=$(cat "$W/err")
}
# The line /idd-all reads to end its run of the issue: the last one of a block that refuses (#422, #397).
last() { printf '%s\n' "$OUT" | tail -n 1; }
STOP='Diagnose stopped: clarity — #42 '
gate_says() { # the exit code of the gate alone → its stdout, and for a refusal the line that ends the step
  cat "$W/g.out"; [ "$1" = 0 ] || printf '%s\n' "${STOP}has Clarity rows without an answer; no Diagnosis was written"; }
sent() { if [ -e "$SENT" ]; then echo yes; else echo no; fi; }
answers() { # action of each listed row, in order → $W/answers.json
  local ids rows i=1 a sep=""
  list "$(cat "$BODY_FILE")"; ids=$(field id); rows=$(field row)
  { printf '['
    for a in "$@"; do
      printf '%s{"row": %s, "id": "%s", "action": "%s", "reason": "chosen"}' "$sep" "$(echo "$rows" | cut -d' ' -f$i)" "$(echo "$ids" | cut -d' ' -f$i)" "$a"
      sep=','; i=$((i + 1))
    done; printf ']'; } > "$W/answers.json"
}
TWO="## Problem

### Clarity Surface(idd-clarify run 2026-12-01T00:00:00Z)

$H4
| ambiguity | \"\\nu\" | which \\nu? | surfaced |
| terminology | \"b\" | what? | surfaced |"
MENTIONED="## Problem

cc @alice, @bob-2 and \`@code\`

${TWO#*Problem??}"
state() { # mark|clear, folder: the marker of an unattended run
  (. "$PLUGIN/scripts/lib/unattended-state.sh"; "${1}_unattended" "$2" idd-all) 2>/dev/null; }
ONE_AUTO="### Clarity Surface

$H5
| ambiguity | \"a\" | ? | deferred | $AUTO |"
DONE="### Clarity Surface

$H4
| ambiguity | \"a\" | ? | resolved |"

python3 -m venv --without-pip "$W/venv" || exit 1   # a python3 without the Markdown parser; nopy: every program but python
mkdir "$W/nopy"; for d in $(printf '%s' "$PATH" | tr ':' ' '); do for f in "$d"/*; do case "${f##*/}" in python*) ;; *) [ -e "$W/nopy/${f##*/}" ] || ln -s "$f" "$W/nopy/${f##*/}" ;; esac; done; done
SHELLS="bash"; command -v zsh >/dev/null 2>&1 && SHELLS="bash zsh"
[ "$SHELLS" = "bash zsh" ] || echo "SKIP: zsh is not installed" >&2
for sh in $SHELLS; do
  echo "D. idd-diagnose Step 0.5 ($sh)"
  # spectra-scenario: idd-diagnose-clarity-gate / Every row is left for later / what the gate does with a person present
  printf '%s' "$TWO" > "$BODY_FILE"
  run "$sh" gate
  assert_exit "D1 a person is here: unanswered rows are asked, the gate does not pass" 10 "$RC"
  assert_eq "D2 … both rows, with their question" "1 2|which \\nu? what?" "$(field row)|$(field question)"
  refute_grep "D2b … and nothing says that the diagnosis stopped: the rows are still to be asked" "Diagnose stopped" "$OUT$ERR"
  refute_grep "D3 … and the user is not told to write --status commands" "--status" "$OUT$ERR"
  answers later later; run "$sh" gate-answers
  assert_exit "D4 later for every row → refused" 1 "$RC"
  assert_grep "D5 … by the gate" "VERDICT=refuse BLOCK=yes SURFACED=2" "$OUT"
  assert_eq "D6 … and nothing is written" no "$(sent)"
  # spectra-scenario: idd-diagnose-clarity-gate / Step 0.5 refuses inside a run of idd-all / the last line of a block that refuses
  assert_grep "D6b … the last line is the one /idd-all waits for" "$STOP" "$(last)"
  answers resolved later; run "$sh" gate-answers
  assert_eq "D7 one answered, one later → the answer is written, and refused" "1|yes" "$RC|$(sent)"
  assert_grep "D8 … one row is left" "SURFACED=1" "$OUT"
  assert_grep "D8b … and the last line says that the diagnosis stopped" "$STOP" "$(last)"
  answers resolved dismissed; run "$sh" gate-answers
  assert_eq "D9 both answered → written, and the diagnosis goes on" "0|yes" "$RC|$(sent)"
  assert_grep "D10 … on the verdict of the gate" "VERDICT=proceed" "$OUT"
  refute_grep "D10b … without the line of a stop" "Diagnose stopped" "$OUT$ERR"
  assert_grep "D11 … at the attested level" "edit 42 --repo o/r --scrub-attested warn" "$(cat "$SENT.args")"
  cp "$SENT" "$W/new"
  assert_eq "D12 … only the two cells changed" '| ambiguity | "\nu" | which \nu? | resolved @ T (reason: chosen) |
| terminology | "b" | what? | dismissed @ T (reason: chosen) |' "$(changed "$TWO")"
  run "$sh" gate-answers EGRESS_RC=10
  assert_exit "D13 a refused write → stops" 1 "$RC"; refute_grep "D14 … without a verdict" "VERDICT=" "$OUT"
  assert_grep "D15 … and says where the answers still are" "the answers are still in $W/answers.json" "$ERR"
  assert_grep "D15b … the last line of stdout as well: the diagnosis stopped" "$STOP" "$(last)"
  run "$sh" gate GH_RC=1; assert_grep "D16b a failed read of the first block → the same last line" "$STOP" "$(last)"
  run "$sh" gate-answers GH_RC=1; assert_eq "D16 a failed read → stops, nothing sent" "1|no" "$RC|$(sent)"
  run "$sh" gate-answers PUSH=false; assert_eq "D17 no write access → stops, nothing sent" "1|no" "$RC|$(sent)"
  printf '%s' "${TWO/what\?/something else?}" > "$BODY_FILE"
  run "$sh" gate-answers; assert_eq "D18 the body changed in between → stops, nothing sent" "1|no" "$RC|$(sent)"

  # spectra-scenario: idd-diagnose-clarity-gate / Nobody can answer / the same as the gate alone
  for body in "$TWO" "$ONE_AUTO" "$DONE" "no block"; do
    printf '%s' "$body" > "$BODY_FILE"
    printf '%s\n' "$body" | python3 -I "$GATE" --issue 42 > "$W/g.out" 2> "$W/g.err"; GRC=$?
    run "$sh" gate IDD_ALL_UNATTENDED=1
    assert_eq "D19 unattended: exit, output and message are those of the gate, and a refusal ends with its line ($GRC)" "$GRC|$(gate_says "$GRC")|$(cat "$W/g.err")" "$RC|$OUT|$ERR"
    assert_eq "D20 … and nothing but the body is read" 1 "$(grep -c . "$GH_LOG")"
    run "$sh" gate PUSH=false
    assert_eq "D21 no write access: the same" "$GRC|$(gate_says "$GRC")|$(cat "$W/g.err")" "$RC|$OUT|$ERR"
  done
  for body in "$ONE_AUTO" "$DONE" "no block"; do
    printf '%s' "$body" > "$BODY_FILE"
    printf '%s\n' "$body" | python3 -I "$GATE" --issue 42 > "$W/g.out" 2> "$W/g.err"
    run "$sh" gate
    assert_eq "D22 a person is here and no row is unanswered: the gate's answer, exit 0" "0|$(cat "$W/g.out")|$(cat "$W/g.err")" "$RC|$OUT|$ERR"
  done
  printf '%s' "$TWO" > "$BODY_FILE"
  mv "$W/root/scripts/clarity-rows.py" "$W/rows.away"; run "$sh" gate; mv "$W/rows.away" "$W/root/scripts/clarity-rows.py"
  assert_true "D23 the helper cannot run → the gate does not pass (exit $RC)" "[ $RC -ne 0 ] && [ $RC -ne 10 ]"
  assert_grep "D23b … and the last line says that the diagnosis stopped" "$STOP" "$(last)"
  mv "$W/root/scripts/lib/unattended-state.sh" "$W/lib.away"; run "$sh" gate; mv "$W/lib.away" "$W/root/scripts/lib/unattended-state.sh"
  assert_eq "D24 the detector is missing → nobody is asked, the gate refuses" "1|" "$RC|$(field row)"

  # spectra-scenario: idd-diagnose-clarity-gate / The run works on another clone / where the marker is looked for
  state mark "$W/clone"
  run "$sh" gate; assert_eq "D25 the marker is in the clone, the session elsewhere: nobody is asked, refused" "1||VERDICT=refuse" "$RC|$(field row)|$(printf '%s' "$OUT" | grep -o 'VERDICT=refuse')"
  run "$sh" gate-sub; assert_eq "D26 … also when the run works in a folder of that clone" "1|" "$RC|$(field row)"
  state clear "$W/clone"; state mark "$W/clone/sub"
  run "$sh" gate-sub; assert_eq "D27 … or the marker is in that folder" "1|" "$RC|$(field row)"
  state clear "$W/clone/sub"
  state mark "$W/home"; run "$sh" gate; state clear "$W/home"
  assert_eq "D28 … or where the session is: not asked either" "1|" "$RC|$(field row)"
  run "$sh" gate-gone; assert_eq "D29 the folder does not exist → stops, nothing read or asked" "1||0" "$RC|$(field row)|$(grep -c . "$GH_LOG")"
  refute_grep "D29b … a value to put right is no stop of the diagnosis" "Diagnose stopped" "$OUT$ERR"

  # spectra-scenario: idd-diagnose-clarity-gate / The body already mentions somebody / which logins are attested
  printf '%s' "$MENTIONED" > "$BODY_FILE"; answers resolved resolved
  run "$sh" gate-answers REAL_NET="$PLUGIN/scripts/gh-egress.sh"
  assert_eq "D30 a body with @login of its own: the answers are written" "0|yes" "$RC|$(sent)"
  assert_grep "D31 … with exactly those logins attested" "--mention-attested=alice,bob-2 " "$(cat "$SENT.args" 2>/dev/null)"
  # spectra-scenario: mention-markdown-safety / A project's virtual environment stands first on PATH / what the steps write then
  VENV="$W/venv/bin:$W/bin"; NET="$PLUGIN/scripts/gh-egress.sh"
  printf '%s' "$SUMMED$MENTIONED" > "$BODY_FILE"; answers resolved resolved
  run "$sh" gate-answers REAL_NET="$NET" PATH="$VENV:$PATH"
  assert_eq "D36 the first python3 has no Markdown parser, a later one on PATH has: the same" "0|yes|1" "$RC|$(sent)|$(grep -c -- '--mention-attested=alice,bob-2 ' "$SENT.args" 2>/dev/null)"
  for body in "$SUMMED$MENTIONED" "$MENTIONED"; do
    printf '%s' "$body" > "$BODY_FILE"; run "$sh" gate-answers REAL_NET="$NET" PATH="$VENV:$W/nopy"
    assert_eq "D37 … no python3 on PATH has it: nothing is sent, and it says what is missing" "1|no|yes" "$RC|$(sent)|$(grep -q 'no python3 on PATH has markdown-it-py' "$W/err" && echo yes)"
  done
  printf '%s' "$MENTIONED" > "$BODY_FILE"; answers resolved resolved
  sed 's/chosen/ask @carol/' "$W/answers.json" > "$W/x" && mv "$W/x" "$W/answers.json"
  run "$sh" gate-answers REAL_NET="$PLUGIN/scripts/gh-egress.sh"
  assert_eq "D32 a login the answer adds is not attested: refused, nothing sent" "1|no" "$RC|$(sent)"
  assert_grep "D33 … and named" "token(s): @carol" "$ERR"
  assert_grep "D34 … and the answers are kept" "the answers are still in $W/answers.json" "$ERR"
  printf '%s' "$TWO" > "$BODY_FILE"; answers resolved resolved; run "$sh" gate-answers
  refute_grep "D35 a body without a mention: no attestation" "--mention-attested" "$(cat "$SENT.args" 2>/dev/null)"

  echo "E. idd-clarify Step 6 and Step 6.5 ($sh)"
  run "$sh" scan NUMBER=42 GITHUB_REPO=o/r SCRUB_LEVEL=warn NEW_BODY="$WAITS"; cp "$SENT" "$W/new" 2>/dev/null
  assert_eq "E0 the write of a scan: the summary asks for the answers (#352)" "0|$ASK" "$RC|$(item)"
  run "$sh" scan NUMBER=42 GITHUB_REPO=o/r SCRUB_LEVEL=warn NEW_BODY="$WAITS" REAL_NET="$NET" PATH="$VENV:$PATH"; cp "$SENT" "$W/new" 2>/dev/null
  assert_eq "E0 … also when the first python3 has no Markdown parser and a later one on PATH has" "0|yes|$ASK" "$RC|$(sent)|$(item)"
  # spectra-scenario: idd-clarify / Source blockquote untouched
  # spectra-scenario: idd-clarify / Pre-existing heading untouched
  QUOTING="${WAITS/## Problem/$QUOTED}"
  run "$sh" scan NUMBER=42 GITHUB_REPO=o/r SCRUB_LEVEL=warn NEW_BODY="$QUOTING"; cp "$SENT" "$W/new" 2>/dev/null
  assert_eq "E0 … the quotation and the sections of the body stay as they are" "0|- **要你做的事**：$ASK" "$RC|$(changed "$QUOTING")"
  # spectra-scenario: idd-clarify / The rows of a scan are asked / after a scan
  run "$sh" ask
  assert_eq "E1 after the scan the unanswered rows are listed" "10|1 2" "$RC|$(field row)"
  run "$sh" ask IDD_ALL_UNATTENDED=1
  assert_eq "E2 unattended: nothing is asked, nothing is read" "0||0" "$RC|$(field row)|$(grep -c . "$GH_LOG")"
  answers later resolved; run "$sh" ask-answers
  assert_eq "E3 a row left for later is no failure of the skill" "0|yes" "$RC|$(sent)"
  assert_grep "E4 … and is counted for the report" "SURFACED=1" "$OUT"
  answers later later; run "$sh" ask-answers; assert_eq "E5 all later → nothing written, 0" "0|no" "$RC|$(sent)"
  answers resolved resolved; run "$sh" ask-answers EGRESS_RC=11
  assert_exit "E6 a refused write is said" 1 "$RC"; assert_grep "E7 … with the file of the answers" "the answers are still in" "$ERR"
  run "$sh" ask PUSH=false
  assert_eq "E9 no write access: nothing is asked, and the body is not read" "0||1" "$RC|$(field row)|$(grep -c . "$GH_LOG")"
  assert_grep "E10 … and it says so" "no write access to o/r" "$OUT"
  state mark "$W/clone"; run "$sh" ask; state clear "$W/clone"
  assert_eq "E11 the marker is in the clone, the session elsewhere: nothing is asked or read" "0||0" "$RC|$(field row)|$(grep -c . "$GH_LOG")"
  mv "$W/root/scripts/lib/unattended-state.sh" "$W/lib.away"; run "$sh" ask; mv "$W/lib.away" "$W/root/scripts/lib/unattended-state.sh"
  assert_eq "E12 the detector is missing: nothing is asked" "0|" "$RC|$(field row)"
  run "$sh" ask-gone; assert_eq "E13 the folder does not exist → stops, nothing asked" "1|" "$RC|$(field row)"
  printf '%s' "$MENTIONED" > "$BODY_FILE"; answers resolved resolved
  run "$sh" ask-answers REAL_NET="$PLUGIN/scripts/gh-egress.sh"
  assert_eq "E14 a body with @login of its own: the answers are written" "0|yes" "$RC|$(sent)"
  printf '%s' "$SUMMED$MENTIONED" > "$BODY_FILE"; answers resolved resolved
  run "$sh" ask-answers REAL_NET="$NET" PATH="$VENV:$PATH"
  assert_eq "E15 the first python3 has no Markdown parser, a later one on PATH has: the same" "0|yes|1" "$RC|$(sent)|$(grep -c -- '--mention-attested=alice,bob-2 ' "$SENT.args" 2>/dev/null)"
  run "$sh" ask-answers REAL_NET="$NET" PATH="$VENV:$W/nopy"; assert_eq "E16 … no python3 on PATH has it: nothing is sent" "1|no" "$RC|$(sent)"
  printf '%s' "$DONE" > "$BODY_FILE"; run "$sh" ask; assert_exit "E8 no unanswered row → 0" 0 "$RC"
done

echo "F. the three places that ask, one text"
# spectra-scenario: choice-first-decision-rendering / Unanswered Clarity rows render choices / where the rows are asked
REF="$PLUGIN/references/clarity-questions.md"
part() { awk -v h="$2" 'index($0, h) == 1 { on = 1; print; next } on && /^### Step / { exit } on' "$SK/$1/SKILL.md"; }
for place in 'idd-diagnose:### Step 0.5: ' 'idd-clarify:### Step 6.5: ' 'idd-issue:### Step 4.6: '; do
  T="$(part "${place%%:*}" "${place#*:}")"
  assert_grep "F1 ${place%%:*} points at the text on how to ask" 'references/clarity-questions.md' "$T"
  assert_grep "F2 … at most four a round" '每輪最多 4 題' "$T"
  assert_grep "F3 … each with a later choice" '每題都有「稍後」' "$T"
done
assert_grep "F4 idd-issue: a row left for later is no failure, so no placeholder" '都不是失敗，不加 placeholder' "$(part idd-issue '### Step 4.6: ')"
assert_grep "F5 idd-clarify Step 0 has a task for it" 'TaskCreate(name="ask_rows"' "$(cat "$SK/idd-clarify/SKILL.md")"
assert_eq "F6 every type of the table of choices has a later choice" 4 "$(grep -c '^| *| 稍後 | `later` |$' "$REF")"
for t in terminology ambiguity missing-context; do assert_output_grep "F7 the text has the choices of $t" "| \`$t\` |" "$REF"; done
# the example of an answers file in the text is one the helper reads: its ids are not those of the body, so 5 and not 2
awk '/^```json$/ { f = 1; next } /^```$/ { f = 0 } f' "$REF" > "$W/example.json"
apply "$SIX" --answers "$W/example.json"; assert_exit "F8 the answers file shown in the text has the form the helper reads" 5 "$RC"
# spectra-scenario: idd-clarify / An unattended run hands its signal on / the calls that carry the directive
ALL="$SK/idd-all/SKILL.md"
section() { awk -v h="$1" 'index($0, h) == 1 { on = 1; next } on && /^### / { exit } on' "$ALL"; }
for ph in 'Phase 1: ' 'Phase 2: '; do
  assert_grep "F11 idd-all ${ph%%:*} passes the directive in an unattended run" 'UNATTENDED MODE — called by /idd-all orchestrator. Suppress AskUserQuestion.' "$(section "### $ph")"
done
assert_grep "F12 idd-issue Step 4.6 hands it on to idd-clarify" 'args 末尾照樣附上那一行' "$(part idd-issue '### Step 4.6: ')"
for place in 'idd-diagnose:### Step 0.5: ' 'idd-clarify:### Step 6.5: ' 'idd-clarify:## Failure modes'; do
  assert_grep "F13 ${place%%:*} says what to do with a refused @login (${place#*:})" '答案裡的 `@login`' "$(awk -v h="${place#*:}" 'index($0, h) == 1 { on = 1; next } on && /^##+ / { exit } on' "$SK/${place%%:*}/SKILL.md")"
done
DG="$(cat "$SK/idd-diagnose/SKILL.md")"
assert_grep "F15 idd-diagnose: every stop without a Diagnosis ends with that line" '沒有貼 Diagnosis 就停下的每一處' "$DG"
assert_grep "F16 … also when exit 10 is taken as a refusal and no block printed it" '自己印 `Diagnose stopped: clarity — #N' "$(part idd-diagnose '### Step 0.5: ')"
assert_true "F17 the task of the Clarity gate stands before the one that reads the issue: an answer changes the body whose digest that one takes (#350)" \
  '[ "$(printf "%s\n" "$DG" | grep -n "TaskCreate(name=\"clarity_gate_check\"" | cut -d: -f1)" -lt "$(printf "%s\n" "$DG" | grep -n "TaskCreate(name=\"read_issue\"" | cut -d: -f1)" ]'
assert_grep "F14 idd-clarify Step 6.5 says what exit 1 of the list means" '結束碼 1：' "$(part idd-clarify '### Step 6.5: ')"
assert_output_grep "F9 the contract says who is there when nobody set a signal" '判成有人在場，但沒有人能回答' "$PLUGIN/references/unattended-contract.md"
assert_eq "F10 the registered reason is the one the gate knows" "$(sed -n 's/^AUTO_REASON = "\([^"]*\)".*/\1/p' "$GATE")" "$(sed -n 's/^AUTO_REASON = "\([^"]*\)".*/\1/p' "$ROWS")"

print_summary "clarity-rows"
