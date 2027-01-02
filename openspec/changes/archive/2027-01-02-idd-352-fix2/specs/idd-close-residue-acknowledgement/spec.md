## MODIFIED Requirements

### Requirement: The Residue ends with the fold it stands in

A Diagnosis keeps its sections in one `<details>` fold. Step 3.6 of `idd-close` SHALL end the `### Residue` section at the `</details>` that closes this fold, as it ends it at the next heading of level 2 or 3: neither that line nor anything below it is residue. Only that one line ends it, and `scripts/lib/summary_fold.py end` finds it with the reader that capability `plain-summary` names: a `</details>` in a code block, or one that closes a `<details>` of the section, wherever that stands and however it is written, belongs to the section with what follows it. A Diagnosis without this fold SHALL be read as before the fold existed. When the fold cannot be read, since no `python3` on PATH has the Markdown parser, the step SHALL say that whether there is a Residue is not known and that the parser is missing, not that the comments could not be read.

#### Scenario: The Residue is the last section of a folded Diagnosis

- **GIVEN** a Diagnosis whose fold ends with `### Residue` and `(none)`, posted from a cloud session
- **WHEN** Step 3.6 reads it
- **THEN** the residue is `(none)` and nobody is asked

##### Example: what Step 3.6 reads as the Residue

| Below `### Residue` | Read |
| --- | --- |
| `(none)`, `</details>` | `(none)` |
| `(none)`, `</details>`, then the two lines of a cloud session, `### Vagueness Pre-check`, or both | `(none)` |
| `(none)`, `### Vagueness Pre-check`, `</details>` | `(none)` |
| an item, `</details>` | the item |
| a `<details>` of its own, an item, `</details>` | that `<details>` and the item |
| an item that names `</details>` in its text, `</details>` | the item |
| an item, no fold | the item |
| a `<details>` in a list item, an indented one, one in upper case or two on one line, a `</details>` in a code block; then another item; in a fold or without one | all of it, the last item too |
| an item, in a fold, and the first `python3` on PATH has no parser for Markdown while a later one has | the item |
| the same, and no `python3` on PATH has the parser | not known, and the step says that the parser is missing |
| the same, without a fold | the item |
