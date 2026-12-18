## MODIFIED Requirements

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
