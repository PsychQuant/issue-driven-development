## ADDED Requirements

### Requirement: The summary of an issue body follows its Clarity rows

An issue body may open with a summary that says what a person has to do (capability `plain-summary`). While a row of its `### Clarity Surface` has no answer (`surfaced`, `deferred` with any reason, a value the gate does not know, or no Status cell), that item SHALL begin with the sentence `ASK` of `scripts/clarity-rows.py`, in the language of the item; when every row has an answer the sentence SHALL be gone, and `沒有` or `Nothing` stands there when nothing else is left. Nothing else in the body SHALL change for it, and a body without such a summary SHALL stay as it is.

Whoever adds rows to an issue body SHALL pass the new body through `clarity-rows.py summary` in the same write: Step 6 of `/idd-clarify`, and Step 4.6 of `/idd-issue` with its placeholder. `clarity-rows.py apply` SHALL do the same by itself, except when every entry is `later`. When the body has such a summary and the Markdown parser is missing, both SHALL exit 6 and print no body.

#### Scenario: The summary of the body follows the rows

- **GIVEN** an issue body whose summary asks nothing of a person
- **WHEN** a scan adds a `surfaced` row, and later the row is answered
- **THEN** the summary first asks a person to answer the rows, and then asks nothing again

##### Example: what the summary asks for

| The rows | The item before | The item after |
| --- | --- | --- |
| one is `surfaced`, `open`, or deferred with the registered reason | 沒有, or Nothing in English | `ASK` in that language |
| the same | another sentence | `ASK`, then the other sentence |
| some were answered by `apply`, one is left | `ASK` | `ASK` |
| all were answered by `apply` | `ASK`, or `ASK` and another sentence | 沒有, or the other sentence |
| `later` for each row | 沒有 | 沒有: the body as it was, byte for byte |
| one waits, no parser for Markdown | 沒有 | exit 6, no body |

## MODIFIED Requirements

### Requirement: Source preservation guard SHALL apply across all modes

`/idd-clarify` SHALL NOT modify source blockquotes (lines beginning with `>`) per IC_R007 verbatim preservation, and SHALL NOT modify any existing `### ` heading content beyond emitting its own `### Clarity Surface` block at the body tail. Scan mode appends; update mode modifies only the targeted row's status field within its own emitted block. The one other thing either mode changes is the item of the summary that says what a person has to do (requirement "The summary of an issue body follows its Clarity rows").

#### Scenario: Source blockquote untouched

- **WHEN** scan mode runs on an issue whose body contains `> verbatim user statement`
- **THEN** the blockquote SHALL appear unchanged in the body after scan mode emits its `### Clarity Surface` block

#### Scenario: Pre-existing heading untouched

- **WHEN** scan mode runs on an issue whose body contains `## Problem` and `## Expected` sections
- **THEN** both sections SHALL appear unchanged in the body after scan mode emits its `### Clarity Surface` block at the body tail

---

### Requirement: One helper lists the unanswered rows and writes several back at once

`scripts/clarity-rows.py` SHALL be the one program that lists the unanswered rows of an issue body and the one that writes their Status cells. The body comes on standard input; it reads and writes nothing on GitHub.

Rows SHALL be numbered from 1 over the whole body: the data rows of the first table of the first `### Clarity Surface` block, then those of every further table with a Status column, in that block and in later ones. A second scan adds a second block and the gate reads both, so a row of either has a number.

`list --issue N` SHALL take the verdict from `scripts/clarity-gate.py`. When the gate proceeds, or refuses and no row can be asked, it SHALL print what the gate printed and exit as the gate did (0 or 1). Otherwise it SHALL exit 10 and print `clarity #N: ASK=a OTHER=b` and one JSON object for each row the gate counts as unresolved and that has a Status cell: its round (at most four rows each), number, identifier, type, source, question and status. In a block whose header has no `Question for you` column (written before #294) the question is the cell of the `Suggested canonical` column. A row deferred with the registered reason does not stop the gate and SHALL NOT be listed. Exit 10 is not a pass. Text of the issue SHALL be printed without control characters.

`apply` SHALL take either `--status action=row[,reason]`, once or several times, or `--answers FILE`, a JSON list of entries with row, identifier, action (`resolved`, `dismissed` or `later`) and, except for `later`, a reason. It SHALL print the new body, in which only the Status cells of the rows that were answered differ, and the summary as requirement "The summary of an issue body follows its Clarity rows" says; `later` SHALL leave its row as it is. It SHALL be all or nothing: when one entry is refused, no body is printed. It SHALL exit 2 on usage or a file of another form, 3 without a block, 4 for a row that does not exist, and 5 when the identifier is not that of the row as it now stands, so that an answer lands neither on another row nor on one that was answered in the meantime.

#### Scenario: Rows of two blocks are answered in one write

- **GIVEN** a body with two `### Clarity Surface` blocks and five unanswered rows
- **WHEN** the rows are listed and an answers file with some of them is applied
- **THEN** the rows are numbered on over both blocks, the fifth is in the second round, and one new body holds every answer

##### Example: what the helper lists

| body | exit | listed |
| --- | --- | --- |
| rows 1 to 4: `surfaced`, `resolved …`, `surfaced`, `open`; in a second block rows 5 and 6: `surfaced`, `deferred` | 10 | 1, 3, 4, 5 in round 1, and 6 in round 2 |
| all rows resolved, or no block | 0 | the output of the gate |
| only a row deferred with the registered reason | 0 | the output of the gate |
| a table without a Status column | 1 | the refusal of the gate |
| a row without a Status cell and a `surfaced` one | 10 | the second, with `OTHER=1` |
| a `surfaced` row under the older header `Type \| Source \| Suggested canonical \| Status` | 10 | the row, with the suggested word as its question |

##### Example: what the helper writes

The first body of the example above.

| entries | exit | result |
| --- | --- | --- |
| row 1 `resolved`, row 3 `later`, row 5 `dismissed`, with their identifiers | 0 | the Status cells of rows 1 and 5 change, nothing else |
| rows 1 and 3, and the question of row 3 has changed since | 5 | no body |
| rows 1 and 3, and row 1 was answered by somebody else since | 5 | no body |
| `later` for each row | 0 | the body as it was, byte for byte |
| `--status resolved=1,x --status resolved=9,x` | 4 | no body |
| an entry without an identifier, without a reason, or with the action `surfaced` | 2 | no body |
