## MODIFIED Requirements

### Requirement: Which checked items claim test work

`idd-close` Step 1.6 SHALL take the checked items that `scripts/test-claims.py --items <file>` prints as the items of Pattern 1, and no others. An item claims test work in two cases.

**Words.** The text in backticks SHALL NOT be read: a command or a path there names tests and does not say that they were written. In what is left an item claims test work when it has one of these words, a closed list: `test`, `tests`, `regression`, `e2e`, `coverage` (in any case, not as part of a longer word of Latin letters), `測試`. Such an item SHALL NOT count as a claim only when every clause of it has one of these forms, a closed list that is not extended by resemblance:

1. the existing tests, run, passing or unchanged, and nothing else;
2. no test was changed;
3. after a clause of the first two forms, only that they pass or did not have to change, how many passed, or hashes of commits, in backticks or not.

Every form SHALL be matched against the whole clause and SHALL be built from closed lists of words, those for the kind of the tests included: a clause with a word the helper does not know makes the item a claim.

**A test path in backticks.** An item claims test work also when the whole text of one pair of backticks, without white space, is the path of a test file or of a test directory, or a glob in one, and either a word for changing that is not negated (a closed list in the helper: `新增`, `補`, `加`, `add` and the like) stands in the same clause, or in the clause next to it when the path is a clause of its own; or the item says that it failed before the change. An item that names a test path and says neither is not a claim.

One clause of any other kind makes the item a claim, also when that clause has no test word. The helper SHALL exit 2 when the items cannot be read; Step 1.6 SHALL then add a warning and SHALL NOT take it for "no item claims test work".

`idd-implement` and the light propose of `references/spec-wrapper.md` SHALL say that a run of the existing tests without a change of them is written in the `**Tests**:` line of the Implementation Complete, not as a task or a checked item.

#### Scenario: A text-only issue that ran the existing tests

- **GIVEN** an issue whose commits changed no test file
- **AND** two checked items, `既有的終止測試照這個讀法通過，不必改` and one whose only test word is in the command `` `python3 -m pytest scripts/tests/test_x.py` ``
- **WHEN** Step 1.6 runs
- **THEN** neither item is warned about as a claim of test work

##### Example: items that claim test work

| Checked item | Claims test work |
| --- | --- |
| `新增 regression test` | yes |
| `加了回歸測試` | yes |
| `既有測試不必改，新增一個 regression test` | yes |
| `既有測試補了三個案例，主程式不必改` | yes |
| `Extended the existing tests, production code unchanged` | yes |
| `單元測試與整合測試都通過` | yes |
| `既有測試通過，多了三個案例` | yes |
| `既有測試換成 table-driven，不必改` | yes: `換成` is in no list |
| `既有流程導入 e2e 測試，不必改` | yes |
| `改寫 README，既有測試通過` | yes: the run belongs in the `**Tests**:` line |
| `既有測試不必改` | no |
| `Existing tests pass unchanged` | no |
| `沒有改測試`, `Tests unchanged`, `No test files touched`, `Did not change any tests` | no |
| `既有的終止測試照這個讀法通過，不必改`, followed by `→ commit` and a hash in backticks | no |
| `既有測試不需要更新`, `既有測試套件通過`, `確認既有測試通過` | no |
| `既有測試全部通過（52 passed）`, `Existing tests pass, no changes needed` | no |
| `既有測試通過（51 passed，1 failed）` | yes |
| `` 新增 `tests/` 底下三個案例 `` | yes |
| `` 1.1 `tests/x/test.sh`；驗證：修改前失敗 `` | yes |
| `` 改 `src/a.py`；驗證：`tests/a_test.py` 通過 `` | no |
| a test word only in backticks, in a command or in a path that was only run | no |
| the items file is missing or is not UTF-8 | exit 2: a warning |

## ADDED Requirements

### Requirement: The files a checked item names are checked by what the item says about tests

For every path a checked item names in backticks that is in no commit of the issue, Step 1.6 SHALL warn, one warning for each path, except for:

1. a path the issue added and then deleted: its own warning is given (requirement "Step 1.6 warns about a file the issue added and then deleted");
2. a pure doc (`README.md`, or a `*.md` under `docs/`);
3. in an item that claims test work: a test file. The item is checked against the test files the issue changed. The other files it names SHALL be checked, so a claim of test work SHALL NOT hide an implementation file that nobody touched;
4. in an item that does not claim test work: a test file that is tracked in the repository. It was only run.

An item of the fourth kind, or one that names nothing but pure docs, SHALL count as unchecked, not as passed. A path that names no tracked file SHALL be warned about as before. A named path SHALL stand for a file when it is the file's path or the end of it from a directory on. The tracked test files that the issue did not touch SHALL be computed in a block of the skill that is executed as written (`TEST_FILES_UNCHANGED`); when they cannot be computed the list SHALL be empty, so that nothing is exempt.

#### Scenario: A named test file that was only run

- **GIVEN** an issue whose commits touched no test file
- **AND** a checked item that says `scripts/tests/close-stage/test.sh` was run and passed, where that file is in the repository
- **WHEN** Step 1.6 runs
- **THEN** the item gives no warning and is counted as unchecked

##### Example: the paths an item names

| Item | Named path | Outcome |
| --- | --- | --- |
| no claim | a tracked test file, in no commit of the issue | unchecked |
| no claim | a test file that is not in the repository | warning |
| no claim | an implementation file in no commit of the issue | warning |
| a claim, and a test file was changed | an implementation file in no commit of the issue | warning |
| a claim, and a test file was changed | another test file, in no commit of the issue | passed |
| any | a file the issue added and then deleted | the warning about the deleted file |
