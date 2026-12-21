## ADDED Requirements

### Requirement: A report says how large the change has become

For a review of a git range, `scripts/verify-round.py check` SHALL write into the report the number of files and of added and deleted lines between the base and the reviewed head, without `openspec/changes`, next to the same figures of the round before, and whether the change grew. The coordinator does not write the line.

A fix round SHALL follow `references/fix-rounds.md`: a finding that stopping with a message settles gets no new mechanism; a guarantee in a spec says no more than the program does; and a line the reviewed change did not add, and which is as wrong without the change, is a Follow-up and is not fixed in that round. To tell, the coordinator looks up who wrote the line (`git blame`) before it classifies the finding.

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
