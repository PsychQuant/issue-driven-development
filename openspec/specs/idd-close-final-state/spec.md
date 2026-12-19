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