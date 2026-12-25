## ADDED Requirements

### Requirement: The gate can be asked for local mode

`run` and `status` SHALL accept `--mode local`. With it a `ci.mode` of `remote` SHALL be treated as `local` for that call: `run` runs `ci.command` and `status` answers for it, with every check of the configuration as before and the same exit codes, and 10 is not among them. The message of exit 3 SHALL then not name `ci.mode` `remote` as a way out, because the caller asks for local mode when remote CI did not run. `--mode` with any other value SHALL exit 4. Without `--mode` nothing changes. The close stage uses it when GitHub never started the remote checks of a commit (capability `idd-pr-hitl-modes`); Phase 4.5 of `idd-all` SHALL NOT.

#### Scenario: The remote checks of a commit never started

- **WHEN** `ci.mode` is `remote`, `ci.command` is set, and the gate runs with `--mode local`
- **THEN** the command runs on the commit and its exit code gives the result

##### Example: the gate asked for local mode

| `ci` | Call | Exit | RESULT |
| ---- | ---- | ---- | ------ |
| remote, a command that passes | `run --mode local` | 0 | pass |
| remote, a command that fails | `run --mode local` | 1 | fail |
| remote, a command | `status --mode local` | 0 | configured, nothing is run |
| remote, no command | `run` or `status` with `--mode local` | 3 | not-configured |
| remote, a command, the file is tracked | `run --mode local` | 4 | error, nothing is run |
| remote, a command | `run` | 10 | remote, nothing is run |
| a command | `run --mode remote` | 4 | error, nothing is run |

---
## MODIFIED Requirements

### Requirement: Local mode is the default

The gate SHALL treat a missing `ci` object or missing `ci.mode` as `local` in every repository. A `ci.mode` of `remote` SHALL exit 10 without running any command, unless the call asks for local mode (requirement "The gate can be asked for local mode"). Any other mode value SHALL exit 4.

#### Scenario: No ci configuration and no command

- **WHEN** the gate runs in a clone whose config has no `ci` object
- **THEN** it exits 3 with `RESULT=not-configured` and runs nothing

#### Scenario: Remote mode selected

- **WHEN** `ci.mode` is `remote`
- **THEN** it exits 10 with `RESULT=remote` and runs nothing

---
### Requirement: status answers without running anything

`idd-ci-gate.sh status [--cwd <clone>] [--mode local]` SHALL read the configuration with the same checks as `run` and SHALL NOT run the command, make a worktree, write a record or a log, or print `PGID=`, `RECORD=` or `LOG=`. It takes no `--commit`. Its results are a closed list (with `--mode local` the row of `remote` does not apply):

| Configuration | Exit | Stdout |
| ------------- | ---- | ------ |
| `ci.command` is set and `run` would start it | 0 | `COMMAND_SHA256=<sha256 of the command, in hex>` then `RESULT=configured` |
| `ci.mode` is `remote` | 10 | `RESULT=remote` |
| no `ci.command` | 3 | `RESULT=not-configured`, with the same message on stderr as `run` |
| anything `run` answers with exit 4 before it would start the command (an invalid field, a config that fails a check, a working copy that is not supported), or a wrong argument | 4 | `RESULT=error` |

#### Scenario: A configured command is not run

- **WHEN** `status` runs in a clone whose config sets a command that would create a file
- **THEN** it exits 0 with `RESULT=configured` and the hash of that command, and the file is not created

#### Scenario: Nothing configured

- **WHEN** `status` runs in a clone without `ci.command`
- **THEN** it exits 3 with `RESULT=not-configured` and prints no hash

##### Example: results of status

| Configuration | Exit | RESULT | `COMMAND_SHA256=` |
| ------------- | ---- | ------ | ----------------- |
| `ci.command` is set | 0 | configured | the sha256 of the command |
| nothing is set | 3 | not-configured | not printed |
| `ci.mode` is `remote` | 10 | remote | not printed |
| `ci.timeout_seconds` is `abc` | 4 | error | not printed |
| the config file is tracked | 4 | error | not printed |
| `--commit` is given | 4 | error | not printed |
| a submodule checkout whose own config sets a command | 0 | configured | the sha256 of the command |

---
### Requirement: The close stage accepts the gate's stored pass for the same commit and command

Before it would run the gate for the CI guardrail, the close stage (`close-stage.py run`, on the PR path and on the direct-commit path) SHALL look for the stored result of the commit it is about to merge or push in its own run-state directory, and SHALL treat it as the gate exiting 0, without running the gate, only when every one of these holds (a closed list; nothing else counts):

1. the file is a regular file, not a symbolic link, under the name `idd-ci-gate-<sha>.json` in the directory that this run's state recorded as `ci_results` when `close-stage.py init` wrote it, and that directory is the run-state directory of the clone the close stage runs in, and `.claude`, `.claude/.idd` and `.claude/.idd/state` there are each a real directory of the current user and not a symbolic link (the check the gate makes before it writes) — no path is given to the close stage, and a run state without `ci_results` accepts nothing;
2. its `commit` equals the sha about to be merged or pushed;
3. its `result` is `pass`, and its `run_ids` holds the `run_id` of this run's state (a check that an earlier run started and that ends after this run began is not this run's; a result without `run_ids`, or a run state without `run_id`, accepts nothing);
4. its end time is not before this run began and not ahead of the clock;
5. its `command_sha256` equals the `COMMAND_SHA256` that `idd-ci-gate.sh status` prints now with exit 0; when the gate is about to stand in for remote checks that never started (capability `idd-pr-hitl-modes`), that is `status --mode local`, as the gate would run with `--mode local`. In remote mode a stored pass is looked at only then: it does not take the place of remote checks that ran.

In every other case, including a file that cannot be read or parsed and a `status` that does not exit 0, the close stage SHALL run the gate as it does without a stored result, and the gate's exit code decides. A stored result that is not `pass` SHALL NOT stop the close stage by itself. For the merge guardrails of `idd-pr-hitl-modes`, an accepted stored pass counts as the local CI gate exiting 0 for the verified head: the remote checks are read once and reported, as after a local pass; after a pass that stands in for checks that never started they can stop the merge, as that capability says.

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
| pass, matching, remote mode, the checks that did not pass never started | `status --mode local`: exit 0, same hash | accepts it; the gate is not run with `--mode local` |
| pass, matching | exit 0 without a hash | runs the gate |
| absent | (not asked) | runs the gate |
| pass, matching, but the run state records no `ci_results`, or another directory | (not asked) | runs the gate |
