## MODIFIED Requirements

### Requirement: Each issue is attempted at most once per run

`rest-queue.py next` SHALL re-read the open issues and hand out the first issue of the run order that this run has not handed out before, recording it in the run state as in flight at that moment. When no such issue exists it SHALL print `done`. While an issue is in flight and has no recorded outcome, `next` SHALL hand out that same issue again with `in_flight` true and SHALL NOT hand out another one. With it, `next` SHALL print the directory of that issue as `dir`, and as `branch` the branch that is checked out in that directory when it is a branch of that issue (`idd/<N>` or `idd/<N>-…`), or `null` otherwise. With every issue it hands out, in flight or not, `next` SHALL print the path of the run as `path`; for an issue in flight on the direct-commit path it SHALL also print `ahead` and `resume` (requirement "A rest run takes one path for all its issues").

An issue opened after the run started SHALL be handed out by a later `next` when it is a candidate.

`next` does not look at what the working tree at `--cwd` holds: the issue runs in a directory of its own (requirement "Each issue of a rest run runs in a directory of its own").

Rest mode does not take over work that exists. Before it hands out a candidate, `next` SHALL ask four things, in this order, and SHALL hand the issue out only when none of them finds work. This list is closed.

1. A local branch of that issue in the repository at `--cwd` (`idd/<N>` or `idd/<N>-…`): the reason is `existing work: local branch <name>`.
2. A commit of that issue on another local branch below `idd/` in that repository, which the default branch does not have: the reason is `existing work: local branch <name> has a commit of it (<abbreviated commit>)` and names the default branch. A commit is the work of issue `N` in these two cases only: its subject ends in `(#N)` (one or more such groups at the end count, each with one number or several), or a line of its message outside a code fence starts with `Refs` and holds `#N` by the rule of `scripts/lib/issuerefs.py`. The default branch is `origin`'s as of the last fetch in that repository, or the local one when there is none; with neither, no commit is compared, and `start` says so.
3. A directory at the place of that issue's directory that this run did not record for it: the reason is `existing work: directory <path>`, followed by the statement that rest mode removes no directory and that a person is to look at it and delete it.
4. The existing-work check of the single-issue pipeline (`scripts/check-existing-work.sh`), the only implementation of that question. `next` SHALL hand the issue out only when the verdict is `clear`. For `resume` and `blocked` the reason is `existing work: ` followed by the reason the check gave. For every other answer (the verdict `unknown`, a check that failed, an answer that cannot be read) the reason is `existing work: could not be determined` followed by what the check said: a lookup that was not completed does not show that there is no work.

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

`rest-queue.py start --path P [--requested-path Q] --review yes|no` SHALL print the number of open issues, the issue numbers of every class, and the run order, before any issue is handed out. It SHALL print issue numbers only, no issue titles. The run order it prints SHALL hold only the candidates that have neither a local branch in the repository at `--cwd` (`idd/<N>` or `idd/<N>-…`), nor a commit on another local `idd/` branch there (as `next` reads them), nor a directory at the place of their directory. The candidates that have one SHALL be printed on a line of their own, which says that they are recorded as existing work when their turn comes, and names the branch of each one that is there because of a commit. `start` SHALL also say that a candidate with a pull request or a branch on GitHub is recorded as existing work when its turn comes. Every reason and every time it prints from the run state SHALL be on one line, without control characters and no longer than the helper's limit for a reason, whatever the state file holds. A path it prints from the run state is printed as it is, neither shortened nor with its white space folded; a state that holds a path with a character that cannot be printed as it is, is not a state this helper can use.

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

## ADDED Requirements

### Requirement: A local branch with the work of several issues keeps each of them out of the run

A rest run SHALL NOT start over an issue whose commits are on a local `idd/` branch that is named after another issue. `next` SHALL record it as existing work, with the branch and the commit in the reason, and `start` SHALL list it apart from the run order.

#### Scenario: a cluster branch of another session

- **GIVEN** a local branch `idd/4-5-many` with a commit whose subject ends in `(#7)` and which is not on the default branch
- **WHEN** a rest run reaches issue #7
- **THEN** #7 is not handed out and is recorded as existing work on `idd/4-5-many`

##### Example: a branch that holds the work of several issues

- **GIVEN** the candidates #5 to #11, a local branch `idd/4-5-many`, and a commit `feat: on main (#11)` on the default branch

| commit on `idd/4-5-many` | what it holds back |
| --- | --- |
| `feat: one (#5)` | #5 |
| `feat: two`, with the line `Refs #6` | #6 |
| `feat: three (#7) (#12)` | #7 (and #12) |
| `feat: four (#8, #13)` | #8 (and #13) |
| `mentions #9 only` | nothing |
| `Refs other/repo#10` | nothing |

- **WHEN** `start` and then `next` run
- **THEN** the run order is #9, #10, #11; the line of existing work names #5, #6, #7 and #8 with `idd/4-5-many`; `next` hands out #9; and the reason recorded for each of the four names the branch
