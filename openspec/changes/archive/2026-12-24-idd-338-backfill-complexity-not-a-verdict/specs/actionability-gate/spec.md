## ADDED Requirements

### Requirement: Backfilled complexity is a statistic and not a verdict

`/idd-route:backfill` hands the reading of past Diagnoses to the `idd-route` binary, which does not use the shared implementation. Its skill SHALL say that the Complexity value of a backfilled record is a best-effort value for statistics, that `Simple` there can also mean that the Diagnosis holds no usable tier as long as the pinned binary writes it so, and that the value SHALL NOT be used to decide whether an issue is actionable or which skill it goes to. It SHALL NOT state a default tier as a parsing rule, and it SHALL tell the user of the limit after a run. For a Diagnosis from which the shared implementation gets no tier (its exits 3, 4 and 5) the value the binary owes is `unknown`, and the skill SHALL say so.

#### Scenario: A diagnosis without a usable tier in the backfilled statistics

- **WHEN** a reader looks at a record that `/idd-route:backfill` wrote
- **THEN** the skill tells them what its Complexity value can mean and that it is not the verdict of the gate

##### Example: what a backfilled value may be read as

| The Diagnosis | What the gate says | What the backfilled value may hold | What it may be used for |
| --- | --- | --- | --- |
| `Simple` | tier `Simple` | `Simple` | statistics |
| `Simple when triggered` | `complexity-deferral-marker` | `Simple` from the pinned binary; `unknown` is what it owes | statistics |
| no `### Complexity` | `complexity-missing` | `Simple` from the pinned binary; `unknown` is what it owes | statistics |

- **GIVEN** the text of `skills/idd-route-backfill/SKILL.md`
- **WHEN** its rule for Complexity is read
- **THEN** it gives no default tier, and it names both meanings of `Simple`, the use that is forbidden, and the value `unknown` for exits 3, 4 and 5
