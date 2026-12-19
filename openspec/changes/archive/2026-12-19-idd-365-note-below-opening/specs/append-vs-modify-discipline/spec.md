## ADDED Requirements

### Requirement: A prepended note stays below the opening of an IDD comment

`/idd-edit --prepend-note` SHALL put its note below the lines an IDD comment opens with, so that the first line stays what every reader that recognises the comment by it looks for. Blank lines and lines that begin with an HTML comment are stepped over when the opening is read. A comment opens as an IDD comment only in these two ways, a closed list that SHALL NOT be extended by analogy:

1. its first such line is a whole-line marker `<!-- idd:comment … -->`, `<!-- idd:dashboard … -->` or `<!-- idd:followup-ledger … -->`; the note goes below the markers and below the heading that follows them, if one does;
2. its first such line is a heading of one to six `#`, in any case and with any characters other than letters and digits before the words, that begins with `Diagnosis`, `Implementation Complete`, `Implementation Plan`, `Meeting Plan`, `Strategy (meeting deliberation)`, `Verify`, `Closing Summary`, `Decision`, `Spec tasks (change` or `Follow-up Findings Filed`; the note goes below that heading.

A new reader that recognises a comment by its first line SHALL add its opening to this list in the same change. Below an opening the note SHALL have no `---`, which would end the section of the heading for `--correct --section`, and every line of the reason SHALL be quoted. Any other comment SHALL get the note on top, followed by `---`, as before. Nothing of the comment SHALL be lost in either place.

#### Scenario: An Implementation Complete with a note is still selected

- **WHEN** `/idd-edit --prepend-note` runs on a comment that begins with `<!-- idd:comment type=implementation-complete -->` and `## Implementation Complete`
- **THEN** `spec-change.py ic` selects the comment as it did before the note

##### Example: where a prepended note goes

| The comment begins with | Where the note goes |
| ----------------------- | ------------------- |
| `<!-- idd:comment type=implementation-complete -->`, `## Implementation Complete` | below the heading |
| `## Diagnosis (re-run)` | below the heading |
| `###🔍 diagnosis` | below the heading |
| `<!-- idd:followup-ledger v1 {…} -->`, `### Follow-up Findings Filed` | below the heading |
| `<!-- idd:comment type=decision -->`, `## 決定（2026-12-19）` | below the heading |
| `stale analysis` | on top, then `---` |
| `## Analysis` | on top, then `---` |
| `## Misdiagnosis of the bug` | on top, then `---` |
| `Some text.`, with `## Diagnosis` further down | on top, then `---` |
| `> ## Diagnosis` | on top, then `---` |
