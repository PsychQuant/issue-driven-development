## ADDED Requirements

### Requirement: The sister sweep writes nothing into a repository the user cannot write to

When `access` for the repository of the new issue is not `write`, Step 4.7 of `idd-issue` (the linked-context sister sweep) SHALL, by default, write nothing to that repository. These are the things it does not do, and the list is closed:

1. It SHALL NOT write the `### Linked-Context Siblings Filed` block into the body of the issue. It SHALL store the block in the local record of the issue, in the file `linked-context-siblings.md`, which this requirement adds to the closed list of record names. With no candidate, no record is written.
2. It SHALL NOT create a sibling issue. The Step 5 report SHALL list each candidate as a suggestion.

A candidate SHALL be filed in that repository only after the user, in the same run and after seeing the listed candidates, said explicitly which ones to file. An earlier authorisation, a configuration, and the low-bar filing default of capability `idd-ic-r011-checkpoint` do not count. In unattended mode the skill SHALL NOT ask and SHALL NOT file. The block of the step SHALL print `sweep: write` or `sweep: third-party`, and `sweep: unattended` in addition when the run is unattended and the answer is not `write`; a helper that could not run counts as `third-party`. With `write` the step goes on as before.

#### Scenario: a sibling concern noticed while filing in someone else's repository

- **WHEN** `/idd-issue` creates issue 9 in `them/up`, which the user can only read, and the sweep finds one sibling concern
- **THEN** the body of issue 9 is not edited, no issue is created for the concern, the audit block is in `.claude/.idd/them/up/9/linked-context-siblings.md` below the home folder, and the report lists the concern as a suggestion

#### Scenario: an unattended run

- **WHEN** the same happens in an unattended run
- **THEN** nothing is asked and nothing is filed in `them/up`

##### Example: the sister sweep of an issue the user cannot write to

| repository | candidates | unattended | what the Step 4.7 block does |
| --- | --- | --- | --- |
| `them/up`, read only | one | no | prints `sweep: third-party` and not `sweep: unattended`; the audit block is in the local record of issue 9; no edit is sent; the only call to GitHub is the permission read; nothing is written in the current directory |
| `them/up`, read only | none | no | prints `sweep: third-party`; no record is made |
| `them/up`, read only | one | yes | prints `sweep: unattended` as well |
| `mine/own`, admin | one | yes | prints `sweep: write` and not `sweep: unattended`; no local record |
| permissions unreadable | one | no | prints `sweep: third-party` |

- **GIVEN** the row
- **WHEN** the Step 4.7 block runs, in bash, in `/bin/bash` 3.2 and in zsh, with the home folder set to a temporary folder
- **THEN** the result is the one of the row

##### Example: the rule of the sister sweep is written down

- **GIVEN** `references/third-party-target.md`, `references/ic-r011-checkpoint.md` and `references/working-tree-writers.md`
- **WHEN** their text is read
- **THEN** the first has a section on the sister sweep that says filing upstream needs a confirmation in the same run and never happens in unattended mode, and names `linked-context-siblings.md`
- **AND** the second lists this case as the fifth in which the default file path is not taken, and points to the first
- **AND** the third names `linked-context-siblings.md` as a record that `idd-issue` writes
