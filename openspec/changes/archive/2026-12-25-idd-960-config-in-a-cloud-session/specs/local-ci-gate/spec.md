## MODIFIED Requirements

### Requirement: The not-configured message names an old config file that holds a command

The gate SHALL NOT run a command from `.claude/issue-driven-dev.local.json` (the old config path). When the gate exits 3 and that path, at the root the config is read from, is a regular file reached through no symbolic link whose JSON holds a non-empty string at `ci.command`, the message on stderr SHALL name that file and say that the gate does not read it, and SHALL continue with one of these sentences (a closed list):

| `.claude/.idd/local.json` | What the message says to do |
| ------------------------- | --------------------------- |
| absent, and git does not track the old file | move the file with `migrate-idd-config.sh --apply <repository root>`, printed as a command with the root filled in |
| present (without `ci.command`) | copy the `ci` object into `.claude/.idd/local.json` by hand; the move tool is not offered, because it leaves both files alone |
| absent, and git tracks the old file (#960) | copy the whole old file to `.claude/.idd/local.json` by hand, because the other settings are then read from there too, and keep the copy out of git; the move tool is not offered, because it leaves a tracked file where it is |

The message SHALL NOT contain the old file's command. When the old path is absent, is a symbolic link, is not a regular file, does not parse, or holds no non-empty string at `ci.command`, the message SHALL NOT mention it. A config at the new path that sets `ci.command` SHALL be used as before, whatever the old path holds.

#### Scenario: Only the old path holds a command

- **WHEN** `.claude/issue-driven-dev.local.json` sets `ci.command`, git does not track it, and `.claude/.idd/local.json` does not exist
- **THEN** the gate exits 3, the command is not executed, and the message names the old file and prints the `migrate-idd-config.sh --apply` command for this repository

#### Scenario: The printed command moves the file

- **WHEN** that printed tool is run for the repository and the gate runs again
- **THEN** the gate runs the command from `.claude/.idd/local.json`

##### Example: old config path

| Old path | New path | Exit | Message names the old file | Offers |
| -------- | -------- | ---- | -------------------------- | ------ |
| `ci.command` set | absent | 3 | yes | the move command |
| `ci.command` set, tracked by git | absent | 3 | yes | copying by hand |
| `ci.command` set | present, no `ci.command` | 3 | yes | copying by hand |
| `ci.command` set | `ci.command` set | (the new command's result) | no | nothing |
| no `ci` object | absent | 3 | no | nothing |
| `ci.mode` only | absent | 3 | no | nothing |
| `ci.command` is `""` | absent | 3 | no | nothing |
| not JSON | absent | 3 | no | nothing |
| a symbolic link | absent | 3 | no | nothing |
