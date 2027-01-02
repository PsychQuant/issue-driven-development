## MODIFIED Requirements

### Requirement: Rest mode is selected by a closed list of argument forms

`scripts/rest-queue.py args -- <argv>` SHALL classify an `/idd-all` invocation as `rest`, `other` or `refuse` and print one JSON line with the key `mode` (and `reason` for `refuse`). It SHALL exit 0 for `rest` and `other`, and 1 for `refuse`.

Flags are `--pr`, `--no-pr`, `--review`, `--in-chain`, `--no-chain` (#457), `--keep-branch` (#644), `--accept-no-cross-model` (#629), `--cwd <path>`, `--cwd=<path>`, `--stop <mode>` and `--stop=<mode>` (#595). The value of `--cwd` and of `--stop` is never a positional argument, whatever it looks like; whether a `--stop` value is a mode is decided by Step 0.2 of `idd-all`, not here. Every other argument that does not begin with `--` is a positional argument. A flag the single-issue pipeline reads SHALL be a flag here as well: the classification runs first, and a flag it refuses never reaches the step that reads it. The classification is this closed list, first match wins:

1. An argument that begins with `--` and is not a flag, `--cwd` or `--stop` without a value, or a positional argument that is empty or holds only white space → `refuse`.
2. Two or more positional arguments of which at least one is exactly `rest` → `refuse`.
3. No positional argument, or exactly one positional argument that is exactly `rest`: `refuse` when `--in-chain` is present, otherwise `rest`.
4. Exactly one positional argument that is exactly `last` → `refuse`, with a reason that names `rest`. `last` is the word the request for this mode first used; it is not a mode and SHALL NOT be read as the description of a new issue.
5. Anything else → `other`.

`idd-all` SHALL run this classification before any other step. On `rest` it SHALL NOT ask which issue to run. On `refuse` it SHALL print the reason and the usage and do nothing else. On `other` its behaviour is unchanged.

#### Scenario: no positional argument starts rest mode

- **WHEN** `/idd-all` is invoked with no argument, or with flags only
- **THEN** the classification is `rest` and no question about which issue to run is asked

#### Scenario: a mistyped flag does not start a run

- **WHEN** `/idd-all` is invoked with an argument that begins with `--` and is not one of the flags
- **THEN** the classification is `refuse` and nothing runs

#### Scenario: the word last does not open an issue

- **WHEN** `/idd-all` is invoked with the single argument `last`
- **THEN** the classification is `refuse` and the reason tells the user to use `rest` or no argument

##### Example: argument forms

| argv | mode | Notes |
| ---- | ---- | ----- |
| (empty) | rest | no positional argument |
| `rest` | rest | the reserved word alone |
| `--pr` | rest | flags only |
| `--review --cwd /tmp/x` | rest | flags only, `--cwd` consumes its value |
| `rest --no-pr` | rest | reserved word with a flag |
| `rest #12` | refuse | `rest` with another positional argument |
| `#12 rest` | refuse | order does not matter |
| `--in-chain` | refuse | chain-internal flag without an issue |
| `rest --in-chain` | refuse | chain-internal flag without an issue |
| `rest --no-chain` | rest | rest mode never chains; the flag changes nothing |
| `#12 --no-chain` | other | one issue, without its chain |
| `--reveiw` | refuse | unknown flag |
| `--cwd` | refuse | flag without its value |
| an empty argument | refuse | nothing to classify |
| an argument of two spaces | refuse | white space only |
| `last` | refuse | not a mode; the reason names `rest` |
| `last --pr` | refuse | the same with a flag |
| `#12` | other | one issue |
| `#12 #13` | other | explicit batch |
| `Rest` | other | the reserved word is case-sensitive |
| `rest in peace` given as one argument | other | not exactly `rest` |
| `last call for papers` given as one argument | other | not exactly `last` |
| `#12 --in-chain` | other | chain call with an issue |
| `#12 --keep-branch` | other | one issue, keeping its branch after the merge |
| `--accept-no-cross-model` | rest | flags only: go on without the cross-model reviewer |
| `#12 --stop early` | other | one issue with a stop mode; `early` is the value of `--stop` |
| `--stop exhaustive-all` | rest | flags only, `--stop` consumes its value |
| `--stop=early rest` | rest | the reserved word with a stop mode |
| `--stop rest` | rest | `rest` is the value of `--stop`, not a positional argument |
| `--stop` | refuse | flag without its value |
| `#12 --stop --review` | refuse | `--stop` is followed by a flag, not by a value |

### Requirement: Open pull requests are handled before the issues

A rest run SHALL handle the open pull requests of the repository before it begins an issue that has none (#940). It SHALL NOT have a merge of its own: `next` hands a pull request it may take over out as the one issue that pull request declares, in a directory of its own like every other issue, with `pr` (its number) and `resume_branch` (its branch) beside `next`, also when that issue is in flight. `idd-all` then runs the pipeline of that issue on that branch from the verify step: it brings the branch up to the default branch, verifies, fixes findings on the branch and verifies again within the limits of any run, pushes the branch and refreshes the text of the pull request, and the close stage merges it, with every guardrail it has for any other issue and the ones below, or stops. `idd-all` SHALL NOT diagnose or implement such an issue; before the verify step it SHALL run `rest-queue.py recheck` for it, as before the implementation of any other issue.

Which pull requests a run takes over SHALL be decided by `rest-queue.py`, in ascending order of their numbers. It takes one over only when all of these hold; the list is closed:

1. The run is on the PR path. The branch of the pull request is in this repository, its base is the default branch, and no other open pull request from this repository has that branch as its base.
2. It is not a draft, and the account that runs the session opened it. A pull request of any other account is for a person, also when that account can write: the close stage does not merge it. No account and no team is asked for a review, nobody but this account is assigned, and it has no label, whoever set it.
3. Neither its title nor its text leaves the merge to a person (the next two paragraphs).
4. Its text declares exactly one issue (the declared layer of `scripts/lib/issuerefs.py`), no line of it declares one with a closing keyword, and its branch is that issue's own by the rule the push goes by (`is_own` of `scripts/lib/branchname.py`): `idd/<N>`, or `idd/<N>-` with nothing or with letters, digits, `.`, `_` and `-` after it. `idd/<N>-` alone is the name an earlier version gave to an issue whose title has no English letter or digit (#935).
5. That issue is open and its class is `candidate` or `verified`: an issue with a pull request that was not merged stands at verified for that reason.
6. The checks of the close stage of who touched the pull request, of the authors of the issue, of the confirmed intent and of the premise (`scripts/lib/intent.py`) pass now, in the same functions: no person reviewed the pull request, commented on it or changed it. A review by a bot that asks for changes, and was not dismissed, holds it back too; every other review or comment of a bot does not.
7. Nobody said or changed anything about the issue that the pull request may not know: since the pull request was opened, or since the newest trusted Diagnosis when that is older, no other account but a bot commented on it, edited a comment or the text, or changed its title, its labels or its state; no comment of another account was deleted since then, or since the earliest trusted Diagnosis still on the issue, as in the close stage; and this account posted or edited no comment on it other than those the pipeline posts by itself (a Diagnosis, an Implementation Plan or Implementation Complete, the tasks of its change, a verify report or the pointer to one, a CI gate record, the dashboard, the follow-up table). A comment of `idd-comment`, one that opens with a heading that begins with `## Diagnosis`, the note that a plan was aborted (`## Plan Aborted`) and the change an earlier run left open (`## Open change`) hold what a person decided, so each counts only from the opening of the pull request on. A person may use the same account; a comment of theirs in the form of one of the pipeline's, and their edit of the text of the issue or of the pull request, cannot be told from the skills' own.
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

- **GIVEN** the step of Phase 5 that writes the line about the verify gate, and the lines of its earlier versions, and of `idd-implement`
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
