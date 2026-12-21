## MODIFIED Requirements

### Requirement: Every open issue falls into exactly one class

`rest-queue.py` SHALL put every open issue of the repository into exactly one of nine classes by this ordered table, first match wins:

1. `outsider` — the account that opened the issue, the last editor of its body, the author of any of its comments, or an account that released the issue last has no write access to the repository, or one of these accounts cannot be read. A comment by a bot account does not count, as in the close stage, and neither does a release by one.
2. `tracker` — the issue carries the label `north-star` or `epic`.
3. `unreadable` — the body of the issue has text and GitHub returns no rendering of it that this helper can read.
4. `needs-person` — the issue body shows at least one open clarity row.
5. `parked` — the actionability gate puts the issue in its `parked` group.
6. `blocked` — the actionability gate puts the issue in its `blocked` group.
7. `meeting` — the latest trusted Diagnosis records the type `meeting`.
8. `verified` — the first `Phase` line that GitHub's rendering of the body shows outside code blocks has the value `verified`.
9. `candidate` — every other issue.

Only `candidate` issues are run. The table SHALL be held as ordered data, and the classification SHALL be a pure function of these inputs: author has write access, last editor has write access, every commenter has write access, every account that released the issue last has write access, tracker label present, body rendering readable, open clarity row present, gate group (`actionable`, `parked`, `blocked`, `undiagnosed`), Diagnosis type is `meeting`, phase is `verified`.

The input "last editor has write access" SHALL be true when the body was never edited (GitHub reports neither a last editor nor a time of a last edit), true when GitHub names the last editor and that account has write access, and false in every other case: a body that was edited by an account GitHub does not return is treated as edited by an account without write access.

An issue is released by one of four events, and this list is closed: the label `parking-lot` is taken off it, the label `epic` is taken off it, the label `north-star` is taken off it, or the issue is reopened. No other event counts because it resembles one of them: a label that is put on, another label that is taken off, a title that is changed and an issue that is closed are not releases. GitHub lets an account with the triage role, which has no write access, do each of the four. The input "every account that released the issue last has write access" SHALL be true when, for each of the four kinds, the issue has no such event or the newest one was set off by a bot account or by an account with write access; the newest event is the one with the latest time, and the name of a label is compared without regard to letter case. Only the newest event of a kind counts, whether or not the label is on the issue now. The input SHALL be false in every other case, and in each of these: GitHub has more label removals and reopenings of the issue than the read returned; an event of the read cannot be read (GitHub returns it as nothing) or names no label; an event of the four kinds has no time, so that it cannot be put in order; the newest event of a kind has no account. An older event of a kind without an account does not count once a newer one of that kind has an account. Such an issue is `outsider`, and the other issues are classified as usual. A person with write access makes the issue a candidate again by doing the release once more: putting the label back and taking it off, or closing and reopening the issue.

The label removals and the reopenings SHALL be read with the one query of the open issues (requirement "The open issues are read completely or not at all"), not by a further read per issue.

The four inputs about accounts SHALL be decided without reading the rendering of the body, so that an issue that holds text from an account without write access is `outsider` whatever its body renders to. For an issue whose body rendering is not readable, the inputs "open clarity row present" and "phase is `verified`" SHALL be false.

An issue that an earlier run left at the phase `verified` is listed and not run: it stopped at the last point where a person decides, and it continues when a person names it. Running such issues again is not part of this capability.

The judgements SHALL come from the existing implementations: open clarity rows from `scripts/lib/intent.py`, the gate group and the Diagnosis type from `scripts/lib/actionability.sh`, write access from `scripts/lib/ghread.py`, the latest trusted Diagnosis from `scripts/lib/ghread.py`, and the accounts that released an issue last from `scripts/lib/intent.py`, which reads a timeline event as the close stage reads it (one selection of an event for the query, one reading of its account). `rest-queue.py` SHALL NOT contain a second implementation of any of them.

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
