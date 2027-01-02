## ADDED Requirements

### Requirement: The helper keeps one block for each marker

`scripts/git-ignore-block.sh` SHALL put its patterns between the lines `# >>> <marker> >>>` and `# <<< <marker> <<<`, and the file SHALL hold one block for a marker however often the helper runs:

- there is no block of this marker yet: the block is appended at the end of the file;
- the block is there with the same lines: the file stays as it is, byte for byte;
- the block is there with other lines: it is removed, and the new one is appended at the end of the file. It does not take the place of the old one, which matters where a later line of the file decides.

Every line outside the block, and the block of every other marker, SHALL stay as it is. Only a last line without its newline is ended before the block is appended.

With `--direction exclude` the arguments SHALL be written as they are. With `--direction re-include` each argument is a path, and the block SHALL hold the lines for every folder on the way to it (`!a`, `a/*`, `!a/b`, `a/b/*`, `!a/b/c`), because git does not look for a file in a folder that is ignored.

#### Scenario: A block is written again

- **WHEN** the helper runs with a marker whose block is already in the file, with the same lines or with others
- **THEN** the file holds one block of that marker, with the lines of the last run, and every other line of the file

##### Example: the block between the user's lines

| File before | Block to write | File afterwards |
| --- | --- | --- |
| `# top`, the block with `.old/`, `*.log` | the same marker with `.new/` | `# top`, `*.log`, the block with `.new/` |
| the file of the row above | the same again | unchanged |
| the same file | another marker with `.more/` | the file, and the other block behind it |
| `# top`, the block with `.new/`, `*.log` without a newline | the same marker with `.new/` | unchanged |
| `*.log` without a newline | the marker with `.new/` | `*.log`, the block with `.new/` |

#### Scenario: A path below an ignored folder is re-included

- **WHEN** `.gitignore` ignores a folder and the helper re-includes a path below it
- **THEN** git sees the path again, and the other files of the folder stay ignored

##### Example: the chain of a nested path

- **GIVEN** a `.gitignore` with the line `.claude/`
- **WHEN** the helper runs with `--direction re-include .claude/.idd/issue-runs`
- **THEN** the block holds `!.claude`, `.claude/*`, `!.claude/.idd`, `.claude/.idd/*` and `!.claude/.idd/issue-runs`; `.claude/.idd/issue-runs/x.jsonl` is no longer ignored, and `.claude/other/y` still is

---
### Requirement: The carve-out for the run log is not offered in someone else's clone

When git ignores the run log `.claude/.idd/issue-runs/`, Stage 4.5 of `idd-issue` may offer to re-include it in the `.gitignore` of the repository. When the user picks that, the branch SHALL write the re-include block of that path through the helper, with the marker `IDD jsonl run-log carve-out (#55)`, and remove a line that is exactly `.claude/`. Afterwards the run log SHALL be trackable and every other file below `.claude/` SHALL still be ignored. A block of the format before #192, which is the line `# IDD multi-finding run log carve-out (idd-issue Stage 4.5, #55)` with the comments and patterns behind it, SHALL be removed first; the lines of the user around it SHALL stay.

In a clone of a repository the user may not write to, Stage 4.5 SHALL NOT offer this, whatever ignores the run log, because the file belongs to someone else: the two choices SHALL be to keep the run log on this machine and to stop (#193). The stage SHALL find out again whose clone it is in, because a variable of Step 0.5.E does not reach it. A permission it cannot read SHALL count as no write access; a login it cannot read counts as the user's own repository, as in the capability `third-party-target`.

Whether a run log may be committed at all is decided before this (capability `idd-issue-multi-finding-source`).

#### Scenario: The run log is ignored in the user's own repository

- **WHEN** the user picks the carve-out in a repository whose `.gitignore` ignores `.claude/`
- **THEN** the run log can be committed, and the other files below `.claude/` stay out

##### Example: the run log and its neighbours

- **GIVEN** a `.gitignore` with the one line `.claude/`
- **WHEN** the carve-out branch of Stage 4.5 runs
- **THEN** git does not ignore `.claude/.idd/issue-runs/x.jsonl`, it still ignores `.claude/other/y`, and the line `.claude/` is gone

#### Scenario: A block from before the helper

- **WHEN** the carve-out branch runs on a `.gitignore` with a block of the format before #192
- **THEN** that block is gone, the new one is there once, and the lines around it are still there

##### Example: the older block is replaced once

- **GIVEN** a `.gitignore` with `*.log`, `.claude/`, the older block, and a section with `build/` behind it
- **WHEN** the branch runs, and then runs a second time
- **THEN** after the first run the marker of the older block is gone, the new block is there once, and `*.log` and `build/` still count; the second run changes nothing

#### Scenario: The run log is ignored in someone else's clone

- **WHEN** git ignores the run log in a clone of a repository the user may not write to
- **THEN** the carve-out is not among the choices, and `.gitignore` stays as it is

##### Example: whose clone the gate is in

| Repository of `origin` | What GitHub says about the user | Someone else's clone |
| --- | --- | --- |
| another owner | permission `READ` | yes |
| another owner | the permission cannot be read | yes |
| another owner | the login cannot be read | no |
| an organization | permission `WRITE` | no |
| the user | permission `ADMIN` | no |

- **GIVEN** the clone of the row
- **WHEN** the detection of the gate runs, in bash and in `zsh -f`
- **THEN** it answers as the row says, and the choices that the skill names for someone else's clone are `Skip commit (local-only)` and `Abort`
