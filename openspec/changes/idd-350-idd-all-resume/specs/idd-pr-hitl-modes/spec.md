## ADDED Requirements

### Requirement: A run that names its issue goes on from a diagnosis that still holds

At the start of Phase 2, `/idd-all #N` SHALL run `scripts/diagnosis-resume.py check` and SHALL leave out `idd-diagnose` only when it exits 0. On every other exit code it SHALL run `idd-diagnose`, as before. The check SHALL exit 0 only when all of these hold; what does not hold, cannot be read or cannot be told apart SHALL mean that the issue is diagnosed again:

1. the newest Diagnosis by an author who counts (capability `actionability-gate`, one rule decides which comment is the Diagnosis) carries exactly one stamp, `<!-- idd:diagnosed-body sha256=… -->`, outside any code block;
2. it is of a meeting, or its Complexity names a tier;
3. the digest of the stamp is the one of the issue body as it is now, without its `## Current Status` block; for a body `idd-update` does not write, all of it is compared;
4. the `## Current Status` block, when there is one, agrees with its seal (capability `append-vs-modify-discipline`);
5. `clarity-gate.py` does not refuse the body;
6. the newest comment of a phase by an author who counts is not a Closing Summary;
7. the run names its issue. In the folder of an issue of a rest run (capability `idd-all-rest`) every issue is diagnosed, as before.

`idd-diagnose` SHALL take the digest before it reads the issue, and SHALL write the stamp right below the heading of its Diagnosis comment as its last step before `idd-update`, after the confirmation; a digest it lost SHALL NOT be taken again. It SHALL NOT write a stamp when the comment cannot be read or `access` for the repository is not `write`, and SHALL go on without it. The other text of the comment SHALL stay as it is.

The phase the issue is in SHALL be taken from the newest trusted comment of a phase, not from the `**Phase**` field of the body; when the two disagree, the check SHALL say so. When it exits 0 it SHALL print the text of the Diagnosis, the address of every comment after it, and the text of each of those that is neither a comment of a phase nor the dashboard. Each line of such a text SHALL be indented, so that it cannot pass for a line of the check. Only the body is looked at: a comment, a new title or a change of the code after the Diagnosis does not make the run diagnose again.

Every check after the diagnosis SHALL run whether the diagnosis was made in this run or not: the actionability gate, the guard of a run without a branch (capability `meeting-issue-type`), and in a cloud session the check of the premise. The check SHALL read GitHub through REST only and SHALL write nothing.

#### Scenario: a second run on an issue that was diagnosed

- **GIVEN** #7, whose diagnosis `idd-diagnose` finished and whose body `idd-update` wrote after it
- **WHEN** `/idd-all #7` reaches Phase 2
- **THEN** it diagnoses the issue again only when the row says so

##### Example: what happened after the diagnosis

| After the diagnosis | Phase 2 |
| --- | --- |
| nothing | goes on from it |
| `idd-update` wrote `implemented`, `needs-fix` or `verified` | goes on from it |
| the body was saved with other line ends, no word changed | goes on from it |
| comments were added | goes on from it, names each, and prints the text of a comment that belongs to no phase |
| an account that cannot write posted a `## Diagnosis` | goes on from the trusted one |
| a word of the Expected was changed, and `idd-update` ran after that or did not | diagnoses again |
| a section or a line was added below Current Status | diagnoses again |
| a person wrote a blocker into Current Status | diagnoses again |
| Current Status was written by an `idd-update` that makes no seal | diagnoses again |
| `idd-clarify` added its table | diagnoses again |
| a trusted member posted a `## Diagnosis` without a stamp | diagnoses again |
| the issue was closed with a Closing Summary and opened again | diagnoses again |
| the comments or the body cannot be read | diagnoses again |

##### Example: the diagnosis itself

| The newest trusted Diagnosis | Phase 2 |
| --- | --- |
| there is none, or only one by an account that cannot write, with a stamp that agrees | diagnoses again |
| it was broken off before its last step | diagnoses again |
| it has no Complexity, or one that defers (`Simple when triggered`) | diagnoses again |
| it is of a meeting, with or without a Complexity | goes on from it |
| its stamp stands in a code block | diagnoses again |

#### Scenario: the Phase field and the newest comment disagree

- **GIVEN** #7 with a finished diagnosis and a body that did not change
- **WHEN** the newest trusted comment and the `**Phase**` field are those of the row
- **THEN** the comment counts, and the check says when they disagree

##### Example: the Phase field against the newest comment

| Phase field | Newest trusted comment | Phase 2 | Says that they disagree |
| --- | --- | --- | --- |
| `diagnosed` | the Diagnosis | goes on | no |
| `created` | the Diagnosis | goes on | yes |
| `diagnosed` | `## Implementation Complete` | goes on | yes |
| `needs-fix` | `## Verify: #7` | goes on | no |
| `diagnosed` | `## Closing Summary` | diagnoses again | yes |
| `diagnosed` | none of a phase | diagnoses again | no |
