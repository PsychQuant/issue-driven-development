## ADDED Requirements

### Requirement: What may follow the word Diagnosis in Step 3.6 is the shared rule

After the word `Diagnosis`, the heading Step 3.6 of `idd-close` looks for SHALL end the line or be followed by one closed note in parentheses, as `scripts/lib/diagnosis.py` has it; a heading that goes on is another heading. What may stand before the word stays as loose as it was: one to six `#`, no blank after them, a decoration, any letter case.

#### Scenario: A later comment headed Diagnosis Decisions

- **WHEN** the owner posts `## Diagnosis Decisions (Step 4 confirmation)` after the Diagnosis
- **THEN** Step 3.6 reads the residue of the Diagnosis

##### Example: which headings Step 3.6 takes for a Diagnosis

| After `## Diagnosis` | Taken |
| --- | --- |
| nothing, blanks, ` (re-run)`, `（重跑）`, ` (run 2 (after #7)) ` | yes |
| ` Decisions`, ` (Step 4) Decisions`, ` (draft`, `: Issue 7`, `-readiness gate`, ` Update`, `x`, ` (a) (b)` | no |
