## ADDED Requirements

### Requirement: The link check does not depend on git's colour settings

The search of `spec-change.py links`, in the main repository and in submodules, SHALL give the same answer whatever `color.ui`, `color.grep` and the `color.grep.<slot>` settings of the user, the repository or the submodule say.

#### Scenario: a developer who turned colour on everywhere

- **GIVEN** `color.ui` set to `always`
- **WHEN** the link check runs on a range whose Example has a marked test
- **THEN** it answers `ok`, as without the setting

##### Example: the link check under git's colour settings

| setting | the only marker is in | answer |
| --- | --- | --- |
| `color.ui=always` | a test | `ok` |
| `color.grep=always` | a test | `ok` |
| `color.ui=always`, `color.grep.match=normal` | a `.md` file | `missing` |
| the same | a file below the spec directory | `missing` |
| `color.ui=always` in a submodule | a test in that submodule | `ok` |
