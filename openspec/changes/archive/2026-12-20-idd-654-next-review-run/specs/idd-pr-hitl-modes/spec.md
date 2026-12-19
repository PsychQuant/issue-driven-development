## ADDED Requirements

### Requirement: A run that never merges stops when no Blocking finding is left

For a run with `--review` or `--in-chain` and without a stop mode, `next` SHALL answer `stop` with `merge: false` when the newest verify round is `not_clean` with 0 Blocking findings, whatever the round number, and SHALL record no fix answer. The reason SHALL say that such a run fixes Blocking findings only. The `to_fix` count of every round of such a run SHALL be its Blocking count. A round whose report could not be read SHALL keep the rounds that are left.

#### Scenario: A review run with in-scope findings only

- **GIVEN** a `--review` run without a stop mode whose first round has 0 Blocking and 17 In-scope fix findings
- **WHEN** `next` is asked
- **THEN** it answers stop without a merge, and no further round runs

##### Example: next for a run that never merges, without a stop mode

| Newest round | Gate status | `decision` | `to_fix` |
| --- | --- | --- | --- |
| 0 Blocking, 17 In-scope fix | not_clean | stop | 0 |
| 2 Blocking, 3 In-scope fix | not_clean | fix | 2 |
| round 1, no readable report | unparseable | fix | — |
