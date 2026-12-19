## ADDED Requirements

### Requirement: The state of a run does not show in git status

Before `mark_unattended` or `close-stage.py` first writes in `.claude/.idd/state/`, it SHALL ask git whether it ignores that folder and, when git does not, SHALL add the rule to the `info/exclude` of the repository's common git directory through the shared exclude writer, in a block of its own. No tracked file and no `.gitignore` SHALL be changed. A rule that cannot be added SHALL be reported in one line and SHALL NOT stop the run.

Where `.claude/` cannot be written, or git still shows the folder after the rule was added (a `.gitignore` that takes it back in), `mark_unattended` SHALL write the marker to `idd-unattended.json` in the git directory of that working tree, and `is_unattended` and `clear_unattended` SHALL find it there. Each of the two places SHALL be judged by its own age: a fresh marker in one SHALL count whatever the other holds, and only a stale one SHALL be removed. The clean-tree check of the branch setup SHALL NOT count files below `.claude/.idd/state/`. When neither can be written, `mark_unattended` SHALL return 1 and print one line that names the file; `idd-all` SHALL go on and put that line in the Action items.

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
| `.claude` cannot be written | the marker, in the git directory | as it was | as git allows |
| its `.gitignore` takes the folder back in | the marker, in the git directory | empty | gains the rule |
| `.claude` cannot be written, and there is no git directory | nothing; exit 1 and one line | no repository | none |
