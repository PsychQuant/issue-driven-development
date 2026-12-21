## MODIFIED Requirements

### Requirement: A round names the run it belongs to

`close-stage.py init` SHALL print the run's `run_id` on a line `run_id: <id>`. `gate` and `next` SHALL take `--run-id`, and `idd-all` SHALL pass the value `init` printed to every gate and `next` call of Phase 4; it SHALL NOT read it back from the run state, which can be another run's by then. The comparison and what follows from it SHALL go by one read of the record. When the record on disk has another `run_id`, or there is no record, both SHALL answer as for a replaced run (`replaced: true`; `next` with `decided: false` and no merge), SHALL record nothing, and SHALL leave the gate's answer file as it is. Without `--run-id` they read for the record that is there, as before.

#### Scenario: Another run starts between two rounds

- **GIVEN** a run that finished its first round, and another `/idd-all` that then recorded the same issue
- **WHEN** the first run's second gate runs with its own `run_id`
- **THEN** it answers `replaced`, the first run stops, and the record of the second run has no round of the first

##### Example: a round that names its run

| `--run-id` | Record on disk | gate | next |
| --- | --- | --- | --- |
| the run's own | the run's own | judged and recorded | decides |
| another id | the run's own | `replaced`, nothing recorded, answer file kept | stop, undecided, `replaced` |
| the run's own | replaced by another run's right after the first look | `replaced` | stop, undecided, `replaced` |
| the run's own | none | `replaced` | stop, undecided, `replaced` |
| not 16 hex digits | any | usage error | usage error |
