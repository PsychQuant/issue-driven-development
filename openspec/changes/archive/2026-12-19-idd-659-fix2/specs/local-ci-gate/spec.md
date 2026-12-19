## MODIFIED Requirements

### Requirement: The gate stores its result beside the run state

When a run of the gate has ended with pass, fail or timeout and its verdict stands (the config did not change during the run), the gate SHALL write that result to `<work tree of --cwd>/.claude/.idd/state/idd-ci-gate-<full commit sha>.json`: the commit, the sha256 of the command in hex, the result, and the start and end times in UTC. The file SHALL NOT hold the command or its output. The gate SHALL write it only when `.claude`, `.claude/.idd` and `.claude/.idd/state` already exist there as real directories of the current user, none of them a symbolic link, and only when `git check-ignore` reports that git ignores the file there (an untracked result would show in `git status` and stop a later run that needs a clean working tree); it SHALL NOT create any of them, and SHALL NOT take the location from an argument. A later run for the same commit SHALL replace the file. A failure to write SHALL NOT change the gate's result or exit code. `status` SHALL NOT write it.

#### Scenario: A pass is stored where the run state lives

- **WHEN** the clone has `.claude/.idd/state` and the gate passes for a commit
- **THEN** `idd-ci-gate-<sha>.json` there names that commit, the result `pass` and the hash that `status` prints for the configured command

#### Scenario: No state directory

- **WHEN** the clone has no `.claude/.idd/state`
- **THEN** the gate's result is unchanged and no such directory or file is made

##### Example: what is stored

| `.claude/.idd/state` | Run ends with | Stored |
| -------------------- | ------------- | ------ |
| a directory | pass | a file with result `pass` |
| a directory | fail | a file with result `fail` |
| a directory, an earlier file for the commit | pass | the file is replaced |
| absent | pass | nothing, and the directory is not made |
| a directory that git does not ignore | pass | nothing |
| a symbolic link to a directory | pass | nothing, in the link's target too |
| a directory | error because the config changed during the run | nothing |
