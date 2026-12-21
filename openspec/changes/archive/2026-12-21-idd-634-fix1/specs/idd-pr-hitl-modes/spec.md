## MODIFIED Requirements

### Requirement: A run that stops removes only its own record

`close-stage.py reset` with `--run-id` SHALL remove the run state of the issue only when the record carries that run id, looked at again under the lock that the removal holds; another run's record SHALL stay, with exit 4 and a message that says whose it is. Without a record there is nothing to remove, and it exits 0. The clean-up of a run that `idd-verify` ended at the probe SHALL pass its own run id with `--finish yes`, so that the record and the unattended marker go in one command under that lock, and on exit 4 neither is removed.

#### Scenario: Another run took the issue over

- **GIVEN** a second `/idd-all` on the same issue and clone wrote a run state of its own
- **WHEN** the first run stops and cleans up
- **THEN** the second run's record is untouched

##### Example: who may remove the run state

| `--run-id` | Record on disk | Result |
| --- | --- | --- |
| another run's | there | stays, exit 4 |
| this run's | there | removed, exit 0 |
| this run's | none | exit 0 |
| this run's, and another run takes the issue over after the first look | the other run's | stays with its marker, exit 4 |
