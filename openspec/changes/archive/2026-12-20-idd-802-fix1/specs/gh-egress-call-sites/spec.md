## ADDED Requirements

### Requirement: A table shown as an example is not the Clarity Surface table

`issue-body.py clarity-status` SHALL leave out every line inside a closed code fence when it looks for the table of a `### Clarity Surface` block and for the end of that block: such a table or heading is an example.

#### Scenario: An example stands above the table

- **WHEN** a block holds a fenced example of a table and then the real table, and row 1 is resolved
- **THEN** row 1 of the real table is changed and the example is not

##### Example: a table shown as an example

| Block | Row 1 |
| --- | --- |
| a fenced table with a `###` line in it, then a table | the first row of the second table |
