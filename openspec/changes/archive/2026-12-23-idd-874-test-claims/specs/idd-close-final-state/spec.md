## ADDED Requirements

### Requirement: Which checked items claim test work

`idd-close` Step 1.6 SHALL take the checked items that `scripts/test-claims.py --items <file>` prints as the items of Pattern 1, and no others. The text in backticks SHALL NOT be read: a command or a path there names tests and does not say that they were written. In what is left an item claims test work when it has one of these words, a closed list: `test`, `tests`, `regression`, `e2e`, `coverage` (in any case, not as part of a longer word of Latin letters), `測試`.

An item with one of the words SHALL NOT count as a claim only when every clause of it has one of these forms, a closed list that is not extended by resemblance:

1. the existing tests, run, passing or unchanged, and nothing else;
2. the existing tests and text without a word for changing, when the next clause says only that nothing had to be changed;
3. no test was changed;
4. after a clause of the first three forms, only that they pass or did not have to change, or the hash of a commit.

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
| `改寫 README，既有測試通過` | yes: the run belongs in the `**Tests**:` line |
| `既有測試不必改` | no |
| `Existing tests pass unchanged` | no |
| `沒有改測試` | no |
| a test word only in backticks, in a command or in a path | no |
| the items file is missing or is not UTF-8 | exit 2: a warning |
