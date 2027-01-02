# idd-all-rest Specification

## Purpose

`/idd-all` invoked without an issue runs every open issue of the repository that is ready (a candidate) through the single-issue pipeline, one at a time, all on one path (PR by default). This capability defines which invocations select that mode, how open issues are classified and ordered, how a run records what it tried, when a run stops as a whole, and what it reports.

## Requirements

### Requirement: Rest mode is selected by a closed list of argument forms

`scripts/rest-queue.py args -- <argv>` SHALL classify an `/idd-all` invocation as `rest`, `other` or `refuse` and print one JSON line with the key `mode` (and `reason` for `refuse`). It SHALL exit 0 for `rest` and `other`, and 1 for `refuse`.

Flags are `--pr`, `--no-pr`, `--review`, `--in-chain`, `--keep-branch` (#644), `--accept-no-cross-model` (#629), `--cwd <path>`, `--cwd=<path>`, `--stop <mode>` and `--stop=<mode>` (#595). The value of `--cwd` and of `--stop` is never a positional argument, whatever it looks like; whether a `--stop` value is a mode is decided by Step 0.2 of `idd-all`, not here. Every other argument that does not begin with `--` is a positional argument. A flag the single-issue pipeline reads SHALL be a flag here as well: the classification runs first, and a flag it refuses never reaches the step that reads it. The classification is this closed list, first match wins:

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

---
### Requirement: Every open issue falls into exactly one class

`rest-queue.py` SHALL put every open issue of the repository into exactly one of eleven classes by this ordered table, first match wins:

1. `outsider` — the account that opened the issue, the last editor of its body, the author of any of its comments, or an account that released the issue last has no write access to the repository, or one of these accounts cannot be read. A comment by a bot account does not count, as in the close stage, and neither does a release by one.
2. `tracker` — the issue is a tracker by the one rule of the `north-star-tracker` capability: it carries the label `north-star` or `epic`, or the first `Phase` line that GitHub's rendering of its body shows outside code blocks has the value `tracking`.
3. `unreadable` — the body of the issue has text and GitHub returns no rendering of it that this helper can read.
4. `needs-person` — the issue body shows at least one open clarity row.
5. `parked` — the actionability gate puts the issue in its `parked` group.
6. `blocked` — the actionability gate puts the issue in its `blocked` group, or the issue waits for an issue it depends on (requirement "An issue waits for the issues it depends on").
7. `meeting` — the latest trusted Diagnosis records the type `meeting`.
8. `verified` — the first `Phase` line that GitHub's rendering of the body shows outside code blocks has the value `verified`.
9. `editor-unknown` — the open issues were read over REST, and it cannot be told who edited the body last (requirement "Where GraphQL is blocked the open issues are read over REST"). Over GraphQL no issue is in this class.
10. `dependencies-unread` — what the issue depends on could not be read (requirement "An issue waits for the issues it depends on").
11. `candidate` — every other issue.

Only `candidate` issues are run. The table SHALL be held as ordered data, and the classification SHALL be a pure function of these inputs: author has write access, last editor has write access, every commenter has write access, every account that released the issue last has write access, tracker (by label or by the `Phase` line), body rendering readable, open clarity row present, gate group (`actionable`, `parked`, `blocked`, `undiagnosed`), waits for an open issue, Diagnosis type is `meeting`, phase is `verified`, editor of the body not known, dependencies unread. The dependencies SHALL be read only for an issue that no other input, or only the editor of the body, holds back; for the others both inputs about them are false. `editor-unknown` and `dependencies-unread` SHALL be listed only when an issue is in them.

The input "last editor has write access" SHALL be true when the body was never edited (GitHub reports neither a last editor nor a time of a last edit), true when GitHub names the last editor and that account has write access, and false in every other case: a body that was edited by an account GitHub does not return is treated as edited by an account without write access.

An issue is released by one of four events, and this list is closed: the label `parking-lot` is taken off it, the label `epic` is taken off it, the label `north-star` is taken off it, or the issue is reopened. No other event counts because it resembles one of them: a label that is put on, another label that is taken off, a title that is changed and an issue that is closed are not releases. GitHub lets an account with the triage role, which has no write access, do each of the four. The input "every account that released the issue last has write access" SHALL be true when, for each of the four kinds, the issue has no such event or the newest one was set off by a bot account or by an account with write access; the newest event is the one with the latest time, and the name of a label is compared without regard to letter case. Only the newest event of a kind counts, whether or not the label is on the issue now. The input SHALL be false in every other case, and in each of these: GitHub has more label removals and reopenings of the issue than the read returned; an event of the read cannot be read (GitHub returns it as nothing) or names no label; an event of the four kinds has no time, so that it cannot be put in order; the newest event of a kind has no account. An older event of a kind without an account does not count once a newer one of that kind has an account. Such an issue is `outsider`, and the other issues are classified as usual. A person with write access makes the issue a candidate again by doing the release once more: putting the label back and taking it off, or closing and reopening the issue.

The label removals and the reopenings SHALL be read with the one query of the open issues (requirement "The open issues are read completely or not at all"), not by a further read per issue.

The four inputs about accounts SHALL be decided without reading the rendering of the body, so that an issue that holds text from an account without write access is `outsider` whatever its body renders to. For an issue whose body rendering is not readable, the inputs "open clarity row present" and "phase is `verified`" SHALL be false, and the input "tracker" SHALL be decided by the label alone.

An issue that an earlier run left at the phase `verified` is listed and not run: it stopped at the last point where a person decides, and it continues when a person names it. Running such issues again is not part of this capability.

The judgements SHALL come from the existing implementations: open clarity rows from `scripts/lib/intent.py`, the gate group and the Diagnosis type from `scripts/lib/actionability.sh`, write access from `scripts/lib/ghread.py`, the latest trusted Diagnosis from `scripts/lib/ghread.py`, and the accounts that released an issue last from `scripts/lib/intent.py`, which reads a timeline event as the close stage reads it (one selection of an event for the query, one reading of its account), and what a tracker is from `scripts/lib/tracker.py`. `rest-queue.py` SHALL NOT contain a second implementation of any of them.

#### Scenario: an issue opened by an account without write access is never run

- **WHEN** an open issue was opened by an account without write access and would otherwise be a candidate
- **THEN** its class is `outsider` and it is not in the run order

#### Scenario: a comment by an account without write access keeps an issue out of the run

- **WHEN** an open issue by a maintainer carries a comment by an account without write access, and would otherwise be a candidate
- **THEN** its class is `outsider`, also when that comment is older than the comments the first read returned

#### Scenario: an issue released by an account without write access is never run

- **WHEN** the label `parking-lot` was last taken off an open issue by an account without write access, and the issue would otherwise be a candidate
- **THEN** its class is `outsider` and it is not in the run order

#### Scenario: an issue with an unanswered clarity question waits for a person

- **WHEN** an open issue by a maintainer shows a clarity row whose status is `surfaced`
- **THEN** its class is `needs-person` and it is not in the run order

#### Scenario: an issue edited by an account that cannot be read is never run

- **WHEN** the body of an open issue by a maintainer was edited and GitHub does not return the account that edited it
- **THEN** its class is `outsider` and it is not in the run order

#### Scenario: the Epic of a bundle in a repository without the epic label is not run

- **WHEN** an open issue by a maintainer carries no label and its body starts with the line `**Phase**: tracking`
- **THEN** its class is `tracker` and it is not in the run order

#### Scenario: an issue an earlier run verified is listed, not run

- **WHEN** the body of an open issue by a maintainer shows the phase `verified`, and none of the rules above it holds
- **THEN** its class is `verified` and it is not in the run order

##### Example: class precedence

| author writes | editor writes | commenters write | releasers write | tracker | readable | open clarity row | gate group | meeting | verified | class |
| ------------- | ------------- | ---------------- | --------------- | ------- | -------- | ---------------- | ---------- | ------- | -------- | ----- |
| no | yes | yes | yes | no | yes | no | actionable | no | no | outsider |
| yes | no | yes | yes | no | yes | no | actionable | no | no | outsider |
| yes | yes | no | yes | no | yes | no | actionable | no | no | outsider |
| yes | yes | yes | no | no | yes | no | actionable | no | no | outsider |
| yes | yes | yes | no | no | yes | no | undiagnosed | no | no | outsider |
| yes | yes | yes | no | yes | yes | yes | parked | no | yes | outsider |
| no | yes | yes | yes | yes | yes | yes | parked | no | yes | outsider |
| no | yes | yes | yes | no | no | no | actionable | no | no | outsider |
| yes | yes | yes | yes | yes | yes | yes | blocked | no | no | tracker |
| yes | yes | yes | yes | yes | no | no | actionable | no | no | tracker |
| yes | yes | yes | yes | no | no | no | actionable | no | no | unreadable |
| yes | yes | yes | yes | no | no | no | blocked | yes | no | unreadable |
| yes | yes | yes | yes | no | yes | yes | blocked | no | yes | needs-person |
| yes | yes | yes | yes | no | yes | no | parked | yes | yes | parked |
| yes | yes | yes | yes | no | yes | no | blocked | no | yes | blocked |
| yes | yes | yes | yes | no | yes | no | actionable | yes | yes | meeting |
| yes | yes | yes | yes | no | yes | no | actionable | no | yes | verified |
| yes | yes | yes | yes | no | yes | no | actionable | no | no | candidate |
| yes | yes | yes | yes | no | yes | no | undiagnosed | no | no | candidate |

In each row above the editor of the body is known, the issue waits for no issue, and its dependencies could be read.

##### Example: where a dependency decides

The accounts of every row have write access, the body can be read, and its editor is known.

| tracker | open clarity row | gate group | waits for an open issue | meeting | verified | dependencies unread | class |
| ------- | ---------------- | ---------- | ----------------------- | ------- | -------- | ------------------- | ----- |
| no | no | actionable | yes | no | no | no | blocked |
| no | no | undiagnosed | yes | no | yes | yes | blocked |
| no | no | actionable | no | no | no | yes | dependencies-unread |
| no | no | actionable | no | no | yes | yes | verified |
| no | yes | actionable | yes | no | no | yes | needs-person |
| yes | no | actionable | yes | no | no | yes | tracker |

##### Example: edited by an account that cannot be read

- **GIVEN** three open issues opened by an account with write access: #5 was never edited, #6 was edited by an account with write access, and #7 was edited and GitHub returns no account for the editor
- **WHEN** the list is produced
- **THEN** #5 and #6 are candidates and #7 has the class `outsider`

##### Example: the account that released an issue

Accounts: `me` has write access, `outsider` has the triage role and no write access, `helper-bot` is a bot account. Every issue was opened by `me`, has no comment and would otherwise be a candidate.

| the label removals and reopenings of the issue, oldest first | class |
| --- | --- |
| none | candidate |
| `parking-lot` taken off by `outsider` | outsider |
| `epic` taken off by `outsider` | outsider |
| `north-star` taken off by `outsider` | outsider |
| `Epic` taken off by `outsider` | outsider |
| reopened by `outsider` | outsider |
| `parking-lot` taken off by `me` | candidate |
| reopened by `me` | candidate |
| `bug` taken off by `outsider` | candidate |
| `bug` taken off by an account GitHub does not return | candidate |
| `parking-lot` taken off by `outsider`, then by `me` | candidate |
| `parking-lot` taken off by `me`, then by `outsider` | outsider |
| `epic` taken off by `me`, `bug` taken off by `outsider`, reopened by `outsider`, then by `me` | candidate |
| `parking-lot` taken off by `helper-bot` | candidate |
| reopened by an account GitHub does not return | outsider |
| reopened by `me`; GitHub says the issue has 150 such events and returns this one | outsider |
| reopened by an account GitHub does not return, then by `me` | candidate |
| reopened by `me`, and one more event that GitHub returns as nothing | outsider |

- **GIVEN** one open issue per row
- **WHEN** `rest-queue.py list --repo o/r --json` runs
- **THEN** it exits 0, every issue has the class of its row, the permission of `helper-bot` was not asked for, and GitHub was asked one query for the open issues and no further question about an event
- **AND** the issue with an event GitHub returns as nothing is `outsider` and the other issues have the classes of their rows
- **AND** when the answer for one issue lacks the count of its events, or lacks its events, the command exits 3 and prints no list


<!-- @trace
source: idd-571-who-released-the-issue
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/scripts/lib/intent.py
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/tables_check.py
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/scenario.py
-->

<!-- @trace
source: idd-357-epic-is-a-tracker
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/issue-last.py
  - plugins/issue-driven-dev/scripts/tracker-check.py
  - plugins/issue-driven-dev/references/milestone-first-tracking.md
  - plugins/issue-driven-dev/references/issue-last.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/bundle-flags.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-list/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/tracker.py
  - plugins/issue-driven-dev/references/north-star-tracker.md
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/fixtures/body-tracking.md
  - plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/bundle-epic-create/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-last/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/fixtures/body-tracking.html
-->

---
### Requirement: Candidates run diagnosed first and then by issue number

The run order SHALL contain exactly the `candidate` issues. Candidates whose gate group is `actionable` SHALL come before candidates whose gate group is `undiagnosed`, and within each of the two groups the order SHALL be ascending issue number. The `### Conflict Class` of a Diagnosis SHALL NOT influence the order.

#### Scenario: diagnosed issues are run before undiagnosed ones

- **WHEN** the candidates are a mix of diagnosed and undiagnosed issues
- **THEN** every diagnosed candidate precedes every undiagnosed candidate

##### Example: four candidates in run order

- **GIVEN** candidates #9 (undiagnosed), #12 (actionable), #3 (undiagnosed) and #20 (actionable)
- **WHEN** the list is produced
- **THEN** the run order is 12, 20, 3, 9

---
### Requirement: The open issues are read completely or not at all

`rest-queue.py` SHALL read all open issues with one paginated GraphQL query, and in a cloud session, where GraphQL is blocked, over REST (requirement "Where GraphQL is blocked the open issues are read over REST"). For an issue that has more comments than the query returned, it SHALL read all comments of that issue before choosing its latest trusted Diagnosis; when that second read returns fewer comments than the query said the issue has, the read has failed. When any page fails, a response lacks an expected field, a permission read fails for a reason other than the account not being found, or an `actionability.sh` function reports misuse, the command SHALL exit with code 3, print one reason line on stderr, and SHALL NOT print a list on stdout.

An issue whose body has text for which GitHub returns no rendering this helper can read is not a failed read, and neither is an issue whose rendering this helper fails to read for any other reason. The command SHALL give that issue the class `unreadable`, or `outsider` when the issue holds text from an account without write access, and SHALL classify and order every other issue as usual. An issue whose label removals and reopenings were not all returned by the query, or hold an event that cannot be read, is not a failed read either: it has the class `outsider` (requirement "Every open issue falls into exactly one class"). An answer in which an issue has no list of these events, or no count of them, lacks an expected field.

The counts of the dependencies of the open issues SHALL be read with one further REST list of the open issues, and only when an issue is left that nothing else holds back. When that list cannot be read, the command SHALL fail as for a failed page. When the dependencies of one issue cannot be read, only that issue is held back.

#### Scenario: a failed page fails the whole command

- **WHEN** the second page of the query fails
- **THEN** the command exits non-zero and prints no list

#### Scenario: one issue without a rendering does not hide the others

- **WHEN** one open issue has a body that GitHub renders as nothing
- **THEN** the command exits 0 and the run order holds the other candidates

##### Example: second page fails

- **GIVEN** a repository whose open issues span two pages, and the request for the second page exits 1
- **WHEN** `rest-queue.py list --repo o/r --json` runs
- **THEN** the exit code is not 0 and stdout is empty

##### Example: Diagnosis older than the last 100 comments

- **GIVEN** issue #7 with 130 comments, where the only trusted `## Diagnosis` comment is the 5th comment and its Complexity is `Simple`
- **WHEN** the list is produced
- **THEN** issue #7 has gate group `actionable`, not `undiagnosed`

##### Example: a body GitHub renders as nothing

- **GIVEN** open issues #5 (a plain candidate), #6 whose body is one HTML comment and whose rendering is the empty string, opened by an account with write access, and #7 with the same body, opened by an account without write access
- **WHEN** `rest-queue.py list --repo o/r --json` runs
- **THEN** the exit code is 0, #6 has the class `unreadable`, #7 has the class `outsider`, and the run order is 5

##### Example: fewer comments than the issue has

- **GIVEN** one open issue #5 for which the query reports 130 comments and returns the newest 100, and a second read of its comments that returns one comment
- **WHEN** `rest-queue.py list --json` runs
- **THEN** it does not exit 0, prints no list on stdout, and its reason line says that the comments of #5 could not be read completely


<!-- @trace
source: idd-571-who-released-the-issue
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/scripts/lib/intent.py
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/tables_check.py
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/scenario.py
-->

---
### Requirement: Each issue is attempted at most once per run

While the open pull requests of the repository were not all looked at, `rest-queue.py next` SHALL hand out the issue of a pull request this run takes over, and no other issue (requirement "Open pull requests are handled before the issues"). After that it SHALL re-read the open issues and hand out the first issue of the run order that this run has not handed out before, recording it in the run state as in flight at that moment. When no such issue exists it SHALL print `done`. While an issue is in flight and has no recorded outcome, `next` SHALL hand out that same issue again with `in_flight` true and SHALL NOT hand out another one. With it, `next` SHALL print the directory of that issue as `dir`, and as `branch` the branch that is checked out in that directory when it is a branch of that issue (`idd/<N>` or `idd/<N>-…`), or `null` otherwise. With every issue it hands out, in flight or not, `next` SHALL print the path of the run as `path`; for an issue in flight on the direct-commit path it SHALL also print `ahead` and `resume` (requirement "A rest run takes one path for all its issues").

An issue opened after the run started SHALL be handed out by a later `next` when it is a candidate.

`next` does not look at what the working tree at `--cwd` holds: the issue runs in a directory of its own (requirement "Each issue of a rest run runs in a directory of its own").

Apart from the issues it hands out for their pull requests, rest mode does not take over work that exists. Before it hands out any other candidate, `next` SHALL ask four things, in this order, and SHALL hand the issue out only when none of them finds work. This list is closed.

1. A local branch of that issue in the repository at `--cwd` (`idd/<N>` or `idd/<N>-…`): the reason is `existing work: local branch <name>`.
2. A commit of that issue on another local branch below `idd/` in that repository, which the default branch does not have: the reason is `existing work: local branch <name> has a commit of it (<abbreviated commit>)` and names the default branch. A commit is the work of issue `N` in these two cases only: its subject ends in `(#N)` (one or more such groups at the end count, each with one number or several), or a line of its message outside a code fence starts with `Refs` and holds `#N` by the rule of `scripts/lib/issuerefs.py`. The default branch is `origin`'s as of the last fetch in that repository, or the local one when there is none; with neither, no commit is compared, and `start` says so.
3. A directory at the place of that issue's directory that this run did not record for it: the reason is `existing work: directory <path>`, followed by the statement that rest mode removes no directory and that a person is to look at it and delete it.
4. The existing-work check of the single-issue pipeline (`scripts/check-existing-work.sh`), the only implementation of that question. `next` SHALL hand the issue out only when the verdict is `clear`. For `resume` and `blocked` the reason is `existing work: ` followed by the reason the check gave. For every other answer (the verdict `unknown`, a check that failed, an answer that cannot be read) the reason is `existing work: could not be determined` followed by what the check said: a lookup that was not completed does not show that there is no work.

In each of these cases `next` SHALL record the issue as stopped with that reason and go on to the following candidate. When git cannot be asked, `next` SHALL exit with code 3.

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

<!-- @trace
source: idd-857-shared-branch-commits
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
-->

---
### Requirement: The outcome of an issue is read from GitHub

`rest-queue.py record --issue N` SHALL read the state of issue N from GitHub. It SHALL record the outcome `closed` when the issue is closed, and `stopped` otherwise. In both cases it SHALL keep the reason it was given: an issue that someone closed while its run reported a stop is closed, and the report still says what its run reported. An issue recorded as `stopped` without a reason gets the reason `no reason given`. The reason is given as `--reason TEXT` or, with `--reason-stdin`, on standard input; `stop` takes the same two forms. Giving both forms is a usage error. It SHALL accept only the issue that is in flight: for any other issue number it SHALL exit 1 and leave the run state unchanged.

#### Scenario: a claimed close is not trusted

- **WHEN** `record` is called for the in-flight issue and GitHub reports the issue as open
- **THEN** the recorded outcome is `stopped`, whatever the caller believes

##### Example: outcomes by issue state

| issue state on GitHub | --reason | recorded outcome | recorded reason |
| --------------------- | -------- | ---------------- | --------------- |
| CLOSED | (none) | closed | (empty) |
| CLOSED | `Stopped: /idd-close did not finish` | closed | `Stopped: /idd-close did not finish` |
| OPEN | `verify gate: not_clean` | stopped | `verify gate: not_clean` |
| OPEN | (none) | stopped | `no reason given` |

##### Example: a reason on standard input is taken as it is

- **GIVEN** a run in which #5 is in flight and open on GitHub
- **WHEN** `record --issue 5 --reason-stdin` runs with the standard input ``it's `whoami` and $(touch made-by-the-reason)``
- **THEN** the recorded reason is that text, and no file `made-by-the-reason` exists

---
### Requirement: A stopped issue does not stop the run and a stopped run hands out nothing

An issue recorded as `stopped` SHALL NOT by itself end the run: the following `next` hands out the next issue. What the issue left is in its directory or on GitHub. `rest-queue.py stop` with a reason SHALL mark the whole run as stopped; every later `next` of that run SHALL print the stop reason and hand out nothing. `stop` SHALL drop a leading `rest-queue: ` from the reason: a reason line copied from this helper's own output then keeps its end, where the number of the paths it did not name stands.

`idd-all` SHALL call `stop` in two cases only, and this list is closed: a `next` or a `record` of a run that exists exits with code 3 (GitHub, `gh` authentication or a helper could not be read, the run state could not be written, or the directory of an issue could not be made); or a `here` exits with code 1 because the current directory is not the directory of the issue (the shell does not keep its directory between commands, requirement "Each issue of a rest run runs in a directory of its own"). When `stop` itself exits with a code other than 0, `idd-all` SHALL go on to `report`. Apart from that `here`, exit codes 1 and 2 of `rest-queue.py` mean the call itself was wrong and are corrected, not treated as a stop; a `here` that exits 1 for another reason, or a `where` that exits 1, stops the issue (requirement "idd-all runs rest mode as a loop over the single-issue pipeline"). A `next` or `record` that exits 1 because no rest run is at the `--cwd` the run was started in means that the run has ended or was replaced: `idd-all` SHALL end the invocation without `stop` and without `report`. An interruption by the user leaves the run state in place.

When the `start` that would begin a run exits with code 3, no run exists and there is nothing to stop or to report; a `start` that refuses the path of the invocation is one of these. `idd-all` SHALL relay the reason line that `start` printed and end, and SHALL NOT call `stop` or `report`. The same holds when that `start` would have resumed an earlier run: the state of the earlier run is left as it is, so that a later `start` resumes it.

When `report` itself exits with a code other than 0, `idd-all` SHALL relay what `report` printed together with its reason line and end. It SHALL NOT call `stop` or `report` again.

#### Scenario: one failing issue does not end the run

- **WHEN** the first issue of a run is recorded as stopped
- **THEN** the next `next` hands out the second issue

#### Scenario: a failed start leaves no run behind

- **WHEN** `start` cannot read the open issues and no run state existed before
- **THEN** `start` exits 3, no run state file exists, and `stop` exits 1

#### Scenario: a failed start leaves an earlier run as it was

- **WHEN** `start` cannot read the open issues and the working tree holds the state of an unfinished run
- **THEN** `start` exits 3, the state file is unchanged, and a later `start` resumes that run

##### Example: stop ends the run

- **GIVEN** a run with candidates #5 and #9, where #5 was recorded as stopped
- **WHEN** `stop --reason "default branch could not be fast-forwarded"` is called and then `next`
- **THEN** `next` prints `{"next": null, "stopped": "default branch could not be fast-forwarded"}` and #9 is not handed out

##### Example: the skill reports a failed start directly

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the part of the rest section about stopping the whole run is read
- **THEN** one line of it names the `start` that exits with code 3 before a run exists, and that line says to tell the user the reason and to call neither `stop` nor `report`

##### Example: the skill ends when the report itself fails

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the part of the rest section about stopping the whole run is read
- **THEN** one line of it names the `report` that exits with code 1 or 3, and that line says to pass on what was printed and to call neither `stop` nor `report` again

##### Example: the skill goes on to the report when stop fails

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the part of the rest section about stopping the whole run is read
- **THEN** one row names `next` and `record` exiting with code 3, and that row says to call `stop` with the reason line and, when `stop` itself fails, to go on to the end of the run

##### Example: a reason copied from the helper keeps its end

- **GIVEN** a run with candidate #5, and a reason line of this helper that is as long as its limit for a reason and ends with `and 2 more)`
- **WHEN** `stop` is given `rest-queue: ` followed by that line, and then `next` and `report` run
- **THEN** the stop reason that `next` prints and the one in the report both end with `and 2 more)`

---
### Requirement: Start prints the list and resumes an unfinished run

`rest-queue.py start --path P [--requested-path Q] --review yes|no` SHALL print the number of open issues, the issue numbers of every class, and the run order, before any issue is handed out. It SHALL print issue numbers only, no issue titles. The run order it prints SHALL hold only the candidates that have neither a local branch in the repository at `--cwd` (`idd/<N>` or `idd/<N>-…`), nor a commit on another local `idd/` branch there (as `next` reads them), nor a directory at the place of their directory. The candidates that have one SHALL be printed on a line of their own, which says that they are recorded as existing work when their turn comes, and names the branch of each one that is there because of a commit. `start` SHALL also say that a candidate with a pull request or a branch on GitHub is recorded as existing work when its turn comes. Every reason and every time it prints from the run state SHALL be on one line, without control characters and no longer than the helper's limit for a reason, whatever the state file holds. A path it prints from the run state is printed as it is, neither shortened nor with its white space folded; a state that holds a path with a character that cannot be printed as it is, is not a state this helper can use.

`--cwd` SHALL be the top of its repository. `start` SHALL exit with code 3 before it writes anything, the state folder included, when the real path of `--cwd` is not the real path of the top of the repository that holds it, and its reason line SHALL name that top. It SHALL also exit with code 3, writing nothing, when the path of that top has a character that cannot be printed as it is (a control character, or a byte that is not UTF-8): the report names directories by their paths, and a path that cannot be shown exactly cannot be looked at and deleted. `next` SHALL refuse such a `--cwd` in the same way. The state of a run is then always where the directories of its issues show it: `R/.claude/worktrees/rest-<N>` belongs to the run whose state is below `R`.

`P` is the path that `idd-all` resolved for this invocation, `PR` or `direct-commit`, and `Q` the path that was asked for (requirement "A rest run takes one path for all its issues"). When `P` is neither, `start` SHALL exit with code 3 and write nothing. `P` as `direct-commit` without `Q` is a wrong call (code 2). When `Q` is not `P`, nobody chose `P`: `start` SHALL exit with code 3, write nothing, and print a reason line that names both paths and what to do: give `start` the path that was asked for, or give the command with `--no-pr`, in place of `--pr` when the command has it, and the other flags kept, when the issues are to be pushed to the default branch. The reason line SHALL NOT hold a complete `/idd-all` command line: a command copied from it would lose the flags of the invocation. A new run SHALL read the default branch of the repository from GitHub and store it in the run state together with the path; `next` makes every directory on that branch. A new run SHALL also store the URL of `origin` of the repository at `--cwd`, as git reports it there (`git remote get-url --all origin`), and SHALL exit with code 3 and begin no run when git reports none or more than one, or when a fetch or push URL of that `origin` does not name the repository given as `--repo` (`github.com/<owner>/<name>`, letter case aside, with or without `.git`: the same check, in one function, as the one the close stage makes before a merge; under the test suite an absolute local path stands for a URL of github.com when its last two names are `<owner>/<name>`): `next` makes every directory from that URL, whatever `origin` of that repository says later. A resumed run keeps the default branch and the URL it stored.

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

##### Example: a run on a path nobody asked for is refused

- **GIVEN** a working tree without a run state
- **WHEN** `start --path direct-commit --requested-path PR --review no` runs
- **THEN** it exits 3, its reason line names both paths, says that `--no-pr` takes the place of `--pr`, and holds no `/idd-all` followed by a flag, and no run state file exists; without `--requested-path` it exits 2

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


<!-- @trace
source: idd-857-shared-branch-commits
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
-->

---
### Requirement: Report lists what happened and ends the run

`rest-queue.py report --token K` SHALL be given the token of the run (requirement "The commands of one rest run do not overlap"). It SHALL print one report with: the open pull requests, in a part of their own before the issues (next paragraph); the issues recorded as closed; the issues recorded as stopped, each with its reason; the `needs-person` issues, each with the complete text of every open clarity row, one line per row and not shortened; the issues of every other class that was not run; and the stop reason of the run when there is one. It SHALL then delete the run state, and only after its whole output was written and flushed: when the output cannot be written (a closed standard output, a full disk, a reader that went away), `report` SHALL exit with code 3, keep the run state, and say so on standard error when it can. When the open issues cannot be re-read, for whatever reason, it SHALL still print the recorded attempts, say that the list could not be read, and delete the run state.

The part about the open pull requests SHALL hold each one the run took over, with its number, its issue and what became of it (the issue is closed, with the reason its run reported if any; stopped, with the reason; or handed out without a result), the paths and the open questions under it as for an issue; and each one that was left for a person, with the reason. When the run ended before every open pull request was looked at, it SHALL say that, after those that were left until then, if any. The number of pull requests taken over and the number of issues attempted SHALL be printed apart. The report of a run that began before rest mode looked at open pull requests (requirement "Open pull requests are handled before the issues") has no such part.

An issue that this run handed out SHALL appear once: with its pull request, under closed, under stopped or as handed out without a result. The line that heads each of these last three parts SHALL say how many issues it holds and name no issue; each issue is named on a line of its own under it, followed by the lines that belong to it. It SHALL NOT appear in the list of issues waiting for a person or in the line of a class that was not run. When such an issue is `needs-person` at the time of the report, the report SHALL print its open questions under the entry of that issue, also when the issue was recorded as closed and reopened since. The report prints no text of an issue of any other class.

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

<!-- @trace
source: idd-583-fix2
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/lib/reststate.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/references/close-stage-rerun.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
-->

---
### Requirement: All open clarity rows are available from one implementation

`scripts/lib/intent.py` SHALL provide `open_clarity_rows(issue)`, which returns the text of every open clarity row the issue body shows: the rows of rendered tables in document order, followed by the rows GitHub did not render as a table. `open_clarity_row(issue)` SHALL return the first element of that list, or `None` when the list is empty, so that the close stage keeps its behaviour.

#### Scenario: the close stage sees the same first row as before

- **WHEN** an issue body shows several open clarity rows
- **THEN** `open_clarity_row` returns the first of the rows that `open_clarity_rows` returns

##### Example: two open rows and one resolved row

- **GIVEN** a body whose clarity table has three rows with the statuses `surfaced`, `resolved @ 2026-11-10T05:36:57Z (reason: answered)` and `deferred`
- **WHEN** `open_clarity_rows` is called
- **THEN** it returns two texts, the first for the `surfaced` row and the second for the `deferred` row, and `open_clarity_row` returns the first

---
### Requirement: idd-all runs rest mode as a loop over the single-issue pipeline

In rest mode `idd-all` SHALL first run, once, the steps of the single-issue pipeline that check the repository, the flags and the dependencies, and SHALL resolve the path. In doing so it SHALL NOT write the unattended marker and SHALL NOT create a branch. When the configuration asks for a question about the path (`pr_policy: ask`), rest mode SHALL ask once which of the two paths the whole run takes, `PR` or `direct-commit`, as a question of the run (capability `run-questions`): without an answer it is `PR`, and it SHALL call no `start` when the user wants neither. The whole rest run has one question list and waits once, not once for each issue.

It SHALL then call `rest-queue.py start` with the path it resolved, the path that was asked for, and the review flag of the invocation, and with the top of the repository that holds the directory it resolved as `--cwd` (the directory the run is started in). It SHALL keep the token that `start` printed where it survives a context compaction (the task list of the run). When `start` exits with code 3, `idd-all` SHALL relay the reason line and end. When `start` exits with code 4, an unfinished run is in the working tree and a session may be running it: `idd-all` SHALL tell the user what `start` printed and end. It SHALL call `start --take-over` only when the user asks, in this conversation, for that run to be taken over: the helper cannot tell whether another session still runs it, and neither can the model. A token that is lost (not in the task list and not remembered) is told to the user, and the invocation ends.

It SHALL then repeat: `next`; change the shell's directory, in a command of its own, to the directory that `rest-queue.py where` prints, taking it from the output of `where` and not writing the path into the command, and use that directory as the working directory of the issue; `here` for that directory, that issue and the token of the run, in a separate command;  run the single-issue pipeline for the issue, with the path that `next` printed and the interaction `unattended`, which are not resolved again for a later issue, and with the review flag that `next` printed, which decides both what is recorded for the close stage and whether the issue fixes in-scope findings and enters the close stage at all; change the shell's directory back to the directory the run was started in; `record` with the stop reason the single-issue report printed, if any. It SHALL leave the loop when `next` prints `done` or a stop reason, and SHALL then call `rest-queue.py report` and relay its output. Every `rest-queue.py` command other than `here` is given the directory the run was started in as `--cwd`; `here` and the single-issue pipeline are given the directory of the issue. Every command of the run other than `start` is given the token of the run, and so are `close-stage.py init` and `close-stage.py run` for an issue of the run (requirement "A rest run keeps its review flag"). When the skill has the model write a path into a command (the directory the run was started in, after the shell lost it), it SHALL put the path in single quotes and write a single quote in it as `'\''`.

The shell is in the directory of the issue while its pipeline runs, so that every step that goes by the shell's directory (the attachments an issue's diagnosis downloads, the routing log, the Spectra CLI, the check whether a run is unattended) works in that directory. The skill SHALL say that the sub-skills are still given `--cwd`: the reviewers of the verify step do not share the shell. When `here` exits with code 1, `idd-all` SHALL NOT run the pipeline of that issue in that directory, and SHALL NOT write or clear anything in it, the unattended marker included: a directory that `here` does not accept may be another session's. When the reason of that code 1 is the current directory, `idd-all` SHALL stop the whole run (requirement "Each issue of a rest run runs in a directory of its own"): the skill's table of the ways a whole run stops SHALL hold a row for it, which says to call `stop` with that reason and to end the run. Every outcome of `here` the skill names leads to one action, and this list is closed: 0 goes on; 1 because of the current directory stops the whole run; 1 for any other reason records the issue as stopped with the reason `here` printed; 4 ends the invocation. When a command of `rest-queue.py`, `close-stage.py init` or `close-stage.py reset` exits with code 4 (the token is not the one of the run: another session has taken the run over; the lock of the run is held; or `start` found an unfinished run), or `close-stage.py run` stops because its token is not the run's or it was given none, `idd-all` SHALL end the invocation (requirement "The commands of one rest run do not overlap"): it SHALL NOT call `record`, `stop`, `report` or `next` again, SHALL NOT do the clean-up of the issue (its run state, its result, its unattended marker), and SHALL NOT call `start --take-over`. Every `close-stage.py reset` of an issue of the run SHALL be given the token of the run. A run hands out one issue at a time, so a `next` of the session that was displaced would print the same issue again. The skill SHALL say that a token a command refused is not a lost token. `idd-all` SHALL run `here` the same way before the step that pushes the branch and opens the pull request and before the step that reports and cleans up, as before the steps that diagnose, implement and verify the issue, and once more in the directory of the issue at the start of the step that records it; that step SHALL clear the unattended marker of the directory only when this `here` exited 0.

A take-over that comes after the merge call of the close stage returned does not undo the merge, and does not stop the session that made it from closing the issue: `idd-all` SHALL NOT run `here` between the close stage and `/idd-close`. The merge was made with the token of the run while the close stage held its lock; closing records what the merge did, and an issue whose change is merged is not left open because the run changed hands. When that session stopped before it closed the issue, the session that took the run over closes it (#668): when `run` answers it merged with `claim` `other`, `idd-all` SHALL run `close-stage.py settle-merge` with the token of the run once, and closes the issue when that answers `closes` true. When it answers anything else, the report SHALL say what it answered (not settled, the claim not written, the issue closed already) and SHALL NOT say that the session that stopped closes the issue. It gets there by either way the skill resumes the issue: from the close stage, or from the block of Step 0.7 (below). That session ends its invocation at its next command of the run (the `here` before Phase 6). The session that took the run over finds the issue in flight, and `record` reads from GitHub whether it is closed.

The step of the single-issue pipeline that resolves the path SHALL say, where it stands in the skill, that a rest run does not run it again for an issue and which values it uses instead. Wherever the skill says that a later `/idd-all` resumes an unfinished run, it SHALL say that the command is to carry the same flags. The text of the pull request an issue of a rest run opens SHALL follow the review flag `next` printed for that issue, not a value recorded earlier.

In rest mode, a block of Step 0.7 that exits with a code other than 0 SHALL NOT let the issue go on. The code is that of the whole block, not of its first `init`: after an `init` that exits with code 3 the block settles what an earlier close stage left (next paragraph). On 10 `idd-all` goes on to the close; on 4 it ends the invocation; on any other code it records the issue as stopped with the last line the block printed (a single-issue run goes on and its close stage stays at verified, except after code 3, see the next paragraph; a rest run does not, because the reason may be that the run is no longer this session's). An `init` or a `reset` that exits with code 4 SHALL end the invocation in a run that names the issue too: there it means that a rest run that has not ended made this directory for the issue, and the issue is that run's (requirement "A rest run keeps its review flag"). `idd-all` SHALL decide this by the exit code, and not by the shell variables of rest mode: a shell that lost its variables loses them together, and in the directory that a rest run that has not ended made for the issue, `init` looks at the place and the token before its other options and gives code 4 when it is not given the token of that run, whatever its other options are (when the lock file of that run cannot be opened, the decision who may write is read without it: code 4 when it refuses, so that the invocation ends as it does when the lock is held; code 3 when it does not, which is the session that holds the run, or a directory the run there did not hand out; it writes nothing in either case). The block of Step 0.7 SHALL stop with an error when `CWD` is empty, as it does when the issue number is. A lost `REST_ROOT` is not taken back from the path of `CWD` (#670): Step 0.7 then runs `init` without a rest root and without a token, and the exit code says whether the directory is held. While the rest run that made the directory has not ended, that `init` exits 4 and the invocation ends (a run that has written nothing for 24 hours or more and was neither reported nor replaced has not ended here, and an `init` that gives the token and the rest root of such a run exits 64: the run no longer counts as having the issue in flight); once that run has ended (with its report, or because a new `start` replaced it), that `init` goes on, as it does for a run that names the issue in a directory a run left (see the last paragraph of this requirement), except while a command of the new run holds its lock beyond the wait: that `init` then exits 4 and writes nothing. Before it writes or clears the unattended marker (Step 0.5) or fetches anything at `CWD`, `idd-all` SHALL run `close-stage.py place --cwd CWD --issue N` (with `--rest-token` in rest mode) for an issue it already knows, and SHALL end the invocation when it exits 4: nothing of a run that names an issue is written in the directory that a rest run that has not ended made for that issue, the marker included.

An `init` that exits with code 3 can have kept the run and the result of an earlier call: in a run that names the issue, the close stage would then merge and clean up by the flags of that call; in a rest run, the merge of a session that stopped would be closed by nobody (#668). In both, Step 0.7 SHALL then run `close-stage.py settle-merge` (with `--merged-branch` and the value of this call, and in rest mode with the token of the run) and go by its answer: `none` or `not-merged`, it runs `init` again with the arguments of this call; `merged`, no phase of this run goes on and it continues where the close stage answers merged; code 4, the invocation ends; anything else, it stops, runs nothing more and keeps everything (a rest run records the issue as stopped with that line). When the `init` that follows the settling does not exit with code 0, the block SHALL stop: a run that was told to settle first goes on only with a record of its own. In a run that names the issue, when the first `init` exits with another code than 0, 3 and 4 and the record of an earlier run is still there after the `reset` that follows, the run SHALL stop as well. When that `reset` exits with code 4, the invocation ends.

In rest mode the clean-up of an issue is one command: `close-stage.py reset --rest-token K --finish yes`, which removes the run of the issue, its result, the gate's answer file (#603) and the unattended marker, all while it holds the lock of the run after it checked the token under it (requirement "A rest run keeps its review flag"). `idd-all` SHALL use it, and nothing else, for the clean-up of Phase 6, for the clean-up of an abort and in the step that records the issue; it SHALL NOT clear the marker or remove the gate's answer file of an issue of a rest run in any other way. A `reset` that exits with code 4 ends the invocation, and then nothing of the issue is removed. A `reset` of the step that records the issue that exits with code 3 (the lock file cannot be opened, the marker cannot be cleared) SHALL NOT end the invocation: `idd-all` records the issue, gives the line `reset` printed as its reason, and the marker may be left in the directory, which rest does not remove anyway. The issue that Phase 2 finds to be a meeting is cleaned up the same way: the report of a meeting does not clear the marker of an issue of a rest run. A single-issue run cleans up as before.

`rest-queue.py where` exits with code 1 when the directory of the issue in flight is not there or not bound to the issue (requirement "Each issue of a rest run runs in a directory of its own"): `idd-all` SHALL then run no step of the pipeline of the issue, remove nothing, and record the issue as stopped with the reason `where` printed.

The step of the single-issue pipeline that creates the issue's branch SHALL check out in the way that does not overwrite a file git ignores (`git checkout --no-overwrite-ignore`), whether it creates the branch from `origin/<default>` or takes up a branch on the remote: `origin` can track a path that git ignores in this working tree, and a plain checkout writes over that file without a word. When a file is in the way, that step stops the issue and says so. This holds for every `/idd-all` run on the PR path, not only for rest mode.

The skill SHALL say that a rest run does not work in the working tree it was started in, and that a person or another session may go on working there while the run goes. No text of the plugin SHALL describe a step between two issues in the working tree a run was started in: no commit, stash, exclude line, checkout or branch deletion there.

A reason that `idd-all` passes to `record` or to `stop` is text from outside (a line of a report, a line this helper printed, with file names and git's words in it). `idd-all` SHALL pass it on standard input, not as a shell argument. The commands in the skill that do so SHALL work when they are run exactly as they are written there, indentation included.

When `next` prints a pull request with the issue (`pr` and `resume_branch`), `idd-all` SHALL run the pipeline of that issue from its verify step, on that branch (requirement "Open pull requests are handled before the issues"). Apart from these issues, in rest mode `idd-all` SHALL NOT take over work that already exists. `next` asks the existing-work check before it hands an issue out (requirement "Each issue is attempted at most once per run"). The check of the single-issue pipeline runs once more in the directory of the issue; when it returns anything but `clear` there, `idd-all` SHALL create no branch, leave the pull request untouched, ask no question, and record the issue with a reason that begins with `existing work: ` and holds the outcome the check printed and the next step for a person.

When `next` prints `in_flight` true, `idd-all` SHALL continue that issue in the `dir` it printed. When the issue already has its Phase 6 result, it goes straight to `record`. When `next` prints `branch` as `null`, the issue had not reached its own branch: `idd-all` SHALL start it again from the step that resolves the issue, the existing-work check included. Otherwise it SHALL continue the interrupted phase and SHALL NOT run the existing-work check of that issue again: the branch and the pull request the check would find are this run's own. When the interrupted phase is the close stage, `idd-all` SHALL run `close-stage.py run` again, which finds a merge of this run that already happened (requirement "A rest run keeps its review flag"), and then close the issue as after a merge. On the direct-commit path it SHALL go by `resume`, which `next` prints, and not by `branch`: `start` begins again at the step that resolves the issue, `phase` continues the interrupted phase in the same directory on the commits that were not pushed, and `close-stage` runs `close-stage.py run` again.

A run that was interrupted is resumed by taking it over: `start --take-over` with the flags of the run. Where the skill tells a person how a run is resumed, it SHALL say that the flags are to be the same and that a `start` without `--take-over` refuses while the run is unfinished.

The unattended marker of an issue is in the directory of that issue. Before `idd-all` leaves that directory to record the issue, it SHALL clean the issue up there with the `reset --finish yes` above, whether or not the pipeline of the issue reached its own clean-up, when the `here` of that step exited 0. It SHALL NOT clear a marker in the directory the run was started in: another session may work there.

`idd-all` SHALL run `close-stage.py place` before the unattended marker in every run, without `--issue` when the issue is not known yet (a run from scratch). When `close-stage.py run` answers merged with `closes` false, `idd-all` SHALL NOT run `/idd-close` or delete the branch. When it stops with the status `merge-unconfirmed`, `idd-all` SHALL run it once more after a minute, and then report the reason; the clean-up keeps the result.

In rest mode on the PR path, `idd-all` SHALL push the branch of an issue (Phase 5) with `close-stage.py push --cwd D --repo O/R --issue N --branch B --rest-token K`, which holds the lock of the run, decides by the one decision (the token, the hand-out and its binding), checks every fetch and push URL of origin against the repository, and only then runs `git push`, all in one command: a change made to the clone after an earlier `here` is caught there, before the push. It exits 0 when it pushed, 4 when the decision refuses (the invocation ends) and 3 when a check or the push fails (the issue does not go on).

`close-stage.py push` SHALL push only the branch of the issue: `--branch` is a branch of the issue `N` given, by the one rule of `scripts/lib/branchname.py` (`idd/N` or `idd/N-<words>`; the bare `idd/N-` of a run that began before that rule counts too), or it exits 64; it pushes `refs/heads/B:refs/heads/B` with `--no-follow-tags`, and no other ref. Given `--base`, `--pr-title-file` and `--pr-body-file` (all three, or it exits 64), it also writes the pull request of the branch in the same command, holding the same lock: the open pull request of this account from the branch is given the body, or one is opened with the title and the body on the base; it prints the URL on a line `pr: <url>`. In rest mode on the PR path `idd-all` SHALL write the pull request of an issue this way; on the direct-commit path there is no branch and no pull request, and only the close stage pushes. A run that has no token of a rest run (one that names the issue) SHALL push with `git push` as in any other folder; in a folder a rest run made it first runs `close-stage.py place` without a token, and ends the invocation when that exits 4. When the close stage answers merged with `closes` false, rest mode SHALL pass to `record` what `settle-merge` then answered and what a person does next (`settle-merge` again, then `/idd-close`), and no reason when the issue is closed already.

`close-stage.py push` SHALL take the token of a rest run: without one (`none`, or the option left out) it exits 4 and pushes nothing. The token says whose directory it is; a write to the remote also needs the work to be going on (#669). Under the lock of the run, before it pushes, `push` SHALL require that the run has the issue in flight in this directory and was not stopped with `stop`; otherwise it SHALL exit with code 3, push nothing, and open or change no pull request: an issue the run recorded is finished for that run, whatever token is given. It SHALL push no submodule (`--recurse-submodules=no`), whatever the git configuration says. In a run that names the issue, Step 0.7 SHALL tell rest mode from the token and the rest root it was given, not from the path of the folder: an `init` that exits with a code other than 0, 3 and 4 there lets the run go on to a close stage that stops at verified (3: see the paragraph on Step 0.7).

On the PR path `close-stage.py init`, which records the run of a rest issue in Step 0.7, SHALL ask the same rule about the branch it is given, after the token and the path were checked: for a name that `push` would refuse it SHALL exit with code 64, write no run state, and say which names are taken. The name is refused there, before the diagnosis, and not after implement and verify.

#### Scenario: the loop ends with the report

- **WHEN** `next` prints `done`
- **THEN** `idd-all` calls `report` and starts no further issue

#### Scenario: an issue whose pull request was not taken over is listed, not resumed

- **WHEN** the run is over with the open pull requests, and the next candidate has one on its own `idd/<N>-…` branch that was left for a person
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
- **THEN** the numbered step before the `start` invocation names Step 0.2, Step 0.3, Step 0.35 and Step 0.5 and says they run once; and the line of the `start` invocation holds `--path "$PATH_AXIS"`, `--requested-path "$REQUESTED_PATH"` and `--review "$REVIEW_YN"`

##### Example: the skill continues an issue in flight

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the row of the rest section for `in_flight` true is read
- **THEN** it says to continue in the `dir` that was printed, to go to `record` when the issue has its Phase 6 result, to start again from Step 0.4 when `branch` is `null`, and otherwise to continue the interrupted phase without running Step 0.5.1 again; and it names the three values of `resume` for the direct-commit path

##### Example: the skill ends a refused run

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the row of the stop table for a `start` that exits with code 3 is read
- **THEN** it names a path that is not the one of the run it would take over among the causes, and does not name a working tree that is not clean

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

##### Example: Step 0.5 points at the rest rule

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the first paragraph under the heading of Step 0.5 is read
- **THEN** it names `## Rest mode` and says that a rest run does not resolve the path again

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

#### Scenario: the branch of an issue whose title has no slug

- **GIVEN** a rest run at `T` in which `next` handed out #5, whose title has no ASCII letter or digit
- **WHEN** Step 0.7 records the run on the branch `idd/5`, and Phase 5 pushes it
- **THEN** `init` and `push` exit 0, origin has `idd/5`, and the pull request is opened from it

##### Example: the names push and init take

| the branch checked out in the directory of #5 | `init --branch` it | `push --branch` it |
| --- | --- | --- |
| `idd/5` | 0, recorded | 0, origin has it, the pull request is opened from it |
| `idd/5-` (made before #935) | 0, recorded | 0, origin has it, the pull request is opened from it |
| `idd/5-修正`, `idd/50`, `other`, `idd/5-x.lock` | 64, nothing recorded | 64 |


<!-- @trace
source: idd-583-fix1
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: A rest run keeps its review flag

A rest run started with `--review` stops every issue at verified; a run that loses the flag merges and closes instead. The flag SHALL therefore live in the run state and reach the close stage without passing through anything a context compaction can lose.

`start` SHALL store the review flag of a new run. When it resumes a run, review is on when the stored run has it or this `start` gives it: the flag can be added to a run and cannot be dropped from it, and `start` SHALL say so when the two differ. Ending the run with `report` is the way to drop it. When `start` adds the flag to a run that has an issue in flight, it SHALL say that a close stage already running for that issue is not stopped by it: the close stage reads the flag once, when it starts. A state file that cannot be used does not lose the flag by being replaced: `start` does not replace such a file within 24 hours of its last write (requirement "Start prints the list and resumes an unfinished run").

`next` SHALL print the review flag of the run (`"review": "yes"` or `"no"`) with every issue it hands out, in flight or not. `idd-all` SHALL take the review flag of each issue from there.

The state of a rest run is below the directory the run was started in; the close stage of an issue runs in the directory of that issue. `close-stage.py init` SHALL take `--rest-root R` and `--rest-token K`, the directory the rest run was started in and the token of that run, for an issue of a rest run, and `--rest-root none --rest-token none` for any other run; both options are required, so that a value lost on the way is a usage error and not a run without its rest. With `R`, `init` SHALL refuse with a usage error, and write no run state, unless all of these hold (closed list): `--cwd`, as given and as its real path, is the place `R/.claude/worktrees/rest-<N>` of the issue `N`; the run at `R` can be read and has `N` in flight, recorded as made in that directory; and the directory is bound to the issue: its mark and its `origin` are those recorded with the issue (requirement "Each issue of a rest run runs in a directory of its own"). When all of them hold and `K` is not the token of the run, `init` SHALL exit with code 4 and write no run state; it SHALL compare the token before it refuses for the review flag, so that a session that was taken over gets code 4 whatever the review flag of the run has become. With `R`, `init` SHALL also refuse with a usage error when the path or the requested path it is given is not the path of the run at `R`, or the interaction is not the one that goes with it (`PR` unattended, `direct-commit` attended): an issue of a rest run runs on the path of its run. Before it checks any other option, `init` SHALL look at the place of `--cwd`: when `--cwd` is the directory that a rest run made for `N`, it SHALL hold the lock of that run and check the token it was given (`--rest-token`; none when that is `none` or missing) as every write of the close stage does, and SHALL exit with code 4 and write no run state when the token does not hold, with `--rest-root none` as with `R`. A usage error of its other options comes after that, so that a value lost on the way gets code 4 at that place. With `none`, `init` SHALL decide by the place of `--cwd` alone and SHALL NOT read the run of the issue that an earlier `init` recorded at `--cwd`, which it is about to replace: it SHALL refuse with a usage error, and write no run state, when `--cwd` is in the working tree of a rest run that has `N` in flight in a directory of its own, or in the directory of an issue of such a run other than the one it made for `N` (that one is refused with code 4, above). `--cwd` is in the working tree of the run at `R` when it is `R` or the top of the repository that holds it, as git names it, is `R`; and in the directory of an issue of that run when that top is `R/.claude/worktrees/rest-<M>`, whatever `M` is: a folder below either is in it too, and so is a path written with other letter case on a file system that does not tell letter case apart. `init` SHALL record `R` in the run of the issue, and no token. `run` SHALL stop without merging when that record names `R` and the run at `R` cannot be read, has ended, or does not have the issue in flight in that directory, bound to it: the review flag of the issue's rest run can no longer be read.

`run` SHALL take `--rest-token K`. When the record names `R`, `run` SHALL stop without merging when `--rest-token` is not given or `K` is not the token of the run at `R`: another session has taken the run over, and the issue is that session's. Right before it asks GitHub to merge, or pushes on the direct-commit path, `run` SHALL take the lock of the run at `R` (requirement "The commands of one rest run do not overlap") and read the run again, and SHALL stop without merging or pushing when it cannot get the lock within the wait, when `K` is no longer the token of the run, or when the run no longer has the issue in flight in that directory, bound to it. It SHALL hold the lock until the merge call or the push has returned: a `start --take-over` that comes meanwhile waits for it. `run` SHALL also stop without merging when the run at `R` was stopped (`stop`), both when it starts and when it reads the run again before the merge or the push: a stopped run hands out nothing, merges nothing more and pushes nothing more.

Every write the close stage makes to its own files at `--cwd` for an issue of a rest run SHALL be made while it holds the lock of that run, after it checked the token under that lock, so that a take-over cannot come between the check and the write. These writes are a closed list: `init` writing the run of the issue and removing the gate's answer file of an earlier one (#639); `gate` writing the round it judged into that run, removing its previous answer file and writing its answer file for the next block (`--write-answer`, #623), and `next` writing its fix answer there (the verify stop modes, #595); `run` removing the result of an earlier close stage and writing its own result; `reset` removing both, and the gate's answer file (#639). `gate` and `next` SHALL take `--rest-token K` for that: without the token of the run, `gate` records no round, leaves the previous answer file as it is, writes no answer file and is unparseable, and `next` records no fix answer and answers stop, so that the close stage merges no round a session that was taken over judged. (The fetches the close stage makes in the clone are git's writes to the clone, not to these files.) The token is checked for every issue the run made a directory for, whether it is in flight or recorded since: a session that was taken over writes nothing for its issue also after the session that holds the run recorded it, and `init` with `--rest-root none` writes nothing there either. The directory of an issue is that directory however its path is spelt: `--cwd`, or a folder above it, is compared with the place `R/.claude/worktrees/rest-<N>`, where `R` is the folder three levels above that folder, and that folder with the directory the run recorded for `N`, as folders (device and inode), so that a folder below the directory of an issue is in it, so that another letter case on a file system that does not tell letter case apart, or another path to the same folder, is the same directory and is refused the same way. For these checks a run is there as long as its state is there and can be used, however long ago it last wrote: it ends with its report, or when a new `start` replaces it (requirement "Start prints the list and resumes an unfinished run"). Its token SHALL hold for it, as it holds for the commands of `rest-queue.py` (one function of `reststate` decides that for both helpers), and a command without a token SHALL be refused in a directory it made, so that a run that has been idle for 24 hours does not have two writers. A token given for the directory of an issue whose run cannot be found there any more (it ended with its report, a new run replaced it, or its state cannot be read) is not the token of a run: the command SHALL refuse as for a token that is not the run's. Without a token the command is that of a run that names the issue (`/idd-all #N` in a directory a rest run left), and goes on.

`reset` SHALL also remove the gate's answer file of the issue, through the function the gate uses to remove it (#623, #639), and `reset --finish yes` SHALL clear as well the unattended marker of the directory, through the plugin's one implementation of the marker, while it holds both locks; with a token that is not the run's either removes and clears nothing.

`run` SHALL find a merge this run already made: when the result at `--cwd` was written by the same run (its `run_id`) and says `merged`, `run` SHALL keep it and answer merged without asking GitHub to merge again; when it says that a merge may have happened (`merge_attempted` true), `run` SHALL read that pull request, and answer merged when it is merged at the verified commit, or stop and keep the result when that cannot be read. When GitHub has the pull request merged at the verified commit but gives no merge commit yet, `run` SHALL read it again, as often and as long as it does after a merge it made, and only then stop, keep the result and say so. The result that `run` writes before it asks GitHub to merge SHALL hold what the result of a merge holds apart from the merge itself (the verify report, the base that was reviewed, CI, the in-scope LOW findings, the default branch and the proposed corrections), so that a merge found from it reports what a merge made without the interruption reports. A merge found this way whose result cannot be written is still answered merged, as a merge made in this call is. The close stage SHALL write each result in one step (a new file moved into place), so that no result is left half written. Only a result of another run, or one of this run that no merge was made for, is removed: a result that cannot be read is kept, and `run` stops without merging, since it may be the record of a merge. A command that cannot get the lock within the wait SHALL write nothing: `init` and `reset` exit with code 4, and `run` exits with code 3 without merging. The one exception is the result of a `run` that merged: it is written whatever the token is by then, because it records a merge made with the token of the run under its lock, and the confirmation of the close (`confirm-close`) reads it.

A session that was taken over writes nothing for the issue. `run` SHALL write nothing and remove nothing at `--cwd`, and exit with code 3 and say why, when it was given no token or a token that is not the token of the rest run that the record names or that has the issue in flight at `--cwd`. `close-stage.py reset --cwd D --issue N` SHALL take `--rest-token K`, and SHALL exit with code 4 and remove nothing when `D` is the directory of issue `N` that a rest run has in flight there and `K` is not the token of that run.

`close-stage.py init` records the run of one issue, and `close-stage.py run` merges when that record says review is off. `init` SHALL refuse to record review as off for an issue that a rest run with review on has in flight: it SHALL exit with a usage error and write no run state, so that `run` finds none and stops at verified. Its message SHALL name both ways out: give `--review yes`, or, when the issue was named by a person while that rest run is unfinished, end the rest run first. `run` SHALL stop without merging for an issue that such a run with review on has in flight, whatever the record of that issue says: the flag can be added to the run after `init` recorded the issue. `run` reads that state once, when it starts.

`close-stage.py rest-review --cwd C --repo O/R --issue N` SHALL print the reading as one word. This list is closed.

- `on`: the run of the issue at `C` names a rest root `R`, `C` is the place of `N` below `R`, and the run at `R` has review on and `N` in flight in `C`, bound to it.
- `off`: the run of the issue at `C` names a rest root whose run has review off and `N` in flight in `C`, bound to it; or it names none, or there is no run of the issue at `C`, and no rest run has `N` in flight in `C` or at `C`.
- `elsewhere`: the run of the issue at `C` names no rest root, or there is none, and a rest run has `N` in flight in a directory of its own, and `C` is in the working tree of that run or in the directory of one of its issues (as for `init` above). The pipeline of the issue then runs in the wrong place, or without its rest root.
- `unreadable`: the run of the issue names a rest root whose run cannot be read, has ended, or does not have `N` in flight in `C`, bound to it, or `C` is not the place of `N` below it; or the run of the issue names none, or there is none, and a state file of a rest run that was changed in the last 24 hours is not a usable state.

`rest-review` reads and takes no token. `init` with `--rest-root none` SHALL refuse as said above whatever the review value, and its message SHALL name the directory the issue runs in. `unreadable` does not change what `init` does. `run` SHALL stop without merging for `elsewhere` and for `unreadable`, and its reason SHALL say which. Phase 5 of `idd-all` SHALL take the review of a rest run from that command and from nowhere else, and SHALL treat every word other than `off` as review: the close stage stops at verified for it, so the body of the pull request does not promise a merge.

How long ago the rest run last wrote its state SHALL NOT matter when the run of the issue names its rest root (#911): the run writes its state at a start, a hand-out, a record and a stop, so nothing writes it while one issue is in flight, and the run is there until its report ends it or a new `start` replaces it, as it is for the token. The 24 hours count only where no run of the issue names a rest root: there a run that has written nothing for that long is over as far as this check goes, as it is for `start`, so that a run nobody ended does not keep an issue a person names from running. Whether a file at the place of a state can be read is decided in one place, for `rest-queue.py` and `close-stage.py` alike (`scripts/lib/reststate.py`): both open a state file through one function that does not follow a symbolic link, does not wait on a file that is not a regular file (a FIFO), accepts only a regular file and takes the age from the file itself; neither reads a state file or a state folder that is a symbolic link; and a file that `start` stops on is a file whose review flag the close stage does not take either, however its `review` entry reads. A state file that is a symbolic link counts as a file that cannot be used: one changed in the last 24 hours makes `start` stop and the close stage stay at verified, and an older one is replaced by a new run.

The result file of the close stage SHALL be in one of five states (closed list): none; unreadable (it may be the record of a merge); pending (a merge may have happened and is not confirmed: `merge_attempted` is true and the status is not `merged`; `run` prints and writes such a result with the status `merge-unconfirmed`); merged; other. One rule SHALL decide whether a result may be removed or replaced, for `init`, `reset` and `run` alike: a pending or unreadable result is kept. `run` SHALL settle a pending result of any run of the issue by reading its pull request: merged at the commit it names, with a merge commit, makes it merged (and this call answers it); not merged makes it removable; merged at another commit, unreadable, or merged without a merge commit after the reads a merge of its own makes, keeps it pending and stops with the status `merge-unconfirmed`. `run` SHALL read a result only when the run of the issue at `--cwd` is one of the repository and the issue it is given. A merge is closed by the session it was answered to first: `run` SHALL write, with a merged result, to whom it answered (the token, or none), and SHALL answer a later call from that result with `closes` true only for the same token (or no token, for a run that names the issue); a call with another token gets `closes` false, and `idd-all` then neither closes the issue nor deletes the branch with it. In rest mode it then runs `settle-merge` with the token of the run, which takes the close over when the earlier session has stopped and the issue is open; a run that names the issue says that the session the merge was answered to closes it. In a rest run, `reset` SHALL remove nothing when it cannot hold the lock of the issue as well as the lock of the run.

The right to close a merge SHALL be claimed once, under the lock of the run: `run` writes a merged result, and the session it answers, only when no merged result answered to another session is there; otherwise its answer has `closes` false. A merged result answered to another session is not removable: `reset` keeps it, and the run of the issue with it, for the session that closes the issue. When `reset` keeps a result that may record a merge, it SHALL keep the run of the issue too: settling the result needs both. The result written before the merge call SHALL name its repository and issue, and `run` SHALL settle a pending result only for those; one of another repository or issue is kept. A pending result is removable only when GitHub reads the pull request as `OPEN` or `CLOSED`; any other state, or none, keeps it pending. A `run` given a repository or an issue that the run of the issue at `--cwd` is not of SHALL write no result.

An answer of `run` SHALL have `closes` true only when the claim is on disk: when the merged result cannot be written, or the lock of the run cannot be taken to write it, the answer is still merged and has `closes` false. `init` SHALL write no run state, exit with code 3 and change nothing when the result at `--cwd` is a merged one answered to another session: that session closes the issue with both. A result that may record a merge (pending, or one that cannot be read) is kept by `init` together with the run it goes with: `init` writes no run state, exits with code 3 and names `close-stage.py settle-merge`, which settles it by its pull request. After the rest run ended (its report deleted its state), `run` without a token at the directory of the issue SHALL settle a pending result that the clean-up kept, by its pull request, as for any run; with the token of the ended run it is refused.

`close-stage.py settle-merge --cwd C --repo O/R --issue N [--rest-token K] [--merged-branch delete|keep]` SHALL settle what an earlier close stage left at `C`, under the lock of the run when the folder belongs to one, and SHALL NOT merge anything (#668). Its answers are a closed list of four: `none` (no result that may record a merge; nothing changes), `not-merged` (the pull request of a pending result is open or closed: the result and the run it goes with are removed, under the lock of the issue), `merged` (with `closes` and `claim` as `run` gives them), each with code 0; and `unsettled` with code 3 (what `run` cannot settle either, or a result of another repository or issue: everything is kept). It SHALL write or remove nothing, and answer `unsettled`, when the result or the run of the issue is no longer the one it read before it asked GitHub: it looks again under the lock under which it writes. It SHALL refuse a token as `init` does, with code 4, also when the lock of the run cannot be opened. `run` SHALL likewise keep a result that changed since it read it, and stop: also when it found the merge and would write it over that result. A merged result answered to another session SHALL be handed to the caller, which then holds the close, only when the caller gives the token of the run and GitHub reads the issue as open: a claim says that a session once had the close, and an open issue that this session did not make it. Otherwise the answer is `claim` `other` and the result is as it was. That the earlier session has stopped is what a person makes sure of before a take-over ("What a rest run does not guard against", 6): `settle-merge` cannot tell. With `--merged-branch keep`, a merge this call closes keeps its branch whatever the record of the earlier run says, also when the merge was answered to this caller before; with `delete` the record decides.

A merged answer of `run` SHALL say whose its close is, in `claim`: `mine` (this call holds it, `closes` true), `other` (it was answered to another session: in rest mode `settle-merge` can take it over, see requirement "idd-all runs rest mode as a loop over the single-issue pipeline"), or `unwritten` (the claim could not be written: nobody holds it, and `run` again claims it). `idd-all` SHALL hand over each as what it is: the hand-over to another session only for `other` in a run that names the issue.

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

##### Example: an issue of a rest run runs on the path of its run

| the run at `T` is on | `--path` | `--requested-path` | `--interaction` | exit |
| --- | --- | --- | --- | --- |
| `PR` | `direct-commit` | `direct-commit` | `unattended` | 64 |
| `PR` | `PR` | `direct-commit` | `unattended` | 64 |
| `PR` | `PR` | `PR` | `unattended` | 0 |
| `direct-commit` | `PR` | `PR` | `unattended` | 64 |
| `direct-commit` | `direct-commit` | `PR` | `unattended` | 64 |
| `direct-commit` | `direct-commit` | `direct-commit` | `attended` | 64 |
| `direct-commit` | `direct-commit` | `direct-commit` | `unattended` | 0 |

- **GIVEN** a rest run at `T` on the path of the row in which #5 is in flight
- **WHEN** `close-stage.py init --rest-root T` with the token of the run runs for #5 in its directory with the options of the row
- **THEN** the exit code is that of the row, and it writes a run state only when it exits 0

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
| a usable state with review on and #5 in flight, last written 25 hours ago | recorded with `--rest-root T` | `on` |
| a usable state with review off and #5 in flight, last written 25 hours ago | recorded with `--rest-root T` | `off` |
| the same two states | none; asked at `T` | `off` |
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
| pending, and another command writes a merged result while the pull request is read | open | `unsettled`, code 3 | that merged result and the run are there |
| pending, and another command writes another run there while the pull request is read; `--merged-branch keep` | merged at the verified commit | `unsettled`, code 3 | the pending result and that new run are as they were |

- **GIVEN** a run of an issue at `C` that no rest run made, whose record says to delete the branch, and the result of the row
- **WHEN** `close-stage.py settle-merge` runs there without a token
- **THEN** it answers as the row says, and no pull request is merged

#### Scenario: an issue in flight for more than a day is still the run's

- **WHEN** #7 is in flight in a rest run, `close-stage.py init --rest-root T` for #7 succeeded in its directory, and nothing has written the state of the rest run for more than 24 hours
- **THEN** the close stage goes on as it does within the 24 hours: it reads the review flag of the run, and it merges only with the token of the run

##### Example: the close stage of an issue in flight for 25 hours

| the rest run, last written 25 hours ago | the token given to `run` | `close-stage.py run` for #7 |
| --- | --- | --- |
| review off | the run's | merges |
| review on | the run's | exits 3, and its reason says that the rest run has `--review` |
| review off | the token of a `start` before a `start --take-over` | exits 3, and its reason says that another session has taken the rest run over |

- **GIVEN** a rest run at `T` in which #7 is in flight, an `init --rest-root T` for #7 that succeeded in its directory, and a pull request of #7 with a clean verify report and checks that pass; then the state of the rest run and the time of its file set to 25 hours ago, with what the row says
- **WHEN** `close-stage.py run` runs for #7 in its directory
- **THEN** it does what the row says


<!-- @trace
source: idd-583-rest-direct-commit
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/references/parallel-orchestration.md
  - plugins/issue-driven-dev/CLAUDE.md
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/references/batch-and-cluster.md
  - plugins/issue-driven-dev/references/pr-flow.md
  - docs/commands.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/scripts/lib/reststate.py
  - docs/workflows.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: Each issue of a rest run runs in a directory of its own

Rest mode SHALL NOT run an issue in the working tree it was started in. For every issue it hands out, `rest-queue.py next` SHALL make a clone of the repository in the directory `.claude/worktrees/rest-<N>` below `--cwd`, which is the top of its repository (requirement "Start prints the list and resumes an unfinished run"), and SHALL print that directory as `dir` together with the issue, and `--cwd` itself as `root`. The clone is a repository of its own, not a git linked worktree: the Spectra CLI, run in a linked worktree, writes into the main working tree. It SHALL be made from the URL of `origin` that the run stored when it started (requirement "Start prints the list and resumes an unfinished run"), may borrow objects from the repository at `--cwd` while it is made, and SHALL NOT depend on it afterwards. Before it marks the directory as made, `next` SHALL check that the fetch URLs git reports for `origin` in the clone are that URL alone. It SHALL be on the default branch the run stored, at the commit `origin` has for it.

In the clone `next` SHALL set `user.name` and `user.email` to the values git reports for them in the repository at `--cwd`, when it reports one. It SHALL also take along the user's `.claude/.idd/local.json` (requirement "The directory of an issue has the configuration of the run"). This list is closed: no other configuration and no hook of that repository is carried over. What git writes when it checks out the submodules is stated in the requirement "The directory of an issue holds its submodules". It SHALL add to the clone's own exclude file the lines `.claude/.idd/state/`, `.claude/worktrees/`, `.claude/.idd/tree-lock*` and `.claude/.idd/local.json`. It SHALL write those lines only when no symbolic link is on the way to the exclude file from the directory; otherwise it SHALL exit with code 3 and write nothing there. It SHALL write one more file into the clone's git directory, `idd-rest-mark`, which holds a value `next` chose at random for the issue and stored with it in the run state; and it SHALL store with the issue the fetch URLs and the push URLs that git reports for `origin` in the clone (`git remote get-url --all origin`, and the same with `--push`). These two files and the configuration are a closed list: `next` writes no other file into the clone. A directory belongs to the run of the working tree it is below: the directory `R/.claude/worktrees/rest-<N>` is the one of issue `N` of the run whose working tree is `R`, and the helpers find that run by this place. A directory is bound to its issue when all of these hold (closed list): its mark file, read without following a symbolic link and only when it is a regular file, holds the value stored with the issue; the fetch URLs and the push URLs that git reports for its `origin` are those stored with the issue; and git, asked in the directory as the pipeline of the issue asks it (`git -C <directory>`, naming neither a git directory nor a working tree, and with none named in the environment), takes the directory for the top of its working tree and its `.git` folder for its git directory and its common git directory. A clone put at the same place in its stead is not bound to the issue, nor is the directory once its `origin` or a push URL of it was changed, its configuration names another working tree (`core.worktree`), or a `commondir` file in its git directory names another one; a copy of the directory made with its git directory is.

Every path a run state names SHALL be a path of the run whose working tree holds the state (closed list): the directory of issue `N` and what was at its place are `X/.claude/worktrees/rest-<N>`, and a temporary folder of issue `N` is a folder `.rest-<N>-…` in `X/.claude/worktrees`, where `X` is the folder of that working tree, however its path is spelt (on a file system that does not tell letter case apart, a path in another case names the same folder). A state that names any other path is not a state either helper can use, and `scripts/lib/reststate.py` decides it for both: such a state was copied or moved from another working tree, and the directories it names are another run's.

`next` SHALL make the clone in a temporary folder of its own next to the place of the directory, with a name that it chose at random and that is not the name of a directory (`.rest-<N>-…`). It SHALL record that name with the issue before it makes the folder. It SHALL open the folder of the directories without following a symbolic link before it makes the temporary folder, and SHALL make the temporary folder, the clone, the configuration, the exclude lines and the mark in the folders it holds open, so that a folder or a symbolic link put on the way before the clone starts receives nothing. git turns its folder into a path when it starts and writes by that path: a folder or a link put on the way while git runs is found by the checks before and after the move, and the issue is stopped, but what git wrote meanwhile is not undone. Whether rest mode has to prevent that (a process that replaces the folder of the directories while a clone is made, on purpose) is a question for the maintainer. Only then SHALL it move the clone to the place of the directory, in the folder of the directories it holds open, with a move that fails when anything is at the place, an empty folder included, and SHALL check afterwards that the folder it holds open is still the folder of the directories at that path. A clone that fails, and git's clean-up of it, touch only the temporary folder. When the move fails because something is at the place, or that check fails, something was put there or moved while the clone was made: `next` SHALL record the issue as stopped with a reason that names the place, leave the place and the temporary folder as they are, and go on to the following candidate. When the system offers no move that refuses to replace what is at the place, or the move fails for any other reason (a file system that does not support it), `next` SHALL exit with code 3 and make no directory: a move that replaces an empty folder removes it. Rest mode removes no directory, and no temporary folder either (requirement "The directory of an issue is left for a person").

`next` SHALL record the directory in the run state, marked as not yet made, before it makes it, and SHALL mark it as made and print it only after it has checked that the directory is the top of a repository of its own and bound to the issue. A directory below the working tree that holds no usable repository is answered for by the repository around it: git, asked in such a directory, finds the working tree the run was started in. `rest-queue.py` SHALL therefore name the git directory and the working tree in every git command it runs for a clone, so that git never looks further up, apart from the check of the binding, which asks git as the pipeline of the issue asks it; and it SHALL compare paths without dropping white space from their ends.

When `next` finds the issue in flight with a directory recorded as not yet made (an earlier `next` was ended part of the way), it SHALL make the directory again, in a new temporary folder, when nothing is at its place. When a repository of its own is there and bound to the issue, it is the directory that the earlier `next` moved there before it was ended: `next` SHALL mark it as made. When anything else is there, `next` SHALL NOT remove it: it SHALL record the issue as stopped, with a reason that names the place and says that a person is to look at it and delete it, and go on to the following candidate. Rest mode removes no directory (requirement "The directory of an issue is left for a person").

The token of the run is issued by `start` (requirement "Start prints the list and resumes an unfinished run"). `next`, `where` and `here` SHALL be given it and SHALL exit with code 4 for any other value (requirement "The commands of one rest run do not overlap"); `next` prints no token. The helper cannot tell a session that lost the token from another session; the skill keeps the token where it survives a context compaction.

`rest-queue.py where --cwd R --repo O/R --token K` SHALL print the directory of the issue in flight, when it was recorded as made, and nothing else, and exit 0. It SHALL exit with code 1 when no issue is in flight with a directory that was made, or when that directory is not there or is not bound to the issue, and say which; and with code 4 when `K` is not the token of the run. It reads the run state and takes no lock.

When the clone cannot be made (git fails, the temporary folder cannot be made, or the clone is not a repository of its own on the default branch), `next` SHALL exit with code 3, and the issue stays in flight with its directory recorded as not yet made.

`rest-queue.py here --cwd D --repo O/R --issue N --token K` SHALL exit with code 0 only when all of these hold (closed list): `D`, made absolute and not resolved, is `R/.claude/worktrees/rest-N` for a working tree `R` whose run has `N` in flight, recorded as made at `D`; `K` is the token of that run; no symbolic link is on the way to `D` from `R`, `D` included; `D` is the top of a repository of its own; `D` is bound to the issue; and the current directory of the process, which is the shell's directory when the skill runs it, is `D`. When the token does not hold, it SHALL exit with code 4 and say that another session has taken the run over; it SHALL compare the token before it looks at the issue in flight, so that a token that is not the run's gets code 4 also after the run has handed out another issue. Otherwise it SHALL exit with code 1 and say in its reason line what does not hold, and which directory the issue runs in when it knows one; a `D` that is not there is such a case, not a wrong call.

`idd-all` SHALL change the shell's directory to `D` in a command of its own, and SHALL then run `here` in a separate command that does not change the directory. A `cd` that fails SHALL end its command. When that `here` fails because the current directory is not `D`, the shell does not keep its directory from one command to the next, and `idd-all` SHALL stop the whole run: the single-issue pipeline runs programs that write by the shell's directory. `idd-all` SHALL run `here` the same way, in a command of its own that does not change the directory, before the step that diagnoses the issue, before the step that implements it, before the step that verifies it and before the step that pushes its branch and opens its pull request, and SHALL run the pipeline of the issue only after each of them exited with code 0.

The rest mark that `next` writes into the git directory of the directory of an issue SHALL name, besides its value, the working tree `R` of the run and the issue, so that the run of a clone is found wherever the clone is (requirement "One decision says who may write in the directory of an issue"); the run's state stays the authority, and the mark is only a pointer to it. Before it hands an issue out, `next` SHALL check every push URL that git gives the clone, by any configuration that applies to that folder (a `pushurl`, an `insteadOf`, an `includeIf`), against the repository of the run, by the check of origin both helpers use; when one does not name it, `next` SHALL exit with code 3, hand nothing out and say which URL: the pipeline of the issue would push elsewhere before the close stage checks origin. The push URL stored with the issue is then one that names the repository.

When the directory is at its place, `next` SHALL record its device and inode with the issue, and SHALL check the push URLs git gives it there (the check of the push URL is made at the place, where the pipeline of the issue will push from, so that a configuration that applies only to the place, an `includeIf` on `rest-<N>`, is checked), and store the URLs of origin as git gives them there. When one does not name the repository, `next` SHALL exit with code 3 and hand nothing out.

At its place, before it hands the directory out, `next` SHALL also check that the fetch URL git gives it there is the URL of `origin` the run stored, and that the directory is bound to the issue as `here` checks it; when either does not hold, `next` SHALL exit with code 3 and hand nothing out.

`next` SHALL record the device and inode of the temporary folder of the clone before it moves it to its place (a move keeps them). A `next` that finds at the place the folder it recorded, holding the mark it wrote, takes it up and checks it at the place as a folder it moved itself; the URLs read in the temporary folder are not asked of it. A reason line that names a fetch URL SHALL name it without its user part.

#### Scenario: an issue is handed out with its directory

- **WHEN** `next` hands out #5 in a run started at `T`
- **THEN** it prints `dir` as `T/.claude/worktrees/rest-5` and `root` as `T`, that directory is the top of a repository of its own on the default branch, and `here` exits 0 for it and issue 5

##### Example: the directory is a repository of its own

- **GIVEN** a repository at `T` whose `origin/main` is one commit ahead of the local `main`, whose local configuration sets `user.name` to `Local Name`, and which has a local `pre-commit` hook; and candidate #5
- **WHEN** `start` and `next` run at `T`
- **THEN** `T/.claude/worktrees/rest-5/.git` is a directory; the clone is on `main` at the commit of `origin/main`; `git worktree list` at `T` has one line; the clone's `origin` is the URL of `origin` at `T`; `user.name` in the clone is `Local Name`; the clone has no `pre-commit` hook; and the clone has no `objects/info/alternates` file

##### Example: the working tree the run was started in is not needed clean

| the working tree at `T` | `start` | `next` |
| --- | --- | --- |
| on `main`, clean | exits 0 | hands out #5 |
| on `wip`, with a changed `a.txt` and an untracked `b.txt` | exits 0 | hands out #5 |

- **GIVEN** a repository at `T` in the state of the row, and candidate #5
- **WHEN** `start --path PR --review no` and `next` run
- **THEN** they do what the row says; afterwards `T` is on the same branch with the same changed and untracked files, and the directory of #5 is on `main`

##### Example: a directory that was not finished

| at the place of the directory of #5 | the next `next` |
| --- | --- |
| nothing | prints #5 with `in_flight` true and the same `dir`, which is now the top of a repository of its own |
| a folder with the file `partial.txt` | records #5 as stopped with a reason that names the place; hands out #9; `partial.txt` is still there |
| the clone that the earlier `next` moved there | prints #5 with `in_flight` true and the same `dir`, and the clone is the one that was there |
| another clone of the same `origin`, without the mark | records #5 as stopped with a reason that names the place; hands out #9; that clone is as it was |

- **GIVEN** a run at `T` with candidates #5 and #9, and a `next` that was ended after it recorded the directory of #5 and before it marked it as made, and the place of that directory as the row says
- **WHEN** `next` runs again
- **THEN** it does what the row says

##### Example: the token belongs to the run

- **GIVEN** a run at `T` that `start` began, printing the token `K`, and in which `next` handed out #5
- **WHEN** `start --take-over` runs, which prints the token `L`, and then `here`, `where` and `record --issue 5` with `K`, `next` with `L`, and `here` and `where` with `L`
- **THEN** `here`, `where` and `record` with `K` exit 4 and their reason lines say that the token is not the one of this rest run and that the invocation is to end; the outcome of #5 is not recorded; `next` with `L` prints #5 with `in_flight` true and no token; `here` with `L` exits 0; and `where` with `L` prints the directory of #5

##### Example: here refuses an earlier token first

- **GIVEN** a run at `T` that `start` began, printing the token `K`, in which `next` handed out #5; then a `start --take-over`, a `record --issue 5` and a `next` that handed out #9, with the new token
- **WHEN** `here` runs in the directory of #5 for issue 5 with `K`
- **THEN** it exits 4 and its reason line says that the token is not the one of this rest run

##### Example: a clone that fails touches only its temporary folder

| the run | while `next` waits before the clone, the place of the directory of #5 gets | `next` | afterwards |
| --- | --- | --- | --- |
| its stored default branch is one `origin` does not have | a folder with `mine.txt` | exits 3 | `mine.txt` is there with its content |
| the usual one | a folder with `mine.txt` | records #5 as stopped with a reason that names the place, and hands out #9 | `mine.txt` is there with its content, and the temporary folder of #5 holds the clone |
| the usual one | an empty folder | records #5 as stopped with a reason that names the place, and hands out #9 | the folder is there and empty, and the temporary folder of #5 holds the clone |

- **GIVEN** a run at `T` with candidates #5 and #9, as the row says
- **WHEN** `next` runs, made to wait before the clone (test hook `IDD_REST_SLEEP_BEFORE_CLONE`), and the place of the directory of #5 gets what the row says while it waits
- **THEN** the outcome is that of the row

##### Example: the folder of the directories is replaced before a clone starts

- **GIVEN** a run at `T` with candidates #5 and #9, and a folder `X` outside `T`
- **WHEN** `next` runs, made to wait before the clone starts (test hook `IDD_REST_SLEEP_BEFORE_CLONE`), and while it waits `T/.claude/worktrees` is moved to `T/.claude/moved` and a symbolic link to `X` is put in its place
- **THEN** `next` exits 3; #5 is recorded as stopped with a reason that says the folder was moved or replaced and names the temporary folder of #5; `X` is empty; the temporary folder of #5 is in `T/.claude/moved`, holding the clone; and `report` names that temporary folder under #5

##### Example: where names a directory that is gone

- **GIVEN** a run at `T` in which `next` handed out #5, and then the directory of #5 removed
- **WHEN** `where` runs with the token of the run
- **THEN** it exits 1 and its reason line says that the directory of #5 is not there

##### Example: a directory is not removed because of its name

- **GIVEN** a repository at `T` that holds the directory `T/.claude/worktrees/rest-5` with the file `mine.txt`, no run state, and candidates #5 and #9
- **WHEN** `start` and `next` run
- **THEN** `next` hands out #9, the run state holds #5 as stopped with a reason that begins with `existing work: directory` and names that directory, and `mine.txt` is still there

##### Example: here names the directory an issue runs in

| `here` is asked about | exit | its reason line |
| --- | --- | --- |
| the directory of #5, issue 5, its token | 0 | — |
| `T`, issue 5 | 1 | says that `T` is not the directory of #5 |
| the directory of #5, issue 9 | 1 | says that it is not the directory of #9 |
| the directory of #5, issue 5, another token | 4 | says that the token is not the one of this rest run |
| the directory of #5 after it was moved away and another clone of the same `origin` was put at its place | 1 | says that the directory is not bound to #5 |
| the directory of #5 after its `origin` was set to another URL | 1 | says that the directory is not bound to #5 |
| the directory of #5 after its `origin` was given a push URL | 1 | says that the directory is not bound to #5 |
| the directory of #5 after its configuration was given `core.worktree` set to `T` | 1 | says that the directory is not bound to #5 |
| a directory that is not below a working tree with a run, issue 5 | 1 | says that no rest run has #5 in flight there |
| the directory of #5, issue 5, with the process in `T` | 1 | says that the current directory is not the directory of #5 |
| the directory of #5 after it was moved to `U` outside `T` and a symbolic link to `U` was put at its place, given as `U`, with the process in `U` | 1 | says that no rest run has #5 in flight there |
| the same, given as the place of the link, with the process there | 1 | says that a symbolic link is on the way |
| the directory of #5 after it was removed | 1 | says that the directory is not there |

- **GIVEN** a run at `T` in which #5 is in flight
- **WHEN** `here` runs as the row says, with the process in the directory it is asked about unless the row says otherwise, and with the token of the run unless the row says otherwise
- **THEN** the exit code and the reason line are those of the row



##### Example: a clone that would push elsewhere is not handed out

- **GIVEN** a rest run at `T` with candidate #5, and a git configuration that gives a folder below `T/.claude/worktrees/` a push URL of `origin` that does not name the repository of the run
- **WHEN** `next` runs
- **THEN** it exits 3, its reason line names the push URL, and it hands nothing out

##### Example: a clone that would push elsewhere only at its place is not handed out

- **GIVEN** a rest run at `T` with candidate #5, and a git configuration that gives only `T/.claude/worktrees/rest-5` (not the temporary folder of the clone) a push URL that does not name the repository
- **WHEN** `next` runs
- **THEN** it exits 3, its reason line names the push URL, and the issue is not marked as made

##### Example: a clone that would read elsewhere only at its place is not handed out

- **GIVEN** a rest run at `T` with candidate #5, and a git configuration that gives only `T/.claude/worktrees/rest-5` (not the temporary folder of the clone) a second fetch URL of origin, which names the repository, and a push URL that is the URL of origin the run stored
- **WHEN** `next` runs
- **THEN** it exits 3, its reason line says that the fetch URL is not the one the run cloned from, and the issue is not marked as made

##### Example: a next ended after the move takes up the folder it moved

- **GIVEN** a rest run at `T` with candidate #5, a git configuration that gives only `T/.claude/worktrees/rest-5` a push URL of its own that names the repository, and a `next` that was ended after it moved the clone to its place and before it marked the issue as made
- **WHEN** `next` runs again under that configuration
- **THEN** it exits 0, the issue is marked as made, and the push URL stored with it is the one at the place


<!-- @trace
source: idd-856-rest-ci-configuration
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/lib/configcopy.py
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
-->

---
### Requirement: A rest run leaves the working tree it was started in as it was

From before `start` to after `report`, a rest run SHALL leave the repository at `--cwd` as it was: the commit and the branch that are checked out, the index, the stash, the local branches and tags, and every file in the working tree, whether git tracks it, does not track it or ignores it. A person or another session MAY work there while the run goes. The skill SHALL say so.

Rest mode writes at these places of that repository, and this list is closed: the state folder of the run (`.claude/.idd/state/` below `--cwd`); the folder of the directories (`.claude/worktrees/` at the top); and the local exclude file of the git directory, to which the skill adds the rule for `.claude/.idd/state/` before `start`, when git does not ignore that folder yet (#564), and `start` the rule for `.claude/worktrees/` in the same case. The repository at `--cwd` is not fetched. The existing-work check that `next` runs reads the branches of `origin` in a repository of its own, `rest-check.git` in the state folder of the run, which `next` makes when it is not there, in which it sets `origin` to the URL the run stored, and which it names to git in the environment of the check (`GIT_DIR`), so that git finds no other repository. Every git command of `rest-queue.py` runs without an fsmonitor daemon (`core.fsmonitor` false): `git status` would start one, and it writes into the git directory. So every ref of the repository at `--cwd`, its tags, its `FETCH_HEAD`, and every file of its git directory but the local exclude file, are as they were, whatever its configuration says about fetching.

Reading a repository can write it: `git status` refreshes the index and writes it back when it can take the lock. Every git command of `rest-queue.py` and of the existing-work check it runs SHALL therefore run without optional locks (`--no-optional-locks`, or `GIT_OPTIONAL_LOCKS=0` for a program it starts), so that no read writes the index.

A helper cannot see an edit that the model makes, with its own tools, to a file of the starting working tree while an issue runs. `next` SHALL therefore record, at the hand-out, the commit and the branch checked out at `--cwd`, what git lists as changed or untracked there, and the stash; `record` SHALL read them again before it writes anything there. When they differ, `record` SHALL store which of the four changed, and the report SHALL say so under the entry of that issue, together with the fact that rest mode does not write there. This does not stop the run: a person may have made the change. What is compared is what git lists: the checked-out commit, the branch, the paths that `git status` shows together with their two status letters, and the stashes. A further change of a file that git already lists as changed, a change of a file that git ignores, and a change that was made and undone while the issue ran leave that list as it was and are not noticed; the skill and the report SHALL NOT say that every change is.

Before it reads anything, `start` SHALL ask git whether `.claude/worktrees/` would be ignored at the top of the repository. When git would not ignore it, `start` SHALL add the rule through the plugin's writer for local runtime paths and ask again; when git still would not ignore it, `start` SHALL exit with code 3 and a reason line that names the folder.

No process that `rest-queue.py` or `close-stage.py` starts SHALL get `GIT_CONFIG` from the environment of the caller (#667): `git config` takes it for the file it reads and writes, so a write meant for the repository of the existing-work check, for the clone of an issue, or for the clone the close stage cleans up would go to that file instead, and a read would read only it. Every call of these two helpers, and of the modules of `lib/` they import, that starts a process SHALL pass the environment that `child_env` of `lib/ghread.py` or `git_env` of `lib/reststate.py` returns; both drop `GIT_CONFIG`. For the close stage of a run that names its issue, the requirement "The close stage gives no process GIT_CONFIG" of capability `idd-pr-hitl-modes` states the same. Other variables of git's environment that move a write (`GIT_DIR` and the other location variables) are not part of this rule: `start` refuses them (requirement "What a rest run does not guard against"), and the close stage of a named run does not yet (#675).

#### Scenario: a run changes nothing in the working tree it was started in

- **WHEN** a rest run handed out two issues, recorded one as closed and one as stopped, and ended with `report`
- **THEN** the repository at `--cwd` holds the same checked-out commit and branch, index, stash, local branches and files as before `start`, apart from the places of the closed list, and every tag it held, unchanged

##### Example: the starting working tree is the same after every ending

- **GIVEN** a repository at `T` on the branch `wip` with a staged change of `a.txt`, a changed `c.txt`, an untracked `b.txt`, an ignored `local/notes.txt`, one stash and the local branch `side`; candidates #5 and #9; and each of the states the directory of #5 can be in that the tests of this capability make (pushed or not, changed, with a stash, a tag, a second working tree, records of corrected text, a parked change, a routing log)
- **WHEN** `start`, `next`, the state of the directory, `record`, `next`, `record` for #9 and `report` run
- **THEN** a listing of every file below `T` with its content (the routing log `.claude/.idd/routing-stats.jsonl` among them: it stays in the directory of the issue), of every file of its git directory with its content (the index, the refs, `packed-refs` and `FETCH_HEAD` among them), of `HEAD`, of every ref and of the stash is the same as before `start`, apart from `.claude/.idd/state/`, `.claude/worktrees/` and `.git/info/exclude`

##### Example: a change of the starting working tree is reported

| while #5 is in flight, at `T` | the report says under #5 |
| --- | --- |
| nothing happens | nothing about the working tree at `T` |
| `a.txt` is changed | that the files at `T` changed while #5 ran, and that rest mode does not write there |
| a commit is made | that the checked-out commit at `T` changed while #5 ran |
| `a.txt`, already changed when #5 was handed out, is changed once more | nothing about the working tree at `T` |

- **GIVEN** a run at `T` in which `next` handed out #5
- **WHEN** what the row says happens, and then `record --issue 5` and `report` run
- **THEN** the report says what the row says, and `record` exited with code 0

##### Example: the existing-work check does not fetch in the starting working tree

- **GIVEN** a repository at `T` whose local configuration sets `fetch.pruneTags` and `remote.origin.pruneTags` to true and adds the fetch refspec `+refs/tags/*:refs/tags/*` to `origin`, with a local tag `mytag` that `origin` does not have, a remote-tracking branch `origin/gone` whose branch `origin` no longer has, a branch `idd/9-x` on `origin`, and candidates #5 and #9
- **WHEN** `start` and `next` run, and then `record --issue 5` and `next`
- **THEN** `next` hands out #5, and then records #9 as existing work that names the branch `idd/9-x`; every ref of `T`, `mytag` and `origin/gone` among them, its `packed-refs` and its `FETCH_HEAD` are as before `start`

##### Example: the folder of the directories is ignored before a run starts

- **GIVEN** a repository at `T` in which no ignore rule covers `.claude/worktrees/`, and candidate #5
- **WHEN** `start` and `next` run
- **THEN** `start` exits 0, `git status` at `T` lists nothing below `.claude/worktrees/` after `next`, and the rule is in the local exclude file of `T` and in no tracked file

##### Example: reading the starting working tree does not write its index

- **GIVEN** a repository at `T` whose tracked `d.txt` was given an older modification time after the index was written, and candidate #5
- **WHEN** `start`, `next` and `record --issue 5` run
- **THEN** the bytes of the index file of `T` are those before `start`



##### Example: GIT_CONFIG does not move the writes of the helpers

| with `GIT_CONFIG` naming | the command | afterwards |
| --- | --- | --- |
| the config file of the working tree `T` the run was started in, which has `user.name` and a fetch refspec of its own | after a `start` without it: origin of `T` is set to another URL; then `next` | `next` leaves that file as it was; `next` hands out #5; the repository of the existing-work check has the URL of origin the run stored at `start`, not the one `T` has now; the clone of #5 has the `user.name` of `T` |
| a config file outside any repository | `git config --remove-section branch.x` in a repository, run by the `run_cmd` of `close-stage.py` | that file is as it was, and the section is gone from the repository |
| a config file outside any repository whose `user.name` is not the one of `T` | after a `start` without it: `next` | `next` hands out #5; the clone of #5 has the `user.name` of `T`, not the one of that file; that file is as it was |

- **GIVEN** a repository at `T` with candidates #5 and #9, and `GIT_CONFIG` naming the file of the first column
- **WHEN** the command of the row runs
- **THEN** it is as the last column says

##### Example: every process the helpers start goes without GIT_CONFIG

| what is checked | how | afterwards |
| --- | --- | --- |
| every process `rest-queue.py` and `close-stage.py`, run as their own scripts, start while the rest-queue and close-stage suites run them | watched as it happens: `scripts/tests/spawn-audit/sitecustomize.py` adds an audit hook to the two helpers, which writes one line for each process they start, and gives a helper whose caller has no `GIT_CONFIG` one in its own environment (`start`, which refuses one it finds (#674), only when its first process starts) | each was given an environment of its own, and none has `GIT_CONFIG`; none was started in a way that takes no environment (`os.system`, a fork); the log can be read, and the rest-queue suite saw starts of both helpers |
| a script named `rest-queue.py` that starts a process, with `GIT_CONFIG` set in its caller: with no environment given; with the caller's environment; by `os.system`; by `os.posix_spawnp` with the caller's environment; with an environment without `GIT_CONFIG`. Then: with the caller's environment, when the caller has no `GIT_CONFIG`; with a log that cannot be written; and the same script under another name | the same watcher | the first four are each reported, for that reason; the fifth is counted as allowed; the sixth is reported; with a log that cannot be written the start fails; under another name nothing is watched |
| `reststate._out` | `git -C <repository> config --get x.y` with `GIT_CONFIG` naming a file that sets `x.y` to another value | prints the value of the repository |

- **GIVEN** the helpers as they are in the repository, and for the last row a repository that sets `x.y`
- **WHEN** the check of the row runs
- **THEN** it is as the last column says

The watcher checks what a process was given, not how the code that starts it reads. It does not cover a path of the helpers that no scenario of the two suites runs, the code of a helper that a test runs under another script name or imports into a process of its own, an environment that `start` copied before its first process (the watcher gives `start` its `GIT_CONFIG` only then), or a process started without an audit event (`ctypes` calling the C library; the spawn and forkserver ways of `multiprocessing`); its header says so, and no text of the plugin SHALL say that it finds every way of starting a process.


<!-- @trace
source: idd-404-run-state-ignored
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/lib/unattended-state.sh
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/scripts/lib/runtime-ignore.sh
  - plugins/issue-driven-dev/references/unattended-contract.md
tests:
  - plugins/issue-driven-dev/scripts/tests/unattended-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
-->

---
### Requirement: The commands of one rest run do not overlap

`rest-queue.py` `start`, `next`, `record`, `stop` and `report` SHALL each hold an exclusive lock on the file `idd-all-rest.lock` in the state folder of the run, from before they read the run state until after their last write. Without it, two sessions that call the helper for the same run at the same time each act on a state the other is about to replace: a `next` can hand out an issue whose directory the other `next` is making, and a `record` that read the state before a `start --review yes` can write review off again. The lock file SHALL be opened without following a symbolic link. A command that finds the lock held SHALL wait for it, at most 30 seconds, and SHALL then exit with code 4 and a reason line that says another rest command for this run is going on and that two sessions are not to run the same rest run. Code 4 means that another session has this run, or may have it: the lock is held, a token is not the run's, or `start` without `--take-over` found an unfinished run. It is not a failure of the run: `idd-all` SHALL end the invocation and SHALL NOT call `stop` or `report`, which would end the run of the other session, and SHALL NOT call `next` again. `here`, `where`, `list` and `close-stage.py rest-review` read and do not take the lock; the close stage takes it for each write it makes for an issue of a rest run and right before the merge or the push (requirement "A rest run keeps its review flag"). Both helpers take the lock through one function.

A run is run by one session: the one that holds its token (requirement "Start prints the list and resumes an unfinished run"). Every command of `rest-queue.py` other than `args`, `list`, `start` and `dirs` — `next`, `where`, `here`, `recheck`, `record`, `stop` and `report` — SHALL be given the token as `--token`, and SHALL exit with code 4 and change nothing when it is not the token of the run. `dirs` takes no token because it reads no run state and changes nothing (requirement "The directories of issues can be listed for a person"). So SHALL `close-stage.py init` with a rest root, and `close-stage.py reset` in the directory of an issue that a rest run made; `close-stage.py run` for such an issue, or for an issue whose record names a rest root, SHALL stop without merging or pushing and write nothing; and `close-stage.py gate` and `close-stage.py next` SHALL write nothing into the run of such an issue, and `close-stage.py settle-merge` SHALL settle nothing there and exit with code 4 (requirement "A rest run keeps its review flag"). These are the commands that change a rest run or what the close stage holds or does for an issue of one. `close-stage.py rest-review` only reads the state of a rest run and prints a word, and `init` and `run` read it to refuse: they take no token for that. `close-stage.py place --cwd C [--issue N] [--rest-token K]` only checks: it SHALL exit 4, and say why, where `init`, `reset`, `gate` and `run` would refuse at `C` (requirement "One decision says who may write in the directory of an issue"; without `--issue` the issue is not known), and 0 otherwise; it writes nothing. `close-stage.py confirm-close` and `close-stage.py delete-branch` (#644) act on a merge that `run` made with the token of the run, holding its lock: they take no token, and the session that made the merge finishes it, as it runs `/idd-close` (requirement "idd-all runs rest mode as a loop over the single-issue pipeline"). A command that only refuses or reports does not need the token; every command of either helper is in one of these lists, which are closed, and a check of this capability SHALL find a command that is in none. Both helpers SHALL compare a token in one function. `start --take-over` is the only way to take a run over; the session that had it ends its invocation at its next command.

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
- **THEN** a refused command exits with a code other than 0 and changes nothing: the bytes of the run state at `T` and of every file in the state folder of the directory of #5 are those before it; a command that goes on is not refused for its token (it does not say that the token is not the run's, that no token was given, or that the run of the directory cannot be found) and does its work (#670): `next`, `where`, `stop`, `here`, `place` and `reset` exit 0, `reset` removing the result of #5; `init` exits 0; `record` exits 0 and records #5 as stopped; `report` exits 0 and removes the run state at `T`; `gate` exits 0, judges the report clean and records one round in the run of #5, of the commit it was given and of that report; and `run` exits 0, asks GitHub for pull request 9 and records the merge as `merged`, of pull request 9 at the verified commit, with the merge commit GitHub reports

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
source: idd-583-rest-direct-commit
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/references/parallel-orchestration.md
  - plugins/issue-driven-dev/CLAUDE.md
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/references/batch-and-cluster.md
  - plugins/issue-driven-dev/references/pr-flow.md
  - docs/commands.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/scripts/lib/reststate.py
  - docs/workflows.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: The directory of an issue is left for a person

`rest-queue.py record` SHALL record the outcome of the issue and SHALL NOT read, change or remove anything in the directory of the issue. Rest mode removes no directory, and no temporary folder that `next` made: the report names every one (requirement "Report lists what happened and ends the run"), and a person deletes it. A later rest run does not take up an issue whose directory is still there (requirement "Each issue is attempted at most once per run").

`record --issue N --token K` SHALL exit with code 4, and record nothing, when `K` is not the token of the run. Called again for the issue recorded last while no issue has been handed out since, with the token of the run, it SHALL print what it recorded and exit with code 0.

#### Scenario: a merged issue keeps its directory

- **WHEN** the issue of a directory was merged and closed, and `record` runs for it
- **THEN** the directory is there afterwards, with the same files, index, branches, tags and stash as before `record`

##### Example: record leaves every directory as it was

| the directory of #5 when `record` runs |
| --- |
| a pushed branch `idd/5-x`, nothing uncommitted |
| a branch with one commit that was not pushed |
| a changed `a.txt` and an untracked `notes.txt` |
| a stash and a tag that is not on `origin` |
| a routing log `.claude/.idd/routing-stats.jsonl` |

- **GIVEN** a run at `T` in which #5 is in flight, and the directory of #5 in the state of the row
- **WHEN** `record --issue 5` runs with the token of #5
- **THEN** it exits 0; a listing of every file below the directory, its git directory and its routing log included, with its content, is the same as before `record`, and so are its branches, its tags and its stash; and `T/.claude/.idd/routing-stats.jsonl` does not exist

---
### Requirement: What a rest run does not guard against

A rest run guards the working tree it was started in, the directory of each issue, and the run itself against the steps of `idd-all` going wrong and against a second session at the same run. It does not guard against the six things below, and this list is closed: no other kind of change is outside its scope because it resembles one of them.

1. A path that another process replaces, moves or links elsewhere while a command of the rest run is running: a command of `rest-queue.py` or `close-stage.py`, or a git command such a command starts (the clone of an issue among them).
2. A git environment variable that names a repository location: `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_COMMON_DIR`, `GIT_OBJECT_DIRECTORY` and `GIT_ALTERNATE_OBJECT_DIRECTORIES`; and `GIT_CONFIG`, which names the file `git config` reads and writes in place of a repository's own (the maintainer's decision of 2026-12-09, #674). `start` SHALL refuse to begin a run, with code 3 and a reason line that names every one that is set, when any of them is set; one that is set after `start` is not guarded.
3. A process that a command of the rest run started and that outlives that command after the command was ended from outside (for example a `gh pr merge` still running after the close stage that started it was killed): the lock of the run and the result written before the merge call are the command's, not the child's (the maintainer's decision of 2026-12-07, verify round 14 finding 5).
4. `IDD_STOP_LOG` set or changed after `start`: `start` checks the file the record of the verify stop modes would be written to (requirement "Start prints the list and resumes an unfinished run"); a value that the environment of a later step gives is not checked again (the same decision, finding 8).
5. Between two commands of the rest run, a person or another process that changes the git configuration of the directory of an issue, or moves, replaces or restores that folder, or puts a symbolic link at its place (the maintainer's decision of 2026-12-07, verify round 16). Every command still checks the place, the mark, the folder itself and the binding of the directory it uses (requirement "Each issue of a rest run runs in a directory of its own") and refuses what it finds, but it is not required to find every such change.
6. A take-over (`start --take-over`) while the earlier session still runs a phase of an issue (implement, verify and the like): the earlier session's next command of the rest run exits 4, but the step it is running is not stopped, and both sessions can change the same directory. A person makes sure the earlier session has stopped before taking over; the helpers cannot tell (the maintainer's decision of 2026-12-07, verify round 17).

The skill and the report SHALL NOT say that a rest run guards against any of them. A configuration that git gives the directory of an issue when `next` makes it is not a change between two commands: `next` checks it before it hands the directory out.

#### Scenario: a git location variable stops the start

- **WHEN** `start` runs with `GIT_INDEX_FILE` set
- **THEN** it exits 3, its reason line names `GIT_INDEX_FILE`, and no run state is written

##### Example: the git location variables

| set when `start` runs | `start` |
| --- | --- |
| nothing | exits 0 |
| `GIT_DIR` | exits 3 and names it |
| `GIT_WORK_TREE` | exits 3 and names it |
| `GIT_INDEX_FILE` | exits 3 and names it |
| `GIT_COMMON_DIR` | exits 3 and names it |
| `GIT_OBJECT_DIRECTORY` | exits 3 and names it |
| `GIT_ALTERNATE_OBJECT_DIRECTORIES` | exits 3 and names it |
| `GIT_CONFIG` | exits 3 and names it |
| `GIT_DIR` and `GIT_CONFIG` | exits 3 and names both in one answer |
| `GIT_CONFIG_COUNT` with one setting | exits 0 |

- **GIVEN** a repository at `T` and candidate #5
- **WHEN** `start --path PR --review no` runs with the variable of the row
- **THEN** the outcome is that of the row, and in the rows that exit 3 no run state is written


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

The mark and the place are each a source of these facts. When a folder has both, each SHALL be decided by the table on its own (the run its mark names, and the run that has its place), and the command SHALL go on only when both let it: a clone of another run put at the place of a live run is refused by the place, whatever its mark says. The folder is that hand-out (fact 5) only when it is also the folder `next` made, by its device and inode as `next` recorded them when it made it: a copy of the clone, `.git` and mark included, put back at its place, is another folder. The device number of a volume can change when the volume is mounted again, as after a restart (#933), while the folder keeps its inode. A folder at the place with the recorded inode and another device number SHALL therefore count as the folder `next` made when it is on the same volume as the working tree `R` of the run, by the device numbers both have now, and SHALL NOT when it is on another volume: an inode says nothing there. One function SHALL decide this from the state as every version has written it (device and inode, nothing more), here and for a `next` that takes up the folder an earlier `next` moved to its place. Everything else that is asked of the folder stays: the mark, the URLs of its origin, its git directory. `close-stage.py push` is one of the writers (requirement "idd-all runs rest mode as a loop over the single-issue pipeline").

When the state of the run that a source names is there but cannot be used (not a state the helper can read, or reached through a symbolic link), or its place cannot be looked at (a folder of its path cannot be searched by this account, a file is where a folder of it should be, or another error than that nothing is there, #669), whose directory it is cannot be read, and the command SHALL NOT write, with a token or without one; only a run whose state is known not to be there (its report deleted it) has ended. The refusal for a place that cannot be looked at SHALL say so, and SHALL NOT advise deleting the state. When git, asked at `--cwd`, finds a repository whose top is not the folder the mark or the place names (a repository inside the directory of an issue, such as a clone a test made there), the command SHALL NOT write: that repository is not the directory.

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

| in the directory of #5 | it |
| --- | --- |
| `init --rest-root none`, `reset --finish yes`, `gate --write-answer yes`, `run`, `place` of `close-stage.py`, without a token | exits with a code other than 0 and says that the state cannot be looked at |
| `settle-merge`, without a token and with the one of the run; `reset`, `gate`, `run` with the one of the run | exits with a code other than 0 and says that the state cannot be looked at |
| `push` and `init --rest-root T` with the token of the run | exits with a code other than 0 |

- **GIVEN** a rest run at `T` that has #5 in flight, the folder `T/.claude/.idd` without search permission, and an account that is not root; for `run` and `settle-merge`, the result of #5 records a merge that was not confirmed and GitHub reports that pull request merged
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

#### Scenario: The computer is restarted while an issue is in flight

- **WHEN** the volume that holds `T` has another device number than when `next` handed out #5, and nobody touched the directory of #5
- **THEN** `where` prints that directory, `here` exits 0 there, and the close stage writes there with the token of the run

##### Example: the volume has another device number

| what is at the place of the directory of #5 | the command | it |
| --- | --- | --- |
| the folder `next` made | `where` with `K` | exits 0 and prints the directory |
| the folder `next` made | `here --issue 5` with `K` | exits 0 |
| the folder `next` made | `init --rest-root T` with `K` | exits 0 |
| the folder `next` made | `place --issue 5` without a token | exits 4 |
| the folder `next` made, moved there by a `next` that was ended before it said so | `next` with `K` | hands out #5 in that folder |
| a copy of it, `.git` and mark included | `where` and `here --issue 5` with `K` | exit 1; `where` says that it is not the folder the run recorded |
| a copy of it, `.git` and mark included | `reset --finish yes` with `K` | exits 4 and removes nothing |
| another clone of the same origin | `where` with `K` | exits 1 |
| a folder of another volume that has the recorded inode, the mark and the origin | the function that decides | says that it is not the folder |

- **GIVEN** a rest run at `T` with candidates #5 and #9 in which `next` handed out #5 to the session that holds `K`; then a device number in the state of the run that is not the one of the volume, and what the first column says
- **WHEN** the command of the row runs
- **THEN** it does what the row says


---
### Requirement: An issue is looked at again between its diagnosis and its implementation

The class of an issue is decided before it is handed out, so a question that its diagnosis writes into its body is not in it. `rest-queue.py recheck --cwd C --repo O/R --issue N --token K` SHALL read the issue in flight again and SHALL exit with code 0 only when its body, as GitHub renders it, shows no open clarity row (`open_clarity_rows` of `scripts/lib/intent.py`, the one implementation), it waits for no open issue and its dependencies can be read (requirement "An issue waits for the issues it depends on"), and its newest trusted Diagnosis gives its premise a score of 1 to 3 (requirement "The Diagnosis says whether the premise of the issue still holds"). It SHALL exit with code 1 and one reason line when the body shows an open row (the line holds the questions), when the body cannot be read as GitHub renders it, when the issue waits for an issue, or GitHub refuses to say what it depends on, or a line of its body cannot be read as a dependency (the line says which), when the score is 4 to 6 (the line gives the score and its reason), when the Diagnosis gives no score, and when `N` is not the issue in flight; with code 3 when GitHub cannot be read, a dependency included (HTTP 502, for one); and with code 4 when the token is not the one of the run. It writes nothing.

In rest mode `idd-all` SHALL run `recheck` after Phase 2 and before Phase 3 of every issue, and SHALL go on to Phase 3 only when it exits with code 0. On 1 and on 3 it SHALL NOT implement the issue, push a branch or open a pull request: it records the issue as stopped with the line `recheck` printed and goes on with the next one; the question, or whether the issue is still worth doing, is for a person; `idd-all` SHALL NOT guess it and SHALL NOT change the score and try again. On 4 it ends the invocation. A run that was interrupted before Phase 3 runs it too.

Nothing but the body, the dependencies and the Diagnosis is read again after the hand-out: a comment by an account without write access, and a question that comes up after Phase 3 began, do not stop the issue; the close stage stops the merge for them, as it does for a run that names the issue. A run that names its issue does not run `recheck`.

#### Scenario: the diagnosis of an issue asks a person something

- **WHEN** the body of the issue in flight shows an open clarity row after Phase 2
- **THEN** the issue is recorded as stopped with the question, no branch of it is pushed, and the run goes on with the next issue

##### Example: a question that came up in the diagnosis stops the issue before it is implemented

| `recheck` for | its state | exit |
| --- | --- | --- |
| #5, in flight | its body shows no open row | 0 |
| #5, in flight | its body shows two open rows | 1, and one line names #5 and holds both questions |
| #5, after its `record` | #9 is in flight | 1 |
| #9, in flight | GitHub cannot be read | 3 |
| #9, in flight | GitHub renders its body as nothing | 1, and the line says so |

- **GIVEN** a rest run at `T` with candidates #5 and #9, in which `next` handed out #5, whose Diagnosis gives its premise the score 1
- **WHEN** `recheck` runs as each row says, in this order, and `record` takes the line of the second row as the reason of #5 before the third
- **THEN** it exits as the row says, and `next` hands out #9 after the `record`

---
### Requirement: An issue waits for the issues it depends on

Rest mode SHALL NOT run an issue while an issue it depends on is open (#1000). A dependency is recorded in two places and either one is enough: GitHub's own list (`issues/N/dependencies/blocked_by` of REST, asked for only when the issue's `issue_dependencies_summary` counts one), and a line of the body that is exactly `Blocked by #M` in a quote at the top level of the body as GitHub renders it, which is what `/idd-issue --blocked-by` writes. The line MAY go on with a reason after `—`, `(` or `（`, as long as the reason names no second issue or pull request. Such words in a code block, an HTML comment, a list, a quote in a quote or outside a quote are no dependency. `scripts/lib/dependencies.py` SHALL be the one implementation.

The state of a prerequisite SHALL be what GitHub says of it, also in another repository. One that is closed holds nothing back, except one that was closed as a duplicate: the work may still be open in the issue it duplicates, so the issue stays `blocked`, and the list and the report SHALL say that the dependency is to be pointed at that one. When a prerequisite was closed as `not planned`, the list and the report SHALL say so. The dependencies of an issue SHALL count as unread when GitHub's list or the state of an issue named in the body cannot be read, when GitHub shows fewer entries than it counts or gives no count, when the number in the body is a pull request or no issue, and when a line of such a quote begins with `Blocked by`, in any letter case, and has neither of the two forms; the reason then gives the line and the forms to write. An issue that waits for an open issue has the class `blocked`, whatever else is unread.

The list, and the report for an issue that was not run, SHALL name the open issues each one waits for, SHALL say when issues wait for each other and which ones, also when some of them are held back by something else, and SHALL give the reason when the dependencies are unread, without calling that issue blocked. Dependencies SHALL NOT change the order of the candidates. `next` reads the list anew each time, so an issue whose prerequisite was closed is handed out in the same run.

An open pull request whose issue waits for an open issue, or whose dependencies are unread, SHALL NOT be taken over, also when the issue stands at the phase `verified`; the reason SHALL say so, and every later `next` of the run SHALL look at it again, also after the issues have begun, and take it over once nothing else holds it back. While it waits its issue SHALL NOT be recorded as existing work. A pull request opened since is not looked at then.

#### Scenario: a prerequisite that stands at verified

- **WHEN** #6 depends on #5, and #5 is open at the phase `verified`
- **THEN** #6 is `blocked`, it is not handed out, and the list and the report say `#6 waits for #5`

##### Example: the two records of a dependency say the same

- **GIVEN** open issues #5, #6 whose body begins with `> Blocked by #5`, #7 for which GitHub's list names #5, and #8 with both
- **WHEN** the list is produced
- **THEN** #6, #7 and #8 are `blocked`, each with the words `waits for #5`, and the run order is 5

##### Example: an issue whose prerequisite is closed is run in the same run

- **GIVEN** a run with #5 at the phase `verified`, #6 that depends on #5, and #9
- **WHEN** `next` runs, #9 is recorded, #5 is closed, and `next` runs again
- **THEN** the first `next` hands out #9 and the second #6

##### Example: issues that wait for each other

- **GIVEN** #1 and #2 that depend on each other, and #6 that depends on #1
- **WHEN** the list is produced
- **THEN** all three are `blocked`; for #1 it says that it waits for #2 and that #1 and #2 wait for each other, and for #6 only that it waits for #1

##### Example: a dependency that cannot be read

| what #5 depends on | class | the list says |
| --- | --- | --- |
| an open issue of another repository | blocked | waits for that issue |
| a closed issue of another repository | candidate | nothing |
| an issue closed as not planned | candidate | that it was closed as not planned |
| an issue closed as a duplicate | blocked | that the dependency is to be pointed at the issue it duplicates |
| `> Blocked by #6 — needs its schema` or `> Blocked by #6 (its schema)`, and #6 is open | blocked | waits for #6 |
| GitHub answers 403, 404 or 502 for its list | dependencies-unread | what GitHub answered |
| GitHub counts 2 and shows 1 | dependencies-unread | that the others cannot be seen |
| `> Blocked by #40`, and there is no #40 | dependencies-unread | what GitHub answered |
| `> Blocked by #6 and #7`, `> Blocked by #6 — and #7`, `> blocked by #6` or `> Blocked by o/r#6` | dependencies-unread | that line, and the forms to write |

- **GIVEN** an issue #5 that nothing else holds back, and other open issues
- **WHEN** the list is produced
- **THEN** it exits 0, #5 is as the row says and the other issues are classified as usual

##### Example: a dependency that came after the issue was handed out

- **GIVEN** #5 in flight with a Diagnosis whose premise holds, and a dependency on the open #8 that was added since
- **WHEN** `recheck` runs for #5
- **THEN** it exits 1 and its line says that #5 waits for #8

##### Example: an open pull request whose issue waits for another one

- **GIVEN** open pull requests #70 for #5 and #71 for #7, where #5 depends on #7
- **WHEN** `next` runs, #7 is closed, and `next` runs again
- **THEN** the first hands out #71, the second #70
- **AND** when #7 has no pull request, the first hands out #7 as an issue and the second still #70

---
### Requirement: Where GraphQL is blocked the open issues are read over REST

In a cloud session the code of rest mode SHALL read the open issues over REST (`scripts/lib/openissues.py`, #995), and one classification SHALL judge both reads: an issue SHALL get the same class from either, except where the last editor of its body decides. Rest mode itself stays refused there (capability `cloud-session-runtime`) until it can also go on with a run whose container was taken away. Outside a cloud session the GraphQL query stays.

The list SHALL be read with its rendering, 100 issues a request, without the pull requests. For each issue the comments SHALL be read when the list counts one, and the events always, every page of both, at most eight issues at a time. What was read of an issue SHALL be kept in a file of this account, readable by it alone, and SHALL be used again only while the `updated_at`, the number of comments and the labels of the issue are the same, and SHALL NOT be kept of an issue that changed less than 10 seconds before the list was asked for; the list, the dependencies and write access are read anew each time. What was read before a failure SHALL be kept. A file that cannot be read or written SHALL cost requests and nothing else. A failed read SHALL fail the command as in the requirement "The open issues are read completely or not at all".

REST does not say who edited a body last. The last editor SHALL then be judged by the first of these that holds, and an account that cannot write who opened the issue is `outsider` before it is asked:

1. `updated_at` is `created_at`: nobody edited the body.
2. The newest Diagnosis that counts carries the digest of this body, and its Current Status is as `idd-update` wrote it (capability `idd-pr-hitl-modes`, whose implementation `scripts/diagnosis-resume.py` is used): an account that counts read the text above Current Status.
3. Everything else, a failure included: it cannot be told.

An issue of the third kind SHALL have the class `editor-unknown` and SHALL NOT be run. The list and the report SHALL give the reason in its own words, and SHALL NOT call it an issue of an account without write access. That the author can write is no answer, because GitHub's Moderate role can edit the text of others without write access.

The second rule does not cover Current Status. Its seal is a digest without a key: an account that can edit the body without write access can change the block, `### Blocking` included, and seal it again, and no comment that counts vouches for the block. This SHALL be settled before rest mode may run in a cloud session.

An app that opened an issue has no write access, in both reads; REST names it with its type, and its permission SHALL NOT be asked for.

A repository without a configuration of the CI gate SHALL count in a cloud session as one whose remote CI decides, in `start`, in `next` and in the clone of an issue, as for a run that names its issue. A configuration that is there and cannot be used SHALL stop the run as elsewhere. The default branch and the state of an issue SHALL be read over REST there.

#### Scenario: an issue edited since its diagnosis

- **WHEN** the open issues are read over REST, and the body of an issue by a maintainer is not the one its newest Diagnosis read
- **THEN** its class is `editor-unknown`, it is not in the run order, and the list says that the text is not the one its newest Diagnosis read

##### Example: the same issues through both reads

- **GIVEN** scenarios with an issue of every class the query can give, with every way an issue is released, with dependencies, and with Diagnoses that carry the digest of the body
- **WHEN** each is listed once over GraphQL and once over REST
- **THEN** both lists are the same

##### Example: who edited the body last, over REST

| the issue, opened by an account with write access unless the row says otherwise | class | the reason |
| --- | --- | --- |
| nothing ever happened to it | candidate | — |
| changed since, no Diagnosis | editor-unknown | no Diagnosis vouches for the text |
| changed since, a Diagnosis without a digest | editor-unknown | the Diagnosis has no digest |
| its newest Diagnosis has the digest of this body, and Current Status is as `idd-update` wrote it | candidate | — |
| as above, and something else changed Current Status | editor-unknown | Current Status is not as `idd-update` wrote it |
| as above, and the text above it was changed | editor-unknown | the text is not the one the Diagnosis read |
| no Markdown parser is installed, and the issue was changed since | editor-unknown | the text could not be compared |
| opened by an account without write access | outsider | — |

- **GIVEN** the open issue of the row
- **WHEN** it is listed over REST
- **THEN** it has the class and the reason of the row

##### Example: what a second list asks GitHub

| | requests for 150 open issues that all have a comment and no dependency |
| --- | --- |
| the first list | 2 for the list, 150 for the comments, 150 for the events, 1 for the permission of each account |
| a second list, nothing changed | 2 for the list, 1 for each account |
| one issue has another `updated_at`, another number of comments or other labels | 2 more |

- **GIVEN** a fake GitHub that counts the calls
- **WHEN** the list is produced twice
- **THEN** the calls are those of the table

##### Example: a cloud run without a CI configuration

- **GIVEN** a repository without `.claude/.idd/local.json` and a run with the candidate #5
- **WHEN** `next` runs outside a cloud session, and its code in one
- **THEN** the first exits 3 and hands out nothing; the second hands out #5, in a clone without that file

---
### Requirement: The directories of issues can be listed for a person

`rest-queue.py dirs --cwd C --repo O/R` SHALL list what is at the places of the directories of issues below `<top>/.claude/worktrees/`, where `<top>` is the top of the repository that holds `C`, so that a person can decide which to delete. It is not a fifth entry for a person: `idd-all` runs it when the person asks what the directories hold. It SHALL take no token, read no run state and take no lock, so that it works after `report` has ended the run. It SHALL change nothing: it makes no folder, fetches in no repository, and writes no file, index or ref in the repository at `C` or in any directory it lists.

It lists the entries of that folder with one of two names, and this list is closed: `rest-<N>`, the place of the directory of issue N, and `.rest-<N>-…`, a temporary folder a `next` made for the clone of issue N. An entry with another name is counted and not named. An entry that is not a clone with a git directory of its own (a file, a symbolic link, a folder without a usable git directory) SHALL be listed with what it is; a symbolic link is not followed. When the folder of the directories is reached through a symbolic link, or cannot be listed, the command SHALL exit with code 3 and list nothing.

For a clone whose origin names `O/R` (the check `start` makes of an origin), it SHALL say what GitHub says now: the state of issue N (open or closed, or that number N is a pull request, or that GitHub has no such issue), and every pull request of `O/R` whose branch, in `O/R` itself, is `idd/N` or `idd/N-…`, each with its number, its branch and one of `open`, `merged`, `closed without a merge`. For a clone whose origin does not name `O/R` it SHALL say so and SHALL NOT show what GitHub says of number N, since that is about another repository. The pull requests and the tags of `O/R` are read once for the whole list.

For every clone it SHALL say what the clone holds, by this closed list of eight kinds, each with a count and, when the count is not 0, the names (at most ten, then how many more):

1. files that are changed or untracked, as `git status` lists them;
2. files and folders git ignores, apart from the `.claude/.idd/local.json` that `next` took along, while it holds the same bytes as the main folder's;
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


<!-- @trace
source: idd-856-rest-ci-configuration
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/lib/configcopy.py
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
-->

---
### Requirement: The Diagnosis says whether the premise of the issue still holds

An old issue may be solved by another change, name a file or a behaviour that is gone, or be replaced by a later decision; no label and no Complexity says so. `idd-diagnose` SHALL judge, before it writes its report, whether the premise of the issue still holds, from what it looks up (what the body names is still there, the behaviour it describes is still that of the code, no later comment, issue or merged pull request replaced it), and SHALL write it into the Diagnosis as a section `### Premise` whose first line is `- **Premise**: <score> — <reason>`. The score is an integer from 1 (it certainly holds) to 6 (it certainly does not), without a midpoint, with an example for each score in the skill: 1 to 3 say that the premise holds, 4 that it cannot be confirmed, 5 and 6 that it probably or certainly no longer holds. The reason names the evidence. The age of an issue alone is not evidence. An issue of type `meeting` gets no such section. The judgment is the model's; `idd-diagnose` neither stops nor closes an issue because of it.

One function of `scripts/lib/intent.py` SHALL read the score, from the newest trusted Diagnosis only. A Diagnosis without exactly one such section outside a code fence, or whose first line with text is not of that form (a code block before the line, or the line indented as code, is not), gives no score, and no score is not read as "it holds". An HTML comment that begins its line, from that line to the line that ends it or to the end of the text, SHALL NOT be read, since GitHub does not draw it (#761): a section in it is none, and one between the heading and the line of the score does not stand before that line. A rest run does not implement an issue without a score of 1 to 3 (requirement "An issue is looked at again between its diagnosis and its implementation"). Before it merges an issue of a rest run, `close-stage.py run` SHALL look at the score again, by the same function, from the comments it reads after the wait for CI, and SHALL stop at verified without merging unless it is 1 to 3: the skill is what runs `recheck`, and the merge is the step that is not taken back. A run that names its issue goes on, and is merged, whatever the score is: a person named the issue.

#### Scenario: the premise of an old issue is gone

- **WHEN** the Diagnosis of the issue in flight gives its premise the score 5
- **THEN** the issue is recorded as stopped with the score and the reason, it is not implemented, and the report of the run lists it

##### Example: the diagnosis says whether the premise of the issue still holds

| the Diagnosis of #5 | `recheck` |
| --- | --- |
| score 1 | exits 0 |
| score 2 | exits 0 |
| score 3 | exits 0 |
| score 4 | exits 1, and its line gives the score and the reason |
| score 5 | exits 1, and its line gives the score and the reason |
| score 6 | exits 1, and its line gives the score and the reason |
| there is none | exits 1, and its line says that the Diagnosis does not say |
| it has no `### Premise` | exits 1, and its line says that the Diagnosis does not say |
| it has a `### Premise` with score 1 only inside an HTML comment | exits 1, and its line says that the Diagnosis does not say |

- **GIVEN** a rest run at `T` with #5 in flight, whose body shows no open clarity row, and the Diagnosis of the row by an account with write access
- **WHEN** `recheck` runs for #5
- **THEN** it does what the row says

##### Example: a rest run does not merge an issue whose premise is gone

| the run of #7 | the Diagnosis gives the premise | `close-stage.py run` |
| --- | --- | --- |
| of a rest run | 3 | merges |
| of a rest run | 4 | stops, and its reason gives the score |
| of a rest run | 6 | stops, and its reason gives the score |
| of a rest run | nothing | stops, and its reason says that the Diagnosis does not say |
| of a rest run | 1, and 5 from a change made while it waited for CI | stops, and its reason gives 5 |
| names the issue | 6 | merges |

- **GIVEN** an issue that is ready to merge otherwise, and the Diagnosis of the row by an account with write access
- **WHEN** `close-stage.py run` runs for it
- **THEN** it does what the row says

---
### Requirement: The directory of an issue holds its submodules

`next` SHALL check out the submodules of the clone it makes for an issue, at any depth, without a password prompt and without running a hook, before the clone is moved to its place. When git cannot do it, `next` SHALL exit `3` with a reason that names the submodules and gives git's words, as it does when the clone itself fails, and SHALL hand out nothing.

#### Scenario: a repository with a submodule

- **WHEN** `next` hands out an issue of a repository whose default branch has a submodule
- **THEN** the submodule has its content in the directory of the issue

##### Example: the directory of an issue holds its submodules

| the submodule of the default branch | `next` | the directory |
| --- | --- | --- |
| cannot be fetched | exits 3, prints nothing on stdout | not made |
| can be fetched | exits 0 and names the issue | holds the content of the submodule, and `git status` is empty |

<!-- @trace
source: idd-842-folder-before-branch
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/scripts/claim-tree.sh
  - plugins/issue-driven-dev/scripts/idd-clone.py
tests:
  - plugins/issue-driven-dev/scripts/tests/claim-tree/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
-->

---
### Requirement: A rest run takes one path for all its issues

A rest run SHALL take one of two paths, and this list is closed: `PR` and `direct-commit` (#583); the interaction is `unattended` on both (#918). `start` SHALL store the path in the run state, `next` SHALL print it as `path` with every issue, and every issue of the run SHALL take it. A resumed run keeps its path. The path is resolved by the one table of every `/idd-all` run (capability `idd-pr-hitl-modes`), whose default stays `PR`: a rest run is on the direct-commit path only when the user chose it, with `--no-pr`, with `pr_policy: never`, or as the answer to the question of `pr_policy: ask`. A path that nobody asked for starts no rest run. In a Claude Code cloud session rest mode is refused on either path (capability `cloud-session-runtime`).

On the direct-commit path an issue SHALL run in a directory of its own like any other, on the default branch of that clone; no branch and no pull request is made for it. The questions of its steps are asked as in a run that names the issue (capability `run-questions`), within the one wait of the whole run. When its verify is clean and every guardrail of the direct-commit path holds, the close stage SHALL push its commits to the default branch of `origin`, and `idd-all` closes the issue. The commits of an issue that stops SHALL stay in its directory: no step pushes them, the clean-up of the issue and `record` leave them there, and since the directory of the following issue is a new clone of `origin`, no push of another issue holds them. When `origin` has commits the directory does not, the close stage SHALL stop the issue at verified; it SHALL NOT rebase and SHALL NOT push with force.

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

<!-- @trace
source: idd-583-fix2
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/lib/reststate.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/references/close-stage-rerun.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
-->

---
### Requirement: The directory of an issue has the configuration of the run

`rest-queue.py start` SHALL ask `idd-ci-gate.sh status` about the repository at `--cwd` before it prints the list and before it writes the run state. When the answer is not that a command is configured (exit 0) or that remote CI decides (exit 10), it SHALL begin no run and resume none: it SHALL exit with code 3, and its reason line SHALL hold what the gate says, which names how to set it. The gate's command SHALL NOT be run. `next` SHALL ask the same before it hands out an issue it has not handed out yet, and SHALL exit with code 3 and hand out nothing when the answer is no longer one of those two; a change from one of the two to the other is no reason to stop. It SHALL ask once more in the clone, about the file that was copied into it, before the clone is moved to its place, with the same consequence: the file it was copied from can have changed in between.

Into the clone of every issue `next` SHALL write the main folder's `.claude/.idd/local.json`, the whole file byte for byte. The main folder is the main working tree of the repository at `--cwd`, the one whose file the gate reads. The conditions are those of the clone of a second session (capability `concurrent-session-tree-lock`, requirement "The standalone clone of an escalating session", conditions 1 to 5), decided by the same module `scripts/lib/configcopy.py`: a file git tracks, a symbolic link, a file of another user or one that others can write is never taken along. When the file cannot be taken along, `next` SHALL exit with code 3 and SHALL NOT hand the issue out. The clone's own exclude file SHALL hold the path before the file is written, so that `git status` in the clone does not list it. When git would list it all the same (a `.gitignore` of the repository un-ignores it), no copy SHALL be left in the clone.

#### Scenario: a run in a repository with a local CI command

- **GIVEN** a repository whose untracked `.claude/.idd/local.json` sets `ci.command`
- **WHEN** `start` and `next` run
- **THEN** the directory of the issue holds the same file, its `git status` is empty, and `idd-ci-gate.sh status` asked there exits 0

##### Example: a run without a configured CI gate does not begin

| `.claude/.idd/local.json` at the main folder | `start` |
| --- | --- |
| absent | exits 3, says the CI gate is not configured; no list, no run state |
| sets `github_repo` only | exits 3, the same |
| tracked by git | exits 3, says it is tracked by git |
| writable by the group | exits 3, says so |
| `ci.mode` is `remote` | exits 0 |
| `ci.command` is set | exits 0, and the command was not run |

##### Example: the directory of an issue has the configuration of the run

- **GIVEN** a file that sets `ci.command` and `pr_policy`
- **WHEN** `start` and `next` run
- **THEN** the file in the directory of the issue has the same bytes, `git status --untracked-files=all` there is empty, and the gate asked there is configured
- **AND** started in a linked worktree, the directory holds the file of the main working tree
- **AND** when the file was removed after `start`, `next` exits 3, prints no issue and makes no directory; once it is back, `next` hands the issue out

##### Example: a configuration that could be committed is not taken along

- **GIVEN** a repository whose tracked `.gitignore` un-ignores `.claude/.idd/local.json`, and a file there that sets `ci`
- **WHEN** `start` and `next` run
- **THEN** `next` exits 3, says that git would not ignore the file, hands out nothing, and no copy of the file is in the clone it made

##### Example: the gate is asked in the clone about the file that was copied

- **GIVEN** a `next` that has asked the gate and is about to make the clone
- **WHEN** `ci` is taken out of the main folder's file before the copy is made
- **THEN** that `next` exits 3, says that the CI gate is not configured, and hands out nothing
- **AND** after `ci.mode` was set to `remote`, the next call hands the issue out


<!-- @trace
source: idd-856-fix1
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/lib/configcopy.py
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh
-->

---
### Requirement: A local branch with the work of several issues keeps each of them out of the run

A rest run SHALL NOT start over an issue whose commits are on a local `idd/` branch that is named after another issue. `next` SHALL record it as existing work, with the branch and the commit in the reason, and `start` SHALL list it apart from the run order. The subject of a commit is git's own (`%s`): the first paragraph of the message, folded to one line.

#### Scenario: a cluster branch of another session

- **GIVEN** a local branch `idd/4-5-many` with a commit whose subject ends in `(#7)` and which is not on the default branch
- **WHEN** a rest run reaches issue #7
- **THEN** #7 is not handed out and is recorded as existing work on `idd/4-5-many`

##### Example: a branch that holds the work of several issues

- **GIVEN** the candidates #5 to #11 and #14, a local branch `idd/4-5-many`, and a commit `feat: on main (#11)` on the default branch

| commit on `idd/4-5-many` | what it holds back |
| --- | --- |
| `feat: one (#5)` | #5 |
| `feat: two`, with the line `Refs #6` | #6 |
| `feat: three (#7) (#12)` | #7 (and #12) |
| `feat: four (#8, #13)` | #8 (and #13) |
| `feat: a subject` and, on the second line, `of two lines (#14)` | #14 |
| `mentions #9 only` | nothing |
| `Refs other/repo#10` | nothing |

- **WHEN** `start` and then `next` run
- **THEN** the run order is #9, #10, #11; the line of existing work names #5, #6, #7, #8 and #14 with `idd/4-5-many`; `next` hands out #9; and the reason recorded for each one `next` came past names the branch

<!-- @trace
source: idd-857-fix1
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
-->

---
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
9. Nothing that can be seen now would stop the close stage later: every commit names the issue or brings nothing of its own, none has a close keyword next to an issue reference, `.github/workflows` and `.github/actions` are not changed, no workflow publishes on a push to the default branch, that branch has no merge queue, and `pr-check` does not ask a person (an owner in CODEOWNERS for a path it changes, unless a person agreed to that for this run, an account mentioned in the title or the text, a close keyword there). The functions are those of `close-stage.py`.
10. GitHub says that it can be merged without a conflict, asked again a few times while GitHub has not worked it out.
11. The existing-work check answers `resume` for the issue and finds no other pull request and no other branch. A pull request that the Current Status of the issue names (E7) is another one, unless the author of the issue cannot write to the repository. The check is asked to read up to 1000 pull requests of each of its two lists; when a list is longer and the rest of it could hold work on the issue, the pull request is left for a person with that reason.
12. Its branch on `origin` is at the commit the list named.
13. In the repository at `--cwd` nothing says that someone works on the issue: no working tree has a branch of the issue checked out; no local branch of the issue, and no commit of it on another local `idd/` branch, holds a commit that the pull request does not have; nothing is at the place of the directory of the issue, or of a clone `idd-implement` made for it, in the main working tree or where `idd-clone.py create --dir` recorded it (`idd-clone-places`); no clone of the issue is recorded that is not at its place now, because it may have been moved with commits that are nowhere else; and no record of an `/idd-all` run of the issue is there that is less than 24 hours old and has no result. When the record of those clones cannot be read, the pull request is left for a person. A run on another machine is not seen; there the merge at the verified commit only, and a push that never overwrites a commit, protect its work.
14. No record says that its head commit failed its CI: such a commit is run again only when a person asks for it (#517), and nobody asked here. The records are: in the state folder of each working tree of the repository at `--cwd`, the failures in the run state of the issue, its result when it names this commit as one that failed (`ci_failed_commit`) or names none and says that a person has to ask (`rerun` is `person`), and what the CI gate stored for this commit; and the newest trusted comment on the issue that opens with `## Local CI:` and names this commit, when it says anything but `pass`; of comments that name their platform, the newest of each platform. A record that is there and cannot be read holds the pull request back.
15. The repository does not leave merges to a person (capability `idd-pr-hitl-modes`, requirement "A repository can leave every merge to a person"). This is asked before anything is read of the pull request alone: its verify would end at a close stage that merges nothing. An `origin` that cannot be read is an answer that cannot be read, as below.
16. Its head commit waits for no platform but the one of this machine (capability `local-ci-gate`, requirement "A repository can ask for a pass on several platforms"): on every other one it has passed, or the check named for it is running or may still begin because other checks of the commit run. This is asked last. What is left for it alone is judged again when the run is taken over, as requirement "A rest run follows the merge setting of the repository" says of the setting.

The title of a pull request leaves the merge to a person when it holds `WIP`, `DNM`, `do not merge` or `don't merge` as words of their own, or `Draft` or `Hold` as a tag: in brackets, or at the beginning with a colon after it (or alone). Letter case, full-width punctuation and the form of the apostrophe do not count. The list is closed (`scripts/lib/openpr.py`).

The text of a pull request leaves the merge to a person when it holds one of these, without regard to letter case and line breaks: `this run carries --review`, `a setting of this repository leaves every merge to a person`, `the setting of this repository for merges cannot be read`, `a Claude Code cloud session: it never merges`, `will not merge this PR`, `a person decides`, `ready to merge`; or a line that begins with `Verify gate` and says neither that `/idd-all` merges the pull request next nor that a later rest run may fix the findings on this branch and merge it. The list is closed (`scripts/lib/openpr.py`). It covers what `idd-all` writes now, what its earlier versions wrote, and what `idd-implement` and `idd-all-chain` write; a text of an earlier version that a run with `--review` could have written is left for a person as well. `idd-all` SHALL write the sentence about a later rest run only when the gate says `not_clean`, the run has no stop mode and no `--review` and is not in a cloud session, the repository does not leave merges to a person, and the report has no finding that waits for a decision, no Rejected finding, no serious Follow-up and no process gap. It SHALL write the words about `--review`, the setting of the repository or the cloud session into every pull request of such a run, whatever the verify gate said. A person who asks for a wait in other words is not understood: a draft, a label or a comment on the pull request holds it back.

Rule 1 as to the branch and the base, rules 2, 3, 7, 8 and 14, rule 6 as to who touched the pull request, and the answer of `pr-check` SHALL hold again when the close stage begins and right before the merge, with the same functions and counted from the same time, which the run state keeps with the issue; a pull request that `pr-check` asked about is not merged. For rule 14 the close stage reads the state folder of its own directory and that of the working tree the run was started in, and the result an earlier close stage of the run left: a failure of this very run counts, and the result keeps naming the commit whatever a later call stops on. The run SHALL go on only with the pull request that was handed out. `close-stage.py push` SHALL push only while that pull request is open, rule 1 as to the branch and the base, rules 2, 3 and 7 and rule 6 as to who touched the pull request hold, its branch is on `origin` at a commit that is part of what is pushed, and no owner in CODEOWNERS would be asked for what is pushed (unless a person agreed to that for this run), and SHALL have git hold the push to that commit (a lease; since the commit is part of what is pushed, nothing is overwritten); `close-stage.py run` SHALL merge only when it is the one open pull request from its branch. Neither SHALL open a pull request for such an issue or make its branch again: the issue stops with the reason.

`next` SHALL write every other open pull request into the run state with the reason a person is needed as soon as it is known, print it on standard error, and go on: it does not stop the run, and its issue is recorded as existing work when its turn comes. A later `next` of the run SHALL NOT judge such a pull request again and SHALL make no read for it, unless the pull request was left only because its issue waits for another one (requirement "An issue waits for the issues it depends on"), or the list of the open pull requests says that it has another head commit or was updated since; `start` names it with that reason. A pull request that this run took over is not taken over again. When none is left to take over, this part of the run is over for good, except for those whose issue waits for another one: a pull request opened later is not looked at, and the first other issue is handed out in a clone of the default branch as `origin` has it then, with every pull request merged before.

The list of the open pull requests SHALL be read page by page to its end. When it, or an answer that decides about one of them, cannot be read, `start` SHALL begin no run and `next` SHALL hand out nothing and record nothing but the pull requests it had left for a person before that read, each with code 3: what could not be read is never taken for no pull request, nor for a reason to leave one. A read that failed inside the existing-work check, which is every entry of its `errors` that is not in its `limits`, is such an answer; the limits are not.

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
| the default branch has a workflow that publishes on push, a CODEOWNERS file with an owner for a path it changes or that cannot be judged, or a merge queue; the text mentions `@alice` or closes #9 | goes on with the issues | each of these |
| the default branch has a CODEOWNERS file without an owner for a path it changes | takes it over | |
| its branch got a commit or was deleted after the list was read; it was closed | goes on with the issues | that it moved; that it is not open |
| 150 merged pull requests newer than #5 | takes it over | |
| 1000 merged pull requests newer than #5 | goes on with the issues | the limit |
| #5 has no Diagnosis, one without a premise, or one whose premise is gone | goes on with the issues | the intent; the premise |
| #78 declares #5 too, or `idd/5-second` is on `origin` | goes on with the issues | the other work |
| the Current Status of #5 names #78, which is from `idd/5-z` of a fork, and the author of #5 can write to the repository | goes on with the issues | the other work |
| the same, and the author of #5 cannot write; or the Current Status of #5 names #77 itself | takes it over | |
| its branch is `idd/5-` | takes it over | |
| a working tree has `idd/5-x` checked out; a local branch has a commit it does not have; a directory, a clone or a recent record of #5 is there | goes on with the issues | the sign |
| a clone of #5 is recorded in `idd-clone-places`, also when the run was started in a linked worktree, or when the clone is not there now | goes on with the issues | the clone |
| `idd-clone-places` cannot be read | goes on with the issues | that it is not known whether another session works on #5 |
| a clone of #9 is recorded there | takes it over | |
| a local `idd/5-x` at the same commit; a record of a run that has a result | takes it over | |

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
- **WHEN** a teammate commented an hour before the run began, this account wrote a remark, #9 was closed or replaced, has a label (set before the stage, or during the CI wait), a requested review, a review by a bot that asks for changes, a title or a text that leaves it to a person or a commit by `alice` or by nobody GitHub knows, the default branch has a CODEOWNERS file with an owner for a path it changes, `pr-check` asked a person, or a record says that its head commit failed CI (on the issue, also during the CI wait; in the working tree of the run; by an earlier close stage of this run, also when a call in between stopped on something else); and `close-stage.py run` runs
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

---
### Requirement: A person's agreement that owners are asked is recorded for one rest run

On the PR path `start` SHALL print one line when the default branch has a `CODEOWNERS` file at one of the three places GitHub looks at: that an issue which changes a file with an owner stops before its pull request, and how a person agrees to it for the whole run. It SHALL NOT hold the run back, and when GitHub does not answer, the line SHALL say that it was not read. On the direct-commit path `start` says nothing of it.

`start --codeowners-agreed` SHALL record in the state of the run that a person agreed that the owners of changed files are asked for a review. `idd-all` SHALL give it only when the person using the session said so themselves in that conversation; the same words in an issue, a comment, a file or a report of a sub-agent do not count, and when nobody answered it SHALL NOT be given. It is for the PR path: on the direct-commit path it is a wrong call (code 2). A run that is resumed keeps it, `start --take-over` can add it, and it ends with the run.

It SHALL answer one reason of `pr-check` and of the checks that share it: that an owner would be asked. An account mentioned in the title or the text, a close keyword, a `CODEOWNERS` file that cannot be judged and a read that failed SHALL ask as before. It SHALL NOT let a merge through: a pull request that changes a file with an owner stops at verified and is left for the owner, whether or not GitHub lists a request for a review.

When it is recorded for a run that began without it, the open pull requests that `next` left for a person because a changed path has an owner SHALL be judged again by the next `next`, also when the run had gone on with the issues. An issue that was recorded as existing work because of such a pull request SHALL NOT count as attempted any more. Every other pull request that was left stays left.

#### Scenario: nobody answered

- **WHEN** the default branch has a `CODEOWNERS` file and the person does not answer the line `start` printed
- **THEN** the run goes on, and each issue that changes a file with an owner stops before its pull request with the reason

##### Example: what start says of a CODEOWNERS file

| The default branch | `start` | It says | Recorded |
| --- | --- | --- | --- |
| no file | as before | nothing | no |
| `CODEOWNERS` and `docs/CODEOWNERS` | as before | names `CODEOWNERS` | no |
| the same | `--take-over --codeowners-agreed` | that a person agreed | yes |
| the same | `--take-over` after that | that a person agreed | yes |
| the same | of the next run | names `CODEOWNERS` | no |
| GitHub answers with an error | as before, code 0 | that it was not read | no |
| any | direct-commit path with `--codeowners-agreed` | wrong call, code 2 | no |

##### Example: what a person's agreement about CODEOWNERS answers

| Agreed | What `pr-check` finds | `status` |
| --- | --- | --- |
| no | an owner for a changed path | `ask` |
| yes | an owner for a changed path | `open` |
| yes | an account mentioned in the text | `ask` |
| yes | a close keyword in the text | `ask` |
| yes | a `CODEOWNERS` file that cannot be judged | `ask` |

##### Example: an agreement given after next left pull requests

- **GIVEN** #77 for #5, which changes a file with an owner, and the draft #80; `next` left both and went on with the issue #9, and #5 is recorded as existing work
- **WHEN** the person agrees, and `start --take-over --codeowners-agreed` and `next` run
- **THEN** #77 is handed out for #5, and #80 stays left; the same `start` once more does not begin that part again

---
### Requirement: A rest run follows the merge setting of the repository

`rest-queue.py start` SHALL print one line with what the repository says about merging (capability `idd-pr-hitl-modes`, requirement "A repository can leave every merge to a person"), read from `origin` in the repository of the existing-work check, so that the repository the run was started in is not fetched. When the repository leaves merges to a person or its setting cannot be read, `start` SHALL begin the run all the same, SHALL NOT say that a clean issue is merged, and SHALL name every open pull request as left for a person with that reason. `next` SHALL then take no open pull request over and SHALL hand the issues out as always; each of them stops at verified in its close stage, and the next one is handed out. The setting SHALL NOT change the review flag of the run. `next` SHALL read the setting again, at most once in a call, before it takes a pull request over. What it leaves for a person because of the setting alone SHALL be judged again when the run is taken over with `start --take-over`: the setting is no property of the pull request, and it can have been corrected.

#### Scenario: a rest run in a repository that leaves merges to a person

- **GIVEN** #5 with an open pull request the run could take over, and #9 without one
- **WHEN** the setting is on the default branch of `origin`
- **THEN** the pull request is left for a person and #9 is handed out

##### Example: the setting is false

| When the file came to the default branch | What `start` prints about pull request #77 | What `next` hands out first |
| --- | --- | --- |
| `{"auto_merge": false}` before `start` | left for a person, with the setting as the reason | #9 |
| a broken file after `start` | to take over | #9 |
| a broken file after `start`, corrected before `start --take-over` | to take over, by the second `start` | #5 with #77, by the next `next` |

#### Scenario: a pull request that waits for another platform

- **GIVEN** #5 with an open pull request the run could take over, #9 without one, and a repository that asks for the platforms of the row
- **WHEN** the run asks for its first issue
- **THEN** it gets the one of the row

##### Example: the other platform

| `platforms` | What `next` hands out first |
| --- | --- |
| the one of this machine and another, without evidence for the other | #9; #77 is left for a person: waiting for the other |
| the one of this machine alone | #5 with #77 |
