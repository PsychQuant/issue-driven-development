## MODIFIED Requirements

### Requirement: A report is checked before it is posted

Before `idd-verify` posts a master report it SHALL run `scripts/verify-round.py check` on the file it is about to post, and SHALL NOT post a report the check refuses (exit 1); the check SHALL name each row or line to correct. The check SHALL refuse a report when, in a table whose header ends in `Action`, a row split at every vertical bar without a backslash (in a code span too) does not have as many cells as the header, an Action cell is not one of `Blocking`, `In-scope fix`, `Follow-up` and `Rejected`, or a Severity cell holds anything other than one severity. It SHALL then have GitHub render the report and SHALL refuse it when `scripts/verify-gate.py`, the program that reads the report after it is posted, reports `unparseable`, or when its verdict is PASS and a row of severity above LOW (none of LOW, INFO and P3) has the Action `In-scope fix`: such a round still has something to fix, so with 0 Blocking rows too its verdict is FAIL. `scripts/verify-gate.py` SHALL go on reading such a report as `not_clean`, for the reports that were posted before. The header is compared without its inline formatting. A table inside a fenced code block, or indented by four columns, is not read. Which rows the report has is read from the rendering: a report whose rendered findings rows are not those of its markdown tables SHALL be refused. When GitHub does not render the report, the check SHALL exit 3 and say that the gate has not read it; it SHALL still refuse the report when a line of it starts with `**PASS**` and its own tables hold such an `In-scope fix` row; any other such report may be posted, and its `Round check:` line says that the severities were not checked.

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

#### Scenario: PASS over something left to fix

- **GIVEN** a round with 0 Blocking rows and one MEDIUM In-scope fix row
- **WHEN** the report says PASS and the check runs
- **THEN** it exits 1, names the row and says to write FAIL, and the report is not posted

##### Example: which verdict fits a round without a Blocking row

| Rows of the report | Verdict | Exit |
| --- | --- | --- |
| one In-scope fix of MEDIUM, P2, HIGH, P1, CRITICAL or P0 | PASS | 1, and the row is named |
| one MEDIUM In-scope fix | FAIL | 0 |
| In-scope fix rows 4 MEDIUM, 5 LOW, 6 HIGH | PASS | 1, and rows 4 and 6 are named |
| one In-scope fix of LOW, INFO or P3 | PASS | 0 |
| one MEDIUM Follow-up, or one MEDIUM Rejected | PASS | 0 |
| one MEDIUM In-scope fix, and GitHub does not render the report | PASS | 1, and the row is named |
| one MEDIUM In-scope fix, and GitHub does not render the report | FAIL | 3 |
| one LOW In-scope fix, and GitHub does not render the report | PASS | 3 |

### Requirement: The verified tag of a run led by idd-all stays local

When the aggregate verdict is PASS and auto-tagging is on, `idd-verify` SHALL tag the verified commit `idd-<N>-verified`. With any other verdict, when the step is not told the verdict, or when the configuration sets `auto_tag.enabled` to `false`, it SHALL place no tag, here or on the remote. In a run led by `/idd-all` it SHALL NOT push the tag, whatever the interaction mode: pushing it would send the branch's commits before the local CI gate. A run is led by `/idd-all` when the run state of that issue (`.claude/.idd/state/idd-all-run-<N>.json`) is there or the session is marked unattended; a mark left by an earlier run only means that the tag is not pushed. In every other run the tag is pushed as before. `idd-all` SHALL list the tag in its table of actions, as local.

#### Scenario: The CI gate fails after a clean verify

- **GIVEN** a `/idd-all` run whose verify passed
- **WHEN** the local CI gate then fails and the branch is not pushed
- **THEN** no tag of the run is on the remote either

##### Example: where the verified tag goes

| Run | Local tag | Remote tag |
| --- | --- | --- |
| a person ran `/idd-verify` | yes | yes |
| led by `/idd-all`, attended | yes | no |
| led by `/idd-all`, unattended | yes | no |
| marked unattended, no run state | yes | no |
| the run state of another issue | yes | yes |
| a person ran `/idd-verify`, the verdict is FAIL | no | no |
| a person ran `/idd-verify`, the step is not told the verdict | no | no |
| a person ran `/idd-verify`, `auto_tag.enabled` is `false` | no | no |
