## ADDED Requirements

### Requirement: status names the wait for remote checks

`ci.remote_wait_seconds` SHALL be a whole number from 1 to 86400; any other value SHALL make the gate exit 4, in either mode. In `remote` mode `status` SHALL print `REMOTE_WAIT_SECONDS=<value>`, 3600 when the field is not set, so that the close stage reads the `ci` field through the gate and not by itself.

#### Scenario: The close stage asks how long to wait

- **WHEN** `status` runs in a repository whose `ci.mode` is `remote`
- **THEN** it exits 10 and prints the wait

##### Example: the wait for remote checks in status

| `ci` | Exit | Printed |
| --- | --- | --- |
| `{"mode":"remote"}` | 10 | `REMOTE_WAIT_SECONDS=3600` |
| `{"mode":"remote","remote_wait_seconds":5400}` | 10 | `REMOTE_WAIT_SECONDS=5400` |
| `remote_wait_seconds` is 0, -1, a string, true or 86401 | 4 | — |
