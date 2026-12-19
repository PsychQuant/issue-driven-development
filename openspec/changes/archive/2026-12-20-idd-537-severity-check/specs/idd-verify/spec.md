## ADDED Requirements

### Requirement: A report does not lower a reviewer's severity

`scripts/verify-round.py check` SHALL compare the report with what the reviewers returned: the engine's findings array in `findings.json` when the round has one, otherwise the `FINDING <SEVERITY>: <title>` lines of every reviewer's saved report. On both backends a completed cross-model seat is read from its own answer, in place of what the engine reports for it: an answer with neither a `FINDING` nor a `NO FINDINGS` line counts as findings that cannot be read. Each finding of MEDIUM or above (CRITICAL, P0, HIGH, P1, MEDIUM, P2) SHALL be assigned by the coordinator's row map to a row of the report, and the check SHALL refuse the report when a finding has no row or its row has a lower severity. A finding judged not to stand keeps its severity and gets the Action `Rejected`. When the findings of any source cannot be read, the check SHALL NOT refuse the report for that: it SHALL write `severity not checked` and the source into the line below.

The check SHALL write exactly one line `Round check: cross-model <state>; severity <N / N covered, or not checked with the reason>` right after the reviewers line. It SHALL remove an earlier such line before it checks anything, and a report it refuses SHALL have none.

#### Scenario: A finding recorded one level lower

- **GIVEN** the logic reviewer returned `FINDING MEDIUM: null is not handled`
- **WHEN** the report's row for it says LOW
- **THEN** the check exits 1 and names the finding, its severity and the row

##### Example: what the Round check line says

| The round | The line |
| --- | --- |
| the cross-model answer has no `FINDING` line | `Round check: cross-model completed; severity not checked (no FINDING line from codex)` |
| `codex-call` ended with 1, one MEDIUM finding in its row | `Round check: cross-model not completed (exit 1); severity 1 / 1 covered` |
| the security reviewer returned nothing | `Round check: cross-model not completed (exit 1); severity not checked (no FINDING line from security)` |
| the engine's array with one MEDIUM and one INFO finding | `Round check: cross-model not completed (exit 1); severity 1 / 1 covered` |
| a `findings.json` that does not parse | `Round check: cross-model not completed (exit 1); severity not checked (findings.json is not the engine's array)` |
