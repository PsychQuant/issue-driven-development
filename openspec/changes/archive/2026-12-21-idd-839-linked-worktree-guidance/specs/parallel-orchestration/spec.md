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

##### Example: classifying a mixed backlog

- **GIVEN** issue X edits `parser.rs`, issue Y edits `formatter.rs`, issue Z edits `parser.rs`, issue W runs a database migration, and issue V has unclear scope
- **WHEN** each issue is classified
- **THEN** X and Z are one serialized group (same file), Y is `A_parallel_safe`, W is `B_resource_serialize`, and V is `D_diagnose_first`

### Requirement: idd-all multi-issue batch mode (conflict-class-ordered, sequential)

`idd-all` SHALL accept two or more distinct issue references and process them as a conflict-class-ordered **sequential** backlog drain. It SHALL read each issue's `### Conflict Class` (defaulting absent/unparseable to `D_diagnose_first`, surfaced), order the sequence by the discipline (`E_verified_close` and re-bucketed `D_diagnose_first` items first, `B_resource_serialize`/`C_shared_module_coord` issues touching the same named resource adjacent, same-file issues grouped, `A_parallel_safe` order unconstrained), and run each issue through the normal `idd-all` pipeline one at a time. Giving an `A_parallel_safe` issue a folder of its own is optional, so that the resulting branches can be advanced in parallel by hand later; the text SHALL name a standalone clone from `scripts/idd-clone.py create` for it and SHALL NOT offer a git linked worktree from `idd-worktree.sh`, where the spec preflight stops. Each issue SHALL end where a single-issue run of the same type ends: a non-meeting issue whose verify gate reports `clean` is merged and closed per the `idd-pr-hitl-modes` requirement "Clean verify leads to merge and close"; a non-meeting issue that stops at a guardrail stays at verified; a `type=meeting` issue stops at diagnosed or planning, runs no verify, and opens no PR. In PR mode, after each issue ends (merged or not), `idd-all` SHALL check out the default branch and fast-forward it to origin's before starting the next issue, and SHALL stop the batch and report if that fails. Neither step SHALL write over a file git ignores (#587), and neither runs when the issue was worked on in a clone of its own (#842). In direct-commit mode `idd-all` SHALL NOT switch branches between issues: every issue stays on the branch the user started on.

#### Scenario: a mixed backlog is drained in conflict-class order

- **WHEN** `/idd-all` is invoked on five issues classified `A_parallel_safe`(parser.rs), `A_parallel_safe`(formatter.rs), `A_parallel_safe`(parser.rs, same file as the first), `B_resource_serialize`(DB migration), and `E_verified_close`
- **THEN** the two `parser.rs` issues are grouped, the `E` issue is ordered early, and all five are processed sequentially through the normal `idd-all` pipeline, each one merged and closed when its verify gate reports `clean`

#### Scenario: a meeting issue in the batch

- **WHEN** `/idd-all` is invoked on a backlog that contains one `type=meeting` issue
- **THEN** that issue stops at diagnosed or planning with no verify and no PR, and the other issues continue through their own pipelines

#### Scenario: the default branch cannot be fast-forwarded between issues

- **WHEN** the first issue of a PR-mode batch is merged and the fast-forward of the default branch then fails
- **THEN** `idd-all` stops the batch before starting the second issue and the report names the failed update

#### Scenario: a direct-commit batch stays on the user's branch

- **WHEN** a direct-commit batch starts on `wip/foo` and its first issue stops at verified because the fix is not on the default branch
- **THEN** the second issue is also committed on `wip/foo`, and `idd-all` does not check out the default branch between the two

No executable check: the batch loop is prose the model follows; the commands it names are read by the `checkout-keeps-ignored` suite, which runs no batch.
