## MODIFIED Requirements

### Requirement: Protected regions SHALL NOT be corrected

The helper SHALL refuse a correction with exit code 6 when any of the following holds (closed list): (1) the target section — or, for `--scope whole-comment`, the whole comment — is or contains `## Current Status` (which owns the rest of the body), a heading beginning with `### Clarity Surface` or a heading nested under it, or the replacement introduces a line beginning with either (both the original and the replacement are read line by line, fenced or not, because `idd-update` and `idd-clarify` find their heading by exact line match); (2) the verbatim blocks of the original region and of the replacement are not identical as multisets; (3) for `--scope whole-comment`, the comment's opening line — its first non-blank line that is not an IDD marker, such as `## Diagnosis` — is an ATX heading the replacement does not keep as its opening line; (4) a non-blank line follows a verbatim block in the replacement directly, joining the quotation as a lazy continuation, where the original had no such line; (5) for `--section`, the replacement contains a top-level heading of the target's level or higher, or a top-level thematic break, which would split the section; (6) the replacement places a verbatim block inside a code block or an HTML block where the original did not. A verbatim block is a maximal run of consecutive lines starting with `>` in which some line contains one of seven labels. The list is closed and SHALL NOT be extended by analogy: (a) `Original text`; (b) `**Original`, which matches the decision-template label `**Original**` and every bold label that starts with Original, such as `**Original observation**`; (c) the reply-template label `**Point ` (a reviewer's words quoted verbatim, verify #351 round 7); (d) `**原始`; (e) `**原文`; (f) `(verbatim)`; (g) `（逐字）`. Each label is matched as text anywhere in a line of the run. A label on the line before the quote does not make the quote a verbatim block. The bare words `verbatim`, `逐字`, `原文` and `原始` are not labels, and a quotation labelled `**Quoted residue**` (an AI quoting its own analysis) is not a verbatim block. The refusal message SHALL name the protected region and the skill that owns it (`idd-update` for Current Status, `idd-clarify` for Clarity Surface) or state what the replacement must keep. A verbatim block of the replaced region that the replacement keeps SHALL be written with the original's bytes, its line endings included, except that one whose lines end in a lone carriage return SHALL be written with LF, so the blank line after it is not joined to it.

#### Scenario: Correction that would swallow a section after an unclosed fence

- **WHEN** the target section contains a fence that is never closed and `## Current Status` follows it
- **THEN** `check-correction` SHALL exit 6, because the section then runs to the end and contains `## Current Status`

#### Scenario: Whole-comment correction that drops the opening heading

- **WHEN** a comment opens with `## Diagnosis` and the whole-comment replacement does not start with that line
- **THEN** the helper SHALL exit 6

#### Scenario: Whole-comment correction that drops a managed region

- **WHEN** a comment contains a `### Clarity Surface` block and `/idd-edit comment:<id> --correct --scope whole-comment` supplies a replacement without it
- **THEN** the helper SHALL exit 6 naming `idd-clarify`

#### Scenario: Managed section refused

- **WHEN** a user invokes `/idd-edit issue:351 --correct --section "## Current Status" --body "..."`
- **THEN** the helper SHALL exit 6 and the message SHALL name `idd-update` as the owner of that section

#### Scenario: Managed heading nested below the target ends it

- **WHEN** `## Related` is followed by a nested `### Clarity Surface` table and a user invokes `/idd-edit issue:351 --correct --section "## Related" --body "..."`
- **THEN** only the lines between `## Related` and `### Clarity Surface` SHALL be replaced, and the `### Clarity Surface` block SHALL be unchanged

#### Scenario: Verbatim block preserved in replacement

- **WHEN** the original `## Problem` section contains an `Original text` blockquote and the replacement contains that blockquote byte-identical with a changed interpretation paragraph
- **THEN** the helper SHALL accept the replacement

##### Example: verbatim check outcomes

| Original section | Replacement | Result |
| --- | --- | --- |
| blockquote with `Original text` + paragraph A | same blockquote + paragraph B | accepted |
| blockquote with `Original text` + paragraph A | blockquote with one character changed + paragraph A | exit 6 |
| blockquote with `Original text` + paragraph A | paragraph B only | exit 6 |
| blockquote without `Original text` + paragraph A | paragraph B only | accepted |

#### Scenario: Quotation keeps its own line endings

- **WHEN** the original section holds an `Original text` blockquote with CRLF line endings and the replacement holds the same blockquote with LF line endings
- **THEN** the check SHALL accept the replacement (quotations are compared with line endings normalised) and the composed body SHALL contain the blockquote with the original's CRLF bytes

##### Example: verbatim labels

Each row is a section whose quote has the label line shown, followed by a line of quoted words.

| Label line inside the quote | Replacement keeps the quote | Replacement changes one word of it | Replacement drops it |
| --- | --- | --- | --- |
| `**Original text**:` | accepted | exit 6 | exit 6 |
| `**Original**:` | accepted | exit 6 | exit 6 |
| `**Point 1**（review）：` | accepted | exit 6 | exit 6 |
| `**Original observation**:` | accepted | exit 6 | exit 6 |
| `**Original request (a user, a session)**:` | accepted | exit 6 | exit 6 |
| `**Original reviewer finding:**` | accepted | exit 6 | exit 6 |
| `**原始需求（逐字）**：` | accepted | exit 6 | exit 6 |
| `**原文（使用者回饋）**：` | accepted | exit 6 | exit 6 |
| `**User clarification (verbatim)**:` | accepted | exit 6 | exit 6 |
| `使用者的話（逐字）：` | accepted | exit 6 | exit 6 |
| `**Quoted residue**:` | accepted | accepted | accepted |
| `**Incident verbatim**:` | accepted | accepted | accepted |
| `copied verbatim from the log:` | accepted | accepted | accepted |
| `原文如下：` | accepted | accepted | accepted |
| `**Note**:` | accepted | accepted | accepted |
| a label `使用者原話（逐字）：` on the line before the quote, none inside | accepted | accepted | accepted |

The frozen corpus `plugins/issue-driven-dev/scripts/tests/in-place-correction/verbatim-corpus.tsv` holds the shapes of the 822 blockquote runs of this repository's issues and issue comments as read on 2026-12-18. Of its 213 quotations of a person's words that carry a label inside the quote, the seven labels protect 211 (the three labels before protected 187); of its 609 other runs they protect none. The test SHALL fail when fewer than 97 of 100 such quotations are protected or when any other run is protected.
