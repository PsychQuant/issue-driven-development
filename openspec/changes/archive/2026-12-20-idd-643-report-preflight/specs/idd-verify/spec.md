## ADDED Requirements

### Requirement: A report is checked before it is posted

Before `idd-verify` posts a master report it SHALL run `scripts/verify-round.py check` on the file it is about to post, and SHALL NOT post a report the check refuses (exit 1); the check SHALL name each row or line to correct. The check SHALL refuse a report when, in a table whose header ends in `Action`, a row split at every vertical bar without a backslash (in a code span too) does not have as many cells as the header, an Action cell is not one of `Blocking`, `In-scope fix`, `Follow-up` and `Rejected`, or a Severity cell holds anything other than one severity. It SHALL then have GitHub render the report and SHALL refuse it when `scripts/verify-gate.py`, the program that reads the report after it is posted, reports `unparseable`. The header is compared without its inline formatting. A table inside a fenced code block, or indented by four columns, is not read. Which rows the report has is read from the rendering: a report whose rendered findings rows are not those of its markdown tables SHALL be refused. When GitHub does not render the report, the check SHALL exit 3 and say that the gate has not read it; such a report may be posted, and its `Round check:` line says that the severities were not checked.

#### Scenario: A vertical bar in a code span

- **GIVEN** a findings row whose Finding cell suggests a shell command with `||` in a code span, without backslashes
- **WHEN** the check runs
- **THEN** it exits 1 and names the row and its number of cells, and the report is not posted

##### Example: which reports may be posted

| The report | Exit |
| --- | --- |
| every row and line reads, verdict FAIL | 0 |
| a bare vertical bar, or two, in a code span of a cell | 1 |
| an Action other than the four | 1 |
| a Severity cell `HIGH（codex）` | 1 |
| a verdict line whose count differs from the table | 1 |
| two verdict lines | 1 |
| a row whose severity is below what a reviewer gave, or a reviewer finding of MEDIUM or above in no row | 1 |
| GitHub does not render it, the rest passes | 3 |
| a malformed table quoted in a code block | 0 |
