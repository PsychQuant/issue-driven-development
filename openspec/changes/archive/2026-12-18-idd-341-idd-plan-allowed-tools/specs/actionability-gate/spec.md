## ADDED Requirements

### Requirement: idd-plan pre-approves the tools its steps call

The `allowed-tools` list of `idd-plan` SHALL name every non-Bash tool its steps call: `Read`, `EnterPlanMode`, `ExitPlanMode`, `AskUserQuestion`, `TaskCreate`, `TaskUpdate`, `TaskList` and `Skill`. It SHALL NOT name `Write` or `Edit`: nothing that changes a file is pre-approved before the plan is approved. `allowed-tools` is pre-approval and restricts nothing, so a tool missing from the list is a permission prompt, or a stall in an unattended run.

#### Scenario: Plan mode is entered without a prompt for the tool

- **WHEN** `idd-plan` reaches the step that calls `EnterPlanMode`
- **THEN** the tool is in the skill's `allowed-tools` list

##### Example: tools in idd-plan's frontmatter

| Tool | In `allowed-tools` |
| ---- | ------------------ |
| `Read` | yes |
| `EnterPlanMode` | yes |
| `ExitPlanMode` | yes |
| `AskUserQuestion` | yes |
| `TaskCreate` | yes |
| `TaskUpdate` | yes |
| `TaskList` | yes |
| `Skill` | yes |
| `Write` | no |
| `Edit` | no |
