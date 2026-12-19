## ADDED Requirements

### Requirement: The workflow engine is loaded from a copy the Workflow tool accepts

The Workflow tool loads a script only from the session's working directory. Before the canonical backend is called, the skill SHALL copy the engine, byte for byte, to a new file below `.claude/.idd/verify-engine/` in the session's working directory, or in the target clone when that is inside it, and SHALL pass the copy's path. The helper SHALL make sure git ignores the copy through the clone's `info/exclude` and SHALL make no copy that git would show, asked with the name the copy will have. After the engine ran, or failed, the copy SHALL be deleted. When no copy can be made, or the Workflow tool refuses the path, the backend is unavailable: the skill SHALL say so and use the manual fan-out.

#### Scenario: The folder cannot be ignored

- **GIVEN** a repository whose `.gitignore` re-includes the folder
- **WHEN** the helper is asked for a copy
- **THEN** it exits 3, makes no copy, and the manual fan-out runs

##### Example: where the engine copy goes

| Session directory and clone | Result |
| --- | --- |
| no `--cwd` | a copy in the session's directory, not shown by `git status` |
| a clone outside the session directory | a copy in the session's directory |
| a directory inside the session directory | a copy in that directory |
| a repository that re-includes the folder | exit 3, no copy |
| the engine file is not there | exit 2 |
