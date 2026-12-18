## ADDED Requirements

### Requirement: A replacement SHALL pair its inline formatting tags

`compose-correction` SHALL refuse with exit 6, for `--section` and for `--scope whole-comment`, a replacement in which a tag of the following closed list does not pair: `s`, `strike`, `b`, `i`, `u`, `em`, `strong`, `code`, `tt`, `small`, `big`, `font`, `nobr`, `a`. These are the fourteen names; the list SHALL NOT be extended by analogy to other elements. A name does not pair when the replacement holds more opening than closing tags of that name, or holds a closing tag at a place where no element of that name is open. Each name is counted on its own; how elements of different names nest is not checked. Only the replacement is read: an unpaired tag elsewhere in the original SHALL NOT cause a refusal. The tags SHALL be read the way the `details` tags are (the parser's HTML blocks and inline HTML, letter case ignored, the name ending at whitespace, `/` or `>`), so a tag in a code span, a code block, an HTML comment or an autolink is text and `<br>` is not `<b>`. The refusal message SHALL list the names that do not pair. `prepare` SHALL record the refusal as `REASON=unclosed-block`.

#### Scenario: A strike-through left open

- **GIVEN** a section followed by `## Current Status`
- **WHEN** the replacement is `foo <s>bar`
- **THEN** `compose-correction` exits 6, its message names `<s>`, and nothing is previewed or written

##### Example: inline formatting tags in a replacement

| Replacement | compose-correction |
| --- | --- |
| `foo <s>bar` | 6 |
| `new <X>text` for each of the fourteen names X | 6 |
| `new <X>text</X> more` for each of the fourteen names X | 0 |
| `new </b>text<b> more` | 6 |
| `new <S>text <A HREF="…">link` | 6, the message lists `<a>, <s>` |
| `<br>`, `<span>`, `<img>`, `<abbr>`, `<summary>`, `<sub>` unclosed; `<b>` in a code span; `<i>` in a fence; `<u>` in an HTML comment; an autolink | 0 |
| `one <b>bold`, a blank line, `still </b> two` | 0 |
| `foo <s>bar` as a whole-comment replacement | 6 |
| a clean replacement, while another section of the original holds an unclosed `<b>` | 0 |
