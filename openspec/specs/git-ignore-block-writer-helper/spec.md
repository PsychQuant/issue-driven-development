# git-ignore-block-writer-helper Specification

## Purpose

Defines `scripts/git-ignore-block.sh`, the shared writer of marker-delimited blocks in git ignore files (`<git-dir>/info/exclude` and `.gitignore`): which targets it accepts, that it never writes through a symlink or to a path git runs, and its exit codes.

## Requirements

### Requirement: The ignore-block helper SHALL write only to a checked ignore file and never through a symlink

`scripts/git-ignore-block.sh` SHALL refuse with exit code 2, writing and creating nothing, when any of the following holds. The list is closed and SHALL NOT be extended by analogy:

- (a) the target holds a control character, starts with `-`, or ends with `/`;
- (b) the target is a symlink, whether or not the file it names exists;
- (c) the target exists and is not a regular file;
- (d) the target's base name is neither `.gitignore` nor `exclude`;
- (e) for an `exclude` target: its parent is not named `info`, the directory above `info` is not a directory, `git --git-dir=<that directory> rev-parse --git-dir` fails, or `info` is a symlink;
- (f) for a `.gitignore` target: its parent directory does not exist, or `git -C <parent> rev-parse --is-inside-work-tree` does not print `true` (a directory inside a git dir prints `false`; a parent that is a symlink is followed, so a directory linked into `.git/` is refused).

Before these checks the helper SHALL unset `GIT_DIR`, `GIT_WORK_TREE` and `GIT_COMMON_DIR`, so only the target path decides. The helper SHALL create no directory other than a missing `<git-dir>/info`, which it creates one level, after the checks in (e) pass.

#### Scenario: A symlinked target is refused

- **WHEN** the target `.git/info/exclude` or `.gitignore` is a symlink, including one to an executable hook or a dangling one
- **THEN** the helper SHALL exit 2, the file the link names SHALL be unchanged, and a dangling link's target SHALL NOT be created

##### Example: the Stage 4.5 carve-out call on a .gitignore linked to a hook

- **GIVEN** a repository whose `.gitignore` is a symlink to `.git/hooks/pre-commit`, an executable hook
- **WHEN** Stage 4.5 runs the helper with `--target .gitignore --direction re-include .claude/.idd/issue-runs`
- **THEN** the helper exits 2, the hook's content is byte for byte the same, and Stage 4.5 falls back to skip-commit

#### Scenario: A symlinked info directory is refused

- **WHEN** `<git-dir>/info` is a symlink to `<git-dir>/hooks` and the target is `<git-dir>/info/exclude`
- **THEN** the helper SHALL exit 2 and `<git-dir>/hooks/exclude` SHALL NOT be created

#### Scenario: A .gitignore outside a work tree is refused

- **WHEN** the target is a `.gitignore` in a directory outside every work tree, in a git dir, or in a directory that does not exist
- **THEN** the helper SHALL exit 2 and SHALL create neither the file nor any directory

##### Example: refused and accepted .gitignore targets

- **GIVEN** a repository `R` and a directory `N` that is in no repository
- **WHEN** the target is `N/.gitignore`, `N/a/b/.gitignore`, `R/.git/.gitignore`, `R/sub/.gitignore` with no `R/sub`, `R/hk/.gitignore` with `hk -> .git/hooks`, or `N/.gitignore` with `GIT_DIR=R/.git` (and `GIT_WORK_TREE=N`) in the environment
- **THEN** the helper exits 2 for each and creates nothing; with `R/sub` created first, `R/sub/.gitignore` is written and exits 0

#### Scenario: The caller's git environment does not pass a non-repository

- **WHEN** `GIT_COMMON_DIR` names a real git dir and the target is `info/exclude` under a directory that holds only a `HEAD` file
- **THEN** the helper SHALL exit 2 and SHALL NOT write the file


<!-- @trace
source: idd-447-ignore-block-symlinks
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/git-ignore-block.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/git-ignore-block/test.sh
  - plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh
-->

---
### Requirement: The ignore-block helper SHALL exit 1 when a write fails

The helper's exit codes SHALL be: 0 when the block is written or already in place; 2 for a usage error, a refused target (nothing written), or a target that holds the block's BEGIN line without its END line (the file is left unchanged); and 1 when a write fails after the checks pass. A write fails, under this rule, in exactly these steps, and the list SHALL NOT be extended by analogy: creating a missing `<git-dir>/info`; `touch` of the target; reading the target to look for the block (a `grep` exit code of 2); creating the temp file for a replacement; writing the temp file; moving it over the target; appending the separator line; appending the block. Each SHALL print a message naming the target. The helper SHALL also exit 0 for a successful write when run with `bash -e`, as `scripts/lib/runtime-ignore.sh` runs it.

#### Scenario: A failed write is not reported as success

- **WHEN** `<git-dir>/info` cannot be created because a file is there, the target is a read-only `.gitignore`, the `.gitignore` cannot be created in a read-only directory, or a replacement's temp file cannot be created
- **THEN** the helper SHALL exit 1 and SHALL leave the existing file as it was

##### Example: a file stands where info/ would be created

- **GIVEN** a repository whose `.git/info` was removed and replaced by a regular file holding `not a directory`
- **WHEN** the helper runs with `--target .git/info/exclude --direction exclude .x`
- **THEN** it exits 1, and the file at `.git/info` still holds `not a directory`

#### Scenario: Success under bash -e

- **WHEN** the helper runs with `bash -e` for a first write, a re-run with the same block, and a replacement of the block
- **THEN** each run SHALL exit 0 and the file SHALL hold exactly one block

<!-- @trace
source: idd-447-ignore-block-symlinks
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/git-ignore-block.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/git-ignore-block/test.sh
  - plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh
-->

---
### Requirement: The carve-out branch of Stage 4.5 writes through no symlink

Before the add-exception branch of `idd-issue` Stage 4.5 writes anything, it SHALL check whether `.gitignore` is a symlink. When it is, the branch SHALL write nothing, SHALL say why in one line on stderr, and SHALL fall back to `skip-commit`, as it does when `git-ignore-block.sh` refuses. A rewrite of `.gitignore` in the branch SHALL go through a new scratch file made by `mktemp` beside it, never a fixed name, that is renamed over `.gitignore` only when it is complete, and SHALL keep the mode of `.gitignore`. When a rewrite fails, `.gitignore` SHALL keep its whole text, the scratch file SHALL be removed, and the branch SHALL say so and fall back to `skip-commit`; when the rewrite before the helper failed, the helper SHALL NOT run.

#### Scenario: A dangling symlink

- **GIVEN** a `.gitignore` that is a symlink to `.git/hooks/post-checkout`, which does not exist
- **WHEN** the branch runs
- **THEN** the hook is not created and the decision is `skip-commit`

##### Example: the writes of the Stage 4.5 branch itself

| Work tree, in bash and in `zsh -f` | Result |
| --- | --- |
| `.gitignore` is a dangling symlink to a hook | skip-commit; the hook is not created; the link is unchanged; one line on stderr |
| `.gitignore.tmp` is a symlink to a hook, `.gitignore` has a bare `.claude/` | the carve-out is written; the hook is unchanged; `.gitignore` is a regular file with the mode it had |
| the same, with a block of the format before #192 | the same |

##### Example: a rewrite of .gitignore that fails

| Rewrite that fails, in bash and in `zsh -f` | Decision | `.gitignore` |
| --- | --- | --- |
| the removal of a block of the format before #192 | `skip-commit` | unchanged |
| the removal of the bare `.claude/` line | `skip-commit` | whole, with the carve-out |

<!-- @trace
source: idd-814-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/issue-body.py
  - plugins/issue-driven-dev/scripts/lib/diagnosis.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/issue-body/test.sh
  - plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh
  - plugins/issue-driven-dev/scripts/tests/manifest-append-callers/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
  - plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh
  - plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/check.py
-->

---
### Requirement: The helper keeps one block for each marker

`scripts/git-ignore-block.sh` SHALL put its patterns between the lines `# >>> <marker> >>>` and `# <<< <marker> <<<`, and the file SHALL hold one block for a marker however often the helper runs:

- there is no block of this marker yet: the block is appended at the end of the file;
- the block is there with the same lines: the file stays as it is, byte for byte;
- the block is there with other lines: it is removed, and the new one is appended at the end of the file. It does not take the place of the old one, which matters where a later line of the file decides.

Every line outside the block, and the block of every other marker, SHALL stay as it is. Only a last line without its newline is ended before the block is appended.

This holds for a file with LF line ends in which the text of these two lines stands in no other line, and every first line has its own last line before the next first line. For another file it is not promised, a known limit: with CRLF line ends a second block can be added, and behind a first line without a last line of its own, the lines up to the next last line, or to the end of the file, can be lost. When that happens, the helper exits 0 all the same.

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

- **WHEN** a line such as `.claude/` in `.gitignore` ignores a folder, and the helper writes the re-include block of a path below it behind that line
- **THEN** git sees the path again, and the other files of the folder stay ignored

##### Example: the chain of a nested path

- **GIVEN** a `.gitignore` with the line `.claude/`
- **WHEN** the helper runs with `--direction re-include .claude/.idd/issue-runs`
- **THEN** the block holds `!.claude`, `.claude/*`, `!.claude/.idd`, `.claude/.idd/*` and `!.claude/.idd/issue-runs`; `.claude/.idd/issue-runs/x.jsonl` is no longer ignored, and `.claude/other/y` still is

---
### Requirement: The carve-out for the run log is not offered in someone else's clone

When git ignores the run log `.claude/.idd/issue-runs/`, Stage 4.5 of `idd-issue` may offer to re-include it in the `.gitignore` of the folder the skill runs in. When the user picks that, the branch SHALL write the re-include block of that path through the helper, with the marker `IDD jsonl run-log carve-out (#55)`, and remove every line of that file that is exactly `.claude/` or `.claude`. A block of the format before #192, which is the line `# IDD multi-finding run log carve-out (idd-issue Stage 4.5, #55)` with the comments and patterns behind it, SHALL be removed first; the other lines of the user SHALL stay. Below the top of the repository that is another file than the `.gitignore` at the top, which then stays as it is, a known limit; the next two paragraphs are about a run at the top.

Afterwards git SHALL see the run log when all that ignored it was a rule for a folder above it, such as `.claude/`, that stands before the block in `.gitignore`, or in `info/exclude` or the user's global ignore file, which count less than `.gitignore`. A rule that matches the file itself (`*.jsonl`, `.claude/**`) still ignores it, and so does a rule such as `.claude/.idd/` that stands behind a block that is already up to date. The branch does not look whether it worked and reports success there too, a known limit.

Every other new file below the `.claude/` at the top is ignored afterwards, by the lines `.claude/*` and `.claude/.idd/*` of the block, unless a rule of the user that counts more says otherwise. Where the whole folder was ignored before, that changes nothing; where only a part of it was, a new skill or rule that git saw before is now ignored, which is also a known limit. A `.claude/` in a folder further down is the other way round, a known limit too: a rule `.claude/` or `.claude` ignored it as well, the line `!.claude` of the block re-includes it, and git then sees its files, a `settings.local.json` among them, unless another rule ignores them.

In a clone of a repository the user may not write to, Stage 4.5 SHALL NOT offer this, whatever ignores the run log, because the file belongs to someone else: the two choices SHALL be to keep the run log on this machine and to stop (#193). The stage SHALL find out again whose clone it is in, because a variable of Step 0.5.E does not reach it. A permission it cannot read SHALL count as no write access; a login it cannot read counts as in the capability `third-party-target`: as the user's own repository without a connection, and as a login that is not the owner after an HTTP error.

Whether a run log may be committed at all is decided before this (capability `idd-issue-multi-finding-source`).

#### Scenario: The run log is ignored in the user's own repository

- **WHEN** the user picks the carve-out at the top of a repository in which only the line `.claude/` of `.gitignore` ignores the run log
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
- **THEN** that block is gone, the new one is there once, and every other line is still there except `.claude/` and `.claude`

##### Example: the older block is replaced once

- **GIVEN** a `.gitignore` with `*.log`, `.claude/`, the older block, and a section with `build/` behind it
- **WHEN** the branch runs, and then runs a second time
- **THEN** after the first run the marker of the older block is gone, the new block is there once, and `*.log` and `build/` still count; the second run changes nothing

#### Scenario: The run log is ignored in someone else's clone

- **WHEN** git ignores the run log in a clone of a repository the user may not write to, and the login of the user is known
- **THEN** the carve-out is not among the choices, and `.gitignore` stays as it is

##### Example: whose clone the gate is in

| Repository of `origin` | What GitHub says about the user | Someone else's clone |
| --- | --- | --- |
| another owner | permission `READ` | yes |
| another owner | the permission cannot be read | yes |
| another owner | permission `READ`, and no connection for the login | no |
| another owner | permission `READ`, and an HTTP error for the login | yes |
| an organization | permission `WRITE`, `MAINTAIN` or `ADMIN` | no |
| the user | permission `ADMIN` | no |
| the user | an HTTP error for the login, and the permission cannot be read | yes |

- **GIVEN** the clone of the row
- **WHEN** the detection of the gate runs, in bash and in `zsh -f`
- **THEN** it answers as the row says, and the choices that the skill names for someone else's clone are `Skip commit (local-only)` and `Abort`
