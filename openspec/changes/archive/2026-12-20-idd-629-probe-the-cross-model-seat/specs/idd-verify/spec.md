## MODIFIED Requirements

### Requirement: A program records whether the cross-model seat completed

Whether the cross-model seat completed SHALL be recorded by the program that runs `codex-call`, on both backends, and not inferred from the wording of the report: the engine and the manual fan-out run the program `scripts/verify-round.py codex-seat` makes, which passes the arguments, the output and the exit code of `codex-call` through. The seat is `completed` only when the call exited 0 and its answer has text; `not run` only when the coordinator recorded that it was skipped, with one of the reasons `cloud`, `team`, `declined` and `quota` (the probe said its quota is used up); and `not completed` in every other case, no record included. A seat that ran another way is recorded with `seat --exit-code --output` under the same rule.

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

## ADDED Requirements

### Requirement: The cross-model seat is probed before a round is spent

In a round with a cross-model seat, `idd-verify` SHALL run `scripts/verify-round.py probe` before it dispatches any reviewer: one request of fixed text, without anything of the repository, limited to 30 seconds and ended by the program five seconds later when it has not ended itself, never repeated. It has three answers and no other: exit 0, available; exit 10, the quota is used up (the answer holds both `HTTP 429` and `usage_limit_reached`), with the reset time and its offset when the answer gives a number that reads; exit 11, cannot tell, for everything else. On 0 and on 11 the seats are dispatched as usual, without a question.

On 10 the round SHALL NOT start unnoticed. With `--accept-no-cross-model` the seat is left out and recorded as `quota`: it counts in T and not in R of the reviewers line, the report has a `Process Gaps` line, and no close stage merges on it. Without the flag an attended run SHALL ask (wait for the reset, go on without the seat, cancel), and an unattended call of `idd-verify` SHALL end before any reviewer is dispatched and post nothing. A round that ends here prints `Verify stopped: cross-model probe — <the line of the probe>` last.

#### Scenario: The quota is used up and nobody can be asked

- **GIVEN** an unattended call of `idd-verify` without `--accept-no-cross-model`
- **WHEN** the probe answers that the quota is used up
- **THEN** no reviewer is dispatched, no report is posted, and the last line names the reset time

##### Example: the three answers of the probe

| What `codex-call` does | Answer |
| --- | --- |
| writes an answer, exit 0 | available |
| `HTTP 429` with `usage_limit_reached` and a number of seconds | quota used up, with the reset time |
| the same without the number, with a number that is cut off, has an exponent or leading zeros | quota used up, no reset time |
| the same with bytes that are not UTF-8 | quota used up |
| a plain 429, a 5xx, exit 0 without an answer | cannot tell |
| does not start, does not end in time | cannot tell; what was started is ended |
