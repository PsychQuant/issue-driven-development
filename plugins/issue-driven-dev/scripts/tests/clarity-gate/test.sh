#!/usr/bin/env bash
# Test: scripts/clarity-gate.py, the reader behind `/idd-diagnose` Step 0.5 (#322).
#
# The gate counted rows with two greps, `| surfaced |` and `| deferred |`. A Status the template does not
# have (`open`, written by a model or by hand) matched neither, so a row that was plainly unanswered counted as
# zero and the diagnose went on. The reader now finds the Status column from the table's header and reads every
# row of that table: a value outside the five is an unresolved row, and the message lists the five.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"
GATE="$PLUGIN/scripts/clarity-gate.py"
DIAGNOSE="$PLUGIN/skills/idd-diagnose/SKILL.md"
TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

gate() { # body → stdout in $OUT, stderr in $ERR, exit in $RC
  OUT=$(printf '%s\n' "$1" | python3 -I "$GATE" --issue 42 2>"$TMP/err"); RC=$?; ERR=$(cat "$TMP/err"); }
line() { printf 'clarity #42: VERDICT=%s BLOCK=%s SURFACED=%s DEFERRED_LEGACY=%s DEFERRED_AUTO=%s UNRECOGNISED=%s' "$@"; }

H4='### Clarity Surface(idd-clarify run 2026-09-08T08:00:00Z)

| Type | Source | Question for you | Status |
|---|---|---|---|'
H5='### Clarity Surface(idd-clarify run 2026-09-08T08:00:00Z, unattended)

| Type | Source | Question for you | Status | Reason |
|---|---|---|---|---|'
AUTO='unattended-auto-Step-4.6-deferred'

# spec-example: idd-diagnose-clarity-gate / a Status outside the five is an unresolved row
echo "A. a Status outside the five (#322)"
gate "$H4
| missing-context | who owns it | read the source | open |"
assert_exit "A1 one row with Status open → refuse" 1 "$RC"
assert_eq "A2 … counted as unrecognised" "$(line refuse yes 0 0 0 1)" "$OUT"
assert_grep "A3 … the message lists the five values" "surfaced, deferred, resolved, dismissed, passed" "$ERR"
assert_grep "A4 … and shows what the row says" 'row 1: Status "open"' "$ERR"
gate "$H4
| a | x | ? | open |
| b | x | ? | open |
| c | x | ? | open |
| d | x | ? | open |"
assert_eq "A5 four rows with Status open → four unresolved" "$(line refuse yes 0 0 0 4)" "$OUT"
gate "$H4
| a | x | ? | Surfaced |"
assert_eq "A6 the values are case-sensitive: Surfaced is not one of the five" "$(line refuse yes 0 0 0 1)" "$OUT"
gate "$H4
| a | x | ? |  |"
assert_eq "A7 an empty Status cell is unresolved" "$(line refuse yes 0 0 0 1)" "$OUT"
gate "$H4
| a | x | ? |"
assert_eq "A8 a row too short to have a Status cell is unresolved" "$(line refuse yes 0 0 0 1)" "$OUT"
gate "$H4
| a | x | ? | resolvedish |"
assert_eq "A9 a word that only begins like one of the five is not it" "$(line refuse yes 0 0 0 1)" "$OUT"
gate "$H4
| a | x | ? | resolved |
| b | x | ? | open |"
assert_eq "A10 a resolved row does not cancel an unrecognised one" "$(line refuse yes 0 0 0 1)" "$OUT"
assert_grep "A11 … and the row is numbered" 'row 2: Status "open"' "$ERR"
gate "### Clarity Surface

| Type | Source | Question for you | State |
|---|---|---|---|
| a | x | ? | open |
| b | x | ? | resolved |"
assert_eq "A12 the block's table has no Status column: no row can be judged, each is unresolved" "$(line refuse yes 0 0 0 2)" "$OUT"
assert_grep "A13 … and the message says why" "row 1: (the table has no Status column)" "$ERR"

echo "B. the five values, as the skills write them"
gate "$H4
| a | x | ? | surfaced |"
assert_exit "B1 surfaced → refuse" 1 "$RC"
assert_eq "B2 … counted as surfaced" "$(line refuse yes 1 0 0 0)" "$OUT"
assert_grep "B3 … the message keeps the three ways out" "/idd-clarify #42 --status resolved=<idx>,<reason>" "$ERR"
gate "$H4
| a | x | ? | surfaced |
| b | x | ? | resolved @ 2026-09-08T09:00:00Z |
| c | x | ? | dismissed @ 2026-09-08T09:00:00Z (reason: not a term here) |"
# spectra-scenario: idd-diagnose-clarity-gate / Mixed surfaced and resolved triggers refuse
assert_eq "B4 surfaced with resolved and dismissed → refuse on the one" "$(line refuse yes 1 0 0 0)" "$OUT"
gate "$H4
| a | x | ? | resolved @ 2026-11-11T13:57:58Z (reason: detect the plan; [decision](https://example.test/1)) |
| b | x | ? | resolved (was: dismissed @ 2026-05-21T22:18:33Z; reason: misuse) |
| c | x | ? | dismissed |"
assert_exit "B5 resolved and dismissed with their suffixes → proceed" 0 "$RC"
assert_eq "B6 … nothing unresolved" "$(line proceed yes 0 0 0 0)" "$OUT"
assert_eq "B7 … and nothing on stderr" "" "$ERR"
gate "$H4
| (none) | — | no issues detected | passed |"
assert_eq "B8 the passed marker row → proceed" "$(line proceed yes 0 0 0 0)" "$OUT"
gate "$H5
| a | x | ? | resolved @ 2026-11-11T13:57:58Z (reason: r) | $AUTO |"
assert_eq "B9 a resolved row that keeps its Reason cell → proceed" "$(line proceed yes 0 0 0 0)" "$OUT"

echo "C. deferred rows: the registered reason, and every other"
gate "$H5
| a | x | ? | deferred | $AUTO |"
assert_exit "C1 one auto-deferred row → proceed" 0 "$RC"
assert_eq "C2 … counted as auto" "$(line proceed yes 0 0 1 0)" "$OUT"
assert_grep "C3 … with the warn line" "[Step 0.5] 1 row(s) auto-deferred under unattended mode (reason: $AUTO) — proceeding with warn" "$ERR"
gate "$H4
| (deferred) | /idd-clarify invocation failed | run it | deferred |"
# spectra-scenario: idd-diagnose-clarity-gate / Deferred row with no Reason field (legacy schema)
assert_eq "C4 deferred in the four-column table (no Reason) → refuse" "$(line refuse yes 0 1 0 0)" "$OUT"
gate "$H5
| a | x | ? | deferred | clarify-failed-network |"
assert_eq "C5 deferred with another reason → refuse" "$(line refuse yes 0 1 0 0)" "$OUT"
gate "$H5
| a | x | ? | deferred | $AUTO-extra |"
assert_eq "C6 the reason is matched whole: a suffix → refuse" "$(line refuse yes 0 1 0 0)" "$OUT"
gate "$H5
| a | x | ? | deferred | Unattended-Auto-Step-4.6-Deferred |"
assert_eq "C7 the reason is case-sensitive → refuse" "$(line refuse yes 0 1 0 0)" "$OUT"
gate "$H5
| a | x | ? | deferred | unattended-auto-Step-4x6-deferred |"
assert_eq "C8 the dot is a dot → refuse" "$(line refuse yes 0 1 0 0)" "$OUT"
gate "$H5
| a | x | ? | deferred | $AUTO |
| b | x | ? | surfaced | |"
assert_eq "C9 auto-deferred with surfaced → refuse, both counted" "$(line refuse yes 1 0 1 0)" "$OUT"
assert_grep "C10 … the message tells the three counts apart" "Deferred rows (unattended-auto, registry-cited): 1" "$ERR"
gate "$H5
| a | x | ? | deferred | $AUTO |
| b | x | ? | deferred | |"
assert_eq "C11 auto-deferred with legacy deferred → refuse" "$(line refuse yes 0 1 1 0)" "$OUT"
gate "$H4
| a | x | ? | deferred | $AUTO |"
assert_eq "C12 a fifth cell without a Reason header is read as the reason (as before)" "$(line proceed yes 0 0 1 0)" "$OUT"

echo "D. where the block is, and where it ends"
gate "## Problem

text"
assert_exit "D1 no block → proceed" 0 "$RC"
assert_eq "D2 … BLOCK=no" "$(line proceed no 0 0 0 0)" "$OUT"
assert_grep "D3 … with the legacy log line" "[Step 0.5] no Clarity Surface block found (legacy issue — pre-v2.71.0). Proceeding to Step 1." "$ERR"
FENCE='```'
gate "## Problem

The block looks like this:

$FENCE
### Clarity Surface

| Type | Source | Question for you | Status |
|---|---|---|---|
| a | x | ? | surfaced |
$FENCE"
assert_eq "D4 a block that is only inside a code fence is no block (#181)" "$(line proceed no 0 0 0 0)" "$OUT"
TAIL='

---

## Current Status

**Phase**: created

| Task | Status |
|---|---|
| look at what surfaced | surfaced |
| another | open |

### Key Decisions
- none'
gate "$H4
| a | x | ? | resolved @ 2026-09-08T09:00:00Z |$TAIL"
assert_eq "D5 a table under '## Current Status' is not in the block" "$(line proceed yes 0 0 0 0)" "$OUT"
gate "$H4
| a | x | ? | resolved |

# Appendix

| a | surfaced |"
assert_eq "D6 a level-1 heading ends the block" "$(line proceed yes 0 0 0 0)" "$OUT"
gate "$H4
| a | x | ? | surfaced |

#### note
| extra | surfaced |"
assert_eq "D7 a level-4 heading does not end the block; a row without a header that says surfaced counts (unchanged)" \
  "$(line refuse yes 2 0 0 0)" "$OUT"
gate "$H4
| a | x | ? | resolved |

Some prose, then an unrelated table inside the same block:

| x | y |
|---|---|
| not | a clarity row |
| open | question |"
assert_eq "D8 a table without a Status column is not judged on the five values" "$(line proceed yes 0 0 0 0)" "$OUT"
for head in '### Clarity Surface' '### Clarity Surface (deferred — see retry hint)' '### Clarity Surface（idd-clarify run 2026-12-05T10:10:05Z）'; do
  gate "$head

| Type | Source | Question for you | Status |
|---|---|---|---|
| a | x | ? | open |"
  assert_eq "D9 heading '$head' is the block" "$(line refuse yes 0 0 0 1)" "$OUT"
done
gate "$H4
| a | x | ? | resolved |

### Clarity Surface(idd-clarify run 2026-10-01T00:00:00Z)

| Type | Source | Question for you | Status |
|---|---|---|---|
| b | x | ? | open |"
assert_eq "D10 a second block is read too" "$(line refuse yes 0 0 0 1)" "$OUT"
gate "$H4
| a | a \\| b | ? | resolved |"
assert_eq "D11 an escaped pipe in a cell does not shift the columns" "$(line proceed yes 0 0 0 0)" "$OUT"
gate "### Clarity Surface

| Type | Source | Question for you | **Status** |
|:---|:---:|---|---:|
| a | x | ? | open |"
assert_eq "D12 an emphasised Status header and an aligned separator are read" "$(line refuse yes 0 0 0 1)" "$OUT"
BODY_CRLF=$(printf '### Clarity Surface\r\n\r\n| Type | Source | Question for you | Status |\r\n|---|---|---|---|\r\n| a | x | ? | open |\r\n')
gate "$BODY_CRLF"
assert_eq "D13 CRLF line endings" "$(line refuse yes 0 0 0 1)" "$OUT"

# spec-example: idd-diagnose-clarity-gate / a table without leading pipes, and code fences
gate "### Clarity Surface

Type | Source | Question for you | Status
--- | --- | --- | ---
a | x | ? | surfaced
b | x | ? | open
c | x | ? | resolved"
assert_eq "D14 a table whose rows have no leading pipe is read" "$(line refuse yes 1 0 0 1)" "$OUT"
gate "### Clarity Surface

a | x | ? | surfaced |"
assert_eq "D15 … a row without a header too, as the grep before #322 did" "$(line refuse yes 1 0 0 0)" "$OUT"
gate "### Clarity Surface

One of a | b applies:
| Type | Source | Question for you | Status |
|---|---|---|---|
| a | x | ? | open |"
assert_eq "D16 a line with a pipe directly above the table does not hide its header" "$(line refuse yes 0 0 0 1)" "$OUT"
gate "### Clarity Surface

Either a | b.

| Type | Source | Question for you | State |
|---|---|---|---|
| a | x | ? | open |"
assert_eq "D17 … and a line with a pipe is not the first table" "$(line refuse yes 0 0 0 1)" "$OUT"
BLOCK="$H4
| a | x | ? | surfaced |"
fenced() { gate "$1
$BLOCK
$2"; }
fenced '~~~' '~~~'
assert_eq "D18 a ~~~ fence is a fence" "$(line proceed no 0 0 0 0)" "$OUT"
fenced '````' '````'
assert_eq "D19 a fence of four backticks" "$(line proceed no 0 0 0 0)" "$OUT"
gate "~~~
$FENCE
~~~
$BLOCK"
assert_eq "D20 a fence is closed only by its own character: backticks inside ~~~ open nothing" "$(line refuse yes 1 0 0 0)" "$OUT"
gate "$FENCE$FENCE
$FENCE
$FENCE$FENCE
$BLOCK"
assert_eq "D21 a shorter run does not close it, and opens nothing" "$(line refuse yes 1 0 0 0)" "$OUT"
gate "    $FENCE
$BLOCK"
assert_eq "D22 four leading blanks are not a fence" "$(line refuse yes 1 0 0 0)" "$OUT"
gate "$FENCE
$FENCE text
$FENCE
$BLOCK"
assert_eq "D23 a closing fence has nothing after it" "$(line refuse yes 1 0 0 0)" "$OUT"
gate "${FENCE}not a fence${FENCE}
$BLOCK"
assert_eq "D24 backticks with a backtick in the rest of the line are inline code, not a fence" "$(line refuse yes 1 0 0 0)" "$OUT"
for f in "$FENCE" '~~~'; do
  fenced "$f" ""
  assert_eq "D25 a fence ($f) that is never closed and holds the heading → refuse" "$(line refuse yes 0 0 0 1)" "$OUT"
  assert_grep "D26 … and the message names the fence" "code fence opened on line 1 is never closed" "$ERR"
done
gate "### Clarity Surface

$FENCE
| a | x | ? | surfaced |"
assert_eq "D27 … one that is never closed and holds rows of the block → refuse" "$(line refuse yes 0 0 0 1)" "$OUT"
gate "$H4
| a | x | ? | resolved |

## Notes

$FENCE
a | b"
assert_eq "D28 … one after the block that holds neither → proceed" "$(line proceed yes 0 0 0 0)" "$OUT"

echo "E. usage"
printf 'x\n' | python3 -I "$GATE" >/dev/null 2>&1; assert_exit "E1 no --issue → 2" 2 $?
printf 'x\n' | python3 -I "$GATE" --issue abc >/dev/null 2>&1; assert_exit "E2 a non-numeric issue → 2" 2 $?
printf 'x\n' | python3 -I "$GATE" --issue 42 --what >/dev/null 2>&1; assert_exit "E3 an unknown option → 2" 2 $?
OUT=$(printf '%s\n' "$H4
| a | x | ? | $(printf 'bad\033[31m%0200d' 0) |" | python3 -I "$GATE" --issue 42 2>"$TMP/err"); ERR=$(cat "$TMP/err")
refute_grep "E4 a control character of the body does not reach the terminal" "$(printf '\033')" "$ERR"
MAXLEN=$(awk '{ if (length($0) > m) m = length($0) } END { print m + 0 }' "$TMP/err")
assert_true "E5 a long Status is cut in the message (longest line: $MAXLEN)" "[ $MAXLEN -gt 0 ] && [ $MAXLEN -lt 200 ]"

echo "F. the skill calls the reader"
assert_output_grep "F1 Step 0.5 calls clarity-gate.py" 'scripts/clarity-gate.py" --issue "$NUMBER"' "$DIAGNOSE"
refute_output_grep "F2 Step 0.5 has no row-counting grep of its own" 'SURFACED_COUNT=' "$DIAGNOSE"
refute_output_grep "F3 … nor a block-cutting awk" 'BLOCK=$(echo "$BODY_SCAN"' "$DIAGNOSE"
assert_output_grep "F4 a failed read of the issue stops the step" 'Step 0.5: could not read issue' "$DIAGNOSE"
assert_output_grep "F5 the registered reason is still cited in the skill" "$AUTO" "$DIAGNOSE"

# spec-example: idd-diagnose-clarity-gate / a failed read is not a body without a block
echo "G. the Step 0.5 block as written, with a stand-in gh"
# The block is the fenced bash block that calls the reader; it is cut out of the skill and run from a file,
# after a function that stands in for gh (a function needs no executable bit).
awk '/^```bash$/ { buf = ""; on = 1; next }
     on && /^```$/ { if (buf ~ /clarity-gate\.py/) { printf "%s", buf; exit } on = 0; next }
     on { buf = buf $0 "\n" }' "$DIAGNOSE" > "$TMP/block.sh"
require "G1 the block was found" test -s "$TMP/block.sh"
G_SAFE=1
[ "$(grep -c . "$TMP/block.sh")" -le 16 ] || G_SAFE=0
if sed 's/git -C "$CWD" rev-parse --show-toplevel//' "$TMP/block.sh" | grep -qE '(^|[^[:alnum:]_])(git|rm|curl|eval)([^[:alnum:]_]|$)'; then G_SAFE=0; fi
assert_eq "G2 the block is short and runs only gh, the name of the folder and the readers (safe to run)" "1" "$G_SAFE"
if [ "$G_SAFE" = 1 ]; then
  { printf '%s\n' 'gh() { [ -f "$GH_BODY" ] || { echo "gh: boom" >&2; return 1; }; cat "$GH_BODY"; }'; sed -e "s|'<N>'|'42'|" -e "s|'<OWNER/REPO>'|'o/r'|" -e "s|'<CWD>'|'$TMP'|" -e "s/'<yes|no>'/'no'/" "$TMP/block.sh"; } > "$TMP/step05.sh"
  step() { # body file (missing → gh fails) → $OUT (both streams), $RC
    # #414: the block carries its own values; the placeholders are filled in above, nothing comes from the environment
    # Nobody is there to ask: the cases with a person are in the suite clarity-rows (#422).
    OUT=$(GH_BODY="$1" IDD_ALL_UNATTENDED=1 CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$TMP/step05.sh" 2>&1); RC=$?; }
  step "$TMP/absent"
  assert_exit "G3 a failed read → the step stops" 1 "$RC"
  assert_grep "G4 … and says the gate was not evaluated" "the Clarity Surface gate was not evaluated" "$OUT"
  refute_grep "G5 … and does not read it as a body without a block" "no Clarity Surface block found" "$OUT"
  printf '%s\n' "$H4" "| a | x | ? | open |" > "$TMP/body-open"
  step "$TMP/body-open"
  assert_exit "G6 a row with Status open → the step stops" 1 "$RC"
  assert_grep "G7 … with the reader's verdict line" "clarity #42: VERDICT=refuse" "$OUT"
  assert_grep "G7b … and the last line is the one /idd-all ends its run on (#422)" "Diagnose stopped: clarity — #42 " "$(printf '%s\n' "$OUT" | tail -n 1)"
  printf '%s\n' "$H4" "| a | x | ? | resolved @ 2026-09-08T09:00:00Z |" > "$TMP/body-ok"
  step "$TMP/body-ok"
  assert_exit "G8 all rows resolved → the step goes on" 0 "$RC"
  assert_grep "G9 … with the reader's verdict line" "clarity #42: VERDICT=proceed" "$OUT"
fi

echo "G. a question written by hand in multi-finding mode (#837)"
# spec-example: idd-issue-multi-finding-source / an open question in a multi-finding draft
MF="$(awk '/^\*\*multi-finding 裡還沒回答的問題怎麼記/' "$PLUGIN/skills/idd-issue/SKILL.md")"
assert_grep "idd-issue says which format a hand-written question takes" '../idd-clarify/SKILL.md' "$MF"
assert_grep "...and the one Status value" 'Status 只寫 `surfaced`' "$MF"
# the template it points at, with a question in it, as the gate reads it
TEMPLATE="$(awk '/^\*\*Compose `### Clarity Surface` block\*\*/ { on = 1 } on && /^```markdown/ { f = 1; next } f && /^```/ { exit } f' "$PLUGIN/skills/idd-clarify/SKILL.md")"
gate_mf() { printf '%s\n' "$1" | python3 -I "$PLUGIN/scripts/clarity-gate.py" --issue 1 2>/dev/null; }
assert_grep "a row of that template with surfaced stops the diagnosis as an open question" "VERDICT=refuse BLOCK=yes SURFACED=3 DEFERRED_LEGACY=0 DEFERRED_AUTO=0 UNRECOGNISED=0" "$(gate_mf "$TEMPLATE")"
assert_grep "a row with open is a value the gate does not know" "SURFACED=0 DEFERRED_LEGACY=0 DEFERRED_AUTO=0 UNRECOGNISED=3" "$(gate_mf "${TEMPLATE//surfaced/open}")"

print_summary "clarity-gate"
