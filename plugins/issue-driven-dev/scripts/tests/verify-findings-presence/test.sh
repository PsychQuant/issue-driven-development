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

# --- Step 2.5a's check, the first bash block below its heading -------------
awk '/^#### 2\.5a/ { at = 1 } at && /^```$/ { exit } on { print } at && /^```bash$/ { on = 1 }' "$SKILL" > "$TMP/no-report.sh"
require "Step 2.5a's check was found" test -s "$TMP/no-report.sh"
refute_output_grep "… and it has no glob" '*' "$TMP/no-report.sh"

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

run_in() { # shell dir [snippet] -> stdout in $TMP/out, stderr in $TMP/err, sets RC
  VERIFY_DIR="$2" CLAUDE_PLUGIN_ROOT="$PLUGIN" "$1" "$TMP/${3:-snippet}.sh" > "$TMP/out" 2> "$TMP/err"; RC=$?
}

# Both checks name the files of the seats this round has, one line each: the five of a full round, or the ones
# `verify-round.py shape` chose for a small-fix round (#578). Only the first one looks for codex.md.
both_name() { # shell, label, dir, the findings files
  local sh="$1" label="$1 / $2" d="$3" want="$4"
  run_in "$sh" "$d" no-report
  assert_eq "$label: Step 2.5a names each seat without a report" "$want" "$(sed 's|^NO REPORT  .*/||; s|\.md$||' "$TMP/out" | tr '\n' ' ' | sed 's/ $//')"
  assert_eq "$label: … and says nothing on stderr" "" "$(cat "$TMP/err")"
  run_in "$sh" "$d"
  assert_eq "$label: the snippet names the same, and codex.md" "$want codex" "$(sed -n 's|^MISSING  \(.*\)\.md$|\1|p' "$TMP/out" | tr '\n' ' ' | sed 's/ $//')"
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

  both_name "$sh" "a full round" "$d" "$LENSES"
  mkdir -p "$TMP/$sh-small"; echo '{"seats": ["fix-check", "requirements", "devils-advocate"]}' > "$TMP/$sh-small/scope.json"
  both_name "$sh" "a round after a small fix" "$TMP/$sh-small" "findings_fix-check findings_requirements findings_devils-advocate"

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

  # The seats cannot be told (#578): neither check goes on with an empty list, which would name codex.md alone and end with 0.
  mkdir -p "$TMP/$sh-damaged"; echo '{' > "$TMP/$sh-damaged/scope.json"
  for n in snippet no-report; do
    run_in "$sh" "$TMP/$sh-damaged" "$n"; assert_exit "$sh / $n, scope.json does not read: it stops" 1 "$RC"; assert_eq "$sh / … and names no file" "" "$(cat "$TMP/out")"
    assert_output_grep "$sh / … and the reason is there" "scope.json does not read" "$TMP/err"
    run_in "$sh" "$TMP/$sh-gone" "$n"; assert_exit "$sh / $n, the directory is gone: it stops" 1 "$RC"; assert_output_grep "$sh / … and says so" "GONE     $TMP/$sh-gone" "$TMP/out"; refute_output_grep "$sh / … without a list" "MISSING" "$TMP/out"
  done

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
