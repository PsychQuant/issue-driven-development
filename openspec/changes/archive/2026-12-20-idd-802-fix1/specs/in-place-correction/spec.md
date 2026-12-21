## ADDED Requirements

### Requirement: A comment mark inside a quoted value opens no comment

When the correction checks read HTML tags, they SHALL read comments and tags in one pass from left to right. A `<!--` inside a quoted attribute value belongs to the tag, and a tag inside a comment is none.

#### Scenario: The title of a details element holds a comment mark

- **WHEN** a replacement leaves `<details title="a <!-- b" open>` open and has a comment later in the same HTML block
- **THEN** `compose-correction` exits 6

##### Example: comments and quoted values

| HTML block of the replacement | Exit |
| --- | --- |
| `<details title="a <!-- b" open>`, left open, no later comment in the block | 6 |
| the same with `<!-- c -->` below it | 6 |
| `<details>` and `<s>` inside a comment over two lines | 0 |
