## ADDED Requirements

### Requirement: The state of a run does not show in git status

Before `mark_unattended` or `close-stage.py` first writes in `.claude/.idd/state/`, it SHALL ask git whether it ignores that folder and, when git does not, SHALL add the rule to the `info/exclude` of the repository's common git directory through the shared exclude writer, in a block of its own. No tracked file and no `.gitignore` SHALL be changed. A rule that cannot be added SHALL be reported in one line and SHALL NOT stop the run.

When the marker cannot be written, `mark_unattended` SHALL return 1 and print one line that names the file; `idd-all` SHALL go on and put that line in the Action items.

#### Scenario: a repository without an ignore rule

- **WHEN** an unattended `/idd-all` starts in PR mode in a repository that has no rule for `.claude/.idd/`
- **THEN** the marker is written, `git status` shows nothing, and the branch setup goes on

##### Example: the state of a run and git status

| repository | written | `git status --porcelain` | `info/exclude` |
| --- | --- | --- | --- |
| no rule, the marker at its top or in a subfolder | the marker | empty | gains the rule |
| no rule, a linked worktree | the marker | empty | the common one gains the rule |
| ignores the folder already | the marker | empty | as it was |
| no rule, `close-stage.py init` | the run state | empty | gains the rule |
| `.claude` cannot be written | nothing; exit 1 and one line | as it was | as git allows |
