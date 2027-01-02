#!/usr/bin/env bash
# tracker-check suite (#357) — scripts/tracker-check.py answers one question for the skills that start work
# (/idd-all, /idd-implement, /idd-verify): is this issue a tracker? A tracker lists the issues that carry the work
# (the Epic of `idd-issue --bundle-mode`, a north-star roadmap); it is never diagnosed, implemented or verified.
#
# The rule is a closed list of two signals: a tracker label (`north-star`, `epic`), or the first Phase line of the
# body as GitHub renders it, outside code blocks, saying `tracking`. The label alone was not enough: the bundle
# handler attaches `epic` only in a repository that has that label (#356), so its Epic may carry no label at all.
#
# gh is a stub that answers `gh api repos/<o>/<r>/issues/<n>` from $ISSUES/<n>.json and logs every call.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
TC="$PLUGIN/scripts/tracker-check.py"
LIB="$PLUGIN/scripts/lib"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/tracker-check-XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT
ISSUES="$TMP/issues"; mkdir -p "$ISSUES"

cat > "$TMP/stub-gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
if [ "${1:-}" = api ]; then
  n="${2##*/}"
  if [ -f "$ISSUES/$n.json" ]; then cat "$ISSUES/$n.json"; exit 0; fi
  echo "gh: Not Found (HTTP 404)" >&2; exit 1
fi
exit 1
STUB
chmod +x "$TMP/stub-gh"
export IDD_CLOSE_STAGE_TEST=1 IDD_GH="$TMP/stub-gh" GH_LOG="$TMP/gh.log" ISSUES

issue() { # number state labels(csv) body-md body-html
  python3 - "$ISSUES/$1.json" "$1" "$2" "$3" "$4" "$5" <<'PY'
import json, sys
path, number, state, labels, body, html = sys.argv[1:7]
json.dump({"number": int(number), "state": state, "title": "t",
           "labels": [{"name": l} for l in labels.split(",") if l], "body": body, "body_html": html}, open(path, "w"))
PY
}
tc() { python3 "$TC" "$@" > "$TMP/out" 2> "$TMP/err"; RC=$?; }

P_TRACKING='<p dir="auto"><strong>Phase</strong>: tracking</p>'
issue 1 open "bug" "A plain issue." '<p dir="auto">A plain issue.</p>'
issue 2 open "bug,epic" "An epic by label." '<p dir="auto">An epic by label.</p>'
issue 3 open "North-Star" "Roadmap." '<p dir="auto">Roadmap.</p>'
issue 4 open "" '**Phase**: tracking

## Children
- [ ] #5
- [x] #6
- [ ] #7 (blocked by #6)' "$P_TRACKING"'<h2 dir="auto">Children</h2><ul><li>#5</li><li>#6</li><li>#7 (blocked by #6)</li></ul>'
issue 5 open "" "child" '<p dir="auto">child</p>'
issue 6 closed "" "child" '<p dir="auto">child</p>'
issue 7 open "" "child" '<p dir="auto">child</p>'
issue 8 open "" 'The template says:

```
**Phase**: tracking
```' '<p dir="auto">The template says:</p><pre><code>**Phase**: tracking
</code></pre>'
issue 9 open "" '**Phase**: diagnosed' '<p dir="auto"><strong>Phase</strong>: diagnosed</p>'
issue 10 open "" 'text without a rendering' ''
issue 11 open "epic-candidate,not-epic" "fuzzy" '<p dir="auto">fuzzy</p>'
issue 12 open "" '**Phase**: tracking

## Children
- [x] #6' "$P_TRACKING"
issue 13 open "" '**Phase**: tracking

- [ ] #404' "$P_TRACKING"

echo "── check: the two signals ──"
# spec-example: north-star-tracker / the two signals
tc check --repo o/r 1
assert_exit "a plain issue: exit 0" 0 "$RC"
assert_output_grep "a plain issue: says it is not a tracker" "#1 is not a tracker" "$TMP/out"
tc check --repo o/r 2
assert_exit "the epic label: exit 3" 3 "$RC"
assert_output_grep "the epic label: names the signal" "label epic" "$TMP/out"
tc check --repo o/r 3
assert_exit "the north-star label, whatever its letter case: exit 3" 3 "$RC"
tc check --repo o/r 4
assert_exit "Phase: tracking in the body, no label: exit 3" 3 "$RC"
assert_output_grep "Phase: tracking: names the signal" "Phase: tracking" "$TMP/out"
tc check --repo o/r 8
assert_exit "a Phase line inside a code block does not count: exit 0" 0 "$RC"
tc check --repo o/r 9
assert_exit "another phase is not a tracker: exit 0" 0 "$RC"
tc check --repo o/r 11
assert_exit "a label that only contains the word is not a tracker label: exit 0" 0 "$RC"

echo "── check: what the answer says ──"
tc check --repo o/r 4
assert_output_grep "a tracker: the work is not done on it" "not diagnosed, implemented or verified" "$TMP/out"
assert_output_grep "a tracker: the children are counted" "1 of 3 children closed" "$TMP/out"
assert_output_grep "a tracker: the open children are named" "#5, #7" "$TMP/out"
refute_output_grep "a tracker with open children: closing is not offered yet" "/idd-close" "$TMP/out"
tc check --repo o/r 12
assert_output_grep "every child closed: the tracker can be closed" "/idd-close #12" "$TMP/out"
tc check --repo o/r 13
assert_exit "a child that cannot be read does not change the answer: exit 3" 3 "$RC"
assert_output_grep "a child that cannot be read is listed as unknown" "state unknown: #404" "$TMP/out"
refute_output_grep "and closing is not offered" "/idd-close" "$TMP/out"
tc check --repo o/r 2
refute_output_grep "a tracker without a task list: no children sentence" "children closed" "$TMP/out"
# the next step a background skill names is one of the four entries a person calls, or nothing
tc check --repo o/r 4 12
refute_grep_re "the answer names no skill other than /idd-close" '/idd-(all|issue|list|implement|verify|diagnose|update|all-chain)' "$(cat "$TMP/out")"

echo "── check: several issues, and reads that fail ──"
# spec-example: north-star-tracker / exit codes
tc check --repo o/r 1 4 9
assert_exit "one tracker among several: exit 3" 3 "$RC"
assert_output_grep "several: the tracker is named" "#4 is a tracker" "$TMP/out"
assert_output_grep "several: the others are answered too" "#9 is not a tracker" "$TMP/out"
tc check --repo o/r 99
assert_exit "an issue that cannot be read: exit 1" 1 "$RC"
assert_output_grep "an issue that cannot be read: the reason is on stderr" "#99" "$TMP/err"
tc check --repo o/r 1 99
assert_exit "one unreadable issue among several: exit 1, not 0" 1 "$RC"
tc check --repo o/r 4 99
assert_exit "a tracker and an unreadable issue: exit 1 (the stricter answer)" 1 "$RC"
tc check --repo o/r 10
assert_exit "a body GitHub did not render: exit 1" 1 "$RC"
issue 14 open "epic" 'text without a rendering' ''
tc check --repo o/r 14
assert_exit "a tracker label decides without the rendering: exit 3" 3 "$RC"

echo "── check: usage ──"
tc check --repo o/r
assert_exit "no issue: exit 2" 2 "$RC"
tc check --repo o/r 0
assert_exit "issue 0: exit 2" 2 "$RC"
tc check --repo o/r 1x
assert_exit "not a number: exit 2" 2 "$RC"
tc check --repo "not a repo" 1
assert_exit "a repository that is not owner/name: exit 2" 2 "$RC"
tc check 1
assert_exit "no --repo: exit 2" 2 "$RC"
: > "$GH_LOG"; tc check --repo o/r 1x 4
assert_eq "a usage error reads nothing from GitHub" "" "$(cat "$GH_LOG")"

echo "── epic-body: what the bundle handler sends ──"
# spec-example: idd-issue-bundle / epic-body
tc epic-body --count 3 --mode ordered
assert_exit "epic-body: exit 0" 0 "$RC"
BODY="$TMP/body.md"; cp "$TMP/out" "$BODY"
assert_eq "the first line is the Phase line" '**Phase**: tracking' "$(head -1 "$BODY")"
assert_eq "the last line is the Children heading (the parent handler appends under it)" '## Children' "$(tail -1 "$BODY")"
assert_output_grep "says how many items and in which mode" "3-item bundle (ordered)" "$BODY"
assert_output_grep "says a milestone counts and a tracker carries the order" "milestone" "$BODY"
refute_output_grep "no literal backslash-n in the body" '\n' "$BODY"
tc epic-body --count 2 --mode unordered
assert_output_grep "the mode is the one given" "2-item bundle (unordered)" "$TMP/out"
tc epic-body --count 1 --mode ordered
assert_exit "one item is not a bundle: exit 2" 2 "$RC"
tc epic-body --count 3 --mode sideways
assert_exit "a mode outside the two: exit 2" 2 "$RC"
# round trip: an issue whose body is what epic-body prints is a tracker by the script's own rule
issue 20 open "" "$(cat "$BODY")" "$P_TRACKING"'<h2 dir="auto">Children</h2>'
tc check --repo o/r 20
assert_exit "an Epic made with this body, in a repository without the epic label, is a tracker: exit 3" 3 "$RC"

echo "── one list of tracker labels ──"
PAIR=$(python3 - "$LIB" "$PLUGIN/scripts/rest-queue.py" <<'PY'
import importlib.util, sys
sys.path.insert(0, sys.argv[1])
import tracker
spec = importlib.util.spec_from_file_location("rq", sys.argv[2]); rq = importlib.util.module_from_spec(spec); spec.loader.exec_module(rq)
print("same" if set(rq.TRACKER_LABELS) == set(tracker.TRACKER_LABELS) else "differ")
PY
)
assert_eq "rest-queue.py and lib/tracker.py name the same tracker labels" "same" "$PAIR"
assert_output_grep "rest-queue.py decides with the shared rule" "tracker.signal(" "$PLUGIN/scripts/rest-queue.py"

echo "── the skills that start work ask the script ──"
for s in idd-all idd-implement idd-verify idd-diagnose; do
  f="$PLUGIN/skills/$s/SKILL.md"
  assert_output_grep "$s calls tracker-check.py" 'scripts/tracker-check.py" check' "$f"
done
# a direct /idd-diagnose stops before its first read-and-write step (the Clarity gate of Step 0.5 and what follows)
DG="$PLUGIN/skills/idd-diagnose/SKILL.md"
assert_true "idd-diagnose asks tracker-check.py before Step 0.5" \
  '[ "$(grep -n "scripts/tracker-check.py\" check" "$DG" | head -1 | cut -d: -f1)" -lt "$(grep -n "^### Step 0.5:" "$DG" | head -1 | cut -d: -f1)" ]'
assert_output_grep "the bundle handler takes the Epic body from the script" 'scripts/tracker-check.py" epic-body' "$PLUGIN/skills/idd-issue/SKILL.md"
assert_output_grep "idd-issue points at the milestone-first reference" "references/milestone-first-tracking.md" "$PLUGIN/skills/idd-issue/SKILL.md"

echo "── children: what the chain of an epic runs (tests/chain, group epic) ──"
tc children --repo o/r 4
assert_eq "children: the open children, in the order of the body, one per line" "0|5 7" "$RC|$(tr '\n' ' ' < "$TMP/out" | sed 's/ $//')"
tc children --repo o/r 12
assert_eq "children: every child closed: nothing, exit 0" "0|" "$RC|$(cat "$TMP/out")"
tc children --repo o/r 13
assert_eq "children: a child that cannot be read is left out" "0|" "$RC|$(cat "$TMP/out")"
assert_output_grep "children: and named on stderr" "#404" "$TMP/err"
tc children --repo o/r 99
assert_exit "children: the tracker itself cannot be read: exit 1" 1 "$RC"
tc children --repo o/r 4 5
assert_exit "children: one issue at a time: exit 2" 2 "$RC"

echo "── the tracker blocks of idd-diagnose and idd-implement carry their own values ──"
# Each Bash call is a new shell (references/self-contained-blocks.md): run as written, NUMBER and GITHUB_REPO are
# empty. The block has to stop before it asks GitHub; filled in, it has to ask tracker-check.py about that issue.
mkdir -p "$TMP/blkroot/scripts"
ln -s "$TC" "$TMP/blkroot/scripts/tracker-check.py"; ln -s "$LIB" "$TMP/blkroot/scripts/lib"
cp "$PLUGIN/scripts/block-values.py" "$TMP/blkroot/scripts/"
blk() { # shell SKILL.md [sed expression…] → $TMP/blk.sh, run in a new shell: $RC, $OUT
  local sh="$1" f="$2" e args=(); shift 2
  for e in "$@"; do args+=(-e "$e"); done
  awk '/^```bash/{buf=""; f=1; next} f&&/^```/{if (index(buf, "scripts/tracker-check.py\" check")) {printf "%s", buf; exit} f=0; next} f{buf=buf $0 "\n"}' "$f" > "$TMP/blk.sh"
  if [ "$#" -gt 0 ]; then sed "${args[@]}" "$TMP/blk.sh" > "$TMP/blk.run"; else cp "$TMP/blk.sh" "$TMP/blk.run"; fi
  : > "$GH_LOG"
  OUT=$(env -u NUMBER -u GITHUB_REPO CLAUDE_PLUGIN_ROOT="$TMP/blkroot" "$sh" "$TMP/blk.run" 2>&1); RC=$?
}
for sh in bash /bin/bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || { echo "SKIP: $sh is not installed" >&2; continue; }
for s in idd-diagnose idd-implement; do
  f="$PLUGIN/skills/$s/SKILL.md"; s="$s ($sh)"
  blk "$sh" "$f"
  require "$s: the tracker block was found" test -s "$TMP/blk.sh"
  assert_true "$s: as written → stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_grep "$s: … says a value was not filled in" "not filled in" "$OUT"
  assert_eq "$s: … before it asks GitHub" "" "$(cat "$GH_LOG")"
  blk "$sh" "$f" "s|'<N>'|'1'|g" "s|'<OWNER/REPO>'|'o/r'|g"
  assert_exit "$s: filled in, a plain issue → goes on" 0 "$RC"
  assert_grep "$s: … tracker-check asked about that issue in that repo" "repos/o/r/issues/1" "$(cat "$GH_LOG")"
  blk "$sh" "$f" "s|'<N>'|'2'|g" "s|'<OWNER/REPO>'|'o/r'|g"
  assert_true "$s: filled in, a tracker → stops (exit $RC)" "[ $RC -ne 0 ]"
  assert_grep "$s: … and names the issue" "#2" "$OUT"
  case "$s" in idd-diagnose*)   # spectra-scenario: idd-diagnose-clarity-gate / Another step stops the diagnosis / the last line of the other stops
    assert_grep "$s: … the last line is the one /idd-all ends its run on (#422)" "Diagnose stopped: tracker — #2 " "$(printf '%s\n' "$OUT" | tail -n 1)" ;;
  esac
done
done

echo "── idd-list shows a tracker as tracking ──"
# spec-example: north-star-tracker / tracker display string
# idd-list is carried out by a model; this checks the rule it follows: both signals, the progress it adds, and no
# lifecycle step suggested for a tracker.
RULE0=$(grep -m1 'Tracker 短路' "$PLUGIN/skills/idd-list/SKILL.md")
assert_grep "idd-list rule 0 names the tracker labels" 'north-star' "$RULE0"
assert_grep "idd-list rule 0 names the Phase line of the body (#357)" '`tracking`' "$RULE0"
assert_grep "idd-list rule 0 shows the roadmap progress" '<filed>/<total> stages' "$RULE0"
assert_grep "idd-list rule 0 suggests no lifecycle step for a tracker" '(tracker — file next roadmap stage when ready)' "$RULE0"

print_summary
