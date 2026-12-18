## MODIFIED Requirements

### Requirement: The gate stores its result beside the run state

When a run of the gate has ended with pass, fail or timeout and its verdict stands (the config did not change during the run), the gate SHALL write that result to `<work tree of --cwd>/.claude/.idd/state/idd-ci-gate-<full commit sha>.json`: the commit, the sha256 of the command in hex, the result, the start and end times in UTC, and `run_ids`: the `run_id` of every run state (`idd-all-run-<N>.json`) that was in that directory when the command started, read then and not when it ended (an empty list when there was none). The file SHALL NOT hold the command or its output. The gate SHALL write it only when `.claude`, `.claude/.idd` and `.claude/.idd/state` already exist there as real directories of the current user, none of them a symbolic link, and only when `git check-ignore` reports that git ignores the file there (an untracked result would show in `git status` and stop a later run that needs a clean working tree); it SHALL NOT create any of them, and SHALL NOT take the location from an argument. A later run for the same commit SHALL replace the file. A failure to write SHALL NOT change the gate's result or exit code. `status` SHALL NOT write it.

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
| a directory whose run state is replaced by another run's while the command runs | pass | a file whose `run_ids` holds the id from before the command started, not the new one |
| a directory | fail | a file with result `fail` |
| a directory, an earlier file for the commit | pass | the file is replaced |
| absent | pass | nothing, and the directory is not made |
| a directory that git does not ignore | pass | nothing |
| a symbolic link to a directory | pass | nothing, in the link's target too |
| a directory | error because the config changed during the run | nothing |

### Requirement: The close stage accepts the gate's stored pass for the same commit and command

Before it would run the gate for the CI guardrail, the close stage (`close-stage.py run`, on the PR path and on the direct-commit path) SHALL look for the stored result of the commit it is about to merge or push in its own run-state directory, and SHALL treat it as the gate exiting 0, without running the gate, only when every one of these holds (a closed list; nothing else counts):

1. the file is a regular file, not a symbolic link, under the name `idd-ci-gate-<sha>.json` in the directory that this run's state recorded as `ci_results` when `close-stage.py init` wrote it, and that directory is the run-state directory of the clone the close stage runs in, and `.claude`, `.claude/.idd` and `.claude/.idd/state` there are each a real directory of the current user and not a symbolic link (the check the gate makes before it writes) — no path is given to the close stage, and a run state without `ci_results` accepts nothing;
2. its `commit` equals the sha about to be merged or pushed;
3. its `result` is `pass`, and its `run_ids` holds the `run_id` of this run's state (a check that an earlier run started and that ends after this run began is not this run's; a result without `run_ids`, or a run state without `run_id`, accepts nothing);
4. its end time is not before this run began and not ahead of the clock;
5. its `command_sha256` equals the `COMMAND_SHA256` that `idd-ci-gate.sh status` prints now with exit 0.

In every other case, including a file that cannot be read or parsed and a `status` that does not exit 0, the close stage SHALL run the gate as it does without a stored result, and the gate's exit code decides. A stored result that is not `pass` SHALL NOT stop the close stage by itself. For the merge guardrails of `idd-pr-hitl-modes`, an accepted stored pass counts as the local CI gate exiting 0 for the verified head: the remote checks are read once and reported, as after a local pass.

#### Scenario: Phase 4.5 already passed on this commit

- **WHEN** the gate stored a pass for the PR head after this run began, and `status` reports the same command hash
- **THEN** the close stage does not run the gate again and goes on to merge

#### Scenario: The command changed after Phase 4.5

- **WHEN** the stored pass carries another command hash than `status` reports now
- **THEN** the close stage runs the gate, and its exit code decides

##### Example: stored result and what the close stage does

| Stored file for the sha | `status` now | Close stage |
| ----------------------- | ------------ | ----------- |
| pass, this commit, same hash, ended after the run began | exit 0, same hash | accepts it; the gate is not run |
| pass, another commit | exit 0 | runs the gate |
| pass, another command hash | exit 0 | runs the gate |
| fail | exit 0 | runs the gate |
| pass, ended before the run began | exit 0 | runs the gate |
| pass, end time in the future | exit 0 | runs the gate |
| not JSON, or not an object | exit 0 | runs the gate |
| a symbolic link to a matching file | exit 0 | runs the gate |
| pass, matching, in a state directory that is a symbolic link, or under a `.claude/.idd` that is one | (not asked) | runs the gate |
| pass, matching, but `run_ids` names another run only, or is empty or absent | (not asked) | runs the gate |
| pass, matching | exit 3 or 10 | runs the gate |
| pass, matching | exit 0 without a hash | runs the gate |
| absent | (not asked) | runs the gate |
| pass, matching, but the run state records no `ci_results`, or another directory | (not asked) | runs the gate |
