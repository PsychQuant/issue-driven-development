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