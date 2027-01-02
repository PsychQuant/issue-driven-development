## MODIFIED Requirements

### Requirement: One rule decides which comment is the Diagnosis

A comment SHALL count as a Diagnosis only when one of its lines is the heading `## Diagnosis`: at most three leading blanks, then exactly `## Diagnosis`, then nothing but blanks, or one note in parentheses (half-width or full-width) followed by nothing but blanks. The note SHALL be closed; it may hold pairs of parentheses of its own, one level deep. A heading that continues with another word, before or after the note, a colon or a hyphen is a different heading and SHALL NOT make the comment a Diagnosis.

The rule SHALL have one definition, `scripts/lib/diagnosis.py`. Every reader of the latest Diagnosis SHALL use it: the actionability gate that `idd-list`, `idd-all`, `idd-implement` and `idd-plan` ask (`scripts/actionability-gate.sh`), the type reads of `idd-all` and `idd-close` (all of these through `scripts/latest-diagnosis.py`) and the close stage and rest mode (`scripts/lib/ghread.py`, through `diagnosis.latest`). No skill SHALL carry its own prefix match on the heading.

`scripts/latest-diagnosis.py` SHALL read the comment pages from stdin, print the body of the newest trusted Diagnosis or nothing, and exit 0 in both cases. It SHALL exit 3 when stdin is not a sequence of arrays of comment objects, and a caller SHALL treat a non-zero exit as a Diagnosis that could not be read, never as an issue without a Diagnosis. A caller SHALL capture the fetch of the pages apart from the selection and treat a failed fetch the same way: in one pipe it ends with exit 0 and an empty or an older Diagnosis.

#### Scenario: a later comment headed Diagnosis Decisions

- **WHEN** an issue has a Diagnosis with `### Complexity` `Simple`, followed by a comment by the same author headed `## Diagnosis Decisions (Step 4 confirmation)`
- **THEN** the gate reads the first comment and parses `Simple`
- **AND** the verdict is not `complexity-missing`

##### Example: which headings make a comment a Diagnosis

| heading line | Diagnosis |
| --- | --- |
| `## Diagnosis` | yes |
| `## Diagnosis` followed by blanks, or by a carriage return | yes |
| three blanks, then `## Diagnosis` | yes |
| `## Diagnosis (re-run after clarification)` | yes |
| `## Diagnosis（重跑）` | yes |
| `## Diagnosis (run 2 (after #7))` | yes |
| `## Diagnosis (draft` | no |
| `## Diagnosis (Step 4) Decisions` | no |
| `## Diagnosis (a) (b)` | no |
| `## Diagnosis Decisions (Step 4 confirmation)` | no |
| `## Diagnosis Update` | no |
| `## Diagnosis: Issue 7` | no |
| `## Diagnosis-readiness gate` | no |
| four blanks, then `## Diagnosis` | no |
| `> ## Diagnosis` | no |

### Requirement: A Diagnosis heading inside a code block is text

A line inside a fenced code block SHALL NOT make a comment a Diagnosis, whatever it says. A fence SHALL be read as CommonMark defines it: opened by at most three leading blanks and at least three backticks (with no further backtick on the line) or tildes, closed by a line that holds only the same character, at least as many of them; a fence that is never closed runs to the end of the comment. The rule belongs to the one definition in `scripts/lib/diagnosis.py`, so it holds for every reader of a Diagnosis. The heading still need not be the first line of the comment.

#### Scenario: A maintainer shows how a Diagnosis is written

- **GIVEN** an issue whose Diagnosis records the type `meeting`
- **WHEN** the owner later posts a comment with an example in a fenced block that holds the line `## Diagnosis`
- **THEN** the type is still read from the first comment

##### Example: a Diagnosis heading in a code block

| Comment | Diagnosis |
| --- | --- |
| the heading inside a block of three backticks, tildes or four backticks, or one opened by `   ```md` | no |
| a block of four backticks that holds a line of three backticks and then the heading | no |
| the heading below a block that is closed | yes |
| the heading below a line that begins with inline code in triple backticks | yes |
| the heading under a prepended note, with a code block later in the comment | yes |
