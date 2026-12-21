## ADDED Requirements

### Requirement: Rounds that go round get one fix that writes the spec first

The verify gate SHALL report why the rounds go round in circles when the newest report's `Convergence:` line says so, and the round record SHALL keep it. When `next` would answer `fix` for such a round, it SHALL answer `fix` with `spec_first: true`, with or without a stop mode, and record that with the answer: `idd-all` then writes the class of defect as a requirement with a check that covers every place the rounds named, sees the check fail, and only then changes the code (`references/fix-rounds.md`). When an earlier fix of the run was such a one and the newest report still says so, `next` SHALL answer stop without a merge. The line SHALL NOT change an answer that is already stop, and the rules that end the loop stay as they are.

A run without a stop mode that reaches its round limit with findings left, Blocking ones included, SHALL open the pull request as for any round that is not clean, SHALL NOT merge, and SHALL list the findings that are left in the run report. Only a security vulnerability among the Blocking rows ends the run without a push.

#### Scenario: The loop does not end after the spec was written

- **GIVEN** a run with stop mode `exhaustive-all` whose third round got a fix with `spec_first`
- **WHEN** the report of the fourth round says the rounds still go round
- **THEN** `next` answers stop without a merge, and the pull request is open with the remaining findings listed

##### Example: next when the rounds go round in circles

| Stop mode | Newest report | An earlier `spec_first` fix | Answer |
| --- | --- | --- | --- |
| `exhaustive-all` | goes round | no | fix, `spec_first` |
| `exhaustive-all` | goes round | yes | stop, no merge |
| `exhaustive-all` | does not | yes or no | fix |
| none, round 1 of 2 | goes round | no | fix, `spec_first` |
| none, round 2 of 2 | goes round | no | stop, no merge |
| `exhaustive-blocking`, 0 Blocking | goes round | no | stop, merge |

##### Example: what becomes of a run at its limit

| What is left after the last round | The run |
| --- | --- |
| a Blocking finding | opens the pull request, does not merge |
| a Blocking finding that is a security vulnerability | ends without a push |
