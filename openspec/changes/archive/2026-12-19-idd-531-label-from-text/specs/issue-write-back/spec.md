## MODIFIED Requirements

### Requirement: A corrected section SHALL carry a visible line

`/idd-edit --correct` SHALL end the replaced text with one visible line placed before the marker, taking `<note>` from `--note`. The label of the line is one of a closed list of two that SHALL NOT be extended by analogy, which `--note-label` may name: `zh` writes `_更正於 YYYY-MM-DD：<note>_`, and without `--note` `_更正於 YYYY-MM-DD_`; `en` writes `_Corrected YYYY-MM-DD: <note>_`, and without `--note` `_Corrected YYYY-MM-DD_`. Any other value SHALL exit 2, and any other mode given `--note-label` SHALL exit 2. Whether the flag was given decides, not whether its value is empty: `--note-label=` and `--note-label ''` are a value outside the list and SHALL exit 2, also with another mode; only when the flag is absent does the helper choose. The helper SHALL then write `zh` when the replacement text or `--note` holds a Han character (U+3005, U+3007, U+3400–4DBF, U+4E00–9FFF, U+F900–FAFF, U+20000–323AF) and `en` otherwise. Of the replacement text, fenced code blocks, inline code, whole-line IDD markers, a repeated target heading and the trailing group described below SHALL NOT count. Kanji are the same code points, so Japanese text with kanji gets `zh` and Japanese in kana only gets `en`. The skills that compose `--correct` commands SHALL NOT be required to pass the flag. A line of either shape SHALL be recognised as a visible line whichever label is being written, by the helper and by `idd-close` Step 3.6. The trailing group of the replacement text (blank lines, visible lines of earlier corrections in either of the two shapes, and whole-line IDD markers) SHALL lose its visible lines and correction markers, other IDD markers kept; everything before that group SHALL be kept as it is, including text that only starts like a visible line. `--note` SHALL be one line of at most 200 characters without `<`, `>`, control characters, Unicode line or paragraph separators, or bidirectional controls; any other mode given `--note` SHALL exit 2. A replacement that holds nothing but IDD markers (whole-line `<!-- idd:... -->` comments) and visible lines SHALL be refused as empty.

#### Scenario: Line on a corrected section

- **WHEN** a user runs `/idd-edit comment:1 --correct --section "### Strategy" --body-file new.md --note "改用方案 B"` on the user's own comment
- **THEN** the section SHALL contain the new text, then `_更正於 <today>：改用方案 B_`, then the marker

#### Scenario: A second correction

- **WHEN** a section corrected once is corrected again, and the replacement text ends with that correction's visible line and marker
- **THEN** the written section SHALL carry one visible line (the new one), the earlier correction's marker once (carried so its backup stays reachable, #351), and the new marker

#### Scenario: Text before the trailing group

- **WHEN** the replacement text holds a fenced example of the visible line, a prose line that starts with `_更正於 `, and ends with an earlier visible line and correction marker
- **THEN** the example and the prose line SHALL be written as they are, and only the earlier visible line and marker at the end SHALL be replaced

#### Scenario: idd-close reads a corrected empty residue

- **WHEN** the Diagnosis `### Residue` section was corrected to `(none)` and `/idd-close` reads it
- **THEN** the visible line and the marker SHALL be ignored and the section SHALL read as `(none)`

##### Example: the label of the visible line

`<today>` is the local date. Each row is a `--correct --section` run on the user's own comment.

| Flags | Replacement text ends with | Visible lines in the written section |
| --- | --- | --- |
| `--note "plan B is used" --note-label en` | new text | `_Corrected <today>: plan B is used_` |
| `--note-label en` | new text | `_Corrected <today>_` |
| `--note "改用方案 B" --note-label zh` | new text | `_更正於 <today>：改用方案 B_` |
| `--note "改用方案 B"` | new text | `_更正於 <today>：改用方案 B_` |
| `--note new --note-label en` | `_更正於 2026-01-01：old claim_` | `_Corrected <today>: new_` only |
| `--note new --note-label zh` | `_Corrected 2026-01-01: old claim_` | `_更正於 <today>：new_` only |
| `--note new --note-label en` | `_Corrected 2026-01-01_` | `_Corrected <today>: new_` only |
| `--note new --note-label en` | a fenced `_Corrected 2026-01-01: an example_` and the prose line `_Corrected later in the discussion, this is prose_` | both kept as they are, and `_Corrected <today>: new_` |
| `--note-label fr` | any | `run-start` exits 2 and names `zh or en` |
| `--append … --note-label en` | any | `run-start` exits 2 |

| `### Residue` read by idd-close Step 3.6 | Reads as |
| --- | --- |
| `(none)`, then `_Corrected 2026-11-03: no residue_` and the marker | `(none)` |
| `real residue`, then `_Corrected 2026-11-03_` | `real residue` |
| `(none)`, then `_Corrected later: the migration test is still missing_` | both lines (the second is not a visible line) |

##### Example: an empty label that was given

| Flags | run-start |
| --- | --- |
| `--correct … --note-label=` | exit 2, names `zh or en` |
| `--correct … --note-label ''` | exit 2 |
| `--append … --note-label=` | exit 2, says the flag belongs to `--correct` |
| `--correct …` without the flag | accepted; the helper chooses the label |

##### Example: the label without the flag

| Replacement text | `--note` | Visible line |
| ---------------- | -------- | ------------ |
| `The root cause is in b.py.` | `b.py is right` | `_Corrected <today>: b.py is right_` |
| `根因在 b.py。` | `在 b.py` | `_更正於 <today>：在 b.py_` |
| `The label is 更 here.` | (none) | `_更正於 <today>_` |
| `42` | (none) | `_Corrected <today>_` |
| `42` | `改成 42` | `_更正於 <today>：改成 42_` |
| English prose and a fenced block or inline code holding Chinese | (none) | `_Corrected <today>_` |
| `right text`, then an earlier `_更正於 2026-01-01：舊的_` at the end | `new` | `_Corrected <today>: new_` only |
| `原因は b.py です。` | (none) | `_更正於 <today>_` |
| `これは b.py です。` | (none) | `_Corrected <today>_` |
| `根因在 b.py。` with `--note-label en` | `in b.py` | `_Corrected <today>: in b.py_` |
