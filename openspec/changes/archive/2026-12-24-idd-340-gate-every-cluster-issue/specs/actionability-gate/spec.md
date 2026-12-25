## ADDED Requirements

### Requirement: A cluster is judged as a whole before anything is started

When `idd-implement` is given more than one issue, it SHALL evaluate the actionability gate for every distinct issue of the list before the tree-lock, the creation of a branch, and any comment or other write. It SHALL evaluate all of them and print each verdict with its reasons, also after one was withheld. When any issue is withheld, is a diagnosed `meeting` issue, or cannot be read, the run SHALL stop for the whole list: nothing is started for any issue, no issue is left out on the skill's own account, and the last line SHALL name every issue that stopped it. A list that is empty or was not filled in SHALL stop the run as well.

The evaluation is the same shared shape that the other gate copies have. `idd-plan` takes one issue. `idd-all` with several issues runs one whole pipeline after the other, and each evaluates its own gate; one that stops does not stop the others. Neither has a cluster path, so this requirement does not apply to them.

#### Scenario: One issue of a cluster is withheld

- **WHEN** `/idd-implement #34 #36 #38 --pr` is run, #36 carries the `parking-lot` label and #38 has a non-empty `### Blocking` section
- **THEN** the verdicts of all three issues are printed, with the reasons of #36 and #38
- **AND** no tree-lock is taken, no branch is created and no comment is written for any of the three

##### Example: what Step 0.35 answers for a cluster

| The list | The step | Its last line names |
| --- | --- | --- |
| two actionable issues | goes on | none |
| #34 actionable, #36 parked, #38 blocked | stops | #36 #38 |
| #34 actionable, #40 a diagnosed meeting | stops | #40 |
| #42 cannot be read, #34 actionable | stops, and #34 is still judged | #42 |
| #36 parked, alone | stops | #36 |
| #34 given twice | judges it once and goes on | none |
| the placeholder, or nothing | stops before any read | none |
