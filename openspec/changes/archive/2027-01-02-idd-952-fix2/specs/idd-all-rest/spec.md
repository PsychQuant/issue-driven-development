## MODIFIED Requirements

### Requirement: A rest run takes one path for all its issues

A rest run SHALL take one of two paths, and this list is closed: `PR`, which is unattended, and `direct-commit`, which is attended (#583). `start` SHALL store the path in the run state, `next` SHALL print it as `path` with every issue, and every issue of the run SHALL take it. A resumed run keeps its path. The path is resolved by the one table of every `/idd-all` run (capability `idd-pr-hitl-modes`), whose default stays `PR`: a rest run is on the direct-commit path only when the user chose it, with `--no-pr`, with `pr_policy: never`, or as the answer to the question of `pr_policy: ask`, and in one case that nobody chose: without `pr_policy`, when GitHub does not show that the user may write (step 8 of that table, #192). A run that has an issue to work on needs an account with write access all the same (requirement "Start prints the list and resumes an unfinished run"), so it is in this case only when the user may write and the permission could not be read. A path that is only what a run was downgraded to starts no rest run. In a Claude Code cloud session rest mode is refused on either path (capability `cloud-session-runtime`).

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
