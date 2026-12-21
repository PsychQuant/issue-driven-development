## ADDED Requirements

### Requirement: idd-diagnose records the kind that was chosen

The block of `idd-diagnose` SHALL pass the kind the step chose, `sister-concern` or `upstream-tracking`, in `SPAWN_KIND`, and SHALL NOT fall back to one of them: when none was set the script refuses the value and the failure is printed.

#### Scenario: A concern that cuts across

- **WHEN** the step files an issue as `upstream-tracking`
- **THEN** the manifest entry has that kind, so the chain does not take the issue up

##### Example: the kind idd-diagnose records

| `SPAWN_KIND` | Fifth argument of the script |
| --- | --- |
| `sister-concern` | `sister-concern` |
| `upstream-tracking` | `upstream-tracking` |
| not set | empty, which the script refuses |
