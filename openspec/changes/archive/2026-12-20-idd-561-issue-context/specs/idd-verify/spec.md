## ADDED Requirements

### Requirement: Reviewers read the requirements apart from the workflow status

The text of an issue that reviewers read SHALL be its title and its body without the `## Current Status` block that `idd-update` maintains, between two markers with a token generated for this run, and one sentence outside the markers that says the block was left out and names its phase when it has one. The block is found by the rule `idd-update` uses to replace it. When its end cannot be told (more than one such heading, a level-1 or level-2 heading after it, or no parser; these three cases only), the body SHALL stay whole with one sentence that the block holds the workflow's state: a reviewer never gets less than the requirements. Both backends read this text.

#### Scenario: Steps for the operator

- **GIVEN** a body whose `## Current Status` says to run round 3 and merge
- **WHEN** the reviewers' context is built
- **THEN** the step is not in it, and the requirements above the block are

##### Example: what a reviewer gets of an issue body

| The body | In the context |
| --- | --- |
| requirements, then `## Current Status` with a phase and steps | the requirements and the phase, not the steps |
| requirements, `## Current Status`, then a person's `## Acceptance` | the whole body, and the sentence that names the block |
| `## Current Status` inside a code block | the whole body |
| no such heading | the whole body |
