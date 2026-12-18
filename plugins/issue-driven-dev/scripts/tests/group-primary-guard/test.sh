#!/usr/bin/env bash
# test.sh — idd-issue Step 3.G stops when the primary issue was not created, and
# hands its number to the later steps (PsychQuant/issue-driven-development#438).
#
# Step 3.G created the primary issue with PRIMARY_URL=$(gh-egress.sh create …)
# and PRIMARY_NUM=$(basename "$PRIMARY_URL"), unchecked. When the create failed
# (missing label, a gh-egress refusal, network) both were empty, and the block
# went on to file a tracking issue in every tracking repo whose body read
# "> Tracking primary: owner/repo#" — a dangling reference on someone else's
# repo — and then posted the cross-link comment to issue ''. And group mode never
# assigned $NUMBER, which Step 3.6 builds the baseline tag from.
#
# This suite RUNS the block: it is cut out of the shipped SKILL.md and executed
# against a stub gh-egress.sh that records every call, so what is asserted is
# what a literal run of the skill text does.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL="$HERE/../../../skills/idd-issue/SKILL.md"
. "$HERE/../../lib/assert-helpers.sh"

echo "idd-issue group mode: primary-create guard (#438)"

TROOT="$(mktemp -d)" || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TROOT"' EXIT

# --- the block under test: Step 3.G's creation-order fence -------------------
BLOCK="$TROOT/block.sh"
awk '
  /^#### 3\.G /            { in_g = 1; next }
  in_g && /^### Step 3\.5/ { exit }
  in_g && /^```bash[[:space:]]*$/ { inb = 1; buf = ""; next }
  in_g && inb && /^```[[:space:]]*$/ {
    if (buf ~ /PRIMARY_URL=/) { printf "%s", buf; found = 1; exit }
    inb = 0; next
  }
  inb { buf = buf $0 "\n" }
  END { exit found ? 0 : 1 }
' "$SKILL" > "$BLOCK"
assert_exit "fixture: Step 3.G creation block extracted" 0 $?
assert_output_grep "fixture: the block creates the primary through gh-egress" 'scripts/gh-egress.sh" create' "$BLOCK"
assert_output_grep "fixture: the block has the tracking loop" 'for TRACKING_REPO in' "$BLOCK"
bash -n "$BLOCK" 2>/dev/null
assert_exit "fixture: the block is valid bash" 0 $?

# --- stub gh-egress.sh ---------------------------------------------------------
# Records one line per call (verb, issue number for comment, --repo, and the
# first body line), then answers per $STUB_PRIMARY for the primary repo.
PLUGIN="$TROOT/plugin"; mkdir -p "$PLUGIN/scripts"
cat > "$PLUGIN/scripts/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
verb="$1"; shift
num=""; repo=""; body=""
case "$verb" in comment) case "${1:-}" in --*) ;; *) num="${1:-}"; [ $# -gt 0 ] && shift ;; esac ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) repo="${2:-}"; shift ;;
    --body) body="${2:-}"; shift ;;
  esac
  shift
done
printf '%s|%s|%s|%s\n' "$verb" "$num" "$repo" "$(printf '%s' "$body" | head -1)" >> "$CALLS"
if [ "$verb" = create ]; then
  if [ "$repo" = "own/primary" ]; then
    case "$STUB_PRIMARY" in
      ok)        echo "https://github.com/own/primary/issues/42" ;;
      crlf)      printf 'https://github.com/own/primary/issues/42\r\n' ;;
      refuse)    echo "✗ gh-egress: REFUSED (stub)" >&2; exit 13 ;;
      silent)    exit 0 ;;                                   # exit 0, prints nothing
      garbage)   echo "could not create issue" ;;            # exit 0, not a URL
      url_fail)  echo "https://github.com/own/primary/issues/42"; exit 1 ;;
      zero)      echo "https://github.com/own/primary/issues/0" ;;
    esac
  else
    echo "https://github.com/$repo/issues/7"
  fi
fi
exit 0
STUB

# 3.G resolves each repository's labels through scripts/issue-labels.py (#439); here a stub that answers with the type
printf '%s\n' 'import sys' 'a = sys.argv' 'print(a[a.index("--type") + 1] if "--type" in a else "")' > "$PLUGIN/scripts/issue-labels.py"

run_block() { # $1 = STUB_PRIMARY mode → sets RC; writes $CALLS, $OUT, $ERR
  CALLS="$TROOT/calls-$1.log"; OUT="$TROOT/out-$1.txt"; ERR="$TROOT/err-$1.txt"
  : > "$CALLS"
  CALLS="$CALLS" STUB_PRIMARY="$1" CLAUDE_PLUGIN_ROOT="$PLUGIN" BLOCK="$BLOCK" bash -c '
    PRIMARY_REPO="own/primary"
    TRACKING_REPOS=("other/bar" "other/glue")
    TRACKING_BODY_MODE="minimal"
    TITLE="t"; FULL_BODY="full body"; ONE_LINE_SUMMARY="one line"; TYPE="bug"; SCRUB_LEVEL="warn"
    unset NUMBER
    . "$BLOCK"
    echo "AFTER NUMBER=[${NUMBER-unset}] PRIMARY_NUM=[${PRIMARY_NUM-unset}]"
  ' > "$OUT" 2> "$ERR"
  RC=$?
}
count() { grep -c "$1" "$2" || true; }

# --- the failure modes: nothing may be filed anywhere else --------------------
for mode in refuse silent garbage url_fail zero; do
  run_block "$mode"
  if [ "$RC" -ne 0 ]; then pass "$mode: the block stops with a non-zero status"; else fail "$mode: the block stops with a non-zero status" "exit 0"; fi
  assert_eq "$mode: exactly one call was made (the primary create)" "1" "$(wc -l < "$CALLS" | tr -d ' ')"
  assert_eq "$mode: no tracking issue was created" "0" "$(count '^create|[^|]*|other/' "$CALLS")"
  assert_eq "$mode: no cross-link comment was posted" "0" "$(count '^comment|' "$CALLS")"
  assert_output_grep "$mode: the stop is said on stderr" 'no tracking issue is created' "$ERR"
  assert_output_grep "$mode: …naming the primary repo" 'own/primary' "$ERR"
  refute_output_grep "$mode: nothing after the block ran" 'AFTER NUMBER=' "$OUT"
done
# a URL together with a failure is told apart: the issue may exist
run_block url_fail
assert_output_grep "url_fail: says the primary issue may exist" 'may exist' "$ERR"
run_block refuse
assert_output_grep "refuse: says the primary issue was not created" 'was not created' "$ERR"
assert_output_grep "refuse: reports the wrapper's exit status" 'exit 13' "$ERR"

# --- CONTROL: a normal run still does everything -------------------------------
for mode in ok crlf; do
  run_block "$mode"
  assert_exit "$mode: the block completes" 0 "$RC"
  assert_eq "$mode: four calls — primary, two tracking, one comment" "4" "$(wc -l < "$CALLS" | tr -d ' ')"
  assert_eq "$mode: the primary is created first" "create||own/primary|full body" "$(sed -n 1p "$CALLS")"
  assert_eq "$mode: tracking issue 1 points at the real primary number" \
    "create||other/bar|> Tracking primary: own/primary#42" "$(sed -n 2p "$CALLS")"
  assert_eq "$mode: tracking issue 2 points at the real primary number" \
    "create||other/glue|> Tracking primary: own/primary#42" "$(sed -n 3p "$CALLS")"
  assert_eq "$mode: the cross-link comment goes to the primary issue" \
    "comment|42|own/primary|Tracked in:" "$(sed -n 4p "$CALLS")"
  assert_output_grep "$mode: \$NUMBER is the primary number for the later steps" \
    'AFTER NUMBER=[42] PRIMARY_NUM=[42]' "$OUT"
done

# --- no dangling reference can be composed --------------------------------------
# The old block's failure body was literally "…primary#" + newline. With the guard
# no call log of a failed run contains a reference that ends at the '#'.
for mode in refuse silent garbage url_fail zero; do
  refute_grep_re "$mode: no 'Tracking primary: …#' without a number in any call" \
    'Tracking primary: [^#]*#$' "$(cat "$TROOT/calls-$mode.log")"
done

# --- Step 3.6 says which number it tags, per mode -------------------------------
STEP36="$TROOT/step36.md"
awk '/^### Step 3\.6: /{on=1} on && /^### Step 4: /{exit} on' "$SKILL" > "$STEP36"
require "fixture: Step 3.6 section extracted" test -s "$STEP36"
assert_output_grep "Step 3.6: names the group-mode number" 'NUMBER="$PRIMARY_NUM"' "$STEP36"
assert_output_grep "Step 3.6: has a row for single mode" 'Single repo（3.A）' "$STEP36"
assert_output_grep "Step 3.6: has a row for group mode" 'Group（3.G）' "$STEP36"
assert_output_grep "Step 3.6: has a row for bundle mode" 'Bundle（3.B）' "$STEP36"
# and the tag line still reads $NUMBER, which is what the table explains
assert_output_grep "Step 3.6: the tag is still built from \$NUMBER" 'NUMBER' "$STEP36"

print_summary "group-primary-guard (#438)"
