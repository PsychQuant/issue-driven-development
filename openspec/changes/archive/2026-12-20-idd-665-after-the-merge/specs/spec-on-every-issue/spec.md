## ADDED Requirements

### Requirement: Work after the merge is not a task of the change

The contract SHALL say that work which can only be done after the pull request is merged (the merge itself, an installation or a deployment after it, a closing that waits for somebody's confirmation) is written neither as a task in `tasks.md` nor as a promise in the proposal, because the change is archived before the pull request is opened. The Implementation Complete comment SHALL list it under `### After the merge`, after the checklist, one line for each item, with who does it and without a checkbox, so that the checklist gate of `idd-close` does not hold on it; a Strategy item of this kind is `- [~]` in the checklist. The template of `idd-plan`'s Implementation Plan SHALL have a section of the same name. Without such work the section is left out.

#### Scenario: a plan with steps after the merge

- **GIVEN** an approved plan that ends with updating the installed plugin after the merge
- **WHEN** `idd-implement` proposes, implements and closes out
- **THEN** `tasks.md` has no task for that step, the change is archived with every task ticked, and the Implementation Complete names the step under `### After the merge`

##### Example: where work after the merge is written

| text | says |
| --- | --- |
| contract step 3 | not in `tasks.md` |
| contract step 6 | `### After the merge`, without checkboxes |
| the plan template of `idd-plan` | `### After the merge` |
