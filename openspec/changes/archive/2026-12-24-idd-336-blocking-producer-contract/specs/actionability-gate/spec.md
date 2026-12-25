## ADDED Requirements

### Requirement: A producer writes an empty blocking section one way

A skill that writes the `### Blocking` section of an issue body SHALL say that nothing blocks with exactly the line `- (none)`, and SHALL put any explanation on the lines below it, not as a list item. When something blocks, it SHALL write one bullet for each reason and no `- (none)`. Before `idd-update` sends a body it SHALL check its new `## Current Status` with the shared implementation: a section that the reader of the gate calls empty and that is written in any other way — an annotated or differently spelled placeholder, a list item below `- (none)`, an empty or an absent section — SHALL NOT be sent, and the message SHALL say what was found and what to write.

The reader SHALL NOT get exceptions for further spellings. What is already in an issue body is judged by the rule of "The blocking signal is read per bullet against a frozen corpus" as before, and is replaced the next time `idd-update` writes that body; no body is changed for this alone. The alternative, that the executing model decides whether the raw lines mean "nothing blocks", is rejected, and `references/actionability-gate.md` SHALL record the decision and that alternative.

#### Scenario: The producer writes an empty blocking section

- **WHEN** `idd-update` has composed a status block in which nothing blocks the issue
- **THEN** the body is sent only when the section is `- (none)`, with or without an explanation below it
- **AND** the gate reads the sent section as empty

##### Example: what idd-update may write

| `### Blocking` in the new status block | The gate reads | `idd-update` |
| --- | --- | --- |
| `- (none)` | empty | sends it |
| `- (none)`, next line `  PR merged, waiting for nobody` | empty | sends it |
| `- waits for #12` | a blocker | sends it |
| `- (none — closed)` | empty | does not send it |
| `- none`, `（無）`, `* (none)` | empty | does not send it |
| `- (none)`, next line `1. waits for #12` | empty | does not send it |
| nothing, or no such section | empty | does not send it |

#### Scenario: An annotated placeholder is already in a body

- **WHEN** an open issue has `- (none — ready for /idd-implement)` from an earlier version
- **THEN** the gate reads the section as empty, as before
- **AND** the next `idd-update` of that issue writes `- (none)` in its place
