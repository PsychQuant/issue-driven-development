# idd-close-retroactive Specification

## Purpose

What `idd-close --retroactive`, the mode that writes the missing closing summary of an issue that was closed without one, does at each step of the skill.

## Requirements

### Requirement: The retroactive mode says what it does at every step

The table of `idd-close --retroactive` in the skill SHALL have exactly one row for every step of the skill (every `### Step` heading, the numbered ones and the ones named by words such as `Step 0 之前`), and the text above it SHALL say that the table is closed: a step without a row does not exist, and neither "a step that is not listed runs as usual" nor "only the listed steps run" is a valid reading. A step added to the skill SHALL get a row in the same change.

The mode does the following, and nothing else is to be inferred by similarity:

| step | in the retroactive mode |
| --- | --- |
| before Step 0 (reading the issue type) | runs, only to choose the form of the summary in Step 2; when it prints `Close stopped: Step 0`, no summary is posted |
| 0, 1.5, 1.55, 1.57, 1.6 (the gates) | skipped: the issue is already closed, so there is no close to hold |
| 0.5 (task list) | runs, for the steps that run |
| 0.7 (the conditions for closing without asking) | skipped: this mode always needs a person |
| 1 (preconditions) | replaced by the mode's own precondition: the issue is closed and has no closing summary |
| 1.4 (attachments) | runs; it only warns |
| 2 (draft) | reused, with the mode's rules for the Verification section |
| 3 (confirm) | required; there is no unattended path |
| 3.5 (follow-up keywords in the draft) | runs |
| 3.6 (residue of the Diagnosis) | runs |
| 3.7 (proposed corrections nobody dealt with) | runs; it only lists them |
| 4 (publish and close) | the comment is published; the issue is not closed again |
| 4.5 (routing outcome) | skipped |
| 5 (report) | runs |
| 6 (issue body) | reused |
| 6.3 (doc-sync) | skipped: the merge that closed the issue shipped long ago, and the mode makes no commit |
| 6.5 (distribution sync) | skipped |
| 6.7 (worktree cleanup) | skipped |
| 6.8 (tree lock release) | runs; it releases only a lock this session holds |
| 7 (several issues) | runs: each issue gets its own summary |

#### Scenario: a step is added to the skill

- **WHEN** a new `### Step` heading is added to the skill and the table gets no row for it
- **THEN** the `close-retroactive-table` suite fails and names the step

##### Example: what each step does in the retroactive mode

| step | row in the table | says |
| --- | --- | --- |
| 1.55 | one, shared with the other gates | skipped |
| 3.5 | one | runs |
| 3.6 | one | runs |
| 3.7 | one | runs |
| 6.3 | one | skipped |
| 6.8 | one | runs |
| the step named `Step 0 之前` | one | runs |
| any other `### Step` heading | one | what the mode does there |
| a number that is not a step of the skill | none | — |

<!-- @trace
source: idd-521-retroactive-table-complete
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-retroactive-table/test.sh
-->

<!-- @trace
source: idd-521-fix1
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-retroactive-table/test.sh
-->