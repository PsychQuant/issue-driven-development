## ADDED Requirements

### Requirement: The clone of an issue is removed only when nothing in it would be lost

`scripts/idd-clone.py cleanup <N> --repo-root <dir>` SHALL remove `<main folder>/.claude/worktrees/clone-<N>` only when every one of the following holds. The list is closed: a case that is not on it, and a value that cannot be read, SHALL keep the folder, and no case SHALL be added by likeness. The command SHALL have no option that removes a folder which fails one of them.

1. The place is reached through no symbolic link, is a folder with a git directory of its own, and that git directory holds the mark `create` wrote for issue `<N>` and for this main folder, with the origin of the main folder. Otherwise the command SHALL exit 4, print nothing on stdout and remove nothing.
2. Neither `<dir>` nor the directory the command runs in is inside the clone, and no live session holds the tree lock of the clone. A lock whose holder is gone SHALL be dropped first.
3. HEAD names a branch; no merge, rebase, cherry-pick, revert or bisect is under way; `git stash list` is empty; the clone has no linked worktree of its own and no submodule that was checked out.
4. `git status`, asked for every untracked file, shows no change and no untracked file. A file git ignores SHALL NOT count.
5. `git fetch --prune origin` and `git ls-remote origin` both succeed, and afterwards every ref of the clone other than origin's remote-tracking refs is on origin: a remote-tracking branch of origin reaches its commit, or origin has a ref that names exactly that commit.

`<dir>` MAY be the main folder, a linked worktree of it, or a clone `create` made; from a clone the main folder SHALL be the one its mark names. When no folder is at the place the command SHALL print `absent <path>` and exit 0. When the clone is removed it SHALL print `removed <path>` and exit 0, and SHALL leave nothing else in `.claude/worktrees`. When the clone is kept it SHALL print `kept <path>`, exit 5, and print each reason on stderr.

#### Scenario: a clone whose commits are on origin

- **GIVEN** the clone of issue 7, clean, on a branch whose commits were pushed
- **WHEN** `idd-clone.py cleanup 7` runs from the main folder
- **THEN** the folder is gone, stdout is `removed` and its path, and the exit code is 0

#### Scenario: a clone with work that is nowhere else

- **GIVEN** the clone of issue 7 with a commit that was not pushed
- **WHEN** `idd-clone.py cleanup 7` runs from the main folder
- **THEN** the folder is still there, stdout is `kept` and its path, the exit code is 5, and stderr names the branch and the number of commits

##### Example: when cleanup removes the clone

| In the clone of #7 | Exit | stdout | Folder afterwards |
| --- | --- | --- | --- |
| nothing of its own | 0 | `removed …` | gone |
| only files git ignores (the copied `local.json`, build output) | 0 | `removed …` | gone |
| a branch whose commits are on a branch of origin | 0 | `removed …` | gone |
| a branch deleted on origin whose tip `refs/pull/3/head` of origin names | 0 | `removed …` | gone |
| a branch deleted on origin that no ref of origin names | 5 | `kept …` | there |
| an untracked file; a changed tracked file; a staged change | 5 | `kept …` | there |
| a commit on the default branch that was not pushed; another local branch with commits of its own; a pushed branch with one more commit | 5 | `kept …` | there |
| a tag on a commit origin does not have | 5 | `kept …` | there |
| a stash | 5 | `kept …` | there |
| a detached HEAD | 5 | `kept …` | there |
| a linked worktree of its own; a merge under way; a checked-out submodule | 5 | `kept …` | there |
| origin cannot be fetched | 5 | `kept …` | there |
| the tree lock of a live session | 5 | `kept …` | there |
| the tree lock of a session that is gone | 0 | `removed …` | gone |
| `--repo-root` is the clone; or the command runs in a folder of the clone | 5 | `kept …` | there |
| no mark; a mark for another issue or another main folder; another origin | 4 | empty | there |
| the place is a symbolic link; `.claude/worktrees` is one; a plain folder is at the place | 4 | empty | untouched |
| no folder at the place (`cleanup 99`) | 0 | `absent …` | — |

### Requirement: The clones of a repository can be listed

`scripts/idd-clone.py list --repo-root <dir>` SHALL print one tab-separated line for each clone `create` made under the main folder, ordered by folder name: `#<N>`, the directory, the branch, `changes=<entries of git status that are not untracked files>+<untracked files git does not ignore>`, `unpushed=<commits reachable from HEAD or a local branch that no remote-tracking ref reaches>`, and notes. It SHALL only read: it SHALL NOT fetch, and SHALL change no ref of a clone. A folder under `.claude/worktrees` that `create` did not make (a linked worktree, a folder without the mark) SHALL NOT be listed. With no clone it SHALL print nothing and exit 0.

#### Scenario: two clones

- **GIVEN** the clones of issues 5 and 12 under one main folder
- **WHEN** `idd-clone.py list` runs from the main folder or from inside one of the clones
- **THEN** it prints one line for each

##### Example: what list says about each clone

| Clone | `changes=` | `unpushed=` |
| --- | --- | --- |
| #5: one changed tracked file and one untracked file, no commit of its own | `1+1` | `0` |
| #12: a clean tree, on `idd/12-x`, one commit that was not pushed | `0+0` | `1` |
| a folder `clone-77` without a git directory, and a linked worktree `idd-3` | not listed | not listed |

### Requirement: idd-close removes the clone of the issue when it can

After `idd-close` closed issue `#N` and ran the worktree cleanup, its Step 6.7 SHALL call `idd-clone.py cleanup <N>` with the directory of the run. The call SHALL be best-effort: the step SHALL end with exit 0 whether the clone was removed, kept or absent, and when the helper is missing; a clone that is kept SHALL be reported with the helper's reasons and SHALL NOT be reported as removed.

#### Scenario: the clone holds an untracked file at the close

- **GIVEN** issue 7 has a clone with an untracked file
- **WHEN** the clone block of Step 6.7 runs from the main folder
- **THEN** the block ends with exit 0, the clone is still there, and the output names the untracked file as the reason

##### Example: the clone at the close

| Clone of #7 | Helper | Block exit | Clone afterwards |
| --- | --- | --- | --- |
| clean, everything on origin | present | 0 | gone |
| holds an untracked file | present | 0 | there, the reason is shown |
| clean | missing | 0 | there |
