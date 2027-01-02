## ADDED Requirements

### Requirement: The Residue ends with the fold it stands in

A Diagnosis keeps its sections in one `<details>` fold. Step 3.6 of `idd-close` SHALL end the `### Residue` section at the `</details>` that closes this fold, as it ends it at the next heading of level 2 or 3: neither that line nor anything below it is residue. A `<details>` that opens in the section belongs to the section, with its `</details>` and with what follows it. A Diagnosis without a fold SHALL be read as before.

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
