## ADDED Requirements

### Requirement: The check starts with default SIGINT and SIGQUIT

The gate SHALL start the command, and the submodule step before it, with the default action for SIGINT and SIGQUIT, whatever their disposition was when the gate itself started. The verdict for a commit and a command SHALL NOT depend on whether the gate was started in the foreground, as a background job of a shell without job control, or under a parent that ignores these signals. When either signal was ignored at the gate's start, the record SHALL have one line that names the signals that were ignored and says the check ran with the default action; when neither was ignored the record SHALL NOT have that line. These two signals are a closed list.

#### Scenario: The gate is a background job

- **WHEN** a script without job control starts the gate with `&` and the command traps SIGINT, sends it to itself and exits 0 from the trap
- **THEN** the gate exits 0 with `RESULT=pass`, as it does in the foreground

#### Scenario: The record says what was ignored

- **WHEN** the gate starts with SIGINT ignored and the command fails
- **THEN** the gate exits 1 and the record names SIGINT as ignored at the start and does not name SIGQUIT

##### Example: disposition at the gate's start

| SIGINT at start | SIGQUIT at start | Command | Exit | Record line on signals |
| --------------- | ---------------- | ------- | ---- | ---------------------- |
| default | default | traps each, sends each to itself | 0 | none |
| ignored | ignored | traps each, sends each to itself | 0 | names SIGINT, SIGQUIT |
| ignored (background job) | ignored (background job) | traps each, sends each to itself | 0 | names SIGINT, SIGQUIT |
| ignored | default | `false` | 1 | names SIGINT only |
