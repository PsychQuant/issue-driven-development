## ADDED Requirements

### Requirement: The directories of issues can be listed for a person

`rest-queue.py dirs --cwd C --repo O/R` SHALL list what is at the places of the directories of issues below `<top>/.claude/worktrees/`, where `<top>` is the top of the repository that holds `C`, so that a person can decide which to delete. It is not a fifth entry for a person: `idd-all` runs it when the person asks what the directories hold. It SHALL take no token, read no run state and take no lock, so that it works after `report` has ended the run. It SHALL change nothing: it makes no folder, fetches in no repository, and writes no file, index or ref in the repository at `C` or in any directory it lists.

It lists the entries of that folder with one of two names, and this list is closed: `rest-<N>`, the place of the directory of issue N, and `.rest-<N>-…`, a temporary folder a `next` made for the clone of issue N. An entry with another name is counted and not named. An entry that is not a clone with a git directory of its own (a file, a symbolic link, a folder without a usable git directory) SHALL be listed with what it is; a symbolic link is not followed. When the folder of the directories is reached through a symbolic link, or cannot be listed, the command SHALL exit with code 3 and list nothing.

For a clone whose origin names `O/R` (the check `start` makes of an origin), it SHALL say what GitHub says now: the state of issue N (open or closed, or that number N is a pull request, or that GitHub has no such issue), and every pull request of `O/R` whose branch, in `O/R` itself, is `idd/N` or `idd/N-…`, each with its number, its branch and one of `open`, `merged`, `closed without a merge`. For a clone whose origin does not name `O/R` it SHALL say so and SHALL NOT show what GitHub says of number N, since that is about another repository. The pull requests and the tags of `O/R` are read once for the whole list.

For every clone it SHALL say what the clone holds, by this closed list of eight kinds, each with a count and, when the count is not 0, the names (at most ten, then how many more):

1. files that are changed or untracked, as `git status` lists them;
2. files and folders git ignores;
3. tracked files git is told not to compare (assume-unchanged, skip-worktree), whose changes do not show under kind 1;
4. local branches, and a checked-out commit on no branch, with the number of commits that no remote-tracking ref of the clone holds;
5. stash entries;
6. tags that GitHub does not have or has at another object, when the origin of the clone names `O/R` and the tags of `O/R` could be read; otherwise the number of tags and that they were not compared;
7. refs that are neither branches, remote-tracking refs, tags nor the stash (git notes among them);
8. linked working trees elsewhere that use the git directory of the clone.

Kind 4 goes by the remote-tracking refs of the clone as its last fetch left them, and the list SHALL say so. The list SHALL also say what was not looked at in any directory, and this list is closed too: commits and stashes that no ref names any more; the files of the git directory other than its refs (its configuration, its hooks, a change Spectra parked there); the repository of a submodule beyond what `git status` says of the submodule; whether origin still has a branch; hard links to files elsewhere.

What cannot be read SHALL be said to be unread, with the reason, and SHALL NOT read as nothing found: a read of GitHub that fails leaves the lines of what the clone holds in place, and a kind git cannot read in one clone leaves the other kinds in place. The command exits 0 in these cases.

The list states what was read and draws no conclusion. No line of it SHALL say that a directory can be deleted, is safe, or holds nothing worth keeping; it SHALL end by saying that it does not say whether a directory can be deleted and that a person decides that for each directory. Earlier rounds of this capability tried to decide it by program and each found another way a clone holds work that exists nowhere else (a fetch that prunes tags under the person's configuration, a narrowed refspec, git notes, hard links): that is why the decision is the person's. `idd-all` SHALL pass the list on as it is, and SHALL NOT delete a directory on the strength of it without the person saying which.

#### Scenario: the list works after the run has ended

- **WHEN** `report` has ended a run that left the directories of #5 and #9, and `dirs` runs without a token
- **THEN** it exits 0 and lists both directories, and no run state exists afterwards

#### Scenario: the list changes nothing

- **WHEN** `dirs` runs
- **THEN** every file below the top of the repository, the directories of the issues and the git directories included, is the same as before

#### Scenario: a read of GitHub that fails is said, not hidden

- **WHEN** GitHub does not answer for the pull requests
- **THEN** the list says that the pull requests could not be read, and still says what each clone holds

##### Example: the list of the directories

- **GIVEN** a run at `T` that `report` ended. The directory of #5 is on `idd/5-x`, which was pushed, with one further commit that was not pushed, a stash, a changed `a.txt`, an untracked `notes.txt`, an ignored folder `build/`, a tag `idd-5-verified` that origin does not have, a tag `on-origin` that it has, and a git note. The directory of #9 is as `next` made it. Below `T/.claude/worktrees/` there are also a file `rest-12`, an empty folder `.rest-12-0123456789abcdef`, a symbolic link `rest-13`, a clone `rest-14` whose origin is another repository, and a folder `agent-xyz`. GitHub says: #5 is closed, #9 is open, and the pull requests are #77 from `idd/5-x` (merged), #80 from `idd/5-y` (closed, not merged), #83 from `idd/5` (open), #81 from `idd/50-z` and #82 from `idd/5-f` of a fork
- **WHEN** `rest-queue.py dirs --cwd T --repo o/r` runs
- **THEN** it exits 0 and says that six entries are listed and one other entry is not
- **AND** under the directory of #5: the issue is closed; three pull requests, #77 merged, #80 closed without a merge and #83 open, and neither #81 nor #82; the branch and the commit checked out; two files changed or untracked; one ignored folder; one branch with one commit that no remote-tracking ref holds; one stash entry, named `stash@{0}`; one tag GitHub does not have, of two; one other ref, `refs/notes/commits`; no linked working tree
- **AND** under the directory of #9: the issue is open, no pull request, and 0 for each of the eight kinds
- **AND** `rest-12` is not a folder, the temporary folder is said to be one and to hold no clone, `rest-13` is a symbolic link that is not followed, and for `rest-14` the list says that its origin is not `o/r`, shows nothing GitHub says of #14, and GitHub was not asked about #14
- **AND** no line under a directory holds the words safe, clean, delete or remove; the list says what was not looked at and that a person decides; every file below `T` is as before, and no run state exists
- **AND** when GitHub answers neither for the pull requests, nor for the tags, nor for #5: the list says each of the three could not be read and still says that the directory of #5 holds one stash entry
- **AND** when `T/.claude/worktrees` is a symbolic link: it exits 3 and says that the directories are not read through it
- **AND** when `T/.claude/worktrees` is a file: it exits 3, lists nothing, and says that `.claude/worktrees/` could not be listed

##### Example: the list leaves every directory as it was

| the directory of #5 | the list says |
| --- | --- |
| a branch with one commit that was not pushed | one branch with one commit that no remote-tracking ref holds |
| a commit on no branch | the checked-out commit, one commit that no remote-tracking ref holds |
| a branch that was pushed and then deleted on origin | 0 such commits (its remote-tracking ref is as old as its last fetch) |
| a changed `a.txt` | one file changed or untracked |
| an untracked `notes.txt` | one file changed or untracked |
| an ignored `build/` | one ignored folder |
| `a.txt` changed and marked assume-unchanged, or skip-worktree | one tracked file git is told not to compare |
| a stash | one stash entry |
| a tag origin does not have, or has at another commit | one tag GitHub does not have or has at another object |
| a tag origin has at the same commit | 0 such tags |
| a linked working tree elsewhere | one linked working tree |
| an index git cannot read | that the files could not be read |
| a routing log `.claude/.idd/routing-stats.jsonl` | that file, among the files changed or untracked or the ignored ones |

- **GIVEN** a run at `T` in which #5 is in flight, and the directory of #5 in the state of the row; GitHub's tags are the tags of origin
- **WHEN** `rest-queue.py dirs --cwd T --repo o/r` runs
- **THEN** it exits 0, the lines under the directory of #5 say what the row says, and a listing of every file below `T`, the directory of #5 and both git directories included, is the same as before

## MODIFIED Requirements

### Requirement: Report lists what happened and ends the run

`rest-queue.py report --token K` SHALL be given the token of the run (requirement "The commands of one rest run do not overlap"). It SHALL print one report with: the issues recorded as closed; the issues recorded as stopped, each with its reason; the `needs-person` issues, each with the complete text of every open clarity row, one line per row and not shortened; the issues of every other class that was not run; and the stop reason of the run when there is one. It SHALL then delete the run state, and only after its whole output was written and flushed: when the output cannot be written (a closed standard output, a full disk, a reader that went away), `report` SHALL exit with code 3, keep the run state, and say so on standard error when it can. When the open issues cannot be re-read, for whatever reason, it SHALL still print the recorded attempts, say that the list could not be read, and delete the run state.

An issue that this run handed out SHALL appear once: under closed, under stopped or as handed out without a result. The line that heads each of these three parts SHALL say how many issues it holds and name no issue; each issue is named on a line of its own under it, followed by the lines that belong to it. It SHALL NOT appear in the list of issues waiting for a person or in the line of a class that was not run. When such an issue is `needs-person` at the time of the report, the report SHALL print its open questions under the entry of that issue, also when the issue was recorded as closed and reopened since. The report prints no text of an issue of any other class.

For the class `verified` the report SHALL say that such an issue continues when it is named (`/idd-all #N`). When at least one issue was recorded with a reason that begins with `existing work:`, the report SHALL say that such an issue is left for a person and that its reason names the pull request, the branch or the directory to look at. Under the entry of an issue recorded as closed, it SHALL print the reason when the issue was recorded with one.

The report names paths of one closed list, and no other: the directory of an issue; what was at the place of the directory of an issue when `next` found that place taken (requirement "Each issue of a rest run runs in a directory of its own"); and a temporary folder that a `next` made for the clone of an issue and that is still there. When the folder of the directories was moved while the clone of an issue was made (requirement "What a rest run does not guard against"), the reason of that issue SHALL say so and give the name of its temporary folder, which moved with it. Under the entry of every issue, whether it is recorded as closed, as stopped or as in flight, the report SHALL name each such path of that issue, on a line of its own and as it is: neither shortened nor with its white space folded. When it names at least one, it SHALL say once that rest mode removes no directory; that a directory may hold work that exists nowhere else (commits that were not pushed, changes that were not committed, a stash, a tag, records of the plugin); that a person looks at it and deletes it; that a later rest run does not take up an issue whose directory is still there; and that the person can ask for the list of the rest directories to see what each holds before deciding (requirement "The directories of issues can be listed for a person"). The report SHALL NOT name a command for the person to type. Under the entry of an issue that is in flight when `report` runs, the report SHALL name its directory and say that the issue was handed out and has no recorded outcome. When `record` found the working tree at `--cwd` changed while the issue ran, the report SHALL say which of the checked-out commit, the branch, the files and the stash changed, and that rest mode does not write there (requirement "A rest run leaves the working tree it was started in as it was").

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

##### Example: the report names a folder at the place that is not the clone

- **GIVEN** a run at `T` in which `next` handed out #5, then the directory of #5 moved away and another folder put at its place
- **WHEN** `report` runs
- **THEN** the line below `#5` names the place and says that it is not the clone the run made

---
### Requirement: The commands of one rest run do not overlap

`rest-queue.py` `start`, `next`, `record`, `stop` and `report` SHALL each hold an exclusive lock on the file `idd-all-rest.lock` in the state folder of the run, from before they read the run state until after their last write. Without it, two sessions that call the helper for the same run at the same time each act on a state the other is about to replace: a `next` can hand out an issue whose directory the other `next` is making, and a `record` that read the state before a `start --review yes` can write review off again. The lock file SHALL be opened without following a symbolic link. A command that finds the lock held SHALL wait for it, at most 30 seconds, and SHALL then exit with code 4 and a reason line that says another rest command for this run is going on and that two sessions are not to run the same rest run. Code 4 means that another session has this run, or may have it: the lock is held, a token is not the run's, or `start` without `--take-over` found an unfinished run. It is not a failure of the run: `idd-all` SHALL end the invocation and SHALL NOT call `stop` or `report`, which would end the run of the other session, and SHALL NOT call `next` again. `here`, `where`, `list` and `close-stage.py rest-review` read and do not take the lock; the close stage takes it for each write it makes for an issue of a rest run and right before the merge (requirement "A rest run keeps its review flag"). Both helpers take the lock through one function.

A run is run by one session: the one that holds its token (requirement "Start prints the list and resumes an unfinished run"). Every command of `rest-queue.py` other than `args`, `list`, `start` and `dirs` — `next`, `where`, `here`, `recheck`, `record`, `stop` and `report` — SHALL be given the token as `--token`, and SHALL exit with code 4 and change nothing when it is not the token of the run. `dirs` takes no token because it reads no run state and changes nothing (requirement "The directories of issues can be listed for a person"). So SHALL `close-stage.py init` with a rest root, and `close-stage.py reset` in the directory of an issue that a rest run made; `close-stage.py run` for such an issue, or for an issue whose record names a rest root, SHALL stop without merging and write nothing; and `close-stage.py gate` and `close-stage.py next` SHALL write nothing into the run of such an issue, and `close-stage.py settle-merge` SHALL settle nothing there and exit with code 4 (requirement "A rest run keeps its review flag"). These are the commands that change a rest run or what the close stage holds or does for an issue of one. `close-stage.py rest-review` only reads the state of a rest run and prints a word, and `init` and `run` read it to refuse: they take no token for that. `close-stage.py place --cwd C [--issue N] [--rest-token K]` only checks: it SHALL exit 4, and say why, where `init`, `reset`, `gate` and `run` would refuse at `C` (requirement "One decision says who may write in the directory of an issue"; without `--issue` the issue is not known), and 0 otherwise; it writes nothing. `close-stage.py confirm-close` and `close-stage.py delete-branch` (#644) act on a merge that `run` made with the token of the run, holding its lock: they take no token, and the session that made the merge finishes it, as it runs `/idd-close` (requirement "idd-all runs rest mode as a loop over the single-issue pipeline"). A command that only refuses or reports does not need the token; every command of either helper is in one of these lists, which are closed, and a check of this capability SHALL find a command that is in none. Both helpers SHALL compare a token in one function. `start --take-over` is the only way to take a run over; the session that had it ends its invocation at its next command.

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
