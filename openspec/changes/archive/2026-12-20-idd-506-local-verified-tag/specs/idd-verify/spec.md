## ADDED Requirements

### Requirement: The verified tag of a run led by idd-all stays local

When the aggregate verdict is PASS and auto-tagging is on, `idd-verify` SHALL tag the verified commit `idd-<N>-verified`. In a run led by `/idd-all` it SHALL NOT push the tag, whatever the interaction mode: pushing it would send the branch's commits before the local CI gate. A run is led by `/idd-all` when the run state of that issue (`.claude/.idd/state/idd-all-run-<N>.json`) is there or the session is marked unattended; a mark left by an earlier run only means that the tag is not pushed. In every other run the tag is pushed as before. `idd-all` SHALL list the tag in its table of actions, as local.

#### Scenario: The CI gate fails after a clean verify

- **GIVEN** a `/idd-all` run whose verify passed
- **WHEN** the local CI gate then fails and the branch is not pushed
- **THEN** no tag of the run is on the remote either

##### Example: where the verified tag goes

| Run | Local tag | Remote tag |
| --- | --- | --- |
| a person ran `/idd-verify` | yes | yes |
| led by `/idd-all`, attended | yes | no |
| led by `/idd-all`, unattended | yes | no |
| marked unattended, no run state | yes | no |
| the run state of another issue | yes | yes |
