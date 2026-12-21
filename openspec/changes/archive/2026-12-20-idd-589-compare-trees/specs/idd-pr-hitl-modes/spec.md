## MODIFIED Requirements

### Requirement: Commits whose changes are already on the default branch do not stop the merge

On the PR path a commit of the reviewed range that does not reference the issue SHALL NOT stop the close stage when one of these holds. The list is closed.

1. It is a merge commit and every parent after its first is already an ancestor of the default branch: the branch was updated from it.
2. None of the paths it changed against its first parent differs between the default branch and the PR head: the commit brings nothing into the squash. This is the work of another issue that was merged by its own pull request.

The paths are those that differ between the two trees, a submodule whose commit differs included, whatever the clone's git configuration says. Any other commit that does not reference the issue SHALL stop the close stage. When its change cannot be told apart from this issue's (both changed the same file), it counts as another's. The stop SHALL name those commits, and SHALL name separately the ones it did not count; a merge SHALL put the latter in its result as `commits_on_default`. The scan for close keywords SHALL read the messages of every commit, these included. The direct-commit path pushes the commits themselves, so there every commit SHALL reference the issue.

#### Scenario: The branch was updated from the default branch

- **GIVEN** a PR branch into which `main` was merged with git's default message
- **WHEN** the close stage runs with every other check passing
- **THEN** it merges the pull request

##### Example: commits that do not name the issue

| Commit without `#7` | Result |
| --- | --- |
| a merge of `main`, no conflict | merged |
| a merge of `main` that settled a conflict | merged |
| two commits of #5, which was squash-merged into `main` before | merged |
| a commit of #8 whose file is not on `main` | stopped, names the commit |
| the same beside a merge of `main` | stopped, names only the commit of #8 |
| a commit of #8 in a file this issue changes too | stopped |
| a commit of #8 that moves a submodule, with `diff.ignoreSubmodules` set to `all` | stopped |
| a merge of a branch that is not on `main` | stopped |
| a merge of `main` whose message has a close keyword | stopped: guardrail 3 |
