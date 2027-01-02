## ADDED Requirements

### Requirement: The link check compares a requirement without its trace blocks

`spec-change.py links` SHALL take a requirement that is at both revisions for a changed one only when its text differs by more than `@trace` comments, blank lines, separator lines (`---`, `***`, `___`) and spaces at the end of a line. This is how `archive-settle` compares a delta with a main spec. A change that corrects only the files listed in a trace block therefore gets no finding about a check that was missing before it. A requirement whose text differs is checked whatever happened to its trace blocks, and so is a new one. A `@trace` comment shown inside a code fence is left out of the comparison like any other.

#### Scenario: a change that only corrects trace blocks

- **GIVEN** a requirement with a trace block and with neither an Example, a marked test nor a `No executable check:` line
- **WHEN** a commit changes only the files listed in the block, and the link check runs on that commit
- **THEN** it answers `ok`

##### Example: which edits of a requirement the link check reads as a change

| the range changes, in such a requirement | `status` |
| --- | --- |
| only the files its trace block lists | `ok` |
| takes the trace block away, or adds one | `ok` |
| only blank lines, a separator line or spaces at the end of a line | `ok` |
| one word of its text and the trace block | `missing` |
| only a trace block shown inside a code fence | `ok` |
