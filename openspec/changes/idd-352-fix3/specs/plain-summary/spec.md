## MODIFIED Requirements

### Requirement: The fold has one form, and what is added later keeps it

The fold SHALL be written as `<details>` and `<summary>name</summary>` on two lines, a blank line after them, and a blank line before and after `</details>`. Its name SHALL be one of the three above, or in English `Original text and details`, `Full diagnosis`, `Review details`. The fold of an issue body SHALL hold no other HTML.

The function `folds` in `scripts/lib/current_status_splice.py` SHALL be the one reader of the fold. It takes the structure from the Markdown parser the plugin pins, so a tag in a code block or a code span is text, and a closing tag ends the `<details>` opened last. A fold without a blank line above its `</details>` SHALL be read all the same, since GitHub ends it there too. When the `python3` that runs `scripts/lib/summary_fold.py` or `scripts/clarity-rows.py` lacks that parser or has another version of it, the first `python3` on PATH that loads the pinned one SHALL read the fold; when none does, they SHALL print no text and say what is missing.

The quotation of a discussion post SHALL stand below the fold, under a heading of its own and word for word, whatever it holds: below the fold the text of somebody else cannot end it. A quotation of another source that holds HTML stands there too; it is not changed for the rule that the fold holds no other HTML. `idd-update` treats such a body like every other one with HTML above Current Status.

The block that `idd-diagnose` Step 3.4 adds to a Diagnosis after it was posted SHALL become the last section in the fold, above the `</details>` that closes it. A Diagnosis without this fold SHALL get the block at its end.

`/idd-edit --correct` of a section that holds a line of the fold SHALL refuse a replacement after which another `<details>` is open below the section than before, so one that leaves out the `<details>` or the `</details>`. It does not check the `<summary>` line: without it the replacement is written, and `idd-update` refuses that body until the line is back. `/idd-edit --replace --section` checks neither.

#### Scenario: The Vagueness Pre-check of a folded Diagnosis

- **GIVEN** a Diagnosis posted from a cloud session, which adds two lines of its own below `</details>`
- **WHEN** Step 3.4 adds `### Vagueness Pre-check`
- **THEN** it is the last section in the fold, and the two lines stay below the fold

##### Example: where the block goes

| The comment | The block stands |
| --- | --- |
| ends with the fold, or has the two lines of a cloud session below it | above the `</details>` of the fold |
| has another `<details>` in the fold | above the `</details>` of the fold |
| has a section with a `<details>` of its own below the fold | above the `</details>` of the fold |
| names `<details>` or `</details>` in code in the fold: a block, one in a list item or in a quote, a span, one over two lines | above the `</details>` of the fold |
| has no blank line above the `</details>` of the fold | above it |
| has no fold, or a `<details>` with another name | at the end |
| shows the fold in a code block only, or never closes it | at the end |
| has the fold, and the first `python3` on PATH has no parser for Markdown, or another version of it, while a later one has the pinned one | above the `</details>` of the fold |
| has the fold, and no `python3` on PATH has the parser | nowhere: the step stops and says what is missing, and the comment is as it was |

#### Scenario: An issue from a discussion

- **GIVEN** a post of somebody else with `</details>` in its text
- **WHEN** `/idd-issue --from-discussion` builds the body
- **THEN** the post cannot end the fold: it stands below it, word for word

##### Example: where the quotation goes

| The post | The body |
| --- | --- |
| has no HTML, or names a tag in code only | the summary, the fold with the other sections, then `## Provenance` with the post |
| has a `</details>`, a `<details>` or an HTML comment | the same |
| has a `</details>` below twelve levels of lists or twenty of quotes, or in a block the parser does not know | the same |

#### Scenario: A section next to the fold is corrected

- **WHEN** `/idd-edit issue:<N> --correct` replaces the summary of an issue body, or the last section in its fold
- **THEN** it refuses a replacement that leaves out the `<details>` or the `</details>` of that section

##### Example: which replacement is written

| Section | The replacement | Written |
| --- | --- | --- |
| `## 摘要` | ends with `<details>` and `<summary>…</summary>` | yes |
| `## 摘要` | the new items only | no, exit 6 |
| `## 摘要` | ends with `<details>`, without the `<summary>` line | yes, and then `idd-update` refuses the body |
| the last one in the fold | ends with `</details>` | yes |
| the last one in the fold | the new text only | no, exit 6 |
| another one in the fold | the new text | yes |
