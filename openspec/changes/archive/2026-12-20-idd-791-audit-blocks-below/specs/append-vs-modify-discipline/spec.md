## ADDED Requirements

### Requirement: An update of Current Status keeps the audit blocks below it

When `idd-update` replaces the `## Current Status` block of an issue body, it SHALL keep every audit block that stands below that heading, and SHALL write it, its text unchanged, above the new block. An audit block is a top-level `###` section whose heading starts with `Clarity Surface`, `Linked-Context Siblings` or `Chain pre-flight`. This is a closed list of three and SHALL NOT be extended by similarity. The block ends before the next top-level heading of level 1 to 3; the blank lines and the `---` that end it are not part of it. Every other `###` section below the heading is status that an earlier run wrote, and SHALL be replaced with it. When an audit block that would move holds HTML, nothing SHALL be written, as for the text above the heading.

#### Scenario: Clarify ran after the first update

- **GIVEN** an issue body with `## Current Status`, and below it a `### Clarity Surface` table with a `surfaced` row
- **WHEN** `idd-update` runs
- **THEN** the table stands above the new `## Current Status`, and `clarity-gate.py` gives the same answer as before the update

##### Example: audit blocks around Current Status

| Below the old Current Status | Above the new one |
| --- | --- |
| `### Clarity Surface` table | the original text, then the table |
| `### Clarity Surface`, `---`, `### Linked-Context Siblings Filed` | the original text, then both blocks in that order |
| `### Chain pre-flight: diagnosis bypassed`, `### Commits` | the original text, then the chain block; `### Commits` is gone |
| `### Clarity Surface`, with `### Linked-Context Siblings Filed` above the heading | both blocks |
| a fenced example that holds `### Clarity Surface` | the original text only |
| `### Clarity Surface` followed by `<details>` | nothing is written |
