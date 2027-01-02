## MODIFIED Requirements

### Requirement: A status change keeps the earlier status and its time

When `--status` or an answer of Step 6.5 gives a row that is `resolved` or `dismissed` the other one of the two, the Status cell SHALL keep the earlier status with its time, in the form the skill writes it (`2026-05-21T22:18:33Z`), so that a reader sees that the row was once decided differently; a time in another form can be cut short. The same status again, and the first decision of a row, SHALL write the time of this change. What the cell says after a second change is not part of this requirement.

#### Scenario: A row is decided again

- **GIVEN** a row whose Status cell is `dismissed @ <time>`
- **WHEN** `/idd-clarify #42 --status resolved=1,<reason>` is invoked
- **THEN** the cell names both the new status and the dismissal with its time

##### Example: what the Status cell says afterwards

The time before is `2026-05-21T22:18:33Z`; `<now>` is the time of the change.

| Status cell before | Action | Status cell afterwards |
| --- | --- | --- |
| `dismissed @ 2026-05-21T22:18:33Z (reason: y)` | `resolved`, reason `z` | `resolved (was: dismissed @ 2026-05-21T22:18:33Z; reason: z)` |
| `resolved @ 2026-05-21T22:18:33Z (reason: y)` | `dismissed`, reason `z` | `dismissed (was: resolved @ 2026-05-21T22:18:33Z; reason: z)` |
| `dismissed @ 2026-05-21T22:18:33Z (reason: y)` | `dismissed` | `dismissed @ <now>` |
| `surfaced` | `resolved` | `resolved @ <now>` |
