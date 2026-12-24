## ADDED Requirements

### Requirement: The gate can be asked for local mode

`run` and `status` SHALL accept `--mode local`. With it a `ci.mode` of `remote` SHALL be treated as `local` for that call: `run` runs `ci.command` and `status` answers for it, with every check of the configuration as before and the same exit codes, and 10 is not among them. `--mode` with any other value SHALL exit 4. Without `--mode` nothing changes. The close stage uses it when GitHub never started the remote checks of a commit (capability `idd-pr-hitl-modes`); Phase 4.5 of `idd-all` SHALL NOT.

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
