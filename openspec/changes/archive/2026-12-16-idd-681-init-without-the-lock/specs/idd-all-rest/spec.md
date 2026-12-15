## MODIFIED Requirements

### Requirement: idd-all runs rest mode as a loop over the single-issue pipeline

In rest mode `idd-all` SHALL first run, once, the steps of the single-issue pipeline that check the repository, the flags and the dependencies, and SHALL resolve the path and the interaction mode, including the step that can downgrade the path. In doing so it SHALL NOT write the unattended marker and SHALL NOT create a branch. When the configuration asks for a question about the path (`pr_policy: ask`), rest mode SHALL ask whether to start the run on the PR path and SHALL offer no other path.

It SHALL then call `rest-queue.py start` with the path it resolved and the review flag of the invocation, and with the top of the repository that holds the directory it resolved as `--cwd` (the directory the run is started in). It SHALL keep the token that `start` printed where it survives a context compaction (the task list of the run). When `start` exits with code 3, `idd-all` SHALL relay the reason line and end. When `start` exits with code 4, an unfinished run is in the working tree and a session may be running it: `idd-all` SHALL tell the user what `start` printed and end. It SHALL call `start --take-over` only when the user asks, in this conversation, for that run to be taken over: the helper cannot tell whether another session still runs it, and neither can the model. A token that is lost (not in the task list and not remembered) is told to the user, and the invocation ends.

It SHALL then repeat: `next`; change the shell's directory, in a command of its own, to the directory that `rest-queue.py where` prints, taking it from the output of `where` and not writing the path into the command, and use that directory as the working directory of the issue; `here` for that directory, that issue and the token of the run, in a separate command;  run the single-issue pipeline for the issue, with the path and the interaction mode resolved before `start`, which are neither resolved nor downgraded again for a later issue, and with the review flag that `next` printed, which decides both what is recorded for the close stage and whether the issue fixes in-scope findings and enters the close stage at all; change the shell's directory back to the directory the run was started in; `record` with the stop reason the single-issue report printed, if any. It SHALL leave the loop when `next` prints `done` or a stop reason, and SHALL then call `rest-queue.py report` and relay its output. Every `rest-queue.py` command other than `here` is given the directory the run was started in as `--cwd`; `here` and the single-issue pipeline are given the directory of the issue. Every command of the run other than `start` is given the token of the run, and so are `close-stage.py init` and `close-stage.py run` for an issue of the run (requirement "A rest run keeps its review flag"). When the skill has the model write a path into a command (the directory the run was started in, after the shell lost it), it SHALL put the path in single quotes and write a single quote in it as `'\''`.

The shell is in the directory of the issue while its pipeline runs, so that every step that goes by the shell's directory (the attachments an issue's diagnosis downloads, the routing log, the Spectra CLI, the check whether a run is unattended) works in that directory. The skill SHALL say that the sub-skills are still given `--cwd`: the reviewers of the verify step do not share the shell. When `here` exits with code 1, `idd-all` SHALL NOT run the pipeline of that issue in that directory, and SHALL NOT write or clear anything in it, the unattended marker included: a directory that `here` does not accept may be another session's. When the reason of that code 1 is the current directory, `idd-all` SHALL stop the whole run (requirement "Each issue of a rest run runs in a directory of its own"): the skill's table of the ways a whole run stops SHALL hold a row for it, which says to call `stop` with that reason and to end the run. Every outcome of `here` the skill names leads to one action, and this list is closed: 0 goes on; 1 because of the current directory stops the whole run; 1 for any other reason records the issue as stopped with the reason `here` printed; 4 ends the invocation. When a command of `rest-queue.py`, `close-stage.py init` or `close-stage.py reset` exits with code 4 (the token is not the one of the run: another session has taken the run over; the lock of the run is held; or `start` found an unfinished run), or `close-stage.py run` stops because its token is not the run's or it was given none, `idd-all` SHALL end the invocation (requirement "The commands of one rest run do not overlap"): it SHALL NOT call `record`, `stop`, `report` or `next` again, SHALL NOT do the clean-up of the issue (its run state, its result, its unattended marker), and SHALL NOT call `start --take-over`. Every `close-stage.py reset` of an issue of the run SHALL be given the token of the run. A run hands out one issue at a time, so a `next` of the session that was displaced would print the same issue again. The skill SHALL say that a token a command refused is not a lost token. `idd-all` SHALL run `here` the same way before the step that pushes the branch and opens the pull request and before the step that reports and cleans up, as before the steps that diagnose, implement and verify the issue, and once more in the directory of the issue at the start of the step that records it; that step SHALL clear the unattended marker of the directory only when this `here` exited 0.

A take-over that comes after the merge call of the close stage returned does not undo the merge, and does not stop the session that made it from closing the issue: `idd-all` SHALL NOT run `here` between the close stage and `/idd-close`. The merge was made with the token of the run while the close stage held its lock; closing records what the merge did, and an issue whose change is merged is not left open because the run changed hands. When that session stopped before it closed the issue, the session that took the run over closes it (#668): when `run` answers it merged with `claim` `other`, `idd-all` SHALL run `close-stage.py settle-merge` with the token of the run once, and closes the issue when that answers `closes` true. That session ends its invocation at its next command of the run (the `here` before Phase 6). The session that took the run over finds the issue in flight, and `record` reads from GitHub whether it is closed.

The two steps of the single-issue pipeline that resolve the path and that can downgrade it SHALL each say, where they stand in the skill, that a rest run does not run them again for an issue and which values it uses instead. Wherever the skill says that a later `/idd-all` resumes an unfinished run, it SHALL say that the command is to carry the same flags. The text of the pull request an issue of a rest run opens SHALL follow the review flag `next` printed for that issue, not a value recorded earlier.

In rest mode, a `close-stage.py init` that exits with a code other than 0 SHALL NOT let the issue go on: on 4 `idd-all` ends the invocation; on any other code it records the issue as stopped with the reason `init` printed (a single-issue run goes on and its close stage stays at verified, except after code 3, see the next paragraph; a rest run does not, because the reason may be that the run is no longer this session's). An `init` or a `reset` that exits with code 4 SHALL end the invocation in a run that names the issue too: there it means that a rest run that has not ended made this directory for the issue, and the issue is that run's (requirement "A rest run keeps its review flag"). `idd-all` SHALL decide this by the exit code, and not by the shell variables of rest mode: a shell that lost its variables loses them together, and in the directory that a rest run that has not ended made for the issue, `init` looks at the place and the token before its other options and gives code 4 when it is not given the token of that run, whatever its other options are (when the lock file of that run cannot be opened, whose the run is cannot be checked: code 4 without a token, so that the invocation ends as it does when the lock is held, and code 3 with one, so that the rest run records the issue as stopped; it writes nothing then either). The block of Step 0.7 SHALL stop with an error when `CWD` is empty, as it does when the issue number is. A lost `REST_ROOT` is not taken back from the path of `CWD` (#670): Step 0.7 then runs `init` without a rest root and without a token, and the exit code says whether the directory is held. While the rest run that made the directory has not ended, that `init` exits 4 and the invocation ends (a run that has written nothing for 24 hours or more and was neither reported nor replaced has not ended here); once that run has ended (with its report, or because a new `start` replaced it), that `init` goes on, as it does for a run that names the issue in a directory a run left (see the last paragraph of this requirement), except while a command of the new run holds its lock beyond the wait: that `init` then exits 4 and writes nothing. Before it writes or clears the unattended marker (Step 0.5) or fetches anything at `CWD`, `idd-all` SHALL run `close-stage.py place --cwd CWD --issue N` (with `--rest-token` in rest mode) for an issue it already knows, and SHALL end the invocation when it exits 4: nothing of a run that names an issue is written in the directory that a rest run that has not ended made for that issue, the marker included.

In a run that names the issue, an `init` that exits with code 3 can have kept the run and the result of an earlier call, and the close stage would then merge and clean up by the flags of that call (#668). Step 0.7 SHALL then run `close-stage.py settle-merge` (with `--merged-branch` and the value of this call) and go by its answer: `none` or `not-merged`, it runs `init` again with the arguments of this call; `merged`, no phase of this run goes on and it continues where the close stage answers merged; code 4, the invocation ends; anything else, it stops, runs nothing more and keeps everything. When `init` fails again, or with another code, and the record of an earlier run is still there after the `reset` that follows, the run SHALL stop: it does not go on with a record its own `init` did not write.

In rest mode the clean-up of an issue is one command: `close-stage.py reset --rest-token K --finish yes`, which removes the run of the issue, its result, the gate's answer file (#603) and the unattended marker, all while it holds the lock of the run after it checked the token under it (requirement "A rest run keeps its review flag"). `idd-all` SHALL use it, and nothing else, for the clean-up of Phase 6, for the clean-up of an abort and in the step that records the issue; it SHALL NOT clear the marker or remove the gate's answer file of an issue of a rest run in any other way. A `reset` that exits with code 4 ends the invocation, and then nothing of the issue is removed. A `reset` of the step that records the issue that exits with code 3 (the lock file cannot be opened, the marker cannot be cleared) SHALL NOT end the invocation: `idd-all` records the issue, gives the line `reset` printed as its reason, and the marker may be left in the directory, which rest does not remove anyway. The issue that Phase 2 finds to be a meeting is cleaned up the same way: the report of a meeting does not clear the marker of an issue of a rest run. A single-issue run cleans up as before.

`rest-queue.py where` exits with code 1 when the directory of the issue in flight is not there or not bound to the issue (requirement "Each issue of a rest run runs in a directory of its own"): `idd-all` SHALL then run no step of the pipeline of the issue, remove nothing, and record the issue as stopped with the reason `where` printed.

The step of the single-issue pipeline that creates the issue's branch SHALL check out in the way that does not overwrite a file git ignores (`git checkout --no-overwrite-ignore`), whether it creates the branch from `origin/<default>` or takes up a branch on the remote: `origin` can track a path that git ignores in this working tree, and a plain checkout writes over that file without a word. When a file is in the way, that step stops the issue and says so. This holds for every `/idd-all` run on the PR path, not only for rest mode.

The skill SHALL say that a rest run does not work in the working tree it was started in, and that a person or another session may go on working there while the run goes. No text of the plugin SHALL describe a step between two issues in the working tree a run was started in: no commit, stash, exclude line, checkout or branch deletion there.

A reason that `idd-all` passes to `record` or to `stop` is text from outside (a line of a report, a line this helper printed, with file names and git's words in it). `idd-all` SHALL pass it on standard input, not as a shell argument. The commands in the skill that do so SHALL work when they are run exactly as they are written there, indentation included.

In rest mode `idd-all` SHALL NOT take over work that already exists. `next` asks the existing-work check before it hands an issue out (requirement "Each issue is attempted at most once per run"). The check of the single-issue pipeline runs once more in the directory of the issue; when it returns anything but `clear` there, `idd-all` SHALL create no branch, leave the pull request untouched, ask no question, and record the issue with a reason that begins with `existing work: ` and holds the outcome the check printed and the next step for a person.

When `next` prints `in_flight` true, `idd-all` SHALL continue that issue in the `dir` it printed. When the issue already has its Phase 6 result, it goes straight to `record`. When `next` prints `branch` as `null`, the issue had not reached its own branch: `idd-all` SHALL start it again from the step that resolves the issue, the existing-work check included. Otherwise it SHALL continue the interrupted phase and SHALL NOT run the existing-work check of that issue again: the branch and the pull request the check would find are this run's own. When the interrupted phase is the close stage, `idd-all` SHALL run `close-stage.py run` again, which finds a merge of this run that already happened (requirement "A rest run keeps its review flag"), and then close the issue as after a merge.

A run that was interrupted is resumed by taking it over: `start --take-over` with the flags of the run. Where the skill tells a person how a run is resumed, it SHALL say that the flags are to be the same and that a `start` without `--take-over` refuses while the run is unfinished.

The unattended marker of an issue is in the directory of that issue. Before `idd-all` leaves that directory to record the issue, it SHALL clean the issue up there with the `reset --finish yes` above, whether or not the pipeline of the issue reached its own clean-up, when the `here` of that step exited 0. It SHALL NOT clear a marker in the directory the run was started in: another session may work there.

`idd-all` SHALL run `close-stage.py place` before the unattended marker in every run, without `--issue` when the issue is not known yet (a run from scratch). When `close-stage.py run` answers merged with `closes` false, `idd-all` SHALL NOT run `/idd-close` or delete the branch. When it stops with the status `merge-unconfirmed`, `idd-all` SHALL run it once more after a minute, and then report the reason; the clean-up keeps the result.

In rest mode, `idd-all` SHALL push the branch of an issue (Phase 5) with `close-stage.py push --cwd D --repo O/R --issue N --branch B --rest-token K`, which holds the lock of the run, decides by the one decision (the token, the hand-out and its binding), checks every fetch and push URL of origin against the repository, and only then runs `git push`, all in one command: a change made to the clone after an earlier `here` is caught there, before the push. It exits 0 when it pushed, 4 when the decision refuses (the invocation ends) and 3 when a check or the push fails (the issue does not go on).

`close-stage.py push` SHALL push only the branch of the issue: `--branch` is `idd/N` or `idd/N-<words>` for the issue `N` given, or it exits 64; it pushes `refs/heads/B:refs/heads/B` with `--no-follow-tags`, and no other ref. Given `--base`, `--pr-title-file` and `--pr-body-file` (all three, or it exits 64), it also writes the pull request of the branch in the same command, holding the same lock: the open pull request of this account from the branch is given the body, or one is opened with the title and the body on the base; it prints the URL on a line `pr: <url>`. In rest mode `idd-all` SHALL write the pull request of an issue this way. A run that has no token of a rest run (one that names the issue) SHALL push with `git push` as in any other folder; in a folder a rest run made it first runs `close-stage.py place` without a token, and ends the invocation when that exits 4. When the close stage answers merged with `closes` false, rest mode SHALL pass to `record` the reason that the session it was answered to closes the issue, and that a person runs `/idd-close` when that session has ended and the issue is still open.

`close-stage.py push` SHALL take the token of a rest run: without one (`none`, or the option left out) it exits 4 and pushes nothing. The token says whose directory it is; a write to the remote also needs the work to be going on (#669). Under the lock of the run, before it pushes, `push` SHALL require that the run has the issue in flight in this directory and was not stopped with `stop`; otherwise it SHALL exit with code 3, push nothing, and open or change no pull request: an issue the run recorded is finished for that run, whatever token is given. It SHALL push no submodule (`--recurse-submodules=no`), whatever the git configuration says. In a run that names the issue, Step 0.7 SHALL tell rest mode from the token and the rest root it was given, not from the path of the folder: an `init` that exits with a code other than 0 and 4 there lets the run go on to a close stage that stops at verified.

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
- **THEN** the numbered step before the `start` invocation names Step 0.2, Step 0.3, Step 0.35, Step 0.5 and Step 0.6 and says they run once; and the line of the `start` invocation holds `--path "$PATH_AXIS"` and `--review "$REVIEW_YN"`

##### Example: the skill continues an issue in flight

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the row of the rest section for `in_flight` true is read
- **THEN** it says to continue in the `dir` that was printed, to go to `record` when the issue has its Phase 6 result, to start again from Step 0.4 when `branch` is `null`, and otherwise to continue the interrupted phase without running Step 0.5.1 again

##### Example: the skill ends a refused run

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the row of the stop table for a `start` that exits with code 3 is read
- **THEN** it names a path that is not `PR` among the causes, and does not name a working tree that is not clean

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
| 3, and 3 again | `none` | `reset` runs; the record of the earlier run is still there: the block exits 3 |
| 3, in rest mode | (not run) | the block exits 3 |

- **GIVEN** the block of Step 0.7 of the skill, and for the last row a rest root and a token
- **WHEN** it runs
- **THEN** it does what the row says


---
### Requirement: The commands of one rest run do not overlap

`rest-queue.py` `start`, `next`, `record`, `stop` and `report` SHALL each hold an exclusive lock on the file `idd-all-rest.lock` in the state folder of the run, from before they read the run state until after their last write. Without it, two sessions that call the helper for the same run at the same time each act on a state the other is about to replace: a `next` can hand out an issue whose directory the other `next` is making, and a `record` that read the state before a `start --review yes` can write review off again. The lock file SHALL be opened without following a symbolic link. A command that finds the lock held SHALL wait for it, at most 30 seconds, and SHALL then exit with code 4 and a reason line that says another rest command for this run is going on and that two sessions are not to run the same rest run. Code 4 means that another session has this run, or may have it: the lock is held, a token is not the run's, or `start` without `--take-over` found an unfinished run. It is not a failure of the run: `idd-all` SHALL end the invocation and SHALL NOT call `stop` or `report`, which would end the run of the other session, and SHALL NOT call `next` again. `here`, `where`, `list` and `close-stage.py rest-review` read and do not take the lock; the close stage takes it for each write it makes for an issue of a rest run and right before the merge (requirement "A rest run keeps its review flag"). Both helpers take the lock through one function.

A run is run by one session: the one that holds its token (requirement "Start prints the list and resumes an unfinished run"). Every command of `rest-queue.py` other than `args`, `list` and `start` — `next`, `where`, `here`, `recheck`, `record`, `stop` and `report` — SHALL be given the token as `--token`, and SHALL exit with code 4 and change nothing when it is not the token of the run. So SHALL `close-stage.py init` with a rest root, and `close-stage.py reset` in the directory of an issue that a rest run made; `close-stage.py run` for such an issue, or for an issue whose record names a rest root, SHALL stop without merging and write nothing; and `close-stage.py gate` and `close-stage.py next` SHALL write nothing into the run of such an issue, and `close-stage.py settle-merge` SHALL settle nothing there and exit with code 4 (requirement "A rest run keeps its review flag"). These are the commands that change a rest run or what the close stage holds or does for an issue of one. `close-stage.py rest-review` only reads the state of a rest run and prints a word, and `init` and `run` read it to refuse: they take no token for that. `close-stage.py place --cwd C [--issue N] [--rest-token K]` only checks: it SHALL exit 4, and say why, where `init`, `reset`, `gate` and `run` would refuse at `C` (requirement "One decision says who may write in the directory of an issue"; without `--issue` the issue is not known), and 0 otherwise; it writes nothing. `close-stage.py confirm-close` and `close-stage.py delete-branch` (#644) act on a merge that `run` made with the token of the run, holding its lock: they take no token, and the session that made the merge finishes it, as it runs `/idd-close` (requirement "idd-all runs rest mode as a loop over the single-issue pipeline"). A command that only refuses or reports does not need the token; every command of either helper is in one of these lists, which are closed, and a check of this capability SHALL find a command that is in none. Both helpers SHALL compare a token in one function. `start --take-over` is the only way to take a run over; the session that had it ends its invocation at its next command.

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
- **WHEN** every command of `rest-queue.py` other than `args`, `list` and `start` runs with a token that is not the run's, and once without a token; and `close-stage.py init --rest-root T` for #5 in its directory runs with a token that is not the run's
- **THEN** each exits 4 with a token that is not the run's, and with a usage error without one; the bytes of the run state are those before; every command of `rest-queue.py` is `args`, `list`, `start` or one of the commands that take a token; and every command of `close-stage.py` is `init`, `run`, `reset`, `gate`, `next`, `settle-merge`, `push`, one of the commands that do not change what the close stage holds for an issue of a rest run (`rest-review`, `pr-check`, `place`), or one of the commands that act on a merge the close stage already made (`confirm-close`, `delete-branch`)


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


<!-- @trace
source: idd-478-fix12c
updated: 2026-12-06
code:
  - plugins/issue-driven-dev/references/pr-flow.md
  - plugins/issue-driven-dev/CLAUDE.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/.claude-plugin/plugin.json
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - .claude-plugin/marketplace.json
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - docs/commands.md
  - plugins/issue-driven-dev/scripts/lib/reststate.py
  - plugins/issue-driven-dev/scripts/stop-mode-log.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - README.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py
  - plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/tables_check.py
  - plugins/issue-driven-dev/scripts/tests/stop-mode-log/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/run_parallel.py
  - plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh
  - plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh
-->
