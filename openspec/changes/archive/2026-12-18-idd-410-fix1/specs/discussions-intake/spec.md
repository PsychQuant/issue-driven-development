## MODIFIED Requirements

### Requirement: idd-issue seeds an issue from a Discussion with verbatim provenance

`/idd-issue` SHALL accept `--from-discussion <url|number>`, fetch the Discussion via GraphQL, and seed the drafted issue body with a Provenance section containing the Discussion URL, its author, and a verbatim blockquote of the opening post. The label of that blockquote SHALL be its own first line, `> **原文（opening post，逐字）**：`, with no blank line between it and the quoted post, so that the label is inside the quote and `/idd-edit --correct` treats the post as a verbatim block. The seeded draft SHALL then flow through the unchanged idd-issue pipeline (type/priority gathering, privacy gate, egress wrapper).

#### Scenario: seeding from a Discussion URL

- **GIVEN** an unanswered Q&A Discussion reporting a bug
- **WHEN** the user runs `/idd-issue --from-discussion <its url>`
- **THEN** the drafted body contains a Provenance section with the URL and a blockquote of the opening post that begins with the label line, and issue creation proceeds through the normal gates

##### Example: the Provenance label line

| File | Holds the line `> **原文（opening post，逐字）**：` | Holds the old line `原文（opening post，verbatim blockquote）：` outside the quote |
| --- | --- | --- |
| `references/discussions-intake.md` (the template) | yes | no |
| `skills/idd-issue/SKILL.md` (the block that builds the body) | yes | no |
