## ADDED Requirements

### Requirement: The reviewed range cannot point the checks at another directory

`spec-change.py links` SHALL answer `error` (exit 2), naming both directories, when `.spectra.yaml` gives one spec directory at `--base` and another at `--head`, the base had specs, and the old directory's `specs/` still holds a tracked file at the head. A range that moves every spec, or that adds the first specs of the repository together with its `spec_dir`, SHALL be checked as any other.

A `spec_dir` value in quotes SHALL be an `error` in every subcommand when it holds a backslash inside double quotes, starts or ends with a space, or is followed by anything but white space or a comment that white space precedes (a doubled single quote is such a case). These forms are not decoded: what Spectra makes of them is not known, and another path would be read without a word.

#### Scenario: a pull request of another agent changes spec_dir

- **GIVEN** a pull request that changes a requirement in `openspec/specs/` and sets `spec_dir: decoy`, with a spec of its own in `decoy/specs/`
- **WHEN** `idd-verify` runs the link check
- **THEN** it answers `error` with `from openspec to decoy`, which the report lists as Blocking

##### Example: the link check when spec_dir changes in the range

| base | head | answer |
| --- | --- | --- |
| specs in `openspec/` | `spec_dir: decoy`, specs in both directories | `error`, exit 2 |
| specs in `openspec/` | `spec_dir: docs/spectra`, the specs moved there unchanged | `ok` |
| no spec, no `.spectra.yaml` | `spec_dir: docs/spectra` and a spec whose Example has a marked test | `ok` |

##### Example: spec_dir values in quotes that are not read

| value | result |
| --- | --- |
| `"docs/specs"`, `'docs/specs'`, `"docs/specs"   # a comment` | `docs/specs` |
| `" docs/specs "` | `error` |
| `"docs/sp\"ecs"` | `error` |
| `'docs/sp''ecs'` | `error` |
| `"docs/specs" junk`, `"docs/specs"#x` | `error` |
