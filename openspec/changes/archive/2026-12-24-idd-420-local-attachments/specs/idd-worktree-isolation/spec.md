## MODIFIED Requirements

### Requirement: Worktree cleanup

The `idd-worktree.sh cleanup <N>` helper SHALL remove the worktree at `.claude/worktrees/idd-<N>/`. When the worktree does not exist, cleanup SHALL exit 0 as a no-op (idempotent). When the worktree has uncommitted changes and `--force` is not given, cleanup SHALL refuse, exit 5, leave the worktree intact, and surface which worktree is dirty. When the worktree holds the repository of a submodule (its git directory has a `modules/` folder, or a submodule keeps its `.git` folder in its own place) and `--force` is not given, cleanup SHALL NOT remove it and SHALL NOT pass `--force` to git on its own judgement: it SHALL leave the worktree, print one line on stderr with the worktree's path, that it holds submodules, and the command that removes it once nothing in it is to be kept, and exit 7. This is checked before uncommitted changes, and exit 7 is not a failure. When the worktree holds files below a `.claude/.idd/attachments/` folder that git does not track, ignored or not, and `--force` is not given, cleanup SHALL NOT remove it: an attachment kept on this machine is ignored by git, which says nothing about it, and this can be its only copy. After the check for uncommitted changes it SHALL leave the worktree, name those files on stderr with the command that removes it, and exit 8, which is not a failure; a refusal with exit 5 or 7 SHALL name the files as well. With `--force`, cleanup SHALL remove the worktree regardless of uncommitted changes, submodules and such files. Cleanup SHALL leave the feature branch intact (an associated PR may still be open or merged independently).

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

#### Scenario: A worktree with an attachment kept on this machine is left in place

- **GIVEN** `.claude/worktrees/idd-91/` has no uncommitted changes and holds `.claude/.idd/attachments/issue-7/photo.jpg`, which git ignores
- **WHEN** `idd-worktree.sh cleanup 91` runs without `--force`
- **THEN** the helper exits 8, the photo is still there, and stderr names it and the `--force` command

##### Example: what cleanup does with kept attachments

| Below `.claude/.idd/attachments/`, at the top or in a subdirectory | The rest of the worktree | `--force` | Exit | Worktree afterwards |
| --- | --- | --- | --- | --- |
| a file that git ignores | clean | no | 8 | there |
| a file that git ignores | a changed file | no | 5, and the file is named | there |
| an untracked file, while `status.showUntrackedFiles` is `no` | clean | no | 8 | there |
| a file that git ignores | a changed file | yes | 0 | gone |
| nothing but a committed `_manifest.json` | clean | no | 0 | gone |

---
### Requirement: idd-close worktree garbage collection

After `idd-close` closes issue `#N`, it SHALL attempt to remove the worktree at `.claude/worktrees/idd-<N>/` by invoking `idd-worktree.sh cleanup <N>`. The garbage collection SHALL be best-effort: if the helper is absent or cleanup refuses (dirty worktree), `idd-close` SHALL surface a one-line warning and still complete the close. When cleanup leaves a worktree in place because of submodules (exit 7) or of attachments that git does not track (exit 8), `idd-close` SHALL keep what the helper printed in its output, SHALL NOT call it a failure, SHALL NOT pass `--force` by itself, and SHALL complete the close. Worktree GC SHALL NOT block or fail the close.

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
| 8 | the helper's lines with the files, and no failure | 0 |
