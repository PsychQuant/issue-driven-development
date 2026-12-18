## MODIFIED Requirements

### Requirement: idd-edit --append SHALL add to an issue body above Current Status

`/idd-edit` SHALL accept the target `issue:<N>` (the issue body) with exactly two modes, `--correct` and `--append`; with `--replace` or `--prepend-note` `run-start` SHALL exit 2 and name the two modes. This list of two SHALL NOT be extended by analogy. A target written `#N` SHALL keep meaning a comment of issue N.

For `issue:<N> --append` the helper SHALL insert the new text immediately above the Current Status block: above the top-level ATX heading whose line is `## Current Status`, and above a thematic break written `---` that stands right above that heading with only blank lines between. When the body has no such heading the text SHALL go at the end. The inserted text SHALL be a section of its own: the line `## Edit <YYYY-MM-DD>` (local date), a blank line, `**Edit <YYYY-MM-DD>**: <reason>`, a blank line, the text, a blank line, and the marker `<!-- idd:edit mode="append" target="issue-body" date="<YYYY-MM-DD>" -->`; with `--override-user-content` the override marker follows after a blank line. No line of the body SHALL be dropped: the section goes in after the blank lines that stand above the Current Status block (or at the end of a body that has none), so the new body is the old one with the section put in at one place. A blank line SHALL be added before the section only when the line above it is not blank, and one blank line SHALL follow the section when something stands below it. Every byte the body held before SHALL be kept, above and below the section, with its line endings; in a body that uses CRLF the section SHALL use CRLF.

The run SHALL be the one comments get: the author gate, a backup (named `issue-<N>-body-<unix time>.md` in the backup directory), the preview and diff, the confirmation, the egress checks, the re-read before the write and the read-back after it.

`prepare` SHALL refuse with `REASON=protected`, writing nothing, in these five cases and no others: (1) a line of the text begins with `## Current Status` or `### Clarity Surface`; (2) the text holds HTML, in a block or inline, other than a whole-line IDD marker — `idd-update` does not rebuild a body that has HTML above Current Status; (3) with the section inserted, a line below it would parse differently than before (code or HTML block, heading, thematic break), the Current Status heading would not be the same single heading, or a marker of the section would not be its own HTML block; (4) the body has more than one top-level `## Current Status` heading; (5) the body has a carriage return that is not part of CRLF.

#### Scenario: A measurement is added to an issue that has a Clarity Surface table

- **GIVEN** an issue body the user opened, whose `### Clarity Surface` table is followed by `---` and `## Current Status`
- **WHEN** the user confirms `/idd-edit issue:<N> --append --body-file <file> --reason "add the measurement"`
- **THEN** the body holds, in this order, the Clarity Surface table, `## Edit <date>`, the reason line, the text, the marker, `---` and `## Current Status`
- **AND** the block idd-clarify reads ends before `## Edit <date>`
- **AND** a later rebuild of Current Status by idd-update keeps the text

##### Example: --append on an issue body

| Body before | Text to append | Result |
| --- | --- | --- |
| Problem, Clarity Surface table, `---`, `## Current Status` | one Markdown paragraph | written above the `---`; everything else byte for byte the same |
| the same body after one append | a second paragraph | written below the first section, above the `---` |
| `## Problem` only, no Current Status | one paragraph | written at the end; the marker is the last line |
| a CRLF body with `---` and `## Current Status` | one paragraph | written with CRLF; old lines keep CRLF |
| any | a line `## Current Status` | `REASON=protected` |
| any | a line `### Clarity Surface` | `REASON=protected` |
| body with a Current Status block | text that leaves a code fence open | `REASON=protected` |
| any | text with `<details>…</details>` | `REASON=protected`, the message names idd-update |
| a body with two `## Current Status` headings | one paragraph | `REASON=protected` |
| an issue opened by someone else, no override | one paragraph | `REASON=R5` |

| Invocation | run-start |
| --- | --- |
| `issue:<N> --append …` | prints `TARGET=issue:<N>` |
| `issue:<N> --replace --scope whole-comment …` | exit 2, names `--correct or --append` |
| `issue:<N> --replace --section '## Problem' …` | exit 2 |
| `issue:<N> --prepend-note …` | exit 2 |
| `#N --last --append …` | the target is the last comment of issue N |

##### Example: no line of the body is dropped

| Body before | New body |
| --- | --- |
| `## Problem`, `x`, three blank lines, `---`, `## Current Status` … | begins with `## Problem`, `x`, the three blank lines, then `## Edit <date>`; ends with the old text from `---` on |
| `## Problem`, `x`, two blank lines, no Current Status | begins with the whole old body, blank lines included, then `## Edit <date>` |
| Problem, Clarity Surface table, one blank line, `---`, `## Current Status` | begins with the old text up to the `---`, then `## Edit <date>`; ends with the old text from `---` on |
