## ADDED Requirements

### Requirement: Changing the branch keeps the files git ignores

Every `git checkout` that changes the branch, and every `git merge`, that a skill or a script of the plugin runs or tells a person to run SHALL carry `--no-overwrite-ignore`. `git pull` and `git switch` SHALL NOT be used for it: a fetch and such a merge take the place of the first. When git refuses, the step SHALL stop with git's reason, which names the files, and SHALL NOT go on as if the branch had changed.

#### Scenario: a file git ignores stands where the other branch tracks one

- **WHEN** a step returns to the default branch, which tracks `conf`, while `conf` is an ignored file of the working tree
- **THEN** the step stops, names `conf`, and `conf` has the content it had

#### Scenario: the degrade to direct-commit cannot return to the default branch

- **WHEN** Step 0.6 degrades the run and the checkout of the default branch fails
- **THEN** the run stops on the branch it made, which has no commits, and commits nothing

##### Example: a file git ignores is in the way

| step | `conf` is ignored here and tracked there | result | `conf` |
| --- | --- | --- | --- |
| Step 0.6 degrades and returns to the default branch | yes | stops on `idd/5-x` | as it was |
| Step 0.6 degrades and returns to the default branch | no | goes on from the default branch; the empty branch is deleted | absent |
| `idd-verify` checks out the head of a pull request | yes | stops on the branch it was on | as it was |
| `idd-verify` checks out the head of a pull request | no | the head is checked out, detached | absent |
