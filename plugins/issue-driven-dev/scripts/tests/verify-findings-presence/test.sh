#!/usr/bin/env bash
# Test: idd-verify's "are the findings files there yet" check reports every
# file on its own, under zsh, when some of them do not exist (#328).
#
# WHY THIS EXISTS
#
# The skill told the model to `ls $VERIFY_DIR/findings_*.md` to confirm the
# reviewers' files before completing wait_for_claude_agents / wait_for_codex.
# Claude Code's Bash is zsh. In zsh a glob with no match aborts the WHOLE
# command line ("no matches found"), so
#
#   ls "$VERIFY_DIR"/findings_*.md "$VERIFY_DIR"/codex.md 2>/dev/null
#
# printed nothing while codex.md sat there complete — the lens files were not
# written yet, the glob had no match, and the redirect hid the one line that
# said so. It read as "codex wrote no output".
#
# The skill now carries a per-file `[ -s ]` loop between `# >>> findings-presence`
# markers. This suite cuts that loop out as written and runs it under zsh and
# bash in the three states a run passes through, and pins that the skill no
# longer teaches the glob form as the check.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

SKILL="$PLUGIN/skills/idd-verify/SKILL.md"
TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# --- the snippet, as written in the skill ----------------------------------
awk '
  /# <<< findings-presence/ { on = 0 }
  on { sub(/^  /, ""); print }
  /# >>> findings-presence/ { on = 1 }
' "$SKILL" > "$TMP/snippet.sh"
require "the findings-presence snippet was found in idd-verify" test -s "$TMP/snippet.sh"
assert_output_grep "the snippet tests each path with [ -s ]" '[ -s "$VERIFY_DIR/$name.md" ]' "$TMP/snippet.sh"
refute_output_grep "the snippet has no glob" '*' "$TMP/snippet.sh"

# --- it names the same files Step 2.5a expects, plus codex.md ---------------
EXPECTED=$(awk '
  /^EXPECTED_FILES=\(/ { on = 1; next }
  on && /^\)/ { exit }
  on { gsub(/[" ]/, ""); sub(/^\$VERIFY_DIR\//, ""); print }
' "$SKILL")
require "Step 2.5a's EXPECTED_FILES list was found" test -n "$EXPECTED"
while IFS= read -r f; do
  [ -n "$f" ] || continue
  assert_output_grep "the snippet checks $f (Step 2.5a expects it)" " ${f%.md}" "$TMP/snippet.sh"
done <<EOF
$EXPECTED
EOF
assert_output_grep "the snippet checks codex.md" " codex;" "$TMP/snippet.sh"

# --- the skill no longer teaches the glob as the check ----------------------
# The glob may appear once, in the sentence that says not to write it.
GLOB_LINES=$(grep -nE 'ls "?\$VERIFY_DIR"?/findings_\*\.md' "$SKILL" || true)
GLOB_COUNT=$(printf '%s' "$GLOB_LINES" | grep -c . || true)
assert_eq "the 'ls …findings_*.md' form appears only in the warning against it" "1" "$GLOB_COUNT"
assert_grep "…and that one line is the warning (#328)" "不要" "$GLOB_LINES"
TASK_LINE=$(grep 'TaskCreate(name="wait_for_claude_agents"' "$SKILL" || true)
require "the wait_for_claude_agents task line was found" test -n "$TASK_LINE"
refute_grep "wait_for_claude_agents does not tell the model to ls the glob" 'ls $VERIFY_DIR/findings_*.md' "$TASK_LINE"

# --- run it ------------------------------------------------------------------
LENSES="findings_requirements findings_logic findings_security findings_regression findings_devils-advocate"

run_in() { # shell dir -> stdout in $TMP/out, stderr in $TMP/err, sets RC
  VERIFY_DIR="$2" "$1" "$TMP/snippet.sh" > "$TMP/out" 2> "$TMP/err"; RC=$?
}

scenarios() { # shell
  local sh="$1" d n

  # 1. The state of #328: codex is done, no lens file exists yet.
  d="$TMP/$sh-codex-only"; mkdir -p "$d"; echo "codex findings" > "$d/codex.md"
  run_in "$sh" "$d"
  assert_eq "$sh / codex only: exit 0" "0" "$RC"
  assert_output_grep "$sh / codex only: codex.md is reported present" "present  codex.md" "$TMP/out"
  for n in $LENSES; do
    assert_output_grep "$sh / codex only: $n.md is reported missing" "MISSING  $n.md" "$TMP/out"
  done
  assert_eq "$sh / codex only: one line per file" "6" "$(grep -c . "$TMP/out")"
  assert_eq "$sh / codex only: nothing on stderr (no 'no matches found')" "" "$(cat "$TMP/err")"

  # 2. Nothing written yet.
  d="$TMP/$sh-empty"; mkdir -p "$d"
  run_in "$sh" "$d"
  assert_eq "$sh / nothing yet: exit 0" "0" "$RC"
  assert_eq "$sh / nothing yet: all six reported missing" "6" "$(grep -c '^MISSING  ' "$TMP/out")"

  # 3. Four lenses done, DA not spawned yet, one lens file created but empty.
  d="$TMP/$sh-partial"; mkdir -p "$d"
  for n in findings_requirements findings_logic findings_security; do echo x > "$d/$n.md"; done
  : > "$d/findings_regression.md"
  echo x > "$d/codex.md"
  run_in "$sh" "$d"
  assert_output_grep "$sh / partial: a written lens file is present" "present  findings_logic.md" "$TMP/out"
  assert_output_grep "$sh / partial: an EMPTY file counts as missing" "MISSING  findings_regression.md" "$TMP/out"
  assert_output_grep "$sh / partial: the unspawned DA file is missing" "MISSING  findings_devils-advocate.md" "$TMP/out"
  assert_eq "$sh / partial: four present" "4" "$(grep -c '^present  ' "$TMP/out")"

  # 4. A directory with a space in its name.
  d="$TMP/$sh with space"; mkdir -p "$d"; echo x > "$d/codex.md"
  run_in "$sh" "$d"
  assert_output_grep "$sh / path with a space: codex.md is present" "present  codex.md" "$TMP/out"
}

scenarios bash
if command -v zsh >/dev/null 2>&1; then
  scenarios zsh

  # The failure this replaces, shown on the same directory so the suite says
  # what it guards: under zsh the glob form prints nothing though codex.md is there.
  d="$TMP/zsh-old-form"; mkdir -p "$d"; echo "codex findings" > "$d/codex.md"
  # shellcheck disable=SC2016
  OLD_OUT=$(VERIFY_DIR="$d" zsh -c 'ls "$VERIFY_DIR"/findings_*.md "$VERIFY_DIR"/codex.md 2>/dev/null' 2>/dev/null || true)
  assert_eq "zsh / the old glob form hides codex.md (the #328 symptom)" "" "$OLD_OUT"
else
  echo "SKIP: zsh is not installed — the zsh scenarios did not run" >&2
fi

print_summary
