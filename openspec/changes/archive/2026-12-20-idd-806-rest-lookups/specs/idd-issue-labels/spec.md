## ADDED Requirements

### Requirement: The epic label of a bundle is looked up over REST

Before `--bundle-mode` creates the epic, `idd-issue` SHALL ask `scripts/issue-labels.py exists` whether the repository has the label `epic`, and SHALL NOT use `gh label list`. The epic carries the label only when the answer is yes. When the label does not exist, and when the lookup failed, the epic SHALL be created without it, and one line on stderr SHALL say which of the two it was.

#### Scenario: A session without GraphQL

- **GIVEN** a repository with the label `epic`, in a session where every GraphQL call fails
- **WHEN** `--bundle-mode` creates the epic
- **THEN** the epic is created with the label

##### Example: the epic label of a bundle

| Labels of the repository | Epic created with `--label epic` | stderr |
| --- | --- | --- |
| `bug`, `epic`, `feature` | yes | nothing about the label |
| `bug`, `feature` | no | the label does not exist |
| `epic-candidate`, `not-epic` | no | the label does not exist |
| the lookup fails | no | the lookup failed, not that the label is missing |
