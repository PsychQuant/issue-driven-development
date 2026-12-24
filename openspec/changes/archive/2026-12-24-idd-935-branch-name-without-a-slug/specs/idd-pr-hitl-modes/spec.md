## ADDED Requirements

### Requirement: The branch name of an issue is made and judged in one place

The branch name of an issue SHALL be made by `scripts/lib/branchname.py` from the number and the title, and by nothing else: `idd/<N>-<slug>`, where the slug is the title in lower case with every run of characters other than ASCII letters and digits turned into one `-`, at most 40 characters, without a `-` at either end; and `idd/<N>`, without a `-`, when nothing of the title is left. The branch setup of `idd-all`, `idd-implement`, the branch naming of `references/pr-flow.md`, and the slugs of `idd-all-chain` and `idd-worktree.sh` SHALL use it. A blank title is one that was lost on the way, since GitHub has no issue without a title: no name SHALL be made from it, and the caller SHALL stop before a branch is made.

The same module SHALL say whether a name is a branch of issue `N` that may be pushed: `idd/<N>`, or `idd/<N>-` followed by ASCII letters, digits, `.`, `_` and `-`, without `..` and not ending in `.` or `.lock`. `close-stage.py` asks it (capability `idd-all-rest`). Every step that looks for the branch of an issue by its name SHALL read `idd/<N>` as well as `idd/<N>-…`.

Before this requirement a title without a slug gave the branch `idd/<N>-`. The program SHALL NOT make that name any more, and the name SHALL still count as a branch of the issue, so that a run that is on it reaches its push without a branch or a run state being renamed. When the name made now is `idd/<N>`, the clone has no such branch, and it has `idd/<N>-` with a commit that the default branch of origin does not have, `idd-all` SHALL go on with `idd/<N>-`, also when the existing-work check did not name it; `idd-implement` run directly SHALL treat an `idd/<N>-` in the clone as the branch of a prior run and ask. When a new branch is made beside a taken `idd/<N>-`, its name SHALL be `idd/<N>-2`, `idd/<N>-3`, ….

#### Scenario: a title in Chinese gives a branch that can be pushed

- **WHEN** an unattended PR-mode `/idd-all #19` starts on an issue whose title has no ASCII letter or digit
- **THEN** the run works on the branch `idd/19`, and no branch `idd/19-` is made

##### Example: the branch name of a title

| title of #19 | branch |
| --- | --- |
| `修正匯出時的錯誤` | `idd/19` |
| `修正 PDF 匯出` | `idd/19-pdf` |
| `--- !! ---` | `idd/19` |
| `ＡＢＣ１２３` (full-width) | `idd/19` |
| `Café 錯誤` | `idd/19-caf` |
| `bug: type meeting issue idd-all idd-plan never runs` (the 40th character is a separator) | `idd/19-bug-type-meeting-issue-idd-all-idd-plan` |
| blank: it was not read | none; the step stops and makes no branch |

#### Scenario: a run that began under the old name goes on

- **GIVEN** a clone with a local branch `idd/19-` that an earlier version made, with a commit that was not pushed
- **WHEN** `/idd-all #19` runs there again
- **THEN** the run goes on with that branch and its commit

##### Example: the branch of an earlier version

The title of #19 is `修正匯出時的錯誤`.

| in the clone | the run works on |
| --- | --- |
| `idd/19-` with a commit, named by the existing-work check | `idd/19-`, with the commit |
| the same, and the answer of the check was lost | `idd/19-`, with the commit |
| the same, and the folder is on that branch | `idd/19-`, with the commit |
| `idd/19-` without a commit of its own | `idd/19`, from origin's default branch |
| `idd/19-` that was merged, and `idd/19` with a commit | `idd/19`, with the commit |
