## ADDED Requirements

### Requirement: The Implementation Plan records where the direction was decided

superpowers asks for a brainstorm before plan mode unless there has been one. The Implementation Plan comment that `idd-plan` posts for a code issue SHALL hold exactly one line that begins with `Brainstorm:`, posted before `EnterPlanMode`, in one of two forms: `Brainstorm: 方向已在 Diagnosis 定案（<link>）`, with the address of the newest trusted Diagnosis comment, or `Brainstorm: 不需要（<reason>）` when there is no direction to choose. This line meets the condition; `idd-plan` SHALL NOT invoke a brainstorming skill, and without the line it SHALL NOT enter plan mode. The address SHALL come from the choice of `scripts/latest-diagnosis.py`; when it cannot be read, `idd-plan` ends as Aborted.

`idd-plan` SHALL judge this before it asks about an open change of the issue, so that a run that ends here has discarded and posted nothing. When an open question remains whose answer changes what is made (the scope, the behaviour a user sees), `idd-plan` SHALL post no plan, SHALL NOT enter plan mode, and SHALL end as Aborted, with the line `→ idd-plan: Aborted: the direction is not decided in the Diagnosis; run /idd-diagnose #<N>` and the questions; it posts no `## Plan Aborted` comment, since it posted no plan. An earlier approved plan stays in force, so it ends as capability `spec-on-every-issue`, requirement "An open change is shown or discarded before a plan names it", says for a run that posted no plan; `idd-diagnose` settles them in its own way and writes them into a new Diagnosis. A choice between ways to build the same thing is no open direction: the plan makes it under `### Decision Points`. A run of `idd-all` ends there, as at every Aborted of `/idd-plan`.

A Meeting Plan has no such line.

#### Scenario: A plan of a code issue goes to plan mode

- **GIVEN** a code issue whose newest trusted Diagnosis chose one of three designs
- **WHEN** `/idd-plan` posts the Implementation Plan and enters plan mode
- **THEN** the comment holds `Brainstorm: 方向已在 Diagnosis 定案（<the address of that Diagnosis>）`, and no brainstorming skill was invoked

##### Example: the Brainstorm line of a plan

| comments of the issue | the block that reads the address prints |
| --- | --- |
| Diagnosis by the owner, a newer one by a member, a newest one by an account that cannot write | `→ Diagnosis:` and the address of the member's |
| a Diagnosis only by an account that cannot write | `✗ idd-plan: the address of the Diagnosis could not be read; stopping` |
| the comments cannot be read | the same |

The plan template holds the line once, before `### Files & Changes`.

#### Scenario: The direction is still open

- **GIVEN** a Diagnosis that lists two scopes and chooses neither
- **WHEN** `/idd-all` in attended mode reaches `/idd-plan`
- **THEN** no plan is posted, plan mode is not entered, and the run ends with the line that names `/idd-diagnose`
