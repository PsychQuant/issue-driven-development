## MODIFIED Requirements

### Requirement: Unattended mode skips clarify default and proceeds

When `idd-diagnose` runs under `idd-all` unattended mode (UNATTENDED MODE directive injected), Layer V SHALL still evaluate scores and PATCH the audit trail, but SHALL NOT present AskUserQuestion. Instead, the skill SHALL automatically apply the `proceed anyway` choice and append `[Layer V: V1=N V4=M, clarify-default skipped under unattended mode, defaulting to proceed]` to the audit trail. The user SHALL be able to inspect the audit trail post-run and re-route manually if needed.

In a run of `idd-all` with a question list, Layer V SHALL print the choice as a question of the run (capability `run-questions`, `--site layer-v`) whose default is `proceed anyway`, and SHALL take the default only when nobody answers. An answer SHALL be followed; without one the record SHALL keep the merge from happening until a person answers (#918).

#### Scenario: Unattended mode auto-proceeds

- **WHEN** Layer V triggers with V1 = 6 under `idd-all` unattended mode
- **THEN** the skill skips AskUserQuestion, applies `proceed anyway`, and records `[Layer V: V1=6 V4=N, clarify-default skipped under unattended mode, defaulting to proceed]` in the audit trail

#### Scenario: Attended mode preserves AskUserQuestion

- **WHEN** Layer V triggers with V1 = 6 under attended mode (no UNATTENDED MODE directive)
- **THEN** the skill presents AskUserQuestion with `escalate to Plan` as the default option
