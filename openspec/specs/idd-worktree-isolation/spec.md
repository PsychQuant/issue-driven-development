# idd-worktree-isolation Specification

## Purpose

Defines the **managed git-worktree lifecycle** (`scripts/idd-worktree.sh`) that isolates concurrent `/idd` sessions so they never share one working tree. Governs: issue-keyed worktrees under `.claude/worktrees/idd-<N>/` (gitignored) with create / cleanup / list, per-issue PR convergence, `idd-implement` slug-agnostic worktree-branch acceptance, `idd-close` worktree garbage collection, and the staging-isolation guarantee that prevents the silent-WIP-loss path (#941↔#942) where a shared tree's index is yanked by a parallel session.

## Requirements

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


<!-- @trace
source: idd-461-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/idd-worktree.sh
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/references/worktree-isolation.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh
  - plugins/issue-driven-dev/scripts/tests/edit-run/test.sh
-->

---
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


<!-- @trace
source: idd-461-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/idd-worktree.sh
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/references/worktree-isolation.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh
  - plugins/issue-driven-dev/scripts/tests/edit-run/test.sh
-->

---
### Requirement: Worktree listing

The `idd-worktree.sh list` helper SHALL print one line per existing IDD worktree (those under `.claude/worktrees/idd-*`), each line containing the issue number, the branch name, and the worktree path. When no IDD worktrees exist, it SHALL print nothing and exit 0.

#### Scenario: List active worktrees

- **GIVEN** worktrees exist for issues 12 and 34
- **WHEN** `idd-worktree.sh list` runs
- **THEN** stdout contains a line for issue 12 and a line for issue 34, each naming the branch and path

---
### Requirement: Per-issue PR convergence

Parallel IDD pipelines SHALL converge as N independent feature branches producing N pull requests — one branch and one PR per issue. The worktree-isolation convention SHALL NOT merge multiple worktree branches into a single shared cluster branch. Work that must land as a single clustered PR SHALL be done one issue after the other on one branch: by the chain of `/idd-all`, or by cluster-PR mode of `idd-implement`.

#### Scenario: Two parallel issues yield two PRs

- **GIVEN** issue 12 runs in `.claude/worktrees/idd-12/` and issue 34 runs in `.claude/worktrees/idd-34/`
- **WHEN** each pipeline reaches its PR step
- **THEN** two independent PRs are opened, one per issue, with no merge-back into a shared branch

No executable check: a convention for the sessions that run the pipelines; no program sees both of them.

---
### Requirement: Every working folder of a repository can be listed

`scripts/idd-workdirs.py list --repo-root <dir>` SHALL print one tab-separated line for every linked worktree of the repository that holds `<dir>` (every entry of `git worktree list` but the main folder, whatever its name and wherever it is) and for every folder directly under `<main folder>/.claude/worktrees/` that has a git directory of its own, and for the clone of an issue that `idd-clone.py create --dir` put elsewhere. The main folder itself and a folder without a git entry SHALL NOT be listed. `<dir>` MAY be the main folder or any linked worktree; the answer SHALL be about the same repository.

The fields of a line SHALL be, in this order (a closed list): the kind (`worktree`, `clone` for `clone-<N>` and for a clone at a given place, `rest` for `rest-<N>`, `other-clone`); the path; the branch, or `(detached HEAD <commit>)`; `pr=`; `changes=<entries of git status that are not untracked files>+<untracked files git does not ignore>`; for a worktree `loose=<commits reachable from HEAD that no branch, tag or remote-tracking ref reaches>`, for a clone `unpushed=<commits reachable from HEAD or a local branch that no remote-tracking ref reaches>`; `own-log=<commits only the worktree's own records reach>` (`-` for a clone); and notes. A folder on a detached HEAD SHALL carry the note `DETACHED`, and when its `loose` count is not 0 the note SHALL say that removing the folder leaves those commits without a name. A worktree whose folder is gone SHALL be listed with the branch git recorded and the note `folder-missing`. A number that could not be read SHALL be printed as `?` and never as 0.

The `own-log` count SHALL be of the commits that the HEAD reflog of the worktree, its `ORIG_HEAD`, its `FETCH_HEAD` or the refs git keeps for that one worktree reach, and that nothing else reaches: no shared ref, not HEAD of the worktree (that is `loose`), and no shared reflog (of a branch or another ref, or of HEAD of the main folder). A reflog reaches the commits of both columns of its entries, the id moved from and the id moved to. `git worktree remove` deletes those records with the folder, so when the count is not 0 the note SHALL say so. It is kept apart from `loose`: most of these commits are versions from before an amend or a rebase. When the reflogs are kept in another storage than files, the count SHALL be `?`.

The pull requests SHALL be read with one `gh pr list` for all folders, and not at all when no folder is on a branch or `--no-pr` is given. `pr=` SHALL be `#<n>` and the state in lower case, with an open pull request shown before a merged one and a merged one before a closed one, and ` (+k more)` when the branch has several; `none` when the list was read whole and holds none for the branch; `unknown` when `gh` did not answer, was not asked, printed something that cannot be read, or returned as many entries as it was asked for and the branch is not among them; `-` for a folder on no branch. A pull request from a fork SHALL NOT count for a branch of the same name. A standalone clone whose `origin` names another repository than the one the list was read from (the main folder's `origin`, or `--gh-repo`), or whose `origin` cannot be read or is not a URL or a local path, SHALL get `unknown`: the pull requests of one repository do not answer for a branch of another. `unknown` SHALL never be printed as `none`, and a line on stderr that begins with `note:` SHALL say why.

The command SHALL only read: it SHALL NOT fetch, change a ref or remove a folder, and SHALL have no subcommand or option that removes. It SHALL exit 0 when it listed (also when there is nothing to list), 2 on a usage error and 3 when `<dir>` is not inside a git working tree.

#### Scenario: worktrees under other names and in other places

- **GIVEN** a repository with linked worktrees `.claude/worktrees/idd-12`, `.claude/worktrees/chain-lane1` and one in a folder outside the repository
- **WHEN** `idd-workdirs.py list` runs
- **THEN** it prints one line for each of the three

#### Scenario: a detached HEAD with a commit of its own

- **GIVEN** a linked worktree on a detached HEAD with one commit that no branch or tag reaches
- **WHEN** `idd-workdirs.py list` runs
- **THEN** its line says `(detached HEAD …)`, `loose=1`, and carries the note `DETACHED`

##### Example: what the list of working folders says

| Folder | kind | branch | `pr=` | `changes=` | last number | notes hold |
| --- | --- | --- | --- | --- | --- | --- |
| `.claude/worktrees/idd-12` on `idd/12-x`, clean, a merged pull request #40 | `worktree` | `idd/12-x` | `#40 merged` | `0+0` | `loose=0` | — |
| `.claude/worktrees/chain-lane1`: one changed file, two untracked files, one ignored file; pull requests #41 open and #39 closed | `worktree` | `chain/lane1` | `#41 open (+1 more)` | `1+2` | `loose=0` | — |
| a worktree outside the repository on `feature/outside`; only a fork has a pull request from a branch of that name | `worktree` | `feature/outside` | `none` | `0+0` | `loose=0` | — |
| a worktree on a detached HEAD with one commit of its own | `worktree` | `(detached HEAD …)` | `-` | `0+0` | `loose=1` | `DETACHED`, `1 commit(s) on no branch or tag` |
| a worktree on a detached HEAD at a commit `main` has | `worktree` | `(detached HEAD …)` | `-` | `0+0` | `loose=0` | `DETACHED` |
| a worktree whose folder was deleted | `worktree` | the recorded branch | — | `?+?` | `loose=?` | `folder-missing` |
| `clone-7` made by `idd-clone.py`, with one stash | `clone` | `main` | — | `0+0` | `unpushed=0` | `stashes=1` |
| `rest-9` with one commit that was not pushed | `rest` | `main` | — | `0+0` | `unpushed=1` | — |
| a clone named `scratch` | `other-clone` | `main` | — | `0+0` | `unpushed=0` | — |
| a clone that `create --dir` put outside the repository, or in a linked worktree | `clone` | `main` | — | `0+0` | `unpushed=0` | — |
| the main folder; a plain folder under `.claude/worktrees` | not listed | | | | | |

##### Example: when the pull requests cannot be read

| `gh pr list` | `--no-pr` | `pr=` of a folder on a branch | `gh` asked | stderr |
| --- | --- | --- | --- | --- |
| fails | no | `unknown` | once | a `note:` line |
| not asked | yes | `unknown` | 0 times | a `note:` line |
| returns 1000 entries, none for the branch | no | `unknown` | once | a `note:` line that the list stopped |
| prints something that is not JSON | no | `unknown` | once | a `note:` line |
| returns an empty list | no | `none` | once | — |

##### Example: commits only a worktree's own records reach

| Folder | `loose=` | `own-log=` |
| --- | --- | --- |
| a worktree in which nothing was reset | `0` | `0` |
| a detached HEAD with one commit, then `git reset --hard HEAD~1` | `0` | `1`, and the note says that removing the worktree deletes that reflog |
| a worktree on a branch whose commit was amended (the branch's reflog has the old one) | `0` | `0` |
| the second one, after the reflog entry that made the commit expired and the entry that left it stayed | `0` | `1` |
| the third one, after the same happened in the reflog of the branch | `0` | `0` |
| a worktree whose folder is gone | `?` | `?` |
| a clone | — | `-` |

- **AND** after `git worktree remove` of the second one, `git fsck --unreachable` in the main folder lists that commit

##### Example: the working folders of a submodule checkout

- **GIVEN** a submodule checkout with one linked worktree and one clone `rest-3` below its `.claude/worktrees/`
- **WHEN** `idd-workdirs.py list --repo-root <the submodule>` runs
- **THEN** it lists both


<!-- @trace
source: idd-863-fix1
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/lib/workdirs.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-workdirs/test.sh
-->

---
### Requirement: A linked worktree is offered only for work the spec preflight does not stop

`scripts/spec-change.py preflight` answers `linked-worktree` and stops in a git linked worktree, after it has answered `third-party` for an account that cannot write to the repository and `declined` for a repository whose configuration says `"spec": "none"`. The texts of the plugin SHALL therefore offer a linked worktree from `idd-worktree.sh` for exactly three kinds of work, and SHALL NOT add a fourth by likeness: (1) a repository the account cannot write to; (2) a repository whose owner keeps no specs; (3) work that runs none of `idd-implement`, `idd-plan` and `idd-all`. `references/worktree-isolation.md` SHALL hold this list in one section, and SHALL point at it before its description of the `idd-worktree.sh` helper and in its multi-window usage pattern.

For every other case a text that tells a session to work in a folder of its own SHALL name the standalone clone of `scripts/idd-clone.py create`. This applies to (a closed list): the concurrent-session isolation rules of `references/pr-flow.md`; the batch steps and the taxonomy of `references/parallel-orchestration.md`; the parallel pattern of `references/cross-repo-cwd.md`; the isolation note of `idd-implement` Step 0.5. The note on worktree-branch acceptance in `idd-implement` Step 0.5 SHALL say that taking up the branch does not mean the run goes on in a linked worktree, and SHALL point at the section. The acceptance of a branch `idd/<N>-…` itself is unchanged.

`idd-worktree.sh` and the worktree cleanup of `idd-close` are unchanged.

#### Scenario: a second session in a repository that keeps specs

- **GIVEN** a repository with a spec directory that the account can write to, and a reader who follows the concurrent-session isolation rules of `references/pr-flow.md`
- **WHEN** the reader makes the folder the rules name and runs `idd-implement` with `--cwd` set to it
- **THEN** the folder is a standalone clone and the spec preflight does not answer `linked-worktree`

##### Example: what the spec preflight answers in a linked worktree

| Folder | Account can write | Configuration | `status` |
| --- | --- | --- | --- |
| a linked worktree | yes | none | `linked-worktree` |
| a linked worktree | no | none | `third-party` |
| a linked worktree | yes | `"spec": "none"` in the main folder | `declined` |
| the main folder | yes | none | not `linked-worktree` |

##### Example: where the texts send a session that needs a folder of its own

| Text | Names | Does not say |
| --- | --- | --- |
| `references/worktree-isolation.md`, the section on what a linked worktree is still for | the three kinds of work as a closed list, and `idd-clone.py create` for the rest | — |
| `references/worktree-isolation.md`, before the helper and in the multi-window pattern | that section | — |
| `references/pr-flow.md`, concurrent-session isolation | `idd-clone.py create "$N" --repo-root "$CWD"`, that section, and that a shared tree is never cleared by hand | a linked worktree as the default |
| `references/parallel-orchestration.md` | `idd-clone.py create` for an `A_parallel_safe` issue; one working folder each | that such an issue may acquire an `idd-worktree.sh` worktree |
| `references/cross-repo-cwd.md`, the parallel pattern | `idd-clone.py create 43`, that section | `idd-worktree.sh create 43` |
| `idd-implement` Step 0.5, the isolation note | `idd-clone.py` | a preference for a git worktree |
| `idd-implement` Step 0.5, the acceptance note | that section and `linked-worktree` | — |

<!-- @trace
source: idd-839-linked-worktree-guidance
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/references/cross-repo-cwd.md
  - plugins/issue-driven-dev/references/parallel-orchestration.md
  - plugins/issue-driven-dev/references/pr-flow.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/linked-worktree-guidance/test.sh
-->

---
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


<!-- @trace
source: idd-461-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/idd-worktree.sh
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/references/worktree-isolation.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh
  - plugins/issue-driven-dev/scripts/tests/edit-run/test.sh
-->

---
### Requirement: Staging isolation guarantee

Each IDD worktree SHALL provide an independent `.claude/.idd/` staging directory by virtue of having its own working directory, such that concurrent IDD pipelines in separate worktrees do not share attachment staging, run-log paths, or any other repo-relative `.claude/.idd/` artifact. The convention SHALL NOT introduce a new file-locking layer; isolation relies on per-worktree working directories plus issue-scoped artifact naming.

#### Scenario: Concurrent staging does not collide

- **GIVEN** issue 12 and issue 34 run concurrently in separate worktrees
- **WHEN** each pipeline writes to `.claude/.idd/`
- **THEN** each writes under its own worktree directory and neither overwrites the other's staging artifacts

---
### Requirement: The main working tree of a repository is found or the helper stops

`scripts/lib/mainworktree.py` SHALL be the one answer to "where is the main working tree of the repository that holds this folder" for `idd-worktree.sh`, `idd-workdirs.py`, `idd-clone.py` and `rest-queue.py`. The first entry of `git worktree list` SHALL NOT be taken for it: in a submodule checkout git prints the git directory there. The answer SHALL be the first of these that applies, and the list is closed: (1) the folder is in the main working tree itself (its git directory is the common one): the top of that working tree; (2) it is in a linked worktree and the common git directory is named `.git`: the folder that holds it; (3) it is in a linked worktree and the common git directory names a work tree (`core.worktree`, as git writes it for a submodule): that folder. An answer of (2) or (3) SHALL count only when git, asked in that folder, reports the same common git directory and a working tree.

Without an answer `idd-worktree.sh` (all three subcommands) and `idd-clone.py` SHALL exit 3, say so, and make or remove nothing. `idd-workdirs.py list` SHALL still list the linked worktrees then. A git directory SHALL NOT be used as a working tree.

#### Scenario: a submodule checkout

- **GIVEN** a repository `T/top` with a submodule at `T/top/sub`
- **WHEN** `idd-worktree.sh create 7 --repo-root T/top/sub` and then `cleanup 7` run
- **THEN** the worktree is made at `T/top/sub/.claude/worktrees/idd-7`, is removed again, and nothing is made below `T/top/.git/modules`

##### Example: the main working tree of each kind of repository

| asked from | `create` | `cleanup`, `list` |
| --- | --- | --- |
| a submodule checkout `sub` | below `sub/.claude/worktrees/`, nothing in the git directory, `git status` of `sub` empty | find it there |
| a linked worktree of `sub` | below `sub/.claude/worktrees/` | find it there |
| a linked worktree of a bare repository | exit 3, nothing made | exit 3 |

<!-- @trace
source: idd-865-main-working-tree
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/lib/mainworktree.py
  - plugins/issue-driven-dev/scripts/idd-worktree.sh
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh
-->