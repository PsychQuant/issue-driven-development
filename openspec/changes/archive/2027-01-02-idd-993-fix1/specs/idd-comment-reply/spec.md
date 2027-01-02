## MODIFIED Requirements

### Requirement: Verify-before-claim gate

Before the draft claims any point as resolved, the skill SHALL verify supporting evidence exists — a commit found by the commit lookup of the capability `idd-existing-work-lookup` (`git log -E --grep` with the pattern that `scripts/issue-ref.py --repo OWNER/REPO N` prints), a merged PR, or an equivalent artifact reference. Points without verified evidence SHALL be stated as open or pending in the reply; the draft SHALL NOT assert completion for a point whose evidence was not found.

No executable check: whether a commit deals with a point is judged by the model that writes the reply; the suite `commit-issue-ref` checks that the skill names this lookup.

#### Scenario: Unevidenced point stays honest

- **WHEN** a point has no matching commit or merged PR at draft time
- **THEN** the reply renders that point with an open / pending status instead of claiming it resolved
