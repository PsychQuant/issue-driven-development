## MODIFIED Requirements

### Requirement: Each issue is attempted at most once per run

While the open pull requests of the repository were not all looked at, `rest-queue.py next` SHALL hand out the issue of a pull request this run takes over, and no other issue (requirement "Open pull requests are handled before the issues"). After that it SHALL re-read the open issues and hand out the first issue of the run order that this run has not handed out before, recording it in the run state as in flight at that moment. When no such issue exists it SHALL print `done`. While an issue is in flight and has no recorded outcome, `next` SHALL hand out that same issue again with `in_flight` true and SHALL NOT hand out another one. With it, `next` SHALL print the directory of that issue as `dir`, and as `branch` the branch that is checked out in that directory when it is a branch of that issue (`idd/<N>` or `idd/<N>-…`), or `null` otherwise. With every issue it hands out, in flight or not, `next` SHALL print the path of the run as `path`; for an issue in flight on the direct-commit path it SHALL also print `ahead` and `resume` (requirement "A rest run takes one path for all its issues").

An issue opened after the run started SHALL be handed out by a later `next` when it is a candidate.

`next` does not look at what the working tree at `--cwd` holds: the issue runs in a directory of its own (requirement "Each issue of a rest run runs in a directory of its own").

Apart from the issues it hands out for their pull requests, rest mode does not take over work that exists. Before it hands out any other candidate, `next` SHALL ask four things, in this order, and SHALL hand the issue out only when none of them finds work. This list is closed.

1. A local branch of that issue in the repository at `--cwd` (`idd/<N>` or `idd/<N>-…`): the reason is `existing work: local branch <name>`.
2. A commit of that issue on another local branch below `idd/` in that repository, which neither the default branch nor the local branch of that name has: the reason is `existing work: local branch <name> has a commit of it (<abbreviated commit>)` and names the default branch. A commit is the work of issue `N` in these two cases only: its subject ends in `(#N)` (one or more such groups at the end count, each with one number or several), or a line of its message outside a code fence starts with `Refs` and holds `#N` by the rule of `scripts/lib/issuerefs.py`. The default branch is `origin`'s as of the last fetch in that repository, or the local one when there is none; with neither, no commit is compared, and `start` says so. The same two cases on the local default branch count as well, against `origin`'s only (#976; requirement "Commits on the local default branch that were not pushed keep their issues out of the run").
3. A directory at the place of that issue's directory that this run did not record for it: the reason is `existing work: directory <path>`, followed by the statement that rest mode removes no directory and that a person is to look at it and delete it.
4. The existing-work check of the single-issue pipeline (`scripts/check-existing-work.sh`), the only implementation of that question. `next` SHALL hand the issue out only when the verdict is `clear`. For `resume` and `blocked` the reason is `existing work: ` followed by the reason the check gave. For every other answer (the verdict `unknown`, a check that failed, an answer that cannot be read) the reason is `existing work: could not be determined` followed by what the check said: a lookup that was not completed does not show that there is no work.

The check of the fourth question answers for many issues in one call (#954). `next` SHALL ask it about the first candidate that reaches the question by itself, and hand that one out when the verdict is `clear`. Otherwise it SHALL ask about the candidates that were not tried yet, and for which the first three questions find nothing, in one call, with at most 100 issues; for a candidate beyond those 100 it makes the next such call when its turn comes. What that call says SHALL decide in these cases only: the verdict is `resume` or `blocked` and no read of the call failed (`errors` names nothing that `limits` does not); a read failed and the verdict is `blocked` by an open pull request (E1 or E7) or by a merged one (E3) for whose issue the reopenings were read; or the verdict is `unknown` and nothing but limits of the check (`limits`) explains it, which no further read would change. A `resume` SHALL NOT decide when a read of the call failed: the branch may be what a merge left behind, which the check could not tell. Every other candidate SHALL be asked about once more by itself when its turn comes, and that answer decides. After an answer of `clear`, and before it hands the issue out, `next` SHALL ask the first three questions about it once more, with the local branches and commits read again: someone may have committed at `--cwd` while the check ran (#976). So a candidate is handed out only on an answer that was read right before, for it alone, and a read that failed in the call for many is made again for each candidate it left without an answer.

In each of these cases `next` SHALL record the issue as stopped with that reason and go on to the following candidate. It SHALL write each one into the run state before it asks about the following one by itself, so that a `next` that is ended keeps what it had decided. When git cannot be asked, `next` SHALL exit with code 3.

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
| nothing, and the existing-work check cannot read the list of open pull requests | hands out neither #5 nor #9 | begins with `existing work: could not be determined`, for #9 as well |

- **GIVEN** a run whose candidates are #5 and #9, that takes no pull request over, and GitHub and `origin` as the row says
- **WHEN** `next` is called
- **THEN** it does what the row says; when #5 is not handed out, no directory was made for it and the run state holds it as stopped with the reason of the row

#### Scenario: candidates with work before the first free one

- **WHEN** several candidates have existing work and stand before the first one that has none
- **THEN** the number of calls of the existing-work check does not grow with the number of candidates that have work, up to 100 of them

##### Example: the calls of the existing-work check

| the candidates | what the check says | the issues of each call | `next` hands out |
| --- | --- | --- | --- |
| #5 #6 #7 | nothing about any of them | 5 | #5 |
| #5 to #11, and a local branch `idd/7-here` | #5, #6 and #8 are `blocked` | 5; 6 8 9 10 11; 9 | #9 |
| #5 #6 #7 | #5 is `blocked`; #6 is `clear`, and `blocked` when it is asked about again | 5; 6 7; 6; 7 | #7; #6 is recorded with the reason of the last answer |
| #5 to #8 | #5 and #7 are `blocked`; #6 cannot be read twice; #8 cannot be read once | 5; 6 7 8; 6; 8 | #8; #6 is recorded as not determined |
| #5 to #9 | #5 is `blocked`; in the call for many the merged pull requests cannot be read, #6 is `resume`, and #7 and #8 are `blocked` by a merged pull request and by one the issue names; #6 is `clear` when it is asked about again | 5; 6 7 8 9; 6 | #6 |
| #5 to #10 | the same with #6, #7 and #8 `blocked`, and #9 is `resume` both times | 5; 6 7 8 9 10; 9; 10 | #10; #9 is recorded with the reason of the last answer |
| #5 #6 #7 | #5 is `blocked`; #6 is `blocked` by a merged pull request while its reopenings cannot be read, and `clear` when it is asked about again | 5; 6 7; 6 | #6 |
| #5 #6 #7 | #5 is `blocked` and #6 is `resume`, and every read was made | 5; 6 7; 7 | #7 |
| #5 #6 #7 | a list is cut for each of them; #7 cannot be read the first time | 5; 6 7; 7 | none |
| #5 to #154 | all are `blocked` | 1, 100 and 49 issues | none |
| #5 to #8 | #5, #6 and #7 are `blocked`, and `next` is ended while it asks about #8 again | 5; 6 7 8; 8; then, in the following `next`, 8 | none; #5, #6 and #7 are recorded; the following `next` hands out #8 |

- **GIVEN** a run with the candidates of the row, none of them tried yet
- **WHEN** `next` is called
- **THEN** it makes the calls of the row, in that order

### Requirement: Start prints the list and resumes an unfinished run

`rest-queue.py start --path P [--requested-path Q] --review yes|no` SHALL print the number of open issues, the issue numbers of every class, and the run order, before any issue is handed out. It SHALL print issue numbers only, no issue titles. The run order it prints SHALL hold only the candidates that have neither a local branch in the repository at `--cwd` (`idd/<N>` or `idd/<N>-…`), nor a commit on another local `idd/` branch or on the local default branch there (as `next` reads them), nor a directory at the place of their directory. The candidates that have one SHALL be printed on a line of their own, which says that they are recorded as existing work when their turn comes, and names the branch of each one that is there because of a commit. `start` SHALL also say that a candidate with a pull request or a branch on GitHub is recorded as existing work when its turn comes. Every reason and every time it prints from the run state SHALL be on one line, without control characters and no longer than the helper's limit for a reason, whatever the state file holds. A path it prints from the run state is printed as it is, neither shortened nor with its white space folded; a state that holds a path with a character that cannot be printed as it is, is not a state this helper can use.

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

### Requirement: Open pull requests are handled before the issues

A rest run SHALL handle the open pull requests of the repository before it begins an issue that has none (#940). It SHALL NOT have a merge of its own: `next` hands a pull request it may take over out as the one issue that pull request declares, in a directory of its own like every other issue, with `pr` (its number) and `resume_branch` (its branch) beside `next`, also when that issue is in flight. `idd-all` then runs the pipeline of that issue on that branch from the verify step: it brings the branch up to the default branch, verifies, fixes findings on the branch and verifies again within the limits of any run, pushes the branch and refreshes the text of the pull request, and the close stage merges it, with every guardrail it has for any other issue and the ones below, or stops. `idd-all` SHALL NOT diagnose or implement such an issue; before the verify step it SHALL run `rest-queue.py recheck` for it, as before the implementation of any other issue.

Which pull requests a run takes over SHALL be decided by `rest-queue.py`, in ascending order of their numbers. It takes one over only when all of these hold; the list is closed:

1. The run is on the PR path. The branch of the pull request is in this repository, its base is the default branch, and no other open pull request from this repository has that branch as its base.
2. It is not a draft, and the account that runs the session opened it. A pull request of any other account is for a person, also when that account can write: the close stage does not merge it. No account and no team is asked for a review, nobody but this account is assigned, and it has no label, whoever set it.
3. Neither its title nor its text leaves the merge to a person (the next two paragraphs).
4. Its text declares exactly one issue (the declared layer of `scripts/lib/issuerefs.py`), no line of it declares one with a closing keyword, and its branch is that issue's own by the rule the push goes by (`is_own` of `scripts/lib/branchname.py`): `idd/<N>`, or `idd/<N>-` with nothing or with letters, digits, `.`, `_` and `-` after it. `idd/<N>-` alone is the name an earlier version gave to an issue whose title has no English letter or digit (#935).
5. That issue is open and its class is `candidate` or `verified`: an issue with a pull request that was not merged stands at verified for that reason.
6. The checks of the close stage of who touched the pull request, of the authors of the issue, of the confirmed intent and of the premise (`scripts/lib/intent.py`) pass now, in the same functions: no person reviewed the pull request, commented on it or changed it. A review by a bot that asks for changes, and was not dismissed, holds it back too; every other review or comment of a bot does not.
7. Nobody said or changed anything about the issue that the pull request may not know: since the pull request was opened, or since the newest trusted Diagnosis when that is older, no other account but a bot commented on it, edited a comment or the text, or changed its title, its labels or its state; no comment of another account was deleted since then, or since the earliest trusted Diagnosis still on the issue, as in the close stage; and this account posted or edited no comment on it other than those the pipeline posts by itself (a Diagnosis, an Implementation Plan or Implementation Complete, a verify report or the pointer to one, a CI gate record, the dashboard, the follow-up table). A comment of `idd-comment`, and one that opens with a heading that begins with `## Diagnosis`, counts only from the opening of the pull request on. A person may use the same account; a comment of theirs in the form of one of the pipeline's, and their edit of the text of the issue or of the pull request, cannot be told from the skills' own.
8. GitHub says of every commit it would bring in that this account is its author, and its committer or GitHub itself (`web-flow`). A commit GitHub names no account for is another person's.
9. Nothing that can be seen now would stop the close stage later: every commit names the issue or brings nothing of its own, none has a close keyword next to an issue reference, `.github/workflows` and `.github/actions` are not changed, no workflow publishes on a push to the default branch, that branch has no merge queue, and `pr-check` does not ask a person (a CODEOWNERS file, an account mentioned in the title or the text, a close keyword there). The functions are those of `close-stage.py`.
10. GitHub says that it can be merged without a conflict, asked again a few times while GitHub has not worked it out.
11. The existing-work check answers `resume` for the issue and finds no other pull request and no other branch. A pull request that the Current Status of the issue names (E7) is another one, unless the author of the issue cannot write to the repository. The check is asked to read up to 1000 open and up to 1000 merged pull requests; when a list is longer and the rest of it could hold work on the issue, the pull request is left for a person with that reason.
12. Its branch on `origin` is at the commit the list named.
13. In the repository at `--cwd` nothing says that someone works on the issue: no working tree has a branch of the issue checked out; no local branch of the issue, and no commit of it on another local `idd/` branch or on the local default branch (as `next` reads them), holds a commit that the pull request does not have; nothing is at the place of the directory of the issue, or of a clone `idd-implement` made for it in the main working tree; the record of the clones made with `idd-clone.py create --dir` (`idd-clone-places`) names no place for the issue, whether or not the folder is there now, and can be read (the reason names the command that settles it: the cleanup of a clone that is there, the one that forgets the place of a clone that is not); and no record of an `/idd-all` run of the issue is there that is less than 24 hours old and has no result. A run on another machine is not seen; there the merge at the verified commit only, and a push that never overwrites a commit, protect its work.
14. No record says that its head commit failed its CI: such a commit is run again only when a person asks for it (#517), and nobody asked here. The records are: in the state folder of each working tree of the repository at `--cwd`, the failures in the run state of the issue, its result when it names this commit as one that failed (`ci_failed_commit`) or names none and says that a person has to ask (`rerun` is `person`), and what the CI gate stored for this commit; and the newest trusted comment on the issue that opens with `## Local CI:` and names this commit, when it says anything but `pass`. A record that is there and cannot be read holds the pull request back.

The title of a pull request leaves the merge to a person when it holds `WIP`, `DNM`, `do not merge` or `don't merge` as words of their own, or `Draft` or `Hold` as a tag: in brackets, or at the beginning with a colon after it (or alone). Letter case, full-width punctuation and the form of the apostrophe do not count. The list is closed (`scripts/lib/openpr.py`).

The text of a pull request leaves the merge to a person when it holds one of these, without regard to letter case and line breaks: `this run carries --review`, `a Claude Code cloud session: it never merges`, `will not merge this PR`, `a person decides`, `ready to merge`; or a line that begins with `Verify gate` and says neither that `/idd-all` merges the pull request next nor that a later rest run may fix the findings on this branch and merge it. The list is closed (`scripts/lib/openpr.py`). It covers what `idd-all` writes now, what its earlier versions wrote, and what `idd-implement` and `idd-all-chain` write; a text of an earlier version that a run with `--review` could have written is left for a person as well. `idd-all` SHALL write the sentence about a later rest run only when the gate says `not_clean`, the run has no stop mode and no `--review` and is not in a cloud session, and the report has no finding that waits for a decision, no Rejected finding, no serious Follow-up and no process gap. It SHALL write the words about `--review` or the cloud session into every pull request of such a run, whatever the verify gate said. A person who asks for a wait in other words is not understood: a draft, a label or a comment on the pull request holds it back.

Rule 1 as to the branch and the base, rules 2, 3, 7, 8 and 14, rule 6 as to who touched the pull request, and the answer of `pr-check` SHALL hold again when the close stage begins and right before the merge, with the same functions and counted from the same time, which the run state keeps with the issue; a pull request that `pr-check` asked about is not merged. For rule 14 the close stage reads the state folder of its own directory and that of the working tree the run was started in, and the result an earlier close stage of the run left: a failure of this very run counts, and the result keeps naming the commit whatever a later call stops on. The run SHALL go on only with the pull request that was handed out. `close-stage.py push` SHALL push only while that pull request is open, rule 1 as to the branch and the base, rules 2, 3 and 7 and rule 6 as to who touched the pull request hold, and its branch is on `origin` at a commit that is part of what is pushed, and SHALL have git hold the push to that commit (a lease; since the commit is part of what is pushed, nothing is overwritten); `close-stage.py run` SHALL merge only when it is the one open pull request from its branch. Neither SHALL open a pull request for such an issue or make its branch again: the issue stops with the reason.

`next` SHALL write every other open pull request into the run state with the reason a person is needed as soon as it is known, print it on standard error, and go on: it does not stop the run, and its issue is recorded as existing work when its turn comes. A later `next` of the run SHALL NOT judge such a pull request again and SHALL make no read for it, unless the list of the open pull requests says that it has another head commit or was updated since; `start` names it with that reason. A pull request that this run took over is not taken over again. When none is left to take over, this part of the run is over for good: a pull request opened later is not looked at, and the first other issue is handed out in a clone of the default branch as `origin` has it then, with every pull request merged before.

The list of the open pull requests SHALL be read page by page to its end. When it holds 1000 or more, `start` SHALL begin no new run, with code 3 and a reason that says so (#955): the existing-work check reads up to 1000, one it does not read could be for any issue, and every issue would be recorded as tried without being run. A run that began before SHALL be taken over all the same: it can have an issue in flight. When it, or an answer that decides about one of them, cannot be read, `start` SHALL begin no run and `next` SHALL hand out nothing and record nothing but the pull requests it had left for a person before that read, each with code 3: what could not be read is never taken for no pull request, nor for a reason to leave one. A read that failed inside the existing-work check, which is every entry of its `errors` that is not in its `limits`, is such an answer; the limits are not.

`start` SHALL print, before any issue is handed out, how many pull requests are open that this run has not had yet, which of them it takes over unless a check at its turn finds a reason not to, and each other one with its reason.

A run whose state does not say anything about the open pull requests was begun by an earlier version of this helper. It SHALL go on with the issues as it began, and `start` SHALL say so when it resumes it; the version of the state is the same.

In rest mode the text of a pull request that is open already SHALL be kept when `idd-all` refreshes it: only the section `idd-all` writes itself, between the lines `<!-- idd-all:rest-verify -->` and `<!-- /idd-all:rest-verify -->`, is replaced, in its place. When there is no such pair of lines, the whole text SHALL be kept and the section added after it.

#### Scenario: the pull requests come before the issues

- **WHEN** a repository has a pull request the run may take over and an issue without one
- **THEN** the issue of the pull request is handed out first, and the other issue only after it was recorded

##### Example: two pull requests and one issue

- **GIVEN** #5 with the pull request #77 from `idd/5-x`, #7 with the draft #80 from `idd/7-y`, and #9 without a pull request
- **WHEN** `start` and `next` are called, #5 is recorded after its pull request was merged, and `next` is called again
- **THEN** `start` names #77 as one it takes over and #80 as a draft left for a person; the first `next` prints #5 with `pr` 77 and `resume_branch` `idd/5-x`; the second prints #9 without `pr`, in a directory whose default branch holds what #77 changed; and #7 is recorded as existing work

#### Scenario: a pull request a person has to look at

- **WHEN** something of the closed list does not hold for a pull request
- **THEN** it is not taken over, its reason is kept for the report, and the run goes on

##### Example: what holds a pull request back

| The pull request #77 of #5 | `next` | The reason |
| --- | --- | --- |
| nothing against it; or #5 is `verified` | takes it over | |
| its branch is in a fork | goes on with the issues | a fork |
| its base is `idd/3-y`, or #78 has `idd/5-x` as its base | goes on with the issues | stacked |
| a draft; opened by `alice`; by an account GitHub does not name | goes on with the issues | a draft; who opened it |
| a review is asked of `alice` or of a team; `alice` is assigned; it has a label | goes on with the issues | whose review; who is assigned; the label |
| only this account is assigned | takes it over | |
| its text holds the words of a run with `--review`, or of a cloud session | goes on with the issues | a person looks first |
| its text says that a person decides, also over two lines; that it is ready to merge; something new about the verify gate | goes on with the issues | what the text says |
| its text says that `/idd-all` merges it next, or that a later rest run may go on with it | takes it over | |
| its text has `Refs #5, #9`; no `Refs` line; `Closes #5` | goes on with the issues | how many issues it declares; the closing keyword |
| its branch is `batch/x` | goes on with the issues | not a branch of #5 |
| #5 is closed, has an open question, is a meeting, a tracker, or holds a comment by an outsider | goes on with the issues | the class of #5 |
| it conflicts; GitHub does not say whether it does | goes on with the issues | the conflict; that GitHub did not say |
| it has a review or an edit by `alice`; a review by a bot that asks for changes | goes on with the issues | who touched it |
| a bot commented on it, or reviewed it and asks for no changes, or for changes in a review that was dismissed | takes it over | |
| its title says `WIP: …`, `[WIP] …`, `… (wip)`, `Draft: …`, `do not merge`, `Don’t merge: …`, `DNM …`, `hold: …` or `… [hold] …` | goes on with the issues | what the title says |
| its title is `Hold the lock while a draft is swiped` | takes it over | |
| the newest CI record on #5 for its head commit says `fail`, `timeout` or `error` | goes on with the issues | that this commit failed CI before |
| that record says `pass`, also after one that says `fail`; or it is about another commit | takes it over | |
| a run state, a result or a record of the CI gate in a working tree here says that its head commit failed; the record of the gate cannot be read | goes on with the issues | the same; that it cannot be read |
| such a record is about another commit, or the result only says that checks were still running | takes it over | |
| `bob` commented on #5 after the pull request was opened, or between the Diagnosis and that; edited an older comment or the Diagnosis; `alice` edited the text of #5 or set a label | goes on with the issues | who did what |
| `bob` commented on #5 before the Diagnosis; a bot commented | takes it over | |
| this account posted or edited a remark on #5, or a Decision after the pull request was opened | goes on with the issues | that a person may have written it |
| this account posted a verify report, a pointer to one, a plan, an Implementation Complete, a CI record, the dashboard or the follow-up table; or a Decision before the pull request was opened | takes it over | |
| a commit whose author or committer is `alice`, or for which GitHub names no account, or which it does not list | goes on with the issues | the commit and the account |
| a commit made on the web site | takes it over | |
| a commit that does not name #5; one with a close keyword; a changed workflow | goes on with the issues | the commit; the file |
| a merge of the default branch among its commits | takes it over | |
| the default branch has a workflow that publishes on push, a CODEOWNERS file or a merge queue; the text mentions `@alice` or closes #9 | goes on with the issues | each of these |
| its branch got a commit or was deleted after the list was read; it was closed | goes on with the issues | that it moved; that it is not open |
| 150 merged pull requests newer than #5 | takes it over | |
| 1000 merged pull requests newer than #5 | goes on with the issues | the limit |
| #5 has no Diagnosis, one without a premise, or one whose premise is gone | goes on with the issues | the intent; the premise |
| #78 declares #5 too, or `idd/5-second` is on `origin` | goes on with the issues | the other work |
| the Current Status of #5 names #78, which is from `idd/5-z` of a fork, and the author of #5 can write to the repository | goes on with the issues | the other work |
| the same, and the author of #5 cannot write; or the Current Status of #5 names #77 itself | takes it over | |
| its branch is `idd/5-` | takes it over | |
| a working tree has `idd/5-x` checked out; a local branch, the default branch before its push among them, has a commit of #5 it does not have; a directory, a clone or a recent record of #5 is there | goes on with the issues | the sign |
| `idd-clone.py create 5 --dir` put a clone of #5 at another place, also when this run was started in a linked working tree | goes on with the issues | the place, and `idd-clone.py cleanup 5` as what removes it |
| the same, and nothing is at that place now | goes on with the issues | that it may hold commits that are nowhere else, and the command that forgets the place, as `idd-clone.py` prints it |
| the record of those places cannot be read | goes on with the issues | that it cannot be read |
| such a clone of #6, or one of #5 that `idd-clone.py cleanup` removed | takes it over | |
| a local `idd/5-x` at the same commit; a commit of #8 on the local default branch that was not pushed; a record of a run that has a result | takes it over | |

- **GIVEN** a run on the PR path with #5, #9 and the pull request #77 from `idd/5-x` for #5, as the row says
- **WHEN** `next` is called
- **THEN** it does what the row says, and when it goes on, no directory was made for #5

#### Scenario: a pull request that was left is not judged again

- **WHEN** `next` left a pull request for a person and is called again
- **THEN** it reads nothing about that pull request, unless the list says that it changed

##### Example: three calls of next

- **GIVEN** #71 for #7 with a label, and #77 for #5
- **WHEN** `next` is called while the people of #77 cannot be read; the label is taken away, which the list does not show here; and `next` is called again
- **THEN** the first call exits with code 3 and the state holds #71 with its reason; the second takes #77 over and makes no read for #71; `start --take-over` and `report` name #71 as left for a person; and after #5 was recorded, `next` goes on with #9, or takes #71 over when the list says that it was updated or has another head commit

#### Scenario: more open pull requests than the existing-work check reads

- **WHEN** the repository has as many open pull requests as the existing-work check reads at most
- **THEN** `start` begins no new run and says why

##### Example: the limit and one below it

- **GIVEN** 1000 open pull requests; then 999; then 1000 again, with the run that `start` began in between
- **WHEN** `start` is called; and the third time with `--take-over`
- **THEN** the first call exits 3, names the number of open pull requests, and leaves no run state; the second and the third exit 0

#### Scenario: a list that cannot be read is not an empty one

- **WHEN** the open pull requests, or an answer about one of them, cannot be read
- **THEN** no issue is handed out

##### Example: the read that fails

- **GIVEN** a pull request the run would take over
- **WHEN** the list fails at `start`; or, at `next`, the list fails, its third page fails, it lacks a field or announces a page without a cursor, or the people of the pull request, the pull request itself, its commits, its issue or the events of that cannot be read, or the existing-work check cannot read the open or the merged pull requests, the branches of `origin`, or the author of the issue whose Current Status names another open pull request
- **THEN** `start` begins no run, and `next` exits with code 3, prints no issue and records none; once everything can be read, the same `next` takes the pull request over

#### Scenario: a run that began before is finished as it began

- **WHEN** a run state written by the version before this requirement is there
- **THEN** its run goes on with the issues

##### Example: a state without the pull requests

- **GIVEN** such a state, #5 with a pull request the run could take over, and #9
- **WHEN** `next`, `start --take-over` and `report` are called
- **THEN** `next` hands out #9 and records #5 as existing work, `start` says that the run goes on with the issues, and the report has no part about pull requests

#### Scenario: the report names pull requests and issues apart

- **WHEN** a run that took a pull request over ends
- **THEN** its report has the pull requests in a part of their own

##### Example: a merged pull request, one left and one issue

- **GIVEN** the run of the example "two pull requests and one issue", with #9 stopped
- **WHEN** `report` is called
- **THEN** it says that one open pull request was taken over and two issues were attempted, names #77 with its issue, closed, and its directory, names #80 with its reason, and lists #7 and #9 as stopped and no issue as closed

#### Scenario: the text of a pull request says when it waits for a person

- **WHEN** a run with `--review`, or in a cloud session, opens or refreshes a pull request
- **THEN** a later rest run leaves it for a person

##### Example: every text Phase 5 can write

- **GIVEN** the step of Phase 5 that writes the line about the verify gate, and the lines of its earlier versions, of `idd-implement` and of `idd-all-chain`
- **WHEN** the step runs for each state of the gate, the stop mode, the review flag and the cloud session, and the rule reads each line in a pull request
- **THEN** only the lines that say the pull request is merged next, and the one for findings that are left to fix, are read as not waiting; every line of a run with `--review`, with a review flag that cannot be read or in a cloud session, and every line that says a person decides or that it is ready to merge, is read as waiting

#### Scenario: a pull request is never made again

- **WHEN** a person closed the pull request, deleted its branch, or did something else that rule 2, 3, 6, 7 or 8 names, after the issue was handed out
- **THEN** nothing is pushed or merged, no pull request is opened and no branch is made, and the issue stops with the reason

##### Example: what a person did before the push

- **GIVEN** #5 handed out for #77 from `idd/5-x`, with a fix in its directory
- **WHEN** #77 is closed, another one from its branch has another number, its branch is deleted before or during the push or got a commit, it got a label, became a draft, changed its base or got a title with `[WIP]`, `alice` or a bot asked for changes, somebody commented on it or on #5, this account wrote a remark on #5, it or the people who touched it cannot be read, or another branch of #5 is given; and `close-stage.py push` runs
- **THEN** it exits with 3 and the reason, `origin` has no new or changed branch, and no pull request is opened or edited; with none of these, or with another review by a bot or a verify report, the fix is pushed to `idd/5-x` and #77 gets the new text

##### Example: what a person did before the merge

- **GIVEN** #7 handed out for the pull request #9 that was opened two days ago, with a clean verify report
- **WHEN** a teammate commented an hour before the run began, this account wrote a remark, #9 was closed or replaced, has a label (set before the stage, or during the CI wait), a requested review, a review by a bot that asks for changes, a title or a text that leaves it to a person or a commit by `alice` or by nobody GitHub knows, the default branch has a CODEOWNERS file, `pr-check` asked a person, or a record says that its head commit failed CI (on the issue, also during the CI wait; in the working tree of the run; by an earlier close stage of this run, also when a call in between stopped on something else); and `close-stage.py run` runs
- **THEN** it stops with that reason, merges nothing and does not run a failed check again; with none of these, with any other review by a bot, or with a comment from before the Diagnosis, it merges #9; and an issue the run did itself is merged although a teammate commented on it before the run

#### Scenario: the text of an open pull request is kept

- **WHEN** a rest run refreshes a pull request that is open already
- **THEN** only the section it writes itself changes, and what a person wrote before or after it stays

##### Example: a second round over the same text

- **GIVEN** a pull request with a text of its own, with shell characters and carriage returns
- **WHEN** the step that writes the text runs twice with two results
- **THEN** the text is followed by one section with the second result; a note a person added below it stays below it; and when the end line of the section is gone, everything stays and the new section comes after it

#### Scenario: the skill goes on at the verify step

- **WHEN** `next` prints `pr` and `resume_branch`
- **THEN** `idd-all` goes on on that branch from the verify step

##### Example: the text of the skill

- **WHEN** the rest section of the skill is read
- **THEN** it sets `RESUME_BRANCH` from `resume_branch`, runs `recheck`, leaves out the diagnosis and the implementation, fixes findings on that branch, and names the close stage as the one that merges

## ADDED Requirements

### Requirement: Commits on the local default branch that were not pushed keep their issues out of the run

A rest run SHALL NOT start over an issue whose commits are on the local default branch of the repository at `--cwd` and not on `origin`'s: work that is committed on the default branch stays there until it is pushed, and the directory of an issue is made from `origin`. Which commit is the work of issue `N` is decided by the same rule and the same function as for a local `idd/` branch (requirement "Each issue is attempted at most once per run", question 2).

The default branch is the one the run stored when it began, as GitHub names it, whatever is checked out at `--cwd`, in a linked worktree too. Its commits SHALL be those that `refs/remotes/origin/<default>` of that repository does not reach, so two branches that have grown apart are compared as well. No upstream needs to be configured. `next` SHALL record the issue as existing work with the reason `existing work: local branch <default> has a commit of it (<abbreviated commit>) that origin/<default> does not have`, followed by what a person can do: push it, or, when `origin` has it by now, fetch `origin/<default>` there and rebase. `start` SHALL list the issue apart from the run order. A commit that a local `idd/` branch shares with the local default branch, because the branch was cut from it, is one of the default branch, and the reason names that one. When a local `idd/` branch holds a commit of the issue that the local default branch does not have, or is a branch of the issue itself, the reason names the `idd/` branch.

A commit that `origin/<default>` has holds nothing back, nor does one whose change `origin/<default>` has by another commit, after a cherry-pick or a rebase merge: git compares the two patches (`git log --cherry-mark`). Two commits that change nothing are the same patch for git; a commit that changes nothing SHALL hold its issue back unless `origin/<default>` has that very commit. One case remains: several commits that were squashed into one on `origin` are not recognised there, and their issues are held back until the local branch no longer has them; the reason says how to go on.

`refs/remotes/origin/<default>` is as of the last fetch or push in that repository: a rest run does not fetch there. When it is out of date, or when the history of a shallow clone is cut, an issue whose commit `origin` has can be held back, and a person looks at it; a commit that was not pushed is never taken for one that was.

When the repository has no `refs/remotes/origin/<default>`, whether a commit was pushed cannot be told. Every issue that a commit of the local default branch names SHALL then be recorded with a reason that begins with `existing work: could not be determined` and names the branch and the commit; the other issues are handed out as usual, and `start` SHALL say what could not be compared. That reason and what `start` says SHALL name the command that gets the ref, `git fetch origin +refs/heads/<default>:refs/remotes/origin/<default>`, quoted for a shell: in a clone of another single branch `git fetch origin` would not get it. The reason in the paragraph above names the same command.

When git cannot read the local default branch, a local `idd/` branch or their commits, `start` and `next` SHALL exit with code 3, and `next` hands out nothing. That includes a branch git only warns about and leaves out of its list as broken: the work on it would not be seen.

That such a commit is there says that someone worked on the issue, and nothing else. A rest run SHALL NOT push it, take it for verified work or close the issue because of it. Commits that a run on the direct-commit path makes are in the directory of their issue, a repository of its own, and are not looked at by this requirement.

#### Scenario: work that was committed on the default branch and not pushed

- **GIVEN** a local default branch with a commit whose subject ends in `(#5)`, while `origin`'s default branch has another commit that the local one does not have
- **WHEN** a rest run reaches issue #5
- **THEN** #5 is not handed out, no directory is made for it, and it is recorded as existing work that names the local default branch and the commit; no ref and no file at `--cwd` is changed

##### Example: what a commit on the local default branch holds back

- **GIVEN** the candidates #5 to #9 and #11, the branch `wip` checked out with a commit `on wip (#9)`, a commit `feat: there (#11)` that only `origin`'s default branch has, and a local default branch with these commits, none of them on `origin`

| commit on the local default branch | what it holds back |
| --- | --- |
| `feat: one (#5)` | #5 |
| `feat: two`, with the line `Refs #6` | #6 |
| `feat: three (#8, #13)` | #8 (and #13) |
| `feat: another (#70)` | nothing of #7 |
| `mentions #7 only`, with the line `Closes #7` | nothing |
| `Refs other/repo#7` | nothing |

- **WHEN** `start` runs, and then `next` until nothing is left
- **THEN** the run order is #7, #9, #11; the line of existing work names #5, #6 and #8 with the default branch; and the reason recorded for each of the three names the branch and the commit

#### Scenario: the commit has reached the default branch of origin

- **WHEN** the commit of #5 is on `origin/<default>` as well, or the local default branch is only behind it
- **THEN** it is no reason to hold #5 back, and #5 is handed out when nothing else is found

##### Example: a change that origin has by another commit

- **GIVEN** candidates #5, #6, #8 and #9; a local `main` with `feat: five (#5)`, `feat: six (#6)`, which changes nothing, and two commits for #8; and an `origin/main` with the change of the first under another message, one commit with the changes of the last two, and a commit that changes nothing
- **WHEN** `next` runs, #5 is recorded, and `next` runs again
- **THEN** the first hands out #5 and the second #9; #6 and #8 are recorded as existing work that names `main`, and the reason names the command that fetches `origin/main` there

#### Scenario: a commit of the issue is on the local default branch and on an idd/ branch

- **WHEN** a local `idd/` branch holds commits that are on the local default branch too
- **THEN** the reason names the default branch for a commit the two share, and never says that the default branch lacks a commit it has

##### Example: which branch the reason names

- **GIVEN** a local `main` with commits for #5, #6 and #7 that `origin/main` does not have, `idd/10-z` cut from that `main`, and `idd/8-x` and `idd/7-y`, cut from `origin/main`, with a commit for #6 and one for #7
- **WHEN** `next` runs
- **THEN** the reason of #5 names `main`, that of #6 names `idd/8-x` and its commit, and that of #7 is `existing work: local branch idd/7-y`

#### Scenario: nothing to compare the local default branch with

- **WHEN** the repository at `--cwd` has no `refs/remotes/origin/<default>`
- **THEN** no issue that a commit of the local default branch names is handed out, and the reason does not say that the commit was not pushed

##### Example: a repository without origin's default branch

- **GIVEN** candidates #5 and #9, a commit `feat: one (#5)` on the local `main`, and no `refs/remotes/origin/main`
- **WHEN** `start` and then `next` run
- **THEN** `start` says that this repository has no `origin/main`; `next` hands out #9; and the reason of #5 begins with `existing work: could not be determined (local branch main has a commit of it (` and names `git fetch origin +refs/heads/main:refs/remotes/origin/main`

#### Scenario: a local branch that git ignores as broken

- **WHEN** the ref of the local default branch or of a local `idd/` branch is there and git warns that it ignores it as broken
- **THEN** `next` exits with code 3, says which ref it is and hands out nothing

##### Example: an empty file in place of a branch

- **GIVEN** candidates #5 and #9, and an empty file as the ref in the first column

| ref | what `next` does |
| --- | --- |
| `refs/heads/main` | exits with code 3 and names the ref |
| `refs/heads/idd/5-x` | exits with code 3 and names the ref |
| `refs/heads/main2` | hands out #5: it is neither the default branch nor below `idd/` |

- **WHEN** `next` runs
- **THEN** it does what the table says

#### Scenario: a commit that is made while next runs

- **WHEN** a commit of the issue is made on the local default branch after `next` read the local commits and before it hands the issue out
- **THEN** the issue is recorded as existing work and not handed out

##### Example: the last look before the hand-out

- **GIVEN** candidates #5 and #9, and a commit `feat: one (#5)` that is made on the local `main` while the existing-work check answers `clear` for #5
- **WHEN** `next` runs
- **THEN** it hands out #9, #5 is recorded with the branch `main` and the commit, and no directory was made for #5; with a branch `idd/5-x` that is made in that moment and has no commit of its own, in place of the commit, #5 is recorded with that branch

#### Scenario: the commits a direct-commit run makes itself

- **WHEN** an issue of a run on the direct-commit path was committed in its directory and not pushed
- **THEN** `next` hands that issue out again while it is in flight, and its commits hold no other issue of the run back

##### Example: an issue that stopped before its push

- **GIVEN** a run on the direct-commit path with the candidates #5 and #9, and a commit in the directory of #5 with the subject `work (#5)` and the line `Refs #9`
- **WHEN** `next` runs, #5 is recorded as stopped, and `next` runs again
- **THEN** the first prints #5 with `in_flight` true and `ahead` 1, and the second hands out #9
