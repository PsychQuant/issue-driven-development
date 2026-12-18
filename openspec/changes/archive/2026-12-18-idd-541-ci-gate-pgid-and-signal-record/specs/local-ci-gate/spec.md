## MODIFIED Requirements

### Requirement: Each run produces a record

The gate SHALL write a record containing the commit, a hash of the command, start and end times with offset, and exit code. The record SHALL NOT contain the command or its output, except that with `ci.post_output_tail: true` a fail or timeout record SHALL contain the last 40 output lines with the home directory replaced by `~`, the checkout path replaced by `<checkout>`, control characters removed, and a code fence longer than any backtick run in them. A non-boolean value SHALL exit 4. The full output SHALL stay in a local log. When the command was ended by a signal (its exit code is negative), the record SHALL say, on the exit-code line, that the check was ended by that signal, named, and did not end by itself; the result stays `fail`. A command that ended by itself SHALL NOT get that sentence.

#### Scenario: Output stays out by default

- **WHEN** the command prints a token and exits 1, without `ci.post_output_tail`
- **THEN** the record does not contain the token or the command, and the local log contains the token

#### Scenario: Failure output is normalized

- **WHEN** `ci.post_output_tail` is true and the command prints a path under the home directory and exits 1
- **THEN** the record shows that path starting with `~` and does not contain the home directory

#### Scenario: Another process ends the check

- **WHEN** the check's process group is sent SIGTERM from outside the gate
- **THEN** the gate exits 1 and the record's exit-code line says the check was ended by signal SIGTERM and did not end by itself

##### Example: the exit-code line

| How the command ended | Exit | Exit-code line |
| --------------------- | ---- | -------------- |
| `false` | 1 | `1`, no sentence about a signal |
| killed by SIGKILL | 1 | `-9`, and "ended by signal SIGKILL" |
| killed by SIGTERM from outside | 1 | `-15`, and "ended by signal SIGTERM" |

## ADDED Requirements

### Requirement: The gate names its check's process group

When the command starts, and not only when it has ended, the gate SHALL print one line `PGID=<id>` on stdout, where `<id>` is the process group id the command runs in, and SHALL write the same id to a file named `pgid` in the directory that holds the local log. A run in which no command starts (exit 3, 4 before the command, 10) SHALL NOT print `PGID=`. `idd-all` Phase 4.5 SHALL say that this id is the way to tell a session's own check from another session's.

#### Scenario: The id is available while the check runs

- **WHEN** the gate's command is still running
- **THEN** stdout already has `PGID=<id>`, `<id>` is the process group of the command's shell, and a `pgid` file in the gate's directory holds the same id

#### Scenario: Nothing ran

- **WHEN** no `ci.command` is configured
- **THEN** stdout has `RESULT=not-configured` and no `PGID=` line
