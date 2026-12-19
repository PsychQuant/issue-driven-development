## MODIFIED Requirements

### Requirement: A Status outside the five values SHALL count as unresolved

The Step 0.5 gate SHALL find the Status column of a `### Clarity Surface` table from the table's header (the header cell that reads `Status`) and SHALL judge every row of that table by its Status cell. The values are a closed list of five, and no other spelling SHALL be read as one of them: `surfaced`, `deferred`, `resolved`, `dismissed`, `passed`, each exactly as spelled, alone or followed by a space and further text (as in `resolved @ <time> (reason: …)`). A row whose Status cell holds anything else, is empty, or is missing because the row is too short SHALL count as unresolved, and the gate SHALL refuse. The refusal SHALL list the five values and SHALL say, for each such row, its place in the table and what its Status cell holds. When the first table of a block has a header without a Status column, every row of that table SHALL count as unresolved.

The reading SHALL be done by `scripts/clarity-gate.py`; the skill SHALL NOT count rows with a pattern of its own. The helper SHALL print one line, `clarity #N: VERDICT=proceed|refuse BLOCK=yes|no SURFACED=a DEFERRED_LEGACY=b DEFERRED_AUTO=c UNRECOGNISED=d`, and SHALL exit 0 on proceed and 1 on refuse.

A table SHALL be read whether or not its rows begin with `|`, which Markdown does not require: a run of consecutive lines that each hold a `|`, whose header is the line directly above the first separator line of the run.

A fenced code block SHALL be read as CommonMark defines it: opened by at most three leading blanks and at least three backticks (with no further backtick on the line) or at least three tildes, and closed only by a line that holds nothing but the same character, at least as many of them. When a fence is still open at the end of the body and holds a `### Clarity Surface` heading, or rows of a block that began before it, the gate SHALL refuse, counting one unrecognised row, and SHALL name the line the fence was opened on; it SHALL NOT report that the body has no block.

The following SHALL stay as they were: a block that appears only inside a closed fenced code block is not a block; the block ends before the next heading of level 1, 2 or 3; a row that has no header above it, or that sits in a later table without a Status column, counts only when one of its cells is exactly `surfaced` or `deferred`.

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

##### Example: a table without leading pipes, and code fences

| the issue body | verdict | counted as |
| --- | --- | --- |
| a block whose table has no leading pipes, with rows `surfaced`, `open` and `resolved` | refuse | 1 surfaced, 1 unrecognised |
| a line `One of a \| b applies:` directly above a table with a row `open` | refuse | 1 unrecognised |
| a block with a surfaced row between two `~~~` lines, or between two lines of four backticks | proceed | no block |
| `~~~`, three backticks, `~~~`, then a block with a surfaced row | refuse | 1 surfaced |
| four blanks and three backticks, then a block with a surfaced row | refuse | 1 surfaced |
| a fence that is never closed, then a block with a surfaced row | refuse | 1 unrecognised |
| a block heading, then a fence that is never closed, then a surfaced row | refuse | 1 unrecognised |
