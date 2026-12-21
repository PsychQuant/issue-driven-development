## ADDED Requirements

### Requirement: The submodule step leaves the clone's git config as it found it

The temporary worktree shares the clone's git config, and `git submodule update --init` writes `submodule.<name>.url`, `submodule.<name>.active` and `submodule.<name>.update` into it and sets an existing `submodule.<name>.active` to `true`. Before the submodule step the gate SHALL read the `submodule.*` entries of the clone's own git config, and after the step it SHALL put back every key whose values are not what they were: a key the step added SHALL be removed, and a key the step changed SHALL get its earlier values. It SHALL do so on every exit path of a run that started the step. The paths are a closed list of six: the command passed, the command failed, the command timed out, the step failed, the step timed out, and the gate was stopped by SIGTERM or SIGHUP during the step or during the command. When the entries cannot be read before the step, the gate SHALL exit 4 without starting the step. When a key cannot be put back, the gate SHALL name it on stderr; the result of the run stands. A gate ended by SIGKILL puts nothing back.

#### Scenario: A submodule the clone never initialized

- **GIVEN** a clone whose git config has no `submodule.*` entry, and a commit with a submodule at `deps/lib`
- **WHEN** the gate runs on that commit and the command reads a file in `deps/lib`
- **THEN** the gate exits 0 and `git config --local --get-regexp '^submodule\.'` in the clone prints what it printed before the run

##### Example: the clone's submodule configuration after a run

| Clone before the run | Run | `submodule.*` in the clone's config afterwards |
| -------------------- | --- | ---------------------------------------------- |
| no entry | passes | no entry, and the config file is byte for byte what it was |
| no entry | the command fails | no entry |
| `submodule.deps/lib.active=false`, `.branch=mine` and a URL | passes | the same three values |
| no entry | the submodule cannot be fetched (exit 4) | no entry |
| no entry | the step times out after it wrote the entries (exit 4) | no entry |
| no entry | SIGTERM or SIGHUP while the command runs | no entry |
| no entry | SIGTERM or SIGHUP while the step runs | no entry |
