## ADDED Requirements

### Requirement: The not-configured message names the template

When the gate exits 3 and `.claude/.idd/local.json.example` at the root the config is read from is a regular file that is not a symbolic link, the message on stderr SHALL also say that this file can be copied to `.claude/.idd/local.json`. In every other case (the file is absent, is a symbolic link, or is not a regular file) the message SHALL be the one without that sentence. This is a closed list; no other file name is looked for and no configuration field names a template. The gate SHALL NOT read the template's content and SHALL NOT take a command from it.

#### Scenario: A new clone with a template and no config

- **WHEN** the repository has `.claude/.idd/local.json.example` and no `.claude/.idd/local.json`
- **THEN** the gate exits 3, runs nothing, and its message names `.claude/.idd/local.json.example` as the file to copy

#### Scenario: No template

- **WHEN** the repository has neither file
- **THEN** the gate exits 3 and its message does not mention a template

##### Example: what the message says

| `.claude/.idd/local.json.example` | Exit | Message names the template |
| --------------------------------- | ---- | -------------------------- |
| a regular file | 3 | yes |
| a regular file holding `ci.command`, and no config | 3 | yes, and the command is not run |
| absent | 3 | no |
| a symbolic link | 3 | no |
| a directory | 3 | no |
