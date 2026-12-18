## MODIFIED Requirements

### Requirement: The gate names its check's process group

When the command starts, and not only when it has ended, the gate SHALL print one line `PGID=<id>` on stdout, where `<id>` is the process group id the command runs in, and SHALL write the same id to a file named `pgid` in the directory that holds the local log. A run in which no command starts (exit 3, 4 before the command, 10) SHALL NOT print `PGID=`. `idd-all` Phase 4.5 SHALL say that this id is the way to tell a session's own check from another session's.

#### Scenario: The id is available while the check runs

- **WHEN** the gate's command is still running
- **THEN** stdout already has `PGID=<id>`, `<id>` is the process group of the command's shell, and a `pgid` file in the gate's directory holds the same id

#### Scenario: Nothing ran

- **WHEN** no `ci.command` is configured
- **THEN** stdout has `RESULT=not-configured` and no `PGID=` line

##### Example: where the process group id is printed

| Run | `PGID=` on stdout | `pgid` file beside the log |
| --- | ----------------- | -------------------------- |
| the command is still running | yes, the process group of the command's shell | holds the same id |
| the command ended with exit 1 | yes, once | holds the same id |
| no `ci.command` (exit 3) | no | none |
