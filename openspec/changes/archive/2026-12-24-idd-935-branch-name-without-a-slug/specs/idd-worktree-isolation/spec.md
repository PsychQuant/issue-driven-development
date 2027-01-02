## MODIFIED Requirements

### Requirement: Worktree creation

The `idd-worktree.sh create <N>` helper SHALL create a git worktree at `.claude/worktrees/idd-<N>/` under the target repo root, checked out on a feature branch named `idd/<N>-<slug>`, or `idd/<N>` when the slug is empty. The `slug` SHALL be taken from a `--slug` flag when given, otherwise derived from the issue title (lowercased, non-alphanumeric runs collapsed to `-`, trimmed, capped at 40 characters), otherwise the bare form `idd/<N>` when no title source is available; a flag or a title without an ASCII letter or digit gives the bare form too. A title that is blank is no title source. A `--slug` that is given and blank, or without a value, is a usage error, since the value was lost on the way: `create` SHALL exit 2 and make nothing. The helper SHALL print the absolute worktree path as the sole content of stdout so callers and the `--cwd` flag can consume it. The helper SHALL add `.claude/worktrees/` to the common Git directory's `info/exclude` using the canonical marker-delimited ignore writer, so linked worktrees share the local rule. It SHALL NOT modify the target repo's tracked `.gitignore`. A symlinked exclude file or info directory SHALL be refused with a warning; ignore-write failure SHALL warn and continue.

Re-invoking `create <N>` for a worktree that already exists SHALL print the existing path and exit 0 without creating a second worktree (idempotent).

When the worktree has a `.gitmodules`, the helper SHALL initialize every submodule without content, at any depth, with `git submodule update --init --recursive` and without a terminal prompt, both in a new worktree and in one that already exists; it SHALL NOT touch a submodule that has content. A submodule whose folder, or a folder above it, is missing from a worktree that already exists counts as one without content, and the folders SHALL be made again. When that fails the helper SHALL exit 6, print nothing on stdout, and say on stderr that the submodules could not be initialized; a worktree and a branch made by that call SHALL be removed, and ones that existed before SHALL be kept. A submodule git skips because the configuration sets `update=none` is not a failure: the helper SHALL name it on stderr and exit 0. Without a `.gitmodules` the helper SHALL NOT run `git submodule`.

#### Scenario: Create a fresh worktree

- **WHEN** `idd-worktree.sh create 167` runs in a clean repo with no `.claude/worktrees/idd-167/`
- **THEN** a git worktree exists at `.claude/worktrees/idd-167/` on branch `idd/167-<slug>`
- **AND** `.claude/worktrees/` is ignored through the common Git directory's `info/exclude`, and tracked files remain unchanged
- **AND** stdout is exactly the absolute path of the new worktree

#### Scenario: The title has no slug

- **WHEN** `idd-worktree.sh create 205` runs and the title of #205 is `修正匯出時的錯誤`
- **THEN** the worktree is on branch `idd/205`

#### Scenario: A slug that is given and blank

- **WHEN** `idd-worktree.sh create 206 --slug ' '` runs
- **THEN** the helper exits 2, stdout is empty, and there is no worktree and no branch of #206

##### Example: what the slug is made from

| `--slug` | title of the issue | exit | branch |
| --- | --- | --- | --- |
| empty, spaces, or the last word without a value | any | 2 | none |
| `中文` | any | 0 | `idd/206` |
| not given | `修正匯出時的錯誤` | 0 | `idd/205` |
| not given | blank, or it cannot be read | 0 | `idd/207` |

#### Scenario: Idempotent re-create

- **GIVEN** `.claude/worktrees/idd-167/` already exists from a prior `create 167`
- **WHEN** `idd-worktree.sh create 167` runs again
- **THEN** the helper prints the existing worktree path and exits 0
- **AND** no second worktree or branch is created

#### Scenario: Branch already on a different worktree

- **GIVEN** a branch `idd/167-foo` is already checked out on a worktree at a different path
- **WHEN** `idd-worktree.sh create 167` runs
- **THEN** the helper exits 4 and names the conflicting worktree path

#### Scenario: A repository with a submodule builds in the worktree

- **GIVEN** the default branch has a submodule at `deps/lib`
- **WHEN** `idd-worktree.sh create 70` runs
- **THEN** the files of the submodule are in `.claude/worktrees/idd-70/deps/lib`

#### Scenario: A submodule cannot be fetched

- **GIVEN** the URL of the submodule does not answer
- **WHEN** `idd-worktree.sh create 74` runs
- **THEN** the helper exits 6, stdout is empty, and neither `.claude/worktrees/idd-74/` nor its branch exists

##### Example: submodules at create

| Worktree before the call | Submodule | Exit | stdout | Worktree afterwards |
| ------------------------ | --------- | ---- | ------ | ------------------- |
| none | can be fetched | 0 | the path | there, with the content |
| none | cannot be fetched | 6 | empty | none, and no branch from this call |
| there, submodule without content | can be fetched | 0 | the path | there, with the content |
| there, submodule without content | cannot be fetched | 6 | empty | there, unchanged |
| there, submodule on another commit | (has content) | 0 | the path | there, the submodule on the commit it was on |
| there, the submodule's folder missing | can be fetched | 0 | the path | there, with the content |
| none | `update=none` | 0 | the path | there; stderr names the submodule |
| none | no `.gitmodules` | 0 | the path | there; `git submodule` was not called |

### Requirement: idd-implement worktree-branch acceptance

`idd-implement` Phase 0.5 SHALL accept a pre-existing feature branch as the working branch when invoked with `--cwd` pointing at a worktree whose current branch is `idd/<N>` or matches `idd/<N>-*` for the issue number `<N>` being implemented. In that case it SHALL skip branch creation and the default-branch precondition, proceeding as if it were already on the expected feature branch. This acceptance SHALL be slug-agnostic — any slug after `idd/<N>-` qualifies.

#### Scenario: Implement on a helper-created worktree branch

- **GIVEN** a worktree on branch `idd/167-parallel-isolation` created by `idd-worktree.sh create 167`
- **WHEN** `idd-implement #167 --cwd .claude/worktrees/idd-167` runs
- **THEN** `idd-implement` accepts `idd/167-parallel-isolation` as the feature branch
- **AND** does not abort on the "must start from default branch" precondition

#### Scenario: Non-matching branch is not auto-accepted

- **GIVEN** a worktree on branch `idd/999-unrelated`
- **WHEN** `idd-implement #167 --cwd <that worktree>` runs
- **THEN** the branch is not accepted for issue 167 and Phase 0.5 follows its normal resolution

##### Example: the branch the folder is on

`/idd-implement #19` starts in the folder; origin's default branch is `main`.

| the folder is on | what the branch setup does |
| --- | --- |
| `idd/19-parallel-isolation`, a worktree `idd-worktree.sh` made | goes on there |
| `idd/19`, such a worktree without a slug | goes on there |
| `idd/999-unrelated`, `idd/190` or `idd/190-x` | stops, and the folder stays on it |
| a commit, on no branch | stops, and makes no branch |
| `main` | makes the branch of #19 |
