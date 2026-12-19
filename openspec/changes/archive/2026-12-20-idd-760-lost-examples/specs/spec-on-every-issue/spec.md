## ADDED Requirements

### Requirement: An Example cannot leave a spec while its test stays

For every capability that has a spec at both revisions, `spec-change.py links` SHALL also list, under `missing`, each Example that is in the spec at `--base` and whose title is no Example of that capability at `--head`, when a file that counts still carries its marker, in either form (`spec-example:`, or `spectra-scenario:` with the Scenario it stood under at the base). The entry SHALL name the capability, the requirement it stood under, the Example, and the file. The files that count are those of requirement "Added and modified requirements carry an executable check"; a submodule that could not be searched does not change this answer. A marker whose Example was already gone at `--base` is not reported: it was not lost in the range under review.

#### Scenario: a delta that was cut short

- **GIVEN** a delta that modifies a requirement and leaves out its last Example by mistake, and a test that carries the marker of that Example
- **WHEN** the change is archived and the link check runs
- **THEN** it answers `missing` and names the Example and the test file

##### Example: markers whose Example the range removed

| in the range | the test files at the head | answer |
| --- | --- | --- |
| Example `two` leaves the spec | hold its marker | `missing`, names `two`, its requirement and the file |
| the same | hold its marker in Spectra's form | `missing` |
| the same | do not hold its marker | `ok` |
| the same | hold the marker of `two more` | `ok` |
| Example `two` moves to another requirement of the capability | hold its marker | `ok` |
| the requirement of `two` is removed | hold its marker | `missing` |
| Example `two` leaves the spec | hold its marker only below the spec directory | `ok` |
