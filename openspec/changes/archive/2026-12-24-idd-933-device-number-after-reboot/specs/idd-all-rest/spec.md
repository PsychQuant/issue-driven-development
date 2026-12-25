## MODIFIED Requirements

### Requirement: One decision says who may write in the directory of an issue

Every command of the close stage that writes at `--cwd` (`init`, `reset`, `gate`, `next`, `run` and `settle-merge`), the check before the merge, and `close-stage.py place` SHALL decide whether the command may write there by one function, from facts read in one place, holding the lock of the run that the folder belongs to when there is one. Before, each of them judged whose folder it was in its own way, and every round of verify found a folder that one of them took for another's. `rest-queue.py here` and `where` SHALL judge "this folder is the directory the run made for the issue, bound to it" by the same function the close stage uses.

The facts are a closed list, and nothing else is read for the decision:

1. The mark: the repository that holds `--cwd` (the nearest folder at or above it with a `.git` folder) has the rest mark `next` wrote into it, which names the working tree `R` of its run (requirement "Each issue of a rest run runs in a directory of its own").
2. The place: `--cwd` or a folder above it is the place `R/.claude/worktrees/rest-<M>`, compared as folders.
3. The run: the state of the run at `R` (from the mark, else from the place), read as it is, however long ago it last wrote.
4. The hand-out: the attempt of that run whose mark is the folder's, else the attempt for `M` that the run recorded at that place.
5. Whether the folder is that hand-out: the same folder as the one the run recorded, and bound to it (its mark, the URLs of its origin, its git directory).
6. Whether the token given is the run's.
7. Whether the record of the issue at `--cwd` (the run of the issue `init` wrote) names a rest root.

The first row of this table that holds SHALL decide; it is closed, and a check of this capability SHALL enumerate every combination of the facts against it:

| # | when | the command |
| --- | --- | --- |
| 1 | the folder has no rest mark naming a run and no place, no token is given, and the record names no rest root | goes on |
| 2 | the folder has no rest mark naming a run and no place, and a token is given or the record names a rest root | is refused |
| 3 | the run cannot be found, or it made no directory that this folder is | goes on without a token, is refused with one |
| 4 | the token is not the run's, or none is given | is refused |
| 5 | the folder is not that hand-out (another folder than the one recorded, or one that is not bound to it) | is refused |
| 6 | the issue of the command is not the hand-out's issue, or is not known yet | is refused |
| 7 | otherwise | goes on |

A refused command writes nothing: `init` and `reset` exit with code 4, `gate` records no round and writes no answer, `next` answers stop, `run` stops without merging (code 3), and `place` exits with code 4. A clone moved or copied elsewhere keeps its mark, so it is still its run's, and is refused by row 5; another clone put at the place is the place's attempt, and is refused by row 5 too; a command for another issue inside the directory of an issue is refused by row 6, and so is one that does not know its issue yet (a run that names no issue).

The mark and the place are each a source of these facts. When a folder has both, each SHALL be decided by the table on its own (the run its mark names, and the run that has its place), and the command SHALL go on only when both let it: a clone of another run put at the place of a live run is refused by the place, whatever its mark says. The folder is that hand-out (fact 5) only when it is also the folder `next` made, by its device and inode as `next` recorded them when it made it: a copy of the clone, `.git` and mark included, put back at its place, is another folder. The device number of a volume can change when the volume is mounted again, as after a restart (#933), while the folder keeps its inode. A folder at the place with the recorded inode and another device number SHALL therefore count as the folder `next` made when it is on the same volume as the working tree `R` of the run, by the device numbers both have now, and SHALL NOT when it is on another volume: an inode says nothing there. One function SHALL decide this from the state as every version has written it (device and inode, nothing more), here and for a `next` that takes up the folder an earlier `next` moved to its place. Everything else that is asked of the folder stays: the mark, the URLs of its origin, its git directory. `close-stage.py push` is one of the writers (requirement "idd-all runs rest mode as a loop over the single-issue pipeline").

When the state of the run that a source names is there but cannot be used (not a state the helper can read, or reached through a symbolic link), or its place cannot be looked at (a folder of its path cannot be searched by this account, a file is where a folder of it should be, or another error than that nothing is there, #669), whose directory it is cannot be read, and the command SHALL NOT write, with a token or without one; only a run whose state is known not to be there (its report deleted it) has ended. The refusal for a place that cannot be looked at SHALL say so, and SHALL NOT advise deleting the state. When git, asked at `--cwd`, finds a repository whose top is not the folder the mark or the place names (a repository inside the directory of an issue, such as a clone a test made there), the command SHALL NOT write: that repository is not the directory.

#### Scenario: a clone moved after it was handed out is still its run's

- **WHEN** the directory of #5 is moved to another folder after the session that holds the run was given it, and `reset --finish yes` runs there with the token of that session
- **THEN** it exits 4 and removes nothing

##### Example: the decision table, every combination

- **GIVEN** the facts of a folder (rest, record, token, run, hand-out, held, is that hand-out) as yes or no, and the issue of the command (that of the hand-out, another, not known)
- **WHEN** the one function decides for each of the 384 combinations
- **THEN** it refuses or lets the command go on as the first row of the table that holds says

##### Example: a directory that is no longer where and what the run made

| after #5 was handed out to the session that holds `K` | the command | it |
| --- | --- | --- |
| the run taken over, and the directory of #5 moved to another folder | `reset --finish yes` with `K` in the moved folder | exits 4 and removes nothing |
| another clone of the same origin put at the place of the directory of #5 | `reset --finish yes` with the token of the run at the place | exits 4 and removes nothing |
| nothing | `place --issue 9` in the directory of #5 | exits 4 |
| nothing | `place` without `--issue` in the directory of #5 | exits 4 |
| nothing | `place` without `--issue` in `T` | exits 0 |

- **GIVEN** a rest run at `T` with candidates #5 and #9 in which `next` handed out #5, and what the first column says
- **WHEN** the command of the row runs
- **THEN** it does what the row says

##### Example: a folder at the place that is not the clone the run made

| what is at the place of the directory of #5, handed out to the session that holds `K` | the command | it |
| --- | --- | --- |
| a clone whose mark names a run of another working tree that has ended | `place --issue 5` without a token | exits 4 |
| a copy of the directory of #5, `.git` and mark included, put back at its place | `reset --finish yes` with `K` | exits 4 and removes nothing |

- **GIVEN** a rest run at `T` with candidates #5 and #9 in which `next` handed out #5 and `init` for #5 was done in its directory, and then what the first column says
- **WHEN** the command of the row runs there
- **THEN** it does what the row says

##### Example: a state folder that cannot be looked at is not a run that ended

| in the directory of #5 | it |
| --- | --- |
| `init --rest-root none`, `reset --finish yes`, `gate --write-answer yes`, `run`, `place` of `close-stage.py`, without a token | exits with a code other than 0 and says that the state cannot be looked at |
| `settle-merge`, without a token and with the one of the run; `reset`, `gate`, `run` with the one of the run | exits with a code other than 0 and says that the state cannot be looked at |
| `push` and `init --rest-root T` with the token of the run | exits with a code other than 0 |

- **GIVEN** a rest run at `T` that has #5 in flight, the folder `T/.claude/.idd` without search permission, and an account that is not root; for `run` and `settle-merge`, the result of #5 records a merge that was not confirmed and GitHub reports that pull request merged
- **WHEN** each command runs, each from that same state
- **THEN** it is as the row says, and every file in the state folder of the directory of #5 is as it was

##### Example: a state that cannot be read, or a repository inside the directory

| at `T` and in the directory of #5 | the command | it |
| --- | --- | --- |
| the state file of the run at `T` replaced by text that is not JSON | `init` without a token | exits with a code other than 0 and changes nothing |
| the state file of the run at `T` replaced by text that is not JSON | `place --issue 5` without a token | exits with a code other than 0 and changes nothing |
| a clone of the repository made at `D/fixture` with a branch `idd/5-x` | `push --cwd D/fixture --branch idd/5-x` with `K` | exits 4, and origin does not have the branch |

- **GIVEN** a rest run at `T` with candidates #5 and #9 in which `next` handed out #5 to the session that holds `K` and `init` for #5 was done in its directory `D`, and then what the first column says
- **WHEN** the command of the row runs
- **THEN** it does what the row says

#### Scenario: The computer is restarted while an issue is in flight

- **WHEN** the volume that holds `T` has another device number than when `next` handed out #5, and nobody touched the directory of #5
- **THEN** `where` prints that directory, `here` exits 0 there, and the close stage writes there with the token of the run

##### Example: the volume has another device number

| what is at the place of the directory of #5 | the command | it |
| --- | --- | --- |
| the folder `next` made | `where` with `K` | exits 0 and prints the directory |
| the folder `next` made | `here --issue 5` with `K` | exits 0 |
| the folder `next` made | `init --rest-root T` with `K` | exits 0 |
| the folder `next` made | `place --issue 5` without a token | exits 4 |
| the folder `next` made, moved there by a `next` that was ended before it said so | `next` with `K` | hands out #5 in that folder |
| a copy of it, `.git` and mark included | `where` and `here --issue 5` with `K` | exit 1; `where` says that it is not the folder the run recorded |
| a copy of it, `.git` and mark included | `reset --finish yes` with `K` | exits 4 and removes nothing |
| another clone of the same origin | `where` with `K` | exits 1 |
| a folder of another volume that has the recorded inode, the mark and the origin | the function that decides | says that it is not the folder |

- **GIVEN** a rest run at `T` with candidates #5 and #9 in which `next` handed out #5 to the session that holds `K`; then a device number in the state of the run that is not the one of the volume, and what the first column says
- **WHEN** the command of the row runs
- **THEN** it does what the row says
