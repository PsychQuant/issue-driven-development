## MODIFIED Requirements

### Requirement: The close stage accepts the gate's stored pass for the same commit and command

Before it would run the gate for the CI guardrail, the close stage (`close-stage.py run`, on the PR path and on the direct-commit path) SHALL look for the stored result of the commit it is about to merge or push in its own run-state directory, and SHALL treat it as the gate exiting 0, without running the gate, only when every one of these holds (a closed list; nothing else counts):

1. the file is a regular file, not a symbolic link, under the name `idd-ci-gate-<sha>.json` in the directory that this run's state recorded as `ci_results` when `close-stage.py init` wrote it, and that directory is the run-state directory of the clone the close stage runs in — no path is given to the close stage, and a run state without `ci_results` accepts nothing;
2. its `commit` equals the sha about to be merged or pushed;
3. its `result` is `pass`;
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
| pass, matching | exit 3 or 10 | runs the gate |
| pass, matching | exit 0 without a hash | runs the gate |
| absent | (not asked) | runs the gate |
| pass, matching, but the run state records no `ci_results`, or another directory | (not asked) | runs the gate |
