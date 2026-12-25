## MODIFIED Requirements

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
| a clone that `create --dir` put outside the repository, or under another name below `.claude/worktrees` | `clone` | `main` | — | `0+0` | `unpushed=0` | — |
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
