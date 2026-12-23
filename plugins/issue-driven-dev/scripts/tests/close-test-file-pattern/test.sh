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
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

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

W="$(git_fixture_mktemp)" || exit 1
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
R="$W/repo"
mkdir -p "$R"
git_fixture_init "$R" -b main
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

# ── which items claim test work (#874) ───────────────────────────────────────
# spectra-scenario: idd-close-final-state / A text-only issue that ran the existing tests / items that claim test work
CLAIMS='新增 regression test
加了回歸測試
加regression test 蓋住這個情況
Add a unit test for the parser
1.1 the test of the Example
- [x] 1.2 寫會失敗的測試 → commit abc1234
新增 `tests/x/test.sh` 的測試案例
既有測試不必改，新增一個 regression test
Existing tests pass unchanged; added an e2e test
擴充既有測試
既有測試補了三個案例，主程式不必改
既有測試補了三個案例，不必改
既有功能新增的測試通過
既有功能有了測試
Extended the existing tests, production code unchanged
Existing code gets new tests
Regression test covers the case, code unchanged
coverage 到 90%
單元測試與整合測試都通過
既有測試通過，另外加了三個
Existing tests pass, and added three more
既有測試刪掉兩個，沒有改
既有測試通過，多了三個案例
既有測試通過，寫了新的
既有測試通過，三個新案例
Existing tests still pass, new cases for the parser
改寫 README，既有測試通過
既有測試通過，README 補了一段
沒有關的 backtick `tests 新增測試
既有流程導入 e2e 測試，不必改
既有測試換成 table-driven，不必改
既有測試調整了，沒有改
既有的 mock 測試重構，不變
既有的測試檔多了三個案例，不必改
既有的測試現在多測了空輸入，不必改
既有測試裡放進三個案例，沒有改
既有測試延伸到三種輸入，不用改
既有測試調整斷言順序，不必改
既有的流程導入測試通過，不必改
既有測試多了三個案例通過，不必改
既有測試通過（52 passed），加了三個
既有測試通過（51 passed，1 failed）
Did not change any tests but the parser one
新增 `tests/` 底下三個案例
補 `tests/parser/` 的空輸入案例
在 `tests/**` 加三個案例
新增三個案例（`tests/parser/`）
Add three cases under `scripts/tests`
Added `tests/x/test.sh`
改 `tests/x/test.sh` 的斷言
1.1 `scripts/tests/x/test.sh`：補三個案例
1.1 `tests/close-stage` 的 `db-lease`；驗證：修改前失敗
1.1 `tests/idd-ci-gate` 各列；驗證：修改前「removed」的兩列失敗
1.1 `scripts/tests/edit-run/test.sh` A17；驗證：改之前 5 項失敗
1.1 the case in `tests/x/test.sh`; it failed before the change
1.1 `tests/block-values`：每一種值；驗證：helper 不存在時失敗
1.1 `tests/x/test.sh` 對 idd-all 的區塊；驗證：在目前的 SKILL 上失敗
1.1 新檔 `scripts/tests/rest-queue/endings.py`，每一列一個 repo
1.1 新 suite `tests/config-source`：各列'
NO_CLAIM='既有的終止測試照這個讀法通過，不必改
既有測試不必改
- [x] 2.3 既有測試全部通過，沒有改
跑過既有測試，全部通過
既有 tests 都通過（不用改）
執行 `python3 -m pytest scripts/tests/test_x.py`，通過
驗證：`bash scripts/tests/x/test.sh` 與 ``pytest `tests` `` 皆 0 失敗
Existing tests pass unchanged
Ran the existing test suite, unchanged
All existing regression tests still pass
沒有改測試
測試不必改
既有的測試檔不變
- [x] 既有測試通過，不必改 → commit abc1234
No test files changed
更新 README 的安裝段落
The latest contest attestation
既有的終止測試照這個讀法通過，不必改 → commit `abc1234`
既有測試通過 → `abc1234`
既有測試通過 → abc1234
既有測試通過 → commit abc1234, def5678
既有測試通過 → commit `abc1234`、`def5678`
Tests unchanged
Test files unchanged
No test files touched
Did not change any tests
既有測試不需要更新
既有測試不用調整
Existing tests pass, no changes needed
All existing tests pass (no changes)
既有測試全部通過（52 passed）
既有測試套件通過
確認既有測試通過
Existing tests pass (52 passed, 0 failed)
跑 `scripts/tests/close-stage/test.sh`，全部通過
跑過 `tests/a_test.py`，沒有改
改 `src/a.py`；驗證：`tests/a_test.py` 通過
不必加 `tests/x/test.sh`
2.1 `scripts/x.py`；驗證：修改前失敗
2.2 新檔 `scripts/lib/x.py`；驗證：`scripts/tests/x/test.sh` 通過
新增 `scripts/test-claims.py`
加 `data/latest.json`'
HELP="$HERE/../../test-claims.py"
printf '%s\n' "$CLAIMS" "$NO_CLAIM" "" > "$W/items"
OUT_ITEMS="$(python3 -I "$HELP" --items "$W/items")"; assert_exit "test-claims: exit 0" 0 $?
while IFS= read -r l; do
  assert_true "a claim: $l" 'printf "%s\n" "$OUT_ITEMS" | grep -qxF -- "$l"'
done <<EOF2
$CLAIMS
EOF2
while IFS= read -r l; do
  assert_true "not a claim: $l" '! printf "%s\n" "$OUT_ITEMS" | grep -qxF -- "$l"'
done <<EOF2
$NO_CLAIM
EOF2
python3 -I "$HELP" --items "$W/no-such-file" > "$W/o" 2>/dev/null; assert_exit "the items are not there → exit 2" 2 $?
printf '\377\n' > "$W/bad"; python3 -I "$HELP" --items "$W/bad" > "$W/o" 2>/dev/null; assert_exit "not UTF-8 → exit 2" 2 $?
python3 -I "$HELP" > "$W/o" 2>/dev/null; assert_exit "no --items → exit 2" 2 $?

# the block of the skill, as written: filled in it gives the claims; not filled in it is an error, not "no claim"
CBLOCK="$(printf '%s\n' "$S16" | awk '/^# <<< test-claims[[:space:]]*$/ { exit } inblk { print } /^# >>> test-claims[[:space:]]*$/ { inblk = 1 }')"
assert_true "block found between the test-claims markers" '[ -n "$CBLOCK" ]'
printf '%s\n' "$CBLOCK" > "$W/claims-raw.sh"
printf '%s\n' "$CBLOCK" | sed "s|'<FILE>'|'$W/items'|" > "$W/claims.sh"
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || continue
  got="$(CLAUDE_PLUGIN_ROOT="$HERE/../../.." "$sh" -c '. "$0"; printf "%s|%s" "$TEST_CLAIMS_RC" "$TEST_CLAIMS"' "$W/claims.sh")"
  assert_eq "$sh: the block holds the claiming items" "0|$OUT_ITEMS" "$got"
  got="$(cd "$W" && CLAUDE_PLUGIN_ROOT="$HERE/../../.." "$sh" -c '. "$0"; printf "%s|%s" "$TEST_CLAIMS_RC" "$TEST_CLAIMS"' "$W/claims-raw.sh" 2>/dev/null)"
  assert_eq "$sh: the block as printed, not filled in → not read as no claim" "2|" "$got"
done
# a test file that was only run (#874): it exists, no commit of the issue has it, the item is no claim → not a warning
# spectra-scenario: idd-close-final-state / A named test file that was only run / the paths an item names
printf '%s\n' "$CBLOCK" | sed "s|'<FILE>'|'$W/items'|" > "$W/unch.sh"
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || continue
  got="$(cd "$R/plugins" && CLAUDE_PLUGIN_ROOT="$HERE/../../.." TEST_FILE_RE="$(CHANGED_FILES=""; . "$W/block.sh"; printf '%s' "$TEST_FILE_RE")" \
    CHANGED_FILES="test/helper.rb" "$sh" -c '. "$0"; printf "%s" "$TEST_FILES_UNCHANGED"' "$W/unch.sh")"
  assert_eq "$sh: every test file of the repository but the changed one, by its full path" \
    "$(printf '%s\n' "$TEST_PATHS" | grep -vxF test/helper.rb | LC_ALL=C sort)" "$(printf '%s\n' "$got" | LC_ALL=C sort)"
  got="$(cd "$R" && CLAUDE_PLUGIN_ROOT="$HERE/../../.." CHANGED_FILES="" "$sh" -c 'unset TEST_FILE_RE; . "$0"; printf "%s" "$TEST_FILES_UNCHANGED"' "$W/unch.sh")"
  assert_eq "$sh: without the pattern no file is exempt" "" "$got"
done
P3="$(printf '%s\n' "$S16" | sed -n '/^def missing_paths/,/^for bullet in/p')"
assert_true "a named test file that was only run is left out, for an item that is no claim" 'printf "%s\n" "$P3" | grep -q "TEST_FILES_UNCHANGED"'
assert_true "a claim of test work does not look at the test files it names" 'printf "%s\n" "$P3" | grep -q "claim and is_test_file"'
P1="$(printf '%s\n' "$S16" | awk '/if matches Pattern 1/ { on = 1 } /elif matches Pattern 2/ { exit } on { print }')"
assert_true "a claim of test work: the other files it names are still checked" 'printf "%s\n" "$P1" | grep -q "missing_paths"'
assert_true "a check that could not run is a warning" 'printf "%s\n" "$S16" | grep -q "if TEST_CLAIMS_RC != 0"'
assert_true "a command in backticks is not taken for a named path" 'printf "%s\n" "$S16" | grep "^| 3 |" | grep -q "指令"'

# where a run of the existing tests is written down, so that it is no ticked item
for f in skills/idd-implement/SKILL.md references/spec-wrapper.md; do
  assert_true "$f: a run of the existing tests goes into the Tests line" \
    'grep "既有測試" "$HERE/../../../$f" | grep "不寫成" | grep -qF "**Tests**:"'
done

print_summary "close-test-file-pattern"
