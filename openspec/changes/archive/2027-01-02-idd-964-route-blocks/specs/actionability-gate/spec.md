## MODIFIED Requirements

### Requirement: Backfilled complexity is a statistic and not a verdict

`/idd-route:backfill` hands the past issues to the `idd-route` binary, which does not use the shared implementation. The pinned version (v0.3.0) does not read the Diagnosis at all: it writes `Simple` for every record. The skill SHALL say so for as long as that version is pinned. It SHALL say that the Complexity value of a backfilled record is a best-effort value for statistics, that `Simple` there can stand for any tier and for a Diagnosis that holds no usable one, and that the value SHALL NOT be used to decide whether an issue is actionable or which skill it goes to. It SHALL NOT say that the value was read from the Diagnosis, SHALL NOT state a tier to fall back to as a parsing rule, and SHALL tell the user of the limit after a run. The value the binary owes is the tier that the shared implementation gives, and `unknown` for a Diagnosis from which it gets none (its exits 3, 4 and 5); the skill SHALL say so.

#### Scenario: A diagnosis without a usable tier in the backfilled statistics

- **WHEN** a reader looks at a record that `/idd-route:backfill` wrote
- **THEN** the skill tells them what its Complexity value can mean and that it is not the verdict of the gate

##### Example: what a backfilled value may be read as

| The Diagnosis | What the gate says | What the backfilled value may hold | What it may be used for |
| --- | --- | --- | --- |
| `Simple` | tier `Simple` | `Simple` | statistics |
| `Plan` | tier `Plan` | `Simple` from the pinned binary; `Plan` is what it owes | statistics |
| `Spectra` | tier `Spectra` | `Simple` from the pinned binary; `Spectra` is what it owes | statistics |
| `Simple when triggered` | `complexity-deferral-marker` | `Simple` from the pinned binary; `unknown` is what it owes | statistics |
| no `### Complexity` | `complexity-missing` | `Simple` from the pinned binary; `unknown` is what it owes | statistics |

- **GIVEN** the text of `skills/idd-route-backfill/SKILL.md`
- **WHEN** its rule for Complexity is read
- **THEN** it says that the pinned binary writes `Simple` for every record and does not read the Diagnosis, and it names what `Simple` can stand for, the use that is forbidden, and the value `unknown` for exits 3, 4 and 5
