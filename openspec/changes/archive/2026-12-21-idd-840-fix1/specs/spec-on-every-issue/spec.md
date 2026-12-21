## MODIFIED Requirements

### Requirement: idd-implement posts no plan of its own when an approved plan exists

Before it posts a plan or proposes, `idd-implement` SHALL run `scripts/spec-change.py plan` on the issue's comments. The answer SHALL carry `approved_plan`, which is true only when the newest Implementation Plan that counts has a heading line that is exactly `## Implementation Plan (Plan tier)` and its `**Spec plan**:` line has the form `change`, `no-behaviour-change`, `third-party-clone` or `declined`. A plan counts when it is by an `OWNER`, `MEMBER` or `COLLABORATOR`; `idd-implement` calls the command with `--authors writers-or-operator`, so for it a plan by the account running the run counts too (requirement "A plan and an Implementation Complete by the account running the pipeline count when the reader asks"). When it is true, `idd-implement` SHALL NOT post an Implementation Plan of its own and SHALL follow that plan line: propose the named change in the light form, or propose nothing for the other three.

A caller that hands a change name over (`--spec-change <name>` in the args of `idd-implement`) SHALL have it checked by the same command: with `--spec-change <name>`, when the plan line does not say `change <name>`, the answer SHALL be the form `mismatch` with exit code 1, and `idd-implement` SHALL stop without posting or proposing.

#### Scenario: a Plan-tier issue that declares no behaviour change

- **WHEN** `idd-plan` hands over an issue whose approved plan says `**Spec plan**: no behaviour change (a)`, without `--spec-change`
- **THEN** `idd-implement` posts no second Implementation Plan

##### Example: idd-implement detects an approved plan

| heading of the newest plan by a writer | its plan line | `--spec-change` | `approved_plan` | form | exit |
| --- | --- | --- | --- | --- | --- |
| `## Implementation Plan (Plan tier)` | `change idd-7-x` | not given | true | `change` | 0 |
| `## Implementation Plan (Plan tier)` | `no behaviour change (a)` | not given | true | `no-behaviour-change` | 0 |
| `## Implementation Plan (Plan tier)` | `third-party clone` | not given | true | `third-party-clone` | 0 |
| `## Implementation Plan (Plan tier)` | `proposed (change idd-7-x)` | not given | false | `proposed` | 0 |
| `## Implementation Plan` | `change idd-7-x` | not given | false | `change` | 0 |
| `## Implementation Plan (Plan tier) draft` | `change idd-7-x` | not given | false | `change` | 0 |
| `## Implementation Plan (Plan tier)`, by an account without write access | `change idd-7-x` | not given | false | `none` | 0 |
| `## Implementation Plan (Plan tier)`, by the account running the command, which cannot write, with `--authors writers-or-operator` | `change idd-7-x` | not given | true | `change` | 0 |
| `## Implementation Plan (Plan tier)` | `bogus` | not given | false | `invalid` | 1 |
| no plan | — | not given | false | `none` | 0 |
| `## Implementation Plan (Plan tier)` | `change idd-7-x` | `idd-7-x` | true | `change` | 0 |
| `## Implementation Plan (Plan tier)` | `change idd-7-x` | `idd-7-y` | true | `mismatch` | 1 |
| `## Implementation Plan (Plan tier)` | `no behaviour change (a)` | `idd-7-x` | true | `mismatch` | 1 |
