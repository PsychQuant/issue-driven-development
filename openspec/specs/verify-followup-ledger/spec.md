# verify-followup-ledger Specification

## Purpose

Defines the follow-up ledger: one comment on each verified issue that records, across verify rounds, which follow-up finding was filed as which issue. It exists so that a later round of `idd-verify` does not file a second issue for a finding an earlier round already filed.

## Requirements

### Requirement: The ledger comment carries its data on the first line

A ledger comment SHALL begin with a single line of the form `<!-- idd:followup-ledger v1 <JSON> -->`, where the JSON object holds a `rounds` list and a `rows` list. The second line SHALL be the heading `### Follow-up Findings Filed (v2.72.0+ #148)`. Below the heading the comment SHALL hold a table with the columns `ID`, `Finding`, `Issue`, `First`, `Last`, one line that names the report of every round, and the audit lines of the latest round only. `followup-ledger.py` SHALL read the rows from the JSON on the first line and SHALL NOT read them from the table. In the JSON the characters `<`, `>`, `&` and `@` SHALL be written as `\u003c`, `\u003e`, `\u0026` and `\u0040`. In the `Finding` column a `|` SHALL be written as `\|`, an `@` SHALL be written as the full-width `＠` so that GitHub reads no mention in it, a line break SHALL be replaced by a space, and a title longer than 120 characters SHALL be cut at 120 characters and followed by `…`.

The audit lines of the latest round SHALL use the literals of `references/ic-r011-checkpoint.md` section 4.2. The lines are derived from the rows: a row whose first round is the latest round is new in that round, and a row whose last round is the latest round and whose first round is earlier was matched in it. When the latest round added no row the lines SHALL include `(none surfaced)`. When the latest round matched one or more existing rows the lines SHALL include one line `Already tracked: ` followed by each matched row as `F<n> (#<issue>)`, separated by `, `; a matched row without an issue is written as `F<n>`.

#### Scenario: A ledger with two rows is rendered

- **WHEN** `followup-ledger.py apply` writes a ledger that holds two rows after its second round
- **THEN** the first line of the output is the marker with the JSON, the second line is the heading, and the table has one line for each row

##### Example: two rows after the second round

- **GIVEN** a ledger with row `F1` (issue 778, first round 1) from report 7717807400
- **WHEN** `apply` runs with `--report-id 7724000001` and decisions `{"matched": ["F1"], "new": [{"title": "retry | loop", "issue": 801, "outcome": "filed"}], "bypass": null}`
- **THEN** the output holds the table lines `| F1 | <title of F1> | #778 | R1 | R2 |` and `| F2 | retry \| loop | #801 | R2 | R2 |`, the line `Filed: #801`, and the line `Already tracked: F1 (#778)`

##### Example: a title that would end the comment early

- **GIVEN** a new finding whose title is `drop --> and <b>`
- **WHEN** `apply` writes the ledger
- **THEN** the first line of the output contains `\u003e` and `\u003c`, contains exactly one `-->`, and `read` on that output returns the title `drop --> and <b>`

##### Example: a title that looks like a mention

- **GIVEN** a new finding whose title is ``uses `@State` and @MainActor``
- **WHEN** `apply` writes the ledger and the file is passed to `gh-egress.sh comment` and to `gh-egress.sh edit-comment` without `--mention-attested`
- **THEN** both calls reach `gh`, the file holds no `@`, and `read` on it returns the title unchanged

---
### Requirement: The current ledger is the newest marked comment by an account with write access

`followup-ledger.py read` SHALL treat a comment as a ledger only when its first non-empty line begins with `<!-- idd:followup-ledger v1 ` and its `author_association` is `OWNER`, `MEMBER` or `COLLABORATOR`. Among those comments the one created last SHALL be the current ledger. With no such comment `read` SHALL print status `none` and exit 0. When the JSON on the first line of the current ledger cannot be parsed or does not hold the `rounds` and `rows` lists, `read` SHALL print status `error` with a reason and exit 3, and SHALL NOT fall back to an older ledger.

#### Scenario: Marked comments from several authors

- **WHEN** an issue holds marked comments from accounts with and without write access
- **THEN** `read` returns the newest one whose author has write access and ignores the others

##### Example: which comment is the current ledger

| Comments on the issue (oldest first) | status | comment_id |
| --- | --- | --- |
| marker on line 1, association `NONE` | none | null |
| marker quoted on line 5 of a comment by `OWNER` | none | null |
| id 10 marked by `OWNER`; id 20 marked by `COLLABORATOR` | found | 20 |
| id 10 marked by `OWNER`; id 20 marked by `CONTRIBUTOR` | found | 10 |
| id 10 marked by `OWNER` with valid JSON; id 20 marked by `OWNER` with `{not json` | error | 20 |

---
### Requirement: Row identifiers are issued once and rows are never removed

`followup-ledger.py apply` SHALL give every new row the identifier `F<n>`, where `n` is one more than the highest number among the existing rows, or 1 when there are none. It SHALL NOT change the identifier, the issue or the first round of an existing row, and SHALL NOT remove a row. For a row named in `matched` it SHALL set the last round to the current round. `apply` SHALL print status `error`, exit 3 and write no output file when `matched` names an identifier that is not in the ledger, when an entry of `new` has the outcome `skipped-a` with an issue number, or when an entry has the outcome `filed`, `parked-b` or `parked-c` without a positive issue number.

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

---
### Requirement: A round is identified by its verify report

The `rounds` list SHALL hold one entry for each verify report, identified by the id of the report comment, numbered from 1 in the order the entries were added. When `apply` is given a report id that is already in the list it SHALL reuse that round and SHALL NOT add a round. `apply` SHALL NOT add a new row whose issue number is already in the ledger, and SHALL NOT add a second row without an issue whose title equals that of a row without an issue first seen in the same round.

#### Scenario: Step 5b is run twice for one report

- **WHEN** `apply` is run a second time with the report id and the decisions of the run before, on the ledger that run produced
- **THEN** the output of the second run equals the ledger it was given

##### Example: the same report applied twice

- **GIVEN** the output of `apply --report-id 7724000001` with one new finding filed as issue 801 and one new finding with outcome `skipped-a` titled `statistical race`
- **WHEN** `apply` runs again on that output with the same report id and the same decisions
- **THEN** the second output is byte-for-byte equal to the first and the result's `round` is the same number

---
### Requirement: Issues filed in comments without the marker are imported

On every `apply`, `followup-ledger.py` SHALL read the comments whose `author_association` is `OWNER`, `MEMBER` or `COLLABORATOR`, whose first non-empty line begins with `### Follow-up Findings Filed`, and which carry no marker. From their lines that begin with `Filed:` (after leading whitespace and a `- ` list marker) it SHALL take every `#<number>`, and from their lines that begin with `Skipped:` it SHALL take the number after `filed as #`. Imported rows are added in ascending order of issue number, before the new rows of the round. For each number that is not the issue of a row it SHALL add one row with that issue, first and last round 0, and the title given for that number in the `--titles` file, or an empty title when the file is absent or does not hold the number. It SHALL list the added numbers in the result's `imported`. A row with first round 0 is shown in the table with `earlier` in the `First` and `Last` columns until a round matches it. `followup-ledger.py` SHALL NOT produce an edit of a comment without the marker.

An imported row gets its identifier during `apply`, so a finding that matches an issue listed in `legacy` cannot be named in `matched`. It is given as an entry of `new` with that issue number and the outcome `filed`. `apply` SHALL then set the last round of the imported row to the current round, SHALL keep its first round 0 and its title, and SHALL NOT list it in `assigned`.

#### Scenario: The first round after upgrading

- **WHEN** an issue holds one comment without the marker that filed three issues, and no ledger
- **THEN** `apply` writes a ledger whose rows include those three issues, with action `create`

##### Example: an unmarked comment is imported once

- **GIVEN** a comment by `OWNER` whose lines are `### Follow-up Findings Filed (v2.72.0+ #148)`, `Filed: #778, #779` and `Skipped: (b) infeasible — filed as #790 with parking-lot label`, and a comment by an account with association `NONE` whose lines are `### Follow-up Findings Filed` and `Filed: #999`
- **WHEN** `apply` runs with a `--titles` file `{"778": "cache key"}` and then runs again for a second report on its own output
- **THEN** the first result's `imported` is `[778, 779, 790]`, row `F1` has the title `cache key`, rows `F2` and `F3` have an empty title, no row has issue 999, and the second result's `imported` is `[]`

##### Example: a finding that matches an imported issue

- **GIVEN** no ledger, and a comment by `OWNER` without the marker whose lines are `### Follow-up Findings Filed (v2.72.0+ #148)` and `Filed: #778, #779`
- **WHEN** `apply` runs with a `--titles` file `{"778": "cache key"}` and decisions `{"matched": [], "new": [{"title": "key collision", "issue": 778, "outcome": "filed"}], "bypass": null}`
- **THEN** `imported` is `[778, 779]`, `assigned` is `[]`, the table holds the line `| F1 | cache key | #778 | earlier | R1 |`, and the audit lines are exactly `(none surfaced)` and `Already tracked: F1 (#778)`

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

In Step 5b `idd-verify` SHALL run `followup-ledger.py read` for every verified issue before it files any follow-up issue. The coordinator SHALL compare each finding classified `Follow-up` with the rows of all those ledgers and with the issues listed in `legacy`. A finding that the coordinator judges to be the same defect as an existing row or as an issue listed in `legacy` SHALL be recorded as matched and SHALL NOT be filed again; a match with an issue listed in `legacy` SHALL be written to the ledger of the verified issue whose `legacy` lists it; when the coordinator is not sure, the finding SHALL be treated as new. A new finding goes through the IC_R011 checkpoint unchanged. `idd-verify` SHALL NOT post a comment on a follow-up issue to say that its finding appeared again.

When several issues share one report, a new row SHALL be written to the ledger of the issue whose section of the report holds the finding, and a finding that belongs to no section SHALL be written to the ledger of the verified issue with the lowest number, compared as integers. Each finding SHALL be written to exactly one ledger.

When a round has no finding classified `Follow-up`, `idd-verify` SHALL still run `apply` for a verified issue that has a ledger or a non-empty `legacy`, and SHALL post no follow-up comment on a verified issue that has neither.

#### Scenario: The second round repeats a finding of the first

- **WHEN** the second verify round of an issue reports a finding that the coordinator judges to be the same as row `F1` of the issue's ledger
- **THEN** no issue is filed for it, the ledger is rewritten with the last round of `F1` set to 2, and the issue of `F1` receives no comment

##### Example: Step 5b names the ledger steps in order

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for `followup-ledger.py" read`, the sentence that an uncertain match is treated as new, `followup-ledger.py" apply`, and `gh-egress.sh" edit-comment`
- **THEN** all four are present, `read` comes before the reference to filing through IC_R011, and `apply` comes after it

##### Example: Step 5b says how to record a match with an issue in legacy

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for the rule on a finding that matches an issue listed in `legacy`
- **THEN** the text says that the finding goes into `new` with that issue number and the outcome `filed`, that no issue is filed for it, and that it is written to the ledger of the verified issue whose `legacy` lists it

##### Example: the lowest-numbered issue takes a finding that belongs to no section

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for the rule on a finding that belongs to no section of a shared report
- **THEN** the text names the verified issue with the lowest number compared as integers, and says that every verified issue's ledger is read before matching

---
### Requirement: A ledger that cannot be read does not block the verify round

When `read` or `apply` exits with a code other than 0 for a verified issue, `idd-verify` SHALL treat every `Follow-up` finding assigned to that issue as new, file it through the IC_R011 checkpoint, post a comment that begins with `### Follow-up Findings Filed (v2.72.0+ #148)` without the marker, and state in its output that the ledger of that issue was not updated, with the reason the script printed. When `gh-egress.sh` refuses the output of `apply` because of a title, `idd-verify` SHALL correct that title in the decisions file or the `--titles` file and run `apply` again; when the ledger still cannot be posted, it SHALL post the comment without the marker that lists the issues this round filed, and SHALL state in its output that the ledger was not updated. It SHALL NOT file an issue a second time for that reason. `apply` SHALL print status `error` and exit 3 when the comment it would write is longer than 60000 characters. A failure of the ledger SHALL NOT change the verdict of the verify report.

#### Scenario: The ledger's first line was damaged by hand

- **WHEN** `read` exits 3 because the JSON on the first line of the current ledger cannot be parsed
- **THEN** `idd-verify` files the round's follow-up findings as new, posts the unmarked comment, and reports that the ledger was not updated

##### Example: a ledger past the size limit

- **GIVEN** a ledger with 300 rows whose titles are 120 characters long
- **WHEN** `apply` runs with one new finding
- **THEN** it prints status `error` with a reason that names the 60000-character limit, exits 3, and writes no output file

##### Example: Step 5b states the fallback

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md` and section 4.2 of `references/ic-r011-checkpoint.md`
- **WHEN** they are searched for the fallback and for the literal `Already tracked:`
- **THEN** Step 5b says that a non-zero exit of `read` or `apply` falls back to the comment without the marker and is reported in the output, says what to do when `gh-egress.sh` refuses the ledger, and section 4.2 lists `Already tracked: F<n> (#<issue>)`
