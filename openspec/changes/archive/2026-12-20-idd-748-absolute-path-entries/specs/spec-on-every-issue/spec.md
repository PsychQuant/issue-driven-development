## ADDED Requirements

### Requirement: The preflight takes no command from the repository

The preflight block of `references/spec-wrapper.md` step 1, its copy in `idd-all` Step 3b.0, and `scripts/spec-preflight-early.sh` SHALL take from PATH only the entries that start with `/`, before they run any command. An empty entry (also a leading or trailing colon) and a relative one name the current directory or a directory below it, which is the repository. The block SHALL work in bash and zsh, and SHALL NOT stop because such an entry is there.

#### Scenario: a PATH with a trailing colon

- **GIVEN** a repository that holds an executable `python3`, and a PATH that ends in a colon
- **WHEN** the preflight block runs in that repository
- **THEN** the repository's `python3` is not run, and the block prints the status

##### Example: PATH entries the preflight block does not use

| PATH, in a repository with its own `gh`, `python3`, `jq`, `swift`, `uname`, `bash` | run from the repository | the block prints |
| --- | --- | --- |
| begins with a colon | nothing | the status |
| holds `::` | nothing | the status |
| begins with `.` | nothing | the status |
| begins with `tools` | nothing | the status |
| ends with a colon | nothing | the status |
