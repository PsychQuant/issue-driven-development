## ADDED Requirements

### Requirement: Quoted attributes and the open attribute count when tags are read

When the correction checks read HTML tags, a quoted attribute value SHALL be part of its tag whatever it holds: `<details title="a < b">` is one opening tag, and the `<s>` in `<span title="<s>">` is no tag. A tag of the tracked list whose quotes do not pair SHALL still count as a tag. For `--section`, `compose-correction` SHALL also refuse with exit 6 (`REASON=unclosed-block`) when a `details` element that is open after the replaced section starts expanded in one text and collapsed in the other; it starts expanded when its opening tag has the attribute `open`, in any letter case and with any value. `check-correction` SHALL compare how many times each verbatim block is hidden, not whether one is: it SHALL refuse with exit 6 when a block is hidden more often in the replacement than in the original region.

#### Scenario: The closing tag stands below the section

- **GIVEN** a section that opens `<details open>`, whose `</details>` stands below the next heading
- **WHEN** the replacement opens `<details>` there
- **THEN** `compose-correction` exits 6, because the text below the section would start collapsed

#### Scenario: One of two equal quotations is already folded

- **GIVEN** a section with the same quotation twice, once inside a closed `details` pair
- **WHEN** the replacement puts both inside the pair
- **THEN** `check-correction` exits 6

##### Example: what stays folded and what is a tag

| Original section | Replacement | Exit |
| --- | --- | --- |
| `<details open>`, closed below the section | `<details open>` | 0 |
| same | `<details>` | 6 |
| same | `<details title="open">` | 6 |
| `<details>`, closed below the section | `<details open>` | 6 |
| `<details open="">`, closed below the section | `<details class="x" OPEN>` | 0 |
| a closed `<details open>` pair | a closed `<details>` pair | 0 |
| text | `<details title="a < b">`, left open | 6 |
| text | the same with `</details>` | 0 |
| text | `<span title="<s>">x</span>` | 0 |
| text | `<a title="x > y">`, left open | 6 |
| text | `<details title="a>` in an HTML block, left open | 6 |
| the same quotation twice, one folded | one folded | 0 |
| same | both folded | 6 |
