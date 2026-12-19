## ADDED Requirements

### Requirement: A Status outside the five values SHALL count as unresolved

The Step 0.5 gate SHALL find the Status column of a `### Clarity Surface` table from the table's header (the header cell that reads `Status`) and SHALL judge every row of that table by its Status cell. The values are a closed list of five, and no other spelling SHALL be read as one of them: `surfaced`, `deferred`, `resolved`, `dismissed`, `passed`, each exactly as spelled, alone or followed by a space and further text (as in `resolved @ <time> (reason: …)`). A row whose Status cell holds anything else, is empty, or is missing because the row is too short SHALL count as unresolved, and the gate SHALL refuse. The refusal SHALL list the five values and SHALL say, for each such row, its place in the table and what its Status cell holds. When the first table of a block has a header without a Status column, every row of that table SHALL count as unresolved.

The reading SHALL be done by `scripts/clarity-gate.py`; the skill SHALL NOT count rows with a pattern of its own. The helper SHALL print one line, `clarity #N: VERDICT=proceed|refuse BLOCK=yes|no SURFACED=a DEFERRED_LEGACY=b DEFERRED_AUTO=c UNRECOGNISED=d`, and SHALL exit 0 on proceed and 1 on refuse.

The following SHALL stay as they were: a block that appears only inside a fenced code block is not a block; the block ends before the next heading of level 1, 2 or 3; a row that has no header above it, or that sits in a later table without a Status column, counts only when one of its cells is exactly `surfaced` or `deferred`.

#### Scenario: A row with Status open

- **WHEN** the block's table has one row whose Status cell is `open`
- **THEN** the gate SHALL refuse, and the message SHALL list the five values and say that row 1 has Status `open`

#### Scenario: Resolved with a suffix

- **WHEN** every row's Status cell begins with `resolved` or `dismissed` followed by a space and further text
- **THEN** the gate SHALL proceed

#### Scenario: A table of another section

- **WHEN** the block's rows are all resolved and a table under the following `## Current Status` has a cell `open`
- **THEN** the gate SHALL proceed

##### Example: a Status outside the five is an unresolved row

The table has the header `Type | Source | Question for you | Status` unless the row says otherwise.

| Status cells of the block's rows | verdict | counted as |
| --- | --- | --- |
| `open` | refuse | 1 unrecognised |
| `open` four times | refuse | 4 unrecognised |
| `Surfaced` | refuse | 1 unrecognised |
| an empty cell | refuse | 1 unrecognised |
| `resolvedish` | refuse | 1 unrecognised |
| `resolved`, `open` | refuse | 1 unrecognised |
| `resolved @ 2026-11-11T13:57:58Z (reason: …)`, `resolved (was: dismissed @ …)`, `dismissed` | proceed | nothing |
| `passed` | proceed | nothing |
| `surfaced` | refuse | 1 surfaced |
| header `Type \| Source \| Question for you \| State`, two rows | refuse | 2 unrecognised |

### Requirement: The gate SHALL stop when the issue body cannot be read

When the read of the issue body fails, Step 0.5 SHALL stop with a message that says the gate was not evaluated. A failed read SHALL NOT be treated as a body without a `### Clarity Surface` block.

#### Scenario: The read fails

- **WHEN** the command that reads the issue body exits non-zero
- **THEN** the step SHALL exit non-zero and SHALL NOT print the line about a legacy issue without a block

##### Example: a failed read is not a body without a block

The Step 0.5 block is run as written, with a stand-in for `gh`.

| the read of the issue body | exit | output |
| --- | --- | --- |
| fails | 1 | says the Clarity Surface gate was not evaluated; no line about a body without a block |
| returns a block with one row whose Status is `open` | 1 | `clarity #42: VERDICT=refuse …` |
| returns a block whose rows are all resolved | 0 | `clarity #42: VERDICT=proceed …` |
