## MODIFIED Requirements

### Requirement: The link check reads Spectra's own test markers

`spec-change.py links` SHALL accept the marker that Spectra's own `spectra-apply` asks for, next to `spec-example: <capability> / <Example title>`, and SHALL report a check as lacking only when neither is found:

- For an Example, `spectra-scenario: <capability> / <Scenario title> / <Example title>`. The middle part SHALL be the title of the `#### Scenario:` heading that the Example stands under, the nearest one above it in the requirement; an Example with no Scenario above it can only be marked `spec-example:`.
- For a requirement with no Example and no `No executable check:` line with a reason, `spectra-scenario: <capability> / <Scenario title>` for at least one of the requirement's own `#### Scenario:` headings outside code fences. A requirement with an Example SHALL NOT be settled by a marker that names a Scenario only.

What may follow the last part on its line, which files count, and how submodules are searched are the same for both markers. When no marker is found and a submodule could not be searched, the answer is `error`, for a requirement without an Example as for an Example.

#### Scenario: a repository that marks its tests the way Spectra asks

- **WHEN** every added Example has a test marked `spectra-scenario: <capability> / <Scenario> / <Example>` and none is marked `spec-example:`
- **THEN** `links` prints `ok`

##### Example: markers in Spectra's own form

| added requirement | marker in a test file | `status` |
| --- | --- | --- |
| Example `one` under Scenario `first` | `spectra-scenario: cap / first / one` | `ok` |
| the same | `spec-example: cap / one` | `ok` |
| the same | `spectra-scenario: cap / first` | `missing` |
| the same | `spectra-scenario: cap / first / one more` | `missing` |
| the same | `spectra-scenario: other / first / one` | `missing` |
| Example `one` under `first`, and a Scenario `second` | `spectra-scenario: cap / second / one` | `missing` |
| Example `one` under `second`, the second Scenario | `spectra-scenario: cap / second / one` | `ok` |
| the same | `spectra-scenario: cap / first / one` followed by a comment closer | `ok` |
| no Example, Scenarios `first` and `second` | `spectra-scenario: cap / second` | `ok` |
| the same | none | `missing` |
| the same | `spectra-scenario: cap / first thing` | `missing` |
| no Example and no Scenario | `spectra-scenario: cap / first` | `missing` |
| Examples `one` and `two` | one in each form | `ok` |
