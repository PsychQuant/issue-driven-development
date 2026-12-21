## ADDED Requirements

### Requirement: A fence that opens on a list marker belongs to the list item

A code fence that opens on the line of a list marker (`-`, `*`, `+`, a number with `.` or `)`, also nested) SHALL hide a Diagnosis heading inside it, as any other fence does. It SHALL end at its closing line or at the first line that is not blank and is not indented to the text of the item.

#### Scenario: An example in a list

- **WHEN** the owner posts a list item that opens a fence and holds the line `## Diagnosis`, indented to the item
- **THEN** the comment is not a Diagnosis

##### Example: a fence in a list item

| Comment | Diagnosis |
| --- | --- |
| a fence on the line of `-`, `*`, `1.` or `- -`, with the heading inside | no |
| such a fence, closed, then the heading at the start of a line | yes |
| such a fence, not closed, then the heading at the start of a line | yes |
