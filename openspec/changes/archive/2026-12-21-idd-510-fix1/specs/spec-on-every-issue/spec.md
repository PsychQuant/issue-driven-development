## MODIFIED Requirements

### Requirement: The plan reader names the heading it chose

`spec-change.py plan` SHALL print, under `heading`, the first line of the Implementation Plan comment it read, without the white space around it, and an empty text when there is none, and under `comment_id` the id of that comment (null when there is none). When `idd-implement` rewrites the list of a plan comment it SHALL edit the comment of that id. `idd-implement` Step 2 SHALL decide from that value, and not from a comment it picks itself, whether the tasks of a change go into the plan comment or into a separate `## Spec tasks` comment; after it posted a plan of its own it SHALL run the command again first.

#### Scenario: an outsider posts a newer plan

- **GIVEN** an approved plan by the owner and a newer `## Implementation Plan` by an account without write access
- **WHEN** `idd-implement` reaches the tasks of the change
- **THEN** `heading` is `## Implementation Plan (Plan tier)`, and the approved comment is not edited

##### Example: the heading the plan reader names

| comments, oldest first | `heading` |
| --- | --- |
| an approved plan by an `OWNER` | `## Implementation Plan (Plan tier)` |
| blank lines, then `## Implementation Plan (fix round 2)` with spaces after it | `## Implementation Plan (fix round 2)` |
| `## Implementation Plan` with an invalid plan line | `## Implementation Plan` |
| an approved plan, a newer plan by an account without write access, a `## Spec tasks` comment | `## Implementation Plan (Plan tier)` |
| no plan | empty, and `comment_id` null |
| two plans by the owner with the same heading, and a newer one by an account without write access | the id of the newer of the owner's two |
