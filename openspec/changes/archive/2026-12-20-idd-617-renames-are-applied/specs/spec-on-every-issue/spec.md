## ADDED Requirements

### Requirement: A rename in a delta is applied or reported

`spec-change.py delta-check` SHALL report every rename of the open change that Spectra does not apply: the only form that counts is an item `- FROM: ### Requirement: <old name>` followed by an indented line `TO: ### Requirement: <new name>`, neither with a backtick. A `TO:` written as an item of its own, a name in backticks, and a `FROM:` without a `TO:` are reported with the two lines to write. It SHALL also report each line in which `spectra validate` says that a delta declares more operations than are applied, also when validate succeeds; that is how a `MODIFIED` entry under the wrong name of a renamed requirement shows (Spectra 3.0.0 applies it under the old name, 3.1.0 under the new one).

`spec-change.py archive-settle` SHALL answer `mismatch`, naming both names, when after the archive the main spec lacks the new name of a rename or still holds the old one. It reads the rename in whatever form it was written.

#### Scenario: a rename in backticks

- **GIVEN** a delta whose rename has both names in backticks, next to an added requirement, so that `spectra validate` succeeds
- **WHEN** the wrapper runs `delta-check` before apply
- **THEN** the rename is reported with the form that is applied, and the wrapper rewrites it

##### Example: renames that an archive does not apply

| `## RENAMED Requirements` holds | `delta-check` |
| --- | --- |
| `FROM` without backticks, `TO` indented below it | `ok` |
| both names in backticks | `fix`, shows the form that is applied |
| `TO` as an item of its own | `fix` |
| `FROM` without `TO` | `fix` |
| one rename in each form | `fix` |
| a delta about which validate prints `declares 1 MODIFIED operation(s) but 0 applied` | `fix`, with that line |
