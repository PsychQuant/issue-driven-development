## MODIFIED Requirements

### Requirement: What a rest run does not guard against

A rest run guards the working tree it was started in, the directory of each issue, and the run itself against the steps of `idd-all` going wrong and against a second session at the same run. It does not guard against the six things below, and this list is closed: no other kind of change is outside its scope because it resembles one of them.

1. A path that another process replaces, moves or links elsewhere while a command of the rest run is running: a command of `rest-queue.py` or `close-stage.py`, or a git command such a command starts (the clone of an issue among them).
2. A git environment variable that names a repository location: `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_COMMON_DIR`, `GIT_OBJECT_DIRECTORY` and `GIT_ALTERNATE_OBJECT_DIRECTORIES`; and `GIT_CONFIG`, which names the file `git config` reads and writes in place of a repository's own (the maintainer's decision of 2026-12-09, #674). `start` SHALL refuse to begin a run, with code 3 and a reason line that names every one that is set, when any of them is set; one that is set after `start` is not guarded.
3. A process that a command of the rest run started and that outlives that command after the command was ended from outside (for example a `gh pr merge` still running after the close stage that started it was killed): the lock of the run and the result written before the merge call are the command's, not the child's (the maintainer's decision of 2026-12-07, verify round 14 finding 5).
4. `IDD_STOP_LOG` set or changed after `start`: `start` checks the file the record of the verify stop modes would be written to (requirement "Start prints the list and resumes an unfinished run"); a value that the environment of a later step gives is not checked again (the same decision, finding 8).
5. Between two commands of the rest run, a person or another process that changes the git configuration of the directory of an issue, or moves, replaces or restores that folder, or puts a symbolic link at its place (the maintainer's decision of 2026-12-07, verify round 16). Every command still checks the place, the mark, the folder itself and the binding of the directory it uses (requirement "Each issue of a rest run runs in a directory of its own") and refuses what it finds, but it is not required to find every such change.
6. A take-over (`start --take-over`) while the earlier session still runs a phase of an issue (implement, verify and the like): the earlier session's next command of the rest run exits 4, but the step it is running is not stopped, and both sessions can change the same directory. A person makes sure the earlier session has stopped before taking over; the helpers cannot tell (the maintainer's decision of 2026-12-07, verify round 17).

The skill and the report SHALL NOT say that a rest run guards against any of them. A configuration that git gives the directory of an issue when `next` makes it is not a change between two commands: `next` checks it before it hands the directory out.

#### Scenario: a git location variable stops the start

- **WHEN** `start` runs with `GIT_INDEX_FILE` set
- **THEN** it exits 3, its reason line names `GIT_INDEX_FILE`, and no run state is written

##### Example: the git location variables

| set when `start` runs | `start` |
| --- | --- |
| nothing | exits 0 |
| `GIT_DIR` | exits 3 and names it |
| `GIT_WORK_TREE` | exits 3 and names it |
| `GIT_INDEX_FILE` | exits 3 and names it |
| `GIT_COMMON_DIR` | exits 3 and names it |
| `GIT_OBJECT_DIRECTORY` | exits 3 and names it |
| `GIT_ALTERNATE_OBJECT_DIRECTORIES` | exits 3 and names it |
| `GIT_CONFIG` | exits 3 and names it |
| `GIT_DIR` and `GIT_CONFIG` | exits 3 and names both in one answer |
| `GIT_CONFIG_COUNT` with one setting | exits 0 |

- **GIVEN** a repository at `T` and candidate #5
- **WHEN** `start --path PR --review no` runs with the variable of the row
- **THEN** the outcome is that of the row, and in the rows that exit 3 no run state is written


---
### Requirement: A rest run leaves the working tree it was started in as it was

From before `start` to after `report`, a rest run SHALL leave the repository at `--cwd` as it was: the commit and the branch that are checked out, the index, the stash, the local branches and tags, and every file in the working tree, whether git tracks it, does not track it or ignores it. A person or another session MAY work there while the run goes. The skill SHALL say so.

Rest mode writes at these places of that repository, and this list is closed: the state folder of the run (`.claude/.idd/state/` below `--cwd`); the folder of the directories (`.claude/worktrees/` at the top); and the local exclude file of the git directory, to which `start` adds the rule for `.claude/worktrees/` when git does not ignore that folder yet. The repository at `--cwd` is not fetched. The existing-work check that `next` runs reads the branches of `origin` in a repository of its own, `rest-check.git` in the state folder of the run, which `next` makes when it is not there, in which it sets `origin` to the URL the run stored, and which it names to git in the environment of the check (`GIT_DIR`), so that git finds no other repository. Every git command of `rest-queue.py` runs without an fsmonitor daemon (`core.fsmonitor` false): `git status` would start one, and it writes into the git directory. So every ref of the repository at `--cwd`, its tags, its `FETCH_HEAD`, and every file of its git directory but the local exclude file, are as they were, whatever its configuration says about fetching.

Reading a repository can write it: `git status` refreshes the index and writes it back when it can take the lock. Every git command of `rest-queue.py` and of the existing-work check it runs SHALL therefore run without optional locks (`--no-optional-locks`, or `GIT_OPTIONAL_LOCKS=0` for a program it starts), so that no read writes the index.

A helper cannot see an edit that the model makes, with its own tools, to a file of the starting working tree while an issue runs. `next` SHALL therefore record, at the hand-out, the commit and the branch checked out at `--cwd`, what git lists as changed or untracked there, and the stash; `record` SHALL read them again before it writes anything there. When they differ, `record` SHALL store which of the four changed, and the report SHALL say so under the entry of that issue, together with the fact that rest mode does not write there. This does not stop the run: a person may have made the change. What is compared is what git lists: the checked-out commit, the branch, the paths that `git status` shows together with their two status letters, and the stashes. A further change of a file that git already lists as changed, a change of a file that git ignores, and a change that was made and undone while the issue ran leave that list as it was and are not noticed; the skill and the report SHALL NOT say that every change is.

Before it reads anything, `start` SHALL ask git whether `.claude/worktrees/` would be ignored at the top of the repository. When git would not ignore it, `start` SHALL add the rule through the plugin's writer for local runtime paths and ask again; when git still would not ignore it, `start` SHALL exit with code 3 and a reason line that names the folder.

No process that `rest-queue.py` or `close-stage.py` starts SHALL get `GIT_CONFIG` from the environment of the caller (#667): `git config` takes it for the file it reads and writes, so a write meant for the repository of the existing-work check, for the clone of an issue, or for the clone the close stage cleans up would go to that file instead, and a read would read only it. Every call of these two helpers, and of the modules of `lib/` they import, that starts a process SHALL pass the environment that `child_env` of `lib/ghread.py` or `git_env` of `lib/reststate.py` returns; both drop `GIT_CONFIG`. For the close stage of a run that names its issue, the requirement "The close stage gives no process GIT_CONFIG" of capability `idd-pr-hitl-modes` states the same. Other variables of git's environment that move a write (`GIT_DIR` and the other location variables) are not part of this rule: `start` refuses them (requirement "What a rest run does not guard against"), and the close stage of a named run does not yet (#675).

#### Scenario: a run changes nothing in the working tree it was started in

- **WHEN** a rest run handed out two issues, recorded one as closed and one as stopped, and ended with `report`
- **THEN** the repository at `--cwd` holds the same checked-out commit and branch, index, stash, local branches and files as before `start`, apart from the places of the closed list, and every tag it held, unchanged

##### Example: the starting working tree is the same after every ending

- **GIVEN** a repository at `T` on the branch `wip` with a staged change of `a.txt`, a changed `c.txt`, an untracked `b.txt`, an ignored `local/notes.txt`, one stash and the local branch `side`; candidates #5 and #9; and each of the states the directory of #5 can be in that the tests of this capability make (pushed or not, changed, with a stash, a tag, a second working tree, records of corrected text, a parked change, a routing log)
- **WHEN** `start`, `next`, the state of the directory, `record`, `next`, `record` for #9 and `report` run
- **THEN** a listing of every file below `T` with its content (the routing log `.claude/.idd/routing-stats.jsonl` among them: it stays in the directory of the issue), of every file of its git directory with its content (the index, the refs, `packed-refs` and `FETCH_HEAD` among them), of `HEAD`, of every ref and of the stash is the same as before `start`, apart from `.claude/.idd/state/`, `.claude/worktrees/` and `.git/info/exclude`

##### Example: a change of the starting working tree is reported

| while #5 is in flight, at `T` | the report says under #5 |
| --- | --- |
| nothing happens | nothing about the working tree at `T` |
| `a.txt` is changed | that the files at `T` changed while #5 ran, and that rest mode does not write there |
| a commit is made | that the checked-out commit at `T` changed while #5 ran |
| `a.txt`, already changed when #5 was handed out, is changed once more | nothing about the working tree at `T` |

- **GIVEN** a run at `T` in which `next` handed out #5
- **WHEN** what the row says happens, and then `record --issue 5` and `report` run
- **THEN** the report says what the row says, and `record` exited with code 0

##### Example: the existing-work check does not fetch in the starting working tree

- **GIVEN** a repository at `T` whose local configuration sets `fetch.pruneTags` and `remote.origin.pruneTags` to true and adds the fetch refspec `+refs/tags/*:refs/tags/*` to `origin`, with a local tag `mytag` that `origin` does not have, a remote-tracking branch `origin/gone` whose branch `origin` no longer has, a branch `idd/9-x` on `origin`, and candidates #5 and #9
- **WHEN** `start` and `next` run, and then `record --issue 5` and `next`
- **THEN** `next` hands out #5, and then records #9 as existing work that names the branch `idd/9-x`; every ref of `T`, `mytag` and `origin/gone` among them, its `packed-refs` and its `FETCH_HEAD` are as before `start`

##### Example: the folder of the directories is ignored before a run starts

- **GIVEN** a repository at `T` in which no ignore rule covers `.claude/worktrees/`, and candidate #5
- **WHEN** `start` and `next` run
- **THEN** `start` exits 0, `git status` at `T` lists nothing below `.claude/worktrees/` after `next`, and the rule is in the local exclude file of `T` and in no tracked file

##### Example: reading the starting working tree does not write its index

- **GIVEN** a repository at `T` whose tracked `d.txt` was given an older modification time after the index was written, and candidate #5
- **WHEN** `start`, `next` and `record --issue 5` run
- **THEN** the bytes of the index file of `T` are those before `start`


<!-- @trace
source: idd-667-fix1
updated: 2026-12-07
code:
  - plugins/issue-driven-dev/scripts/lib/ghread.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - docs/workflows.md
  - plugins/issue-driven-dev/scripts/lib/reststate.py
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/close-stage.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/treecheck.py
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue-sweep/test.sh
-->

##### Example: GIT_CONFIG does not move the writes of the helpers

| with `GIT_CONFIG` naming | the command | afterwards |
| --- | --- | --- |
| the config file of the working tree `T` the run was started in, which has `user.name` and a fetch refspec of its own | after a `start` without it: origin of `T` is set to another URL; then `next` | `next` leaves that file as it was; `next` hands out #5; the repository of the existing-work check has the URL of origin the run stored at `start`, not the one `T` has now; the clone of #5 has the `user.name` of `T` |
| a config file outside any repository | `git config --remove-section branch.x` in a repository, run by the `run_cmd` of `close-stage.py` | that file is as it was, and the section is gone from the repository |
| a config file outside any repository whose `user.name` is not the one of `T` | after a `start` without it: `next` | `next` hands out #5; the clone of #5 has the `user.name` of `T`, not the one of that file; that file is as it was |

- **GIVEN** a repository at `T` with candidates #5 and #9, and `GIT_CONFIG` naming the file of the first column
- **WHEN** the command of the row runs
- **THEN** it is as the last column says

##### Example: every process the helpers start goes without GIT_CONFIG

| what is checked | how | afterwards |
| --- | --- | --- |
| every process `rest-queue.py` and `close-stage.py`, run as their own scripts, start while the rest-queue and close-stage suites run them | watched as it happens: `scripts/tests/spawn-audit/sitecustomize.py` adds an audit hook to the two helpers, which writes one line for each process they start, and gives a helper whose caller has no `GIT_CONFIG` one in its own environment (`start`, which refuses one it finds (#674), only when its first process starts) | each was given an environment of its own, and none has `GIT_CONFIG`; none was started in a way that takes no environment (`os.system`, a fork); the log can be read, and the rest-queue suite saw starts of both helpers |
| a script named `rest-queue.py` that starts a process, with `GIT_CONFIG` set in its caller: with no environment given; with the caller's environment; by `os.system`; by `os.posix_spawnp` with the caller's environment; with an environment without `GIT_CONFIG`. Then: with the caller's environment, when the caller has no `GIT_CONFIG`; with a log that cannot be written; and the same script under another name | the same watcher | the first four are each reported, for that reason; the fifth is counted as allowed; the sixth is reported; with a log that cannot be written the start fails; under another name nothing is watched |
| `reststate._out` | `git -C <repository> config --get x.y` with `GIT_CONFIG` naming a file that sets `x.y` to another value | prints the value of the repository |

- **GIVEN** the helpers as they are in the repository, and for the last row a repository that sets `x.y`
- **WHEN** the check of the row runs
- **THEN** it is as the last column says

The watcher checks what a process was given, not how the code that starts it reads. It does not cover a path of the helpers that no scenario of the two suites runs, the code of a helper that a test runs under another script name or imports into a process of its own, an environment that `start` copied before its first process (the watcher gives `start` its `GIT_CONFIG` only then), or a process started without an audit event (`ctypes` calling the C library; the spawn and forkserver ways of `multiprocessing`); its header says so, and no text of the plugin SHALL say that it finds every way of starting a process.
