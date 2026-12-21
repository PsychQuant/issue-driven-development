## ADDED Requirements

### Requirement: An open question in multi-finding mode is recorded in the format of idd-clarify

Multi-finding mode does not run `/idd-clarify`. When a drafted issue has a question the user has not answered, `idd-issue` SHALL say how to record it: a `### Clarity Surface` block at the end of the body, with the table header of `/idd-clarify` Step 5a, one question in each row, and the Status `surfaced`. No other Status value SHALL be written for an unanswered question. A draft without such a question SHALL NOT get the block.

#### Scenario: A finding with an open question

- **WHEN** a multi-finding run creates an issue whose draft has one unanswered question
- **THEN** its body ends with a Clarity Surface block with one `surfaced` row, and `/idd-diagnose` Step 0.5 stops on it as an open question

##### Example: an open question in a multi-finding draft

| Status of the rows of the template of `/idd-clarify` Step 5a | What `clarity-gate.py` counts |
| --- | --- |
| `surfaced` | refuse, `SURFACED=3`, `UNRECOGNISED=0` |
| `open` | refuse, `SURFACED=0`, `UNRECOGNISED=3` |
