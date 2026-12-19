## MODIFIED Requirements

### Requirement: Worktree creation

The `idd-worktree.sh create <N>` helper SHALL create a git worktree at `.claude/worktrees/idd-<N>/` under the target repo root, checked out on a feature branch named `idd/<N>-<slug>`. The `slug` SHALL be taken from a `--slug` flag when given, otherwise derived from the issue title (lowercased, non-alphanumeric runs collapsed to `-`, trimmed, capped at 40 characters), otherwise the bare form `idd/<N>` when no title source is available. The helper SHALL print the absolute worktree path as the sole content of stdout so callers and the `--cwd` flag can consume it. The helper SHALL add `.claude/worktrees/` to the common Git directory's `info/exclude` using the canonical marker-delimited ignore writer, so linked worktrees share the local rule. It SHALL NOT modify the target repo's tracked `.gitignore`. A symlinked exclude file or info directory SHALL be refused with a warning; ignore-write failure SHALL warn and continue.

Re-invoking `create <N>` for a worktree that already exists SHALL print the existing path and exit 0 without creating a second worktree (idempotent).

When the worktree has a `.gitmodules`, the helper SHALL initialize every submodule without content, at any depth, with `git submodule update --init --recursive` and without a terminal prompt, both in a new worktree and in one that already exists; it SHALL NOT touch a submodule that has content. A submodule whose folder, or a folder above it, is missing from a worktree that already exists counts as one without content, and the folders SHALL be made again. When that fails the helper SHALL exit 6, print nothing on stdout, and say on stderr that the submodules could not be initialized; a worktree and a branch made by that call SHALL be removed, and ones that existed before SHALL be kept. A submodule git skips because the configuration sets `update=none` is not a failure: the helper SHALL name it on stderr and exit 0. Without a `.gitmodules` the helper SHALL NOT run `git submodule`.

#### Scenario: Create a fresh worktree

- **WHEN** `idd-worktree.sh create 167` runs in a clean repo with no `.claude/worktrees/idd-167/`
- **THEN** a git worktree exists at `.claude/worktrees/idd-167/` on branch `idd/167-<slug>`
- **AND** `.claude/worktrees/` is ignored through the common Git directory's `info/exclude`, and tracked files remain unchanged
- **AND** stdout is exactly the absolute path of the new worktree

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

### Requirement: Worktree cleanup

The `idd-worktree.sh cleanup <N>` helper SHALL remove the worktree at `.claude/worktrees/idd-<N>/`. When the worktree does not exist, cleanup SHALL exit 0 as a no-op (idempotent). When the worktree has uncommitted changes and `--force` is not given, cleanup SHALL refuse, exit 5, leave the worktree intact, and surface which worktree is dirty. When the worktree holds the repository of a submodule (its git directory has a `modules/` folder, or a submodule keeps its `.git` folder in its own place) and `--force` is not given, cleanup SHALL NOT remove it and SHALL NOT pass `--force` to git on its own judgement: it SHALL leave the worktree, print one line on stderr with the worktree's path, that it holds submodules, and the command that removes it once nothing in it is to be kept, and exit 7. This is checked before uncommitted changes, and exit 7 is not a failure. With `--force`, cleanup SHALL remove the worktree regardless of uncommitted changes. Cleanup SHALL leave the feature branch intact (an associated PR may still be open or merged independently).

#### Scenario: Clean worktree removed

- **GIVEN** `.claude/worktrees/idd-167/` exists with no uncommitted changes
- **WHEN** `idd-worktree.sh cleanup 167` runs
- **THEN** the worktree directory no longer exists
- **AND** the branch `idd/167-<slug>` still exists

#### Scenario: Dirty worktree refused without force

- **GIVEN** `.claude/worktrees/idd-167/` has uncommitted changes
- **WHEN** `idd-worktree.sh cleanup 167` runs without `--force`
- **THEN** the helper exits 5 and the worktree directory still exists

#### Scenario: Missing worktree is a no-op

- **WHEN** `idd-worktree.sh cleanup 999` runs and no `.claude/worktrees/idd-999/` exists
- **THEN** the helper exits 0 and makes no changes

#### Scenario: A worktree with submodules is left in place

- **GIVEN** `.claude/worktrees/idd-70/` has an initialized submodule and no changes
- **WHEN** `idd-worktree.sh cleanup 70` runs without `--force`
- **THEN** the helper exits 7, the worktree still exists, and stderr is one line with its path and the `--force` command

##### Example: what cleanup does with submodules

| In the worktree | `--force` | Exit | Worktree afterwards |
| --------------- | --------- | ---- | ------------------- |
| initialized submodules, nothing changed | no | 7 | there |
| a commit made in a submodule | no | 7 | there |
| submodules after `git submodule deinit` | no | 7 | there |
| a commit checked out that no longer has the submodule | no | 7 | there |
| a submodule with its `.git` folder in its own place | no | 7 | there |
| any of these | yes | 0 | gone |
| submodules that were never initialized | no | 0 | gone |

### Requirement: idd-close worktree garbage collection

After `idd-close` closes issue `#N`, it SHALL attempt to remove the worktree at `.claude/worktrees/idd-<N>/` by invoking `idd-worktree.sh cleanup <N>`. The garbage collection SHALL be best-effort: if the helper is absent or cleanup refuses (dirty worktree), `idd-close` SHALL surface a one-line warning and still complete the close. When cleanup leaves a worktree with submodules in place (exit 7), `idd-close` SHALL keep the helper's line in its output, SHALL NOT call it a failure, and SHALL complete the close. Worktree GC SHALL NOT block or fail the close.

#### Scenario: Worktree removed on close

- **GIVEN** issue 167 has a clean worktree at `.claude/worktrees/idd-167/`
- **WHEN** `idd-close #167` completes the close
- **THEN** `.claude/worktrees/idd-167/` no longer exists

#### Scenario: Dirty worktree does not block close

- **GIVEN** issue 167 has a worktree with uncommitted changes
- **WHEN** `idd-close #167` runs
- **THEN** the issue is closed
- **AND** a one-line warning notes the worktree was left in place for manual cleanup

#### Scenario: Worktree with submodules on close

- **GIVEN** issue 81 has a worktree with initialized submodules
- **WHEN** `idd-close #81` runs its cleanup step
- **THEN** the step ends with exit 0, shows the helper's line, and the worktree still exists

##### Example: the cleanup step of idd-close

| Cleanup exits | What the step prints | Exit of the step |
| ------------- | -------------------- | ---------------- |
| 7 | the helper's line, and no failure | 0 |
