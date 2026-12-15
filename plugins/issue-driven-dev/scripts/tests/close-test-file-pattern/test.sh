#!/usr/bin/env bash
# test.sh — idd-close Step 1.6 Pattern 1 recognises test files whatever their
# case (PsychQuant/issue-driven-development#577)
#
# The file side of Pattern 1 used lowercase-only patterns, so a Swift package
# (`Tests/<Target>Tests/<Name>Tests.swift`) or a Java tree (`FooTest.java`)
# produced "claims test work but no test file changed" for a bullet that was
# true. The block between `# >>> test-file-pattern` and `# <<< test-file-pattern`
# in skills/idd-close/SKILL.md is what the close step runs, so it is tested as
# written: extracted, then run in bash and zsh against path lists and against a
# real `git log -- "${TEST_PATHSPECS[@]}"`.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL="$HERE/../../../skills/idd-close/SKILL.md"

. "$HERE/../../lib/assert-helpers.sh"

BLOCK="$(awk '
  /^# <<< test-file-pattern[[:space:]]*$/ { exit }
  inblk { print }
  /^# >>> test-file-pattern[[:space:]]*$/ { inblk = 1 }
' "$SKILL")"
assert_true "block found between the test-file-pattern markers" '[ -n "$BLOCK" ]'
assert_true "block sets TEST_FILE_RE, TEST_PATHSPECS and TEST_FILES_CHANGED" \
  'printf "%s\n" "$BLOCK" | grep -q "^TEST_FILE_RE=" && printf "%s\n" "$BLOCK" | grep -q "^TEST_PATHSPECS=" && printf "%s\n" "$BLOCK" | grep -q "^TEST_FILES_CHANGED="'

# Step 1.6 has no other copy of the file-side pattern left behind.
S16="$(sed -n '/^### Step 1.6: /,/^### Step 2/p' "$SKILL")"
assert_true "Step 1.6 pseudocode reads TEST_FILES_CHANGED" \
  'printf "%s\n" "$S16" | grep -q "if TEST_FILES_CHANGED is empty"'
assert_true "Step 1.6 table row uses TEST_PATHSPECS" \
  'printf "%s\n" "$S16" | grep -qF "\"\${TEST_PATHSPECS[@]}\""'
assert_true "the old lowercase-only pathspec list is gone" \
  '! printf "%s\n" "$S16" | grep -qF "**/__tests__/**"'

W="$(mktemp -d)" || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT
printf '%s\n' "$BLOCK" > "$W/block.sh"

# Paths that are test files, and paths that are not.
TEST_PATHS='Tests/CheckTests/DiagnosticTests.swift
Sources/AppTests/FooTests.swift
src/test/java/com/acme/FooTest.java
app/Test/Java/com/acme/Bar.java
pkg/store/store_test.go
web/src/__tests__/app.js
web/src/App.test.tsx
web/src/App.spec.ts
spec/models/user_spec.rb
py/tests/test_parser.py
test/helper.rb
test_utils.py
plugins/x/scripts/tests/y/test.sh
UITESTS/LoginUITests.m'
OTHER_PATHS='Sources/App/Parser.swift
README.md
openspec/specs/idd-close/spec.md
docs/guide.md
src/main/java/com/acme/Foo.java
Package.swift
src/inspector.ts'

# run_block SHELL "<newline-separated paths>" → prints TEST_FILES_CHANGED
run_block() {
  CHANGED_FILES="$2" "$1" -c '. "$0"; printf "%s" "$TEST_FILES_CHANGED"' "$W/block.sh"
}

# A repo with one commit per path, each subject referencing #7.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
R="$W/repo"
mkdir -p "$R"
git -C "$R" init -q -b main || exit 1
git -C "$R" config user.email t@t.t
git -C "$R" config user.name t
git -C "$R" config core.ignorecase false
commit_path() {
  mkdir -p "$R/$(dirname "$1")"
  printf 'x\n' > "$R/$1"
  git -C "$R" add -- "$1" && git -C "$R" commit -q -m "add $1 (#7)"
}
while IFS= read -r p; do commit_path "$p"; done <<EOF2
$TEST_PATHS
$OTHER_PATHS
EOF2

# log_hits SHELL PATH → number of #7 commits touching PATH that the pathspecs select
log_hits() {
  "$1" -c '. "$0"; cd "$1" && git log --format=%s --grep="#7" -- "${TEST_PATHSPECS[@]}"' "$W/block.sh" "$R" 2>/dev/null \
    | grep -cxF "add $2 (#7)"
}

require "zsh is installed (the close step runs in the user's shell, usually zsh)" command -v zsh

for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || continue

  while IFS= read -r p; do
    out="$(run_block "$sh" "$p")"
    assert_eq "$sh: regex counts $p as a test file" "$p" "$out"
    assert_eq "$sh: git log pathspecs select $p" "1" "$(log_hits "$sh" "$p")"
  done <<EOF2
$TEST_PATHS
EOF2

  while IFS= read -r p; do
    out="$(run_block "$sh" "$p")"
    assert_eq "$sh: regex does not count $p" "" "$out"
    assert_eq "$sh: git log pathspecs do not select $p" "0" "$(log_hits "$sh" "$p")"
  done <<EOF2
$OTHER_PATHS
EOF2

  # #577's case: a Swift-only change set whose bullet claims a regression test.
  out="$(run_block "$sh" "Sources/Check/Diagnostic.swift
Tests/CheckTests/DiagnosticTests.swift")"
  assert_eq "$sh: #577 Swift change set yields its test file" "Tests/CheckTests/DiagnosticTests.swift" "$out"

  # No test file at all → empty, and the block itself does not fail the step.
  CHANGED_FILES="Sources/Check/Diagnostic.swift" "$sh" -c 'set -e; . "$0"; [ -z "$TEST_FILES_CHANGED" ]' "$W/block.sh"
  assert_exit "$sh: no test file → empty list, exit 0 under set -e" 0 $?
  CHANGED_FILES="" "$sh" -c 'set -e; . "$0"; [ -z "$TEST_FILES_CHANGED" ]' "$W/block.sh"
  assert_exit "$sh: empty CHANGED_FILES → empty list, exit 0" 0 $?
done

print_summary "close-test-file-pattern"
