## ADDED Requirements

### Requirement: A trace block that the archive took out is put back

`spectra archive` replaces a modified requirement together with the `@trace` comments behind it, so what earlier changes recorded there is lost without a word. `spec-change.py archive-settle` SHALL compare each requirement that the change modified or renamed with the same requirement at HEAD (a renamed one with the requirement of its old name), and SHALL put back every trace block that it had there and no longer has. This holds whether or not the archive wrote a block of its own. A block is known by its `source:` line, and a comment shown inside a code fence does not count.

The blocks that are put back SHALL be as they were at HEAD, byte for byte, in their order; in a spec whose lines end in `\r\n` the lines of such a block end in `\n`. They SHALL stand in front of the block of the archived change, or behind the last line of the requirement when it has none, with two blank lines between a block and what is before it, and every other byte of the spec SHALL stay. A requirement under `ADDED` is a new one: it gets no block of an earlier change, also when it takes a name that the same change renamed or removed. The answer SHALL name under `trace_written` the requirements that got a block, each as `<capability> / <requirement>`. A second run before the archive is committed SHALL write nothing.

#### Scenario: a later change modifies a requirement that has a block

- **GIVEN** a requirement with the trace block of `idd-1-x` at HEAD, and a change `idd-7-x` that modifies it and whose archive took the block out
- **WHEN** `archive-settle` runs for `idd-7-x`
- **THEN** the block of `idd-1-x` stands behind the new text again, and `trace_written` names the requirement

##### Example: which trace blocks come back after the archive

| at HEAD | the change, and the main spec after the archive | blocks of earlier changes after `archive-settle` |
| --- | --- | --- |
| `Alpha` with the block of `idd-1-x` | modifies `Alpha`; no block | the block of `idd-1-x`, byte for byte |
| the same | modifies `Alpha`; only the block of this change | the block of `idd-1-x`, in front of that one |
| `Alpha` with two blocks | modifies `Alpha`; no block | both, in their order |
| `Alpha` with the block of `idd-1-x` | modifies `Alpha`, and its delta holds a copy of the block | that block, once |
| the same | renames `Alpha` to `Omega`, with or without a new text; no block | the block, under `Omega` |
| the same | renames `Alpha` to `Omega` and adds a new `Alpha` | the block under `Omega`, none under `Alpha` |
| the same | removes `Alpha` and adds a new `Alpha` | none |
| `Alpha` with a block only inside a code fence | modifies `Alpha`; no block | none |
| the first row, with lines that end in `\r\n` | modifies `Alpha`; no block | the block of `idd-1-x`, once |
| any row | `archive-settle` a second time | no byte changes, and `trace_written` is empty |
