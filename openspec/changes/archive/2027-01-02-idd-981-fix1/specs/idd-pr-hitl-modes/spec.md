## MODIFIED Requirements

### Requirement: Rounds that go round get one fix that writes the spec first

The verify gate SHALL report why the rounds go round in circles when the newest report's `Convergence:` line says so, and the round record SHALL keep it. When `next` would answer `fix` for such a round, it SHALL answer `fix` with `spec_first: true`, with or without a stop mode, and record that with the answer: `idd-all` then looks at the rule itself and, unless it was not one rule, writes the class of defect as a requirement with a check that covers every place the rounds named, sees the check fail, and only then changes the code (`references/fix-rounds.md`). The reason of the answer SHALL name these steps in that order. When an earlier fix of the run was such a one, whatever the look at the rule ended in, and the newest report still says so, `next` SHALL answer stop without a merge. The line SHALL NOT change an answer that is already stop, and the rules that end the loop stay as they are.

The look at the rule SHALL end in one of three answers, and in no other, which a `**Rule**:` line in the plan of that fix round states; a round that needs no other plan gets one for this line:

- `replaced`: a simpler rule makes the special cases needless. The requirement states that rule, its check covers the counterexamples of the earlier rounds, and the code, the scenarios and Examples of the special cases and the tests that carry their markers are deleted in that round, the code only after the check was seen to fail. A scenario that the issue, its Diagnosis, a Decision or the person asked for SHALL NOT be deleted without asking; an unattended run keeps such a one, and one whose source it does not know. When a scenario that is kept does not hold under the new rule, the rule is not replaced.
- `kept`: there is no such rule, with the reason.
- `not one rule`: only when the reason is one kind of defect in three rounds, and different rules were broken that share a wide name. The fix is then an ordinary one, and the next report gives each defect a name of its own. The same rule SHALL NOT get another name to make the line go away.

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

#### Scenario: The rule itself is the cause

- **GIVEN** three rounds held by the same kind of defect, each fix added one more special case with a scenario of its own, nobody asked for these scenarios, and one simpler rule is right for every counterexample of the three rounds
- **WHEN** `next` answers fix with `spec_first`
- **THEN** the plan of that fix names the new rule and the scenarios it removes, and the special cases are gone from the code, the spec and the tests before the next round

##### Example: what the answer says about the rule

| Answer | Its reason says |
| --- | --- |
| fix, `spec_first` | first see whether a simpler rule makes the special cases needless, then write the requirement with its check, see the check fail, and only then change the code |
| stop, because the rounds still go round after such a fix | the rule itself may have to change, and a person decides |
