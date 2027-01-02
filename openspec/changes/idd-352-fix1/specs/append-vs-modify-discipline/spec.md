## MODIFIED Requirements

### Requirement: An update of Current Status keeps the audit blocks below it

When `idd-update` replaces the `## Current Status` block of an issue body, it SHALL keep every audit block that stands below that heading, and SHALL write it, its text unchanged, above the new block. An audit block is a top-level `###` section whose heading starts with `Clarity Surface`, `Linked-Context Siblings` or `Chain pre-flight`. This is a closed list of three and SHALL NOT be extended by similarity. The block ends before the next top-level heading of level 1 to 3; the blank lines and the `---` that end it are not part of it. Every other `###` section below the heading is status that an earlier run wrote, and SHALL be replaced with it. When an audit block that would move holds HTML, nothing SHALL be written, as for the text above the heading.

Text above the heading that holds HTML SHALL NOT be rebuilt: nothing is written, since where GitHub ends the HTML cannot be told. Two forms are no obstacle, and this list is closed: a comment that is whole on one line, and a whole fold as `idd-issue` writes it around the details of an issue. Such a fold opens with `<details>` and `<summary>…</summary>` on two lines and a blank line, ends with a line `</details>` and a blank line or the end of the text, stands at the top level, and holds no other HTML; a tag in code is no HTML. A blank line above `</details>` is not required: GitHub ends the fold there without one too. It SHALL be kept unchanged, like the rest of the text above the heading.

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

#### Scenario: A body whose details are in a fold

- **GIVEN** an issue body with a summary on top and its other sections in one fold
- **WHEN** `idd-update` runs for the first time and again later
- **THEN** both times the summary and the fold are kept unchanged and the new `## Current Status` stands below them

##### Example: which folds stand above Current Status

| The body | Written |
| --- | --- |
| summary, fold | yes, the block below the fold |
| summary, fold, an earlier `## Current Status` | yes, the earlier block is replaced |
| a `### Clarity Surface` table below the fold, or below the earlier `## Current Status` | yes, the table between the fold and the new block |
| two whole folds; a fold with a marker of `/idd-edit --correct` in it; lines that end in CRLF | yes |
| text right above the `</details>` of the fold; a `</details>` in a code block of the fold | yes |
| the earlier `## Current Status` is in the fold | no |
| no `</details>`, a `</details>` alone, or one inside a list | no |
| text on the line of the `</details>` or right below it | no |
| a code block in the fold that is not closed | no |
| a `<details>`, another HTML block or a tag in the fold | no |
| no `<summary>`, a tag in it, no blank line after it, or `<details open>` | no |
