## MODIFIED Requirements

### Requirement: Rest mode is selected by a closed list of argument forms

`scripts/rest-queue.py args -- <argv>` SHALL classify an `/idd-all` invocation as `rest`, `other` or `refuse` and print one JSON line with the key `mode` (and `reason` for `refuse`). It SHALL exit 0 for `rest` and `other`, and 1 for `refuse`.

Flags are `--pr`, `--no-pr`, `--review`, `--in-chain`, `--keep-branch` (#644), `--cwd <path>`, `--cwd=<path>`, `--stop <mode>` and `--stop=<mode>` (#595). The value of `--cwd` and of `--stop` is never a positional argument, whatever it looks like; whether a `--stop` value is a mode is decided by Step 0.2 of `idd-all`, not here. Every other argument that does not begin with `--` is a positional argument. A flag the single-issue pipeline reads SHALL be a flag here as well: the classification runs first, and a flag it refuses never reaches the step that reads it. The classification is this closed list, first match wins:

1. An argument that begins with `--` and is not a flag, `--cwd` or `--stop` without a value, or a positional argument that is empty or holds only white space → `refuse`.
2. Two or more positional arguments of which at least one is exactly `rest` → `refuse`.
3. No positional argument, or exactly one positional argument that is exactly `rest`: `refuse` when `--in-chain` is present, otherwise `rest`.
4. Exactly one positional argument that is exactly `last` → `refuse`, with a reason that names `rest`. `last` is the word the request for this mode first used; it is not a mode and SHALL NOT be read as the description of a new issue.
5. Anything else → `other`.

`idd-all` SHALL run this classification before any other step. On `rest` it SHALL NOT ask which issue to run. On `refuse` it SHALL print the reason and the usage and do nothing else. On `other` its behaviour is unchanged.

#### Scenario: no positional argument starts rest mode

- **WHEN** `/idd-all` is invoked with no argument, or with flags only
- **THEN** the classification is `rest` and no question about which issue to run is asked

#### Scenario: a mistyped flag does not start a run

- **WHEN** `/idd-all` is invoked with an argument that begins with `--` and is not one of the flags
- **THEN** the classification is `refuse` and nothing runs

#### Scenario: the word last does not open an issue

- **WHEN** `/idd-all` is invoked with the single argument `last`
- **THEN** the classification is `refuse` and the reason tells the user to use `rest` or no argument

##### Example: argument forms

| argv | mode | Notes |
| ---- | ---- | ----- |
| (empty) | rest | no positional argument |
| `rest` | rest | the reserved word alone |
| `--pr` | rest | flags only |
| `--review --cwd /tmp/x` | rest | flags only, `--cwd` consumes its value |
| `rest --no-pr` | rest | reserved word with a flag |
| `rest #12` | refuse | `rest` with another positional argument |
| `#12 rest` | refuse | order does not matter |
| `--in-chain` | refuse | chain-internal flag without an issue |
| `rest --in-chain` | refuse | chain-internal flag without an issue |
| `--reveiw` | refuse | unknown flag |
| `--cwd` | refuse | flag without its value |
| an empty argument | refuse | nothing to classify |
| an argument of two spaces | refuse | white space only |
| `last` | refuse | not a mode; the reason names `rest` |
| `last --pr` | refuse | the same with a flag |
| `#12` | other | one issue |
| `#12 #13` | other | explicit batch |
| `Rest` | other | the reserved word is case-sensitive |
| `rest in peace` given as one argument | other | not exactly `rest` |
| `last call for papers` given as one argument | other | not exactly `last` |
| `#12 --in-chain` | other | chain call with an issue |
| `#12 --keep-branch` | other | one issue, keeping its branch after the merge |
| `#12 --stop early` | other | one issue with a stop mode; `early` is the value of `--stop` |
| `--stop exhaustive-all` | rest | flags only, `--stop` consumes its value |
| `--stop=early rest` | rest | the reserved word with a stop mode |
| `--stop rest` | rest | `rest` is the value of `--stop`, not a positional argument |
| `--stop` | refuse | flag without its value |
| `#12 --stop --review` | refuse | `--stop` is followed by a flag, not by a value |

### Requirement: A rest run keeps its review flag

A rest run started with `--review` stops every issue at verified; a run that loses the flag merges and closes instead. The flag SHALL therefore live in the run state and reach the close stage without passing through anything a context compaction can lose.

`start` SHALL store the review flag of a new run. When it resumes a run, review is on when the stored run has it or this `start` gives it: the flag can be added to a run and cannot be dropped from it, and `start` SHALL say so when the two differ. Ending the run with `report` is the way to drop it. When `start` adds the flag to a run that has an issue in flight, it SHALL say that a close stage already running for that issue is not stopped by it: the close stage reads the flag once, when it starts. A state file that cannot be used does not lose the flag by being replaced: `start` does not replace such a file within 24 hours of its last write (requirement "Start prints the list and resumes an unfinished run").

`next` SHALL print the review flag of the run (`"review": "yes"` or `"no"`) with every issue it hands out, in flight or not. `idd-all` SHALL take the review flag of each issue from there.

The state of a rest run is below the directory the run was started in; the close stage of an issue runs in the directory of that issue. `close-stage.py init` SHALL take `--rest-root R` and `--rest-token K`, the directory the rest run was started in and the token of that run, for an issue of a rest run, and `--rest-root none --rest-token none` for any other run; both options are required, so that a value lost on the way is a usage error and not a run without its rest. With `R`, `init` SHALL refuse with a usage error, and write no run state, unless all of these hold (closed list): `--cwd`, as given and as its real path, is the place `R/.claude/worktrees/rest-<N>` of the issue `N`; the run at `R` can be read and has `N` in flight, recorded as made in that directory; and the directory is bound to the issue: its mark and its `origin` are those recorded with the issue (requirement "Each issue of a rest run runs in a directory of its own"). When all of them hold and `K` is not the token of the run, `init` SHALL exit with code 4 and write no run state. With `R`, `init` SHALL also refuse with a usage error when the path it is given is not `PR`: an issue of a rest run runs on the PR path only. With `none`, `init` SHALL decide by the place of `--cwd` alone and SHALL NOT read the run of the issue that an earlier `init` recorded at `--cwd`, which it is about to replace: it SHALL refuse with a usage error, and write no run state, when `--cwd` is in the working tree of a rest run that has `N` in flight in a directory of its own, or in the directory of an issue of such a run. `--cwd` is in the working tree of the run at `R` when it is `R` or the top of the repository that holds it, as git names it, is `R`; and in the directory of an issue of that run when that top is `R/.claude/worktrees/rest-<M>`, whatever `M` is: a folder below either is in it too, and so is a path written with other letter case on a file system that does not tell letter case apart. `init` SHALL record `R` in the run of the issue, and no token. `run` SHALL stop without merging when that record names `R` and the run at `R` cannot be read, has ended, or does not have the issue in flight in that directory, bound to it: the review flag of the issue's rest run can no longer be read.

`run` SHALL take `--rest-token K`. When the record names `R`, `run` SHALL stop without merging when `--rest-token` is not given or `K` is not the token of the run at `R`: another session has taken the run over, and the issue is that session's. Right before it asks GitHub to merge, `run` SHALL take the lock of the run at `R` (requirement "The commands of one rest run do not overlap") and read the run again, and SHALL stop without merging when it cannot get the lock within the wait, when `K` is no longer the token of the run, or when the run no longer has the issue in flight in that directory, bound to it. It SHALL hold the lock until the merge call has returned: a `start --take-over` that comes meanwhile waits for it. `run` SHALL also stop without merging when the run at `R` was stopped (`stop`), both when it starts and when it reads the run again before the merge: a stopped run hands out nothing and merges nothing more.

Every write the close stage makes to its own files at `--cwd` for an issue of a rest run SHALL be made while it holds the lock of that run, after it checked the token under that lock, so that a take-over cannot come between the check and the write. These writes are a closed list: `init` writing the run of the issue; `gate` writing the round it judged into that run, removing its previous answer file and writing its answer file for the next block (`--write-answer`, #623), and `next` writing its fix answer there (the verify stop modes, #595); `run` removing the result of an earlier close stage and writing its own result; `reset` removing both. `gate` and `next` SHALL take `--rest-token K` for that: without the token of the run, `gate` records no round, leaves the previous answer file as it is, writes no answer file and is unparseable, and `next` records no fix answer and answers stop, so that the close stage merges no round a session that was taken over judged. (The fetches the close stage makes in the clone are git's writes to the clone, not to these files.) The token is checked for every issue the run made a directory for, whether it is in flight or recorded since: a session that was taken over writes nothing for its issue also after the session that holds the run recorded it. A command that cannot get the lock within the wait SHALL write nothing: `init` and `reset` exit with code 4, and `run` exits with code 3 without merging. The one exception is the result of a `run` that merged: it is written whatever the token is by then, because it records a merge made with the token of the run under its lock, and the confirmation of the close (`confirm-close`) reads it.

A session that was taken over writes nothing for the issue. `run` SHALL write nothing and remove nothing at `--cwd`, and exit with code 3 and say why, when it was given no token or a token that is not the token of the rest run that the record names or that has the issue in flight at `--cwd`. `close-stage.py reset --cwd D --issue N` SHALL take `--rest-token K`, and SHALL exit with code 4 and remove nothing when `D` is the directory of issue `N` that a rest run has in flight there and `K` is not the token of that run.

`close-stage.py init` records the run of one issue, and `close-stage.py run` merges when that record says review is off. `init` SHALL refuse to record review as off for an issue that a rest run with review on has in flight: it SHALL exit with a usage error and write no run state, so that `run` finds none and stops at verified. Its message SHALL name both ways out: give `--review yes`, or, when the issue was named by a person while that rest run is unfinished, end the rest run first. `run` SHALL stop without merging for an issue that such a run with review on has in flight, whatever the record of that issue says: the flag can be added to the run after `init` recorded the issue. `run` reads that state once, when it starts.

`close-stage.py rest-review --cwd C --repo O/R --issue N` SHALL print the reading as one word. This list is closed.

- `on`: the run of the issue at `C` names a rest root `R`, `C` is the place of `N` below `R`, and the run at `R` has review on and `N` in flight in `C`, bound to it.
- `off`: the run of the issue at `C` names a rest root whose run has review off and `N` in flight in `C`, bound to it; or it names none, or there is no run of the issue at `C`, and no rest run has `N` in flight in `C` or at `C`.
- `elsewhere`: the run of the issue at `C` names no rest root, or there is none, and a rest run has `N` in flight in a directory of its own, and `C` is in the working tree of that run or in the directory of one of its issues (as for `init` above). The pipeline of the issue then runs in the wrong place, or without its rest root.
- `unreadable`: the run of the issue names a rest root whose run cannot be read, has ended, or does not have `N` in flight in `C`, bound to it, or `C` is not the place of `N` below it; or a state file of a rest run that was changed in the last 24 hours is not a usable state.

`rest-review` reads and takes no token. `init` with `--rest-root none` SHALL refuse as said above whatever the review value, and its message SHALL name the directory the issue runs in. `unreadable` does not change what `init` does. `run` SHALL stop without merging for `elsewhere` and for `unreadable`, and its reason SHALL say which. Phase 5 of `idd-all` SHALL take the review of a rest run from that command and from nowhere else, and SHALL treat every word other than `off` as review: the close stage stops at verified for it, so the body of the pull request does not promise a merge.

The 24 hours count from the last time the rest run wrote its state, which it does at every hand-out and record; a run that has written nothing for that long is over as far as this check goes, as it is for `start`. Whether a file at the place of a state can be read is decided in one place, for `rest-queue.py` and `close-stage.py` alike (`scripts/lib/reststate.py`): both open a state file through one function that does not follow a symbolic link, does not wait on a file that is not a regular file (a FIFO), accepts only a regular file and takes the age from the file itself; neither reads a state file or a state folder that is a symbolic link; and a file that `start` stops on is a file whose review flag the close stage does not take either, however its `review` entry reads. A state file that is a symbolic link counts as a file that cannot be used: one changed in the last 24 hours makes `start` stop and the close stage stay at verified, and an older one is replaced by a new run.

#### Scenario: the flag is printed for an issue in flight

- **WHEN** a run started with `--review yes` handed out #5 and `next` is called again before an outcome is recorded
- **THEN** `next` prints #5 with `in_flight` true and `"review": "yes"`

##### Example: the review flag across a resumed run

| the unfinished run was started with | this start gives | review of the run afterwards | start says the flag differs |
| --- | --- | --- | --- |
| `--review yes` | `--review yes` | yes | no |
| `--review yes` | `--review no` | yes | yes |
| `--review no` | `--review yes` | yes | yes |
| `--review no` | `--review no` | no | no |

- **GIVEN** a run state less than 24 hours old that was started as the first column says, and candidate #5
- **WHEN** `start --path PR` runs with the flag of the second column, and then `next`
- **THEN** `next` prints the review of the third column, and `start` printed a line about the flag exactly when the fourth column says yes

##### Example: the close stage cannot be told that review is off

| the rest run at `T` | `init --issue 5` runs in | `--rest-root` | `--review` | exit | a run state for #5 exists there |
| --- | --- | --- | --- | --- | --- |
| review on, #5 in flight | the directory of #5 | `T` | `no` | 64 | no |
| review on, #5 in flight | the directory of #5 | `T` | `yes` | 0 | yes |
| review off, #5 in flight | the directory of #5 | `T` | `no` | 0 | yes |
| review off, #5 in flight | the directory of #5 | `none` | `no` | 64 | no |
| review off, #5 in flight | `T` | `none` | `no` | 64 | no |
| review on, #5 in flight | `T` | `none` | `yes` | 64 | no |
| review on, #9 in flight | `T` | `none` | `no` | 0 | yes |
| none | `T` | `none` | `no` | 0 | yes |
| none | `T` | `T` | `no` | 64 | no |

- **GIVEN** a repository at `T` with the rest run of the first column
- **WHEN** `close-stage.py init` runs for issue 5 with `--cwd` as the second column says and the `--rest-root` and the review value of the next two columns, `--rest-token` the token of the run where `--rest-root` is `T` and `none` where it is `none`, and otherwise valid arguments
- **THEN** the exit code and the run state of #5 are those of the row; in the rows that give `none` with #5 in flight the message names the directory of #5

##### Example: init binds the issue to its directory

| after `next` handed out #5 at `T` | `init --issue 5` in the directory of #5 with | exit | the run of #5 there afterwards |
| --- | --- | --- | --- |
| nothing | `--rest-root T` and the token of the run | 0 | names `T` |
| nothing | `--rest-root T` and another token | 4 | none |
| the directory of #5 was moved away and another clone of the same `origin` was put at its place | `--rest-root T` and the token of the run | 64 | none |
| `origin` of the directory of #5 was set to another URL | `--rest-root T` and the token of the run | 64 | none |
| a folder `U` outside `T` is given as `--rest-root` | `--rest-root U` and the token of the run | 64 | none |
| an `init --rest-root T` succeeded | `--rest-root none` | 64 | names `T` |

- **GIVEN** a run at `T` with candidate #5, and what the first column says
- **WHEN** `close-stage.py init` runs for issue 5 in the directory of #5 with the options of the second column and `--review no`
- **THEN** the exit code and the run of #5 in that directory are those of the row

##### Example: the close stage sees a rest run from anywhere in its working tree

| `--cwd` of `init --issue 5 --rest-root none` and of `rest-review --issue 5` |
| --- |
| `T/sub`, a folder below the top `T` |
| `T/.claude/worktrees/rest-5/sub`, a folder below the directory of #5 |
| `T/.claude/worktrees/rest-9`, the directory of #9, which the run recorded before it handed out #5 |
| `T` written with other letter case, on a file system that does not tell letter case apart |

- **GIVEN** a rest run at `T` with review on in which #5 is in flight, and the folder of the row
- **WHEN** `close-stage.py init` with `--rest-root none --rest-token none --review no` and `close-stage.py rest-review` run for issue 5 with that folder as `--cwd`
- **THEN** `init` exits 64 and writes no run state there, and `rest-review` prints `elsewhere`

##### Example: a session that was taken over writes nothing for its issue

- **GIVEN** a rest run at `T` in which #5 is in flight, an `init --rest-root T` for #5 that succeeded in its directory, a result file of an earlier close stage of #5 there, and then a `start --take-over`
- **WHEN** `close-stage.py reset` and `close-stage.py run` for #5 run in the directory of #5 with the token of the start before the take-over, and `reset` once without a token
- **THEN** `reset` exits 4 both times; `run` exits 3 and says that another session has taken the rest run over; and the run state and the result file of #5 there are as they were

##### Example: an issue of a rest run runs on the PR path only

- **GIVEN** a rest run at `T` in which #5 is in flight
- **WHEN** `close-stage.py init --rest-root T` with the token of the run runs for #5 in its directory with `--path direct-commit`
- **THEN** it exits 64 and writes no run state

##### Example: the close stage of a session that was taken over

| `close-stage.py run --issue 5` in the directory of #5 | it |
| --- | --- |
| with the token of the run | does not give the reason of the other rows |
| without `--rest-token` | exits 3, and its reason says that no token of the rest run was given |
| with the token of a `start` before a `start --take-over` | exits 3, and its reason says that another session has taken the rest run over |
| with the token of the run, while a `start --take-over` runs as the close stage waits for CI | exits 3 without asking GitHub to merge, and its reason says that another session has taken the rest run over |
| with the token of the run, while another command holds the lock of the run for longer than the wait | exits 3 without asking GitHub to merge, and its reason says that the lock of the rest run is held |
| with the token of the run, after the session that holds it called `stop` | exits 3, and its reason says that the rest run was stopped |
| with the token of the run, while `stop` runs as the close stage waits for CI | exits 3 without asking GitHub to merge, and its reason says that the rest run was stopped |

- **GIVEN** a rest run at `T` with review off in which #5 is in flight, an `init --rest-root T` for #5 that succeeded in its directory, and a pull request of #5 with a clean verify report and checks that pass
- **WHEN** `close-stage.py run` runs as the row says
- **THEN** it does what the row says

##### Example: review added while an issue is in flight

| the run is resumed with | `close-stage.py run` for #5 in its directory |
| --- | --- |
| `--review yes` | exits 3, and its reason says that the rest run has `--review` |
| `--review no` | does not give that reason |

- **GIVEN** a rest run started with `--review no` in which #5 is in flight, and a `close-stage.py init --rest-root T` for #5 with `--review no` that succeeded in the directory of #5
- **WHEN** `start --take-over` runs with the flag of the first column, and then `close-stage.py run` for #5 with the token that `start` printed
- **THEN** the close stage does what the row says

##### Example: gate records a round of a rest issue only with the token of the run

- **GIVEN** a rest run at `T` with review off in which #7 is in flight, an `init --rest-root T` for #7 that succeeded in its directory, and a pull request of #7 with a clean verify report and checks that pass
- **WHEN** `close-stage.py gate` runs for #7 in its directory with a token that is not the run's, and then `gate` and `run` with the token of the run
- **THEN** the first `gate` exits 2, says that the round record could not be written, and the run of #7 holds no round; with the token, the round is recorded and `run` merges

##### Example: the close stage writes under the lock of the run

| while another command holds the lock of the run at `T` | the command | afterwards |
| --- | --- | --- |
| for longer than the wait | `init --rest-root T` for #5 in its directory | it exits 4, and no run of #5 is there |
| for longer than the wait | `reset` for #5 in its directory, with the token of the run | it exits 4, and the run and the result of #5 there are as they were |
| for longer than the wait | `run` for #5 in its directory, with the token of the run | it exits 3, and the result of an earlier close stage of #5 there is as it was |
| no command; `init --rest-root T` for #5 is made to wait after it checked the token, holding the lock, and a `start --take-over` starts meanwhile | `init` | `init` exits 0 and writes the run of #5, and the take-over ends after it |

- **GIVEN** a rest run at `T` in which #5 is in flight, run with a wait of a few seconds for the lock (test hook `IDD_REST_LOCK_WAIT`), and for the `reset` and `run` rows an `init --rest-root T` for #5 that succeeded and a result file of an earlier close stage of #5
- **WHEN** the command of the row runs as the row says (test hook `IDD_REST_SLEEP_LOCKED`)
- **THEN** the outcome is that of the row

#### Scenario: a rest run state that cannot be read stops the close stage

- **WHEN** #5 is in flight in a rest run, `close-stage.py init --rest-root T` for #5 succeeded in its directory, the rest run state is then overwritten with text that is not JSON, and `close-stage.py run` for #5 runs
- **THEN** it exits 3 and its reason says that the review flag of that run is unknown

##### Example: the review flag of a rest run has one reader

| the state file of the rest run at `T` | the run of #5 in its directory | `close-stage.py rest-review --issue 5` there |
| --- | --- | --- |
| none | none | `off` |
| written by `start --review yes` and `next`, #5 in flight | recorded with `--rest-root T` | `on` |
| written by `start --review no` and `next`, #5 in flight | recorded with `--rest-root T` | `off` |
| written by `start --review no` and `next`, #5 in flight | none | `elsewhere` |
| a usable state with review on and #5 in flight, last written 25 hours ago | recorded with `--rest-root T` | `unreadable` |
| written an hour ago, review `false`, #5 in flight, without its `version` | recorded with `--rest-root T` | `unreadable` |
| the same without its `path` | recorded with `--rest-root T` | `unreadable` |
| the same without its `default` | recorded with `--rest-root T` | `unreadable` |
| written just now, not JSON | recorded with `--rest-root T` | `unreadable` |
| a symbolic link to a usable state with review off and #5 in flight | recorded with `--rest-root T` | `unreadable` |
| deleted by `report` after the run of #5 was recorded | recorded with `--rest-root T` | `unreadable` |
| written by `start --review no` and `next`, #5 in flight; the directory of #5 then moved to `U` with a symbolic link to `U` at its place | recorded with `--rest-root T`, asked in `U` | `unreadable` |
| a FIFO | none | returns `unreadable` without waiting |

- **GIVEN** the state file and the run of #5 of the row, the run of #5 written by `close-stage.py init --review no` before the state file was brought into the state of the row
- **WHEN** `rest-review` runs in the directory of #5 (or where the row says); and, for the rows with `version`, `path` and `default` missing, `rest-queue.py start` at `T` and `close-stage.py run --issue 5` in the directory
- **THEN** `rest-review` prints the word of the row; for those three rows `start` exits 3 and `run` stays at verified and says that the review flag is unknown; `rest-review` at `T` prints `elsewhere` in the second and the third row; the line of `skills/idd-all/SKILL.md` that sets `REST_REVIEW` calls `close-stage.py rest-review`, and no line of the skill reads the state file of the rest run with `jq`; and that line together with the one after it, run as they are written with the review of the issue set to no, leave it at no for `off` and for no file, and make it yes for `on`, for `elsewhere` and for `unreadable`

##### Example: a run that is gone stops the close stage of a rest issue

| after `init --rest-root T` for #5 succeeded in its directory | `close-stage.py run` for #5 |
| --- | --- |
| nothing happens | does not give the reason of the other rows |
| the run is resumed with `--review yes` and ended with `report` | exits 3, and its reason says that the rest run of the issue cannot be found |
| the run is ended with `report`, and a new run hands out #9 | exits 3, and its reason says that the rest run of the issue cannot be found |

- **GIVEN** a rest run at `T` started with `--review no` in which #5 is in flight, and a `close-stage.py init --rest-root T` for #5 with `--review no` that succeeded in the directory of #5
- **WHEN** what the row says happens (a resumed run is taken over with `start --take-over`), and then `close-stage.py run` for #5 runs there with the token of the last `start`
- **THEN** the close stage does what the row says


<!-- @trace
source: idd-478-fix12
updated: 2026-11-22
code:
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


<!-- @trace
source: idd-478-fix12b
updated: 2026-11-22
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

### Requirement: The commands of one rest run do not overlap

`rest-queue.py` `start`, `next`, `record`, `stop` and `report` SHALL each hold an exclusive lock on the file `idd-all-rest.lock` in the state folder of the run, from before they read the run state until after their last write. Without it, two sessions that call the helper for the same run at the same time each act on a state the other is about to replace: a `next` can hand out an issue whose directory the other `next` is making, and a `record` that read the state before a `start --review yes` can write review off again. The lock file SHALL be opened without following a symbolic link. A command that finds the lock held SHALL wait for it, at most 30 seconds, and SHALL then exit with code 4 and a reason line that says another rest command for this run is going on and that two sessions are not to run the same rest run. Code 4 means that another session has this run, or may have it: the lock is held, a token is not the run's, or `start` without `--take-over` found an unfinished run. It is not a failure of the run: `idd-all` SHALL end the invocation and SHALL NOT call `stop` or `report`, which would end the run of the other session, and SHALL NOT call `next` again. `here`, `where`, `list` and `close-stage.py rest-review` read and do not take the lock; the close stage takes it for each write it makes for an issue of a rest run and right before the merge (requirement "A rest run keeps its review flag"). Both helpers take the lock through one function.

A run is run by one session: the one that holds its token (requirement "Start prints the list and resumes an unfinished run"). Every command of `rest-queue.py` other than `args`, `list` and `start` — `next`, `where`, `here`, `record`, `stop` and `report` — SHALL be given the token as `--token`, and SHALL exit with code 4 and change nothing when it is not the token of the run. So SHALL `close-stage.py init` with a rest root, and `close-stage.py reset` in the directory of an issue that a rest run made; `close-stage.py run` for such an issue, or for an issue whose record names a rest root, SHALL stop without merging and write nothing; and `close-stage.py gate` and `close-stage.py next` SHALL write nothing into the run of such an issue (requirement "A rest run keeps its review flag"). These are the commands that change a rest run or what the close stage holds or does for an issue of one. `close-stage.py rest-review` only reads the state of a rest run and prints a word, and `init` and `run` read it to refuse: they take no token for that. `close-stage.py confirm-close` and `close-stage.py delete-branch` (#644) act on a merge that `run` made with the token of the run, holding its lock: they take no token, and the session that made the merge finishes it, as it runs `/idd-close` (requirement "idd-all runs rest mode as a loop over the single-issue pipeline"). A command that only refuses or reports does not need the token; every command of either helper is in one of these lists, which are closed, and a check of this capability SHALL find a command that is in none. Both helpers SHALL compare a token in one function. `start --take-over` is the only way to take a run over; the session that had it ends its invocation at its next command.

#### Scenario: a second command waits for the first

- **WHEN** a `next` holds the lock and another `next` for the same run starts
- **THEN** the second waits, and when the first has handed out #5 the second prints #5 with `in_flight` true and removes nothing

##### Example: two sessions at the same run

| while the first command holds the lock | the second command | afterwards |
| --- | --- | --- |
| `next`, which hands out #5 and, still holding the lock, waits while `notes.txt` is written into its directory (test hook `IDD_REST_SLEEP_AFTER_MAKE`) | `next`, started before `notes.txt` is written | the second prints #5 with `in_flight` true; `notes.txt` is still there |
| `record --issue 5`, held for a second after it read the run state | `start --review yes` | the run state has review on |
| a lock held for longer than the wait | `next` | the second exits 4; its reason line says another rest command for this run is going on; the run state is unchanged |

- **GIVEN** a run at `T` with candidates #5 and #9, run with a wait of a few seconds for the lock (test hook `IDD_REST_LOCK_WAIT`)
- **WHEN** the two commands of the row run at the same time
- **THEN** the outcome is that of the row

##### Example: every command of a run takes its token

- **GIVEN** a run at `T` in which #5 is in flight, and the commands that `rest-queue.py` and `close-stage.py` dispatch, read from the helpers themselves
- **WHEN** every command of `rest-queue.py` other than `args`, `list` and `start` runs with a token that is not the run's, and once without a token; and `close-stage.py init --rest-root T` for #5 in its directory runs with a token that is not the run's
- **THEN** each exits 4 with a token that is not the run's, and with a usage error without one; the bytes of the run state are those before; every command of `rest-queue.py` is `args`, `list`, `start` or one of the commands that take a token; and every command of `close-stage.py` is `init`, `run`, `reset`, `gate`, `next`, one of the commands that do not change what the close stage holds for an issue of a rest run (`rest-review`, `pr-check`), or one of the commands that act on a merge the close stage already made (`confirm-close`, `delete-branch`)


<!-- @trace
source: idd-478-fix12
updated: 2026-11-22
code:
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


<!-- @trace
source: idd-478-fix12b
updated: 2026-11-22
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->
