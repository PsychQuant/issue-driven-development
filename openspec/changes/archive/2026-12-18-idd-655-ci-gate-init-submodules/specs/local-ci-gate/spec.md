## MODIFIED Requirements

### Requirement: The command runs from a clean checkout of the named commit

The gate SHALL run the command in a detached worktree of the given commit and SHALL remove that worktree on every exit path. A commit that does not exist locally SHALL exit 4. When the checkout of the commit has a `.gitmodules`, the gate SHALL run `git submodule update --init --recursive` in that worktree before the command, in its own process group, without a terminal prompt and within `ci.timeout_seconds`; when that step fails or times out the gate SHALL exit 4 without running the command, print `LOG=<file>` for the step's output, and SHALL NOT report `fail`. When the checkout has no `.gitmodules` the gate SHALL NOT run `git submodule` at all. The submodule content is what the commit records, not what the clone's own submodule directories hold.

#### Scenario: Uncommitted files stay out

- **WHEN** the clone has an uncommitted file and the gate runs on HEAD
- **THEN** that file is absent from the directory the command runs in

#### Scenario: Worktree is removed after failure

- **WHEN** the command exits non-zero
- **THEN** the gate exits 1 and `git worktree list` no longer shows the temporary worktree

#### Scenario: The commit builds against a submodule

- **WHEN** the commit has a submodule at `deps/lib` and the command tests for a file inside it
- **THEN** the gate exits 0, and the temporary worktree and its record are gone afterwards

#### Scenario: A submodule cannot be fetched

- **WHEN** the commit has a submodule whose URL does not answer
- **THEN** the gate exits 4 with `RESULT=error`, the command is not executed, and the message says the submodules could not be initialized

##### Example: submodules in the checkout

| Commit | Submodule fetch | Exit | RESULT | Command ran |
| ------ | --------------- | ---- | ------ | ----------- |
| no `.gitmodules` | (not attempted) | 0 | pass | yes |
| a submodule, the command reads a file in it | succeeds | 0 | pass | yes |
| a submodule that holds a submodule | succeeds | 0 | pass | yes |
| a submodule | fails | 4 | error | no |
