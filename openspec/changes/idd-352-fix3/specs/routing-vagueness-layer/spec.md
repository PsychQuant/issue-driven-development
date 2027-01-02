## MODIFIED Requirements

### Requirement: Audit trail SHALL be appended to Diagnosis comment

The skill SHALL PATCH the just-posted Diagnosis comment to append a `### Vagueness Pre-check` section regardless of whether Layer V triggered, recording: (a) V1 and V4 scores with one-sentence reasoning each, (b) whether Layer V triggered, (c) the user's choice and resulting routing effect. When Layer V did not trigger (both axes ≤ 3), the section SHALL still be present and SHALL show the scores plus the explicit note `not triggered`. In a Diagnosis with the fold of capability `plain-summary` the section SHALL be the last one in that fold, in one without it the last one of the comment. When no `python3` on PATH has the Markdown parser the comment stays as it is, and the step says so (capability `mention-markdown-safety`).

#### Scenario: Triggered case includes user choice

- **WHEN** Layer V triggers with V1 = 5, V4 = 4 and user selects `clarify now`
- **THEN** the Diagnosis comment is PATCHed to include a `### Vagueness Pre-check` section with V1 = 5 reasoning, V4 = 4 reasoning, `triggered: yes`, `user choice: clarify now`, and `clarification appended to issue body`

#### Scenario: Untriggered case still records scores

- **WHEN** V1 = 2 and V4 = 3 (neither above threshold)
- **THEN** the Diagnosis comment is PATCHed to include a `### Vagueness Pre-check` section with both scores, reasoning, and `triggered: no — both axes ≤ 3`

##### Example: what the section says

| V1, V4 | The section holds |
| --- | --- |
| 5, 4, and the choice `clarify now` | both scores with their reasons, `Triggered: yes (max=5)`, the choice, its effect |
| 2, 3 | both scores with their reasons, `Triggered: no — both axes ≤ 3` |
