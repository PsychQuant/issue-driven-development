## ADDED Requirements

### Requirement: An automatic merge needs the Round check line

The verify gate SHALL report what the report's `Round check:` line says: `cross_model` (`completed`, `not completed` or `not run`) and `severity_checked` (true only for `N / N covered` with equal numbers). Both SHALL be null when the report has no such line, more than one, or one that does not read; the status does not change. A `cross_model` other than `completed` SHALL set `process_gaps`. Every merge and push of the close stage, with a stop mode or without, SHALL stop at verified unless `cross_model` is `completed` and `severity_checked` is true, and SHALL say which is missing.

#### Scenario: A complete-looking round without the cross-model seat

- **GIVEN** a clean report that says `5 / 5 reviewers completed`, has no process-gap section, and whose `Round check:` line says `cross-model not run (declined by the user)`
- **WHEN** the close stage reads it
- **THEN** the run stops at verified

##### Example: what the gate reads from the Round check line

| The line | status | `cross_model` | `severity_checked` | `process_gaps` |
| --- | --- | --- | --- | --- |
| `cross-model completed; severity 3 / 3 covered` | clean | completed | true | false |
| `cross-model not run (declined by the user); severity 0 / 0 covered` | clean | not run | true | true |
| `cross-model not completed (exit 1); severity 2 / 2 covered` | clean | not completed | true | true |
| `cross-model completed; severity not checked (…)` | clean | completed | false | false |
| `cross-model completed; severity 2 / 3 covered` | clean | completed | false | false |
| none, or two, or one in other words | clean | null | null | false |

##### Example: what the close stage does with the Round check line

| The line | Merge |
| --- | --- |
| `cross-model completed; severity 1 / 1 covered` | yes |
| `cross-model not completed (exit 1); severity 1 / 1 covered` | no |
| `cross-model completed; severity not checked (…)` | no |
| none | no |
