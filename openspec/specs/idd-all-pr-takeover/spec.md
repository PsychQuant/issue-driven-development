# idd-all-pr-takeover Specification

## Purpose

`/idd-all` can go on with a pull request that is open already, when a person names it (#996): it brings the branch up to the default branch, verifies and repairs there, and the close stage merges it and closes its issue. This capability says which pull requests can be taken over, what the run does with the branch, and what still stops the merge. The pull requests a rest run finds by itself are in capability `idd-all-rest`.

## Requirements

### Requirement: A number that is a pull request is taken over

GitHub gives issues and pull requests their numbers from one series. When `/idd-all` is called with a number, `idd-all` SHALL ask `scripts/pr-takeover.py` in Step 0.4, after the check of the place, which of the two it is, and SHALL NOT decide it itself. A rest run, a run without a number and the single runs of a batch do not ask; a batch asks once, before it is split.

When the one number of the call is a pull request, the run SHALL go on with that pull request if it can be taken over (the next requirement), and SHALL stop otherwise. In such a run the issue is the one the pull request is for, the branch is that of the pull request, and path and interaction are those of `--pr`. `--pr 34`, `--pr #34`, `#34 --pr`, `#34`, `34` and the address of the pull request SHALL mean the same. `idd-all` SHALL print one line that names the pull request, the issue and the branch, and every line the helper notes to be read first.

When no number of the call is a pull request, the call SHALL mean what it meant before, `--pr` with an issue number included.

A call that names a pull request and another number or other words, or that carries `--no-pr` or `--in-chain` with it, SHALL be refused: the issue is read from the pull request and is not given. So SHALL an address that names another repository than the one the run works on.

#### Scenario: the spellings of the call

- **WHEN** `/idd-all` is called with a number
- **THEN** GitHub decides whether it is an issue or a pull request, and every spelling of the same number is read alike

##### Example: 34 is a pull request and 7 is an issue

| the call | answer |
| --- | --- |
| `--pr 34`, `--pr #34`, `#34`, `#34 --pr` | takes over #34 |
| `34 --review --keep-branch --stop early --cwd 35` | takes over #34 |
| the address of pull request 34, with or without `/files` | takes over #34 |
| `#7`, `7`, `#7 --pr`, `--pr #7`, `--pr 7`, `#7 --no-pr`, `#7 #8` | as before |
| `#7 --pr 34`, `#34 #7`, `#34 #35`, `rest #34` | refused: give only the number of the pull request |
| `#34 --no-pr`, `#34 --in-chain` | refused, naming the flag |
| the address of a pull request of another repository | refused, naming that repository |

<!-- @trace
source: idd-996-take-over-an-open-pull-request
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/pr-takeover.py
  - plugins/issue-driven-dev/scripts/lib/takepr.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/catch-up.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/pr-takeover.md
tests:
  - plugins/issue-driven-dev/scripts/tests/pr-takeover/test.sh
-->

---
### Requirement: Which pull requests can be taken over

`scripts/pr-takeover.py` SHALL let a run take a pull request over only when all of these hold. The list is closed, and everything in it that the close stage asks as well is asked with the function of the close stage, before a verify is spent:

1. It is open, this account opened it, its branch is in this repository, and its base is the default branch. Any branch name is taken that is a plain branch name and not the default branch.
2. Its text declares exactly one issue (the declared layer of `scripts/lib/issuerefs.py`), and that issue is open. Neither its title, nor a branch name of the form `idd/<N>`, nor a commit (on a `Refs` line, or in the parentheses at the end of its subject) names another issue.
3. GitHub says of every commit it would bring in that this account or `claude`, the account a Claude Code cloud session commits as, is its author, and one of these or GitHub itself (`web-flow`) its committer. Anyone who can push can write that author, so it SHALL NOT count without rule 1: this account opened the pull request.
4. It has no label, nobody is asked for a review, nobody but this account is assigned, and its title does not say that it waits (the closed list of capability `idd-all-rest`).
5. No person commented on it, reviewed it or changed it, and no bot asks for changes in a review. A comment of this account counts as well, the report of `/idd-verify --pr` included.
6. Nothing that can be seen now would stop the close stage: the rules of `refused_before` in `close-stage.py` (every commit names the issue, no close keyword, no change of the CI, no workflow that publishes on a push to the default branch, no merge queue, and nothing `pr-check` asks a person about).
7. No record says that its head commit failed its CI.
8. The existing-work check, asked without this pull request and its branch, finds no other pull request of the issue, open or merged, and no other branch of it, and no limit keeps it from saying so.
9. The branch on `origin` is at the commit GitHub names as its head, and a local branch of the same name holds no commit that the pull request does not have. A run of that issue may write in the clone (`close-stage.py place`).

A pull request that a person names is held to the rules of a rest run but for these four relaxations, and no others: the name of its branch; the commits of a cloud session; the words of its text that leave the merge to a person; and a conflict with the default branch. A draft is taken over as well, and is not merged.

When one of them does not hold, the run SHALL stop in Step 0.4 with the reason and with what a person can do. When something that decides it cannot be read, the run SHALL stop too and say that it could not be read: it SHALL NOT take the pull request over, and SHALL NOT give another reason. In both cases no branch, no commit and no run state is made, and nothing on GitHub is changed.

A comment that another account wrote on the issue after the pull request was opened SHALL NOT stop the takeover; the helper SHALL name it, to be read before the work goes on.

A Claude Code cloud session has no GraphQL. There the people on the pull request SHALL be read over REST (its comments, its reviews, and who labelled, renamed, closed, reopened or turned it to a draft), and the helper SHALL say that the edits of the text are not seen. The check of `origin` SHALL be that of the publish gate there, which knows the git proxy of the session. The merge queue is not asked about there, because such a run never merges.

#### Scenario: what a named pull request may be

- **WHEN** the rules hold, or only one of the four relaxations is needed
- **THEN** the pull request is taken over

##### Example: branches, accounts and text

| pull request 34, for #7 | answer |
| --- | --- |
| from `idd/7-export`, `idd/7`, `batch/x`, `claude/session-abc` or `release_1.2` | taken over, on that branch |
| its commits are by `claude` | taken over |
| a commit was made on the web site | taken over |
| its text says `ready to merge` | taken over |
| a bot commented, and reviewed without asking for changes | taken over |
| its text also mentions #8, not in a line that declares it | taken over |
| it is a draft | taken over, and it says so |
| it conflicts with the default branch, or GitHub does not know yet | taken over, and it says which |
| another account wrote on #7 after it was opened | taken over; that comment is named |
| #7 has no Implementation Complete | taken over; it says that `/idd-close` will ask |

#### Scenario: what is refused

- **WHEN** one of the rules does not hold
- **THEN** the run stops in Step 0.4 with that reason and with what a person can do, and nothing was made

##### Example: one reason each

| pull request 34 | the reason names |
| --- | --- |
| closed | that it is not open any more |
| from a fork, or its repository is gone | that it does not come from this repository |
| its base is `batch/y` | that branch |
| opened by another account, asks for a review, assigned to another account | that account |
| a label; a title with `WIP` | the label; the title |
| it declares no issue, two issues, a closed issue, or a pull request | which |
| its title, its branch `idd/8-x`, or a commit names #8 | #8 |
| a commit by a third account, or one GitHub knows no account for | that account, or that none is known |
| a comment by another person or by this account; a review by another person; a bot that asks for changes | who |
| a close keyword in its text or in a commit; an account mentioned in its text | which |
| a commit that does not name #7 | that commit |
| it changes a workflow; the default branch has a merge queue | which |
| its head failed the CI gate before | that it failed |
| another open pull request, a merged one, or another branch of #7 | that one |
| the local branch of the same name has a commit it lacks | how many, and how to push them |
| its branch moved while it was looked at | the two commits |
| the clone holds the record of a rest run of #7, and is not the folder that run made | that the folder is not one to work on #7 in |

#### Scenario: a read that fails

- **WHEN** GitHub or `origin` does not answer one of the questions
- **THEN** the run stops and says what could not be read, and does not take the pull request over

##### Example: each of them

- **GIVEN** pull request 34, against which nothing speaks
- **WHEN** the number, the repository, the pull request, its issue, the people on it, its commits, the comments of the issue, the list of pull requests, or `origin` cannot be read, one at a time
- **THEN** the answer is `unread` each time, with what failed

#### Scenario: a cloud session looks over REST

- **WHEN** a Claude Code cloud session is called with the number of a pull request
- **THEN** it is judged by the same rules over REST, and no GraphQL is asked

##### Example: what it reads, and what it cannot

- **GIVEN** pull request 34 from `claude/x`, in a cloud session
- **WHEN** nothing speaks against it
- **THEN** it is taken over, and a note says that the edits of its text were not looked at
- **AND** a comment or a review by a person, a review of a bot that asks for changes, and a title that another person changed each refuse it
- **AND** when its comments, its reviews or its events cannot be read, the answer is `unread`
- **AND** `origin` is taken when it is the git proxy of the session for this repository, and for no other one

<!-- @trace
source: idd-996-take-over-an-open-pull-request
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/pr-takeover.py
  - plugins/issue-driven-dev/scripts/lib/takepr.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/catch-up.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/pr-takeover.md
tests:
  - plugins/issue-driven-dev/scripts/tests/pr-takeover/test.sh
-->

---
### Requirement: The branch of a pull request that was taken over is the run's

`close-stage.py init --take-pr <P>` SHALL look at the pull request again before it records the run: it is open and held back by nothing of rule 1 and rule 4 of the requirement "Which pull requests can be taken over", it is for the issue of the run, the clone is on its branch, that branch is not the default branch, and the branch in the clone holds its head commit. Then the run state SHALL hold the pull request, its branch and that commit. Otherwise `init` SHALL exit 3 and record nothing. `--take-pr` is for the PR path, in no chain and in no rest run; any other combination is a usage error (64). A run that is to take a pull request over and has no such record SHALL stop there.

From then on that branch is a branch of the run (capability `idd-pr-hitl-modes`, requirement "The branch name of an issue is made and judged in one place"): the run commits and pushes there, makes no branch of its own, and never rewrites a commit or pushes with force.

The implementation is in the pull request already, so the run SHALL skip Phase 3 and go on with Phase 4. It SHALL verify at least once itself: no report from before the takeover counts.

Before the push of Phase 5 `idd-all` SHALL ask `close-stage.py taken-pr`. When the run took a pull request over, that command SHALL let the push go on only when the pull request is as it was: still open and held back by nothing of rules 1, 4 and 5, its branch on `origin`, and at a commit that the branch in the clone holds. Otherwise, and when it cannot be read or the run state cannot be read, it SHALL exit 3 with the reason; Phase 5 SHALL then stop, leave the text of the pull request as it is and open no other one. Nothing is pushed either, except in a cloud session, where the commits are kept on that branch as after any other stop (capability `cloud-session-runtime`): they would be lost with the container. For a run that took none over the command SHALL print nothing and ask GitHub nothing.

Phase 5 SHALL update that pull request and SHALL NOT open one. Its title SHALL stay, and so SHALL its text: only the section `idd-all` writes itself, between its two marks, is added or replaced, as in rest mode (capability `idd-all-rest`).

#### Scenario: init records the takeover

- **WHEN** the pull request changed between Step 0.4 and Step 0.7, or `--take-pr` is given where it does not belong
- **THEN** `init` records nothing, and the run stops

##### Example: what it does not record

| `init --take-pr 34` on `batch/x` for #7 | exit |
| --- | --- |
| it was closed meanwhile; it is by another account; it comes from another branch; it is for #8 | 3 |
| someone pushed to it since | 3 |
| it cannot be read | 3 |
| its branch is the default branch | 3 |
| on the direct-commit path, in a chain, or `--take-pr x` | 64 |
| a draft, or its text leaves the merge to a person | 0, recorded |

#### Scenario: the pull request is looked at before the push

- **WHEN** a person closed the pull request, or someone else pushed to it, while the run worked
- **THEN** the run stops before its push, and no other pull request is opened

##### Example: what stops it

| pull request 34 before the push | `taken-pr` |
| --- | --- |
| as it was | prints 34, exit 0 |
| closed; another base; a label; a comment by a person | exit 3, with the reason |
| it cannot be read | exit 3 |
| the run works on another branch than the one it took over | exit 3 |
| someone else pushed to it; its branch was deleted | exit 3, with the reason |

#### Scenario: the whole run of a named pull request

- **WHEN** the blocks of `skills/idd-all/SKILL.md` are run one after another for `--pr 34`
- **THEN** the work ends on the branch of pull request 34, and that is the only pull request there is

##### Example: from the call to the push

- **GIVEN** pull request 34 for #7 from `batch/x` (or from `claude/x` in a cloud session), and a commit that landed on the default branch since
- **WHEN** the blocks from Step 0.1 to Phase 5 are run, with one commit for a finding in between
- **THEN** the run is that of #7, on `batch/x`, and no branch was made; the default branch was merged into it; the branch on `origin` is at the new commit, and the old one is still part of it
- **AND** pull request 34 has the title and the text it had, with the verify result once, between its two marks
- **AND** when a person closes it before Phase 5, the run stops there and no other pull request is opened; nothing is pushed, and in a cloud session the commits are kept on `claude/x`
- **AND** the same steps for `#7` take nothing over

<!-- @trace
source: idd-996-take-over-an-open-pull-request
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/pr-takeover.py
  - plugins/issue-driven-dev/scripts/lib/takepr.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/catch-up.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/pr-takeover.md
tests:
  - plugins/issue-driven-dev/scripts/tests/pr-takeover/test.sh
-->

---
### Requirement: A conflict is resolved on the branch without rewriting it

When the default branch conflicts with the branch of a pull request that was taken over, `idd-all` SHALL resolve the conflict on that branch before the verify round. `catch-up.sh --keep-conflict yes` SHALL leave the merge half made and name the files; without the option it takes the merge back, as before.

`idd-all` SHALL resolve each file so that what both sides meant is kept, and SHALL finish the merge with a merge commit whose subject names the issue: no rebase, no amend, no push with force, so every commit that was there stays. Then the CI gate and the verify round follow, as after a merge without a conflict.

When what the two sides meant contradicts each other, or it cannot be told which one is right, `idd-all` SHALL take the merge back with `git merge --abort`, leave the branch as it was, and end with what a person has to decide.

#### Scenario: the pull request and the default branch changed the same line

- **WHEN** `catch-up.sh` runs on the branch of a pull request that was taken over, and both sides changed one line
- **THEN** with `--keep-conflict yes` the merge is left to be resolved, and no commit is rewritten

##### Example: resolved, and given up

| the call | the branch |
| --- | --- |
| without `--keep-conflict yes` | as it was; the line says `conflict` |
| with it | the merge is half made, nothing is committed, and the line says `conflict-kept` and names the file |
| with it, then the file resolved and committed | a merge commit on the old head, with the default branch as its second parent; it is pushed without force |
| with it, then `git merge --abort` | as it was, and so are the files |
| with it, on another branch | passed over; no merge is begun |

<!-- @trace
source: idd-996-take-over-an-open-pull-request
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/pr-takeover.py
  - plugins/issue-driven-dev/scripts/lib/takepr.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/catch-up.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/pr-takeover.md
tests:
  - plugins/issue-driven-dev/scripts/tests/pr-takeover/test.sh
-->

---
### Requirement: The close stage merges only the pull request that was taken over

The close stage of a run that took a pull request over SHALL make every check it makes for any other run on the PR path, and SHALL merge only when that pull request is the one open pull request from its branch into the default branch.

When it begins, and again right before the merge, it SHALL ask the rules 1 to 5 and 7 of the requirement "Which pull requests can be taken over" again, and the questions of `pr-check`. A draft SHALL NOT be merged, and SHALL NOT be turned to ready. A head commit that failed its CI SHALL be run again only when a person asks for it (`--retry yes`).

What was said on the issue before the run began does not stop the merge: it was there when the person named the pull request. What another account says or changes there afterwards does, as for any run.

After the merge the branch SHALL be deleted only when its name is one of the issue (capability `idd-pr-hitl-modes`, requirement "The close stage deletes the run's merged branch").

#### Scenario: what the close stage asks of it

- **WHEN** the close stage runs for a pull request that was taken over, with a clean verify of its head
- **THEN** it is merged when nothing speaks against it, and otherwise stays as it is, with the reason

##### Example: merged, and each reason not to

| pull request 9, taken over for #7 | the close stage |
| --- | --- |
| nothing against it, from `batch/x` | merges it; the branch is kept |
| from `idd/7-x` | merges it; the branch is deleted |
| its commits are by `claude` | merges it |
| its text says `ready to merge` | merges it |
| a commit by a third account | stops |
| a draft; a label; a title with `WIP`; a review is asked for | stops |
| its text names #8 now, or #7 and #8 | stops |
| a comment by this account; a review by another person; a bot that asks for changes | stops |
| a person closed it; another pull request is open from its branch | stops, and merges no other one |
| someone else pushed to it | stops |
| a commit that does not name #7 | stops |
| the newest verify report is from before the takeover | stops |
| its CI fails | stops; again only with `--retry yes` |

<!-- @trace
source: idd-996-take-over-an-open-pull-request
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/pr-takeover.py
  - plugins/issue-driven-dev/scripts/lib/takepr.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/catch-up.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/pr-takeover.md
tests:
  - plugins/issue-driven-dev/scripts/tests/pr-takeover/test.sh
-->

---
### Requirement: A taken-over pull request ends in a written state

The report of a run that took a pull request over SHALL begin, after its first line, with one of these three states, and no others: `State: merged and closed`; `State: waiting for <what>`, when nothing is left for a person to decide (CI that still runs, `--review`, a cloud session that stops at verified); or `State: needs the maintainer: <what to decide>` for every other stop.

`references/pr-takeover.md` SHALL hold the steps of such a run, the rules in words, how a conflict is resolved and the three states; `skills/idd-all/SKILL.md` refers to it.

No executable check: the report is text that the model which ran the steps writes, and no script composes or reads it.

#### Scenario: a run that stops

- **WHEN** the run stops at a draft, at a conflict it could not resolve, or at a finding that stays open
- **THEN** the report says `State: needs the maintainer: ` and what there is to decide

<!-- @trace
source: idd-996-take-over-an-open-pull-request
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/pr-takeover.py
  - plugins/issue-driven-dev/scripts/lib/takepr.py
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/catch-up.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/pr-takeover.md
tests:
  - plugins/issue-driven-dev/scripts/tests/pr-takeover/test.sh
-->
