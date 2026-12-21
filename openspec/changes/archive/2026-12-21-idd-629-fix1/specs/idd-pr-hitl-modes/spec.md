## MODIFIED Requirements

### Requirement: A run whose Codex quota is used up says so at the start and reaches the pull request

`idd-all` SHALL probe the cross-model seat once before it diagnoses or implements anything, outside a cloud session and outside a sub-run of a chain: `close-stage.py init --codex-call <codex-call>` runs the probe and writes into the run state whether the quota was used up. It SHALL tell the person when it was. A run whose run state says so SHALL NOT be merged by the close stage, and `next` SHALL answer no merge for it, also when a later verify round has the cross-model seat again; only a person's recorded decision (`--accept-report`) merges it. An unattended run SHALL then go on: it passes `--accept-no-cross-model` to `idd-verify`, so that the round runs with the other reviewers, the report says which seat is missing, and the pull request is opened; the close stage does not merge such a run. An attended run SHALL ask unless the person gave the flag. Any other answer of the probe changes nothing.

When `idd-verify` ends with `Verify stopped:`, nothing was verified: `idd-all` SHALL run neither the gate nor `next`, SHALL make no fix, and SHALL push nothing.

#### Scenario: A run overnight on an account without quota

- **GIVEN** an unattended run and a quota that is used up until the next morning
- **WHEN** the run starts
- **THEN** it says so first, the pull request is open at the end with a report that lacks the cross-model seat, and nothing was merged

##### Example: a run whose Codex quota is used up

| Interaction | The person gave `--accept-no-cross-model` | Passed to `idd-verify` |
| --- | --- | --- |
| unattended | no | yes |
| attended | no | no: the person is asked |
| attended | yes | yes |

##### Example: a run that started with the Codex quota used up

| Start-up probe | Later round | Close stage | `next` |
| --- | --- | --- | --- |
| quota used up | clean, with the cross-model seat | does not merge | merge false |
| available | clean | merges | merge true |
