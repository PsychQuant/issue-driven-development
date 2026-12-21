## ADDED Requirements

### Requirement: A failed append to the manifest is reported and does not stop the step

`idd-implement`, `idd-plan` and `idd-diagnose` SHALL each hold their call of `scripts/manifest-append.sh` as a code block that is run as written. Such a call SHALL NOT discard the script's stderr or its exit code. When the script exits with any code other than 0, the block SHALL print one line on stderr that names the issue and the exit code, and the step SHALL go on: the manifest is an addition to the filed issue. Outside a chain the script exits 0 and nothing SHALL be printed.

#### Scenario: A value the script does not accept

- **WHEN** the block runs with a `same-file` value that is neither `true` nor `false`
- **THEN** the script's message is shown, one line has `manifest-append.sh exit 2`, and the step goes on

##### Example: a failed append is reported

| Block of | `same-file` | stderr | The step |
| --- | --- | --- | --- |
| each of the three skills | `true`, no manifest | nothing | goes on |
| each of the three skills | `maybe` | the script's message, then one line with the issue and `exit 2` | goes on |
