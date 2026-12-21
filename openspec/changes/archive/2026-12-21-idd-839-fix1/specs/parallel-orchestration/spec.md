## MODIFIED Requirements

### Requirement: Conflict-class taxonomy

The system SHALL define a five-class taxonomy that classifies an issue by the physical resources its implementation touches, so that a backlog drain can decide which issues are safe to parallelize and which must serialize. The classes SHALL be:

| Class | Meaning | If parallelized |
|-------|---------|-----------------|
| `A_parallel_safe` | independent file edits, no shared mutable resource | safe to run concurrently (one working folder each) |
| `B_resource_serialize` | touches a single-writer resource (DB lock, serial cloud upload, one external queue) | MUST serialize per named resource |
| `C_shared_module_coord` | edits a shared submodule or vendored dependency consumed by others | serialize and cross-verify consumers |
| `D_diagnose_first` | scope unclear; MUST be read before it can be bucketed | read-only diagnose first, then re-bucket |
| `E_verified_close` | already done; needs verification and close only | cheap; anytime |

The taxonomy SHALL be recorded in a single reference document (`plugins/issue-driven-dev/references/parallel-orchestration.md`) cited by both the diagnose-side emitter and the `idd-all` batch-mode consumer. Two issues that edit the same source file SHALL be treated as a single serialized group rather than as independent `A_parallel_safe` issues. Serialization for `B_resource_serialize` and `C_shared_module_coord` SHALL be per named resource: two issues touching different resources of the same class do not contend.

#### Scenario: same-file issues are not parallel-safe

- **WHEN** two issues in a backlog both modify the same source file
- **THEN** they are treated as one serialized group, not as independent `A_parallel_safe` issues

#### Scenario: classifying a mixed backlog

- **GIVEN** issue X edits `parser.rs`, issue Y edits `formatter.rs`, issue Z edits `parser.rs`, issue W runs a database migration, and issue V has unclear scope
- **WHEN** each issue is classified
- **THEN** X and Z are one serialized group (same file), Y is `A_parallel_safe`, W is `B_resource_serialize`, and V is `D_diagnose_first`
