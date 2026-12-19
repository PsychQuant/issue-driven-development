## ADDED Requirements

### Requirement: The contract's Implementation Complete carries the checklist

The format that step 6 of `references/spec-wrapper.md` gives for the Implementation Complete comment SHALL contain `### Checklist (synced from tasks.md)`, so that a comment written from the contract alone lets `idd-close` Step 0 read the state of the work from it. The list SHALL copy the checkbox lines of the archived `tasks.md` of each change in order, followed by one line for each item of the Diagnosis's Strategy that no task covers: `- [~]` or `- [-]` with the reason when it was not done. The comment SHALL be posted before `idd-verify` runs. An issue without a change lists the items of its Implementation Plan. The only exception is the Spectra tier of `idd-all`, whose checklist is in the issue body under `### Tasks`.

#### Scenario: an item of the Strategy that was not done

- **GIVEN** a Strategy with five items, of which the tasks of the change cover four
- **WHEN** the Implementation Complete comment is written from the contract
- **THEN** its checklist has the tasks and a fifth line `- [~]` with the reason, and `/idd-close` Step 0 does not stop on the Strategy's open boxes

##### Example: the format in the contract's step 6

| part of step 6 | holds |
| --- | --- |
| the sample comment | `### Checklist (synced from tasks.md)` after the `**Spec**:` line |
| the text below it | the source (`tasks.md`), the Strategy items without a task, `- [~]` and `- [-]` with a reason, and the exception of Phase 3b |
