## ADDED Requirements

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

## MODIFIED Requirements

### Requirement: Every open issue falls into exactly one class

`rest-queue.py` SHALL put every open issue of the repository into exactly one of ten classes by this ordered table, first match wins:

1. `outsider` — the account that opened the issue, the last editor of its body, the author of any of its comments, or an account that released the issue last has no write access to the repository, or one of these accounts cannot be read. A comment by a bot account does not count, as in the close stage, and neither does a release by one.
2. `tracker` — the issue is a tracker by the one rule of the `north-star-tracker` capability: it carries the label `north-star` or `epic`, or the first `Phase` line that GitHub's rendering of its body shows outside code blocks has the value `tracking`.
3. `unreadable` — the body of the issue has text and GitHub returns no rendering of it that this helper can read.
4. `needs-person` — the issue body shows at least one open clarity row.
5. `parked` — the actionability gate puts the issue in its `parked` group.
6. `blocked` — the actionability gate puts the issue in its `blocked` group, or the issue waits for an issue it depends on (requirement "An issue waits for the issues it depends on").
7. `meeting` — the latest trusted Diagnosis records the type `meeting`.
8. `verified` — the first `Phase` line that GitHub's rendering of the body shows outside code blocks has the value `verified`.
9. `dependencies-unread` — what the issue depends on could not be read (the same requirement).
10. `candidate` — every other issue.

Only `candidate` issues are run. The table SHALL be held as ordered data, and the classification SHALL be a pure function of these inputs: author has write access, last editor has write access, every commenter has write access, every account that released the issue last has write access, tracker (by label or by the `Phase` line), body rendering readable, open clarity row present, gate group (`actionable`, `parked`, `blocked`, `undiagnosed`), waits for an open issue, Diagnosis type is `meeting`, phase is `verified`, dependencies unread. The dependencies SHALL be read only for an issue that no other input holds back; for the others both inputs about them are false. `dependencies-unread` SHALL be listed only when an issue is in it.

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

In each row above the issue waits for no issue, and its dependencies could be read.

##### Example: where a dependency decides

The accounts of every row have write access and the body can be read.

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

---

### Requirement: The open issues are read completely or not at all

`rest-queue.py` SHALL read all open issues with one paginated GraphQL query. For an issue that has more comments than the query returned, it SHALL read all comments of that issue before choosing its latest trusted Diagnosis; when that second read returns fewer comments than the query said the issue has, the read has failed. When any page fails, a response lacks an expected field, a permission read fails for a reason other than the account not being found, or an `actionability.sh` function reports misuse, the command SHALL exit with code 3, print one reason line on stderr, and SHALL NOT print a list on stdout.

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
9. Nothing that can be seen now would stop the close stage later: every commit names the issue or brings nothing of its own, none has a close keyword next to an issue reference, `.github/workflows` and `.github/actions` are not changed, no workflow publishes on a push to the default branch, that branch has no merge queue, and `pr-check` does not ask a person (a CODEOWNERS file, an account mentioned in the title or the text, a close keyword there). The functions are those of `close-stage.py`.
10. GitHub says that it can be merged without a conflict, asked again a few times while GitHub has not worked it out.
11. The existing-work check answers `resume` for the issue and finds no other pull request and no other branch. A pull request that the Current Status of the issue names (E7) is another one, unless the author of the issue cannot write to the repository. The check is asked to read up to 1000 pull requests of each of its two lists; when a list is longer and the rest of it could hold work on the issue, the pull request is left for a person with that reason.
12. Its branch on `origin` is at the commit the list named.
13. In the repository at `--cwd` nothing says that someone works on the issue: no working tree has a branch of the issue checked out; no local branch of the issue, and no commit of it on another local `idd/` branch, holds a commit that the pull request does not have; nothing is at the place of the directory of the issue, or of a clone `idd-implement` made for it, in the main working tree or where `idd-clone.py create --dir` recorded it (`idd-clone-places`); no clone of the issue is recorded that is not at its place now, because it may have been moved with commits that are nowhere else; and no record of an `/idd-all` run of the issue is there that is less than 24 hours old and has no result. When the record of those clones cannot be read, the pull request is left for a person. A run on another machine is not seen; there the merge at the verified commit only, and a push that never overwrites a commit, protect its work.
14. No record says that its head commit failed its CI: such a commit is run again only when a person asks for it (#517), and nobody asked here. The records are: in the state folder of each working tree of the repository at `--cwd`, the failures in the run state of the issue, its result when it names this commit as one that failed (`ci_failed_commit`) or names none and says that a person has to ask (`rerun` is `person`), and what the CI gate stored for this commit; and the newest trusted comment on the issue that opens with `## Local CI:` and names this commit, when it says anything but `pass`. A record that is there and cannot be read holds the pull request back.

The title of a pull request leaves the merge to a person when it holds `WIP`, `DNM`, `do not merge` or `don't merge` as words of their own, or `Draft` or `Hold` as a tag: in brackets, or at the beginning with a colon after it (or alone). Letter case, full-width punctuation and the form of the apostrophe do not count. The list is closed (`scripts/lib/openpr.py`).

The text of a pull request leaves the merge to a person when it holds one of these, without regard to letter case and line breaks: `this run carries --review`, `a Claude Code cloud session: it never merges`, `will not merge this PR`, `a person decides`, `ready to merge`; or a line that begins with `Verify gate` and says neither that `/idd-all` merges the pull request next nor that a later rest run may fix the findings on this branch and merge it. The list is closed (`scripts/lib/openpr.py`). It covers what `idd-all` writes now, what its earlier versions wrote, and what `idd-implement` and `idd-all-chain` write; a text of an earlier version that a run with `--review` could have written is left for a person as well. `idd-all` SHALL write the sentence about a later rest run only when the gate says `not_clean`, the run has no stop mode and no `--review` and is not in a cloud session, and the report has no finding that waits for a decision, no Rejected finding, no serious Follow-up and no process gap. It SHALL write the words about `--review` or the cloud session into every pull request of such a run, whatever the verify gate said. A person who asks for a wait in other words is not understood: a draft, a label or a comment on the pull request holds it back.

Rule 1 as to the branch and the base, rules 2, 3, 7, 8 and 14, rule 6 as to who touched the pull request, and the answer of `pr-check` SHALL hold again when the close stage begins and right before the merge, with the same functions and counted from the same time, which the run state keeps with the issue; a pull request that `pr-check` asked about is not merged. For rule 14 the close stage reads the state folder of its own directory and that of the working tree the run was started in, and the result an earlier close stage of the run left: a failure of this very run counts, and the result keeps naming the commit whatever a later call stops on. The run SHALL go on only with the pull request that was handed out. `close-stage.py push` SHALL push only while that pull request is open, rule 1 as to the branch and the base, rules 2, 3 and 7 and rule 6 as to who touched the pull request hold, and its branch is on `origin` at a commit that is part of what is pushed, and SHALL have git hold the push to that commit (a lease; since the commit is part of what is pushed, nothing is overwritten); `close-stage.py run` SHALL merge only when it is the one open pull request from its branch. Neither SHALL open a pull request for such an issue or make its branch again: the issue stops with the reason.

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
| the default branch has a workflow that publishes on push, a CODEOWNERS file or a merge queue; the text mentions `@alice` or closes #9 | goes on with the issues | each of these |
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
