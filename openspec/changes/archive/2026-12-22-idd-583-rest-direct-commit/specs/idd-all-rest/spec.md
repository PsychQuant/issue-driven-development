## ADDED Requirements

### Requirement: A rest run takes one path for all its issues

A rest run SHALL take one of two paths, and this list is closed: `PR`, which is unattended, and `direct-commit`, which is attended (#583). `start` SHALL store the path in the run state, `next` SHALL print it as `path` with every issue, and every issue of the run SHALL take it. A resumed run keeps its path. The path is resolved by the one table of every `/idd-all` run (capability `idd-pr-hitl-modes`), whose default stays `PR`: a rest run is on the direct-commit path only when the user chose it, with `--no-pr`, with `pr_policy: never`, or as the answer to the question of `pr_policy: ask`. A path that is only what a run was downgraded to starts no rest run. In a Claude Code cloud session rest mode is refused on either path (capability `cloud-session-runtime`).

On the direct-commit path an issue SHALL run in a directory of its own like any other, on the default branch of that clone; no branch and no pull request is made for it. The questions of its steps are asked as in an attended run that names the issue. When its verify is clean and every guardrail of the direct-commit path holds, the close stage SHALL push its commits to the default branch of `origin`, and `idd-all` closes the issue. The commits of an issue that stops SHALL stay in its directory: no step pushes them, the clean-up of the issue and `record` leave them there, and since the directory of the following issue is a new clone of `origin`, no push of another issue holds them. When `origin` has commits the directory does not, the close stage SHALL stop the issue at verified; it SHALL NOT rebase and SHALL NOT push with force.

Before that push the close stage SHALL check the token of the run again, holding the lock of the run, as before a merge (requirement "A rest run keeps its review flag"), and SHALL hold the lock until `git push` returned: a session that was taken over pushes nothing, and a take-over cannot come between the check and the push. The push SHALL name the verified commit and the default branch and take no tag and no submodule with it, whatever the git configuration says.

An issue on this path has no branch that shows how far it came. For an issue in flight, `next` SHALL therefore print two more fields. `ahead` is the number of commits the default branch of its directory has that the default branch of `origin`, as of the last fetch or push there, does not have, and `null` when git cannot count them; `next` fetches nothing for it. `resume` is one of three words, and this list is closed:

- `close-stage`: the result of the close stage there says that a push was made (`status` `pushed`) or started (`push_attempted` true).
- `start`: `ahead` is 0, and neither a run nor a result of the issue is recorded there.
- `phase`: everything else, a count or a file that cannot be read included.

`idd-all` SHALL continue the issue in the same directory and keep its commits (the maintainer's decision of 2026-12-22, #583).

`close-stage.py run` SHALL find a push that this run of an issue of a rest run already made, as it finds a merge: when the result at `--cwd` was written by the same run (its `run_id`) and says `pushed`, it SHALL answer pushed from that result; when it says that a push was started, `run` SHALL fetch the default branch of `origin` and answer pushed when that branch holds the commit, go on as if no push had been started when it does not, and stop and keep the result when that cannot be read. It SHALL push nothing for an answer it finds this way. The result written before the push SHALL hold what the result of a push holds apart from the push itself.

#### Scenario: an issue that stops leaves its commits behind

- **GIVEN** a rest run on the direct-commit path in which #5 stopped at verified with two commits
- **WHEN** #9 is handed out, implemented and pushed
- **THEN** the default branch of `origin` gets the commits of #9 and none of #5, and the report names the two commits of #5 as not pushed, under its directory

##### Example: a rest run on the direct-commit path

| in the directory of the issue in flight | `next` prints `ahead` | `resume` |
| --- | --- | --- |
| nothing yet | 0 | `start` |
| no commit, and the run of the issue is recorded | 0 | `phase` |
| two commits | 2 | `phase` |
| two commits, and a result with `push_attempted` true | 2 | `close-stage` |
| two commits, and a result with `push_attempted` `refused` | 2 | `phase` |
| no ref for the default branch of `origin` | `null` | `phase` |

- **GIVEN** a run at `T` started with `--path direct-commit --requested-path direct-commit`, and the directory of the issue as the row says
- **WHEN** `next` is called
- **THEN** it prints the issue with `in_flight` true, `path` as `direct-commit` and the values of the row, also after a `start --take-over`

##### Example: the push of an issue of a rest run on the direct-commit path

| `close-stage.py run` in the directory of #7 | `origin/main` afterwards |
| --- | --- |
| with the token of the run | the verified commit; the lock of the run was held while `git push` ran, and no tag was pushed |
| with the token of the run, taken over while the checks ran | as before; the reason says that another session has taken the run over and that nothing is pushed |
| with the token of a `start` before a take-over, or without a token | as before |
| with the token of the run, which was stopped while the checks ran | as before; the reason says so |
| with the token of the run, while another command holds its lock from the checks on, longer than the wait | as before; the reason says that the token cannot be checked again before the push |
| with the token of the run, when `origin/main` has a commit the directory does not | as before; the commits of #7 are where they were |
| with the token of the run, when a commit there references another issue only | as before; the reason names the commit |

- **GIVEN** a rest run on the direct-commit path with #7 in flight, a clean verify report and checks that pass
- **WHEN** `close-stage.py run` runs as the row says
- **THEN** `origin/main` is what the row says, and in every row but the first the commit of #7 is still on `main` in its directory

##### Example: the close stage finds the push it already made

| the result of #7 in its directory | `run` answers |
| --- | --- |
| `pushed`, of this run | `pushed`, with the same `done_at` |
| a push was started, and `origin/main` holds the commit | `pushed`, also for the session that took the run over; the result then says so |
| a push was started, and `origin/main` does not hold the commit | goes on, and pushes it |
| a push was started, and `origin` cannot be read | `stopped` with `push_attempted` true, and the result is kept |

- **GIVEN** a rest run on the direct-commit path with #7 in flight, and the result of the row
- **WHEN** `close-stage.py run` runs with the token of the run
- **THEN** it answers as the row says

##### Example: a resumed run keeps its path

- **GIVEN** an unfinished run on one path
- **WHEN** `start --take-over` runs with the other path
- **THEN** it exits 3, its reason line names both paths, and the run state is unchanged

## MODIFIED Requirements

### Requirement: Each issue is attempted at most once per run

`rest-queue.py next` SHALL re-read the open issues and hand out the first issue of the run order that this run has not handed out before, recording it in the run state as in flight at that moment. When no such issue exists it SHALL print `done`. While an issue is in flight and has no recorded outcome, `next` SHALL hand out that same issue again with `in_flight` true and SHALL NOT hand out another one. With it, `next` SHALL print the directory of that issue as `dir`, and as `branch` the branch that is checked out in that directory when it is a branch of that issue (`idd/<N>` or `idd/<N>-…`), or `null` otherwise. With every issue it hands out, in flight or not, `next` SHALL print the path of the run as `path`; for an issue in flight on the direct-commit path it SHALL also print `ahead` and `resume` (requirement "A rest run takes one path for all its issues").

An issue opened after the run started SHALL be handed out by a later `next` when it is a candidate.

`next` does not look at what the working tree at `--cwd` holds: the issue runs in a directory of its own (requirement "Each issue of a rest run runs in a directory of its own").

Rest mode does not take over work that exists. Before it hands out a candidate, `next` SHALL ask three things, in this order, and SHALL hand the issue out only when none of them finds work. This list is closed.

1. A local branch of that issue in the repository at `--cwd` (`idd/<N>` or `idd/<N>-…`): the reason is `existing work: local branch <name>`.
2. A directory at the place of that issue's directory that this run did not record for it: the reason is `existing work: directory <path>`, followed by the statement that rest mode removes no directory and that a person is to look at it and delete it.
3. The existing-work check of the single-issue pipeline (`scripts/check-existing-work.sh`), the only implementation of that question. `next` SHALL hand the issue out only when the verdict is `clear`. For `resume` and `blocked` the reason is `existing work: ` followed by the reason the check gave. For every other answer (the verdict `unknown`, a check that failed, an answer that cannot be read) the reason is `existing work: could not be determined` followed by what the check said: a lookup that was not completed does not show that there is no work.

In each of these cases `next` SHALL record the issue as stopped with that reason and go on to the following candidate. When git cannot be asked, `next` SHALL exit with code 3.

#### Scenario: an issue that stopped is not handed out again

- **WHEN** an issue was handed out and recorded as stopped, and it is still an open candidate
- **THEN** no later `next` of the same run hands it out

##### Example: a spawned issue is picked up

- **GIVEN** a run whose candidates are #5 and #9
- **WHEN** #5 is handed out and recorded as stopped, then #9 is handed out and recorded as closed, and a new candidate #12 exists by then
- **THEN** the three `next` results after the first are 9, 12 and `done`

##### Example: the in-flight issue is repeated

- **GIVEN** a run at `T` in which `next` handed out #5 and no outcome was recorded
- **WHEN** `next` is called again
- **THEN** it prints #5 with `in_flight` true, `dir` as `T/.claude/worktrees/rest-5`, `branch` as `null`, `path` as `PR`, `review` as `no` and no `token`, and the run state still holds exactly one attempt

##### Example: an issue with a local branch is recorded, not handed out

- **GIVEN** a run whose candidates are #5 and #9, in a repository that has the local branch `idd/5-old`
- **WHEN** `next` is called
- **THEN** it hands out #9, the run state holds #5 as stopped with the reason `existing work: local branch idd/5-old`, and no directory was made for #5

##### Example: the in-flight issue names its branch

- **GIVEN** a run in which `next` handed out #5, no outcome was recorded, and the directory of #5 is on the branch `idd/5-x`
- **WHEN** `next` is called again
- **THEN** it prints #5 with `in_flight` true and `branch` as `idd/5-x`

##### Example: existing work on GitHub is found by next

| GitHub and `origin` hold for #5 | `next` | the reason recorded for #5 |
| --- | --- | --- |
| nothing | hands out #5 | — |
| an open pull request #12 whose body has the line `Refs #5` | hands out #9 | begins with `existing work: ` and names pull request #12 |
| a branch `idd/5-x` on `origin` with one commit of its own | hands out #9 | begins with `existing work: ` and names `idd/5-x` |
| nothing, and the list of open pull requests cannot be read | hands out neither #5 nor #9 | begins with `existing work: could not be determined`, for #9 as well |

- **GIVEN** a run whose candidates are #5 and #9, and GitHub and `origin` as the row says
- **WHEN** `next` is called
- **THEN** it does what the row says; when #5 is not handed out, no directory was made for it and the run state holds it as stopped with the reason of the row

### Requirement: Start prints the list and resumes an unfinished run

`rest-queue.py start --path P [--requested-path Q] --review yes|no` SHALL print the number of open issues, the issue numbers of every class, and the run order, before any issue is handed out. It SHALL print issue numbers only, no issue titles. The run order it prints SHALL hold only the candidates that have neither a local branch in the repository at `--cwd` (`idd/<N>` or `idd/<N>-…`) nor a directory at the place of their directory. The candidates that have one SHALL be printed on a line of their own, which says that they are recorded as existing work when their turn comes. `start` SHALL also say that a candidate with a pull request or a branch on GitHub is recorded as existing work when its turn comes. Every reason and every time it prints from the run state SHALL be on one line, without control characters and no longer than the helper's limit for a reason, whatever the state file holds. A path it prints from the run state is printed as it is, neither shortened nor with its white space folded; a state that holds a path with a character that cannot be printed as it is, is not a state this helper can use.

`--cwd` SHALL be the top of its repository. `start` SHALL exit with code 3 before it writes anything, the state folder included, when the real path of `--cwd` is not the real path of the top of the repository that holds it, and its reason line SHALL name that top. It SHALL also exit with code 3, writing nothing, when the path of that top has a character that cannot be printed as it is (a control character, or a byte that is not UTF-8): the report names directories by their paths, and a path that cannot be shown exactly cannot be looked at and deleted. `next` SHALL refuse such a `--cwd` in the same way. The state of a run is then always where the directories of its issues show it: `R/.claude/worktrees/rest-<N>` belongs to the run whose state is below `R`.

`P` is the path that `idd-all` resolved for this invocation, `PR` or `direct-commit`, and `Q` the path it asked for before anything could downgrade it (requirement "A rest run takes one path for all its issues"). When `P` is neither, `start` SHALL exit with code 3 and write nothing. `P` as `direct-commit` without `Q` is a wrong call (code 2). When `Q` is not `P`, the path was downgraded because the ralph-loop plugin is missing, and nobody chose it: `start` SHALL exit with code 3, write nothing, and print a reason line that names both paths and what a person can do: install the plugin and give the same command again, or give it with `--no-pr`, in place of `--pr` when the command has it, and the other flags kept, when the issues are to be pushed to the default branch with a person present. The reason line SHALL NOT hold a complete `/idd-all` command line: a command copied from it would lose the flags of the invocation. A new run SHALL read the default branch of the repository from GitHub and store it in the run state together with the path; `next` makes every directory on that branch. A new run SHALL also store the URL of `origin` of the repository at `--cwd`, as git reports it there (`git remote get-url --all origin`), and SHALL exit with code 3 and begin no run when git reports none or more than one, or when a fetch or push URL of that `origin` does not name the repository given as `--repo` (`github.com/<owner>/<name>`, letter case aside, with or without `.git`: the same check, in one function, as the one the close stage makes before a merge; under the test suite an absolute local path stands for a URL of github.com when its last two names are `<owner>/<name>`): `next` makes every directory from that URL, whatever `origin` of that repository says later. A resumed run keeps the default branch and the URL it stored.

When the working tree holds the state of a run of the same repository whose last recorded activity (start, hand-out, record or stop) is less than 24 hours old and that was not ended by `report`, the run is unfinished, and a session may be running it. `start` without `--take-over` SHALL then exit with code 4, change nothing, and say that an unfinished rest run is in this working tree, when it was last active, and that it is taken over with `start --take-over` when no other session runs it (requirement "The commands of one rest run do not overlap"). `start --take-over` SHALL resume it: the recorded attempts and a recorded stop are kept, and the attempts are not handed out again. When `P` is not the path of that run, it SHALL exit with code 3, change nothing, and name both paths instead: a run keeps its path. Otherwise `start` SHALL begin a new run with no attempts, with or without `--take-over`. A state file whose start time cannot be read as a time, with an attempt that has no reason, without a stored default branch, a stored URL of `origin`, a stored review flag or the stored digest of a token, with a version this helper does not know, or whose stored path is neither `PR` nor `direct-commit`, is not a state this helper can use. Nor is a state that names a path that is not one of the run whose working tree holds it (requirement "Each issue of a rest run runs in a directory of its own"): it was copied or moved there from another working tree.

Every `start` that begins or resumes a run SHALL choose a new token for the run at random, print it once, on a line of its own that begins with `token: `, and store only its SHA-256 digest in the run state. From then on the token of an earlier `start` no longer counts. No other command prints a token, and no file holds one. `start` SHALL write the new state into place only after its whole output was written and flushed: when the output cannot be written, it SHALL exit with code 3 and leave the run state as it was, so that the token of the run is still the one before (the one function that `report` uses for its output).

`start` SHALL also exit with code 3 and begin no run when the file that the record of the verify stop modes (#603) would be written to is below the working tree the run is started in: `IDD_STOP_LOG` when it is set, and the default file `~/.claude/.idd/stop-mode-runs.jsonl` when it is not. A relative `IDD_STOP_LOG` SHALL be refused as well: the close stage of each issue resolves it in the directory of the issue, which is below that working tree. A file is below the working tree when a folder on its path, as it is written or with its links followed, is the folder of the working tree, compared as folders (device and inode): another letter case of that folder on a file system that does not tell letter case apart names it too.

A state file that this helper cannot use and that was written in the last 24 hours SHALL make `start` exit with code 3 and leave the file as it is: the review flag of that run cannot be read, and a new run in its place would drop it. The reason line SHALL name the file and say that it is to be deleted when no rest run is going on in this working tree. A state file of a run that the previous version of this helper wrote (version 6, without the URL of `origin`) is such a file, and so is a state copied from another working tree. A state that can be read and belongs to a run for another repository is not such a file. Repository names are compared without regard to letter case, as GitHub compares them. When the last activity of that run is less than 24 hours old, it is unfinished as well: `start` without `--take-over` SHALL exit with code 4, change nothing, and name its repository; `start --take-over` SHALL replace it with a new run for this repository, say whose it was, and first print what it left, as for a run that was never ended with its report. An older one is replaced by a new run in the same way without `--take-over`, and `start` does not say of it that it is older than 24 hours. A state file older than 24 hours is replaced by the new run. When that file can be read and its run was not ended by `report`, `start` SHALL first print what that run left and nobody was told: every path of the closed list of the report (requirement "Report lists what happened and ends the run") that its attempts name and at which something still is, whether or not the directory was finished.

`start` does not look at what the working tree at `--cwd` holds, and a new run begins on whatever branch it is on, with or without changes (requirement "A rest run leaves the working tree it was started in as it was").

Before it reads anything, `start` SHALL ask git whether files in `.claude/.idd/state/` would be ignored in this working tree, for the run state file and for the unattended marker in the same folder. When git would not ignore one of them, or the working tree is not a git working tree, `start` SHALL exit with code 3 and a reason line that names the folder and says how to ignore it, and SHALL write nothing: an untracked state file would show in the working tree the run was started in.

To decide the class `outsider`, the helper asks GitHub who has write access to the repository. GitHub answers that question only to an account that has write access itself. When the account that runs `idd-all` is refused (HTTP 403, other than a rate limit), the command SHALL exit with code 3 and its reason line SHALL say that rest mode needs an account with write access to the repository.

#### Scenario: calling start twice does not reset the run

- **WHEN** `start --take-over` is called during a run, after one issue was recorded
- **THEN** the recorded attempt is still present and `next`, with the token that `start` printed, does not hand that issue out

##### Example: resume within 24 hours

- **GIVEN** a run state whose last activity was 2 hours ago, in which #5 is recorded as stopped, and candidates #5 and #9
- **WHEN** `start --take-over` and then `next` are called
- **THEN** `start` says the run is resumed with 1 attempt, and `next` hands out #9

##### Example: an unfinished run is taken over only with --take-over

- **GIVEN** a run at `T` that `start` began, printing the token `K`, and in which `next` handed out #5
- **WHEN** `start` runs again without `--take-over`, then `start --take-over`, which prints the token `L`, and then `next` with `K` and `next` with `L`
- **THEN** the first `start` exits 4, its reason line says that an unfinished rest run is in this working tree and names `start --take-over`, and the bytes of the run state file are those before it; the second exits 0 and prints `L`, which is not `K`; `next` with `K` exits 4; `next` with `L` prints #5 with `in_flight` true; and no file below `T` holds `K` or `L`

##### Example: a state older than 24 hours starts a new run

- **GIVEN** a run state whose last activity was 25 hours ago, in which #5 is recorded as stopped, and candidates #5 and #9
- **WHEN** `start` and then `next` are called
- **THEN** `next` hands out #5

##### Example: a state that cannot be used

| the state file | written | `start` |
| --- | --- | --- |
| text that is not JSON | now | exits 3, names the file, and the file is unchanged |
| a state of version 6 (without the URL of `origin`) with review on | 1 hour ago | exits 3, names the file, and the file is unchanged |
| text that is not JSON | 25 hours ago | exits 0 and begins a new run |
| a symbolic link to a usable state | 1 hour ago | exits 3, names the file, and the link is unchanged |
| a symbolic link to a usable state | 25 hours ago | exits 0, begins a new run, and the link is replaced by a file; the file the link pointed at is unchanged |

- **GIVEN** a working tree with the state file of the row, and candidate #5
- **WHEN** `start --path PR --review no` runs
- **THEN** the outcome is that of the row

##### Example: a run that was never reported is not forgotten

| the attempt of #5 in the state, last active 25 hours ago | what is at the place the attempt names | `start` prints before the list |
| --- | --- | --- |
| stopped, its directory made | the directory | the path of the directory |
| in flight, its directory not made | a folder with `partial.txt` | the path of that folder |
| in flight, its directory not made, with a temporary folder recorded | the temporary folder, and nothing at the place of the directory | the path of the temporary folder, and not the path of the directory |

- **GIVEN** a run state of the row and candidate #9
- **WHEN** `start --path PR --review no` runs
- **THEN** it exits 0, begins a new run, and before the list prints what the row says, as it is

##### Example: a run for another repository is not replaced without --take-over

| the state in `T`, last active 1 hour ago | `start --repo o/r` | `start --repo o/r --take-over` |
| --- | --- | --- |
| a run for `O/R` | exits 4 | resumes that run |
| a run for `o/other` with #5 handed out and its directory made | exits 4, and its reason line names `o/other` | begins a new run, says whose the state was, and before the list prints the directory of #5 |

- **GIVEN** a working tree `T` with the state of the row, and candidate #5
- **WHEN** `start` runs as the columns say, the first without `--take-over` and then with it
- **THEN** the outcomes are those of the row; the first `start` leaves the bytes of the state file as they were; and in the second row a `next` with the token of the run for `o/other` exits 4 afterwards

##### Example: start runs only at the top of a repository

| `--cwd` | `start` | afterwards |
| --- | --- | --- |
| `T/sub`, a folder below the top `T` | exits 3, and its reason line names `T` | no `.claude` folder below `T/sub` and no run state below `T` |
| a repository whose path holds a line feed | exits 3 | no run state below it |
| `T` | exits 0 | a run state below `T` |

- **GIVEN** a repository at `T` with the folder `T/sub`, and candidate #5
- **WHEN** `start --path PR --review no` runs with the `--cwd` of the row
- **THEN** the outcome is that of the row; and `next` with that `--cwd` exits 3 in the first two rows

##### Example: a reason with a line break is printed on one line

- **GIVEN** a run state less than 24 hours old whose stop reason is two lines of text, `first line` and `SECOND-LINE`, and in which #5 is recorded as stopped with a reason of two lines
- **WHEN** `start` runs, and then `report`
- **THEN** no line of either output begins with `SECOND-LINE`, and both outputs hold the two parts of the stop reason on the same line

##### Example: a run state that git would track

- **GIVEN** a git working tree in which no ignore rule covers `.claude/.idd/state/`
- **WHEN** `start` runs
- **THEN** it exits 3, its reason line names `.claude/.idd/state/`, and no run state file exists

##### Example: a run that was downgraded to direct-commit is refused

- **GIVEN** a working tree without a run state
- **WHEN** `start --path direct-commit --requested-path PR --review no` runs
- **THEN** it exits 3, its reason line names the ralph-loop plugin, says that `--no-pr` takes the place of `--pr`, and holds no `/idd-all` followed by a flag, and no run state file exists; without `--requested-path` it exits 2

##### Example: start stores the default branch

The resumed run is resumed by `start --take-over`, which exits 0; the default branch it keeps is the one stored before.

- **GIVEN** a repository whose default branch on GitHub is `trunk`, and a working tree on `trunk` without a run state
- **WHEN** `start --path PR --review no` runs
- **THEN** it exits 0 and the run state holds the path `PR`, the default branch `trunk` and the URL of `origin` at that working tree

##### Example: a state copied into another working tree is not used

- **GIVEN** a run at `T` with candidate #5, a `next` that was ended after it recorded the directory of #5 and before it made it, and then a copy `U` of `T`, its state folder included, in another folder of the same file system
- **WHEN** `start --take-over` runs at `U`, then `next` at `U` with the token of the run at `T`
- **THEN** `start` exits 3 and names the state file; `next` exits 1; and nothing was made below `T/.claude/worktrees` or `U/.claude/worktrees`

##### Example: origin is read once, when the run starts

- **GIVEN** a run at `T` started with `origin` at `T` set to the repository `A`, and candidate #5
- **WHEN** `origin` at `T` is set to another repository `B` that has the same default branch, and then `next` runs
- **THEN** the directory of #5 is a clone of `A`: its `origin` is `A`, and its default branch is at the commit `A` has

##### Example: origin names the repository of the run

| `origin` at `T` | `start --repo o/r` |
| --- | --- |
| `https://github.com/o/r.git` | gets past the check |
| `git@github.com:O/R` | gets past the check |
| `https://github.com/o/other.git` | exits 3 and names the URL |
| fetch `https://github.com/o/r.git`, push `https://github.com/o/other.git` | exits 3 and names the push URL |

- **GIVEN** a repository at `T` with the `origin` of the row
- **WHEN** `start --path PR --review no --repo o/r` runs
- **THEN** the outcome is that of the row, and in the rows that exit 3 no run state is written

##### Example: a start whose output cannot be written keeps the run as it was

- **GIVEN** a run at `T` that `start` began, printing the token `K`
- **WHEN** `start --take-over` runs with its standard output closed, and then `where` with `K`
- **THEN** `start` exits 3, the bytes of the run state are those before it, and `where` with `K` does not exit 4

##### Example: the stop-mode record is not written into the working tree

| when `start` runs | `start` |
| --- | --- |
| `IDD_STOP_LOG` is `T/log.jsonl` | exits 3, names `IDD_STOP_LOG` and writes no run state |
| `IDD_STOP_LOG` is `log.jsonl`, a relative path | exits 3, names `IDD_STOP_LOG` and writes no run state |
| `IDD_STOP_LOG` is `T/log.jsonl` with `T` written in other letter case, on a file system that does not tell letter case apart | exits 3, names `IDD_STOP_LOG` and writes no run state |
| `IDD_STOP_LOG` is not set and `HOME` is `T` | exits 3, names the default file and writes no run state |
| `IDD_STOP_LOG` is a file outside `T` | exits 0 |

- **GIVEN** a repository at `T` and candidate #5
- **WHEN** `start` runs as the row says (a row of other letter case is skipped, and says so, on a file system that tells letter case apart)
- **THEN** it does what the row says

##### Example: candidates with a local branch are listed apart

- **GIVEN** candidates #5 and #9, in a working tree that has the local branch `idd/5-old`
- **WHEN** `start --path PR --review no` runs
- **THEN** the line of the run order names #9 and not #5, and another line names #5 as a candidate with a local branch

##### Example: an account without write access cannot start a run

- **GIVEN** an open issue #5 opened by `alice`, and a GitHub that answers HTTP 403 to the question whether `alice` has write access
- **WHEN** `start --path PR --review no` runs
- **THEN** it exits 3, its reason line says that rest mode needs an account with write access, and no run state file exists

### Requirement: Report lists what happened and ends the run

`rest-queue.py report --token K` SHALL be given the token of the run (requirement "The commands of one rest run do not overlap"). It SHALL print one report with: the issues recorded as closed; the issues recorded as stopped, each with its reason; the `needs-person` issues, each with the complete text of every open clarity row, one line per row and not shortened; the issues of every other class that was not run; and the stop reason of the run when there is one. It SHALL then delete the run state, and only after its whole output was written and flushed: when the output cannot be written (a closed standard output, a full disk, a reader that went away), `report` SHALL exit with code 3, keep the run state, and say so on standard error when it can. When the open issues cannot be re-read, for whatever reason, it SHALL still print the recorded attempts, say that the list could not be read, and delete the run state.

An issue that this run handed out SHALL appear once: under closed, under stopped or as handed out without a result. The line that heads each of these three parts SHALL say how many issues it holds and name no issue; each issue is named on a line of its own under it, followed by the lines that belong to it. It SHALL NOT appear in the list of issues waiting for a person or in the line of a class that was not run. When such an issue is `needs-person` at the time of the report, the report SHALL print its open questions under the entry of that issue, also when the issue was recorded as closed and reopened since. The report prints no text of an issue of any other class.

For the class `verified` the report SHALL say that such an issue continues when it is named (`/idd-all #N`). When at least one issue was recorded with a reason that begins with `existing work:`, the report SHALL say that such an issue is left for a person and that its reason names the pull request, the branch or the directory to look at. Under the entry of an issue recorded as closed, it SHALL print the reason when the issue was recorded with one.

The report names paths of one closed list, and no other: the directory of an issue; what was at the place of the directory of an issue when `next` found that place taken (requirement "Each issue of a rest run runs in a directory of its own"); and a temporary folder that a `next` made for the clone of an issue and that is still there. When the folder of the directories was moved while the clone of an issue was made (requirement "What a rest run does not guard against"), the reason of that issue SHALL say so and give the name of its temporary folder, which moved with it. Under the entry of every issue, whether it is recorded as closed, as stopped or as in flight, the report SHALL name each such path of that issue, on a line of its own and as it is: neither shortened nor with its white space folded. When it names at least one, it SHALL say once that rest mode removes no directory; that a directory may hold work that exists nowhere else (commits that were not pushed, changes that were not committed, a stash, a tag, records of the plugin); that a person looks at it and deletes it; that a later rest run does not take up an issue whose directory is still there; and that the person can ask for the list of the rest directories to see what each holds before deciding (requirement "The directories of issues can be listed for a person"). The report SHALL NOT name a command for the person to type. Under the entry of an issue that is in flight when `report` runs, the report SHALL name its directory and say that the issue was handed out and has no recorded outcome. When `record` found the working tree at `--cwd` changed while the issue ran, the report SHALL say which of the checked-out commit, the branch, the files and the stash changed, and that rest mode does not write there (requirement "A rest run leaves the working tree it was started in as it was").

In a run on the direct-commit path the report SHALL say, under the entry of every issue whose directory is the clone the run made and holds commits (of a local branch, or checked out on no branch) that no remote-tracking ref there holds, that those commits were not pushed, how many they are, and their abbreviated ids (at most ten, then how many more); commits it cannot count it SHALL say it could not read. `start` SHALL say the same of a run that was never ended with its report. They are on the default branch of that directory, where no branch and no pull request shows them.

The report tells a person to take one kind of step, and this list is closed: delete a path the report names after looking at it. A check of this capability SHALL take that step and see the result: a later run hands the issue out again while it is a candidate without other existing work. Looking at a directory, a branch, a commit or a pull request is not such a step. No line under an issue recorded as stopped SHALL tell the person to name the issue (`/idd-all #N`).

An issue whose directory the run made and that is not there any more (moved or removed between two commands) SHALL be listed with the path where it was made and the words "not there any more": the report says where the clone was, and does not list a folder that is gone as one to delete.

When something other than the clone the run made is at the place of the directory of an issue (another folder, another clone, a copy), the report SHALL say so on its line, and SHALL NOT call it the directory of the issue.

#### Scenario: the report ends the run

- **WHEN** `report` has run
- **THEN** the run state file no longer exists and a later `next` exits 1

#### Scenario: an issue the run stopped on is not reported as not run

- **WHEN** an issue was handed out and stopped, and by the time of the report it falls into a class that is not run
- **THEN** the report lists it under stopped and not in the line of that class

##### Example: report with one closed, one stopped and one waiting issue

- **GIVEN** a run in which #5 was recorded as closed and #9 as stopped with the reason `verify gate: not_clean`, and an open issue #14 whose body shows two open clarity rows
- **WHEN** `report` runs
- **THEN** the output names #5 under closed, #9 with `verify gate: not_clean` under stopped, #14 with both row texts under waiting for a person, and the state file is gone

##### Example: an attempted issue is not listed as not run

- **GIVEN** a run in which #5 was recorded as stopped with the reason `verify gate: not_clean`, and by the time of the report the body of #5 shows the phase `verified`; the open issue #8 also shows the phase `verified` and was never handed out
- **WHEN** `report` runs
- **THEN** the line of the `verified` class names #8 and does not name #5, #5 is listed under stopped, and the report says that a verified issue continues when it is named

##### Example: a stopped issue carries its open questions

- **GIVEN** a run in which #5 was recorded as stopped with the reason `verify gate: not_clean`, and by the time of the report the body of #5 shows two open clarity rows; the open issue #14 also shows two open clarity rows and was never handed out
- **WHEN** `report` runs
- **THEN** #5 is named once, under stopped, followed by its two row texts; the list of issues waiting for a person names #14 and does not name #5

##### Example: a closed issue that was reopened carries its open questions

- **GIVEN** a run in which #5 was recorded as closed, and by the time of the report #5 is open again and its body shows two open clarity rows
- **WHEN** `report` runs
- **THEN** the closed part of the report names #5 with a note that it is open again, followed by its two row texts, and the list of issues waiting for a person does not name #5

##### Example: a long clarity row is printed in full

- **GIVEN** an open issue #14 whose body shows one open clarity row that is longer than 300 characters and whose question ends with the words `END-OF-QUESTION`
- **WHEN** `report` runs
- **THEN** the line of that row in the output contains `END-OF-QUESTION`

##### Example: the report names the directory of every issue

- **GIVEN** a run at `T` in which #5 was recorded as stopped while its directory held a changed `a.txt`, and #9 was recorded as closed
- **WHEN** `report` runs, then the directory of #5 is deleted as the report says, and a new run is started
- **THEN** the entries of #5 and #9 each name their directory; one line says that rest mode removes no directory and that a person looks at a directory and deletes it; the directory of #5 still holds the changed `a.txt` when `report` has run; no line under a stopped issue holds `/idd-all`; and `next` of the new run hands out #5

##### Example: a closed issue whose run reported a stop

- **GIVEN** a run in which #5 was recorded as closed with the reason `Stopped: /idd-close did not finish`
- **WHEN** `report` runs
- **THEN** #5 is listed under closed, followed by that reason

##### Example: the report names the directory of an issue in flight

The path of the directory is on the line below `#5`, in the part of the issues handed out without a recorded outcome; and when that directory was moved away, the path is there with the words "not there any more".

- **GIVEN** a run at `T` in which #5 was handed out and no outcome was recorded
- **WHEN** `report` runs
- **THEN** one line names #5 as handed out without a recorded outcome, and a line under its entry names `T/.claude/worktrees/rest-5`

##### Example: the report prints a path as it is

- **GIVEN** a run at `T`, where the path of `T` holds two spaces in a row and is longer than 300 characters, in which #5 was recorded as stopped
- **WHEN** `report` runs
- **THEN** a line of the report is four spaces, a label, and `T/.claude/worktrees/rest-5` exactly

##### Example: the report names an issue once

| #5 is | its entry holds |
| --- | --- |
| recorded as closed, its directory kept | its directory |
| recorded as closed with a reason | the reason |
| handed out, no outcome recorded | its directory |
| recorded as stopped | its reason and its directory |

- **GIVEN** a run at `T` in which #5 is as the row says
- **WHEN** `report` runs
- **THEN** `#5` occurs once in the report, on a line of its own under the part of the row, and the line that heads that part holds no `#`

##### Example: a report that cannot be written keeps the run

| the standard output of `report` | `report` | the run state afterwards |
| --- | --- | --- |
| closed | exits 3 | is there, as it was |
| `/dev/full`, on a system that has one | exits 3 | is there, as it was |
| a file | exits 0 | is gone |

- **GIVEN** a run at `T` in which #5 was recorded as stopped
- **WHEN** `report` runs with the standard output of the row
- **THEN** the outcome is that of the row

##### Example: the report names a temporary folder that is left

- **GIVEN** a run at `T` with candidates #5 and #9, a `next` that was ended after it recorded the temporary folder of the clone of #5 and before it moved the clone to its place, and then a `next` that handed out #5 again in a new temporary folder and finished
- **WHEN** `record --issue 5` and `report` run
- **THEN** the report names, under #5, its directory and the first temporary folder, and the first temporary folder is still there


##### Example: the report names a folder at the place that is not the clone

- **GIVEN** a run at `T` in which `next` handed out #5, then the directory of #5 moved away and another folder put at its place
- **WHEN** `report` runs
- **THEN** the line below `#5` names the place and says that it is not the clone the run made

### Requirement: idd-all runs rest mode as a loop over the single-issue pipeline

In rest mode `idd-all` SHALL first run, once, the steps of the single-issue pipeline that check the repository, the flags and the dependencies, and SHALL resolve the path and the interaction mode, including the step that can downgrade the path. In doing so it SHALL NOT write the unattended marker and SHALL NOT create a branch. When the configuration asks for a question about the path (`pr_policy: ask`), rest mode SHALL ask once which of the two paths the whole run takes, `PR` or `direct-commit`, and SHALL call no `start` when the user wants neither.

It SHALL then call `rest-queue.py start` with the path it resolved, the path it asked for before the step that can downgrade it, and the review flag of the invocation, and with the top of the repository that holds the directory it resolved as `--cwd` (the directory the run is started in). It SHALL keep the token that `start` printed where it survives a context compaction (the task list of the run). When `start` exits with code 3, `idd-all` SHALL relay the reason line and end. When `start` exits with code 4, an unfinished run is in the working tree and a session may be running it: `idd-all` SHALL tell the user what `start` printed and end. It SHALL call `start --take-over` only when the user asks, in this conversation, for that run to be taken over: the helper cannot tell whether another session still runs it, and neither can the model. A token that is lost (not in the task list and not remembered) is told to the user, and the invocation ends.

It SHALL then repeat: `next`; change the shell's directory, in a command of its own, to the directory that `rest-queue.py where` prints, taking it from the output of `where` and not writing the path into the command, and use that directory as the working directory of the issue; `here` for that directory, that issue and the token of the run, in a separate command;  run the single-issue pipeline for the issue, with the path that `next` printed and the interaction mode that goes with it (`PR` unattended, `direct-commit` attended), which are neither resolved nor downgraded again for a later issue, and with the review flag that `next` printed, which decides both what is recorded for the close stage and whether the issue fixes in-scope findings and enters the close stage at all; change the shell's directory back to the directory the run was started in; `record` with the stop reason the single-issue report printed, if any. It SHALL leave the loop when `next` prints `done` or a stop reason, and SHALL then call `rest-queue.py report` and relay its output. Every `rest-queue.py` command other than `here` is given the directory the run was started in as `--cwd`; `here` and the single-issue pipeline are given the directory of the issue. Every command of the run other than `start` is given the token of the run, and so are `close-stage.py init` and `close-stage.py run` for an issue of the run (requirement "A rest run keeps its review flag"). When the skill has the model write a path into a command (the directory the run was started in, after the shell lost it), it SHALL put the path in single quotes and write a single quote in it as `'\''`.

The shell is in the directory of the issue while its pipeline runs, so that every step that goes by the shell's directory (the attachments an issue's diagnosis downloads, the routing log, the Spectra CLI, the check whether a run is unattended) works in that directory. The skill SHALL say that the sub-skills are still given `--cwd`: the reviewers of the verify step do not share the shell. When `here` exits with code 1, `idd-all` SHALL NOT run the pipeline of that issue in that directory, and SHALL NOT write or clear anything in it, the unattended marker included: a directory that `here` does not accept may be another session's. When the reason of that code 1 is the current directory, `idd-all` SHALL stop the whole run (requirement "Each issue of a rest run runs in a directory of its own"): the skill's table of the ways a whole run stops SHALL hold a row for it, which says to call `stop` with that reason and to end the run. Every outcome of `here` the skill names leads to one action, and this list is closed: 0 goes on; 1 because of the current directory stops the whole run; 1 for any other reason records the issue as stopped with the reason `here` printed; 4 ends the invocation. When a command of `rest-queue.py`, `close-stage.py init` or `close-stage.py reset` exits with code 4 (the token is not the one of the run: another session has taken the run over; the lock of the run is held; or `start` found an unfinished run), or `close-stage.py run` stops because its token is not the run's or it was given none, `idd-all` SHALL end the invocation (requirement "The commands of one rest run do not overlap"): it SHALL NOT call `record`, `stop`, `report` or `next` again, SHALL NOT do the clean-up of the issue (its run state, its result, its unattended marker), and SHALL NOT call `start --take-over`. Every `close-stage.py reset` of an issue of the run SHALL be given the token of the run. A run hands out one issue at a time, so a `next` of the session that was displaced would print the same issue again. The skill SHALL say that a token a command refused is not a lost token. `idd-all` SHALL run `here` the same way before the step that pushes the branch and opens the pull request and before the step that reports and cleans up, as before the steps that diagnose, implement and verify the issue, and once more in the directory of the issue at the start of the step that records it; that step SHALL clear the unattended marker of the directory only when this `here` exited 0.

A take-over that comes after the merge call of the close stage returned does not undo the merge, and does not stop the session that made it from closing the issue: `idd-all` SHALL NOT run `here` between the close stage and `/idd-close`. The merge was made with the token of the run while the close stage held its lock; closing records what the merge did, and an issue whose change is merged is not left open because the run changed hands. When that session stopped before it closed the issue, the session that took the run over closes it (#668): when `run` answers it merged with `claim` `other`, `idd-all` SHALL run `close-stage.py settle-merge` with the token of the run once, and closes the issue when that answers `closes` true. When it answers anything else, the report SHALL say what it answered (not settled, the claim not written, the issue closed already) and SHALL NOT say that the session that stopped closes the issue. It gets there by either way the skill resumes the issue: from the close stage, or from the block of Step 0.7 (below). That session ends its invocation at its next command of the run (the `here` before Phase 6). The session that took the run over finds the issue in flight, and `record` reads from GitHub whether it is closed.

The two steps of the single-issue pipeline that resolve the path and that can downgrade it SHALL each say, where they stand in the skill, that a rest run does not run them again for an issue and which values it uses instead. Wherever the skill says that a later `/idd-all` resumes an unfinished run, it SHALL say that the command is to carry the same flags. The text of the pull request an issue of a rest run opens SHALL follow the review flag `next` printed for that issue, not a value recorded earlier.

In rest mode, a block of Step 0.7 that exits with a code other than 0 SHALL NOT let the issue go on. The code is that of the whole block, not of its first `init`: after an `init` that exits with code 3 the block settles what an earlier close stage left (next paragraph). On 10 `idd-all` goes on to the close; on 4 it ends the invocation; on any other code it records the issue as stopped with the last line the block printed (a single-issue run goes on and its close stage stays at verified, except after code 3, see the next paragraph; a rest run does not, because the reason may be that the run is no longer this session's). An `init` or a `reset` that exits with code 4 SHALL end the invocation in a run that names the issue too: there it means that a rest run that has not ended made this directory for the issue, and the issue is that run's (requirement "A rest run keeps its review flag"). `idd-all` SHALL decide this by the exit code, and not by the shell variables of rest mode: a shell that lost its variables loses them together, and in the directory that a rest run that has not ended made for the issue, `init` looks at the place and the token before its other options and gives code 4 when it is not given the token of that run, whatever its other options are (when the lock file of that run cannot be opened, the decision who may write is read without it: code 4 when it refuses, so that the invocation ends as it does when the lock is held; code 3 when it does not, which is the session that holds the run, or a directory the run there did not hand out; it writes nothing in either case). The block of Step 0.7 SHALL stop with an error when `CWD` is empty, as it does when the issue number is. A lost `REST_ROOT` is not taken back from the path of `CWD` (#670): Step 0.7 then runs `init` without a rest root and without a token, and the exit code says whether the directory is held. While the rest run that made the directory has not ended, that `init` exits 4 and the invocation ends (a run that has written nothing for 24 hours or more and was neither reported nor replaced has not ended here, and an `init` that gives the token and the rest root of such a run exits 64: the run no longer counts as having the issue in flight); once that run has ended (with its report, or because a new `start` replaced it), that `init` goes on, as it does for a run that names the issue in a directory a run left (see the last paragraph of this requirement), except while a command of the new run holds its lock beyond the wait: that `init` then exits 4 and writes nothing. Before it writes or clears the unattended marker (Step 0.5) or fetches anything at `CWD`, `idd-all` SHALL run `close-stage.py place --cwd CWD --issue N` (with `--rest-token` in rest mode) for an issue it already knows, and SHALL end the invocation when it exits 4: nothing of a run that names an issue is written in the directory that a rest run that has not ended made for that issue, the marker included.

An `init` that exits with code 3 can have kept the run and the result of an earlier call: in a run that names the issue, the close stage would then merge and clean up by the flags of that call; in a rest run, the merge of a session that stopped would be closed by nobody (#668). In both, Step 0.7 SHALL then run `close-stage.py settle-merge` (with `--merged-branch` and the value of this call, and in rest mode with the token of the run) and go by its answer: `none` or `not-merged`, it runs `init` again with the arguments of this call; `merged`, no phase of this run goes on and it continues where the close stage answers merged; code 4, the invocation ends; anything else, it stops, runs nothing more and keeps everything (a rest run records the issue as stopped with that line). When the `init` that follows the settling does not exit with code 0, the block SHALL stop: a run that was told to settle first goes on only with a record of its own. In a run that names the issue, when the first `init` exits with another code than 0, 3 and 4 and the record of an earlier run is still there after the `reset` that follows, the run SHALL stop as well. When that `reset` exits with code 4, the invocation ends.

In rest mode the clean-up of an issue is one command: `close-stage.py reset --rest-token K --finish yes`, which removes the run of the issue, its result, the gate's answer file (#603) and the unattended marker, all while it holds the lock of the run after it checked the token under it (requirement "A rest run keeps its review flag"). `idd-all` SHALL use it, and nothing else, for the clean-up of Phase 6, for the clean-up of an abort and in the step that records the issue; it SHALL NOT clear the marker or remove the gate's answer file of an issue of a rest run in any other way. A `reset` that exits with code 4 ends the invocation, and then nothing of the issue is removed. A `reset` of the step that records the issue that exits with code 3 (the lock file cannot be opened, the marker cannot be cleared) SHALL NOT end the invocation: `idd-all` records the issue, gives the line `reset` printed as its reason, and the marker may be left in the directory, which rest does not remove anyway. The issue that Phase 2 finds to be a meeting is cleaned up the same way: the report of a meeting does not clear the marker of an issue of a rest run. A single-issue run cleans up as before.

`rest-queue.py where` exits with code 1 when the directory of the issue in flight is not there or not bound to the issue (requirement "Each issue of a rest run runs in a directory of its own"): `idd-all` SHALL then run no step of the pipeline of the issue, remove nothing, and record the issue as stopped with the reason `where` printed.

The step of the single-issue pipeline that creates the issue's branch SHALL check out in the way that does not overwrite a file git ignores (`git checkout --no-overwrite-ignore`), whether it creates the branch from `origin/<default>` or takes up a branch on the remote: `origin` can track a path that git ignores in this working tree, and a plain checkout writes over that file without a word. When a file is in the way, that step stops the issue and says so. This holds for every `/idd-all` run on the PR path, not only for rest mode.

The skill SHALL say that a rest run does not work in the working tree it was started in, and that a person or another session may go on working there while the run goes. No text of the plugin SHALL describe a step between two issues in the working tree a run was started in: no commit, stash, exclude line, checkout or branch deletion there.

A reason that `idd-all` passes to `record` or to `stop` is text from outside (a line of a report, a line this helper printed, with file names and git's words in it). `idd-all` SHALL pass it on standard input, not as a shell argument. The commands in the skill that do so SHALL work when they are run exactly as they are written there, indentation included.

In rest mode `idd-all` SHALL NOT take over work that already exists. `next` asks the existing-work check before it hands an issue out (requirement "Each issue is attempted at most once per run"). The check of the single-issue pipeline runs once more in the directory of the issue; when it returns anything but `clear` there, `idd-all` SHALL create no branch, leave the pull request untouched, ask no question, and record the issue with a reason that begins with `existing work: ` and holds the outcome the check printed and the next step for a person.

When `next` prints `in_flight` true, `idd-all` SHALL continue that issue in the `dir` it printed. When the issue already has its Phase 6 result, it goes straight to `record`. When `next` prints `branch` as `null`, the issue had not reached its own branch: `idd-all` SHALL start it again from the step that resolves the issue, the existing-work check included. Otherwise it SHALL continue the interrupted phase and SHALL NOT run the existing-work check of that issue again: the branch and the pull request the check would find are this run's own. When the interrupted phase is the close stage, `idd-all` SHALL run `close-stage.py run` again, which finds a merge of this run that already happened (requirement "A rest run keeps its review flag"), and then close the issue as after a merge. On the direct-commit path it SHALL go by `resume`, which `next` prints, and not by `branch`: `start` begins again at the step that resolves the issue, `phase` continues the interrupted phase in the same directory on the commits that were not pushed, and `close-stage` runs `close-stage.py run` again.

A run that was interrupted is resumed by taking it over: `start --take-over` with the flags of the run. Where the skill tells a person how a run is resumed, it SHALL say that the flags are to be the same and that a `start` without `--take-over` refuses while the run is unfinished.

The unattended marker of an issue is in the directory of that issue. Before `idd-all` leaves that directory to record the issue, it SHALL clean the issue up there with the `reset --finish yes` above, whether or not the pipeline of the issue reached its own clean-up, when the `here` of that step exited 0. It SHALL NOT clear a marker in the directory the run was started in: another session may work there.

`idd-all` SHALL run `close-stage.py place` before the unattended marker in every run, without `--issue` when the issue is not known yet (a run from scratch). When `close-stage.py run` answers merged with `closes` false, `idd-all` SHALL NOT run `/idd-close` or delete the branch. When it stops with the status `merge-unconfirmed`, `idd-all` SHALL run it once more after a minute, and then report the reason; the clean-up keeps the result.

In rest mode, `idd-all` SHALL push the branch of an issue (Phase 5) with `close-stage.py push --cwd D --repo O/R --issue N --branch B --rest-token K`, which holds the lock of the run, decides by the one decision (the token, the hand-out and its binding), checks every fetch and push URL of origin against the repository, and only then runs `git push`, all in one command: a change made to the clone after an earlier `here` is caught there, before the push. It exits 0 when it pushed, 4 when the decision refuses (the invocation ends) and 3 when a check or the push fails (the issue does not go on).

`close-stage.py push` SHALL push only the branch of the issue: `--branch` is `idd/N` or `idd/N-<words>` for the issue `N` given, or it exits 64; it pushes `refs/heads/B:refs/heads/B` with `--no-follow-tags`, and no other ref. Given `--base`, `--pr-title-file` and `--pr-body-file` (all three, or it exits 64), it also writes the pull request of the branch in the same command, holding the same lock: the open pull request of this account from the branch is given the body, or one is opened with the title and the body on the base; it prints the URL on a line `pr: <url>`. In rest mode `idd-all` SHALL write the pull request of an issue this way. A run that has no token of a rest run (one that names the issue) SHALL push with `git push` as in any other folder; in a folder a rest run made it first runs `close-stage.py place` without a token, and ends the invocation when that exits 4. When the close stage answers merged with `closes` false, rest mode SHALL pass to `record` what `settle-merge` then answered and what a person does next (`settle-merge` again, then `/idd-close`), and no reason when the issue is closed already.

`close-stage.py push` SHALL take the token of a rest run: without one (`none`, or the option left out) it exits 4 and pushes nothing. The token says whose directory it is; a write to the remote also needs the work to be going on (#669). Under the lock of the run, before it pushes, `push` SHALL require that the run has the issue in flight in this directory and was not stopped with `stop`; otherwise it SHALL exit with code 3, push nothing, and open or change no pull request: an issue the run recorded is finished for that run, whatever token is given. It SHALL push no submodule (`--recurse-submodules=no`), whatever the git configuration says. In a run that names the issue, Step 0.7 SHALL tell rest mode from the token and the rest root it was given, not from the path of the folder: an `init` that exits with a code other than 0, 3 and 4 there lets the run go on to a close stage that stops at verified (3: see the paragraph on Step 0.7).

#### Scenario: the loop ends with the report

- **WHEN** `next` prints `done`
- **THEN** `idd-all` calls `report` and starts no further issue

#### Scenario: an issue that already has a pull request is listed, not resumed

- **WHEN** the next candidate has an open pull request on its own `idd/<N>-…` branch
- **THEN** it is recorded as stopped with a reason that begins with `existing work: ` and names PR #<P>, no directory is made for it, and the following issue is handed out

##### Example: the skill names the loop commands in order

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the rest section is read
- **THEN** it contains the invocations `rest-queue.py" start`, `rest-queue.py" next`, `rest-queue.py" where`, `rest-queue.py" here`, `rest-queue.py" record`, `rest-queue.py" stop` and `rest-queue.py" report`, with `start` before `next`, `next` before `where`, `where` before `here`, `here` before `record`, and `report` last; no line of the skill holds `rest-queue.py" settle`; Step 0.1 contains the invocation `rest-queue.py" args`; the rest section states that an existing-work verdict other than `clear` is recorded with the reason `existing work: `; and Phase 6 sends a rest run back to the rest section

##### Example: the skill runs each issue in its directory

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the rest section is read
- **THEN** the step that runs the single-issue pipeline holds a fenced block that sets `CWD` from the output of the `where` invocation and holds `cd "$CWD" ||`, and a later fenced block of its own that holds the `here` invocation and no `cd`; no line of the rest section sets `CWD` to a value written between angle brackets; the step says to run the `here` block again before Phase 2, before Phase 3, before Phase 4, before Phase 5 and before Phase 6, and that a `here` that fails on the current directory stops the whole run; the step that records says to run `here` first and to end the invocation when it exits 4; the line of the `here` invocation holds `--cwd "$CWD"`; the step that records holds a line that changes the shell's directory to `"$REST_ROOT"` before the `record` invocation; the lines of the `start`, `next`, `where`, `record`, `stop` and `report` invocations hold `--cwd "$REST_ROOT"`; the lines of the `next`, `where`, `here`, `record`, `stop` and `report` invocations hold `--token "$TOKEN"`; and the step says that the sub-skills are given `--cwd`

##### Example: the skill takes the directory from where

- **GIVEN** a run at `T` in which #5 is in flight, and the fenced block of the rest section of `skills/idd-all/SKILL.md` that sets `CWD`, copied as it is
- **WHEN** a shell with `REST_ROOT`, `GITHUB_REPO`, `N` and `TOKEN` set runs it, and the path of `T` holds `$(touch made-by-the-path)`
- **THEN** the shell is in the directory of #5 afterwards and no file `made-by-the-path` exists

##### Example: the skill keeps the token of the run

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the rest section is read
- **THEN** the step that calls `start` sets `REST_ROOT` from `rev-parse --show-toplevel` and says to keep the value of the `token: ` line in the task list of the run; no line of the skill holds `next --take-over`; `start --take-over` is named only for a user who asks for the run to be taken over, and the paragraph about a lost token says to tell the user; a `start` that exits with code 4 ends the invocation; Step 0.7 ends the invocation when `init` exits 4 and does not reset then; and every `close-stage.py reset` of the skill is given the token of a rest run in rest mode

##### Example: the skill clears the unattended marker

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the rest section is read
- **THEN** the step that records holds a `close-stage.py" reset` with `--rest-token "$TOKEN"` and `--finish yes` before the line that changes the shell's directory back, in a block that runs it only when the `here` of that step exited 0; no line of the rest section clears a marker in another way; the clean-up of Phase 6 and of an abort name the same `reset --finish yes` for rest mode; Step 0.7 says that in rest mode an `init` that does not exit 0 does not let the issue go on; and the step that runs `where` says that its code 1 records the issue

##### Example: the skill runs the preflight steps once

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the rest section is read
- **THEN** the numbered step before the `start` invocation names Step 0.2, Step 0.3, Step 0.35, Step 0.5 and Step 0.6 and says they run once; and the line of the `start` invocation holds `--path "$PATH_AXIS"`, `--requested-path "$REQUESTED_PATH"` and `--review "$REVIEW_YN"`

##### Example: the skill continues an issue in flight

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the row of the rest section for `in_flight` true is read
- **THEN** it says to continue in the `dir` that was printed, to go to `record` when the issue has its Phase 6 result, to start again from Step 0.4 when `branch` is `null`, and otherwise to continue the interrupted phase without running Step 0.5.1 again; and it names the three values of `resume` for the direct-commit path

##### Example: the skill ends a refused run

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the row of the stop table for a `start` that exits with code 3 is read
- **THEN** it names a path that is only what the run was downgraded to among the causes, and does not name a working tree that is not clean

##### Example: the skill takes the review flag from next

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the step of the rest section that runs the single-issue pipeline is read
- **THEN** it says that `REVIEW_YN` of the issue is the `review` value `next` printed, and not a value remembered from the invocation

##### Example: the skill takes both review values from next

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the step of the rest section that runs the single-issue pipeline, and the paragraph of Step 0.7 about running its block again in a new shell, are read
- **THEN** the step says that `REVIEW_FLAG` follows the value `next` printed, and the paragraph says that a rest run does not go back to the original arguments for `REVIEW_YN`; and the block that prepares the text of the pull request reads the review flag of the rest run state for the issue in flight

##### Example: the skill's record command works as written

- **GIVEN** a run in which #5 is in flight, and the two fenced blocks of the rest section of `skills/idd-all/SKILL.md` that hold `--reason-stdin`, copied as they are
- **WHEN** the first block is run by a shell with ``Stopped: the price is $5 and `date` is not run`` in the place of its placeholder, and the second block is run with `the helper stopped` in the place of its placeholder
- **THEN** the recorded reason of #5 is exactly ``Stopped: the price is $5 and `date` is not run``, and the stop reason of the run is exactly `the helper stopped`

##### Example: the skill passes reasons on standard input

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the rest section is read
- **THEN** the lines of the `record` and the `stop` invocation each hold `--reason-stdin`, and no invocation in the section holds `--reason '`

##### Example: Step 0.5 and Step 0.6 point at the rest rule

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the first paragraph under the heading of Step 0.5 and the first paragraph under the heading of Step 0.6 are read
- **THEN** each names `## Rest mode` and says that a rest run does not resolve the path again

##### Example: the skill says the flags are to be the same

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the two rows of the stop table that say a later command resumes the run are read
- **THEN** each says that the command is to carry the same flags; every other line of the skill that says a run is resumed within 24 hours says so as well and names `--take-over`; and so does every line of the rest section that speaks of resuming a run within 24 hours, whatever its wording

##### Example: the step that creates the branch does not overwrite a file git ignores

- **GIVEN** a working tree in which `.git/info/exclude` ignores `.vscode/` and `.vscode/settings.json` holds `MINE`, and an `origin/main` whose newest commit tracks `.vscode/settings.json` with the content `TEAM`
- **WHEN** the line of Step 0.5 in `skills/idd-all/SKILL.md` that creates the branch from `origin/$DEFAULT` is run as it is written
- **THEN** that line holds `--no-overwrite-ignore`, as does the line that takes up a branch on the remote; the command fails and git names `.vscode/settings.json`; and the file still holds `MINE`

##### Example: the skill says that the starting working tree is not used

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the rest section is read
- **THEN** it says that a rest run does not work in the working tree it was started in and that a person may go on working there while the run goes

##### Example: no text describes the removed step between two issues

- **GIVEN** the texts of `skills/idd-all/SKILL.md`, `CLAUDE.md`, `references/parallel-orchestration.md` and `references/working-tree-writers.md` of the plugin, and `docs/commands.md` of the repository
- **WHEN** they are read
- **THEN** none holds `rest-queue.py settle` or `` `settle` ``, none holds the words `between two issues` in a sentence about rest mode, and `docs/commands.md` does not say that a rest run needs a clean working tree or that nothing else may work in it

##### Example: the skill handles a busy run

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the part of the rest section about stopping the whole run is read
- **THEN** one row is about a `here` that exits 1 because of the current directory and says to call `stop`; the step that runs `here` sends that case to the stop table; the step that records says that `here` exiting 1 there neither clears the marker nor runs the pipeline; Phase 5c says that no `here` runs between the close stage and `/idd-close`; and one row names a command of `rest-queue.py` or `close-stage.py init` that exits with code 4, names its causes (a lock that is held, a token that is not the run's, and an unfinished run that `start` without `--take-over` finds), and says to end this invocation, to call neither `stop` nor `report`, and neither to call `next` again nor to take the run back with `start --take-over`; the step that runs `here` says that exit code 4 ends the invocation; and no sentence of the rest section sends a session whose token was refused back to `next`


##### Example: the push of a rest issue checks and pushes in one command

| before `close-stage.py push` runs in the directory of #5 | it |
| --- | --- |
| nothing | exits 0, and `origin` has the branch |
| `remote.origin.pushurl` of the directory of #5 set to another URL | exits 4 (the directory is no longer bound to #5: its push URL is not the one recorded), and `origin` does not have the branch |
| the run taken over (`start --take-over`), and the earlier token given | exits 4, and `origin` does not have the branch |

- **GIVEN** a rest run at `T` in which `next` handed out #5, and a commit on the branch `idd/5-x` in the directory of #5
- **WHEN** `close-stage.py push --branch idd/5-x` runs there with the token of the run (the earlier token in the last row)
- **THEN** it does what the row says

##### Example: the push of a rest issue pushes only its branch and writes its pull request under the lock

| in the directory of #5 | `close-stage.py push` with | it |
| --- | --- | --- |
| a local branch `other` | `--branch other` | exits 64, and origin does not have `other` |
| a commit on `idd/5-x` | `--branch idd/50-x` | exits 64 |
| `push.followTags` true and an annotated tag `v-x` on `idd/5-x` | `--branch idd/5-x` | exits 0, origin has `idd/5-x` and not `v-x` |
| no open pull request | `--branch idd/5-x` and the pull request files | exits 0, prints `pr: <url>`, and a pull request is opened from `idd/5-x` on `main` |
| an open pull request of this account from `idd/5-x` | `--branch idd/5-x` and the pull request files | exits 0, prints its URL, its body is given, and none is opened |
| the run taken over (`start --take-over`) | the earlier token and the pull request files | exits 4, origin does not have the branch, and no pull request is opened or changed |
| a commit on `idd/5-x` | `--pr-title-file` without the other two | exits 64 |

- **GIVEN** a rest run at `T` in which `next` handed out #5, and what the first column says
- **WHEN** `close-stage.py push` runs there with the token of the run (the earlier token where the row says so) and the arguments of the row
- **THEN** it does what the row says

##### Example: the push of a rest issue needs the issue in flight in a run that goes on

| after `next` handed out #5 | `close-stage.py push` with `K`, the branch and the pull request files |
| --- | --- |
| `record --issue 5` | exits 3 and says that the run does not have #5 in flight |
| `stop` | exits 3 and says that the run was stopped |
| `record --issue 5`, then `stop` | exits 3 |

- **GIVEN** a rest run at `T` in which `next` handed out #5 to the session that holds `K`, with a commit on `idd/5-x` in the directory of #5, and then the commands of the first column
- **WHEN** `push` runs in that directory
- **THEN** it does what the last column says, origin does not have the branch, and no pull request is opened or changed

##### Example: the push of a rest issue takes the token and pushes no submodule

| in the directory of #5 | `close-stage.py push --branch idd/5-x` with | it |
| --- | --- | --- |
| a commit on `idd/5-x` | `--rest-token none` | exits 4, and origin does not have the branch |
| a commit on `idd/5-x` | no `--rest-token` option | exits 4, says that no token was given, and origin does not have the branch |
| a submodule with a new commit, and `push.recurseSubmodules` set to `on-demand` | `K` | exits 0, origin has the branch, and the remote of the submodule does not have its new commit |

- **GIVEN** a rest run at `T` in which `next` handed out #5 to the session that holds `K`, and what the first column says
- **WHEN** `close-stage.py push` runs there as the row says
- **THEN** it does what the row says

##### Example: a run that names the issue settles an earlier run before it records its own

| `init` exits | `settle-merge` answers | then |
| --- | --- | --- |
| 3 | `none` | `init` runs again, and the run goes on |
| 3 | `not-merged` | `init` runs again, and the run goes on |
| 3 | `merged` | the block exits 10, and nothing more runs |
| 3 | `unsettled`, code 3 | the block exits 3, and neither `init` nor `reset` runs |
| 3 | code 4 | the block exits 4, and neither `init` nor `reset` runs |
| 3, and 3 again | `none` | the block exits 3, and `reset` does not run |
| 64 | (not run); `reset` runs, and the record of an earlier run is still there | the block exits 3 |
| 64 | (not run); `reset` exits 4 | the block exits 4 |
| 3, in rest mode | `merged`, given the token of the run | the block exits 10, and nothing more runs |
| 3, in rest mode | `not-merged` | `init` runs again, and the issue goes on |
| 3, and 3 again, in rest mode | `none` | the block exits 3, and `reset` does not run |
| 64, in rest mode | (not run) | the block exits 64 |

- **GIVEN** the block of Step 0.7 of the skill, and for the rows in rest mode a rest root and a token
- **WHEN** it runs
- **THEN** it does what the row says

##### Example: the session that took the run over closes the merge from the start of the pipeline

- **GIVEN** a rest run at `T` in which #5 is in flight with `init` done in its directory, a merged result there answered to the session that had the run, #5 open on GitHub, and then a `start --take-over` that printed `L`
- **WHEN** the block of Step 0.7 runs in the directory of #5 with `L`
- **THEN** it exits 10, `settle-merge` answered `closes` true, and GitHub was asked for no merge

### Requirement: A rest run keeps its review flag

A rest run started with `--review` stops every issue at verified; a run that loses the flag merges and closes instead. The flag SHALL therefore live in the run state and reach the close stage without passing through anything a context compaction can lose.

`start` SHALL store the review flag of a new run. When it resumes a run, review is on when the stored run has it or this `start` gives it: the flag can be added to a run and cannot be dropped from it, and `start` SHALL say so when the two differ. Ending the run with `report` is the way to drop it. When `start` adds the flag to a run that has an issue in flight, it SHALL say that a close stage already running for that issue is not stopped by it: the close stage reads the flag once, when it starts. A state file that cannot be used does not lose the flag by being replaced: `start` does not replace such a file within 24 hours of its last write (requirement "Start prints the list and resumes an unfinished run").

`next` SHALL print the review flag of the run (`"review": "yes"` or `"no"`) with every issue it hands out, in flight or not. `idd-all` SHALL take the review flag of each issue from there.

The state of a rest run is below the directory the run was started in; the close stage of an issue runs in the directory of that issue. `close-stage.py init` SHALL take `--rest-root R` and `--rest-token K`, the directory the rest run was started in and the token of that run, for an issue of a rest run, and `--rest-root none --rest-token none` for any other run; both options are required, so that a value lost on the way is a usage error and not a run without its rest. With `R`, `init` SHALL refuse with a usage error, and write no run state, unless all of these hold (closed list): `--cwd`, as given and as its real path, is the place `R/.claude/worktrees/rest-<N>` of the issue `N`; the run at `R` can be read and has `N` in flight, recorded as made in that directory; and the directory is bound to the issue: its mark and its `origin` are those recorded with the issue (requirement "Each issue of a rest run runs in a directory of its own"). When all of them hold and `K` is not the token of the run, `init` SHALL exit with code 4 and write no run state; it SHALL compare the token before it refuses for the review flag, so that a session that was taken over gets code 4 whatever the review flag of the run has become. With `R`, `init` SHALL also refuse with a usage error when the path or the requested path it is given is not the path of the run at `R`, or the interaction is not the one that goes with it (`PR` unattended, `direct-commit` attended): an issue of a rest run runs on the path of its run. Before it checks any other option, `init` SHALL look at the place of `--cwd`: when `--cwd` is the directory that a rest run made for `N`, it SHALL hold the lock of that run and check the token it was given (`--rest-token`; none when that is `none` or missing) as every write of the close stage does, and SHALL exit with code 4 and write no run state when the token does not hold, with `--rest-root none` as with `R`. A usage error of its other options comes after that, so that a value lost on the way gets code 4 at that place. With `none`, `init` SHALL decide by the place of `--cwd` alone and SHALL NOT read the run of the issue that an earlier `init` recorded at `--cwd`, which it is about to replace: it SHALL refuse with a usage error, and write no run state, when `--cwd` is in the working tree of a rest run that has `N` in flight in a directory of its own, or in the directory of an issue of such a run other than the one it made for `N` (that one is refused with code 4, above). `--cwd` is in the working tree of the run at `R` when it is `R` or the top of the repository that holds it, as git names it, is `R`; and in the directory of an issue of that run when that top is `R/.claude/worktrees/rest-<M>`, whatever `M` is: a folder below either is in it too, and so is a path written with other letter case on a file system that does not tell letter case apart. `init` SHALL record `R` in the run of the issue, and no token. `run` SHALL stop without merging when that record names `R` and the run at `R` cannot be read, has ended, or does not have the issue in flight in that directory, bound to it: the review flag of the issue's rest run can no longer be read.

`run` SHALL take `--rest-token K`. When the record names `R`, `run` SHALL stop without merging when `--rest-token` is not given or `K` is not the token of the run at `R`: another session has taken the run over, and the issue is that session's. Right before it asks GitHub to merge, or pushes on the direct-commit path, `run` SHALL take the lock of the run at `R` (requirement "The commands of one rest run do not overlap") and read the run again, and SHALL stop without merging or pushing when it cannot get the lock within the wait, when `K` is no longer the token of the run, or when the run no longer has the issue in flight in that directory, bound to it. It SHALL hold the lock until the merge call or the push has returned: a `start --take-over` that comes meanwhile waits for it. `run` SHALL also stop without merging when the run at `R` was stopped (`stop`), both when it starts and when it reads the run again before the merge or the push: a stopped run hands out nothing, merges nothing more and pushes nothing more.

Every write the close stage makes to its own files at `--cwd` for an issue of a rest run SHALL be made while it holds the lock of that run, after it checked the token under that lock, so that a take-over cannot come between the check and the write. These writes are a closed list: `init` writing the run of the issue; `gate` writing the round it judged into that run, removing its previous answer file and writing its answer file for the next block (`--write-answer`, #623), and `next` writing its fix answer there (the verify stop modes, #595); `run` removing the result of an earlier close stage and writing its own result; `reset` removing both. `gate` and `next` SHALL take `--rest-token K` for that: without the token of the run, `gate` records no round, leaves the previous answer file as it is, writes no answer file and is unparseable, and `next` records no fix answer and answers stop, so that the close stage merges no round a session that was taken over judged. (The fetches the close stage makes in the clone are git's writes to the clone, not to these files.) The token is checked for every issue the run made a directory for, whether it is in flight or recorded since: a session that was taken over writes nothing for its issue also after the session that holds the run recorded it, and `init` with `--rest-root none` writes nothing there either. The directory of an issue is that directory however its path is spelt: `--cwd`, or a folder above it, is compared with the place `R/.claude/worktrees/rest-<N>`, where `R` is the folder three levels above that folder, and that folder with the directory the run recorded for `N`, as folders (device and inode), so that a folder below the directory of an issue is in it, so that another letter case on a file system that does not tell letter case apart, or another path to the same folder, is the same directory and is refused the same way. For these checks a run is there as long as its state is there and can be used, however long ago it last wrote: it ends with its report, or when a new `start` replaces it (requirement "Start prints the list and resumes an unfinished run"). Its token SHALL hold for it, as it holds for the commands of `rest-queue.py` (one function of `reststate` decides that for both helpers), and a command without a token SHALL be refused in a directory it made, so that a run that has been idle for 24 hours does not have two writers. A token given for the directory of an issue whose run cannot be found there any more (it ended with its report, a new run replaced it, or its state cannot be read) is not the token of a run: the command SHALL refuse as for a token that is not the run's. Without a token the command is that of a run that names the issue (`/idd-all #N` in a directory a rest run left), and goes on.

`reset --finish yes` SHALL also remove the gate's answer file of the issue, through the function the gate uses to remove it (#623), and clear the unattended marker of the directory, through the plugin's one implementation of the marker, while it holds both locks; with a token that is not the run's it removes and clears nothing.

`run` SHALL find a merge this run already made: when the result at `--cwd` was written by the same run (its `run_id`) and says `merged`, `run` SHALL keep it and answer merged without asking GitHub to merge again; when it says that a merge may have happened (`merge_attempted` true), `run` SHALL read that pull request, and answer merged when it is merged at the verified commit, or stop and keep the result when that cannot be read. When GitHub has the pull request merged at the verified commit but gives no merge commit yet, `run` SHALL read it again, as often and as long as it does after a merge it made, and only then stop, keep the result and say so. The result that `run` writes before it asks GitHub to merge SHALL hold what the result of a merge holds apart from the merge itself (the verify report, the base that was reviewed, CI, the in-scope LOW findings, the default branch and the proposed corrections), so that a merge found from it reports what a merge made without the interruption reports. A merge found this way whose result cannot be written is still answered merged, as a merge made in this call is. The close stage SHALL write each result in one step (a new file moved into place), so that no result is left half written. Only a result of another run, or one of this run that no merge was made for, is removed: a result that cannot be read is kept, and `run` stops without merging, since it may be the record of a merge. A command that cannot get the lock within the wait SHALL write nothing: `init` and `reset` exit with code 4, and `run` exits with code 3 without merging. The one exception is the result of a `run` that merged: it is written whatever the token is by then, because it records a merge made with the token of the run under its lock, and the confirmation of the close (`confirm-close`) reads it.

A session that was taken over writes nothing for the issue. `run` SHALL write nothing and remove nothing at `--cwd`, and exit with code 3 and say why, when it was given no token or a token that is not the token of the rest run that the record names or that has the issue in flight at `--cwd`. `close-stage.py reset --cwd D --issue N` SHALL take `--rest-token K`, and SHALL exit with code 4 and remove nothing when `D` is the directory of issue `N` that a rest run has in flight there and `K` is not the token of that run.

`close-stage.py init` records the run of one issue, and `close-stage.py run` merges when that record says review is off. `init` SHALL refuse to record review as off for an issue that a rest run with review on has in flight: it SHALL exit with a usage error and write no run state, so that `run` finds none and stops at verified. Its message SHALL name both ways out: give `--review yes`, or, when the issue was named by a person while that rest run is unfinished, end the rest run first. `run` SHALL stop without merging for an issue that such a run with review on has in flight, whatever the record of that issue says: the flag can be added to the run after `init` recorded the issue. `run` reads that state once, when it starts.

`close-stage.py rest-review --cwd C --repo O/R --issue N` SHALL print the reading as one word. This list is closed.

- `on`: the run of the issue at `C` names a rest root `R`, `C` is the place of `N` below `R`, and the run at `R` has review on and `N` in flight in `C`, bound to it.
- `off`: the run of the issue at `C` names a rest root whose run has review off and `N` in flight in `C`, bound to it; or it names none, or there is no run of the issue at `C`, and no rest run has `N` in flight in `C` or at `C`.
- `elsewhere`: the run of the issue at `C` names no rest root, or there is none, and a rest run has `N` in flight in a directory of its own, and `C` is in the working tree of that run or in the directory of one of its issues (as for `init` above). The pipeline of the issue then runs in the wrong place, or without its rest root.
- `unreadable`: the run of the issue names a rest root whose run cannot be read, has ended, or does not have `N` in flight in `C`, bound to it, or `C` is not the place of `N` below it; or a state file of a rest run that was changed in the last 24 hours is not a usable state.

`rest-review` reads and takes no token. `init` with `--rest-root none` SHALL refuse as said above whatever the review value, and its message SHALL name the directory the issue runs in. `unreadable` does not change what `init` does. `run` SHALL stop without merging for `elsewhere` and for `unreadable`, and its reason SHALL say which. Phase 5 of `idd-all` SHALL take the review of a rest run from that command and from nowhere else, and SHALL treat every word other than `off` as review: the close stage stops at verified for it, so the body of the pull request does not promise a merge.

The 24 hours count from the last time the rest run wrote its state, which it does at every hand-out and record; a run that has written nothing for that long is over as far as this check goes, as it is for `start`. Whether a file at the place of a state can be read is decided in one place, for `rest-queue.py` and `close-stage.py` alike (`scripts/lib/reststate.py`): both open a state file through one function that does not follow a symbolic link, does not wait on a file that is not a regular file (a FIFO), accepts only a regular file and takes the age from the file itself; neither reads a state file or a state folder that is a symbolic link; and a file that `start` stops on is a file whose review flag the close stage does not take either, however its `review` entry reads. A state file that is a symbolic link counts as a file that cannot be used: one changed in the last 24 hours makes `start` stop and the close stage stay at verified, and an older one is replaced by a new run.

The result file of the close stage SHALL be in one of five states (closed list): none; unreadable (it may be the record of a merge); pending (a merge may have happened and is not confirmed: `merge_attempted` is true and the status is not `merged`; `run` prints and writes such a result with the status `merge-unconfirmed`); merged; other. One rule SHALL decide whether a result may be removed or replaced, for `init`, `reset` and `run` alike: a pending or unreadable result is kept. `run` SHALL settle a pending result of any run of the issue by reading its pull request: merged at the commit it names, with a merge commit, makes it merged (and this call answers it); not merged makes it removable; merged at another commit, unreadable, or merged without a merge commit after the reads a merge of its own makes, keeps it pending and stops with the status `merge-unconfirmed`. `run` SHALL read a result only when the run of the issue at `--cwd` is one of the repository and the issue it is given. A merge is closed by the session it was answered to first: `run` SHALL write, with a merged result, to whom it answered (the token, or none), and SHALL answer a later call from that result with `closes` true only for the same token (or no token, for a run that names the issue); a call with another token gets `closes` false, and `idd-all` then neither closes the issue nor deletes the branch with it. In rest mode it then runs `settle-merge` with the token of the run, which takes the close over when the earlier session has stopped and the issue is open; a run that names the issue says that the session the merge was answered to closes it. In a rest run, `reset` SHALL remove nothing when it cannot hold the lock of the issue as well as the lock of the run.

The right to close a merge SHALL be claimed once, under the lock of the run: `run` writes a merged result, and the session it answers, only when no merged result answered to another session is there; otherwise its answer has `closes` false. A merged result answered to another session is not removable: `reset` keeps it, and the run of the issue with it, for the session that closes the issue. When `reset` keeps a result that may record a merge, it SHALL keep the run of the issue too: settling the result needs both. The result written before the merge call SHALL name its repository and issue, and `run` SHALL settle a pending result only for those; one of another repository or issue is kept. A pending result is removable only when GitHub reads the pull request as `OPEN` or `CLOSED`; any other state, or none, keeps it pending. A `run` given a repository or an issue that the run of the issue at `--cwd` is not of SHALL write no result.

An answer of `run` SHALL have `closes` true only when the claim is on disk: when the merged result cannot be written, or the lock of the run cannot be taken to write it, the answer is still merged and has `closes` false. `init` SHALL write no run state, exit with code 3 and change nothing when the result at `--cwd` is a merged one answered to another session: that session closes the issue with both. A result that may record a merge (pending, or one that cannot be read) is kept by `init` together with the run it goes with: `init` writes no run state, exits with code 3 and names `close-stage.py settle-merge`, which settles it by its pull request. After the rest run ended (its report deleted its state), `run` without a token at the directory of the issue SHALL settle a pending result that the clean-up kept, by its pull request, as for any run; with the token of the ended run it is refused.

`close-stage.py settle-merge --cwd C --repo O/R --issue N [--rest-token K] [--merged-branch delete|keep]` SHALL settle what an earlier close stage left at `C`, under the lock of the run when the folder belongs to one, and SHALL NOT merge anything (#668). Its answers are a closed list of four: `none` (no result that may record a merge; nothing changes), `not-merged` (the pull request of a pending result is open or closed: the result and the run it goes with are removed, under the lock of the issue), `merged` (with `closes` and `claim` as `run` gives them), each with code 0; and `unsettled` with code 3 (what `run` cannot settle either, or a result of another repository or issue: everything is kept). It SHALL write or remove nothing, and answer `unsettled`, when the result or the run of the issue is no longer the one it read before it asked GitHub: it looks again under the lock under which it writes. It SHALL refuse a token as `init` does, with code 4, also when the lock of the run cannot be opened. `run` SHALL likewise keep a result that changed since it read it, and stop: also when it found the merge and would write it over that result. A merged result answered to another session SHALL be handed to the caller, which then holds the close, only when the caller gives the token of the run and GitHub reads the issue as open: a claim says that a session once had the close, and an open issue that this session did not make it. Otherwise the answer is `claim` `other` and the result is as it was. That the earlier session has stopped is what a person makes sure of before a take-over ("What a rest run does not guard against", 6): `settle-merge` cannot tell. With `--merged-branch keep`, a merge this call closes keeps its branch whatever the record of the earlier run says, also when the merge was answered to this caller before; with `delete` the record decides.

A merged answer of `run` SHALL say whose its close is, in `claim`: `mine` (this call holds it, `closes` true), `other` (it was answered to another session: in rest mode `settle-merge` can take it over, see requirement "idd-all runs rest mode as a loop over the single-issue pipeline"), or `unwritten` (the claim could not be written: nobody holds it, and `run` again claims it). `idd-all` SHALL hand over each as what it is: the hand-over to another session only for `other` in a run that names the issue.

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
| review off, #5 in flight | the directory of #5 | `none` | `no` | 4 | no |
| review off, #5 in flight | `T` | `none` | `no` | 64 | no |
| review on, #5 in flight | `T` | `none` | `yes` | 64 | no |
| review on, #9 in flight | `T` | `none` | `no` | 0 | yes |
| none | `T` | `none` | `no` | 0 | yes |
| none | `T` | `T` | `no` | 64 | no |

- **GIVEN** a repository at `T` with the rest run of the first column
- **WHEN** `close-stage.py init` runs for issue 5 with `--cwd` as the second column says and the `--rest-root` and the review value of the next two columns, `--rest-token` the token of the run where `--rest-root` is `T` and `none` where it is `none`, and otherwise valid arguments
- **THEN** the exit code and the run state of #5 are those of the row; in the rows that give `none` with #5 in flight and run in `T` the message names the directory of #5

##### Example: init binds the issue to its directory

| after `next` handed out #5 at `T` | `init --issue 5` in the directory of #5 with | exit | the run of #5 there afterwards |
| --- | --- | --- | --- |
| nothing | `--rest-root T` and the token of the run | 0 | names `T` |
| nothing | `--rest-root T` and another token | 4 | none |
| the directory of #5 was moved away and another clone of the same `origin` was put at its place | `--rest-root T` and the token of the run | 4 | none |
| `origin` of the directory of #5 was set to another URL | `--rest-root T` and the token of the run | 4 | none |
| a folder `U` outside `T` is given as `--rest-root` | `--rest-root U` and the token of the run | 64 | none |
| an `init --rest-root T` succeeded | `--rest-root none` | 4 | names `T` |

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
- **THEN** `init` exits 64 (4 in the rows of the directory of an issue the run made or a folder below it, where the one decision comes first) and writes no run state there, and `rest-review` prints `elsewhere`

##### Example: a session that was taken over writes nothing for its issue

- **GIVEN** a rest run at `T` in which #5 is in flight, an `init --rest-root T` for #5 that succeeded in its directory, a result file of an earlier close stage of #5 there, and then a `start --take-over`
- **WHEN** `close-stage.py reset` and `close-stage.py run` for #5 run in the directory of #5 with the token of the start before the take-over, and `reset` once without a token
- **THEN** `reset` exits 4 both times; `run` exits 3 and says that another session has taken the rest run over; and the run state and the result file of #5 there are as they were

##### Example: an issue of a rest run runs on the path of its run

| the run at `T` is on | `--path` | `--requested-path` | `--interaction` | exit |
| --- | --- | --- | --- | --- |
| `PR` | `direct-commit` | `direct-commit` | `attended` | 64 |
| `PR` | `PR` | `direct-commit` | `unattended` | 64 |
| `PR` | `PR` | `PR` | `unattended` | 0 |
| `direct-commit` | `PR` | `PR` | `unattended` | 64 |
| `direct-commit` | `direct-commit` | `PR` | `attended` | 64 |
| `direct-commit` | `direct-commit` | `direct-commit` | `unattended` | 64 |
| `direct-commit` | `direct-commit` | `direct-commit` | `attended` | 0 |

- **GIVEN** a rest run at `T` on the path of the row in which #5 is in flight
- **WHEN** `close-stage.py init --rest-root T` with the token of the run runs for #5 in its directory with the options of the row
- **THEN** the exit code is that of the row, and it writes a run state only when it exits 0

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

##### Example: the close stage finds the merge it already made

| the result of the earlier `run` of this run | the second `run` |
| --- | --- |
| `merged` | answers merged, asks GitHub to merge nothing, and the result is as it was |
| `stopped` with `merge_attempted` true, and the pull request merged at the verified commit | answers merged and asks GitHub to merge nothing |
| `stopped` with `merge_attempted` true, and the pull request open | goes through its checks and merges |
| `merged`, written by another run (another `run_id`) | does not answer merged from it |
| `stopped` with `merge_attempted` true, and the pull request cannot be read | stops (exit 3), asks GitHub to merge nothing, and the result is as it was |
| `stopped` with `merge_attempted` true, written before the merge call of a `run` with a verify report and a proposed correction, and the pull request merged at the verified commit | answers merged with that verify report and that proposed correction |
| `stopped` with `merge_attempted` true, and the pull request merged at the verified commit, its merge commit given only at the second read | answers merged with that merge commit and asks GitHub to merge nothing |
| `stopped` with `merge_attempted` true, and the pull request merged at the verified commit without a merge commit yet, read after read | stops (exit 3), says that GitHub gives no merge commit yet, asks GitHub to merge nothing, and the result is as it was |
| a file that is not JSON | stops (exit 3), asks GitHub to merge nothing, and the result is as it was |
| `merge-unconfirmed`, written by another run, and the pull request merged at its commit | answers merged, with `closes` true, and asks GitHub to merge nothing |
| `merge-unconfirmed`, written by another run, and the pull request open | goes through its checks and merges |
| `merged`, written by this run, answered to no token | answers merged with `closes` true |
| `merged`, written by this run, and `run` is given another `--repo` | does not answer merged from it, and the result is as it was |
| `stopped` with `merge_attempted` true, for another repository | stops (exit 3), asks GitHub to merge nothing, and the result is as it was |
| `stopped` with `merge_attempted` true, and the pull request read without a state | stops (exit 3), asks GitHub to merge nothing, and the result is as it was |

- **GIVEN** a run of issue #7 whose pull request has a clean verify report and checks that pass, and the result of the row at its `--cwd`
- **WHEN** `close-stage.py run` runs
- **THEN** it does what the row says

##### Example: init refuses an earlier token before it looks at the review flag

- **GIVEN** a rest run at `T` with review off, in which #5 is in flight, and then a `start --take-over --review yes`
- **WHEN** `close-stage.py init --rest-root T --review no` runs for #5 in its directory with the token of the start before the take-over
- **THEN** it exits 4 and writes no run state

#### Scenario: a rest run state that cannot be read stops the close stage

- **WHEN** #5 is in flight in a rest run, `close-stage.py init --rest-root T` for #5 succeeded in its directory, the rest run state is then overwritten with text that is not JSON, and `close-stage.py run` for #5 runs with the token of that run, and again without a token
- **THEN** both exit 3, merge nothing and write nothing, and the reason of each says that the state of the rest run is there but cannot be used (whose directory this is cannot be read)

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
- **THEN** `rest-review` prints the word of the row; for those three rows `start` exits 3 and `run` stays at verified and says that the state of the rest run is there but cannot be used; `rest-review` at `T` prints `elsewhere` in the second and the third row; the line of `skills/idd-all/SKILL.md` that sets `REST_REVIEW` calls `close-stage.py rest-review`, and no line of the skill reads the state file of the rest run with `jq`; and that line together with the one after it, run as they are written with the review of the issue set to no, leave it at no for `off` and for no file, and make it yes for `on`, for `elsewhere` and for `unreadable`

##### Example: a run that is gone stops the close stage of a rest issue

| after `init --rest-root T` for #5 succeeded in its directory | `close-stage.py run` for #5 |
| --- | --- |
| nothing happens | does not give the reason of the other rows |
| the run is resumed with `--review yes` and ended with `report` | exits 3, and its reason says that the rest run of the issue cannot be found |
| the run is ended with `report`, and a new run hands out #9 | exits 3, and its reason says that the rest run of the issue cannot be found |

- **GIVEN** a rest run at `T` started with `--review no` in which #5 is in flight, and a `close-stage.py init --rest-root T` for #5 with `--review no` that succeeded in the directory of #5
- **WHEN** what the row says happens (a resumed run is taken over with `start --take-over`), and then `close-stage.py run` for #5 runs there with the token of the last `start`
- **THEN** the close stage does what the row says


##### Example: a result that may record a merge is kept

| the result of issue #7 | the command | the result afterwards |
| --- | --- | --- |
| `merge-unconfirmed` | `reset` | as it was, and so is the run of the issue |
| `merge-unconfirmed` | `init` | as it was, and so is the run of the issue: `init` exits 3 |
| `merge-unconfirmed` | `init` | as it was |
| a file that is not JSON | `reset` | as it was |
| `merged` | `reset` | removed |

- **GIVEN** a run of issue #7 and the result of the row at its `--cwd`
- **WHEN** the command of the row runs
- **THEN** the result is as the row says

##### Example: the session a merge was answered to closes it

- **GIVEN** a rest run at `T` in which #5 is in flight, `init` for #5 done in its directory with the token `K`, and a merged result of that run answered to `K`
- **WHEN** `close-stage.py run` runs with `K`, and, after a `start --take-over` that printed `L`, with `L`
- **THEN** both answer merged; with `K` `closes` is true, with `L` it is false

##### Example: a clean-up that cannot hold the lock of the issue removes nothing

- **GIVEN** a rest run at `T` in which #5 is in flight, `init` for #5 done in its directory, and the lock file of the issue made a folder, so that it cannot be opened
- **WHEN** `reset --finish yes` runs there with the token of the run
- **THEN** it exits 3 and the run state of #5 is still there

##### Example: the close of a merge is claimed once

| at the place of the result of #5 | the final write of `run`, answering the merge to `K` | afterwards |
| --- | --- | --- |
| a merged result answered to `L` | writes nothing, and answers `closes` false | the result answered to `L` is as it was |
| a pending result | writes the merged result answered to `K`, and answers `closes` true | the result says merged, answered to `K` |

- **GIVEN** a rest run at `T` in which #5 is in flight with `init` done in its directory, and the result of the row
- **WHEN** the final write of `close-stage.py run` (the one function every call of `run` ends with) runs for a merge answered to `K`
- **THEN** it does what the row says

##### Example: the clean-up keeps the merge another session closes

- **GIVEN** a rest run at `T` in which #5 is in flight, `init` for #5 done in its directory, a merged result there answered to `K`, and then a `start --take-over` that printed `L`
- **WHEN** `reset --finish yes` runs there with `L`
- **THEN** the result and the run of #5 are still there

##### Example: the close of a merge that could not be written

- **GIVEN** a rest run at `T` in which #5 is in flight with `init` done in its directory, and a pending result there
- **WHEN** the final write of `close-stage.py run` answers a merge to `K` and the merged result cannot be written
- **THEN** its answer is merged with `closes` false, and the pending result is as it was

##### Example: init keeps the merge another session closes

- **GIVEN** a rest run at `T` in which #5 is in flight, `init` for #5 done in its directory, a merged result there answered to `K`, and then a `start --take-over` that printed `L`
- **WHEN** `init` runs there with `L`
- **THEN** it exits 3, and the run of #5 and the result are as they were

##### Example: a merge left unconfirmed is settled after the run ended

- **GIVEN** a rest run at `T` in which #5 is in flight with `init` done in its directory, a pending result there for this repository and #5, then the clean-up `reset --finish yes` with `K`, `record` and `report`; and a pull request of #5 that GitHub reads as merged at the verified commit
- **WHEN** `close-stage.py run` runs in the directory of #5 without a token, and then again with `K`
- **THEN** the result and the run of #5 are still there before; without a token it exits 0 and answers merged with `closes` true; with `K` it exits 3

##### Example: the session that took the run over takes the close of one that stopped

| `settle-merge` with | issue #5 on GitHub | answer | the result |
| --- | --- | --- | --- |
| `L` | closed | merged, `closes` false, `claim` `other` | as it was |
| `K` | open | code 4 | as it was |
| no token | open | code 4 | as it was |
| `L` | open | merged, `closes` true, `claim` `mine` | answered to `L`; a later `run` with `L` answers `closes` true |

- **GIVEN** a rest run at `T` in which #5 is in flight with `init` done in its directory, a merged result there answered to `K`, and then a `start --take-over` that printed `L`
- **WHEN** `close-stage.py settle-merge` runs in the directory of #5 as the row says
- **THEN** it answers and leaves the result as the row says

##### Example: an earlier close stage is settled without a merge

| the result at `C` | its pull request on GitHub | answer of `settle-merge` | afterwards |
| --- | --- | --- | --- |
| none | (not read) | `none` | the run is as it was |
| pending | open | `not-merged` | the result and the run are gone, and `init` records a new run |
| pending | merged at the verified commit | `merged`, `closes` true | the result says merged |
| pending | merged at the verified commit, `--merged-branch keep` | `merged`, `closes` true | the run says to keep the branch |
| pending | cannot be read | `unsettled`, code 3 | the result and the run are as they were |
| pending, and another command writes a merged result while the pull request is read | open | `unsettled`, code 3 | that merged result and the run are there |
| pending, and another command writes another run there while the pull request is read; `--merged-branch keep` | merged at the verified commit | `unsettled`, code 3 | the pending result and that new run are as they were |

- **GIVEN** a run of an issue at `C` that no rest run made, whose record says to delete the branch, and the result of the row
- **WHEN** `close-stage.py settle-merge` runs there without a token
- **THEN** it answers as the row says, and no pull request is merged

### Requirement: The commands of one rest run do not overlap

`rest-queue.py` `start`, `next`, `record`, `stop` and `report` SHALL each hold an exclusive lock on the file `idd-all-rest.lock` in the state folder of the run, from before they read the run state until after their last write. Without it, two sessions that call the helper for the same run at the same time each act on a state the other is about to replace: a `next` can hand out an issue whose directory the other `next` is making, and a `record` that read the state before a `start --review yes` can write review off again. The lock file SHALL be opened without following a symbolic link. A command that finds the lock held SHALL wait for it, at most 30 seconds, and SHALL then exit with code 4 and a reason line that says another rest command for this run is going on and that two sessions are not to run the same rest run. Code 4 means that another session has this run, or may have it: the lock is held, a token is not the run's, or `start` without `--take-over` found an unfinished run. It is not a failure of the run: `idd-all` SHALL end the invocation and SHALL NOT call `stop` or `report`, which would end the run of the other session, and SHALL NOT call `next` again. `here`, `where`, `list` and `close-stage.py rest-review` read and do not take the lock; the close stage takes it for each write it makes for an issue of a rest run and right before the merge or the push (requirement "A rest run keeps its review flag"). Both helpers take the lock through one function.

A run is run by one session: the one that holds its token (requirement "Start prints the list and resumes an unfinished run"). Every command of `rest-queue.py` other than `args`, `list`, `start` and `dirs` — `next`, `where`, `here`, `recheck`, `record`, `stop` and `report` — SHALL be given the token as `--token`, and SHALL exit with code 4 and change nothing when it is not the token of the run. `dirs` takes no token because it reads no run state and changes nothing (requirement "The directories of issues can be listed for a person"). So SHALL `close-stage.py init` with a rest root, and `close-stage.py reset` in the directory of an issue that a rest run made; `close-stage.py run` for such an issue, or for an issue whose record names a rest root, SHALL stop without merging or pushing and write nothing; and `close-stage.py gate` and `close-stage.py next` SHALL write nothing into the run of such an issue, and `close-stage.py settle-merge` SHALL settle nothing there and exit with code 4 (requirement "A rest run keeps its review flag"). These are the commands that change a rest run or what the close stage holds or does for an issue of one. `close-stage.py rest-review` only reads the state of a rest run and prints a word, and `init` and `run` read it to refuse: they take no token for that. `close-stage.py place --cwd C [--issue N] [--rest-token K]` only checks: it SHALL exit 4, and say why, where `init`, `reset`, `gate` and `run` would refuse at `C` (requirement "One decision says who may write in the directory of an issue"; without `--issue` the issue is not known), and 0 otherwise; it writes nothing. `close-stage.py confirm-close` and `close-stage.py delete-branch` (#644) act on a merge that `run` made with the token of the run, holding its lock: they take no token, and the session that made the merge finishes it, as it runs `/idd-close` (requirement "idd-all runs rest mode as a loop over the single-issue pipeline"). A command that only refuses or reports does not need the token; every command of either helper is in one of these lists, which are closed, and a check of this capability SHALL find a command that is in none. Both helpers SHALL compare a token in one function. `start --take-over` is the only way to take a run over; the session that had it ends its invocation at its next command.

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

##### Example: a session that was taken over writes nothing, whatever became of the run

| what became of the run at `T` after #5 was handed out to the session that holds `K` | each command, given `K` |
| --- | --- |
| nothing: that session holds the run | goes on |
| taken over (`start --take-over`) | refused |
| taken over, and #5 recorded since | refused |
| taken over and stopped (`stop`) | refused |
| taken over and ended with `report` | refused |
| ended with `report`, and a new run that has not handed out #5 | refused |
| its state overwritten with text that is not JSON | refused |
| nothing, but the run has written nothing for 25 hours | goes on |

- **GIVEN** a rest run at `T` that `start` began, printing `K`, in which `next` handed out #5, `close-stage.py init --rest-root T` for #5 with `K` succeeded in its directory, that directory's state folder holds a result, a gate answer and the unattended marker, and #5 has a clean verify report of the commit `gate` is given, by the account of the session, posted after that `init` (`gate` reads the reports since the run of the issue began); then what the first column says
- **WHEN** each command runs with `K`, each from that same state, except that for `run` the result records a merge of pull request 9 that was not confirmed and GitHub reports that pull request merged: `next`, `where`, `record --issue 5`, `stop` and `report` of `rest-queue.py` at `T`, `here` in the directory of #5, and `init --rest-root T`, `reset --finish yes`, `gate --write-answer yes`, `run` and `place` of `close-stage.py` in the directory of #5
- **THEN** a refused command exits with a code other than 0 and changes nothing: the bytes of the run state at `T` and of every file in the state folder of the directory of #5 are those before it; a command that goes on is not refused for its token (it does not say that the token is not the run's, that no token was given, or that the run of the directory cannot be found) and does its work (#670): `next`, `where`, `stop`, `here`, `place` and `reset` exit 0, `reset` removing the result of #5; `init` exits 0, except in the last row, where the review flag of a run quiet for 24 hours is not read: there `init` exits with a code other than 0 and 4, writes nothing and says that the run does not have #5 in flight; `record` exits 0 and records #5 as stopped; `report` exits 0 and removes the run state at `T`; `gate` exits 0, judges the report clean and records one round in the run of #5, of the commit it was given and of that report; and `run` exits 0, asks GitHub for pull request 9 and records the merge as `merged`, of pull request 9 at the verified commit, with the merge commit GitHub reports

##### Example: a run that names the issue goes on in a directory a run left

| what became of the run at `T` | `init --rest-root none`, `reset --finish yes`, `gate --write-answer yes`, `run` and `place` of `close-stage.py`, without a token, in the directory of #5 |
| --- | --- |
| nothing: a session holds the run and has #5 in flight | refused |
| a session holds the run, and #5 was recorded since | refused |
| a session holds the run, and #5 was recorded since; the command runs in a folder below the directory of #5 | refused |
| nothing, but the run has written nothing for 25 hours | refused |
| ended with `report` | goes on |
| ended with `report`, and a new run that has not handed out #5 | goes on |

- **GIVEN** the rest run of the example above, then what the first column says
- **WHEN** each command of the second column runs without a token (as `/idd-all #5` runs them in that directory), each from that same state
- **THEN** a refused command exits with a code other than 0 and changes nothing in the state folder of the directory of #5; a command that goes on is not refused for a token; `init`, `reset`, `gate` (a clean report is there) and `place` exit 0, and `run` after that `init` gets to its own guardrails

##### Example: the lock of the run that made the directory cannot be opened

| `close-stage.py init` in the directory of #5 | exit |
| --- | --- |
| `--rest-root none`, without a token | 4, and it says to end the invocation |
| `--rest-root T`, with the token of the run | 3 |
| `--rest-root none`, without a token, after the run was reported and a new run began that did not hand out #5 | 3 |

- **GIVEN** a rest run at `T` with #5 in flight, and the lock file of the run made a folder, so that it cannot be opened
- **WHEN** `init` runs as the row says
- **THEN** it exits with the code of the row, and nothing in the state folder of the directory of #5 changes

##### Example: another spelling of the directory of an issue is the same directory

| the directory of #5 given as | each command |
| --- | --- |
| its path with `.claude` in other letter case, on a file system that does not tell letter case apart | refused |
| its path with `T` in other letter case, on a file system that does not tell letter case apart | refused |
| its path through `/System/Volumes/Data`, on macOS | refused |

- **GIVEN** the rest run of the example above, taken over (`start --take-over`) after #5 was handed out to the session that holds `K`; and the same run not taken over, with #5 in flight
- **WHEN** `init --rest-root T`, `reset --finish yes`, `gate --write-answer yes` and `run` of `close-stage.py` run with `K` in the run that was taken over, and `init --rest-root none` and `reset --finish yes` run without a token in the run that was not, each from that same state, in the directory of #5 given as the row says (a row that the system cannot spell is skipped, and says so)
- **THEN** each command exits with a code other than 0 and changes nothing in the state folder of the directory of #5

##### Example: every command of a run takes its token

- **GIVEN** a run at `T` in which #5 is in flight, and the commands that `rest-queue.py` and `close-stage.py` dispatch, read from the helpers themselves
- **WHEN** every command of `rest-queue.py` other than `args`, `list`, `start` and `dirs` runs with a token that is not the run's, and once without a token; and `close-stage.py init --rest-root T` for #5 in its directory runs with a token that is not the run's
- **THEN** each exits 4 with a token that is not the run's, and with a usage error without one; the bytes of the run state are those before; every command of `rest-queue.py` is `args`, `list`, `start`, `dirs` or one of the commands that take a token; and every command of `close-stage.py` is `init`, `run`, `reset`, `gate`, `next`, `settle-merge`, `push`, one of the commands that do not change what the close stage holds for an issue of a rest run (`rest-review`, `pr-check`, `place`), or one of the commands that act on a merge the close stage already made (`confirm-close`, `delete-branch`)
