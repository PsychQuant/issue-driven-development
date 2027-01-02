# idd-close-final-state Specification

## Purpose

Defines how `idd-close` Step 1.6 treats a file that the issue's own commits added and later deleted: which files the helper `scripts/close-final-state.py` lists, which warnings Step 1.6 raises from that list, and what happens when the list cannot be determined.

## Requirements

### Requirement: Step 1.6 warns about a file the issue added and then deleted

`scripts/close-final-state.py --grep <pattern> [--cwd <dir>]` SHALL read the commits that `git log --grep=<pattern>` selects, in one query without a pathspec, with rename detection off and with signature output off, and SHALL print one line for each file whose oldest change in those commits, merge commits left aside, is an add and whose newest change is a delete. A merge commit that the pattern selects SHALL be read by its diff against its first parent; an add in it SHALL NOT make a file one the issue added, because such a merge also brings in the files of other issues. A line has three tab-separated fields: the abbreviated hash of the deleting commit, the path, and the path that commit renamed the file to (empty when it did not rename it). Paths SHALL be spelled as `git -c core.quotepath=off log --name-only` spells them in the same repository, the way Step 1.6 collects `CHANGED_FILES`: a non-ASCII name is the text a person writes. The names git still quotes there (a tab, a line break, a quotation mark or a backslash in the name) SHALL be kept in `QUOTED_NAMES`, and when there is one Step 1.6 SHALL add one warning that names them and says they were not checked; it SHALL NOT read them as files nobody touched. The helper has only these outcomes:

| outcome | exit status | stdout |
| --- | --- | --- |
| the list is complete (it may be empty) | 0 | one line per file |
| usage error (no `--grep`, an empty value, an unknown argument) | 2 | nothing |
| git failed, or printed a line the helper does not recognise | 3 | nothing |

`idd-close` Step 1.6 SHALL run the helper with the same `--grep` expression it uses to collect the issue's commits, in a block of the skill that is executed as written, and SHALL keep the result in `ADDED_THEN_DELETED`, the paths in `ADDED_THEN_DELETED_PATHS`, the helper's exit status in `FINAL_STATE_RC`, and in `TEST_FILES_KEPT` the test files of the issue that are not in that list. When the issue number is empty or is not made of decimal digits only, the block SHALL NOT run the helper, SHALL leave `ADDED_THEN_DELETED` empty and SHALL set `FINAL_STATE_RC` to a value that is not 0. Step 1.6 SHALL then apply these rules, and no other rule about a file's final state:

1. Every path a checked item names in backticks, whichever of the three patterns the item matches (an item that claims test work and also names a path is checked for both): when the path is in `ADDED_THEN_DELETED_PATHS`, Step 1.6 SHALL warn that the file was added by the issue and later deleted by the named commit and that the checklist may be out of date; when the third field is not empty the warning SHALL say that the file was renamed and give the new path. This check SHALL come before the pure-doc exemption. The pure-doc exemption (the path is `README.md`, or a `*.md` under `docs/`) SHALL exempt only the warning "the path is in no commit of the issue".
2. Pattern 1 (a checked item claims test work): when the issue's commits touched at least one test file and `TEST_FILES_KEPT` is empty, Step 1.6 SHALL warn that every test file of the issue was added and then deleted by the issue.
3. When `FINAL_STATE_RC` is not 0, Step 1.6 SHALL add one warning saying that the final state could not be determined. It SHALL NOT treat a failed query, or a query that was not run, as "no file was deleted".

A file that the issue's commits only deleted, a file they added again after deleting it, and a file that a commit outside the selected set deleted SHALL NOT be listed. The warning stays warn-only, with the same three choices as every Step 1.6 warning; the text of choice (c) SHALL say that an out-of-date checklist is brought up to date by posting a new `## Implementation Complete` in which the item is marked `- [-]` with the reason.

#### Scenario: A file the issue added and then deleted

- **GIVEN** one commit of the issue added `docs/upstream-report.md` and a later commit of the issue deleted it
- **AND** the checklist has a checked item naming `` `docs/upstream-report.md` ``
- **WHEN** Step 1.6 runs
- **THEN** it warns that the file was added by the issue and later deleted by that commit, although the path is a markdown file under `docs/`

#### Scenario: An item whose deliverable is a removal

- **GIVEN** `scripts/legacy.sh` was added by a commit that is not of the issue, and a commit of the issue deleted it
- **AND** the checklist has a checked item naming `` `scripts/legacy.sh` ``
- **WHEN** Step 1.6 runs
- **THEN** the file is not listed and the item gets no final-state warning

#### Scenario: Added, deleted and added again

- **GIVEN** commits of the issue added a file, deleted it and added it again
- **WHEN** Step 1.6 runs
- **THEN** the file is not listed

#### Scenario: Renamed inside the issue

- **GIVEN** one commit of the issue added `scripts/old-name.sh` and a later commit of the issue renamed it to `scripts/new-name.sh`
- **WHEN** Step 1.6 runs
- **THEN** `scripts/old-name.sh` is listed with the renaming commit and `scripts/new-name.sh` in the third field, and `scripts/new-name.sh` is not listed

#### Scenario: The add and the delete are on a merged side branch

- **GIVEN** the add and the delete of a file are commits of the issue on a side branch that was merged with a merge commit
- **WHEN** Step 1.6 runs
- **THEN** the file is listed

#### Scenario: Squashed work

- **GIVEN** the issue's work was squashed into one commit that does not contain the deleted file
- **WHEN** Step 1.6 runs
- **THEN** nothing is listed, and an item naming that file gets the existing warning that the path is in no commit of the issue

#### Scenario: Every test file of the issue was deleted again

- **GIVEN** the only test file the issue's commits touched was added and then deleted by commits of the issue
- **AND** the checklist has a checked item that claims test work
- **WHEN** Step 1.6 runs
- **THEN** `TEST_FILES_KEPT` is empty and Step 1.6 warns for that item

#### Scenario: The query fails

- **GIVEN** the helper cannot run git, or is not found
- **WHEN** Step 1.6 runs
- **THEN** `FINAL_STATE_RC` is not 0, nothing is listed, and Step 1.6 adds a warning that the final state could not be determined

#### Scenario: The issue number is not a plain number

- **GIVEN** the issue number Step 1.6 holds is empty, or holds a character that is not a decimal digit
- **WHEN** Step 1.6 runs
- **THEN** the helper is not run, `FINAL_STATE_RC` is not 0, nothing is listed, and Step 1.6 adds a warning that the final state could not be determined

##### Example: what the added-then-deleted block lists

| what the commits of issue 52 (and of issue 91) did to the file | listed | third field |
| --- | --- | --- |
| 52 added it, 52 deleted it | yes, with the deleting commit | empty |
| the same, for a `*.md` under `docs/` | yes | empty |
| 52 added it, 52 changed it, 52 deleted it | yes | empty |
| 52 added it, 52 renamed it | the old path, with the renaming commit | the new path |
| the same file's new path | no | |
| 52 added it and it is still there | no | |
| 91 added it, 52 deleted it | no | |
| 91 added it, 52 changed it, 52 deleted it | no | |
| 52 added it, 52 deleted it, 52 added it again | no | |
| 52 added it, 91 deleted it | no | |
| 52 added it and 52 deleted it on a side branch merged with a merge commit | yes | empty |
| the work of 52 was squashed into one commit without the file | no, and the path is not in `CHANGED_FILES` | |

- **GIVEN** a throwaway repository whose commits are those of the row, and `NUMBER=52`
- **WHEN** the `issue-commits`, `test-file-pattern` and `added-then-deleted` blocks of Step 1.6 run as written, in bash and in `zsh -f`
- **THEN** `ADDED_THEN_DELETED` lists the file or not as the row says, `FINAL_STATE_RC` is 0, and a listed path is spelled as `CHANGED_FILES` spells it

##### Example: test files that are kept

| test files the commits of the issue touched | `TEST_FILES_KEPT` |
| --- | --- |
| one added and deleted, one added and still there | the one still there |
| one, added and then deleted | empty |
| one, added and then renamed | the new path |

- **GIVEN** a throwaway repository whose commits are those of the row
- **WHEN** the three blocks of Step 1.6 run as written, in bash and in `zsh -f`
- **THEN** `TEST_FILES_KEPT` is what the row says, and the block ends with exit status 0 under `set -e`

##### Example: a check that cannot run

| situation | `FINAL_STATE_RC` | `ADDED_THEN_DELETED` |
| --- | --- | --- |
| the working directory is not a repository | not 0 | empty |
| the helper is not where the plugin root says | not 0 | empty; every test file counts as kept |
| the issue number is empty, `#52`, `52 91` or `52a` | not 0 | empty |
| git prints a line the helper does not recognise | helper exit status 3 | no line on stdout |
| git fails after printing a full answer | helper exit status 3 | no line on stdout |
| `--grep` is missing or empty, or there is an unknown argument | helper exit status 2 | no line on stdout |

- **GIVEN** the situation of the row
- **WHEN** the blocks of Step 1.6 run as written (first three rows), or `close-final-state.py` runs with a stub `git` or the given arguments (last three rows)
- **THEN** the result is that of the row

##### Example: what Step 1.6 of the skill says

- **GIVEN** `skills/idd-close/SKILL.md`
- **WHEN** the `close-semantic-final-state` suite reads Step 1.6
- **THEN** the pseudo-code checks `ADDED_THEN_DELETED_PATHS` before the pure-doc exemption and the exemption before the "not in the issue's commits" warning, whose text is unchanged
- **AND** Pattern 1 warns when `TEST_FILES_KEPT` is empty, a `FINAL_STATE_RC` that is not 0 is a warning, and choice (c) says to post a new `## Implementation Complete` with the item marked `- [-]`

##### Example: a merge commit of the issue

| What the commits did to the file | Listed |
| --- | --- |
| 52 added it on the main line, the merge commit of 52 deleted it | yes, with the merge commit |
| 52 added it, 52 deleted it, the merge commit of 52 brought it back | no |
| 91 added it on the side branch, the merge commit of 52 brought it in, 52 deleted it | no |
| 52 added it on the side branch and it is still there | no |

##### Example: names git quotes

| File of issue 52 | Result |
| --- | --- |
| `docs/測 試.md`, added and then deleted | listed as `docs/測 試.md` |
| `tests/測.sh` | a test file of the issue |
| a name with a tab | in `QUOTED_NAMES` as git writes it, quoted |

<!-- @trace
source: idd-818-names-and-merges
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/close-final-state.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
-->

---
### Requirement: Step 1.6 counts what a merge commit of the issue changed

`CHANGED_FILES` of `idd-close` Step 1.6 SHALL hold the files a merge commit of the issue changed against its first parent, and both names of a renamed file, as `close-final-state.py` reads them.

#### Scenario: A file only the merge changed

- **WHEN** a checked item names a file that only a merge commit of the issue changed
- **THEN** Step 1.6 does not warn that the file is in no commit of the issue

##### Example: files only a merge commit changed

| File | Result |
| --- | --- |
| `tests/evil.sh`, added in the merge commit of 52 itself | in `CHANGED_FILES`, and a test file of the issue |

<!-- @trace
source: idd-814-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/issue-body.py
  - plugins/issue-driven-dev/scripts/lib/diagnosis.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/issue-body/test.sh
  - plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh
  - plugins/issue-driven-dev/scripts/tests/manifest-append-callers/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
  - plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh
  - plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/check.py
-->

---
### Requirement: idd-close points out a checklist that was written before a later fix round

After Step 0 has passed, `idd-close` SHALL run `scripts/ic-stale.py --repo <issue repository> --issue <N> --cwd <clone>` and show the lines it prints. The step does not apply to a `type=meeting` issue or to `--retroactive`. The helper SHALL take as the issue's checklist the comment that `spec-change.py ic` names (the newest `## Implementation Complete` posted by an OWNER, MEMBER or COLLABORATOR) and SHALL list what came after it. Only these three count, and nothing else is counted by its likeness to one of them:

1. A verify report posted after it, on the issue or on a pull request that a `## Verify (via PR #P)` comment of the issue points at, by an OWNER, MEMBER or COLLABORATOR, that `scripts/verify-gate.py` does not read as clean: its verdict is FAIL, or it is PASS with findings left to fix, or no verdict can be read. A report that the gate reads as PASS is not listed.
2. A commit of a merged pull request that declares the issue, authored after it. A merge commit on the branch is not one. In the issue's own repository a pull request names the issue by `#N` or by that repository's `OWNER/REPO#N`, in another repository only by the full form.
3. A commit of the local history that cites the issue (the bounded pattern of `scripts/lib/issuerefs.py`, the one of the commit lookup of Step 1.6, #348: `#N`, or the `OWNER/REPO#N` of the issue's own repository; any other repository in front is another reference), is not a merge commit, and was authored after it, unless it is the commit a pull request that cites the issue was merged as.

Times SHALL be compared as instants: a comment's `created_at` and a commit's author date. The commit a pull request was merged as SHALL NOT count, because a squash merge is made after the Implementation Complete and cites the issue.

The first line the helper prints SHALL be one of these four, and it SHALL exit with status 0 for each:

| first line | when |
| --- | --- |
| `checklist staleness: #N has no Implementation Complete — not checked` | no such comment |
| `checklist staleness: nothing after the newest Implementation Complete of #N (<time>): no verify report that did not pass, no commit` | nothing of the three |
| `note: the checklist of #N may be out of date — after its newest Implementation Complete (<time>) there are:` | at least one; each report and commit follows on its own line, reports first, commits oldest first |
| `note: checklist staleness of #N could not be checked (<reason>)` | the comments or the Implementation Complete could not be read |

What could not be read (the issue's pull requests, the comments of a pull request, the local history) SHALL be said on a line of its own, and a local commit that may be a merge commit because the pull requests could not be read SHALL be listed with that said. The helper reads the verify reports of the first five pull requests the issue points at; the others SHALL be named on such a line as not read, never taken as having no report. Every report and every commit SHALL get a line of its own, however many there are.

The lines are a hint. `idd-close` SHALL NOT ask a question because of them, SHALL NOT refuse to close, and SHALL NOT count them among the warnings of Step 1.6. Under an orchestrated close (`ORCHESTRATED BY /idd-all`) the close SHALL NOT stop because of them; the lines go into the output. When the helper does not run, `idd-close` SHALL print one line that says the check was not made and go on.

No step posts the checklist again after a fix round: the writing end is not part of this requirement.

#### Scenario: a fix round after the checklist was posted

- **WHEN** a verify report with the verdict FAIL and a commit on the issue's pull request both come after the newest Implementation Complete
- **THEN** `idd-close` prints the hint with the report and the commit, and the close goes on without a question

#### Scenario: an orchestrated close of an issue that had a fix round

- **WHEN** `/idd-all` calls `idd-close` for such an issue
- **THEN** the hint is in the output and the close does not stop because of it

##### Example: a squash merge after the Implementation Complete is not a fix round

- **GIVEN** an Implementation Complete at 2026-03-02T10:00:00Z, a verify report after it that the gate reads as clean, and a local commit `feat: the change (#5) (#12)` authored at 2026-03-03T18:00:00+08:00 that is the `merge_commit_sha` of merged PR #12, which declares `#5` and whose own commits were authored before the Implementation Complete
- **WHEN** the helper runs
- **THEN** it prints `checklist staleness: nothing after the newest Implementation Complete of #5 (2026-03-02T10:00:00Z): no verify report that did not pass, no commit`
- **AND** when the list of pull requests cannot be read, the hint is raised, the commit is listed with `(may be the commit a pull request was merged as: the pull requests could not be read)`, and a line says `(the issue's pull requests could not be read)`

##### Example: a squash merge that names the issue with its repository in front

- **GIVEN** the issue #5 of `o/r`, whose clone has `o/r` as `origin`, and the same squash merge, where the commit is `feat: the change (o/r#5) (#12)` and the text of pull request #12 says only `Refs o/r#5`
- **WHEN** the helper runs
- **THEN** it prints the same line `checklist staleness: nothing after …`: the commit is the one pull request #12 was merged as
- **AND** a commit of pull request #12 that was authored after the Implementation Complete is listed

##### Example: a fix round after the Implementation Complete

- **GIVEN** the same issue, a report with a Blocking finding posted at 12:00, a commit `fix: what the verify found (#5)` of PR #12 authored at 15:00, and a clean report at 16:00
- **WHEN** the helper runs
- **THEN** it prints the `note:` line, then the report of 12:00 as `verify report that did not pass (FAIL)` with its URL, then `commit 2222222 of PR #12 (2026-03-02T15:00:00Z): fix: what the verify found (#5)`, then the closing line, and nothing about the clean report, the commit the pull request was merged as, or a merge commit `Merge branch main into idd/5-x` on the branch
- **AND** a newer Implementation Complete posted at 17:00 by a MEMBER makes the answer `nothing after`, and one posted by an account that is none of the three associations does not
- **AND** a report posted before the Implementation Complete, a report by an account that is none of the three associations and a report that passed are not listed, and a report without a verdict line is listed as `whose verdict could not be read`
- **AND** a report on pull request #12 is read when the issue holds `## Verify (via PR #12)`, and `(the verify reports on pull request #12 could not be read)` is printed when its comments cannot be read
- **AND** without a pull request, a local commit authored at 15:00+08:00 after an Implementation Complete at 06:00Z is listed, so is one that cites `o/r#5`, and commits that cite `#50` or `x/y#5` are not

<!-- @trace
source: idd-993-own-repo-reference
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/ic-stale.py
  - plugins/issue-driven-dev/scripts/lib/issueprs.py
  - plugins/issue-driven-dev/scripts/lib/issuerefs.py
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/ic-stale/test.sh
-->

---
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


<!-- @trace
source: idd-874-fix1
updated: 2026-12-23
code:
  - plugins/issue-driven-dev/scripts/test-claims.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/reviewrules.py
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-test-file-pattern/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh
-->

---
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

<!-- @trace
source: idd-874-fix1
updated: 2026-12-23
code:
  - plugins/issue-driven-dev/scripts/test-claims.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/reviewrules.py
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-test-file-pattern/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh
-->