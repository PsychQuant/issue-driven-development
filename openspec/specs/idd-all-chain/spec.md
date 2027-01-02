# idd-all-chain Specification

## Purpose

Defines the **chain** of `/idd-all`: how the issues a run files while it solves an issue (sister bugs, follow-up findings of verify, tangential observations, sister concerns), and the children of a bundle epic, are solved on the same branch and in the same pull request. It is the default and needs no flag; the configuration or `--no-chain` turns it off. Governs: when a run chains, which issues join and how many, the order, what an issue that does not pass does to the rest, and when the pull request is merged and its issues are closed. The separate skill `/idd-all-chain` is gone (#457); the capability keeps its name.

## Requirements

### Requirement: A run of idd-all solves the issues it derives, in one pull request

On the PR path, `/idd-all #N` SHALL solve the issues that were filed during the run on the branch of #N, after #N itself passed verify and without asking. It SHALL open one pull request for all of them. Each derived issue SHALL be a run of its own, `/idd-all #M --in-chain`: its own diagnosis, implementation, verify rounds, run-state record and verify report. Such a run SHALL NOT make or change a branch, push, open a pull request, merge or close.

The issues that join are those recorded in the spawn manifest as `sister-bug`, `follow-up-finding`, `tangential` or `sister-concern`. The list is closed, and no kind SHALL be added by similarity. Whether an issue touches the same file or skill as the root SHALL NOT matter. An issue of kind `upstream-tracking`, and one that is closed when its turn comes, SHALL NOT join.

Which issue comes next SHALL be decided by `scripts/chain-queue.py` from files, not by the model. What an issue derived SHALL run before the issues that waited already, in the order in which they were filed. An issue whose outcome was not recorded SHALL be given again. Every issue that did not join SHALL stay filed, and the report of the run SHALL name it with the reason.

A root that did not pass its own verify SHALL begin no chain: the run then ends as a run without a chain does.

#### Scenario: derived issues are solved in the run that derived them

- **GIVEN** a run of #7 that passed verify and filed #21 to #26
- **WHEN** the chain of the run begins
- **THEN** each issue runs or stays filed as the row says, and nobody is asked

##### Example: which filed issues join

| Issue | Recorded as | Runs |
| --- | --- | --- |
| #21 | `sister-bug` | first |
| #31, filed while #21 ran | `sister-bug` | second, before #22 |
| #22 | `follow-up-finding` | yes |
| #23 | `tangential` | yes |
| #24 | `sister-concern` | yes |
| #25 | `upstream-tracking` | no: it does not belong to this change |
| #26, closed meanwhile | `sister-bug` | no: it is closed |

#### Scenario: the chain begins only when the root passed

- **GIVEN** a run of #7 that filed #21, and whose newest verify report has a Blocking finding
- **WHEN** the chain is asked for the next issue
- **THEN** none is given, #21 is named as filed and not solved, and the pull request is the one of #7 alone

#### Scenario: a sub-run is what the chain runs now

- **WHEN** `/idd-all #21 --in-chain` starts and no chain has #21 in flight on the branch that is checked out
- **THEN** it stops before anything is made, and says to run `/idd-all #21`

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: The chain has two hard limits

One run SHALL solve at most 10 issues. The root counts; an epic, which is not solved itself, does not. A derived issue SHALL be at most 3 levels below the root, or below the child of the epic it comes from. No flag and no configuration SHALL raise either limit. An issue past a limit stays filed.

#### Scenario: the two limits

- **GIVEN** a run of #7 that derives more than it may solve
- **WHEN** the chain is asked for the next issue
- **THEN** it ends at the limit, and the issues that are left are named with the limit as the reason

##### Example: how far a chain goes

| What #7 derived | Solved | Left filed |
| --- | --- | --- |
| twelve issues, #21 to #32 | #7 and #21 to #29 | #30, #31, #32: the limit of 10 issues |
| #21, which derived #22, which derived #23, which derived #24 | #7, #21, #22, #23 | #24: more than 3 levels below #7 |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: A run chains unless something turns the chain off

Chaining SHALL be the default. Right after the run-state record is made, `idd-all` SHALL ask `chain-queue.py start`, which SHALL print one line, `→ Chain: on — …` or `→ Chain: off — <reason>`, and SHALL make the spawn manifest only when the chain is on. The chain SHALL be off for, in this order: a run with `--in-chain`, rest mode, a Claude Code cloud session, `--no-chain`, a configuration that does not leave it on, a run that was not recorded, the direct-commit path, and a run that starts while the chain of another root has not ended in this clone (requirement "A chain belongs to one run"). The list is closed.

In the configuration, the field `chain` SHALL be on when it is absent or `true`, and off for `false`. Any other value, and a configuration file that is not exactly one JSON object or cannot be read, SHALL turn the chain off: a mistake never puts more into a pull request than was asked for. There SHALL be no flag that turns the chain on against the configuration. A `--no-chain` that was lost between two calls of the shell SHALL be an error and SHALL NOT be read as on. A flag that looks like a mistyped `--no-chain` SHALL stop the run.

Rest mode SHALL NOT chain, whatever the configuration says. It has one issue in flight, and the folder, the branch, the push and the merge are bound to that number (capability `idd-all-rest`). What an issue derives is found when the list is read again, and has its own run and its own pull request. `/idd-all #a #b` SHALL stay one run, with its own chain and its own pull request, for each issue that was named.

#### Scenario: a run chains unless it is told not to

- **WHEN** `/idd-all #7` starts as the row says
- **THEN** the chain is on or off as the row says, and the line that is printed has the reason

##### Example: when a run chains

| Run | Chain |
| --- | --- |
| nothing is said, no field `chain` | on |
| `"chain": true` | on |
| `"chain": false` | off |
| `"chain": "false"`, `"no"`, `0`, `null`, `{}` or `[]` | off, and the value is named |
| a configuration file that is not one JSON object | off |
| `--no-chain` | off |
| whether `--no-chain` was given is lost | a usage error |
| `--no-pr`, or `pr_policy: never` | off |
| an issue of a rest run | off |
| a Claude Code cloud session | off |
| no run-state record | off |
| the chain of another root has not ended in this clone | off, and that root is named |

##### Example: the words that turn the chain off for one run

| Arguments | The run |
| --- | --- |
| `#5` | may chain |
| `#5 --no-chain` | does not chain |
| `#5 --no-chains`, `#5 --chain`, `#5 --chain=no` | stops: an unknown flag, and the message names `--no-chain` |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: An epic is solved through its children

`/idd-all #N` on an issue that is an epic (a tracker as `scripts/tracker-check.py` decides it, but not a north-star roadmap) SHALL go on when the run may chain, and SHALL stop as for every tracker when it may not. The epic itself SHALL NOT be diagnosed, implemented, verified or closed. Its open children SHALL be solved in the order of its body, on the branch of the epic, in one pull request; the children of a child that is an epic too are its children. A child that another open pull request or a branch works on SHALL be left out with that reason (`scripts/check-existing-work.sh`, verdict `blocked` or `resume`); a verdict `unknown` SHALL be said and the child goes on, as in every `/idd-all` run. What a child derives joins as in any chain.

The pull request SHALL NOT name the epic in its `Refs` line. The report SHALL say that the epic is left for a person to close when its children are closed. A run that solved no child SHALL push no branch and open no pull request.

#### Scenario: an epic is solved through its children

- **GIVEN** an epic #7 with the children #11, #12 (closed), #13 and #14, and a branch `idd/14-d` with commits
- **WHEN** `/idd-all #7` runs and #11 derives #21
- **THEN** #11, #21 and #13 are solved in this order, #14 is left out because of its branch, and the `Refs` line is `#11 #21 #13`

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: An issue that does not pass stops the merge, and a failed one the queue

After each issue of a chain `idd-all` SHALL record how its run ended, with `chain-queue.py record`, which asks `scripts/chain-outcome.sh`. The outcomes are a closed list: `verified`, `open`, `meeting` and `failed`. After `failed` no further issue SHALL run. After `open` and `meeting` the others SHALL run. The commits of every issue SHALL stay on the branch, whatever the outcome, and the pull request SHALL be opened unless requirement "An open security vulnerability keeps the branch in the clone" applies. A run that rewrote commits the branch had before it SHALL be `failed`.

#### Scenario: an issue that does not pass ends the queue

- **GIVEN** a chain of #7 in which #21 runs and #22 waits
- **WHEN** the run of #21 ends as the row says
- **THEN** #22 runs or not as the row says, and the pull request is not merged

##### Example: what the chain does after each outcome

| How #21 ended | Recorded | #22 |
| --- | --- | --- |
| one Blocking row | `failed` | stays filed: the chain stopped at #21 |
| 0 Blocking, one MEDIUM In-scope fix left | `open`, and the row is named | runs |
| a meeting | `meeting` | runs |
| it rewrote the commit of #7 | `failed` | stays filed |
| recorded a second time | refused | not changed |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: The pull request of a chain is merged when every issue in it passes

`close-stage.py run` SHALL merge a pull request that holds more issues than the root, or children of an epic, only when the chain has ended and every issue in it passes what the pull request of one issue has to pass: the verify gate for its own commits, the intent, type and author checks, no word or change by somebody else (requirement "Only text of people who can write decides what a chain solves" says since when), and commits that name that issue. Each range of the verify reports SHALL begin where the ones before it end, or earlier, and together they SHALL cover the branch from the merge base with the default branch to its head. The checks that other accounts can change SHALL be made again for every issue right before the merge. CI SHALL count once, for the last commit.

When one issue does not pass, `close-stage.py run` SHALL stop at verified, SHALL NOT merge a part, and its reason SHALL name the issue or say that the chain did not end. A chain state that cannot be used SHALL stop it too, and so SHALL one that says that the chain did not end, whether or not an issue joined and whether or not `next` was ever asked: neither SHALL be read as a run without a chain. A decision to accept one report (`--accept-report`) SHALL be refused for a chain. When the default branch moved on during the chain, the close stage SHALL stop; no run merges it into the branch of a chain by itself. Such a run stops also because of `--review`, and a cloud session never merges; both are as for a run without a chain.

The squash message SHALL have the line `Refs #a #b …` with every issue whose run made a commit, and the result record SHALL list them. An issue without one SHALL pass the same checks, and SHALL NOT be named or closed. After the merge `idd-all` SHALL run `/idd-close` for each, and SHALL confirm each with `close-stage.py confirm-close --issue M --of N`. One that does not close SHALL NOT hold up the next.

The pull request SHALL say on its `Refs` line which issues it holds, SHALL hold a table with the outcome of each, and SHALL promise a merge only when `close-stage.py chain-check` says that every issue passes. It SHALL say that a person decides when the run does not merge it, so that no rest run takes it over.

#### Scenario: a chain merges when every issue in it passes

- **GIVEN** a chain of #7 and #21 whose pull request is open and whose CI passed
- **WHEN** `close-stage.py run` runs for #7
- **THEN** it merges or stops as the row says

##### Example: which chains merge

| The chain | Result |
| --- | --- |
| both issues verified, the ranges meet | merged: `Refs #7 #21` |
| #21 passed with LOW In-scope fixes only | merged, and the rows are counted |
| #21 has a MEDIUM In-scope fix left | stopped, names #21 |
| #22 waits or runs still | stopped: the chain did not end |
| `next` was never asked, or its first call stopped | stopped: the chain did not end |
| #21 passed and made no commit | merged: `Refs #7`, and #21 is not closed |
| a commit after the last verify | stopped |
| a newer report of #21 has a Blocking finding | stopped, names #21 |
| the report of #21 is about other commits | stopped, names #21 |
| a commit of #21 that does not name #21 | stopped |
| somebody else wrote on #21 | stopped, names #21 |
| another pull request reached the default branch | stopped: the branch is behind |
| the state file of the chain is damaged | stopped |
| `--accept-report` | stopped |
| no derived issue | merged as before, `Refs #7` |
| an epic with one verified child #11 | merged: `Refs #11` |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: Only text of people who can write decides what a chain solves

An issue of a chain is solved, merged and closed without a person, and an epic decides which issues those are. Both SHALL therefore be read only when people who can write to the repository wrote them. For an epic, the root and a nested one alike, these are its author and the last editor of its body; for an issue, also every account that commented, bots exempt. An account that GitHub does not name, and an answer that cannot be read, SHALL count as one that cannot write. `/idd-all` SHALL NOT run a root epic that fails this. A nested epic that fails it SHALL be left out with its list not read, and an issue that fails it SHALL be left out before it runs, each with the reason. Who wrote an epic SHALL be asked after its list was read.

The chain SHALL record every epic whose list it read. `close-stage.py` SHALL ask for each of them, as for each issue, whether its author and last editor can write and whether somebody else wrote on it or changed it since the run began, and SHALL ask again right before the merge. For an issue the question about somebody else SHALL reach back to the time it was filed, when the run filed it, and to the beginning of the run of the root for a child of an epic, because the chain had decided by then that it joins.

An entry of an epic's list inside an HTML comment SHALL NOT be a child (capability `north-star-tracker`).

#### Scenario: who decides what an epic brings in

- **GIVEN** an epic #7 of this account with the children #10, an epic of this account that lists #40; #11, an epic that an account without write access wrote and that lists #50; and #12
- **WHEN** the chain of #7 runs
- **THEN** #40 and #12 are solved, #50 is not, and the report says of #11 who has no write access

##### Example: whose text is taken

| What | The chain |
| --- | --- |
| a nested epic whose body an account without write access edited after its list was read | stopped before the merge, names the epic |
| a colleague writes on the nested epic during the run | stopped before the merge, names the epic |
| a root epic whose last editor has no write access | does not run |
| a child whose author, last editor or a commenter has no write access | left out, and the account is named |
| a child whose body was edited, and GitHub does not name the editor | left out |
| `- [ ] #12` inside an HTML comment of the epic | no child |
| a colleague writes on a child that waits | stopped before the merge, names the child |
| a colleague writes on a derived issue between its filing and its run | stopped before the merge, names it |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: A chain belongs to one run

`chain-queue.py next`, `record` and `report` SHALL take the `run_id` that `close-stage.py init` printed (`--run-id`), and SHALL refuse the chain of another run of the same root. `next` and `record` SHALL refuse a spawn manifest that belongs to another root or another run. A clone holds one manifest: when a run starts while the chain of another root in this clone has not ended, its chain SHALL be off with that reason, and the manifest SHALL stay as it is. A chain that no run with its `run_id` belongs to any more, or that nobody touched for 24 hours, has ended for this question.

Which chain an issue in flight belongs to SHALL be answered only from a state whose `run_id` is the one of the recorded run of its root, and the branch that is checked out decides between several. The state that a crashed chain left SHALL NOT hide the chain that runs.

#### Scenario: a chain belongs to one run

- **GIVEN** a chain of #7 that has not ended
- **WHEN** `next` or `record` is called with the `run_id` of another run, or `/idd-all #5` starts in the same clone
- **THEN** the call exits 3 and changes nothing, and the chain of #5 is off and names #7

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: The next run of the root takes up a chain that was not merged

A run that ends without a merge can leave the commits of several issues on its branch. The next `/idd-all #N` SHALL decide at `chain-queue.py start`, from what its branch holds:

- It holds every commit of the earlier chain as it was, on the same branch: the run SHALL take the issues up.
- It holds none of them and no commit names them, or all of them are on the default branch: the run SHALL begin with nothing of them and SHALL say so.
- Anything else, and a state that cannot be read: the run SHALL stop before it does anything, SHALL say what a person can do, and SHALL delete nothing.

An issue that was taken up SHALL stay on the `Refs` line and SHALL be asked at the merge as in any chain. One that was `verified` SHALL NOT run again while its verify still stands. One that was `failed` or `open` SHALL run again after the root passed, with a verify that begins where its first run began, and what had not run yet, also because the root had not passed, SHALL run after it. What people wrote on an issue that only waited SHALL count from the new run on, because that run reads it; it SHALL be left out when a pull request or a branch works on it by then. An issue whose run never ended SHALL be `failed`, and the branch SHALL be withheld for it until its run is judged. While the branch holds a commit made after that run began, the chain SHALL be taken up, whatever the commit names. The records that withheld the branch for earlier issues SHALL be removed only when the run begins with nothing of them and the branch has no commit beyond the default branch: a squash or a rebase gives the same content other commits. When the run of an earlier issue never ended and the branch has such commits, the branch SHALL be withheld for that issue, also when the run begins with nothing of it. With the chain off in the new run nothing more SHALL run, and the issues that were taken up stay.

A verify of a `verified` issue no longer stands when the body of the issue, without its Current Status block, is not the one it had when its outcome was recorded or when it was diagnosed (`scripts/diagnosis-resume.py check`); when it was closed or opened again since; when the record of its run is gone; or when the root is an epic and that verify is older than 24 hours. Such an issue SHALL be `open` from then on and SHALL run again. When its body cannot be read, the run SHALL stop.

The list of every epic of the chain, the root, a nested or a derived one, SHALL be read again. When an issue whose commits are on the branch is no open child of its epic any more, the queue SHALL end with that reason. A chain with such an issue, or with one whose epic the run did not read again as an open epic of the chain, also because the chain was off or the root had not passed, SHALL NOT be merged without a person. What another account wrote on an epic, or changed in it, since its list was first read SHALL count in every later run that takes up its children.

`start`, called again by the same run, SHALL change nothing. When the run of the root moves to another clone, the records of the issues of its chain SHALL move with it.

The verify of the root in the new run is about the whole branch, so it covers a merge of the default branch and the commits of the other issues too. An epic has no such verify: when the default branch moved on, its branch is left to a person. Every commit SHALL name the issue whose run made it, and every other commit the root.

#### Scenario: a stopped chain is taken up by the next run of its root

- **GIVEN** a chain of #7 with #21 that was not merged
- **WHEN** `/idd-all #7` runs again
- **THEN** it does what the row says

##### Example: what the next run does

| What the first run left | The next run |
| --- | --- |
| both verified, and the default branch moved on | merges it in, verifies the whole branch for #7, and merges `Refs #7 #21` |
| #21 failed, #22 waited | #21 runs again from where it first began, then #22 |
| #7 itself did not pass, and it had filed #21 | #21 runs after #7 passed |
| #21 verified, and its text was changed since | #21 runs again after #7 passed |
| #21 verified, and only its Current Status changed | #21 does not run again |
| an epic with #11 `open` and #12 verified | #11 runs again, and both are merged |
| an epic whose #11 was verified 25 hours ago | #11 is verified again, then merged |
| an epic with #11 verified, and #11 is off its list now | not merged, a person decides |
| an epic a colleague wrote on during the first run | not merged, a person decides |
| a colleague answered on #22 while it waited | #22 runs, and the answer does not stop the merge |
| somebody began a branch for #22 while it waited | #22 is left out, with that reason |
| an epic with the nested epic #10, whose #11 is verified, and #10 is off the list now | not merged, a person decides |
| the branch is withheld for #21, and everything was squashed into one commit | stays withheld |
| the session died after a commit of #11 that names no issue | #11 is taken up and runs again, nothing is published until then |
| the session died while #21 ran | nothing is published until #21 is judged; #21 runs again |
| #21 failed, and the new run has `--no-chain` | nothing more runs, `Refs #7 #21`, not merged |
| the branch was made anew from the default branch | begins with #7 alone |
| everything was merged by hand | begins with #7 alone |
| a commit of #21 was amended | stops, and says what to do by hand |
| the new run adds a commit that names no issue | not merged |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: The records of a chain belong to its root

The state of a chain SHALL be one file of its root in `.claude/.idd/state/`, which git ignores. The clean-up at the end of an `--in-chain` run SHALL remove neither its run-state record, which the close stage of the root reads, nor the unattended marker. The clean-up of the root SHALL remove the state of the chain, the spawn manifest and the records of every issue in it, and SHALL keep them where it keeps the record of a run that stopped, so that the close stage can run again; the manifest is removed in both cases. When a run of the root starts, the state of a chain that holds issues and was not merged SHALL stay, with the records of its issues (requirement "The next run of the root takes up a chain that was not merged").

#### Scenario: an issue of the chain ends

- **WHEN** the run of #21 in the chain of #7 cleans up
- **THEN** the record of #21 and the marker are still there, and the clean-up of #7 after the merge removes both

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: A chain runs where its root runs

A chain SHALL have no branch and no folder of its own. When the main folder is not free, the whole run SHALL go to a standalone clone made with `scripts/idd-clone.py create <N>`, and SHALL be started there with `--cwd`. It SHALL NOT use a linked worktree. The clone is removed by `idd-clone.py cleanup` when `/idd-close` of #N runs from the main folder, under the conditions of capability `idd-worktree-isolation`.

#### Scenario: the main folder holds another session's work

- **GIVEN** a main folder that is not clean
- **WHEN** a person wants to run `/idd-all #34`
- **THEN** the run and its chain go to `.claude/worktrees/clone-34/`, and closing #34 from the main folder removes that folder once its commits are on origin

##### Example: where a chain runs

| Question | `references/worktree-isolation.md` |
| --- | --- |
| which folder | `.claude/worktrees/clone-<N>/` |
| who removes it | `idd-clone.py cleanup`, at the close of #N |
| from where | the main folder |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: A meeting in a chain is an outcome of its own

After each `/idd-all #M --in-chain` whose issue is not at `verified`, `scripts/chain-outcome.sh` SHALL ask `scripts/run-route.sh` which route the run took. On `meeting` the issue SHALL be recorded as a meeting, the queue SHALL go on, and the issues the run filed SHALL join. Every other answer, `unknown` included, SHALL be a failure, unless the requirement "A verify FAIL without a Blocking finding does not end the queue" applies.

The helper SHALL answer `code` when the checked-out branch has a commit of the issue that is not on the base (the commit that records the attachment manifest of a meeting does not count), `meeting` when there is none and the latest trusted Diagnosis records meeting, `other` when there is none and the Diagnosis records another type or is missing, and `unknown` when git or GitHub did not answer.

The final report SHALL list each meeting with the next step `/idd-all` gives: an attended `/idd-plan`, or `/idd-close`. The pull request SHALL NOT name a meeting in its `Refs` line: once merged, it would read as work that landed for that issue. A chain with a meeting in it SHALL NOT be merged by the run: a person looks.

#### Scenario: a meeting in a chain

- **WHEN** #5, a meeting, and #12 wait in the chain of #7, and the run of #5 stops at diagnosed
- **THEN** #12 runs, the report names #5 as a meeting that waits for a person, and the pull request names #7 and #12 only

##### Example: the route a run took

| commits of the issue on the branch | latest trusted Diagnosis | answer |
| --- | --- | --- |
| none (other commits name #55 or mention the issue) | meeting | `meeting` |
| none | bug | `other` |
| one with `(#7)` at the end of its subject | meeting | `code` |
| one with a line `Refs #8` | meeting | `code` |
| only the attachment manifest of a meeting | meeting | `meeting` |
| none | GitHub does not answer | `unknown` |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: A verify FAIL without a Blocking finding does not end the queue

A chained run can end at `needs-fix` with 0 Blocking findings and an In-scope fix that its rounds did not get done. After a chained run that ends at phase `needs-fix`, `scripts/chain-outcome.sh` SHALL read the newest verify report this account posted on the issue with `scripts/verify-gate.py`, through `close-stage.py gate`, and only a report about the commit at `HEAD`. When the report has 0 Blocking and 0 Needs decision rows, says that every requirement is addressed, has at least one In-scope fix row, and none of its rows left open is a security vulnerability, the issue SHALL be recorded as left open, and the queue SHALL go on. In every other case, a report that cannot be read and a missing answer about security vulnerabilities included, the issue SHALL be a failure.

Neither the pull request nor the final report SHALL say that every verify passed: the table of the pull request SHALL say `open` for that issue, its line about the verify gate SHALL say that the gate is not clean for every issue, and the final report SHALL name the number, the severity and the finding of every open In-scope fix row and the address of the report.

#### Scenario: an issue is left with one In-scope fix

- **GIVEN** a chain of #5 in which #6 runs and #7 waits
- **WHEN** the run of #6 ends at `needs-fix`, and its newest report has 0 Blocking rows and one MEDIUM In-scope fix, row 4
- **THEN** #7 runs, the pull request says that #6 is left open and is not merged, and the final report names row 4 of #6

##### Example: which verify FAIL lets a chain go on

| Phase of the issue | Its newest verify report | The chain |
| --- | --- | --- |
| `needs-fix` | 0 Blocking, one In-scope fix, MEDIUM or LOW | goes on, and the row is named |
| `needs-fix` | 0 Blocking, one In-scope fix that is a security vulnerability, or nobody said whether it is | ends |
| `needs-fix` | one Blocking row and one In-scope fix | ends |
| `needs-fix` | one In-scope fix and one Needs decision row | ends |
| `needs-fix` | one In-scope fix, and `1 / 2 requirements addressed` | ends |
| `needs-fix` | one In-scope fix, about another commit than `HEAD` | ends |
| `needs-fix` | the gate cannot read it, or there is none | ends |
| `implemented` | 0 Blocking, one MEDIUM In-scope fix | ends |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: A used-up Codex quota is handled once for the whole chain

The start-up probe of the cross-model seat SHALL run once, for the root. A chained run SHALL NOT probe again; it is called with `--accept-no-cross-model`, so that no verify round stops for the question. An issue that was verified without the seat SHALL NOT be merged by the close stage, as without a chain, and so neither is the chain it is in.

#### Scenario: a chain on an account without quota

- **GIVEN** a used-up quota and a run of #5 that goes on without the seat
- **WHEN** the run derives #9
- **THEN** #9 runs without a second question, and the pull request stops at verified

##### Example: an issue of a chain does not probe again

| Run | Start-up probe |
| --- | --- |
| `/idd-all #5` | yes |
| `/idd-all #5 --in-chain` | no |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: An open security vulnerability keeps the branch in the clone

After each chained run the model that runs the chain SHALL say whether one of the Blocking, In-scope fix and Needs decision rows of the newest verify report about the commit at `HEAD` is a security vulnerability, as Phase 4 of `idd-all` judges it, and SHALL hand that answer to `chain-queue.py record` as `--security-left yes`, `no` or `unknown`. On yes, and without an answer whenever `close-stage.py gate` does not say that this commit is clean, the issue SHALL be `failed`, also with 0 Blocking rows, and SHALL be recorded in the git configuration of the clone, `branch.<branch>.iddwithheld`, whatever phase the issue body says. When `scripts/chain-outcome.sh` cannot answer, `record` SHALL write the record itself. For every answer but `no`, `record` SHALL write a record for the issue before it does anything that can stop it, on the branch the state of the chain names, whatever branch is checked out and whatever the run did to its commits; it SHALL remove that one when `scripts/chain-outcome.sh` has answered. A later verify of the same issue that is clean, leaves nothing to a person and covers the commits of all its runs removes the record of that issue. Two runs without an answer are not recorded: the one of a meeting, and one that surely added nothing, which is a run of an issue that is no meeting where `HEAD` is still the commit the run began at, no commit of the branch names the issue, and the comments of the issue could be read and hold no verify report of this account.

While that record is there Phase 5 SHALL push nothing and SHALL open no pull request, also when the other issues passed. The same SHALL hold while an issue of the chain is in flight, that is its outcome was never recorded, and while the state of the chain cannot be read, until a person who checked the commits says that they may be published. A clean verify of the root SHALL NOT remove the record of another issue. The final report SHALL name the issue, SHALL say that a security vulnerability is open or not ruled out, and SHALL say that the branch is only in this clone and how a person goes on. The commits stay on the branch.

#### Scenario: a security vulnerability is left

- **GIVEN** a chain of #5 in which #6 runs and #12 waits
- **WHEN** the run of #6 ends at `needs-fix` with 0 Blocking rows and one In-scope fix
- **THEN** #12 runs, and the branch is published, only when the row says so

##### Example: which rows keep the branch in the clone

| Is the open row a security vulnerability | #6 | Phase 5 |
| --- | --- | --- |
| no | open | pushes the branch and opens the pull request |
| yes | failed | pushes nothing and opens none |
| nobody said | failed | pushes nothing and opens none |

##### Example: which runs without an answer keep the branch in the clone

| Phase in the issue body | What the run left | Recorded |
| --- | --- | --- |
| `needs-fix`, `implemented`, `verified` or none | a report about `HEAD` that is not clean | yes |
| `implemented` | a report about another commit | yes |
| `implemented` | a new commit and no report | yes |
| `diagnosed` | no commit and no report | no |
| `diagnosed` | no commit and no report, and GitHub does not answer | yes |
| `diagnosed` | no commit, and a report that is not clean | yes |
| `implemented` | no new commit and no report, and the branch has a commit of the issue | yes |
| `verified` | a report about `HEAD` that is clean | no |
| any | `chain-outcome.sh` does not run | yes |

#### Scenario: the answer about security cannot be lost

- **GIVEN** a chain of #7 in which #21 ran
- **WHEN** its run ended as the row says
- **THEN** Phase 5 publishes only when the row says so

##### Example: when the branch stays in the clone

| How the run of #21 ended | The answer | Published |
| --- | --- | --- |
| it rewrote the branch | yes, or unknown | no |
| `record` was called with another branch checked out, and stopped | yes, or unknown | no |
| its outcome was never recorded | none | no |
| verified, with a clean report about `HEAD` | unknown | yes |
| verified, with a clean report about `HEAD` | no | yes |
| the state of the chain is damaged | none | no |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->


---
### Requirement: A chained issue counts as verified only when the gate says so

`scripts/chain-outcome.sh` SHALL take the phase of an issue from the one `## Current Status` section of its body, from the text right below that heading, as `scripts/lib/current_status_splice.py` reads it. A body with no such section, with two of them, or without exactly one phase there has no phase. The phase alone SHALL NOT make an issue verified: `close-stage.py gate` SHALL also say that the commit at `HEAD` is clean. Otherwise the issue SHALL be handled as one that did not end at `verified`.

#### Scenario: the issue body says verified and the commit is not

- **GIVEN** a chained run of #6 that ended
- **WHEN** its issue body and its newest verify report are as in the row
- **THEN** #6 counts as verified only when both say so

##### Example: when a chained issue counts as verified

| Issue body | Newest verify report | #6 |
| --- | --- | --- |
| Current Status: `verified` | PASS about `HEAD` | verified |
| Current Status: `verified`; another phase in the original text | PASS about `HEAD` | verified |
| Current Status: `verified` | PASS about another commit | failed |
| Current Status: `verified` | none | failed |
| Current Status: `needs-fix`; the original text says `verified` | PASS about `HEAD` | failed |
| two Current Status sections, one in a code block, or none | PASS about `HEAD` | failed |
| Current Status: `implemented` | PASS about `HEAD` | failed |

<!-- @trace
source: idd-457-chain-into-idd-all
updated: 2027-01-01
code:
  - plugins/issue-driven-dev/scripts/chain-queue.py
  - plugins/issue-driven-dev/scripts/lib/chainstate.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/chain-outcome.sh
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/scripts/keep-commits.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->
