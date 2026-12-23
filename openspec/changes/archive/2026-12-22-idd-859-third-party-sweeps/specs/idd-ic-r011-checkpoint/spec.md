## MODIFIED Requirements

### Requirement: SHALL-tier sites SHALL default to filing surfaced candidates, not asking

When an IC_R011 follow-up filing checkpoint fires on a SHALL-tier site (`idd-diagnose` Step 3.6, `idd-plan` Step 2.5, `idd-implement` Step 5.7, `idd-issue` Step 4.7, or `idd-verify` Step 5b), the skill SHALL file each surfaced candidate via `gh issue create` by default, without first asking the user via `AskUserQuestion` whether to file. The skill SHALL produce an audit trail PATCH on the originating comment listing the filed issue numbers (`Filed: #NNN, #MMM, ...`) or the literal string `(none surfaced)` when the candidate list is empty.

One case is an exception: when the user has no write access to the repository of the issue, none of these five sites files by default, and neither the body of the issue nor a comment gets the audit block (capability `third-party-target`, requirements "The sister sweep writes nothing into a repository the user cannot write to" and "The sweeps of the other skills write nothing into a repository the user cannot write to").

#### Scenario: idd-diagnose surfaces 3 sister concerns

- **WHEN** `/idd-diagnose` Step 3.6 surfaces 3 candidate sister concerns from the just-posted Diagnosis content
- **THEN** the skill MUST call `gh issue create` 3 times in sequence, each producing a separate issue with the canonical body footer `**Source**: surfaced during /idd-diagnose #N sister concern surfacing (Step 3.6)`, and MUST PATCH the Diagnosis comment with an audit-trail block `### Sister Concerns Filed (mid-diagnose, v2.47.0+ #528)` listing the 3 filed issue numbers

##### Example: filed audit trail entry

- **GIVEN** 3 surfaced candidates with proposed titles `[bug] X`, `[refactor] Y`, `[docs] Z`
- **WHEN** the skill executes the default file path
- **THEN** the audit trail block contains exactly the text `Filed: #NNN, #MMM, #PPP` (with the 3 newly created issue numbers in creation order)

#### Scenario: empty candidate list

- **WHEN** an IC_R011 checkpoint fires on a SHALL-tier site and the candidate list is empty
- **THEN** the skill MUST skip the `gh issue create` loop entirely and PATCH the audit-trail block with the literal string `(none surfaced)`
