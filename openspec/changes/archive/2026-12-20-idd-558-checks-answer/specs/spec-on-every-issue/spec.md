## ADDED Requirements

### Requirement: A spec check ends with an answer

`spec-change.py archived` SHALL answer `error` (exit 2), with a reason that says so, when a path below the spec directory's `changes/` is not valid UTF-8; exit 1 is kept for `refuse`. Every git command that `spec-change.py` runs on the repository or on a submodule SHALL have a limit of 600 seconds. A command on the main repository that reaches it SHALL make the subcommand answer `error`, naming the limit; a submodule whose command reaches it SHALL count as one that could not be searched.

#### Scenario: an unattended run meets a tree with millions of paths

- **GIVEN** a head commit whose search takes hours
- **WHEN** the link check runs in an unattended run
- **THEN** it ends with `error` after the limit, and the run reports the reason

##### Example: input that ended a check without an answer

| input | answer |
| --- | --- |
| `archived`, and a directory below `changes/` whose name is not valid UTF-8 | `error`, exit 2, reason `… is not valid UTF-8` |
| a git command on the main repository that does not end | `error`, the reason says `did not end within` |
| a git command in a submodule that does not end | the submodule could not be searched |
