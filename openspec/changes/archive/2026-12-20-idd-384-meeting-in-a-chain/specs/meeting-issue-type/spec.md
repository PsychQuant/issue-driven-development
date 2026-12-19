## ADDED Requirements

### Requirement: The Action item of a meeting goes by the route of the run

The Action items of `/idd-all` SHALL say that a meeting stopped at diagnosed only when the run did not implement the issue. When `scripts/run-route.sh` answers `code` while the latest trusted Diagnosis records meeting, the item SHALL say that the run implemented code and that the type changed, and SHALL ask for a new `/idd-diagnose`.

#### Scenario: the type changed while the code was verified

- **WHEN** an unattended `--in-chain` run implemented #7 and a trusted Diagnosis with the type meeting is posted before Phase 6
- **THEN** the Action item says that #7 was implemented as code work, and not that it stopped at diagnosed

##### Example: the Action item after a change of type

| commits of the issue on the branch | latest trusted Diagnosis | the item |
| --- | --- | --- |
| one | meeting | implemented as code work; re-run `/idd-diagnose` |
| none | meeting | stopped at diagnosed; `/idd-plan` or `/idd-close` |
