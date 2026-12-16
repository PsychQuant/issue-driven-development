## MODIFIED Requirements

### Requirement: idd-all runs rest mode as a loop over the single-issue pipeline

In rest mode `idd-all` SHALL first run, once, the steps of the single-issue pipeline that check the repository, the flags and the dependencies, and SHALL resolve the path and the interaction mode, including the step that can downgrade the path. In doing so it SHALL NOT write the unattended marker and SHALL NOT create a branch. When the configuration asks for a question about the path (`pr_policy: ask`), rest mode SHALL ask whether to start the run on the PR path and SHALL offer no other path.

It SHALL then call `rest-queue.py start` with the path it resolved and the review flag of the invocation, and with the top of the repository that holds the directory it resolved as `--cwd` (the directory the run is started in). It SHALL keep the token that `start` printed where it survives a context compaction (the task list of the run). When `start` exits with code 3, `idd-all` SHALL relay the reason line and end. When `start` exits with code 4, an unfinished run is in the working tree and a session may be running it: `idd-all` SHALL tell the user what `start` printed and end. It SHALL call `start --take-over` only when the user asks, in this conversation, for that run to be taken over: the helper cannot tell whether another session still runs it, and neither can the model. A token that is lost (not in the task list and not remembered) is told to the user, and the invocation ends.

It SHALL then repeat: `next`; change the shell's directory, in a command of its own, to the directory that `rest-queue.py where` prints, taking it from the output of `where` and not writing the path into the command, and use that directory as the working directory of the issue; `here` for that directory, that issue and the token of the run, in a separate command;  run the single-issue pipeline for the issue, with the path and the interaction mode resolved before `start`, which are neither resolved nor downgraded again for a later issue, and with the review flag that `next` printed, which decides both what is recorded for the close stage and whether the issue fixes in-scope findings and enters the close stage at all; change the shell's directory back to the directory the run was started in; `record` with the stop reason the single-issue report printed, if any. It SHALL leave the loop when `next` prints `done` or a stop reason, and SHALL then call `rest-queue.py report` and relay its output. Every `rest-queue.py` command other than `here` is given the directory the run was started in as `--cwd`; `here` and the single-issue pipeline are given the directory of the issue. Every command of the run other than `start` is given the token of the run, and so are `close-stage.py init` and `close-stage.py run` for an issue of the run (requirement "A rest run keeps its review flag"). When the skill has the model write a path into a command (the directory the run was started in, after the shell lost it), it SHALL put the path in single quotes and write a single quote in it as `'\''`.

The shell is in the directory of the issue while its pipeline runs, so that every step that goes by the shell's directory (the attachments an issue's diagnosis downloads, the routing log, the Spectra CLI, the check whether a run is unattended) works in that directory. The skill SHALL say that the sub-skills are still given `--cwd`: the reviewers of the verify step do not share the shell. When `here` exits with code 1, `idd-all` SHALL NOT run the pipeline of that issue in that directory, and SHALL NOT write or clear anything in it, the unattended marker included: a directory that `here` does not accept may be another session's. When the reason of that code 1 is the current directory, `idd-all` SHALL stop the whole run (requirement "Each issue of a rest run runs in a directory of its own"): the skill's table of the ways a whole run stops SHALL hold a row for it, which says to call `stop` with that reason and to end the run. Every outcome of `here` the skill names leads to one action, and this list is closed: 0 goes on; 1 because of the current directory stops the whole run; 1 for any other reason records the issue as stopped with the reason `here` printed; 4 ends the invocation. When a command of `rest-queue.py`, `close-stage.py init` or `close-stage.py reset` exits with code 4 (the token is not the one of the run: another session has taken the run over; the lock of the run is held; or `start` found an unfinished run), or `close-stage.py run` stops because its token is not the run's or it was given none, `idd-all` SHALL end the invocation (requirement "The commands of one rest run do not overlap"): it SHALL NOT call `record`, `stop`, `report` or `next` again, SHALL NOT do the clean-up of the issue (its run state, its result, its unattended marker), and SHALL NOT call `start --take-over`. Every `close-stage.py reset` of an issue of the run SHALL be given the token of the run. A run hands out one issue at a time, so a `next` of the session that was displaced would print the same issue again. The skill SHALL say that a token a command refused is not a lost token. `idd-all` SHALL run `here` the same way before the step that pushes the branch and opens the pull request and before the step that reports and cleans up, as before the steps that diagnose, implement and verify the issue, and once more in the directory of the issue at the start of the step that records it; that step SHALL clear the unattended marker of the directory only when this `here` exited 0.

A take-over that comes after the merge call of the close stage returned does not undo the merge, and does not stop the session that made it from closing the issue: `idd-all` SHALL NOT run `here` between the close stage and `/idd-close`. The merge was made with the token of the run while the close stage held its lock; closing records what the merge did, and an issue whose change is merged is not left open because the run changed hands. When that session stopped before it closed the issue, the session that took the run over closes it (#668): when `run` answers it merged with `claim` `other`, `idd-all` SHALL run `close-stage.py settle-merge` with the token of the run once, and closes the issue when that answers `closes` true. That session ends its invocation at its next command of the run (the `here` before Phase 6). The session that took the run over finds the issue in flight, and `record` reads from GitHub whether it is closed.

The two steps of the single-issue pipeline that resolve the path and that can downgrade it SHALL each say, where they stand in the skill, that a rest run does not run them again for an issue and which values it uses instead. Wherever the skill says that a later `/idd-all` resumes an unfinished run, it SHALL say that the command is to carry the same flags. The text of the pull request an issue of a rest run opens SHALL follow the review flag `next` printed for that issue, not a value recorded earlier.

In rest mode, a `close-stage.py init` that exits with a code other than 0 SHALL NOT let the issue go on: on 4 `idd-all` ends the invocation; on any other code it records the issue as stopped with the reason `init` printed (a single-issue run goes on and its close stage stays at verified, except after code 3, see the next paragraph; a rest run does not, because the reason may be that the run is no longer this session's). An `init` or a `reset` that exits with code 4 SHALL end the invocation in a run that names the issue too: there it means that a rest run that has not ended made this directory for the issue, and the issue is that run's (requirement "A rest run keeps its review flag"). `idd-all` SHALL decide this by the exit code, and not by the shell variables of rest mode: a shell that lost its variables loses them together, and in the directory that a rest run that has not ended made for the issue, `init` looks at the place and the token before its other options and gives code 4 when it is not given the token of that run, whatever its other options are (3 when the lock file of that run cannot be opened; it writes nothing then either). The block of Step 0.7 SHALL stop with an error when `CWD` is empty, as it does when the issue number is. A lost `REST_ROOT` is not taken back from the path of `CWD` (#670): Step 0.7 then runs `init` without a rest root and without a token, and the exit code says whether the directory is held. While the rest run that made the directory has not ended, that `init` exits 4 and the invocation ends; once that run has ended (with its report, or because a new `start` replaced it), that `init` goes on, as it does for a run that names the issue in a directory a run left (see the last paragraph of this requirement). Before it writes or clears the unattended marker (Step 0.5) or fetches anything at `CWD`, `idd-all` SHALL run `close-stage.py place --cwd CWD --issue N` (with `--rest-token` in rest mode) for an issue it already knows, and SHALL end the invocation when it exits 4: nothing of a run that names an issue is written in the directory that a rest run that has not ended made for that issue, the marker included.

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
### Requirement: A rest run keeps its review flag

A rest run started with `--review` stops every issue at verified; a run that loses the flag merges and closes instead. The flag SHALL therefore live in the run state and reach the close stage without passing through anything a context compaction can lose.

`start` SHALL store the review flag of a new run. When it resumes a run, review is on when the stored run has it or this `start` gives it: the flag can be added to a run and cannot be dropped from it, and `start` SHALL say so when the two differ. Ending the run with `report` is the way to drop it. When `start` adds the flag to a run that has an issue in flight, it SHALL say that a close stage already running for that issue is not stopped by it: the close stage reads the flag once, when it starts. A state file that cannot be used does not lose the flag by being replaced: `start` does not replace such a file within 24 hours of its last write (requirement "Start prints the list and resumes an unfinished run").

`next` SHALL print the review flag of the run (`"review": "yes"` or `"no"`) with every issue it hands out, in flight or not. `idd-all` SHALL take the review flag of each issue from there.

The state of a rest run is below the directory the run was started in; the close stage of an issue runs in the directory of that issue. `close-stage.py init` SHALL take `--rest-root R` and `--rest-token K`, the directory the rest run was started in and the token of that run, for an issue of a rest run, and `--rest-root none --rest-token none` for any other run; both options are required, so that a value lost on the way is a usage error and not a run without its rest. With `R`, `init` SHALL refuse with a usage error, and write no run state, unless all of these hold (closed list): `--cwd`, as given and as its real path, is the place `R/.claude/worktrees/rest-<N>` of the issue `N`; the run at `R` can be read and has `N` in flight, recorded as made in that directory; and the directory is bound to the issue: its mark and its `origin` are those recorded with the issue (requirement "Each issue of a rest run runs in a directory of its own"). When all of them hold and `K` is not the token of the run, `init` SHALL exit with code 4 and write no run state; it SHALL compare the token before it refuses for the review flag, so that a session that was taken over gets code 4 whatever the review flag of the run has become. With `R`, `init` SHALL also refuse with a usage error when the path it is given is not `PR`: an issue of a rest run runs on the PR path only. Before it checks any other option, `init` SHALL look at the place of `--cwd`: when `--cwd` is the directory that a rest run made for `N`, it SHALL hold the lock of that run and check the token it was given (`--rest-token`; none when that is `none` or missing) as every write of the close stage does, and SHALL exit with code 4 and write no run state when the token does not hold, with `--rest-root none` as with `R`. A usage error of its other options comes after that, so that a value lost on the way gets code 4 at that place. With `none`, `init` SHALL decide by the place of `--cwd` alone and SHALL NOT read the run of the issue that an earlier `init` recorded at `--cwd`, which it is about to replace: it SHALL refuse with a usage error, and write no run state, when `--cwd` is in the working tree of a rest run that has `N` in flight in a directory of its own, or in the directory of an issue of such a run other than the one it made for `N` (that one is refused with code 4, above). `--cwd` is in the working tree of the run at `R` when it is `R` or the top of the repository that holds it, as git names it, is `R`; and in the directory of an issue of that run when that top is `R/.claude/worktrees/rest-<M>`, whatever `M` is: a folder below either is in it too, and so is a path written with other letter case on a file system that does not tell letter case apart. `init` SHALL record `R` in the run of the issue, and no token. `run` SHALL stop without merging when that record names `R` and the run at `R` cannot be read, has ended, or does not have the issue in flight in that directory, bound to it: the review flag of the issue's rest run can no longer be read.

`run` SHALL take `--rest-token K`. When the record names `R`, `run` SHALL stop without merging when `--rest-token` is not given or `K` is not the token of the run at `R`: another session has taken the run over, and the issue is that session's. Right before it asks GitHub to merge, `run` SHALL take the lock of the run at `R` (requirement "The commands of one rest run do not overlap") and read the run again, and SHALL stop without merging when it cannot get the lock within the wait, when `K` is no longer the token of the run, or when the run no longer has the issue in flight in that directory, bound to it. It SHALL hold the lock until the merge call has returned: a `start --take-over` that comes meanwhile waits for it. `run` SHALL also stop without merging when the run at `R` was stopped (`stop`), both when it starts and when it reads the run again before the merge: a stopped run hands out nothing and merges nothing more.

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

The result file of the close stage SHALL be in one of five states (closed list): none; unreadable (it may be the record of a merge); pending (a merge may have happened and is not confirmed: `merge_attempted` is true and the status is not `merged`; `run` prints and writes such a result with the status `merge-unconfirmed`); merged; other. One rule SHALL decide whether a result may be removed or replaced, for `init`, `reset` and `run` alike: a pending or unreadable result is kept. `run` SHALL settle a pending result of any run of the issue by reading its pull request: merged at the commit it names, with a merge commit, makes it merged (and this call answers it); not merged makes it removable; merged at another commit, unreadable, or merged without a merge commit after the reads a merge of its own makes, keeps it pending and stops with the status `merge-unconfirmed`. `run` SHALL read a result only when the run of the issue at `--cwd` is one of the repository and the issue it is given. A merge is closed by the session it was answered to first: `run` SHALL write, with a merged result, to whom it answered (the token, or none), and SHALL answer a later call from that result with `closes` true only for the same token (or no token, for a run that names the issue); a call with another token gets `closes` false, and `idd-all` then neither closes the issue nor deletes the branch, and says that the issue is closed by the session the merge was answered to. In a rest run, `reset` SHALL remove nothing when it cannot hold the lock of the issue as well as the lock of the run.

The right to close a merge SHALL be claimed once, under the lock of the run: `run` writes a merged result, and the session it answers, only when no merged result answered to another session is there; otherwise its answer has `closes` false. A merged result answered to another session is not removable: `reset` keeps it, and the run of the issue with it, for the session that closes the issue. When `reset` keeps a result that may record a merge, it SHALL keep the run of the issue too: settling the result needs both. The result written before the merge call SHALL name its repository and issue, and `run` SHALL settle a pending result only for those; one of another repository or issue is kept. A pending result is removable only when GitHub reads the pull request as `OPEN` or `CLOSED`; any other state, or none, keeps it pending. A `run` given a repository or an issue that the run of the issue at `--cwd` is not of SHALL write no result.

An answer of `run` SHALL have `closes` true only when the claim is on disk: when the merged result cannot be written, or the lock of the run cannot be taken to write it, the answer is still merged and has `closes` false. `init` SHALL write no run state, exit with code 3 and change nothing when the result at `--cwd` is a merged one answered to another session: that session closes the issue with both. A result that may record a merge (pending, or one that cannot be read) is kept by `init` together with the run it goes with: `init` writes no run state, exits with code 3 and names `close-stage.py settle-merge`, which settles it by its pull request. After the rest run ended (its report deleted its state), `run` without a token at the directory of the issue SHALL settle a pending result that the clean-up kept, by its pull request, as for any run; with the token of the ended run it is refused.

`close-stage.py settle-merge --cwd C --repo O/R --issue N [--rest-token K] [--merged-branch delete|keep]` SHALL settle what an earlier close stage left at `C`, under the lock of the run when the folder belongs to one, and SHALL NOT merge anything (#668). Its answers are a closed list of four: `none` (no result that may record a merge; nothing changes), `not-merged` (the pull request of a pending result is open or closed: the result and the run it goes with are removed), `merged` (with `closes` and `claim` as `run` gives them), each with code 0; and `unsettled` with code 3 (what `run` cannot settle either, or a result of another repository or issue: everything is kept). It SHALL refuse a token as `init` does, with code 4. A merged result answered to another session SHALL be handed to the caller, which then holds the close, only when the caller gives the token of the run and GitHub reads the issue as open: a claim says that a session once had the close, and an open issue that this session did not make it. Otherwise the answer is `claim` `other` and the result is as it was. That the earlier session has stopped is what a person makes sure of before a take-over ("What a rest run does not guard against", 6): `settle-merge` cannot tell. With `--merged-branch keep`, a merge this call closes keeps its branch whatever the record of the earlier run says; with `delete` the record decides.

A merged answer of `run` SHALL say whose its close is, in `claim`: `mine` (this call holds it, `closes` true), `other` (it was answered to another session, which closes the issue), or `unwritten` (the claim could not be written: nobody holds it, and `run` again claims it). `idd-all` SHALL hand over each as what it is: the hand-over to another session only for `other`.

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

- **GIVEN** a run of an issue at `C` that no rest run made, whose record says to delete the branch, and the result of the row
- **WHEN** `close-stage.py settle-merge` runs there without a token
- **THEN** it answers as the row says, and no pull request is merged


---
### Requirement: The commands of one rest run do not overlap

`rest-queue.py` `start`, `next`, `record`, `stop` and `report` SHALL each hold an exclusive lock on the file `idd-all-rest.lock` in the state folder of the run, from before they read the run state until after their last write. Without it, two sessions that call the helper for the same run at the same time each act on a state the other is about to replace: a `next` can hand out an issue whose directory the other `next` is making, and a `record` that read the state before a `start --review yes` can write review off again. The lock file SHALL be opened without following a symbolic link. A command that finds the lock held SHALL wait for it, at most 30 seconds, and SHALL then exit with code 4 and a reason line that says another rest command for this run is going on and that two sessions are not to run the same rest run. Code 4 means that another session has this run, or may have it: the lock is held, a token is not the run's, or `start` without `--take-over` found an unfinished run. It is not a failure of the run: `idd-all` SHALL end the invocation and SHALL NOT call `stop` or `report`, which would end the run of the other session, and SHALL NOT call `next` again. `here`, `where`, `list` and `close-stage.py rest-review` read and do not take the lock; the close stage takes it for each write it makes for an issue of a rest run and right before the merge (requirement "A rest run keeps its review flag"). Both helpers take the lock through one function.

A run is run by one session: the one that holds its token (requirement "Start prints the list and resumes an unfinished run"). Every command of `rest-queue.py` other than `args`, `list` and `start` — `next`, `where`, `here`, `record`, `stop` and `report` — SHALL be given the token as `--token`, and SHALL exit with code 4 and change nothing when it is not the token of the run. So SHALL `close-stage.py init` with a rest root, and `close-stage.py reset` in the directory of an issue that a rest run made; `close-stage.py run` for such an issue, or for an issue whose record names a rest root, SHALL stop without merging and write nothing; and `close-stage.py gate` and `close-stage.py next` SHALL write nothing into the run of such an issue, and `close-stage.py settle-merge` SHALL settle nothing there and exit with code 4 (requirement "A rest run keeps its review flag"). These are the commands that change a rest run or what the close stage holds or does for an issue of one. `close-stage.py rest-review` only reads the state of a rest run and prints a word, and `init` and `run` read it to refuse: they take no token for that. `close-stage.py place --cwd C [--issue N] [--rest-token K]` only checks: it SHALL exit 4, and say why, where `init`, `reset`, `gate` and `run` would refuse at `C` (requirement "One decision says who may write in the directory of an issue"; without `--issue` the issue is not known), and 0 otherwise; it writes nothing. `close-stage.py confirm-close` and `close-stage.py delete-branch` (#644) act on a merge that `run` made with the token of the run, holding its lock: they take no token, and the session that made the merge finishes it, as it runs `/idd-close` (requirement "idd-all runs rest mode as a loop over the single-issue pipeline"). A command that only refuses or reports does not need the token; every command of either helper is in one of these lists, which are closed, and a check of this capability SHALL find a command that is in none. Both helpers SHALL compare a token in one function. `start --take-over` is the only way to take a run over; the session that had it ends its invocation at its next command.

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
- **THEN** a refused command exits with a code other than 0 and changes nothing in the state folder of the directory of #5; a command that goes on is not refused for a token and `init` exits 0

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


---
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

The mark and the place are each a source of these facts. When a folder has both, each SHALL be decided by the table on its own (the run its mark names, and the run that has its place), and the command SHALL go on only when both let it: a clone of another run put at the place of a live run is refused by the place, whatever its mark says. The folder is that hand-out (fact 5) only when it is also the folder `next` made, by its device and inode as `next` recorded them when it made it: a copy of the clone, `.git` and mark included, put back at its place, is another folder. `close-stage.py push` is one of the writers (requirement "idd-all runs rest mode as a loop over the single-issue pipeline").

When the state of the run that a source names is there but cannot be used (not a state the helper can read, or reached through a symbolic link), or its place cannot be looked at (a folder of its path cannot be searched by this account, or another error than that nothing is there, #669), whose directory it is cannot be read, and the command SHALL NOT write, with a token or without one; only a run whose state is known not to be there (its report deleted it) has ended. The refusal for a place that cannot be looked at SHALL say so, and SHALL NOT advise deleting the state. When git, asked at `--cwd`, finds a repository whose top is not the folder the mark or the place names (a repository inside the directory of an issue, such as a clone a test made there), the command SHALL NOT write: that repository is not the directory.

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

| without a token, in the directory of #5 | it |
| --- | --- |
| `init --rest-root none`, `reset --finish yes`, `gate --write-answer yes`, `run`, `place` of `close-stage.py` | exits with a code other than 0 and says that the state cannot be looked at |

- **GIVEN** a rest run at `T` that has #5 in flight, the folder `T/.claude/.idd` without search permission, and an account that is not root; for `run`, the result of #5 records a merge that was not confirmed and GitHub reports that pull request merged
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
