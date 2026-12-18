## ADDED Requirements

### Requirement: status answers without running anything

`idd-ci-gate.sh status [--cwd <clone>]` SHALL read the configuration with the same checks as `run` and SHALL NOT run the command, make a worktree, write a record or a log, or print `PGID=`, `RECORD=` or `LOG=`. It takes no `--commit`. Its results are a closed list:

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

### Requirement: idd-all checks the gate's configuration before it implements

`idd-all` SHALL ask the gate's `status`, through `scripts/ci-preflight.sh`, at two places, and SHALL NOT run the command at either.

At Step 0.65 (after the mode is resolved, once per run; in rest mode once for the whole run) the answer is a notice and SHALL NOT stop the run: with no command on a local machine an attended run SHALL ask for the command at once by the rule of Phase 4.5, and an unattended run SHALL tell the user at once that code work will stop before Phase 3; with a gate error both SHALL tell the user at once.

At Phase 2.9 (code work only, after the diagnosis has routed the issue to Phase 3a or 3b and before anything is implemented; an issue of type meeting does not pass it) the rows are a closed list, the ones Phase 4.5 applies to the same exit codes:

| Gate status | Session | Interaction | `ci-preflight.sh --stage implement` exits | idd-all |
| ----------- | ------- | ----------- | ----------------------------------------- | ------- |
| configured (0) or remote (10) | any | any | 0 | goes on to Phase 3 |
| not configured (3) | cloud | any | 0 | goes on to Phase 3; remote CI decides |
| not configured (3) | local | attended | 3 | asks for the command, writes the config only after confirmation, asks the gate again; without a command it stops and reports |
| not configured (3) | local | unattended | 3 | stops, writes no config, implements nothing, runs no verify round, and reports how to set `ci.command` or `ci.mode` |
| error (4, or a code outside the list) | any | any | 4 | stops and reports the gate's message |

A missing or unknown `--stage`, `--interaction` or `--cwd` SHALL exit 2 without a routing line and SHALL NOT be read as "go on".

A run state older than 24 hours still requires a new verify report even when the head and the merge base are unchanged; `idd-all` documents why (the age limit separates this run's report and intent from an earlier run's).

#### Scenario: Unattended run on a repository without a command

- **WHEN** an unattended `idd-all` on a local machine reaches Phase 2.9 for a code issue and no `ci.command` is set
- **THEN** it stops before Phase 3, nothing is implemented, no verify round runs, no config is written, and the report says how to set `ci.command` or `ci.mode`

#### Scenario: A meeting issue is not stopped

- **WHEN** the issue's diagnosis says type meeting and no `ci.command` is set
- **THEN** Phase 2.9 is not run and the run proceeds as a meeting run does
