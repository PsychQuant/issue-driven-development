## MODIFIED Requirements

### Requirement: A rest run takes one path for all its issues

A rest run SHALL take one of two paths, and this list is closed: `PR`, which is unattended, and `direct-commit`, which is attended (#583). `start` SHALL store the path in the run state, `next` SHALL print it as `path` with every issue, and every issue of the run SHALL take it. A resumed run keeps its path. The path is resolved by the one table of every `/idd-all` run (capability `idd-pr-hitl-modes`), whose default stays `PR`: a rest run is on the direct-commit path only when the user chose it, with `--no-pr`, with `pr_policy: never`, or as the answer to the question of `pr_policy: ask`. A path that is only what a run was downgraded to starts no rest run. In a Claude Code cloud session rest mode is refused on either path (capability `cloud-session-runtime`).

On the direct-commit path an issue SHALL run in a directory of its own like any other, on the default branch of that clone; no branch and no pull request is made for it. The questions of its steps are asked as in an attended run that names the issue. When its verify is clean and every guardrail of the direct-commit path holds, the close stage SHALL push its commits to the default branch of `origin`, and `idd-all` closes the issue. The commits of an issue that stops SHALL stay in its directory: no step pushes them, the clean-up of the issue and `record` leave them there, and since the directory of the following issue is a new clone of `origin`, no push of another issue holds them. When `origin` has commits the directory does not, the close stage SHALL stop the issue at verified; it SHALL NOT rebase and SHALL NOT push with force.

Before that push the close stage SHALL check the token of the run again, holding the lock of the run, as before a merge (requirement "A rest run keeps its review flag"), and SHALL hold the lock until `git push` returned: a session that was taken over pushes nothing, and a take-over cannot come between the check and the push. It SHALL also read the Diagnosis again after the local CI gate ran, as before a merge, and push nothing when the premise of the issue no longer holds. The push SHALL name the verified commit and the default branch and take no tag and no submodule with it, whatever the git configuration says.

An issue on this path has no branch that shows how far it came. For an issue in flight, `next` SHALL therefore print two more fields. `ahead` is the number of commits the default branch of its directory has that the default branch of `origin`, as of the last fetch or push there, does not have, and `null` when git cannot count them; `next` fetches nothing for it. `resume` is one of three words, and this list is closed:

- `close-stage`: the result of the close stage there says that a push was made (`status` `pushed`) or started (`push_attempted` true).
- `start`: `ahead` is 0, and neither a run nor a result of the issue is recorded there.
- `phase`: everything else, a count or a file that cannot be read included.

`idd-all` SHALL continue the issue in the same directory and keep its commits (the maintainer's decision of 2026-12-22, #583).

`close-stage.py run` SHALL find a push that this run of an issue of a rest run already made, as it finds a merge: when the result at `--cwd` was written by the same run (its `run_id`) and says `pushed`, it SHALL answer pushed from that result; when it says that a push was started, `run` SHALL fetch the default branch of `origin` and answer pushed when that branch holds the commit, go on as if no push had been started when it does not, and stop and keep the result when that cannot be read. It SHALL push nothing for an answer it finds this way. The result written before the push SHALL hold what the result of a push holds apart from the push itself.

A `git push` that fails does not show that `origin` refused it: the connection can end after `origin` took the commit. The close stage SHALL then fetch the default branch again: when it holds the commit, the push is a push that was made; when it does not, the push was refused (`push_attempted` `refused`) and the issue stops; when that cannot be read, the outcome is open, the result keeps `push_attempted` true, nothing is closed and nothing is pushed again before `origin` was read. The close stage SHALL name the default branch by its full name (`refs/heads/<name>`, `refs/remotes/origin/<name>`), so that a tag called like it is not taken for it, and SHALL tell a history without a common commit (the commit is not there) from an answer git cannot give.

While the outcome of a push of an issue of a rest run is open, `reset` SHALL keep the result and the run of the issue, whatever its options, and `init` SHALL write no run state there and exit with code 3. `idd-all` SHALL run the close stage once more after a minute, and SHALL then stop the issue with the reason it gives and record it. The report SHALL say under that issue that a push was started, that it is not known whether it landed, and how it is settled, and SHALL NOT call its commits unpushed. `close-stage.py run` in that directory settles it later, with the token while the rest run goes on and without one after it ended.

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
| with the token of the run, when the Diagnosis says 5 for the premise once the checks ran | as before; the reason says that the premise may no longer hold |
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
| a push was started, and `origin/main` does not hold the commit | goes on, and pushes it, also when a tag called `main` or `origin/main` is at the commit |
| a push was started, and `origin/main` has no commit in common with it | goes on, and stops because `origin/main` has commits the directory does not |
| a push was started, and `origin` cannot be read | `stopped` with `push_attempted` true, and the result is kept |

- **GIVEN** a rest run on the direct-commit path with #7 in flight, and the result of the row
- **WHEN** `close-stage.py run` runs with the token of the run
- **THEN** it answers as the row says

##### Example: a push that fails is looked up on origin

| `git push` exits with a code other than 0, and `origin/main` | `run` answers | the result and the run of #7 after `reset --finish yes` |
| --- | --- | --- |
| holds the commit | `pushed` | removed |
| does not hold it | `stopped`, `push_attempted` `refused` | removed |
| cannot be read | `stopped`, `push_attempted` true | kept; `init` there exits 3; once `origin` can be read, `run` without a token, after the rest run ended, answers `pushed` |

- **GIVEN** a rest run on the direct-commit path with #7 in flight, a clean verify report and checks that pass
- **WHEN** `close-stage.py run` runs with the token of the run and the push goes as the row says
- **THEN** it answers as the row says, and closes nothing unless it answers `pushed`

##### Example: a resumed run keeps its path

- **GIVEN** an unfinished run on one path
- **WHEN** `start --take-over` runs with the other path
- **THEN** it exits 3, its reason line names both paths, and the run state is unchanged

### Requirement: Report lists what happened and ends the run

`rest-queue.py report --token K` SHALL be given the token of the run (requirement "The commands of one rest run do not overlap"). It SHALL print one report with: the issues recorded as closed; the issues recorded as stopped, each with its reason; the `needs-person` issues, each with the complete text of every open clarity row, one line per row and not shortened; the issues of every other class that was not run; and the stop reason of the run when there is one. It SHALL then delete the run state, and only after its whole output was written and flushed: when the output cannot be written (a closed standard output, a full disk, a reader that went away), `report` SHALL exit with code 3, keep the run state, and say so on standard error when it can. When the open issues cannot be re-read, for whatever reason, it SHALL still print the recorded attempts, say that the list could not be read, and delete the run state.

An issue that this run handed out SHALL appear once: under closed, under stopped or as handed out without a result. The line that heads each of these three parts SHALL say how many issues it holds and name no issue; each issue is named on a line of its own under it, followed by the lines that belong to it. It SHALL NOT appear in the list of issues waiting for a person or in the line of a class that was not run. When such an issue is `needs-person` at the time of the report, the report SHALL print its open questions under the entry of that issue, also when the issue was recorded as closed and reopened since. The report prints no text of an issue of any other class.

For the class `verified` the report SHALL say that such an issue continues when it is named (`/idd-all #N`). When at least one issue was recorded with a reason that begins with `existing work:`, the report SHALL say that such an issue is left for a person and that its reason names the pull request, the branch or the directory to look at. Under the entry of an issue recorded as closed, it SHALL print the reason when the issue was recorded with one.

The report names paths of one closed list, and no other: the directory of an issue; what was at the place of the directory of an issue when `next` found that place taken (requirement "Each issue of a rest run runs in a directory of its own"); and a temporary folder that a `next` made for the clone of an issue and that is still there. When the folder of the directories was moved while the clone of an issue was made (requirement "What a rest run does not guard against"), the reason of that issue SHALL say so and give the name of its temporary folder, which moved with it. Under the entry of every issue, whether it is recorded as closed, as stopped or as in flight, the report SHALL name each such path of that issue, on a line of its own and as it is: neither shortened nor with its white space folded. When it names at least one, it SHALL say once that rest mode removes no directory; that a directory may hold work that exists nowhere else (commits that were not pushed, changes that were not committed, a stash, a tag, records of the plugin); that a person looks at it and deletes it; that a later rest run does not take up an issue whose directory is still there; and that the person can ask for the list of the rest directories to see what each holds before deciding (requirement "The directories of issues can be listed for a person"). The report SHALL NOT name a command for the person to type. Under the entry of an issue that is in flight when `report` runs, the report SHALL name its directory and say that the issue was handed out and has no recorded outcome. When `record` found the working tree at `--cwd` changed while the issue ran, the report SHALL say which of the checked-out commit, the branch, the files and the stash changed, and that rest mode does not write there (requirement "A rest run leaves the working tree it was started in as it was").

In a run on the direct-commit path the report SHALL say, under the entry of every issue whose directory is the clone the run made and holds commits (of a local branch, or checked out on no branch) that no remote-tracking ref there holds, that those commits were not pushed, how many they are, and their abbreviated ids (at most ten, then how many more); commits it cannot count it SHALL say it could not read; for an issue whose push has an open outcome it says that instead (requirement "A rest run takes one path for all its issues"). `start` SHALL say the same of a run that was never ended with its report. They are on the default branch of that directory, where no branch and no pull request shows them.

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
