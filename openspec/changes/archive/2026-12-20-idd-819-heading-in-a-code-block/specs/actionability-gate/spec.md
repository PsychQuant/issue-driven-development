## ADDED Requirements

### Requirement: A Diagnosis heading inside a code block is text

A line inside a fenced code block SHALL NOT make a comment a Diagnosis, whatever it says. A fence SHALL be read as CommonMark defines it: opened by at most three leading blanks and at least three backticks (with no further backtick on the line) or tildes, closed by a line that holds only the same character, at least as many of them; a fence that is never closed runs to the end of the comment. The rule belongs to the one definition in `scripts/lib/diagnosis.py`, so it holds for every reader of a Diagnosis, `scripts/check-diagnosis-readiness.sh` included. The heading still need not be the first line of the comment.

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
