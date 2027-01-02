## MODIFIED Requirements

### Requirement: A run that names its issue goes on from a diagnosis that still holds

At the start of Phase 2, `/idd-all #N` SHALL run `scripts/diagnosis-resume.py check` and SHALL leave out `idd-diagnose` only when it exits 0. On every other exit code it SHALL run `idd-diagnose`, as before. The check SHALL exit 0 only when all of these hold; what does not hold, cannot be read or cannot be told apart SHALL mean that the issue is diagnosed again:

1. the newest Diagnosis by an author who counts (capability `actionability-gate`, one rule decides which comment is the Diagnosis) carries exactly one stamp, `<!-- idd:diagnosed-body sha256=… -->`, outside any code block;
2. it is of a meeting, or its Complexity names a tier;
3. its `### Type` is the one `idd-diagnose` would write from the labels and the body as they are now (`issue-labels.py type-signals`; a `meeting` of the body only when the author of the issue is `OWNER`, `MEMBER` or `COLLABORATOR`; without any signal, any type but `meeting`), and the labels are not of two types;
4. the digest of the stamp is the one of the issue body as it is now, without its `## Current Status` block, but with the mark that says that something else than `idd-update` changed an earlier one (capability `append-vs-modify-discipline`); for a body `idd-update` does not write, all of it is compared. For an issue that asks for sources (capability `evidence-modes`; the flag of the run counts) the heading and the table of `### Unsourced claims` are left out as well, when they are exactly as IDD writes them, since IDD itself adds and settles its rows; and the digest holds that mode, so that a Diagnosis made in the other mode does not hold. For every other issue nothing is left out, and that table counts like any other text;
5. the `## Current Status` block, when there is one, agrees with its seal (same capability);
6. `clarity-gate.py` does not refuse the body;
7. no Closing Summary by an author who counts stands in the comment of the Diagnosis or in a later one, as a heading of any level outside a code block, a quote or a list, and whatever comments follow it;
8. the issue is open, and was not opened again at or after the time of the Diagnosis. The events of the issue SHALL be read when the issue says that it was opened again, or does not say; when it says so and no such event is found, the condition does not hold;
9. the run names its issue. In the folder of an issue of a rest run (capability `idd-all-rest`) every issue is diagnosed, as before.

`idd-diagnose` SHALL take the digest before it reads the issue, and SHALL write the stamp right below the heading of its Diagnosis comment as its last step before `idd-update`, after the confirmation; a digest it lost SHALL NOT be taken again. It SHALL NOT write a stamp when the comment cannot be read or `access` for the repository is not `write`, and SHALL go on without it. The other text of the comment SHALL stay as it is.

The phase the issue is in SHALL be taken from the newest trusted comment of a phase, not from the `**Phase**` field of the body; when the two disagree, the check SHALL say so. Apart from a Closing Summary, a comment SHALL count as one of a phase only when it opens with the heading in the exact form the skills write.

When it exits 0 the check SHALL print, in this order: how many days old the Diagnosis is and how many commits came to the default branch since, or that this cannot be told; the text of the Diagnosis; the address of every later comment by an author who counts, with the text of the newest Verify and of each one that is neither a comment of a phase nor the dashboard; and of the later comments by other accounts only their number and the author and address of the newest 20. Each line of a text SHALL be indented, so that it cannot pass for a line of the check. Neither the age of the Diagnosis, nor a new title, nor a change of the code, nor a comment other than one the conditions name makes the run diagnose again.

After the check exits 0, and before Phase 3, the block SHALL make sure that the files of the issue are in the directory of the run: `process-attachments.sh` `check` and `verify`, and `download` when either answers 1. When one of them answers anything else than 0 in the end, the issue SHALL be diagnosed again. The last line of the block gives the exit code that counts; without a last line that gives 0, the issue SHALL be diagnosed again. Phase 3 SHALL take up the findings of the printed Verify first.

Every check after the diagnosis SHALL run whether the diagnosis was made in this run or not: the actionability gate, the guard of a run without a branch (capability `meeting-issue-type`), and in a cloud session the check of the premise, which reads the score the Diagnosis gave when it was made, whatever its age. The check SHALL read GitHub through REST only and SHALL write nothing. When the author of the issue cannot write to the repository and that table was left out, it SHALL say that the author can change the table.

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
| comments were added | goes on from it, names each, and prints the text of a trusted comment that belongs to no phase |
| a verify that failed was posted | goes on from it, and prints that Verify |
| a trusted member posted `## Verify the root cause first` | goes on from it, and prints that comment |
| 25 comments by an account that cannot write were added | goes on from it, and prints their number and the address of 20 of them |
| an account that cannot write posted a `## Diagnosis` | goes on from the trusted one |
| a word of the Expected was changed, and `idd-update` ran after that or did not | diagnoses again |
| a section or a line was added below Current Status, and `idd-update` ran after that, once or twice, or did not | diagnoses again |
| the same, and the issue was diagnosed after it | goes on from the new Diagnosis |
| the label `meeting` was set, alone or next to `bug` | diagnoses again |
| a person wrote a blocker into Current Status | diagnoses again |
| Current Status was written by an `idd-update` that makes no seal | diagnoses again |
| `idd-clarify` added its table | diagnoses again |
| a trusted member posted a `## Diagnosis` without a stamp | diagnoses again |
| the issue was closed with a Closing Summary and opened again, whatever comments followed | diagnoses again |
| a `### Closing Summary` stands in an Implementation Complete | diagnoses again |
| the issue was closed without a summary and opened again | diagnoses again |
| the issue was opened again before the Diagnosis | goes on from it |
| the events of an issue that was opened again cannot be read | diagnoses again |
| the files of the issue are not in the directory of the run | fetches them and goes on from it |
| the files of the issue cannot be fetched | diagnoses again |
| the comments or the body cannot be read | diagnoses again |

##### Example: rows of the table of claims without a source

| The issue | After the digest was taken | Phase 2 |
| --- | --- | --- |
| asks for sources | `idd-diagnose` added the table with a row, and made its comment | goes on from it |
| asks for sources | a row was added and one was settled, and `idd-update` ran after that | goes on from it |
| asks for sources, its author cannot write | a row was added | goes on from it, and says that the author can change the table |
| asks for sources | a sentence was added below the table, or a word behind its heading, or a fifth cell in a row | diagnoses again |
| asks for nothing | the table was added | diagnoses again, as for any other text |
| asked for nothing | the label `evidence:sourced` was set, or the run has `--evidence sourced` | diagnoses again |
| asked for sources | the label was taken off | diagnoses again |
| has a configuration with the key `evidence_modes` | nothing | diagnoses again |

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
