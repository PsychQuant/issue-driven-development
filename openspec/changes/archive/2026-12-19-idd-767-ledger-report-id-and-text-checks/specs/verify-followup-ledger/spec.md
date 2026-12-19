## MODIFIED Requirements

### Requirement: A round is identified by its verify report

The `rounds` list SHALL hold one entry for each verify report, identified by the id of the report comment, numbered from 1 in the order the entries were added. When a round posts one master report and pointer comments to it (PR mode, where the master is a comment on the pull request, and a cluster of issues that share one report), the id SHALL be that of the master comment, the same for the ledger of every verified issue of the round, and never the id of a pointer comment: a rerun that took another comment's id would be counted as a second round. When `apply` is given a report id that is already in the list it SHALL reuse that round and SHALL NOT add a round. Every entry of `new` SHALL carry a `key`, 1 to 40 letters, digits, `.`, `_` or `-`, that names the finding within its report; `apply` SHALL refuse an entry without one and two entries with one key, and SHALL store the key in the row. An entry whose key equals that of a row first seen in the same round is that row: `apply` SHALL NOT add a row for it, whatever the title, the issue or the outcome of that row has become since. `apply` SHALL refuse an entry of `new` whose issue number is already the issue of a row and whose key matches no row of the round. Two entries of one run with one title and two keys are two rows.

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
- **THEN** `read` on the first output returns `{"3": "F1", "4": "F2"}` as `seen` of round 2 and no `seen` for round 1, and the second output is byte-for-byte equal to the first; with no ledger and an unmarked comment that filed #778 and #779, decisions `{"matched": [], "legacy": [778], "keys": {"4": 778}, "new": []}` give round 1 the `seen` `{"4": "F1"}`; `keys` that names `F9`, that names issue 4242, that is a list, that holds the key `a b`, or whose key an entry of `new` also carries is refused with status `error` and no output file, and so is `{"3": "F2"}` applied for the second report after `{"3": "F1"}`; a ledger whose round has `seen` `{"3": "F9"}` and no row `F9` is read with status `error`

##### Example: Step 5b names the comment a round is identified by

- **GIVEN** the text of Step 4 and of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** they are searched for where the report id comes from
- **THEN** one line of Step 5b says that the report id is the number after `#issuecomment-` in the address Step 4 printed, that with a master and pointers it is the master's, that every verified issue of the round uses the same number, and that a pointer's id is not used; and Step 4 captures the address of the master as `MASTER_URL` and, in PR mode, posts the master to the pull request and a pointer to every issue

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
