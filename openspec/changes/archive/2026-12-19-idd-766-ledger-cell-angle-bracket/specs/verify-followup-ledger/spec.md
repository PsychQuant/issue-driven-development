## MODIFIED Requirements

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
