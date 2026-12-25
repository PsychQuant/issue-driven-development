## MODIFIED Requirements

### Requirement: The standalone clone of an escalating session

`scripts/idd-clone.py create <N> --repo-root <dir>` SHALL make the directory `.claude/worktrees/clone-<N>` below the main working tree of the repository that holds `<dir>` (for a linked worktree, its main working tree), as a clone with a git directory of its own, made the way rest mode makes the directory of an issue: `git clone --reference-if-able <main folder> --dissociate` of the URL of the main folder's `origin`. With `--dir <place>` the clone is at that path instead (requirement "The place of a standalone clone can be given"); everything else here holds for it too. The clone SHALL be on origin's default branch at the commit origin has; a commit that exists only in the main folder is not in it. The helper SHALL print the directory as the last line of stdout and everything else on stderr.

In the clone the helper SHALL set `user.name` and `user.email` to the main folder's values when it has them, SHALL add `.claude/.idd/state/`, `.claude/worktrees/`, `.claude/.idd/tree-lock*` and `.claude/.idd/local.json` to the clone's own exclude file, and SHALL write a mark in the clone's git directory that holds the issue number and the main folder, and the place when it was given. It SHALL make sure the main folder ignores `.claude/worktrees/` through the shared exclude writer, never through a tracked `.gitignore`.

A second call for the same issue SHALL reuse the directory when it carries the mark of that issue and of this main folder and its origin is the main folder's origin (at the usual place also when the main folder its mark names is gone: the main folder was moved), and SHALL change nothing in it other than checking out a submodule that has no content (requirement "The standalone clone holds its submodules") and adding the configuration below when the clone has none. A configuration file the clone already has is kept as it is, also one that an earlier version of the helper wrote with the `ci` field alone. A local path in the main folder's `origin` SHALL be read from the top of the main folder, as git reads it, and compared as the folder it names: a relative path and the absolute path git writes into the clone are the same origin.

No message SHALL show the user name or the password that an origin URL holds, in the helper's own text or in what it passes on from git.

The helper SHALL copy the main folder's `.claude/.idd/local.json` into `.claude/.idd/local.json` of the clone, the whole file byte for byte, so that a run in the clone reads the settings a run in the main folder reads: `ci`, `project_tests`, `pr_policy`, `verify_stop`, `merged_branch` and every other field. It SHALL do so only when every one of these holds. The list is closed; in every other case nothing is written, and a reader in the clone finds what it finds in any fresh clone.

1. `.claude`, `.claude/.idd` and `.claude/.idd/local.json` of the main folder are not symbolic links, belong to the user who runs the helper, and are not writable by group or others.
2. `local.json` is a regular file that git does not track, and neither folder holds a `.git` entry or is a submodule. Conditions 1 and 2 are the answer of `scripts/lib/configsource.py`, the check the CI gate asks for `ci.command`.
3. The file is at most 1 MiB and reads as a JSON object whose `ci`, when it has one, is an object.
4. In the clone, `.claude` and `.claude/.idd` are plain folders or absent, and `local.json` is neither tracked nor already there.
5. git ignores the path in the clone, asked there before the file is written and again after; a copy git would list SHALL be removed. A `.gitignore` of the repository that un-ignores the path wins over the clone's exclude file.

The copy SHALL be written so that the gate accepts it: not writable by group or others, in folders that are not writable by group or others, and ignored by git in the clone. The helper SHALL print one line on stderr that begins `config:` and says which case applied: `config: copied`, followed by the names of the top-level fields the file sets and never by a value; `config: none` (the main folder has no such file); `config: not copied` with the reason; or `config: kept` (a reused clone that already has the file).

Exit codes of `create` (closed list): `0` done; `2` usage (an issue number that is not a positive integer without a leading zero, a missing option, an unknown subcommand); `3` git could not do it (`<dir>` is not in a working tree, no `origin`, the clone or its submodules failed); `4` the place is taken by something the helper did not make for this issue and origin, or `.claude` or `.claude/worktrees` is a symbolic link, or the issue has or got a clone elsewhere, or its recorded clone is not there now, or a place given with `--dir` is refused. On `3` and `4` nothing is left at the place that was not there before, and stdout is empty. `list` and `cleanup` are separate subcommands with requirements of their own: `cleanup` exits `0` when it removed the clone or none was there, `2` on a usage error, `3` when git cannot read the repository or the folder could not be removed entirely, `4` as `create` does, and `5` when the clone is kept; `list` exits `0`, `2` or `3`. `create` SHALL NOT remove a clone, and nothing but `cleanup` SHALL.

`scripts/idd-clone.py in-clone --cwd <dir>` SHALL exit `0` and print the main folder when the git directory of the repository that holds `<dir>` carries the mark, and SHALL exit `1` in every other case, including a directory outside any repository. With `--issue <N>` it SHALL exit `0` only when `<dir>` is the top of the clone of issue `<N>` and that clone is where `create` put it.

#### Scenario: a clone is made for the second session

- **GIVEN** a main folder whose `origin` has one commit on `main`, and one more commit that exists only in the main folder
- **WHEN** `idd-clone.py create 488 --repo-root <main folder>` runs
- **THEN** it exits `0` and the last line of stdout is `<main folder>/.claude/worktrees/clone-488`
- **AND** that directory has a `.git` directory of its own, is on `main` at origin's commit, and `git worktree list` in the main folder shows one entry
- **AND** `git status` in the main folder shows nothing new

##### Example: what happens to the configuration

| `.claude/.idd/local.json` of the main folder | stderr line | `local.json` in the clone |
| --- | --- | --- |
| untracked, mode 600, sets `ci`, `github_repo`, `pr_policy` and `project_tests.test_command` | `config: copied …` naming those four fields | the same bytes; `project-test.py plan` in the clone prints that `test_command` |
| absent | `config: none …` | absent |
| untracked, sets `github_repo` and `project_tests.test_command`, no `ci` | `config: copied …` | the same bytes; the gate in the clone answers not-configured |
| any, and the clone of an earlier call has a `local.json` | `config: kept …` | the clone's file, unchanged |
| tracked by git | `config: not copied … tracked by git` | only the tracked file of the clone itself |
| mode 664 | `config: not copied … writable by group or others` | absent |
| a symbolic link, or `.claude/.idd` is one | `config: not copied … is a symbolic link` | absent |
| any, in a repository whose tracked `.gitignore` un-ignores the path | `config: not copied … git would not ignore …` | absent |
| not JSON, or a JSON list | `config: not copied … cannot be read as a JSON object` | absent |
| `{"ci":"make test"}` | `config: not copied … ci is not an object` | absent |

##### Example: what stops create

| Situation | Exit | At the place afterwards |
| --- | --- | --- |
| the main folder has no `origin` | 3 | nothing |
| `.claude/worktrees/clone-5` exists and holds an unrelated file | 4 | the file, unchanged |
| `.claude/worktrees/clone-5` is a clone of another origin, or has no mark | 4 | unchanged |
| `.claude/worktrees` is a symbolic link | 4 | nothing is written through the link |
| `origin` is `../origin.git`, and the clone of an earlier call is there | 0 | the same clone, reused |
| issue given as `0`, `-1`, `1x`, `01` or empty | 2 | nothing |

#### Scenario: the same call again reuses the directory

- **GIVEN** `idd-clone.py create 488` made `.claude/worktrees/clone-488`, and a file was added there since
- **WHEN** the same command runs again
- **THEN** it exits `0`, prints the same directory, and the added file is still there

#### Scenario: in-clone tells the clone from the main folder

- **WHEN** `idd-clone.py in-clone --cwd <dir>` runs in the clone, in a folder below it, in the main folder, and outside any repository
- **THEN** it exits `0` and prints the main folder for the first two, and exits `1` for the last two

### Requirement: The clones of a repository can be listed

`scripts/idd-clone.py list --repo-root <dir>` SHALL print one tab-separated line for each clone `create` made for the main folder, those at the usual place ordered by folder name, then those at a place given with `--dir`, by issue number: `#<N>`, the directory, the branch, `changes=<entries of git status that are not untracked files>+<untracked files git does not ignore>`, `unpushed=<commits reachable from HEAD or a local branch that no remote-tracking ref reaches>`, and notes. It SHALL only read: it SHALL NOT fetch, and SHALL change no ref of a clone. A folder under `.claude/worktrees` that `create` did not make (a linked worktree, a folder without the mark) SHALL NOT be listed. With no clone it SHALL print nothing and exit 0.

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

After `idd-close` closed issue `#N`, its Step 6.7 SHALL call `idd-clone.py cleanup <N>` with the directory of the run, before the worktree cleanup: the clone can be in the worktree of the issue, and while it is there that worktree stays (requirement "Another repository in a folder keeps the folder"). The call SHALL be best-effort: the step SHALL end with exit 0 whether the clone was removed, kept or absent, and when the helper is missing; a clone that is kept SHALL be reported with the helper's reasons and SHALL NOT be reported as removed.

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
| clean, in the worktree `idd-7` | present | 0 | gone, and the worktree after it |

## ADDED Requirements

### Requirement: The place of a standalone clone can be given

`scripts/idd-clone.py create <N> --repo-root <dir> --dir <place>` SHALL make the clone of issue `<N>` at the path `<place>`, so that a session that may write only in its own worktree can have one. `<place>` is the clone itself, not the folder above it; the folders above it SHALL be made when they are not there, and when no clone is made the empty ones it made SHALL be removed again. The helper SHALL write no file in the working tree of the main folder then. In the git directory the worktrees share it SHALL write the exclude rules it writes anyway, the record of the place, `idd-clone-places`, and an empty lock file, `idd-clone-lock`. The helper SHALL use and print the real path.

Two kinds of place SHALL be taken (a closed list), besides the usual one:

1. a path outside every git repository;
2. `.claude/worktrees/clone-<N>` of a linked worktree of this repository, when git ignores it there and the worktree is not inside a clone `create` made.

It SHALL refuse with exit `4`, and make no clone, in exactly these cases:

1. The place is of neither kind, or it cannot be told whether it is in a git repository.
2. Something is at the place that is not the clone of issue `<N>` made for this main folder. A clone made for another checkout of the same origin is not, and nothing SHALL be written into it.
3. The issue has a clone at another place, also one that another session made while this one was cloning. The message SHALL name it. The record SHALL be read again, written, and the clone moved to its place under one lock, so that of two sessions with different places one gets the clone and the other this answer.
4. The recorded clone is not at its place now, and is not at `<place>` either. This holds without `--dir` too. The folder may be away for the moment or moved, with commits that are nowhere else, so the message SHALL say where it was put, how to take back a clone that was moved, and the command that forgets the record. No clone SHALL be made at another place meanwhile.

A clone that was moved by hand SHALL be taken back by `create` with `--dir <where it is now>` (at the usual place also without `--dir`): the record and the mark then name the new place.

While the clone is at the recorded place, `create` without `--dir`, `cleanup`, `list` and `idd-workdirs.py list` SHALL find it, and every requirement that names `<main folder>/.claude/worktrees/clone-<N>` as the place of the clone SHALL be read with the recorded place instead, the conditions for its removal unchanged. When nothing is at the recorded place, `cleanup` SHALL say on stderr where the clone was put and look at the usual place. It SHALL remove the record only when the clone it removed was at the recorded place. A record that cannot be read SHALL stop `create`, `cleanup` and `list` with exit `3`, and SHALL never be read as "there is no clone"; `idd-workdirs.py list` SHALL go on with a `note:` line.

#### Scenario: A session that may write only in its worktree

- **GIVEN** a linked worktree, and a session that was told not to write into the main folder
- **WHEN** it runs `idd-clone.py create 9 --repo-root <worktree> --dir <worktree>/.claude/worktrees/clone-9`
- **THEN** the clone is there with the main folder's `.claude/.idd/local.json`, `git status` in the worktree shows nothing, and the main folder has no `clone-9`
- **AND** `idd-clone.py cleanup 9 --repo-root <main folder>` removes it once nothing in it would be lost

##### Example: what create does with a given place

| `--dir` | the issue has a clone | exit | the clone is at |
| --- | --- | --- | --- |
| `.claude/worktrees/clone-<N>` of a linked worktree | no | 0 | the given place |
| the same again, or no `--dir` | at the given place | 0 | the given place, reused |
| another place | at the given place, or at the usual one | 4 | where it was |
| a place, while another session clones for the same issue and is done first | there by then | 4 | where the other session put it, recorded |
| none, the recorded place or another one | recorded, and not there now | 4 | nowhere; the record stays |
| where it was moved to by hand | recorded, and moved | 0 | the new place, recorded, with what was in it |
| none | recorded, and moved to the usual place | 0 | the usual place, no longer recorded |
| the usual place | no | 0 | the usual place, not recorded |
| outside every repository, in folders that are not there | no | 0 | the given place |
| outside every repository, in folders that are not there, and git cannot clone | no | 3 | nowhere, the folders are gone again |
| below a symbolic link | no | 0 | the real path |
| another ignored path of a worktree; a path git shows there; a path in a git directory, a bare repository, another checkout, or a clone (also in a linked worktree inside one) | no | 4 | nowhere |
| `.claude/worktrees/clone-<N>` of a linked worktree that does not ignore it | no | 4 | nowhere |
| a folder that is no clone | no | 4 | nowhere, the folder is untouched |
| the clone another checkout of the same origin made for its issue `<N>` | no | 4 | nowhere, that clone is untouched |
| empty | no | 2 | nowhere |

##### Example: what finds a clone at a given place

| the clone of #7, put at a given place | command | result |
| --- | --- | --- |
| there | `list`, from the main folder or from inside it | its line |
| there, clean, everything on origin | `cleanup 7` | exit 0, removed, no record left |
| there, with an untracked file | `cleanup 7` | exit 5, kept |
| not there now | `cleanup 7` | exit 0, `absent`, and where it was put; the record stays |
| not there now, and a clone of #7 at the usual place | `cleanup 7` | exit 0, that one is removed; the record stays |
| there, without the mark; or behind a symbolic link by now | `cleanup 7` | exit 4, untouched |
| there, and the record cannot be read | `cleanup 7` | exit 3, stdout empty |

### Requirement: Another repository in a folder keeps the folder

Neither `idd-clone.py cleanup <N>` nor `idd-worktree.sh cleanup <N>` without `--force` SHALL remove a folder below which another git repository lies that may hold something no other place has: git says nothing of a repository in an ignored folder, and it goes with the folder. Both SHALL look for them on the disk, whatever the record of the given places says, with one reading (`nested_repositories` in `scripts/lib/workdirs.py`), and print the path and the reason of each on stderr. `idd-clone.py cleanup` SHALL keep the clone with exit `5`, in addition to the conditions of the requirement "The clone of an issue is removed only when nothing in it would be lost", and SHALL look again before it removes it. `idd-worktree.sh cleanup` SHALL exit `7`, and `1` when it cannot tell.

Every repository SHALL count, and every folder that cannot be read, except these (a closed list):

1. a repository with a `.git` folder that git can read, not directly below a `.claude/worktrees`, without the mark of `idd-clone.py`, without linked worktrees and submodules of its own, whose `git status` shows nothing and whose HEAD and every ref a remote-tracking ref reaches (a package that a build checked out);
2. a bare repository that is a mirror (`remote.origin.mirror`), which is how a package manager keeps its cache.

`idd-clone.py cleanup` SHALL also keep a clone that is itself the main folder of a clone that is there (its own record of given places).

#### Scenario: A clone with another repository in it

- **GIVEN** the clone of issue 7, clean, with everything on origin, and in its ignored `build/` a repository with a commit that was not pushed
- **WHEN** `idd-clone.py cleanup 7` runs from the main folder
- **THEN** both are still there, the exit code is 5, and stderr names `build/` and the repository in it

##### Example: which repositories keep the folder around them

| below the folder | the clone of #7, `idd-clone.py cleanup 7` | a worktree, `idd-worktree.sh cleanup <N>` |
| --- | --- | --- |
| a clone made with `idd-clone.py` | exit 5, both there | exit 7, both there; also after `git worktree move`, and when the record cannot be read |
| a repository with a commit no remote-tracking ref reaches | exit 5, both there | exit 7, both there |
| the same on a detached HEAD or in a stash; an untracked file in it | exit 5, both there | — |
| a linked worktree of the main folder; a `.git` folder git cannot read; a bare repository that is no mirror | exit 5, both there | — |
| a repository that appears while origin is asked | exit 5, both there | — |
| a repository with nothing of its own | — | exit 0, gone |
| a mirror and a checkout of it with nothing of its own | exit 0, gone | — |
| none; the clone is the main folder of a clone elsewhere | exit 5, there | — |
