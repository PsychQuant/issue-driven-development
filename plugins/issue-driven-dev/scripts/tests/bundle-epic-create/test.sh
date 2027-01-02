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
# spec-example: idd-issue-labels / the epic label of a bundle
assert_output_grep "the epic label is looked up by issue-labels.py (#806)" 'scripts/issue-labels.py" exists --repo "$GITHUB_REPO" -- epic' "$TMP/step1.code"
refute_output_grep "the GraphQL label search is gone (#806)" "gh label list" "$TMP/step1.code"
refute_output_grep "the label is not passed unconditionally on the create line" '--label "epic" --scrub-attested' "$TMP/step1.sh"

# The same exact REST lookup as Step 3.5's label_exists (#411).
assert_grep "Step 3.5's label_exists is the REST lookup (#411), through issue-labels.py (#439)" \
  'scripts/issue-labels.py" exists --repo "$GITHUB_REPO"' "$(awk '/^label_exists\(\) \{/{f=1} f{print} f&&/^\}/{exit}' "$SKILL")"
assert_output_grep "issue-labels.py looks the label up over REST" 'repos/{repo}/labels/' "$PLUGIN/scripts/issue-labels.py"

# --- stubs -------------------------------------------------------------------
mkdir -p "$TMP/bin" "$TMP/plugin/scripts"
# gh: the one REST lookup of issue-labels.py; any other call, GraphQL ones included, fails as it does in a cloud
# session (#806).
cat > "$TMP/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
for a in "$@"; do
  case "$a" in repos/o/r/labels/*)
    [ "${GH_FAIL:-0}" = 1 ] && { echo "gh: HTTP 502" >&2; exit 1; }
    if grep -qxF -- "${a##*/}" "$LABELS_FILE"; then printf '{"name":"%s"}\n' "${a##*/}"; exit 0; fi
    echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
  esac
done
echo "gh: GraphQL is not available in this session (HTTP 403)" >&2; exit 1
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
mkdir -p "$TMP/plugin/scripts/lib"
# The Epic's body comes from the real scripts/tracker-check.py (#357), which the handler finds under CLAUDE_PLUGIN_ROOT.
cp "$PLUGIN/scripts/issue-labels.py" "$PLUGIN/scripts/tracker-check.py" "$TMP/plugin/scripts/"; cp "$PLUGIN/scripts/lib/"*.py "$TMP/plugin/scripts/lib/"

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
  assert_output_grep "$sh / label lookup fails: says the lookup failed" "沒有查成" "$TMP/err"
  refute_output_grep "$sh / label lookup fails: ...and not that the label is missing" "不存在於" "$TMP/err"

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

# --- the other blocks of the skill with an array (#807) ------------------------
# The same form everywhere: the block of each array is cut out as written and run under `set -u`, empty and, where the
# block is not a template, with two values that hold spaces.
refute "no array is expanded bare in idd-issue (#807)" grep -nE '(^|[^+])"\$\{[A-Za-z_]+\[@\]\}"' <(grep -v '^[[:space:]]*#' "$SKILL")
cut_block() { # pattern -> the fenced block that has a line matching it
  awk -v p="$1" '/^[[:space:]]*```bash/ { f = 1; buf = ""; hit = 0; next }
    f && /^[[:space:]]*```/ { if (hit) { printf "%s", buf; exit } f = 0 }
    f { if (index($0, p)) hit = 1; buf = buf $0 "\n" }' "$SKILL"
}
cut_block 'in ${PASTED_IMAGE_PATHS[@]' > "$TMP/pasted.sh"
# the block carries its list (#414): the line with the placeholder gives way to the list of each scenario
grep -v "^PASTED_IMAGE_PATHS=('<IMAGE_PATH>')" "$TMP/pasted.sh" > "$TMP/pasted.tmp" && mv "$TMP/pasted.tmp" "$TMP/pasted.sh"
cut_block 'in ${ATTACHMENTS[@]' > "$TMP/attach.sh"
cut_block 'in ${TRACKING_REPOS[@]' | awk '/^# 2\. /{on=1} on' > "$TMP/group.sh"
for b in pasted attach group; do require "the $b block was found" test -s "$TMP/$b.sh"; done
printf x > "$TMP/one a.png"; printf y > "$TMP/two b.png"
run_arr() { # shell block prelude -> RC, $TMP/out, $TMP/err
  local sh="$1" f=""; [ "$1" = zsh ] && f=-f
  { echo 'set -u'; printf '%s\n' "$3"; cat "$TMP/$2.sh"; echo 'echo "END ${PASTED_IMAGES_STAGED[*]-}"'; } > "$TMP/arr.sh"
  : > "$TMP/egress.args"
  PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$TMP/plugin" EGRESS_ARGS="$TMP/egress.args" CREATE_OUT="$URL" \
    IDD_T="$TMP" "$sh" $f "$TMP/arr.sh" > "$TMP/out" 2> "$TMP/err"; RC=$?
}
GROUP='TRACKING_BODY_MODE=minimal PRIMARY_REPO=o/p PRIMARY_NUM=9 ONE_LINE_SUMMARY=s TITLE="a title" SCRUB_LEVEL=warn; LABEL_ARGS=(); repo_labels() { :; }'
array_scenarios() { # shell name
  local sh="$1" name="$2"
  run_arr "$sh" pasted 'PASTED_IMAGE_PATHS=()'
  assert_eq "$name / set -u, no pasted image: the staging loop ends" "0|END " "$RC|$(tail -n 1 "$TMP/out")"
  run_arr "$sh" pasted 'PASTED_IMAGE_PATHS=("$IDD_T/one a.png" "$IDD_T/two b.png")'
  assert_eq "$name / two paths with a space: two are staged" 2 "$(grep -c '^→ Staged ' "$TMP/out")"
  sed -n 's/^END //p' "$TMP/out" | tr ' ' '\n' | while read -r f; do case "$f" in /tmp/idd-issue-attachments/issue_pending_*) rm -f "$f" ;; esac; done
  run_arr "$sh" attach 'ATTACHMENTS=(); N=0; FAIL_REASON=r; chat_id=c'
  assert_eq "$name / set -u, no attachment: the fallback text is printed to its end" "0|END " "$RC|$(tail -n 1 "$TMP/out")"
  run_arr "$sh" group "$GROUP; TRACKING_REPOS=()"
  assert_eq "$name / set -u, no tracking repository: the block ends" "0|END " "$RC|$(tail -n 1 "$TMP/out")"
  refute_output_grep "$name / ...without an unbound variable" "unbound variable" "$TMP/err"
  run_arr "$sh" group "$GROUP; TRACKING_REPOS=(o/a o/b)"
  assert_eq "$name / two tracking repositories: both are in the comment" "- o/a#412,- o/b#412" "$(grep '^- ' "$TMP/egress.args" | paste -s -d, -)"
}
array_scenarios bash "bash $(bash -c 'printf %s "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"')"
[ ! -x /bin/bash ] || array_scenarios /bin/bash /bin/bash
if command -v zsh >/dev/null 2>&1; then array_scenarios zsh zsh; fi

# --- what the old form did, so the suite says what it guards -----------------
OLD=$(echo "$URL" | basename 2>/dev/null || true)
assert_eq "'echo URL | basename' yields nothing (the #356 symptom)" "" "$OLD"

print_summary
