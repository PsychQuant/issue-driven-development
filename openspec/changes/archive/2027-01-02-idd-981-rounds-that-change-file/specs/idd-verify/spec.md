## MODIFIED Requirements

### Requirement: A report says how large the change has become

For a review of a git range, `scripts/verify-round.py check` SHALL write into the report the number of files and of added and deleted lines between the base and the reviewed head, without `openspec/changes`, next to the same figures of the round before, and whether the change grew. The coordinator does not write the line.

A fix round SHALL follow `references/fix-rounds.md`: a finding that stopping with a message settles gets no new mechanism; a guarantee in a spec says no more than the program does; a scenario is added for a special case only when the issue, its Diagnosis, a Decision or the person asked for that behaviour; and a line the reviewed change did not add, and which is as wrong without the change, is a Follow-up and is not fixed in that round. To tell, the coordinator looks up who wrote the line (`git blame`) before it classifies the finding. The example of a reviewer alone is no such source for a scenario: it is an input of the test, and the general requirement covers the case, the input is refused, or the spec states the limit.

#### Scenario: A fix that adds to the change

- **GIVEN** round 2 reviewed a change of 2 added lines and the fix added one more
- **WHEN** the report of round 3 is checked
- **THEN** it states 3 added lines, 2 in the last round, and that the change grew

##### Example: what a report says about the rounds

| Round 3 reviews | In the report |
| --- | --- |
| a change of 1 file, +3, after a round with +2 | `Size of the change: 1 files, +3 -0 (last round: +2 -0; it grew …)` |
| a row to fix on a line the last fix wrote | that row, its file and line, its kind, `the last fix` |
| the rows to fix of rounds 1 and 2 | listed from the reports of those rounds |
| the same report checked twice | one such section |

### Requirement: A report shows where each round was held and whether the rounds go round

For a review of a git range, `scripts/verify-round.py check` SHALL write a table of every round so far: for each row that held the round (the Blocking rows, or, without any, the In-scope fix rows above LOW) its file and line, the kind of defect, and where the line came from. The coordinator gives the place and the kind of each such row of the round; a missing one, or a place whose file is not at the reviewed commit (a deleted file included; a missing file is the place `none`), refuses the report, also when GitHub does not render the report, in which case the rows are read from the markdown. The kind SHALL name the rule that is broken, not the subject it belongs to, and SHALL repeat the name of an earlier round only when the same rule is broken again. Where the line came from SHALL be read from git, never judged: before the change, an earlier part of the change, or the last fix.

Below the table the report SHALL state one of four things: `first round`; `no loop seen`; `going round`, with the reason; `not checked`, with the reason, when the earlier rounds could not be read or one of the last ones did not record its places. The rounds go round in exactly two cases, and in no other: everything that held each of the last two rounds came from the fix before it; or the same kind of defect held each of the last three rounds, at three places of which each follows the one of the round before. A place follows an earlier one in exactly three cases, and in no other: it is in the same file; it is on a line that the fix between the two rounds wrote; or the file of the earlier place was at the commit its round reviewed and is not at the commit of the next round (renamed, or written again under another name). When the files differ, the reason SHALL name them in the order of the rounds.

Whether a place follows another SHALL be read from their paths and from git, and whether two kinds are the same from their names alone. So the report cannot tell one rule that was broken three times from three unrelated defects that share a wide name and follow each other: the fix looks at that first (capability `idd-pr-hitl-modes`, "Rounds that go round get one fix that writes the spec first"). The line says how the next fix is made; it does not change a severity, an Action, or whether a round may be merged.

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
| three, the kind in another file in the second, on a line no fix wrote, every file still there | no loop seen |
| three, the same kind without a place | no loop seen |
| three, nothing to fix in the second | no loop seen |
| three, the same kind, the file gone after the first or after the second and the kind in another file from then on | going round |
| three, the same kind, in the third in another file on a line the last fix wrote, the first file still there, and older lines hold the rounds too | going round |
| three, the file gone after the second, and another kind in the file that came instead | no loop seen |
| three, the file gone after the first, the same kind in another file in the second, nothing to fix in the third | no loop seen |
| three unrelated defects named `date`, in three files, on lines no fix wrote | no loop seen |
| three unrelated defects named `date`, in three files, the last two on lines the fix before each wrote, and older lines hold the rounds too | going round |

##### Example: a report GitHub did not render still names its places

| GitHub renders | Place of the Blocking row | Result |
| --- | --- | --- |
| no | none given | not posted |
| no | given | exit 3, the section is in the report |
| yes | in a file the change deleted | not posted |

#### Scenario: The file was written again in another language

- **GIVEN** the same kind of defect held rounds 1 and 2 in `guard.py`, the fix after round 2 deleted that file and wrote the rule again in `Guard.swift`, and an older line holds round 3 too
- **WHEN** the report of round 3 names that kind in `Guard.swift`
- **THEN** it says `Convergence: going round`, with both files

##### Example: what became of the file of the earlier rounds

| The fix after round 2 | The kind in round 3 | `Convergence:` |
| --- | --- | --- |
| deleted `guard.py` and wrote `Guard.swift` | the same, in `Guard.swift` | `going round (… in ./guard.py, then ./Guard.swift in each of the last three rounds)`, and the gate hands the reason on |
| renamed `guard.py` to `days.py`, the line unchanged | the same, on that line | `going round (… in ./guard.py, then ./days.py in each of the last three rounds)` |
| deleted `guard.py` and wrote `Guard.swift` | another, in `Guard.swift` | `no loop seen` |
| left `guard.py` as it is | the same, on an old line of another file | `no loop seen` |
| left `pkg/__init__.py` as it is; GitHub draws that path in another way, so the posted reports name a file that never was | the same, on an old line of another file | `no loop seen` |
