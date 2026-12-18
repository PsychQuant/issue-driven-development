## ADDED Requirements

### Requirement: One rule decides which comment is the Diagnosis

A comment SHALL count as a Diagnosis only when one of its lines is the heading `## Diagnosis`: at most three leading blanks, then exactly `## Diagnosis`, then nothing but blanks, or a note in parentheses (half-width or full-width). A heading that continues with another word, a colon or a hyphen is a different heading and SHALL NOT make the comment a Diagnosis.

The rule SHALL have one definition, `scripts/lib/diagnosis.py`. Every reader of the latest Diagnosis SHALL use it: the gate blocks of `idd-list`, `idd-all`, `idd-implement` and `idd-plan`, the type reads of `idd-all` and `idd-close` (through `scripts/latest-diagnosis.py`), the close stage (`scripts/lib/ghread.py`), and `scripts/check-diagnosis-readiness.sh`. No skill SHALL carry its own prefix match on the heading.

`scripts/latest-diagnosis.py` SHALL read the comment pages from stdin, print the body of the newest trusted Diagnosis or nothing, and exit 0 in both cases. It SHALL exit 3 when stdin is not a sequence of arrays of comment objects, and a caller SHALL treat a non-zero exit as a Diagnosis that could not be read, never as an issue without a Diagnosis.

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
| `## Diagnosis Decisions (Step 4 confirmation)` | no |
| `## Diagnosis Update` | no |
| `## Diagnosis: Issue 7` | no |
| `## Diagnosis-readiness gate` | no |
| four blanks, then `## Diagnosis` | no |
| `> ## Diagnosis` | no |
