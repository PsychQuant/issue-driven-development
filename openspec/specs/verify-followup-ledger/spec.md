# verify-followup-ledger Specification

## Purpose

Defines the follow-up ledger: one comment on each verified issue that records, across verify rounds, which follow-up finding was filed as which issue. It exists so that a later round of `idd-verify` does not file a second issue for a finding an earlier round already filed.

## Requirements

### Requirement: The ledger comment carries its data on the first line

A ledger comment SHALL begin with a single line of the form `<!-- idd:followup-ledger v1 <JSON> -->`, where the JSON object holds a `rounds` list and a `rows` list. The second line SHALL be the heading `### Follow-up Findings Filed`, with no version and no issue number in it. Below the heading the comment SHALL hold a table with the columns `ID`, `Severity`, `Finding`, `Issue`, `First`, `Last`, `Note`, one line that names the report of every round, and the audit lines of the latest round only. `followup-ledger.py` SHALL read the rows from the JSON on the first line and SHALL NOT read them from the table. In the JSON the characters `<`, `>`, `&` and `@` SHALL be written as `\u003c`, `\u003e`, `\u0026` and `\u0040`. In the `Finding` column a `|` SHALL be written as `\|`, an `@` SHALL be written as the full-width `＠` so that GitHub reads no mention in it, a `<` SHALL be written as the full-width `＜` so that no title opens an HTML comment or a tag (on GitHub a `<!--` in a cell hides everything after it, the rest of the table and the audit lines included), a line break SHALL be replaced by a space and a run of whitespace by one space, and a title longer than 120 characters SHALL be cut at 120 characters and followed by `…`. The `Note` column SHALL show a reason whole, with the same replacements and no cut. The audit lines SHALL show a title and a reason with the same replacements, so that below its first line the comment holds no `<`. The replacement is a character and not the entity `&lt;`, which GitHub shows as written inside a code span. The JSON on the first line keeps the title and the reason as they were given. For a row with the outcome `pending` the `Note` column SHALL show `being filed: key <N>-F<n>`, where `<N>` is the number of the verified issue: the key without the comment signs, which would hide it. The keys of a row SHALL be written in one fixed order, so that the same rows give the same first line.

The audit lines of the latest round SHALL use the literals of `references/ic-r011-checkpoint.md` section 4.2. The lines are derived from the rows: a row whose first round is the latest round is new in that round, and a row whose last round is the latest round and whose first round is earlier was matched in it. When one or more rows have the outcome `pending` the lines SHALL include one line `Pending: ` followed by each of them as `F<n> (key <N>-F<n>)`, separated by `, `, whatever round recorded them: the line states what is still open. When the latest round added no row, filed no issue for an existing row and recorded no row as pending the lines SHALL include `(none surfaced)`. When the latest round matched one or more existing rows the lines SHALL include one line `Already tracked: ` followed by each matched row as `F<n> (#<issue>)`, separated by `, `; a matched row without an issue is written as `F<n>`.

#### Scenario: A ledger with two rows is rendered

- **WHEN** `followup-ledger.py apply` writes a ledger that holds two rows after its second round
- **THEN** the first line of the output is the marker with the JSON, the second line is the heading, and the table has one line for each row

##### Example: two rows after the second round

- **GIVEN** a ledger with row `F1` (issue 778, first round 1) from report 7717807400
- **WHEN** `apply` runs with `--report-id 7724000001` and decisions `{"matched": ["F1"], "new": [{"key": "1", "severity": "LOW", "title": "retry | loop", "issue": 801, "outcome": "filed"}], "bypass": null}`
- **THEN** the output holds the table lines `| F1 | — | <title of F1> | #778 | R1 | R2 |  |` and `| F2 | LOW | retry \| loop | #801 | R2 | R2 |  |`, the line `Filed: #801`, and the line `Already tracked: F1 (#778)`

##### Example: a title that would end the comment early

- **GIVEN** a new finding whose title is `drop --> and <b>`
- **WHEN** `apply` writes the ledger
- **THEN** the first line of the output contains `\u003e` and `\u003c`, contains exactly one `-->`, and `read` on that output returns the title `drop --> and <b>`

##### Example: a title that looks like a mention

- **GIVEN** a new finding whose title is ``uses `@State` and @MainActor``
- **WHEN** `apply` writes the ledger and the file is passed to `gh-egress.sh comment` and to `gh-egress.sh edit-comment` without `--mention-attested`
- **THEN** both calls reach `gh`, the file holds no `@`, and `read` on it returns the title unchanged

##### Example: a title that would hide the rest of the table

- **GIVEN** no ledger, a new finding filed as issue 804 whose title is `see <!-- here`, and a new finding with the outcome `not-filed`, the title `a <details> block` and the reason `refused: <script> in the body`
- **WHEN** `apply` writes the ledger
- **THEN** the table lines are `| F1 | LOW | see ＜!-- here | #804 | R1 | R1 |  |` and `| F2 | LOW | a ＜details> block | — | R1 | R1 | not filed: refused: ＜script> in the body |`, the audit lines are exactly `Filed: #804` and `Not filed: a ＜details> block — refused: ＜script> in the body`, the output holds no `<` below its first line and exactly one on it, and `read` on that output returns both titles and the reason unchanged


<!-- @trace
source: idd-766-ledger-cell-angle-bracket
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/scripts/followup-ledger.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->

---
### Requirement: The current ledger is the newest marked comment by an account with write access

`followup-ledger.py read` SHALL treat a comment as a ledger only when its first non-empty line begins, at the first column and with no indentation, with `<!-- idd:followup-ledger v1 ` and its author can write to the repository. Write access SHALL be decided in two steps, both of which must pass: the `author_association` of the comment is `OWNER`, `MEMBER` or `COLLABORATOR`, a first filter that costs no call; and the permission GitHub reports for the author (`ghread.can_write`) is write access. The association alone SHALL NOT be taken as write access: a member of an organisation is `MEMBER` on a repository the member can only read. The permission SHALL be asked at most once for each login in a run, and only for the author of a comment that passes the first filter and is a candidate: a comment whose first non-empty line begins with the marker, or with the heading of a comment without the marker. A login that could not be a login of GitHub SHALL NOT be put into a request and is not trusted. When the permission of such an author cannot be read, the comment SHALL NOT be treated as absent: `read` SHALL print status `error`, no rows, `legacy` as `null` and a reason that names the account, and exit 3, so that nothing is filed for that verified issue in the round. Among those comments the one created last SHALL be the current ledger. With no such comment `read` SHALL print status `none` and exit 0. `read` SHALL print `writer`: `true` when the session account can write to the repository, `false` when it cannot, and `null` when its login or its permission cannot be read. `read` SHALL NOT need the login of the session to return the rows and `legacy`: when the login cannot be found it SHALL print them as usual, with `editable` as `null` and the cause in `reason`, and exit with the code the ledger alone decides. `apply`, which chooses between `create` and `edit`, SHALL print status `error` and exit 3 when the login cannot be found. When the JSON on the first line of the current ledger cannot be parsed or does not hold the `rounds` and `rows` lists, `read` SHALL print status `error` with a reason and exit 3, and SHALL NOT fall back to an older ledger.

#### Scenario: Marked comments from several authors

- **WHEN** an issue holds marked comments from accounts with and without write access
- **THEN** `read` returns the newest one whose author has write access and ignores the others

In the examples of this specification the accounts `alice`, `bob` and `carol` can write to the repository, the account `reader` can only read it, and the permission of the account `ghost` cannot be read.

##### Example: which comment is the current ledger

| Comments on the issue (oldest first) | status | comment_id |
| --- | --- | --- |
| marker on line 1, association `NONE` | none | null |
| marker quoted on line 5 of a comment by `OWNER` | none | null |
| id 10 marked by `OWNER`; id 20 marked by `COLLABORATOR` | found | 20 |
| id 10 marked by `OWNER`; id 20 marked by `CONTRIBUTOR` | found | 10 |
| id 10 marked by `OWNER` with valid JSON; id 20 marked by `OWNER` with `{not json` | error | 20 |

##### Example: an indented example is neither a ledger nor an unmarked comment

- **GIVEN** a ledger comment by `OWNER` (id 20) with row `F1`, a newer comment by `OWNER` whose two lines are indented by four spaces and hold a marker with empty lists and the heading, and a third comment by `OWNER` whose lines are indented by four spaces and hold the heading and `Filed: #42`
- **WHEN** `read` runs
- **THEN** `comment_id` is 20, the rows are `F1`, and `legacy` is `[]`

##### Example: an association is not write access

| Comments on the issue (oldest first) | `--me` | status | comment_id | legacy | writer |
| --- | --- | --- | --- | --- | --- |
| id 10 marked by `alice` (`OWNER`); id 20 marked by `reader` (`MEMBER`); id 21 by `reader` (`MEMBER`) without the marker, `Filed: #901` | `alice` | found | 10 | `[]` | true |
| id 20 marked by `reader` (`MEMBER`) | `alice` | none | null | `[]` | true |
| id 10 marked by `alice` (`OWNER`); id 20 marked by `ghost` (`MEMBER`) | `alice` | error, exit 3, the reason names `ghost` | null | null | null |
| id 10 marked by `alice` (`OWNER`); id 20 by `ghost` (`MEMBER`) without the marker, `Filed: #901` | `alice` | error, exit 3 | 10 | null | true |
| id 10 marked by `alice` (`OWNER`); id 20 marked by `carol` (`COLLABORATOR`) | `reader` | found | 20 | `[]` | false |
| the same two comments | `ghost` | found | 20 | `[]` | null |

- **GIVEN** five comments: three by `alice` (`OWNER`), of which two are marked and one begins with the heading and has no marker; one marked by an account with association `NONE`; and one by `carol` (`COLLABORATOR`) that is an ordinary comment
- **WHEN** `read` runs with `--me bob`
- **THEN** the permission is asked exactly twice, once for `alice` and once for `bob`


<!-- @trace
source: idd-771-ledger-write-access
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/scripts/followup-ledger.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->

---
### Requirement: Row identifiers are issued once and rows are never removed

`followup-ledger.py apply` SHALL give every new row the identifier `F<n>`, where `n` is one more than the highest number among the existing rows, or 1 when there are none. It SHALL NOT change the identifier or the first round of an existing row, SHALL NOT change the issue of a row that has one, and SHALL NOT remove a row. For a row named in `matched` it SHALL set the last round to the current round when that is later than the row's last round, and SHALL leave the last round unchanged otherwise: the last round never moves back. `apply` SHALL print status `error`, exit 3 and write no output file when `matched` names an identifier that is not in the ledger, when an entry of `new` has the outcome `skipped-a` with an issue number, or when an entry has the outcome `filed`, `parked-b` or `parked-c` without a positive issue number.

#### Scenario: A round with no follow-up finding

- **WHEN** `apply` runs for a new report with empty `matched` and empty `new` on a ledger that holds rows
- **THEN** every row is kept unchanged, the round is added, and the audit lines hold `(none surfaced)`

##### Example: three rows survive an empty round

- **GIVEN** a ledger with rows `F1`, `F2`, `F3`, all with last round 1
- **WHEN** `apply` runs with `--report-id 7724000001` and decisions `{"matched": [], "new": [], "bypass": null}`
- **THEN** the output holds the same three rows with last round 1, the `Rounds:` line names two reports, and the audit lines are exactly `(none surfaced)`

##### Example: identifiers continue after the highest one

- **GIVEN** a ledger with rows `F1` and `F4`
- **WHEN** `apply` adds two new findings filed as issues 810 and 811
- **THEN** the result's `assigned` is `[{"id": "F5", "issue": 810}, {"id": "F6", "issue": 811}]`

##### Example: decisions that are refused

| Decisions | status | output file |
| --- | --- | --- |
| `matched` holds `F9`, the ledger has `F1` only | error | not written |
| a new entry with outcome `skipped-a` and issue 812 | error | not written |
| a new entry with outcome `filed` and issue `null` | error | not written |

##### Example: an earlier report applied again does not move a row back

- **GIVEN** a ledger with three rounds whose reports are 7717807400, 7724000001 and 7724000002, and row `F1` with last round 3
- **WHEN** `apply` runs with `--report-id 7724000001` and `F1` in `matched`
- **THEN** the result's `round` is 2 and the table line of `F1` still ends with `| R1 | R3 |  |`

---
### Requirement: A round is identified by its verify report

The `rounds` list SHALL hold one entry for each verify report, identified by the id of the report comment, numbered from 1 in the order the entries were added. When a round posts one master report and pointer comments to it (PR mode, where the master is a comment on the pull request, and a cluster of issues that share one report), the id SHALL be that of the master comment, the same for the ledger of every verified issue of the round, and never the id of a pointer comment: a rerun that took another comment's id would be counted as a second round. When `apply` is given a report id that is already in the list it SHALL reuse that round and SHALL NOT add a round. Every entry of `new` SHALL carry a `key`, 1 to 40 letters, digits, `.`, `_` or `-`, that names the finding within its report; `apply` SHALL refuse an entry without one and two entries with one key, and SHALL store the key in the row. An entry whose key equals that of a row first seen in the same round is that row: `apply` SHALL NOT add a row for it, whatever the title, the issue or the outcome of that row has become since. It SHALL NOT take the issue, the outcome or the reason of such an entry, and SHALL say so in `reason` when the entry gives a result the row did not get: an issue while the row has none; an issue other than the row's, or the row's issue with another outcome; `skipped-a` or `not-filed` while the row is pending, recorded in this round or an earlier one; `pending` while the row is `skipped-a`; or, for a row that is `skipped-a` or `not-filed`, the other one of the two, or another reason while `retitle` never changed the row. The last four are said only when neither `pending` nor `not_filed` of the same decisions names the row, and the last three only when no later round has seen it. The text SHALL begin with `not taken from new` and SHALL name each such row and what belongs into `filed`, `not_filed` or `pending`, or, for a row that keeps what it has, the issue and the outcome, or the outcome, it keeps; the status stays `ok`, the exit code 0, and the ledger is written as without the entry's result. Any other entry, such as one that says `pending` for a row whose filing was refused since, or that nothing was filed for a row that has moved on, is the report applied again as it was written: `reason` SHALL then be empty. `apply` SHALL refuse an entry of `new` whose issue number is already the issue of a row and whose key matches no row of the round. `apply` SHALL refuse an entry of `new` whose key is in `seen` of the round: an earlier run of the report matched that finding to a row. Two entries of one run with one title and two keys are two rows.

A finding that matched an existing row, or an issue listed in `legacy`, has no row of its own to carry its key. The decisions MAY hold `keys`, an object from the key of such a finding to the identifier of the row it matched, or to the number of the issue of `legacy` it matched. `apply` SHALL store each pair in the entry of the round as `seen`, an object from key to row identifier, with the keys written in sorted order, and SHALL omit `seen` from an entry that has none; a ledger written before `seen` existed SHALL be read as before. `apply` SHALL refuse `keys` that is not an object, a key that is not a key, a value that is neither a row of the ledger nor an issue a row holds after the import, a key that an entry of `new` of the same decisions or a row first seen in that round also carries, and a key that an earlier run of the report gave to another row. `read` SHALL print status `error` when `seen` names a row that is not in the ledger. When the report of the round is already in `rounds`, a finding whose key is in `seen` of that round is the finding that matched that row: `idd-verify` SHALL NOT judge it again and SHALL write it as it was written before.

#### Scenario: Step 5b is run twice for one report

- **WHEN** `apply` is run a second time with the report id and the decisions of the run before, on the ledger that run produced
- **THEN** the output of the second run equals the ledger it was given

##### Example: the same report applied twice

- **GIVEN** the output of `apply --report-id 7724000001` with one new finding filed as issue 801 and one new finding with outcome `skipped-a` titled `statistical race`
- **WHEN** `apply` runs again on that output with the same report id and the same decisions
- **THEN** the second output is byte-for-byte equal to the first and the result's `round` is the same number

##### Example: two findings of one round with one title

- **GIVEN** a ledger with row `F1` from round 1
- **WHEN** `apply` runs for a second report whose `new` holds two entries with the outcome `skipped-a`, the title `flaky` and the keys `k1` and `k2`, and then runs again with that report and those decisions on its own output
- **THEN** the first result's `assigned` is `[{"id": "F2", "issue": null}, {"id": "F3", "issue": null}]`, the second result's `assigned` is `[]`, and the second output is byte-for-byte equal to the first

##### Example: an earlier round applied again after a later round filed its row

- **GIVEN** a ledger made by round 1, whose `new` held one entry with the outcome `skipped-a` and the title `flaky`, and then by round 2, whose `filed` gave that row issue 805
- **WHEN** `apply` runs again with the report and the decisions of round 1
- **THEN** `assigned` is `[]` and the output is byte-for-byte equal to the ledger it was given

##### Example: a renamed row is found again by its key

- **GIVEN** a ledger made by round 1, whose `new` held one entry with the key `k1`, the outcome `skipped-a` and the title `flaky`, and then by round 2, whose `retitle` gave that row the title `flaky under load`
- **WHEN** `apply` runs again with the report and the decisions of round 1
- **THEN** `assigned` is `[]` and the row still has the title `flaky under load`; an entry of `new` without a key, two entries with one key, and an entry with a new key that names issue 778, the issue of row `F1`, are each refused with status `error` and no output file

##### Example: a report applied again knows which row each finding matched

- **GIVEN** a ledger with row `F1` (issue 778) and row `F2` (no issue, outcome `skipped-a`), both from round 1
- **WHEN** `apply` runs for a second report with decisions `{"matched": ["F1"], "keys": {"3": "F1", "4": "F2"}, "pending": ["F2"], "new": [], "bypass": null}`, and then again with that report and those decisions on its own output
- **THEN** `read` on the first output returns `{"3": "F1", "4": "F2"}` as `seen` of round 2 and no `seen` for round 1, and the second output is byte-for-byte equal to the first; with no ledger and an unmarked comment that filed #778 and #779, decisions `{"matched": [], "legacy": [778], "keys": {"4": 778}, "new": []}` give round 1 the `seen` `{"4": "F1"}`; `keys` that names `F9`, that names issue 4242, that is a list, that holds the key `a b`, or whose key an entry of `new` also carries is refused with status `error` and no output file, and so is `{"3": "F2"}` applied for the second report after `{"3": "F1"}`, and so is an entry of `new` with the key `3` applied for the second report after it, while the same entry applied for a third report is accepted; a ledger whose round has `seen` `{"3": "F9"}` and no row `F9` is read with status `error`

##### Example: Step 5b names the comment a round is identified by

- **GIVEN** the text of Step 4 and of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** they are searched for where the report id comes from
- **THEN** one line of Step 5b says that the report id is the number after `#issuecomment-` in the address Step 4 printed, that with a master and pointers it is the master's, that every verified issue of the round uses the same number, and that a pointer's id is not used; and Step 4 captures the address of the master as `MASTER_URL` and, in PR mode, posts the master to the pull request and a pointer to every issue

#### Scenario: A result is written into new for a row that is recorded already

- **GIVEN** a row this report recorded as pending, and the issue that was then created for it
- **WHEN** the caller writes the number of the issue into the entry of `new` in place of `filed`, and runs `apply` again
- **THEN** the row stays pending, and `reason` says that the entry was not taken and that the number belongs into `filed`

##### Example: what apply says about an entry it does not take

| The row `F1` | Its entry of `new` in the next run | `reason` |
| --- | --- | --- |
| pending | issue 27, `filed` | begins with `not taken from new`, holds `put {"id": "F1", "issue": 27} into filed` |
| pending | issue 27, `parked-b` | the same with `"outcome": "parked-b"` in the entry |
| pending | no issue, `not-filed` with a reason | holds `into not_filed` with that reason |
| pending | no issue, `not-filed`, and `not_filed` or `pending` names `F1` | empty |
| issue 801, `filed` | issue 27, or issue 801 with `parked-c` | says that it keeps issue #801 with the outcome filed |
| pending, or issue 801 | no issue, `pending` | empty |
| issue 801 | no issue, `skipped-a` | empty |
| `skipped-a` | no issue, `pending` | holds `put "F1" into pending` |
| `skipped-a` | no issue, `not-filed`, or `skipped-a` with another reason | says that it keeps the outcome skipped-a |
| `not-filed` | no issue, `not-filed` with another reason | says that it keeps the outcome not-filed |
| `not-filed` | no issue, `pending` | empty |
| `skipped-a`, its reason changed by `retitle`, now or before | the entry as it was recorded | empty |
| `skipped-a`, seen again by a later round | no issue, `pending` | empty |
| pending, recorded by a later round | no issue, `skipped-a` | empty |
| pending | no issue, `pending`, and `filed` gives `F1` issue 801 | empty |

In every row of the table the status is `ok` and the exit code 0.


<!-- @trace
source: idd-777-seen-key-is-not-new
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/references/followup-ledger.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/followup-ledger.py
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->

---
### Requirement: Issues filed in comments without the marker are imported

On every `apply`, `followup-ledger.py` SHALL read the comments whose author can write to the repository, decided in the two steps that decide it for the current ledger, whose first non-empty line begins, at the first column and with no indentation, with `### Follow-up Findings Filed`, and in which no line outside a fenced code block begins, at the first column, with the marker: a marker shown as an example inside a code block does not make the comment a marked one. It SHALL read only the lines between that heading and the next heading line (up to three spaces, one to six `#`, then whitespace or the end of the line), and SHALL skip the lines inside a fenced code block: a block opened by three or more backticks or tildes, indented by up to three spaces, ends only at a line of the same character, at least as many of them, and nothing else. It SHALL also skip a line that begins with four spaces or with a tab, which Markdown shows as code: such a line is an example. A line indented by up to three spaces is read. From a line that begins with `Filed: ` (after leading whitespace and a `- ` list marker) it SHALL take only the numbers of the list `#<number>, #<number>…` that follows directly, and SHALL NOT take a number that appears later on the line. From a line that begins with `Skipped: (b)` or `Skipped: (c)` it SHALL take the number after `filed as #`. Imported rows are added in ascending order of issue number, before the new rows of the round. For each number that is not the issue of a row it SHALL add one row with that issue, first and last round 0, and the title given for that number in the `--titles` file, or an empty title when the file is absent or does not hold the number. It SHALL list the added numbers in the result's `imported`. A row with first round 0 is shown in the table with `earlier` in the `First` and `Last` columns until a round matches it. `followup-ledger.py` SHALL NOT produce an edit of a comment without the marker.

An imported row gets its identifier during `apply`, so a finding that matches an issue listed in `legacy` cannot be named in `matched`. Its issue number is given in the list `legacy` of the decisions, once however many findings match it. `apply` SHALL then set the last round of the imported row to the current round, SHALL keep its first round 0 and its title, and SHALL NOT list it in `assigned`; it SHALL refuse a number in that list that is the issue of no row after the import. A number of `legacy` that `filed` gives to a row SHALL NOT be imported as a row of its own.

#### Scenario: The first round after upgrading

- **WHEN** an issue holds one comment without the marker that filed three issues, and no ledger
- **THEN** `apply` writes a ledger whose rows include those three issues, with action `create`

##### Example: an unmarked comment is imported once

- **GIVEN** a comment by `OWNER` whose lines are `### Follow-up Findings Filed`, `Filed: #778, #779` and `Skipped: (b) infeasible — filed as #790 with parking-lot label`, and a comment by an account with association `NONE` whose lines are `### Follow-up Findings Filed` and `Filed: #999`
- **WHEN** `apply` runs with a `--titles` file `{"778": "cache key"}` and then runs again for a second report on its own output
- **THEN** the first result's `imported` is `[778, 779, 790]`, row `F1` has the title `cache key`, rows `F2` and `F3` have an empty title, no row has issue 999, and the second result's `imported` is `[]`

##### Example: a finding that matches an imported issue

- **GIVEN** no ledger, and a comment by `OWNER` without the marker whose lines are `### Follow-up Findings Filed` and `Filed: #778, #779`
- **WHEN** `apply` runs with a `--titles` file `{"778": "cache key"}` and decisions `{"matched": [], "legacy": [778, 778], "new": [], "bypass": null}`
- **THEN** `imported` is `[778, 779]`, `assigned` is `[]`, the table holds the line `| F1 | — | cache key | #778 | earlier | R1 |  |`, and the audit lines are exactly `(none surfaced)` and `Already tracked: F1 (#778)`

##### Example: only the lines of the section are imported

- **GIVEN** three comments by `OWNER` that begin with `### Follow-up Findings Filed`: one with `Filed: #778`, then a heading `### Format example`, a fenced block holding `Filed: #999`, and `Filed: #998`; one with a fenced block holding `Filed: #997` followed by `Filed: #779`; and one whose second line begins with the marker, followed by `Filed: #996`
- **WHEN** `read` runs
- **THEN** `legacy` is `[778, 779]`

##### Example: a code block, an indented heading and a number in the text

- **GIVEN** a comment by `OWNER` that begins with `### Follow-up Findings Filed`, then a block opened by four backticks that holds a line of three backticks and `Filed: #995` and is closed by four backticks, then a block opened by three backticks that holds a line `~~~` and `Filed: #994`, then a line `  ### Indented heading` and `Filed: #993`; and a second comment with the lines `Filed: #801 — retry loop (see #42)`, `Filed: #802, #803 (via legacy 3-option ask)`, `Filed #804` and `Skipped: (b) infeasible — filed as #805 with parking-lot label, like #43`
- **WHEN** `read` runs on each
- **THEN** `legacy` is `[]` for the first and `[801, 802, 803, 805]` for the second

##### Example: an indented example and a marker inside a code block

- **GIVEN** three comments by `alice` (`OWNER`) that begin with `### Follow-up Findings Filed`: one with the lines `Filed: #778`, an empty line, `Filed: #992` indented by four spaces, `Filed: #991` indented by a tab, an empty line, and `Filed: #779` indented by three spaces; one with `Filed: #778`, then a fenced block that holds a line beginning with the marker, then `Filed: #779`; and one with `Filed: #778`, a fenced block that is closed, and after it a line beginning with the marker
- **WHEN** `read` runs on each
- **THEN** `legacy` is `[778, 779]` for the first, `[778, 779]` for the second and `[]` for the third


<!-- @trace
source: idd-777-ledger-round4-leftovers
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/scripts/followup-ledger.py
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->

---
### Requirement: Only a ledger posted by the session account is rewritten in place

The result of `apply` SHALL state the action `edit` with the id of the current ledger when the author of the current ledger is the login the session uses, and the action `create` otherwise, including when there is no ledger. With the action `create` the output SHALL hold every row of the current ledger. `followup-ledger.py` SHALL NOT run a command that writes to GitHub. `idd-verify` SHALL post the output with `gh-egress.sh comment` for the action `create` and with `gh-egress.sh edit-comment` for the action `edit`, and SHALL NOT write the ledger with a direct `gh api` call.

A ledger that the session account posted before an `/idd-all` run began and rewrote during the run SHALL NOT make `check_others` stop the run.

#### Scenario: The ledger was posted by another maintainer

- **WHEN** the current ledger was posted by an account other than the session account
- **THEN** `apply` reports the action `create` and its output holds all rows of that ledger

##### Example: which action apply reports

| Current ledger | `--me` | action | comment_id |
| --- | --- | --- | --- |
| none | `alice` | create | null |
| id 20 by `alice` | `alice` | edit | 20 |
| id 20 by `bob` (association `MEMBER`), two rows | `alice` | create, output holds both rows | null |

##### Example: a rewritten ledger does not stop the close stage

- **GIVEN** a run that began at `2026-12-15T05:00:00Z` with the session account `alice`, and a ledger comment by `alice` created at `2026-12-14T09:00:00Z` and updated at `2026-12-15T05:20:00Z`
- **WHEN** `check_others` is called with that comment and an open issue with no edits and no timeline events
- **THEN** it returns without raising, and it raises when the same comment's login is `bob`

---
### Requirement: idd-verify consults the ledgers before it files a follow-up issue

In Step 5b `idd-verify` SHALL run `followup-ledger.py read` for every verified issue before it files any follow-up issue, and SHALL decide which verified issue each finding belongs to before it files any. The coordinator SHALL compare each finding classified `Follow-up` with the rows of all those ledgers and with the issues listed in `legacy`. A finding that the coordinator judges to be the same defect as an existing row that has an issue, or as an issue listed in `legacy`, SHALL be recorded as matched and SHALL NOT be filed again; a finding that matches a row without an issue SHALL first be compared with `legacy`: when an issue listed there is the one an earlier round filed for it, no issue SHALL be filed and that number SHALL be written to `filed` with the id of the row; otherwise it SHALL go through the IC_R011 checkpoint like a new finding, SHALL be recorded as pending before its issue is created when the checkpoint decides to file it, SHALL be written to `filed` with the id of that row when the issue is filed and to `matched` when the checkpoint skips it; a finding that matches a row with the outcome `pending` SHALL NOT go through the checkpoint and SHALL NOT be filed; when several findings of one round match the same row without an issue, only the first SHALL go through the checkpoint and the others SHALL be written to `matched`; a match with an issue listed in `legacy` SHALL be written to the ledger of the verified issue whose `legacy` lists it; when the coordinator is not sure, the finding SHALL be treated as new. A new finding goes through the IC_R011 checkpoint unchanged. Each finding SHALL be one entry: `idd-verify` SHALL NOT merge several findings of a round into one before it files them. A row that the round's report judges not valid SHALL be written to `refuted`, unless a `Follow-up` finding of the same round matches it, in which case it SHALL NOT be written to `refuted` and SHALL be handled as any matched row is. When the report of the round is already in `rounds`, a finding whose key equals that of a row first seen in that round SHALL NOT go through the checkpoint again and SHALL be written to `new` as before. An issue of `legacy` SHALL fill a row of the same verified issue only, and one row only. When one finding matches both an issue listed in the `legacy` of another verified issue and a row without an issue of its own verified issue, the match with `legacy` SHALL decide: no issue SHALL be filed, the number SHALL be written to the list `legacy` of the ledger whose `legacy` lists it, and the row of its own ledger SHALL be written to `matched` and SHALL NOT be filled with that number. Every finding classified `Follow-up` SHALL get a row: a finding whose filing was refused before a request was sent already has a pending row, and SHALL be recorded through `not_filed` with the id of that row and, as its reason, the line the command printed, on one line and cut to 200 characters; a finding that matches a row without an issue and is skipped again SHALL be written to `matched`, never to `new`; and when a bypass skips the round as a whole each finding that matches no row and no issue of `legacy` SHALL be written to `new` with the outcome `skipped-a` and a reason, while the findings that match are written to `matched` and `legacy` as in any round. `idd-verify` SHALL NOT post a comment on a follow-up issue to say that its finding appeared again.

When several issues share one report, a new row SHALL be written to the ledger of the issue whose section of the report holds the finding, and a finding that belongs to no section SHALL be written to the ledger of the verified issue with the lowest number, compared as integers. Each finding SHALL be written to exactly one ledger.

When a round has no finding classified `Follow-up`, `idd-verify` SHALL still run `apply` for a verified issue that has a ledger or a non-empty `legacy`, and SHALL post no follow-up comment on a verified issue that has neither. That is the one case in which a verified issue gets no ledger: an empty ledger is not created.

#### Scenario: The second round repeats a finding of the first

- **WHEN** the second verify round of an issue reports a finding that the coordinator judges to be the same as row `F1` of the issue's ledger
- **THEN** no issue is filed for it, the ledger is rewritten with the last round of `F1` set to 2, and the issue of `F1` receives no comment

##### Example: Step 5b names the ledger steps in order

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for `followup-ledger.py" read`, the sentence that an uncertain match is treated as new, `followup-ledger.py" apply`, and `gh-egress.sh" edit-comment`
- **THEN** all four are present, `read` comes before the reference to the IC_R011 checkpoint, and `apply` comes after it

##### Example: Step 5b says how to record a match with an issue in legacy

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for the rule on a finding that matches an issue listed in `legacy`
- **THEN** the text says that the number of that issue goes into the list `legacy`, once however many findings match it, that no issue is filed for it, and that it is written to the ledger of the verified issue whose `legacy` lists it; it no longer says that such a finding goes into `new`

##### Example: the lowest-numbered issue takes a finding that belongs to no section

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for the rule on a finding that belongs to no section of a shared report
- **THEN** the text names the verified issue with the lowest number compared as integers, says that every verified issue's ledger is read before matching, and puts the step that assigns each finding to a ledger before the matching step and the filing step

##### Example: Step 5b sends a matched row without an issue through the checkpoint

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for the rule on a finding that matches a row whose issue is `null`
- **THEN** one line says that `legacy` is looked at first and that an issue found there is written to `filed` without filing a new one, that otherwise the finding goes through the checkpoint of the filing step, that one row goes through it once in a round, and that it is written to `filed` when an issue is filed; the text says that a row judged not valid is written to `refuted`, and the task list of Step 0 names the matched row without an issue too

##### Example: Step 5b files one issue for each finding

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for the rules on merging and on a first round without a finding
- **THEN** it says that the findings of a round are not merged into one, it no longer says that similar findings may be merged, it says that no empty ledger is created, that a finding whose filing was refused before a request was sent is recorded through `not_filed` and its row becomes `not-filed`, and that a round skipped as a whole still writes each finding; every placeholder in every command is inside single quotes, the text says how a value that holds a single quote is written, that every entry of `new` carries a key, that a bypass writes `new` entries only for findings without a row, that a row both found again and judged not valid counts as found again, and a row filed later with the parking-lot label names its outcome

##### Example: Step 5b names the exception and the order of two matches

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for the rule that `new` holds only findings without a row, and for the rule on a finding that matches both another verified issue's `legacy` and a row without an issue of its own ledger
- **THEN** the first says that an issue that is already the issue of a row is refused in `new`, except the entry of the same round and the same key when the report is applied again; the second is one line of the matching step and says that `legacy` decides and no issue is filed, that the number goes to the ledger whose `legacy` lists it, and that the row of its own ledger is written to `matched` and not filled from the other ledger; the rule on a row without an issue says that the number `legacy` answers is written to `filed` and that the reason of an existing row is changed through `retitle`

##### Example: Step 5b says which issues get a ledger in a round without a finding

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for the paragraph that opens the step that rewrites the ledger
- **THEN** that paragraph lists among its conditions that the issue already has a ledger or that its `legacy` is not empty, and says that an issue that meets none of them gets no comment; and the step says that in a round without a `Follow-up` finding `matched` and `new` are both empty lists


<!-- @trace
source: idd-767-ledger-report-id-and-text-checks
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->

---
### Requirement: A ledger that cannot be read does not block the verify round

`read` SHALL print the `legacy` list also when it prints status `error` because the current ledger cannot be read: the issues named in the comments without the marker do not depend on it. When the comments themselves cannot be read, or the write access of the author of a candidate comment cannot be read, `read` SHALL print `legacy` as `null`.

When `read` exits with a code other than 0 for a verified issue, whether it prints a `legacy` list or `null`, `idd-verify` SHALL file no follow-up issue for the findings that belong to that verified issue, SHALL NOT run `apply` for it, and SHALL post no comment for it. The findings stay in the verify report. It SHALL state in its output that the ledger was not updated, with the reason the script printed, how many findings were not filed, and that a person has to repair the ledger; the run SHALL go on. After the repair, Step 5b run again for the same report files them. There is no case in which an issue is filed without a row.

`apply` runs before the issues of a round are created and again after (requirement "A finding is recorded before its issue is filed"). When the run before exits with a code other than 0 and corrected decisions do not help, no issue has been created: `idd-verify` SHALL create none for that verified issue in the round. When the run after exits with a code other than 0, the issues of the round have already been filed and their rows are pending in the ledger that was posted: `idd-verify` SHALL NOT file any of them a second time and SHALL NOT return to the matching or the filing step. In neither case SHALL it post a comment without the marker, and in both it SHALL state in its output that the ledger of that issue was not updated, with the reason the script printed.

When `gh-egress.sh` refuses the output of `apply` because of a title, `idd-verify` SHALL correct that title and run `apply` again: in the decisions file for a row the round adds, in the `--titles` file for an imported row, and through `retitle` for a row the ledger already holds. When the ledger still cannot be posted before the issues of the round are created, it SHALL create none for that verified issue in the round; when it cannot be posted after they were created, it SHALL NOT file an issue a second time, and their pending rows stay in the ledger that was posted before. In both cases it SHALL state in its output that the ledger was not updated, and SHALL NOT post a comment without the marker. `apply` SHALL print status `error` and exit 3 when the comment it would write is longer than 60000 characters. A failure of the ledger SHALL NOT change the verdict of the verify report.

#### Scenario: The ledger's first line was damaged by hand

- **WHEN** `read` exits 3 because the JSON on the first line of the current ledger cannot be parsed
- **THEN** `idd-verify` files no follow-up issue and posts no comment for that verified issue, leaves the findings in the report, reports that the ledger was not updated and has to be repaired, and goes on

##### Example: a ledger past the size limit

- **GIVEN** a ledger with 300 rows whose titles are 120 characters long
- **WHEN** `apply` runs with one new finding
- **THEN** it prints status `error` with a reason that names the 60000-character limit, exits 3, and writes no output file

##### Example: Step 5b states the fallback

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md` and section 4.2 of `references/ic-r011-checkpoint.md`
- **WHEN** they are searched for the fallback and for the literal `Already tracked:`
- **THEN** Step 5b says that after a non-zero exit of `read`, whatever `legacy` is, nothing is filed, nothing is posted, `apply` is not run, the findings stay in the report, the run goes on, and the step is run again for the same report after the repair, that a non-zero exit of `apply` before anything was created creates nothing and after the issues were created files nothing again and does not return to step 3, that both are reported in the output, says for a refused ledger which file or key corrects the title or the reason, of a new row and of an existing one, that `apply` is run again and that a ledger still refused before anything was created means nothing is created, no longer posts a comment without the marker, and names no case in which an issue is filed without a row, and section 4.2 lists `Already tracked: F<n> (#<issue>)` and `Judged not valid: F<n>`

##### Example: a damaged ledger still lists the issues of unmarked comments

- **GIVEN** a comment by `OWNER` without the marker whose lines are `### Follow-up Findings Filed` and `Filed: #778, #779`, and a newer marked comment by `OWNER` whose first line holds `{not json`
- **WHEN** `read` runs
- **THEN** it exits 3 with status `error` and `legacy` `[778, 779]`; `read` on a comments file that does not exist exits 3 with `legacy` `null`; and `read` without `--me`, when the login of the session cannot be read, on a readable ledger with row `F1` exits 0 with status `found`, row `F1` and `editable` `null`, while `apply` in the same situation exits 3 and writes no output file


<!-- @trace
source: idd-768-unreadable-ledger-files-nothing
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/ic-r011-checkpoint.md
  - plugins/issue-driven-dev/references/followup-ledger.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->

---
### Requirement: Rows record severity, why no issue was filed, and a refutation

Each row SHALL hold, besides its identifier, title, issue and rounds: `severity`, the severity the report gave the finding; `reason`, one line that says why no issue was filed; `refuted`, the number of the round whose report judged the finding not valid; and `filed`, the number of the round in which its issue was filed (0 for an imported row), from which the `Filed:` and `Skipped: (b)` / `(c)` audit lines of the latest round are derived. Each of the four MAY be `null`; a row that lacks the key `filed` SHALL be read as filed in its first round when it has an issue. A row read from a ledger that lacks `severity`, `reason` or `refuted` SHALL be read with `null` for it. `apply` SHALL refuse an entry of `new` without a `severity` of 1 to 12 letters, digits or `-`, and an entry with the outcome `skipped-a` or `not-filed` without a `reason` of one line of at most 200 characters. A row MAY also have the outcome `pending` (requirement "A finding is recorded before its issue is filed"); such a row has no issue and no reason. `not-filed` is the outcome of a finding whose filing was refused or failed: it has no issue, and its audit line is `Not filed: <title> — <reason>`. The `Severity` column SHALL show the severity or `—`. The `Note` column SHALL show `not filed: <reason>` for a row without an issue that has a reason, and `judged not valid in R<n>` for a row whose `refuted` is set, joined by `; ` when both apply, and SHALL be empty otherwise.

The decisions MAY hold three more keys. `refuted` is a list of row identifiers: `apply` SHALL set `refuted` of each to the current round unless the row's last round or its `refuted` is later, and SHALL write the audit line `Judged not valid: ` followed by the identifiers, separated by `, `. A row named in `matched`, or matched through `new` or `filed`, in the same or a later round SHALL have its `refuted` cleared. `filed` is a list of `{"id", "issue"}` with an optional `outcome` of `filed`, `parked-b` or `parked-c`: for a row without an issue `apply` SHALL set the issue and the outcome, clear the reason, set the last round as for a matched row, and write the audit line of that outcome for the current round, except that an issue listed in `legacy` was filed by an earlier round, is recorded as filed in round 0 and gets no `Filed:` line; it SHALL NOT list the row in `assigned`. `retitle` is an object from row identifier to a title, or to an object with `title`, `reason` or both: `apply` SHALL replace the title, the reason, or both of each named row, and SHALL record the current round in the row as `titled`, unless `titled` of the row is a later round: an earlier report applied again SHALL NOT put back a title or a reason that a later round replaced. A row that lacks `titled` SHALL be read with `null` for it, and takes a `retitle` of any round. `apply` SHALL print status `error`, exit 3 and write no output file when `refuted`, `filed` or `retitle` names an identifier that is not in the ledger, when one identifier is in both `matched` and `refuted` or in both `refuted` and `filed`, when `new` names the issue of a row that `refuted` names, when `filed` names a row that has a different issue, an issue that another row has (a row imported in the same run included), one row twice, one issue twice, an issue that `new` also names, or a row that was first seen in a round later than the current one, when two entries of `new` name one issue, when a row named in `refuted` is also found again through an entry of `new` without an issue, when `retitle` gives a reason to a row that `filed` names, or when a title or a reason of `retitle` is empty.

#### Scenario: A finding is judged not valid in a later round

- **WHEN** the second round's decisions name row `F1` in `refuted`
- **THEN** `F1` stays in the ledger, its `Note` says that round 2 judged it not valid, and a third round that matches it again clears the note

##### Example: a row with severity, a reason and a refutation

- **GIVEN** a ledger with row `F1` (issue 778, severity `HIGH`) and row `F2` (no issue, outcome `skipped-a`, severity `LOW`, reason `seen once`), both from round 1
- **WHEN** `apply` runs for a second report with decisions `{"matched": [], "refuted": ["F1"], "new": [{"key": "1", "severity": "MEDIUM", "title": "c", "issue": null, "outcome": "skipped-a", "reason": "cannot act | yet"}], "bypass": null}`, and then for a third report with `F1` in `matched`
- **THEN** the second output holds the header `| ID | Severity | Finding | Issue | First | Last | Note |`, the lines `| F1 | HIGH | a | #778 | R1 | R1 | judged not valid in R2 |`, `| F2 | LOW | b | — | R1 | R1 | not filed: seen once |` and `| F3 | MEDIUM | c | — | R2 | R2 | not filed: cannot act \| yet |`, and the audit lines `Skipped: (a) unactionable observation (F3)` and `Judged not valid: F1`; `read` on it returns the three severities, the two reasons and `refuted` 2 for `F1`; the third output holds `| F1 | HIGH | a | #778 | R1 | R3 |  |`

##### Example: a row without an issue is filed in a later round

- **GIVEN** the same ledger
- **WHEN** `apply` runs for a second report with decisions `{"matched": [], "filed": [{"id": "F2", "issue": 805}], "new": [], "bypass": null}`
- **THEN** the output holds `| F2 | LOW | b | #805 | R1 | R2 |  |`, the audit lines are exactly `Filed: #805` and `Already tracked: F2 (#805)`, and `assigned` is `[]`; with `"outcome": "parked-b"` in that entry the audit lines hold `Skipped: (b) infeasible — filed as #805 with parking-lot label`; decisions whose `filed` names `F1`, which already has issue 778, with issue 806 are refused with status `error` and no output file, and so are a `filed` that names two rows with one issue, one row twice, an issue that `new` also names, an entry whose `id` is a list, and a row that `refuted` also names

##### Example: the title of an existing row is corrected

- **GIVEN** a ledger with row `F1` (issue 778, title `cache key`)
- **WHEN** `apply` runs with decisions `{"matched": [], "retitle": {"F1": "cache key (path removed)"}, "new": [], "bypass": null}`
- **THEN** the output holds `| F1 | — | cache key (path removed) | #778 | R1 | R1 |  |`

##### Example: a finding whose filing failed keeps a row

- **GIVEN** no ledger
- **WHEN** `apply` runs with one entry of `new` whose outcome is `not-filed`, severity `HIGH`, title `lost update`, issue `null` and a reason of 150 characters
- **THEN** the action is `create`, `assigned` is `[{"id": "F1", "issue": null}]`, the table line is `| F1 | HIGH | lost update | — | R1 | R1 | not filed: <the 150 characters> |`, and the audit line is `Not filed: lost update — <the 150 characters>`; an entry with the outcome `not-filed` and an issue number, or without a reason, is refused with status `error` and no output file

##### Example: a row is filed with an issue an unmarked comment lists

- **GIVEN** a ledger with row `F2` (no issue, severity `LOW`, title `b`, round 1) and a newer comment by `OWNER` without the marker whose lines are `### Follow-up Findings Filed` and `Filed: #805`
- **WHEN** `read` runs, and then `apply` for a second report with decisions `{"matched": [], "filed": [{"id": "F2", "issue": 805}], "new": []}`
- **THEN** `read` returns `F2` without an issue and `legacy` `[805]`; `apply` exits 0 with `imported` `[]` and `assigned` `[]`, the output holds `| F2 | LOW | b | #805 | R1 | R2 |  |`, and its audit lines hold `Already tracked: F2 (#805)` and no `Filed:` line; decisions that give `F1` a reason in `retitle` and an issue in `filed` are refused

##### Example: an earlier round applied again does not undo a later retitle

- **GIVEN** a ledger with row `F1` (issue 778, title `cache key`) from round 1, to which round 2 applied `"retitle": {"F1": "cache key (round 2)"}` and round 3 `"retitle": {"F1": "cache key (round 3)"}`
- **WHEN** `apply` runs again with the report and the decisions of round 2
- **THEN** the output is byte-for-byte equal to the ledger it was given, which holds `| F1 | — | cache key (round 3) | #778 | R1 | R1 |  |`, and `read` returns `titled` 3 for `F1`; the report of round 3 applied with `"retitle": {"F1": "cache key (round 3, corrected)"}` does replace the title; and the same holds for a reason: after round 3 gave a row without an issue a new reason through `retitle`, the decisions of round 2 that give it another reason leave the ledger byte-for-byte unchanged


<!-- @trace
source: idd-777-ledger-round4-leftovers
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/scripts/followup-ledger.py
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->

---
### Requirement: Damaged data is reported with a reason

`read` and `apply` SHALL print their one line of JSON in ASCII, with every other character written as an escape, so that it prints whatever the encoding of the terminal. They SHALL print one line of JSON with status `error` and a reason and exit 3, and SHALL NOT end with a traceback, whatever goes wrong, including a failure this requirement does not name. They SHALL do so in particular when two rows of the ledger have one issue, when two rows first seen in one round carry one key (a key names one finding of its report; rows of two rounds may carry the same key), when a value of the titles file is not text or cannot be written as UTF-8, when the JSON of the first line is nested too deep to read, when a row of the current ledger lacks one of the keys `id`, `issue`, `title`, `first`, `last` or `outcome`, when a title, a reason or a severity cannot be written as UTF-8, when a severity ends with a line break, when one report id is listed in two rounds, or when a comment of the comments file has a login, an association, a time or a body that is present and is not text (`0`, `false`, an empty list and, for the association, the time and the body, `null` included; a login may be absent or `null`, and no other value that is not text). They SHALL do so as well when a row of the ledger has an issue with the outcome `skipped-a` or `not-filed`, has no issue with another outcome, or has no issue and a `filed` round, or has the outcome `pending` without the round that recorded it, or names such a round without that outcome. `apply` SHALL do the same, and SHALL write no output file, when the decisions hold a key other than `matched`, `new`, `bypass`, `refuted`, `filed`, `retitle`, `legacy`, `pending`, `not_filed` and `keys`, or lack the list `matched` or the list `new`. `apply` SHALL encode the comment before it opens the output file.

#### Scenario: The decisions file has a misspelled key

- **WHEN** the decisions hold `match` instead of `matched`
- **THEN** `apply` refuses them and the ledger is not rewritten as if the round were empty

##### Example: data that is refused instead of raised

| Input | Command | status | exit |
| --- | --- | --- | --- |
| decisions `{"match": ["F1"], "new": [], "bypass": null}` | apply | error, no output file | 3 |
| decisions `{"new": [], "bypass": null}` | apply | error, no output file | 3 |
| a new entry without `severity` | apply | error, no output file | 3 |
| a new entry with outcome `skipped-a` and no `reason` | apply | error, no output file | 3 |
| `F1` in both `matched` and `refuted` | apply | error, no output file | 3 |
| a new entry whose title holds the lone surrogate `\ud800` | apply | error, no output file | 3 |
| a row of the ledger without the key `issue` | read | error | 3 |
| rounds 1 and 2 of the ledger both name report 7717807400 | read | error | 3 |
| a new entry with severity `LOW` followed by a line break | apply | error, no output file | 3 |
| a comments file whose one comment has a list as association and numbers as time and body | read | error | 3 |
| a comment whose body is `0`, `false` or `[]`, whose association is `[]`, or whose time is `0` | read | error | 3 |
| a ledger whose first line nests 100000 lists, beside an unmarked comment that filed #778 and #779 | read | error with `legacy` `[778, 779]`, no traceback | 3 |
| a ledger whose rows `F1` and `F2` both have issue 778 | read | error | 3 |
| a ledger whose row has `issue` `null`, `outcome` `filed` and `filed` 1 | read | error | 3 |
| a comment whose body is `null` | read | error | 3 |
| a titles file whose value is a number, or holds a lone surrogate | apply | error, no output file | 3 |
| two entries of `new` with the outcome `filed` and issue 870 | apply | error, no output file | 3 |

##### Example: two rows of one round with one key

| The rows of the ledger | status | exit |
| --- | --- | --- |
| `F1` and `F2`, both first seen in round 1, both with the key `5` | error | 3 |
| `F1` first seen in round 1 and `F2` first seen in round 2, both with the key `5` | found | 0 |


<!-- @trace
source: idd-777-ledger-round4-leftovers
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/scripts/followup-ledger.py
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->

---
### Requirement: An account without write access neither files follow-up issues nor posts a ledger

A ledger posted by an account that cannot write to the repository is not read back by the next round, so every finding it recorded would be filed a second time. `apply` SHALL print status `error` with a reason that says the session account has no write access, exit 3 and write no output file when the session account cannot write to the repository or its permission cannot be read. In Step 5b `idd-verify` SHALL look at `writer` in the answer of `read` before it files anything: unless it is `true`, `idd-verify` SHALL file no follow-up issue for the findings that belong to that verified issue, SHALL post no ledger and no comment without the marker for it, and SHALL state in its output that the follow-up findings of that issue were not filed and stay in the verify report, with the account and the cause. This SHALL NOT change the verdict of the verify report.

The two steps that decide write access apply to the follow-up ledger only. The other places that read `author_association` (the Diagnosis the close stage routes on, the recognition of an Implementation Complete and of a plan, the deliverables of a meeting) are unchanged.

#### Scenario: A contributor without write access runs idd-verify on a public repository

- **WHEN** `read` answers `writer` `false` for the verified issue
- **THEN** `idd-verify` files no follow-up issue and posts no ledger for it, and its output says that the follow-up findings stay in the verify report

##### Example: a session account without write access

| `--me` | `apply` on a readable ledger with empty decisions | output file |
| --- | --- | --- |
| `alice` | status `ok`, exit 0 | written |
| `reader` | status `error`, the reason holds `write access`, exit 3 | not written |
| `ghost` | status `error`, the reason holds `write access`, exit 3 | not written |

##### Example: Step 5b stops for an account that cannot write

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for the rule on `writer`
- **THEN** one line says that unless `writer` is `true` no follow-up issue is filed and no ledger is posted for that verified issue, that the findings stay in the report, and that the output says so; the line comes before the matching step

<!-- @trace
source: idd-771-ledger-write-access
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/scripts/followup-ledger.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->

---
### Requirement: A finding is recorded before its issue is filed

Filing a follow-up issue and writing the ledger are two writes. `idd-verify` SHALL make the ledger the first of them: before it creates the issue of a finding it SHALL record a row for that finding with the outcome `pending`, and SHALL post the ledger that holds it. Only after that ledger was posted SHALL it create the issue. When the ledger cannot be computed or posted, it SHALL create no issue for that verified issue in the round.

A row with the outcome `pending` has no issue and no reason, and holds `intent`, the number of the round that recorded it. An entry of `new` MAY have the outcome `pending`, with `issue` `null` and no `reason`; `apply` SHALL refuse one that names an issue or gives a reason. The decisions MAY hold `pending`, a list of identifiers of rows: for a named row that has no issue, is not pending and whose last round is not later than the current round, `apply` SHALL set the outcome `pending`, clear the reason and set `intent` to the current round; for a named row that has an issue, or is pending already, it SHALL change nothing but the last round, which it sets as for a matched row. `apply` SHALL refuse `pending` that is not a list, that names an identifier that is not in the ledger, or that names a row `refuted` also names.

The key of a pending row is the number of the verified issue and the identifier of the row. `apply` SHALL print `pending`, a list with one entry `{"id", "marker"}` for every row that has the outcome `pending` after the run, where `marker` is the line `<!-- idd:followup-key v1 <N>-F<n> -->`. `idd-verify` SHALL put that line, unchanged and on a line of its own, at the end of the body of the issue it creates for that row.

After the issues were created `idd-verify` SHALL run `apply` again with the same report id and SHALL post the result. A pending row ends in one of three ways, and in no other:

| What happened | Decisions | The row becomes |
| --- | --- | --- |
| the issue was created and its number is known, or `pending` (the command) found exactly one issue that carries the key | an entry of `filed` with the id of the row and the issue | a row with that issue, the outcome of the entry, and `filed` set to its `intent`: the round that recorded it filed it |
| the command that creates the issue failed before a request was sent, so nothing was created | an entry of `not_filed`: the id of the row and a reason of one line of at most 200 characters | a row with the outcome `not-filed` and that reason |
| a person checked and found that the issue was never created | the same | the same |

`apply` SHALL apply an entry of `not_filed` only to a row that has the outcome `pending` and whose `intent` is not later than the current round, and SHALL change no other row for it. It SHALL refuse `not_filed` that is not an object, that names an identifier that is not in the ledger, that gives no reason, or that names a row `filed` also names. When the result of the command that creates the issue is not known (a timeout, a lost connection, an interrupted session), `idd-verify` SHALL write neither: the row stays pending.

A set of decisions MAY name one row in `pending` and in `filed`, or in `pending` and in `not_filed`: `apply` SHALL then apply `pending` first. An entry of `new` whose key equals that of a row first seen in the same round stays that row, pending or not. So the decisions of the first run, extended with the results, are the decisions of the second run, and each run applied again gives the same output.

Two sessions that run Step 5b for one verified issue at the same time are not kept apart.

#### Scenario: The session is interrupted after the issue was created

- **WHEN** a round records row `F1` as pending, posts the ledger, creates the issue with the key of `F1` in its body, and is interrupted before the second `apply`
- **THEN** the ledger on the verified issue holds `F1` as pending with its key, and no later round files a second issue for it

##### Example: a finding is recorded, filed, and given its number

- **GIVEN** no ledger, and for verified issue 42 the decisions `{"matched": [], "new": [{"key": "5", "severity": "MEDIUM", "title": "lost update", "issue": null, "outcome": "pending"}], "bypass": null}`
- **WHEN** `apply` runs with them for report 7724000001, then again on its own output, then with the same decisions extended by `"filed": [{"id": "F1", "issue": 801}]`, then twice more on that output: with the extended decisions and with the first ones
- **THEN** the first result's `assigned` is `[{"id": "F1", "issue": null}]` and its `pending` is `[{"id": "F1", "marker": "<!-- idd:followup-key v1 42-F1 -->"}]`, the table line is `| F1 | MEDIUM | lost update | — | R1 | R1 | being filed: key 42-F1 |`, the audit lines are exactly `Pending: F1 (key 42-F1)`, and `read` returns the row with the outcome `pending`, no issue and `intent` 1; the second output equals the first; the third output holds `| F1 | MEDIUM | lost update | #801 | R1 | R1 |  |`, its audit lines are exactly `Filed: #801` and its `pending` is `[]`; the fourth and the fifth output equal the third; and the first output applied with `"not_filed": {"F1": "the wrapper refused the body"}` holds `| F1 | MEDIUM | lost update | — | R1 | R1 | not filed: the wrapper refused the body |` and the audit line `Not filed: lost update — the wrapper refused the body`

##### Example: a row without an issue is recorded before it is filed

- **GIVEN** a ledger with row `F1` (issue 778, severity `HIGH`) and row `F2` (no issue, outcome `skipped-a`, severity `LOW`, title `b`, reason `seen once`), both from round 1
- **WHEN** `apply` runs for a second report with decisions `{"matched": [], "pending": ["F2"], "new": [], "bypass": null}`, and then again for that report with `"filed": [{"id": "F2", "issue": 805}]` added
- **THEN** the first output holds `| F2 | LOW | b | — | R1 | R2 | being filed: key 42-F2 |`, its audit lines are exactly `Pending: F2 (key 42-F2)` and `Already tracked: F2`, `assigned` is `[]` and `pending` names `F2`; the second output holds `| F2 | LOW | b | #805 | R1 | R2 |  |` and its audit lines are exactly `Filed: #805` and `Already tracked: F2 (#805)`

##### Example: a later round finds the issue of a pending row

- **GIVEN** the first output of the example before, in which round 2 recorded `F2` as pending
- **WHEN** `apply` runs for a third report with decisions `{"matched": [], "filed": [{"id": "F2", "issue": 805}], "new": [], "bypass": null}`
- **THEN** the output holds `| F2 | LOW | b | #805 | R1 | R3 |  |`, its audit lines are exactly `(none surfaced)` and `Already tracked: F2 (#805)`, and `read` returns `filed` 2 for `F2`; with `"not_filed": {"F2": "never filed, checked by hand"}` in place of `filed` the output holds `| F2 | LOW | b | — | R1 | R3 | not filed: never filed, checked by hand |`, and the decisions of round 2 applied again on that output leave it byte-for-byte unchanged

##### Example: decisions about a pending row that are refused

| Decisions | status | output file |
| --- | --- | --- |
| `pending` names `F9`, which is not in the ledger | error | not written |
| `pending` is a string | error | not written |
| `F2` in both `pending` and `refuted` | error | not written |
| `not_filed` names `F9`, which is not in the ledger | error | not written |
| `not_filed` gives `F2` an empty reason | error | not written |
| `F2` in both `filed` and `not_filed` | error | not written |
| an entry of `new` with the outcome `pending` and issue 806 | error | not written |
| an entry of `new` with the outcome `pending` and a reason | error | not written |

A ledger whose row has the outcome `pending` and no `intent`, or the outcome `filed` and `intent` 1, is read with status `error` and exit 3.

##### Example: Step 5b records a finding before it files it

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md` and section 4.2 of `references/ic-r011-checkpoint.md`
- **WHEN** they are searched for the rules on recording before filing
- **THEN** one paragraph of Step 5b says that a new finding to be filed is written to `new` with the outcome `pending` and an existing row to `pending`, that the issue is created only after the ledger was posted, that the `marker` goes unchanged into the last line of the body of the issue, that `apply` runs again with the same report id, that a result that is not known leaves the row pending, that no issue is created when the ledger was not posted, and that a match is recorded in `keys`; the paragraph comes after the `apply` command; the filing step says that it only decides; the rule on a row without an issue says that it is written to `pending` first; the rule on a report applied before names `seen`; the task list of Step 0 puts recording before creating; and section 4.2 lists `Pending: F<n> (key <N>-F<n>)`

##### Example: the reference states how a pending row ends

- **GIVEN** `references/followup-ledger.md`
- **WHEN** it is searched for the rules on a pending row
- **THEN** it says that a pending row ends in three ways and that no fourth is inferred, that a result that is not known writes nothing, that the marker goes unchanged and on a line of its own at the end of the body, that a failed first `apply` or a ledger that cannot be posted creates no issue, and that the mutual exclusion of two sessions was left out; and the marker it names is the one `apply` prints, with the two numbers replaced by their names


<!-- @trace
source: idd-768-record-before-filing
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/references/ic-r011-checkpoint.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/followup-ledger.md
  - plugins/issue-driven-dev/scripts/followup-ledger.py
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->

---
### Requirement: The issue of a pending row is found again by its key

`followup-ledger.py pending --repo <owner/repo> --issue <N>` SHALL print one line of JSON `{"status", "rows", "reason"}` and exit 0, or status `error` and exit 3 when the ledger cannot be read. `rows` SHALL hold one entry `{"id", "marker", "found", "issues", "reason"}` for every row of the current ledger that has the outcome `pending`. When there is none it SHALL print an empty list without asking GitHub for the name of the repository or for a search.

For each pending row it SHALL search the issues of the repository, closed ones included, for the key, under the name the repository has on GitHub now (`scripts/repo-current.py`): a search under a name the repository no longer has answers with nothing and no error. The search SHALL be a GET whose query is part of the request path. The search matches words, not the line, so an issue the search returned SHALL count only when one line of its body, leading and trailing whitespace aside, is the marker and nothing else. A pull request, the verified issue itself, and an issue whose author cannot write to the repository (the two steps that decide it for a ledger) SHALL NOT count.

`found` is one of four values, and no other:

| `found` | When | `issues` |
| --- | --- | --- |
| `one` | exactly one issue counts | its number |
| `none` | the search answered in full and no issue counts | empty |
| `many` | two or more issues count | their numbers, ascending |
| `unknown` | the current name of the repository could not be read, the search failed, GitHub marked the results incomplete or reported more hits than the page it returned, an issue it returned cannot be read, or the write access of the author of an issue that carries the marker cannot be read | empty |

In Step 5b `idd-verify` SHALL run `pending` for a verified issue whose ledger holds a pending row, before it files anything for that row. Only `one` is an answer: `idd-verify` SHALL then create no issue and SHALL write that number to `filed` with the id of the row. For `none`, `many` and `unknown` alike it SHALL create no issue for the row, SHALL leave the row pending, and SHALL state in its output that the row waits for a person to check, with the reason. A search that found nothing SHALL NOT be read as "the issue was never filed": GitHub's search lags behind a new issue, and nothing found cannot be told from a write whose result is not known. Only that row is held; the other findings of the round are handled as usual.

#### Scenario: The search does not find the issue that was just created

- **WHEN** `pending` answers `none` for a row whose issue was created a moment before the session was interrupted
- **THEN** `idd-verify` files no issue for that row and leaves it pending, and a later round whose search answers `one` gives the row its number

##### Example: which issue carries the key of a pending row

The ledger of verified issue 42 holds row `F1` with the outcome `pending`; its marker is `<!-- idd:followup-key v1 42-F1 -->`. The repository answers to the name `octo/demo` unless the row says otherwise.

| What the search returns | found | issues |
| --- | --- | --- |
| #812 by `alice` (`OWNER`, closed) with the marker on a line of its own; #813 with the marker of `42-F10`; pull request #814 with the marker; #42 with the marker; #815 by `reader` (`MEMBER`) with the marker; #816 with the marker inside a sentence | one | `[812]` |
| #812 by `alice` and #817 by `carol` (`COLLABORATOR`), each with the marker | many | `[812, 817]` |
| #813 with the marker of `42-F10` only | none | `[]` |
| the request fails | unknown | `[]` |
| #812 by `ghost` (`MEMBER`) with the marker | unknown | `[]` |
| the first answer with `incomplete_results` `true` | unknown | `[]` |
| the first answer with `total_count` 250 | unknown | `[]` |
| the name of the repository cannot be read; the reason holds `current name` | unknown | `[]` |
| the first answer, and the repository now answers to `new/name`: the request path begins `search/issues?q=repo%3Anew%2Fname%20` | one | `[812]` |

For the first row the one request is `search/issues?q=repo%3Aocto%2Fdemo%20is%3Aissue%20in%3Abody%20%22idd%3Afollowup-key%20v1%2042-F1%22&per_page=100`. A ledger without a pending row, and an issue without a ledger, give `rows` `[]`; for the first of them GitHub is asked for the write access of the ledger's author and for nothing else. A ledger whose first line cannot be read gives status `error` and exit 3.

##### Example: Step 5b holds a row whose issue cannot be found

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md` and `references/followup-ledger.md`
- **WHEN** they are searched for the rules on the answers of `pending`
- **THEN** Step 5b runs `followup-ledger.py" pending` after the paragraph on recording before filing, and one line says that only `one` writes the number to `filed` and creates nothing, that `none`, `many` and `unknown` create no issue and leave the row, that a search that found nothing is not proof, that the output reports a row that waits for a person, and names the reference; the rule on a finding that matches a pending row says that it does not go through the checkpoint and is not filed; the reference says that `found` has four values with a fixed course each, that each of `none`, `many` and `unknown` creates nothing and leaves the row pending, that `one` creates nothing new, that `none` is not "never filed", and that only the row is held

<!-- @trace
source: idd-768-record-before-filing
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/references/ic-r011-checkpoint.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/followup-ledger.md
  - plugins/issue-driven-dev/scripts/followup-ledger.py
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
-->