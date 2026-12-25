## ADDED Requirements

### Requirement: A round that lacks only the cross-model seat leaves a record

`scripts/verify-round.py` SHALL leave a record of a round whose only gap is the cross-model seat, left out because its quota was used up, so that a later decision rests on what programs saw and not on the words of a comment. `idd-verify` SHALL run the probe with `--dir`, which keeps its answer in the directory of the round, and SHALL write the gap as the one item `codex: cross-model pass incomplete — its quota is used up` below `### Process Gaps`.

`check`, called with the commit under review, SHALL write `verify-quota-seat-<commit>-<digest>.json` into the state folder of the checkout when all of these hold (a closed list): the last probe kept in the round said that the quota is used up; the seat is recorded as skipped for `quota`, every entry for the seat says so, and the round has neither an answer of the seat (`codex.md`) nor the program that calls it (`codex-seat`); the round has no array of the workflow engine (`findings.json`), which does not say which seats completed; no report of a Claude seat was written by the coordinator, or starts as if it was, and the severities were compared; and the verify gate says `only_quota_gap` for the report. `<digest>` is the SHA-256 of the whole report as it is posted, so that a second verify of the same commit leaves the record of the first report alone. The record SHALL hold the commit, that digest, the reason and the line of the probe. When the report can be posted (exit 0 or 3), the seat was skipped for `quota` and another of these does not hold, or GitHub did not render the report, `check` SHALL print why there is no record; its exit code SHALL NOT change for it.

Before anything else `check` SHALL remove the record of the same commit and the same text, however it ends, and SHALL refuse the report (exit 2) when that record cannot be removed; it SHALL leave the record of another text alone. When it writes a record, it SHALL remove those that are more than 14 days old. It SHALL write nothing where the checkout has no state folder, or where a link leads to it.

#### Scenario: The quota is used up and a person decides later

- **GIVEN** an unattended run whose probe answers that the quota is used up, with the other five reviewers complete
- **WHEN** `check` passes the report of the round
- **THEN** the record is in the state folder of the checkout, and it stays when the directory of the round is removed

##### Example: when the record of the missing seat is written

| The round | The record |
| --- | --- |
| only that seat is missing, for its quota | written |
| a second gap in the report | none, and the reason is printed |
| the coordinator wrote the report of the logic seat, in any letter case, also below a comment | none, and the reason is printed |
| the workflow engine ran the round | none, and the reason is printed |
| the cross-model seat answered or was sent, and was recorded as skipped for `quota` afterwards | none, and the reason is printed |
| GitHub did not render the report (exit 3) | none, and the reason is printed |
| the same report checked again, and refused or not rendered | the earlier record is removed |
| a second verify of the same commit, with another report | written, and the record of the first report stays |
| a reviewer returned nothing | none, and the reason is printed |
| the probe ran without `--dir`, or the last one said available | none, and the reason is printed |
| the seat was declined | none, and nothing is printed |
| the checkout has no state folder | none, and nothing is made there |

## MODIFIED Requirements

### Requirement: The cross-model seat is probed before a round is spent

In a round with a cross-model seat, `idd-verify` SHALL run `scripts/verify-round.py probe` before it dispatches any reviewer: one request of fixed text, without anything of the repository, limited to 30 seconds and ended by the program five seconds later when it has not ended itself, never repeated. It has three answers and no other: exit 0, available; exit 10, the quota is used up (the answer holds both `HTTP 429` and `usage_limit_reached`), with the reset time and its offset when the answer gives a number that reads; exit 11, cannot tell, for everything else. On 0 and on 11 the seats are dispatched as usual, without a question.

A call that is out of time and cannot be ended gets the same answer, cannot tell: the system refuses the signal, or the process group is gone. The signal is also refused when the call has just ended by itself: macOS then answers `EPERM`. The program SHALL wait at most five more seconds for it in all and SHALL NOT fail because of it, neither in `verify-round.py probe` nor in `close-stage.py init`, which makes the same probe. A folder of the probe that cannot be removed is no error either, however the call ended: the answer stays the same and the folder is left.

On 10 the round SHALL NOT start unnoticed. With `--accept-no-cross-model` the seat is left out and recorded as `quota`: it counts in T and not in R of the reviewers line, the report has a `Process Gaps` line, and no close stage merges on it by itself; only a person's decision that names the missing seat merges it (`idd-pr-hitl-modes`, requirement "A decision can merge a round without the cross-model seat"). Without the flag an attended run SHALL ask (wait for the reset, go on without the seat, cancel), and an unattended call of `idd-verify` SHALL end before any reviewer is dispatched and post nothing. A round that ends here prints `Verify stopped: cross-model probe — <the line of the probe>` last.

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

##### Example: a call that cannot be ended

| When the signal is sent | `verify-round.py probe` | `close-stage.py init` |
| --- | --- | --- |
| the call has just ended and nobody has collected it yet | exit 11 | exit 0, the run state is written |
| the system answers that it is not permitted | exit 11 | exit 0, the run state is written |
| the system answers that there is no such process group | exit 11 | exit 0, the run state is written |
| the system does not permit it and the call goes on, also when it still writes into the folder of the probe | exit 11, after waiting five seconds in all at most | exit 0, the run state is written, after waiting five seconds in all at most |
