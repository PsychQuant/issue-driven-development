## ADDED Requirements

### Requirement: A program records whether the cross-model seat completed

Whether the cross-model seat completed SHALL be recorded by the program that runs `codex-call`, on both backends, and not inferred from the wording of the report: the engine and the manual fan-out run the program `scripts/verify-round.py codex-seat` makes, which passes the arguments, the output and the exit code of `codex-call` through. The seat is `completed` only when the call exited 0 and its answer has text; `not run` only when the coordinator recorded that it was skipped, with one of the reasons `cloud`, `team` and `declined`; and `not completed` in every other case, no record included. A seat that ran another way is recorded with `seat --exit-code --output` under the same rule.

#### Scenario: The wrapper agent returns although the call failed

- **GIVEN** `codex-call` ends with TIMEOUT and the engine counts the seat as completed
- **WHEN** the report is checked
- **THEN** its `Round check:` line says `cross-model not completed (timed out)`

##### Example: how the seat's end is recorded

| What happened | State |
| --- | --- |
| the seat never ran | not completed |
| exit 0, the answer has text | completed |
| exit 0, no text | not completed |
| exit 1 | not completed |
| detached and never polled | not completed |
| polled: `DONE`, the file has text | completed |
| polled: `DONE`, the file is not there | not completed |
| polled: `TIMEOUT` or `FAILED` | not completed |
| `codex-call` could not be started | not completed |
| skipped in a cloud session | not run |
