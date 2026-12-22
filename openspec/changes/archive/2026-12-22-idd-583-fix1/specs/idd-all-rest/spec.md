## MODIFIED Requirements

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

In rest mode on the PR path, `idd-all` SHALL push the branch of an issue (Phase 5) with `close-stage.py push --cwd D --repo O/R --issue N --branch B --rest-token K`, which holds the lock of the run, decides by the one decision (the token, the hand-out and its binding), checks every fetch and push URL of origin against the repository, and only then runs `git push`, all in one command: a change made to the clone after an earlier `here` is caught there, before the push. It exits 0 when it pushed, 4 when the decision refuses (the invocation ends) and 3 when a check or the push fails (the issue does not go on).

`close-stage.py push` SHALL push only the branch of the issue: `--branch` is `idd/N` or `idd/N-<words>` for the issue `N` given, or it exits 64; it pushes `refs/heads/B:refs/heads/B` with `--no-follow-tags`, and no other ref. Given `--base`, `--pr-title-file` and `--pr-body-file` (all three, or it exits 64), it also writes the pull request of the branch in the same command, holding the same lock: the open pull request of this account from the branch is given the body, or one is opened with the title and the body on the base; it prints the URL on a line `pr: <url>`. In rest mode on the PR path `idd-all` SHALL write the pull request of an issue this way; on the direct-commit path there is no branch and no pull request, and only the close stage pushes. A run that has no token of a rest run (one that names the issue) SHALL push with `git push` as in any other folder; in a folder a rest run made it first runs `close-stage.py place` without a token, and ends the invocation when that exits 4. When the close stage answers merged with `closes` false, rest mode SHALL pass to `record` what `settle-merge` then answered and what a person does next (`settle-merge` again, then `/idd-close`), and no reason when the issue is closed already.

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
| a push was started, and `origin/main` does not hold the commit | goes on, and pushes it |
| a push was started, and `origin` cannot be read | `stopped` with `push_attempted` true, and the result is kept |

- **GIVEN** a rest run on the direct-commit path with #7 in flight, and the result of the row
- **WHEN** `close-stage.py run` runs with the token of the run
- **THEN** it answers as the row says

##### Example: a resumed run keeps its path

- **GIVEN** an unfinished run on one path
- **WHEN** `start --take-over` runs with the other path
- **THEN** it exits 3, its reason line names both paths, and the run state is unchanged
