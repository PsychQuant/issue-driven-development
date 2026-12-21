## MODIFIED Requirements

### Requirement: A report shows where each round was held and whether the rounds go round

For a review of a git range, `scripts/verify-round.py check` SHALL write a table of every round so far: for each row that held the round (the Blocking rows, or, without any, the In-scope fix rows above LOW) its file and line, the kind of defect, and where the line came from. The coordinator gives the place and the kind of each such row of the round; a missing one, or a place whose file is not at the reviewed commit (a deleted file included; a missing file is the place `none`), refuses the report, also when GitHub does not render the report, in which case the rows are read from the markdown. Where the line came from SHALL be read from git, never judged: before the change, an earlier part of the change, or the last fix.

Below the table the report SHALL state one of four things: `first round`; `no loop seen`; `going round`, with the reason; `not checked`, with the reason, when the earlier rounds could not be read or one of the last ones did not record its places. The rounds go round in exactly two cases, and in no other: everything that held each of the last two rounds came from the fix before it; or the same kind of defect in the same file held each of the last three rounds. The line says how the next fix is made; it does not change a severity, an Action, or whether a round may be merged.

#### Scenario: Two fixes in a row bring the next finding

- **GIVEN** what held rounds 2 and 3 is on lines that the fix before each of them wrote
- **WHEN** the report of round 3 is checked
- **THEN** it says `Convergence: going round`, and why

##### Example: when the rounds go round in circles

| Rounds | State |
| --- | --- |
| one | first round |
| two, the second from the last fix | no loop seen |
| three, the last two held by the last fix only | going round |
| three, one of the last two also held by an older line | no loop seen |
| three, the same kind in the same file in each | going round |
| three, the kind in another file in the second | no loop seen |
| three, the same kind without a place | no loop seen |
| three, nothing to fix in the second | no loop seen |

##### Example: a report GitHub did not render still names its places

| GitHub renders | Place of the Blocking row | Result |
| --- | --- | --- |
| no | none given | not posted |
| no | given | exit 3, the section is in the report |
| yes | in a file the change deleted | not posted |
