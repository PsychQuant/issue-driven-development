## MODIFIED Requirements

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
