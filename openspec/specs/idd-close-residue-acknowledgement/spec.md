# idd-close-residue-acknowledgement Specification

## Purpose

How `idd-close` Step 3.6 picks the Diagnosis comment whose `### Residue` section it asks about before an issue is closed.

## Requirements

### Requirement: Step 3.6 finds the latest Diagnosis comment by its lead line

`idd-close` Step 3.6 SHALL read the `### Residue` section of the newest comment that is by a trusted author and whose lead line is a Diagnosis heading (one to six `#`, then anything that is not a letter or a digit, then `diagnosis`, in any letter case). An author is trusted in two cases and no other: `authorAssociation` is OWNER, MEMBER or COLLABORATOR, or the comment is by the account running the step (`viewerDidAuthor`). When newer comments with such a lead line were passed over because of their author, the step SHALL print one line on stderr with their number, and go on. The lead line of a comment is found as follows:

1. The first line that is not blank is taken. When it is not a blockquote line, it is the lead line.
2. When it is a blockquote line, the first line from there on that is either a separator (three or more `-` alone on the line) or a heading is looked for. A heading here is one to six `#` not followed by a digit or by a seventh `#`: a line that begins with an issue reference (`#365 …`) is prose.
3. When that line is a separator, everything through it is a note that was put above the comment (`/idd-edit --prepend-note`), and the lead line is looked for again in what follows; several notes may be stacked.
4. Otherwise the lead line is the first line from the first one on that is neither blank nor a blockquote line.

Lines MAY end in a carriage return. A comment whose Diagnosis heading is only inside a blockquote, or below other prose or another heading, SHALL NOT be selected.

#### Scenario: an errata was put above the Diagnosis

- **WHEN** the newest Diagnosis comment begins with `> ⚠️ **Edit 2026-10-04**: <reason>`, a blank line, `---`, a blank line and then `## Diagnosis`
- **THEN** the comment is selected and its `### Residue` section is read

##### Example: the lead line of a comment

| the comment begins with | selected |
| --- | --- |
| `## Diagnosis` | yes |
| a note, `---`, then `## Diagnosis` | yes |
| two notes, each with its `---`, then `## Diagnosis` | yes |
| a note whose reason runs onto an unquoted second line, `---`, then `## Diagnosis` | yes |
| a note whose unquoted continuation lines begin with `#365` and `#366`, `---`, then `## Diagnosis` | yes |
| a note followed by a line of seven `#`, `---`, then `## Diagnosis` | yes |
| a note, `---`, then `## Implementation Complete` | no |
| `> ## Diagnosis` and nothing else as a heading | no |
| a quote, a prose line that begins with `#12`, then `## Diagnosis of my own setup`, with no separator | no |
| a quote, `## Plan`, `---`, then `## Diagnosis` | no |

##### Example: whose Diagnosis Step 3.6 reads

| Newest comment with a Diagnosis heading | Read | Line on stderr |
| --- | --- | --- |
| by OWNER, MEMBER or COLLABORATOR | that one | none |
| by NONE, CONTRIBUTOR, FIRST_TIME_CONTRIBUTOR or an unknown association, after a Diagnosis by the owner | the owner's | one passed over |
| by NONE, written by the account running the step | that one | none |
| by NONE, and no trusted one exists | nothing | one passed over |
| by the owner, after one by NONE | the owner's | none |

<!-- @trace
source: idd-814-residue-author
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh
-->

---
### Requirement: What may follow the word Diagnosis in Step 3.6 is the shared rule

After the word `Diagnosis`, the heading Step 3.6 of `idd-close` looks for SHALL end the line or be followed by one closed note in parentheses, as `scripts/lib/diagnosis.py` has it; a heading that goes on is another heading. What may stand before the word stays as loose as it was: one to six `#`, no blank after them, a decoration, any letter case.

#### Scenario: A later comment headed Diagnosis Decisions

- **WHEN** the owner posts `## Diagnosis Decisions (Step 4 confirmation)` after the Diagnosis
- **THEN** Step 3.6 reads the residue of the Diagnosis

##### Example: which headings Step 3.6 takes for a Diagnosis

| After `## Diagnosis` | Taken |
| --- | --- |
| nothing, blanks, ` (re-run)`, `（重跑）`, ` (run 2 (after #7)) ` | yes |
| ` Decisions`, ` (Step 4) Decisions`, ` (draft`, `: Issue 7`, `-readiness gate`, ` Update`, `x`, ` (a) (b)` | no |

<!-- @trace
source: idd-814-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/issue-body.py
  - plugins/issue-driven-dev/scripts/lib/diagnosis.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/issue-body/test.sh
  - plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh
  - plugins/issue-driven-dev/scripts/tests/manifest-append-callers/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
  - plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh
  - plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/check.py
-->

---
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

<!-- @trace
source: idd-352-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/lib/summary_fold.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh
  - plugins/issue-driven-dev/scripts/tests/plain-summary/random_folds.py
-->
