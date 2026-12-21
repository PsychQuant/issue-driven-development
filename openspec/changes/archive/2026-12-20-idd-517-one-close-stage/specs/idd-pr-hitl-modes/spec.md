## MODIFIED Requirements

### Requirement: The close stage can run again on the same commit

At the end of a run Phase 6 SHALL keep the run-state record and the result of a run that names its issue, carries neither `--review` nor `--in-chain`, and merged or pushed nothing; it SHALL remove them otherwise, and the next `/idd-all` of the issue SHALL remove them when it starts. While the record is not too old, `close-stage.py run` SHALL be able to run again on it: every check SHALL be made again, the verify report of the run still counts, and no new verify round is needed while the head of the branch is the reviewed commit.

When the CI guardrail fails on a commit (the local gate ends with fail or timeout, or a remote check failed), the close stage SHALL record the failure for that commit in the run state, and SHALL NOT check that commit again unless `run` carries `--retry yes`, which `idd-all` SHALL pass only when a person asked for another try. The person's word SHALL hold until the next failure of that commit: an attempt that ended only because the checks had not finished goes on without `--retry yes`. Only one close stage SHALL run for an issue in a clone at a time: a second call SHALL stop, change nothing and write no result. Right before the merge or the push the close stage SHALL read the record again and SHALL stop when it holds a failure of the commit that was not there when the stage looked. A stop that says nothing about the commit (the checks had not ended, the gate has no command, the gate could not run) SHALL NOT be recorded as a failure, and the stage can run again without a person's word. The result SHALL say which it is (`rerun`: `person` or `anytime`), which attempt on the commit it was (`ci_attempt`), and the earlier failures (`ci_earlier_failures`); the closing summary SHALL list every attempt.

#### Scenario: A flaky test fails the close stage once

- **GIVEN** a run whose verify is clean and whose local CI gate failed in the close stage
- **WHEN** a person asks for another try and the gate passes
- **THEN** the same commit is merged without a new verify round, and the result says it was the second attempt

##### Example: running the close stage again on the same commit

| First result | Next call | Result |
| --- | --- | --- |
| the local gate fails | `run` | stopped: a person asks for it; the gate does not run |
| the local gate fails | `run --retry yes`, the gate passes | merged, `ci_attempt` 2 |
| a remote check failed | — | `rerun` is `person` |
| a remote check still pending | `run` after it passed | merged |
| the local gate fails, `run --retry yes` ends while a check is pending | `run` after it passed | merged |
| the local gate fails, `run --retry yes` fails too | `run` | stopped: a person asks for it |
| a failure is recorded by something else during the CI wait | — | stopped |
| the stage is waiting for CI | a second `run` | the second stops, one merge |
| the gate has no command | — | `rerun` is `anytime` |
| the local gate fails, then a new commit with its own report | `run` | merged |
