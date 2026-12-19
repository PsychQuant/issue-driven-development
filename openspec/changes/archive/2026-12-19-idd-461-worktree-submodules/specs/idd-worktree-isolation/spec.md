## MODIFIED Requirements

### Requirement: Worktree creation

The `idd-worktree.sh create <N>` helper SHALL create a git worktree at `.claude/worktrees/idd-<N>/` under the target repo root, checked out on a feature branch named `idd/<N>-<slug>`. The `slug` SHALL be taken from a `--slug` flag when given, otherwise derived from the issue title (lowercased, non-alphanumeric runs collapsed to `-`, trimmed, capped at 40 characters), otherwise the bare form `idd/<N>` when no title source is available. The helper SHALL print the absolute worktree path as the sole content of stdout so callers and the `--cwd` flag can consume it. The helper SHALL add `.claude/worktrees/` to the common Git directory's `info/exclude` using the canonical marker-delimited ignore writer, so linked worktrees share the local rule. It SHALL NOT modify the target repo's tracked `.gitignore`. A symlinked exclude file or info directory SHALL be refused with a warning; ignore-write failure SHALL warn and continue.

Re-invoking `create <N>` for a worktree that already exists SHALL print the existing path and exit 0 without creating a second worktree (idempotent).

When the worktree has a `.gitmodules`, the helper SHALL initialize every submodule without content, at any depth, with `git submodule update --init --recursive` and without a terminal prompt, both in a new worktree and in one that already exists; it SHALL NOT touch a submodule that has content. When that fails the helper SHALL exit 6, print nothing on stdout, and say on stderr that the submodules could not be initialized; a worktree and a branch made by that call SHALL be removed, and ones that existed before SHALL be kept. A submodule git skips because the configuration sets `update=none` is not a failure: the helper SHALL name it on stderr and exit 0. Without a `.gitmodules` the helper SHALL NOT run `git submodule`.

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
| none | `update=none` | 0 | the path | there; stderr names the submodule |
| none | no `.gitmodules` | 0 | the path | there; `git submodule` was not called |

### Requirement: Worktree cleanup

The `idd-worktree.sh cleanup <N>` helper SHALL remove the worktree at `.claude/worktrees/idd-<N>/`. When the worktree does not exist, cleanup SHALL exit 0 as a no-op (idempotent). When the worktree has uncommitted changes and `--force` is not given, cleanup SHALL refuse, exit 5, leave the worktree intact, and surface which worktree is dirty. Removing the worktree deletes the repositories of its submodules, which are below `modules/` in the worktree's own git directory, so without `--force` cleanup SHALL read every one of them, nested ones and ones the checked-out commit no longer has included, and SHALL refuse, exit 5 and name the submodule when one holds a commit that is on no remote branch and no tag (reachable from HEAD, a branch or the reflog), a stash, or uncommitted changes. A git command that fails during any of these checks, the status of the worktree itself included, SHALL likewise refuse with exit 5: its empty output is not "nothing there". Only when every check was made and found nothing SHALL the helper pass `--force` to git on its own, which git requires for a worktree that holds submodule repositories. With `--force`, cleanup SHALL remove the worktree regardless of uncommitted changes. Cleanup SHALL leave the feature branch intact (an associated PR may still be open or merged independently).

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

#### Scenario: A submodule commit that is nowhere else

- **GIVEN** a commit was made inside a submodule of `.claude/worktrees/idd-70/` and not pushed, and the worktree itself is clean
- **WHEN** `idd-worktree.sh cleanup 70` runs without `--force`
- **THEN** the helper exits 5, names the submodule, and the worktree still exists

#### Scenario: The repository of a submodule the commit no longer has

- **GIVEN** a commit was made inside a submodule and not pushed, and the worktree then moved to a commit without that submodule
- **WHEN** `idd-worktree.sh cleanup <N>` runs without `--force`
- **THEN** the helper exits 5 and the commit still exists

#### Scenario: A check cannot be made

- **WHEN** `git status` of the worktree, or `git rev-list`, `git stash list` or `git status` of one of its submodules, exits non-zero during cleanup without `--force`
- **THEN** the helper exits 5 and the worktree still exists

##### Example: what cleanup refuses without --force

| In the worktree | Exit | Worktree afterwards |
| --------------- | ---- | ------------------- |
| submodules, nothing that is only there | 0 | gone |
| a submodule on another commit than the one recorded | 5 | there |
| a submodule commit on no remote and no tag, recorded in the worktree's branch | 5 | there |
| the same, after the worktree moved to a commit without the submodule | 5 | there |
| a commit in a nested submodule that only its reflog has | 5 | there |
| `git status` of the worktree fails | 5 | there |
| `git rev-list`, `git stash list` or `git status` of a submodule fails | 5 | there |
