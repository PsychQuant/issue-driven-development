## MODIFIED Requirements

### Requirement: The carve-out for the run log is not offered in someone else's clone

When git ignores the run log `.claude/.idd/issue-runs/`, Stage 4.5 of `idd-issue` may offer to re-include it in the `.gitignore` of the folder the skill runs in. When the user picks that, the branch SHALL write the re-include block of that path through the helper, with the marker `IDD jsonl run-log carve-out (#55)`, and remove every line of that file that is exactly `.claude/` or `.claude`. A block of the format before #192, which is the line `# IDD multi-finding run log carve-out (idd-issue Stage 4.5, #55)` with the comments and patterns behind it, SHALL be removed first; the other lines of the user SHALL stay. Below the top of the repository that is another file than the `.gitignore` at the top, which then stays as it is, a known limit; the next two paragraphs are about a run at the top.

Afterwards git SHALL see the run log when all that ignored it was a rule for a folder above it, such as `.claude/`, that stands before the block in `.gitignore`, or in `info/exclude` or the user's global ignore file, which count less than `.gitignore`. A rule that matches the file itself (`*.jsonl`, `.claude/**`) still ignores it, and so does a rule such as `.claude/.idd/` that stands behind a block that is already up to date. The branch does not look whether it worked and reports success there too, a known limit.

Every other new file below the `.claude/` at the top is ignored afterwards, by the line `.claude/*` of the block, unless a later rule of the user says otherwise. Where the whole folder was ignored before, that changes nothing; where only a part of it was, a new skill or rule that git saw before is now ignored, which is also a known limit. A `.claude/` in a folder further down is the other way round, a known limit too: a rule `.claude/` or `.claude` ignored it as well, the line `!.claude` of the block re-includes it, and git then sees its files, a `settings.local.json` among them, unless another rule ignores them.

In a clone of a repository the user may not write to, Stage 4.5 SHALL NOT offer this, whatever ignores the run log, because the file belongs to someone else: the two choices SHALL be to keep the run log on this machine and to stop (#193). The stage SHALL find out again whose clone it is in, because a variable of Step 0.5.E does not reach it. A permission it cannot read SHALL count as no write access; a login it cannot read counts as in the capability `third-party-target`: as the user's own repository without a connection, and as a login that is not the owner after an HTTP error.

Whether a run log may be committed at all is decided before this (capability `idd-issue-multi-finding-source`).

#### Scenario: The run log is ignored in the user's own repository

- **WHEN** the user picks the carve-out in a repository whose `.gitignore` ignores `.claude/`
- **THEN** the run log can be committed, and the other files below the `.claude/` at the top stay out

##### Example: the run log and its neighbours

| What ignores the run log | `.claude/skills/new/SKILL.md` before | `pkg/a/.claude/settings.local.json` before | The run log afterwards |
| --- | --- | --- | --- |
| `.claude/` in `.gitignore` | ignored | ignored | seen by git |
| `.claude` in `.gitignore` | ignored | ignored | seen by git |
| `.claude/` in `.git/info/exclude` | ignored | ignored | seen by git |
| `.claude/.idd/` in `.gitignore` | seen by git | seen by git | seen by git |
| `*.jsonl` in `.gitignore` | seen by git | seen by git | ignored |
| `.claude/**` in `.gitignore` | ignored | seen by git | ignored |
| `.claude/.idd/` in `.gitignore`, behind the block | ignored | seen by git | ignored |

- **GIVEN** a repository with the one rule of the row, and in the last row the block of an earlier run before it
- **WHEN** the carve-out branch of Stage 4.5 runs at the top of it
- **THEN** the run log is as the row says, `.claude/skills/new/SKILL.md` is ignored, git sees `pkg/a/.claude/settings.local.json`, `.gitignore` has no line `.claude/` or `.claude`, and the decision is still `add-exception`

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
| another owner | permission `READ`, and no connection for the login | no |
| another owner | permission `READ`, and an HTTP error for the login | yes |
| an organization | permission `WRITE` | no |
| the user | permission `ADMIN` | no |
| the user | an HTTP error for the login, and the permission cannot be read | yes |

- **GIVEN** the clone of the row
- **WHEN** the detection of the gate runs, in bash and in `zsh -f`
- **THEN** it answers as the row says, and the choices that the skill names for someone else's clone are `Skip commit (local-only)` and `Abort`
