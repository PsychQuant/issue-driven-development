## MODIFIED Requirements

### Requirement: The cross-model seat is probed before a round is spent

In a round with a cross-model seat, `idd-verify` SHALL run `scripts/verify-round.py probe` before it dispatches any reviewer: one request of fixed text, without anything of the repository, limited to 30 seconds and ended by the program five seconds later when it has not ended itself, never repeated. It has three answers and no other: exit 0, available; exit 10, the quota is used up (the answer holds both `HTTP 429` and `usage_limit_reached`), with the reset time and its offset when the answer gives a number that reads; exit 11, cannot tell, for everything else. On 0 and on 11 the seats are dispatched as usual, without a question.

A call that is out of time and cannot be ended gets the same answer, cannot tell: the system refuses the signal, or the process group is gone. The signal is also refused when the call has just ended by itself: macOS then answers `EPERM`. The program SHALL wait at most five more seconds for it in all and SHALL NOT fail because of it, neither in `verify-round.py probe` nor in `close-stage.py init`, which makes the same probe. When the call still runs after that wait, the line that both print SHALL say that it could not be ended and name its pid (`the call (pid N) could not be ended`); a call that has ended SHALL NOT get these words. A folder of the probe that cannot be removed is no error either, however the call ended: the answer stays the same and the folder is left.

On 10 the round SHALL NOT start unnoticed. With `--accept-no-cross-model` the seat is left out and recorded as `quota`: it counts in T and not in R of the reviewers line, the report has a `Process Gaps` line, and no close stage merges on it. Without the flag an attended run SHALL ask (wait for the reset, go on without the seat, cancel), and an unattended call of `idd-verify` SHALL end before any reviewer is dispatched and post nothing. A round that ends here prints `Verify stopped: cross-model probe — <the line of the probe>` last.

#### Scenario: The quota is used up and nobody can be asked

- **GIVEN** an unattended call of `idd-verify` without `--accept-no-cross-model`
- **WHEN** the probe answers that the quota is used up
- **THEN** no reviewer is dispatched, no report is posted, and the last line names the reset time

##### Example: the three answers of the probe

| What `codex-call` does | Answer |
| --- | --- |
| writes an answer, exit 0 | available |
| the same, and the folder of the probe cannot be removed | available |
| `HTTP 429` with `usage_limit_reached` and a number of seconds | quota used up, with the reset time |
| the same without the number, with a number that is cut off, has an exponent or leading zeros | quota used up, no reset time |
| the same with bytes that are not UTF-8 | quota used up |
| a plain 429, a 5xx, exit 0 without an answer | cannot tell |
| does not start, does not end in time | cannot tell; what was started is ended when the system permits it |

#### Scenario: The call cannot be ended when its time is up

- **GIVEN** a `codex-call` that has not ended in time
- **WHEN** the signal that ends it fails
- **THEN** the answer is cannot tell, and the run goes on
- **AND** when the call still runs, the line names its pid

##### Example: a call that cannot be ended

| When the signal is sent | `verify-round.py probe` | `close-stage.py init` | The line says `the call (pid N) could not be ended` |
| --- | --- | --- | --- |
| the call has just ended and nobody has collected it yet | exit 11 | exit 0, the run state is written | no |
| the system answers that it is not permitted, and the call has ended | exit 11 | exit 0, the run state is written | no |
| the system answers that there is no such process group | exit 11 | exit 0, the run state is written | no |
| the system does not permit it and the call goes on, also when it still writes into the folder of the probe | exit 11, after waiting five seconds in all at most | exit 0, the run state is written, after waiting five seconds in all at most | yes |
