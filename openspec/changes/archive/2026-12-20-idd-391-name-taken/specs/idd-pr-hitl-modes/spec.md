## ADDED Requirements

### Requirement: A taken branch name does not stop the run

When the name `idd-all` derived for the branch of an issue is already a branch of the clone or of origin, and the existing-work check did not name that branch as work to continue, the branch setup SHALL let `scripts/take-branch.sh` choose and check out the branch, in attended and unattended runs alike, and SHALL NOT ask. It SHALL print the branch it took on the `→ Branch:` line.

The helper SHALL apply the first of these rows that fits (closed list):

1. The branch is in the clone, all its commits are on origin's default branch, and origin has no branch of that name: it is moved to origin's default branch and used. When another working tree has it checked out, row 2's new branch is made instead.
2. Its tip, in the clone or on origin, is the head commit of a merged pull request: it is left as it is, and a new branch with the first free suffix `-2`, `-3`, … is made from origin's default branch.
3. It is in the clone with other commits: it is used, and brought up to origin's when origin only added to it.
4. It is only on origin: when the list of merged pull requests was read whole (fewer than 100) and a commit that is not on the default branch names the issue, with `(#N)` at the end of its subject or a line `Refs #N`, it is checked out and used. Otherwise as row 2, with one line that says it could not be told.

It SHALL stop, and change no branch, when the clone and origin have different commits on it, when origin does not answer, or when a checkout would write over a file git ignores. A list of pull requests that cannot be read SHALL NOT lead to a commit being dropped.

#### Scenario: a second run on the same issue

- **WHEN** an unattended PR-mode `/idd-all #19` finds a local `idd/19-weekly-sync` without commits of its own
- **THEN** the run works on that branch, from origin's default branch as it is now, and asks nothing

##### Example: the branch name of an issue is taken

| the branch | pull requests | the run works on |
| --- | --- | --- |
| here, no commit of its own, behind | none | the same branch, at origin's default branch |
| here, one commit | none | the same branch, with the commit |
| here, one commit | merged with that head | `-2`, from origin's default branch |
| the same, and `-2` is taken | merged with that head | `-3` |
| only on origin, one commit | merged with that head | `-2` |
| only on origin, one commit `(#19)` | none | the same branch, with the commit |
| only on origin, one commit | cannot be read | `-2` |
| only on origin, one commit `(#190)` | none | `-2` |
| here, behind origin's | none | the same branch, at origin's commit |
| here and on origin with different commits | none | stop; both are as they were |
| here, one commit | cannot be read | the same branch, with the commit |
| here, no commit of its own, checked out in another working tree | none | `-2` |
| here, no commit of its own; the default branch tracks a file git ignores here | none | stop; the file is as it was |
