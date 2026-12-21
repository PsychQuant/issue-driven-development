#!/usr/bin/env bash
# Test: idd-issue --bundle-mode gets the Epic's number and only attaches the
# `epic` label when the repo has it (#356).
#
# WHY THIS EXISTS
#
# The bundle handler's "create the epic" step was
#
#   EPIC_NUM=$(bash gh-egress.sh create … --label "epic" … | basename)
#
# `basename` does not read stdin, so EPIC_NUM was always the empty string and
# every child's `--parent "$EPIC_NUM"` pointed at nothing. And `--label "epic"`
# was passed without the exact-match existence probe that Step 3.5 uses (#142
# Safeguard 2): in a repo without that label the create fails outright.
#
# Nothing ran that block. This suite cuts step 1 out of the skill as written
# and runs it under bash and zsh against a stub `gh` and a stub gh-egress.sh.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

SKILL="$PLUGIN/skills/idd-issue/SKILL.md"
TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# --- step 1 of the bundle handler, as written --------------------------------
awk '
  /^# 1\. 建 epic parent/ { on = 1 }
  /^# 2\. 建 N children/ { on = 0 }
  on { print }
' "$SKILL" > "$TMP/step1.sh"
require "step 1 of the --bundle-mode handler was found" test -s "$TMP/step1.sh"
grep -v '^[[:space:]]*#' "$TMP/step1.sh" > "$TMP/step1.code"   # the comment explains the old form; only code counts
refute_output_grep "the number is not taken with '| basename' (basename ignores stdin)" "| basename" "$TMP/step1.code"
assert_output_grep "the epic label is probed with an exact match first" "grep -qx" "$TMP/step1.sh"
refute_output_grep "the label is not passed unconditionally on the create line" '--label "epic" --scrub-attested' "$TMP/step1.sh"

# This probe was the shape of Step 3.5's label_exists (#142 Safeguard 2). label_exists became an exact REST
# lookup (#411); this probe was not changed with it, and the skill's comment says so.
assert_grep "Step 3.5's label_exists is the REST lookup (#411), through issue-labels.py (#439)" \
  'scripts/issue-labels.py" exists --repo "$GITHUB_REPO"' "$(awk '/^label_exists\(\) \{/{f=1} f{print} f&&/^\}/{exit}' "$SKILL")"
assert_output_grep "issue-labels.py looks the label up over REST" 'repos/{repo}/labels/' "$PLUGIN/scripts/issue-labels.py"
assert_output_grep "the epic probe's comment says it still differs from label_exists" '這裡仍是舊的 --search 寫法' "$SKILL"

# --- stubs -------------------------------------------------------------------
mkdir -p "$TMP/bin" "$TMP/plugin/scripts"
# gh: `gh label list … --search X …` prints the names in $LABELS_FILE that
# contain X (GitHub's search is fuzzy, which is why the skill needs grep -qx).
cat > "$TMP/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
if [ "${1:-}" = label ] && [ "${2:-}" = list ]; then
  q=""; prev=""
  for a in "$@"; do [ "$prev" = "--search" ] && q="$a"; prev="$a"; done
  [ "${GH_FAIL:-0}" = 1 ] && exit 1
  grep -F -- "$q" "$LABELS_FILE" || true
  exit 0
fi
exit 0
EOF
# gh-egress.sh create: records its arguments one per line, keeps a copy of the body file, and prints $CREATE_OUT.
cat > "$TMP/plugin/scripts/gh-egress.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$EGRESS_ARGS"
prev=""; for a in "$@"; do [ "$prev" = "--body-file" ] && cat "$a" > "$EGRESS_ARGS.body"; prev="$a"; done
[ -n "${CREATE_OUT:-}" ] && printf '%s\n' "$CREATE_OUT"
exit "${CREATE_RC:-0}"
EOF
chmod +x "$TMP/bin/gh" "$TMP/plugin/scripts/gh-egress.sh"
# The Epic's body comes from the real scripts/tracker-check.py (#357), which the handler finds under CLAUDE_PLUGIN_ROOT.
ln -s "$PLUGIN/scripts/tracker-check.py" "$TMP/plugin/scripts/tracker-check.py"
ln -s "$PLUGIN/scripts/lib" "$TMP/plugin/scripts/lib"

mkdir -p "$TMP/tmp"   # the handler's mktemp works here, so the suite can see that nothing is left behind
{ # the harness around the cut-out step
  printf '%s\n' 'ITEMS=(one two three); BUNDLE_MODE=ordered; EPIC_TITLE="An epic"; SCRUB_LEVEL=public'
  printf '%s\n' 'GITHUB_REPO=o/r'
  cat "$TMP/step1.sh"
  printf '%s\n' 'printf "EPIC_NUM=[%s]\n" "$EPIC_NUM"'
} > "$TMP/run.sh"

run_step() { # shell labels-file-content create-out [create-rc] [gh-fail]
  local sh="$1" f=""; [ "$1" = zsh ] && f=-f   # zsh -f: without it zsh reads ~/.zshenv, which can put the real gh before the stub
  printf '%s' "$2" > "$TMP/labels"; : > "$TMP/gh.log"; : > "$TMP/egress.args"; rm -f "$TMP/egress.args.body"
  PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$TMP/plugin" LABELS_FILE="$TMP/labels" \
    GH_LOG="$TMP/gh.log" EGRESS_ARGS="$TMP/egress.args" CREATE_OUT="$3" CREATE_RC="${4:-0}" GH_FAIL="${5:-0}" TMPDIR="$TMP/tmp" \
    "$sh" $f "$TMP/run.sh" > "$TMP/out" 2> "$TMP/err"; RC=$?
}
label_passed() { grep -qx -- '--label' "$TMP/egress.args" && grep -qx -- 'epic' "$TMP/egress.args"; }

URL="https://github.com/o/r/issues/412"

scenarios() { # shell
  local sh="$1"

  # 1. The repo has the label: it is attached, and the number comes back.
  run_step "$sh" $'bug\nepic\nfeature\n' "$URL"
  assert_eq "$sh / label exists: exit 0" "0" "$RC"
  assert_output_grep "$sh / label exists: EPIC_NUM is the issue number" "EPIC_NUM=[412]" "$TMP/out"
  require "$sh / label exists: --label epic is passed to create" label_passed
  assert_output_grep "$sh / label exists: the repo is passed" "o/r" "$TMP/egress.args"
  assert_output_grep "$sh / label exists: the scrub attestation is still passed" "--scrub-attested" "$TMP/egress.args"

  # 2. The repo has no such label: created without it, said out loud, number still taken.
  run_step "$sh" $'bug\nfeature\n' "$URL"
  assert_eq "$sh / no epic label: exit 0" "0" "$RC"
  assert_output_grep "$sh / no epic label: EPIC_NUM is the issue number" "EPIC_NUM=[412]" "$TMP/out"
  refute "$sh / no epic label: --label epic is NOT passed" label_passed
  refute_output_grep "$sh / no epic label: no empty argument is passed in its place" "^$" "$TMP/egress.args"
  assert_output_grep "$sh / no epic label: a warning names the label" "'epic'" "$TMP/err"

  # 2b. The Epic is a tracker with or without the label (#357): its body says so on its first line, the body is
  #     sent as real lines (the old --body "…\n\n## Children\n" sent the two characters backslash and n), and
  #     it still ends with the heading the --parent handler appends the children under.
  assert_eq "$sh / no epic label: the body's first line is the Phase line" '**Phase**: tracking' "$(head -1 "$TMP/egress.args.body" 2>/dev/null)"
  assert_eq "$sh / no epic label: the body's last line is the Children heading" '## Children' "$(tail -1 "$TMP/egress.args.body" 2>/dev/null)"
  assert_output_grep "$sh / the body names the bundle" "3-item bundle (ordered)" "$TMP/egress.args.body"
  refute_output_grep "$sh / the body holds no literal backslash-n" '\n' "$TMP/egress.args.body"
  assert_eq "$sh / the body file the handler made is removed afterwards" "0" "$(ls "$TMP/tmp" 2>/dev/null | wc -l | tr -d ' ')"

  # 3. Only a fuzzy match exists (`epic-candidate`): not the label, so not attached.
  run_step "$sh" $'epic-candidate\nnot-epic\n' "$URL"
  refute "$sh / fuzzy match only: --label epic is NOT passed" label_passed
  assert_output_grep "$sh / fuzzy match only: EPIC_NUM is still taken" "EPIC_NUM=[412]" "$TMP/out"

  # 4. The label lookup itself fails: treated as "not there", never a blind add.
  run_step "$sh" $'epic\n' "$URL" 0 1
  refute "$sh / label lookup fails: --label epic is NOT passed" label_passed

  # 5. create prints nothing (refused / failed): stop before any child is created.
  run_step "$sh" $'epic\n' "" 12
  assert_true "$sh / create prints nothing: non-zero exit" test "$RC" -ne 0
  refute_output_grep "$sh / create prints nothing: the step does not go on" "EPIC_NUM=" "$TMP/out"
  assert_output_grep "$sh / create prints nothing: says the number is missing" "abort" "$TMP/err"

  # 6. create prints something that does not end in a number.
  run_step "$sh" $'epic\n' "refused: scrub level"
  assert_true "$sh / create output is not a URL: non-zero exit" test "$RC" -ne 0
  refute_output_grep "$sh / create output is not a URL: the step does not go on" "EPIC_NUM=" "$TMP/out"
}

scenarios bash
if command -v zsh >/dev/null 2>&1; then
  scenarios zsh
else
  echo "SKIP: zsh is not installed — the zsh scenarios did not run" >&2
fi

# --- set -u, empty arrays, and bash 3.2 (#785) --------------------------------
# bash before 4.4 treats "${a[@]}" of an EMPTY array as an unset variable under `set -u`
# ("EPIC_LABEL_ARGS[@]: unbound variable"). macOS ships /bin/bash 3.2. Two arrays in the handler can be empty:
# EPIC_LABEL_ARGS (the repo has no `epic` label) and EXTRA_FLAGS (the first child, and every child when unordered).
# Steps 1 and 2 are cut out as written and run under `set -u`; step 2's child creation is a stub that records
# how many arguments it was given.
awk '
  /^# 2\. 建 N children/ { on = 1 }
  on && /^```[[:space:]]*$/ { exit }
  on { print }
' "$SKILL" > "$TMP/step2.sh"
require "step 2 of the --bundle-mode handler was found" grep -q 'create_child_with_parent' "$TMP/step2.sh"
{
  printf '%s\n' 'set -u'
  printf '%s\n' 'ITEMS=(one two three); EPIC_TITLE="An epic"; SCRUB_LEVEL=public; GITHUB_REPO=o/r'
  printf '%s\n' 'BUNDLE_MODE="$U_MODE"'
  # runs inside $(…): the child's number is counted from the file, not from a variable
  printf '%s\n' 'create_child_with_parent() { printf "%s\n" "$#" >> "$CHILD_ARGC"; printf "%s\n" "$((100 + $(wc -l < "$CHILD_ARGC")))"; }'
  cat "$TMP/step1.sh" "$TMP/step2.sh"
  printf '%s\n' 'printf "DONE EPIC_NUM=[%s] PREV=[%s]\n" "$EPIC_NUM" "$PREV_CHILD"'
} > "$TMP/run-u.sh"

run_u() { # shell labels-file-content bundle-mode
  local sh="$1" f=""; [ "$1" = zsh ] && f=-f
  printf '%s' "$2" > "$TMP/labels"; : > "$TMP/gh.log"; : > "$TMP/egress.args"; : > "$TMP/argc"
  PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$TMP/plugin" LABELS_FILE="$TMP/labels" U_MODE="$3" CHILD_ARGC="$TMP/argc" \
    GH_LOG="$TMP/gh.log" EGRESS_ARGS="$TMP/egress.args" CREATE_OUT="$URL" CREATE_RC=0 GH_FAIL=0 \
    "$sh" $f "$TMP/run-u.sh" > "$TMP/out" 2> "$TMP/err"; RC=$?
}
set_u_scenarios() { # shell name
  local sh="$1" name="$2"
  run_u "$sh" $'bug\n' ordered
  assert_eq "$name / set -u, no epic label, ordered: exit 0" "0" "$RC"
  refute_output_grep "$name / set -u, no epic label: no unbound-variable error" "unbound variable" "$TMP/err"
  assert_output_grep "$name / set -u, no epic label: the handler runs to its end" "DONE EPIC_NUM=[412] PREV=[103]" "$TMP/out"
  refute "$name / set -u, no epic label: --label epic is NOT passed" label_passed
  refute_output_grep "$name / set -u, no epic label: no empty argument in its place" "^$" "$TMP/egress.args"
  assert_eq "$name / ordered: the first child gets 2 arguments, the others 4 (--blocked-by <previous>)" "2 4 4" "$(tr '\n' ' ' < "$TMP/argc" | sed 's/ $//')"
  run_u "$sh" $'bug\n' unordered
  assert_eq "$name / set -u, unordered: exit 0" "0" "$RC"
  assert_eq "$name / unordered: every child gets 2 arguments (no empty one for the empty array)" "2 2 2" "$(tr '\n' ' ' < "$TMP/argc" | sed 's/ $//')"
  run_u "$sh" $'epic\n' ordered
  assert_eq "$name / set -u, epic label exists: exit 0" "0" "$RC"
  require "$name / set -u, epic label exists: --label epic is passed" label_passed
}
set_u_scenarios bash "bash $(bash -c 'printf %s "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"')"
if [ -x /bin/bash ] && [ "$(/bin/bash -c 'printf %s "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"')" = 3.2 ]; then
  set_u_scenarios /bin/bash "/bin/bash 3.2"
else
  echo "SKIP: /bin/bash is not bash 3.2 here — the 3.2 scenarios ran only if the bash on PATH is 3.2" >&2
fi
if command -v zsh >/dev/null 2>&1; then set_u_scenarios zsh zsh; fi

# --- what the old form did, so the suite says what it guards -----------------
OLD=$(echo "$URL" | basename 2>/dev/null || true)
assert_eq "'echo URL | basename' yields nothing (the #356 symptom)" "" "$OLD"

print_summary
