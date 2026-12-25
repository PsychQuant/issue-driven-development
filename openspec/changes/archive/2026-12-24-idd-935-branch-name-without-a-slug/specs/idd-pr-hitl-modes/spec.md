## ADDED Requirements

### Requirement: The branch name of an issue is made and judged in one place

The branch name of an issue SHALL be made by `scripts/lib/branchname.py` from the number and the title, and by nothing else: `idd/<N>-<slug>`, where the slug is the title in lower case with every run of characters other than ASCII letters and digits turned into one `-`, at most 40 characters, without a `-` at either end; and `idd/<N>`, without a `-`, when nothing of the title is left. The branch setup of `idd-all`, `idd-implement`, the branch naming of `references/pr-flow.md`, and the slugs of `idd-all-chain` and `idd-worktree.sh` SHALL use it. A blank title is one that was lost on the way, since GitHub has no issue without a title: no name SHALL be made from it, and the caller SHALL stop before a branch is made. `idd-worktree.sh` works without a title too (gh is not available, for example) and then uses the bare form; a blank title is no title there, and a blank `--slug` stops it (capability `idd-worktree-isolation`).

The same module SHALL say whether a name is a branch of issue `N` that may be pushed: `idd/<N>`, or `idd/<N>-` followed by ASCII letters, digits, `.`, `_` and `-`, without `..` and not ending in `.` or `.lock`. `close-stage.py` asks it (capability `idd-all-rest`). Every step that looks for the branch of an issue by its name SHALL read `idd/<N>` as well as `idd/<N>-…`.

Before this requirement a title without a slug gave the branch `idd/<N>-`. The program SHALL NOT make that name any more, and the name SHALL still count as a branch of the issue, so that a run that is on it reaches its push without a branch or a run state being renamed.

`idd-all`, when the existing-work check named no branch, and `idd-implement` run directly SHALL ask `branchname.py pick` which branch the run works on, so that both judge alike. For a title with a slug it is the name made from it, and git is not asked. For a title without one, `pick` SHALL first ask origin for its default branch, `idd/<N>` and `idd/<N>-` and fetch those that are there; a branch has commits of its own when it, in the clone or on origin, has a commit that origin's default branch does not have; and the answer has only these three forms:

- `idd/<N>-` has none: `idd/<N>`.
- `idd/<N>-` has some, and `idd/<N>` does not exist or has none: `idd/<N>-`.
- Both have some: none. `pick` SHALL exit 3, name both, and change no branch; which one is gone on with is for a person to say. The same exit is given when git or origin does not answer.

`idd-all` SHALL then go on as for any name that is taken (`scripts/take-branch.sh`). `idd-implement` SHALL make no branch of a name that is taken, in the clone or, for a title without a slug, on origin: it stops there and asks. It SHALL read the default branch itself, in the block that makes the branch, and stop when it cannot. When a new branch is made beside a taken `idd/<N>-`, its name SHALL be `idd/<N>-2`, `idd/<N>-3`, ….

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
| nothing; `idd/19-` with a commit of #19 that never landed is on origin | `idd/19-`, with the commit |
| `idd/19-` with a commit, here or only on origin, and an `idd/19` without one (`idd-worktree.sh` made it) | `idd/19-`, with the commit |
| `idd/19-`, whose commit landed on origin's default branch after the clone last fetched | `idd/19`, from origin's default branch as it is now |
| nothing; `idd/19-` was deleted on origin, and the clone still has its tracking ref | `idd/19`, from origin's default branch |
| `idd/19-` and `idd/19`, each with a commit of its own | none: the run stops, names both, and both stay as they are |
| the same, and the existing-work check named `idd/19` | `idd/19`, with the commit |
