## MODIFIED Requirements

### Requirement: A correction SHALL NOT change what a details element folds

The helper SHALL read the opening and closing tags of the HTML element `details` from the HTML tokens of the pinned Markdown parser (HTML blocks and inline HTML), and from nowhere else: a tag in a code span, a fenced or indented code block or an HTML comment is text. Inline HTML in a table cell is read like inline HTML anywhere else. An inline token to which the parser gives no line SHALL NOT be skipped: its tags count at the line of the nearest token before it that has one (the row of the cell). The same reading serves the inline formatting tags and the HTML check of `--append` on an issue body. The tag name SHALL be matched without regard to letter case and SHALL end at whitespace, `/` or `>`. The number of `details` elements open at the start of a line is the count of opening tags before that line minus the closing tags before it, where a closing tag with no element open closes nothing. Only `details` is tracked by this requirement; it SHALL NOT be extended by analogy to other elements.

For `--section`, `compose-correction` SHALL refuse with exit 6 when, at any line after the replaced section or at the end of the body, the number of open `details` elements in the composed body differs from the number at the corresponding place in the original. `prepare` SHALL record that refusal as `REASON=unclosed-block`. For `--scope whole-comment` this comparison is not made, because nothing follows the replaced region.

`check-correction` SHALL count a verbatim block as hidden, under item (6) of the protected-regions requirement, when one of its lines starts while a `details` element is open, and SHALL refuse with exit 6 when the replacement hides a verbatim block that the original did not hide. The replacement is read as starting with the number of open `details` elements the original has at the start of the replaced region, so a quotation the original already kept inside `details` MAY stay there. This holds for `--section` and for `--scope whole-comment`.

#### Scenario: A replacement leaves details open above Current Status

- **GIVEN** an issue body whose `## Expected` section is followed by `---` and `## Current Status`
- **WHEN** the replacement for `## Expected` holds `<details><summary>more</summary>` and no `</details>`
- **THEN** `compose-correction` exits 6, names `<details>` in its message, and nothing is previewed or written

#### Scenario: A closed pair hides the quotation

- **GIVEN** a `## Problem` section that holds an `Original text` quotation outside any `details` element
- **WHEN** the replacement keeps the quotation byte for byte but puts `<details>` before it and `</details>` after it
- **THEN** `check-correction` exits 6

##### Example: <details> in a correction

| Original | Replacement (`--section` unless stated) | check-correction | compose-correction |
| --- | --- | --- | --- |
| `## Expected`, then `---` and `## Current Status` | new text, then `<details><summary>more</summary>`, no closing tag | 0 | 6 |
| same | new text, then a closed `<details>…</details>` pair around more new text | 0 | 0 |
| same | `<DETAILS open>` left open | 0 | 6 |
| same | `<details>` inside a paragraph, left open | 0 | 6 |
| same | a `<details` tag split over two lines, left open | 0 | 6 |
| same | `<details>a</details >` | 0 | 0 |
| same | `<details>` only in a code span, in a fence, in an HTML comment, and `<detailsx>` | 0 | 0 |
| `## Problem` with an `Original text` quotation | a closed pair around the unchanged quotation | 6 | not run |
| same | an open `<details>` before the unchanged quotation | 6 | not run |
| same | the unchanged quotation, then a closed pair around new text | 0 | 0 |
| `## Problem` whose quotation already sits in a closed pair | the same pair and quotation, new text after | 0 | 0 |
| `<details>` opened above `## Notes`, its `</details>` inside `## Notes` | new text without `</details>` | 0 | 6 |
| same | new text followed by `</details>` | 0 | 0 |
| `## Expected` is the last section of the body | `<details>` left open | 0 | 6 |
| a whole comment (`--scope whole-comment`) | `<details>` left open | 0 | 0 |

##### Example: inline HTML in a table cell

| Replacement for `## Expected` (a table under a line of text) | compose-correction |
| --- | --- |
| a cell holds `1 <s>k` | 6 |
| a cell holds `<details>2` | 6 |
| cells hold `1 <s>k</s>` and `<b>2</b>` | 0 |

| Parser output | `_Blocks` of `text`, a blank line, `\| a \| b \|`, `\|---\|---\|`, `\| 1 <s>k \| <details>2 \|` |
| --- | --- |
| the inline tokens of table cells carry no line | finds `details` and `s`, both at line 4 (counted from 0), and records that the text holds inline HTML |

| Text for `issue:<N> --append` | prepare |
| --- | --- |
| a table with the cell `<b>40 s</b>` | `REASON=protected` |
