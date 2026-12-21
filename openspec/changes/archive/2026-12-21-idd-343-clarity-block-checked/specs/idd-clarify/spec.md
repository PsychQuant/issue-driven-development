## ADDED Requirements

### Requirement: A new block holds only values the readers know

Before `/idd-clarify` writes a new `### Clarity Surface` block, it SHALL give that block to `scripts/clarity-gate.py --check-block` and SHALL write it only when the command exits 0. The command SHALL exit 0 only when the text is one block with one table, the table has a `Type` and a `Status` column and at least one row, every Type is exactly `terminology`, `ambiguity`, `missing-context` or `(none)`, and every Status is one of the five values that the gate of `/idd-diagnose` reads (`surfaced`, `deferred`, `resolved`, `dismissed`, `passed`). Otherwise it SHALL exit 1 and name each fault on its error output, with the row and the value. It SHALL NOT rewrite a value: the skill corrects the block and runs the check again.

#### Scenario: the model writes a type of its own

- **GIVEN** a scan that wrote the row `| **Terminology — x** | … | open |`
- **WHEN** the check runs
- **THEN** it names row 1 with its Type and its Status, nothing is written to the issue, and the skill writes `terminology` and `surfaced`

##### Example: what the check of a new block refuses

| block | exit |
| --- | --- |
| one row of each of the three types, `surfaced` | 0 |
| the row `(none)`, `passed` | 0 |
| the five columns of an unattended run, `deferred` with its reason | 0 |
| a Type in bold with a suffix | 1, names the row |
| a Type outside the list | 1 |
| the Status `open` | 1 |
| no table, no Status column, no row, or no block | 1 |

### Requirement: The row lookup reads a body with CRLF line ends

`/idd-clarify --status` SHALL find a row by its position also when the lines of the issue body end in CRLF, as they do after an edit in the browser.

#### Scenario: a body edited in the browser

- **WHEN** the body has CRLF line ends and `--status resolved=2` is given
- **THEN** the second row of the table is found, and no row of the section after the block

No executable check: the test runs the two statements cut out of the skill as they are written (suite `clarity-block-and-row`, group E); it carries no marker because this requirement has no Example.
