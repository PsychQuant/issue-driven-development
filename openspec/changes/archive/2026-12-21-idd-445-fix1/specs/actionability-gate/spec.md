## MODIFIED Requirements

### Requirement: The findings of a failed verify are not written as blockers

`idd-update` SHALL write into `### Blocking` only what keeps the next step from starting and lies outside the code, and only these two kinds: a question the maintainer has to answer, and a dependency on another issue, an upstream fix or an outside condition. The findings of a verify round that failed SHALL go into a section of their own, `### Open verify findings`, which stays until a later verify round passed (a fix in progress keeps it); a condition that has to hold before the issue is closed, and not before it is fixed, is noted there. A finding whose Action is `Needs decision` is written into both. How the gate reads `### Blocking` does not change.

#### Scenario: The fix round after a failed verify

- **GIVEN** verify round 1 failed with two Blocking findings and nothing else is in the way
- **WHEN** `idd-update` has written the status and `idd-implement` asks the gate
- **THEN** the issue is actionable

##### Example: what idd-update writes after a verify that failed

| `### Blocking` | `### Open verify findings` | The gate reads a blocker |
| --- | --- | --- |
| `- (none)` | `- row 1, HIGH: …` | no |
| `- waits for #12` | `- row 1, HIGH: …` | yes, `- waits for #12` |
