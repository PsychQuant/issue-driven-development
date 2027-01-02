## MODIFIED Requirements

### Requirement: idd-close honors the orchestrated directive from idd-all

When `/idd-close` is invoked with the `ORCHESTRATED BY /idd-all` directive, it SHALL apply these defaults instead of asking the user: when Step 1.55 reports commits not on the default branch, or Step 1.6 reports any warning (a checked item without a matching commit or artifact, a checked item whose file the issue added and then deleted, or a final-state check that could not run), it SHALL stop without closing and report why; follow-up mentions found by Step 3.5 SHALL be filed as issues per the IC_R011 default; a non-empty Residue read by Step 3.6 SHALL be recorded as residue without filing an issue; a document that the Step 6.3 doc-sync sweep finds stale SHALL NOT be committed and SHALL instead be listed in the closing summary under `### Doc-sync 檢查`; the Step 6.5 distribution sync SHALL be a question of the run (capability `run-questions`) that needs the person's consent: without it the sync SHALL be skipped and the command to run listed in the report. Without the directive these defaults SHALL NOT apply: the capability `idd-close-conditions` decides whether `/idd-close` closes without asking.

#### Scenario: Semantic check warns during an orchestrated close

- **GIVEN** `/idd-close` runs with the orchestrated directive
- **AND** Step 1.6 finds a checked Strategy item with no matching commit
- **WHEN** the close would proceed
- **THEN** `/idd-close` does not close the issue, and `idd-all` reports that the PR was merged but the issue was left open, with the Step 1.6 warning and the command `/idd-close #<N>`

#### Scenario: Semantic check finds a file the issue deleted again during an orchestrated close

- **GIVEN** `/idd-close` runs with the orchestrated directive
- **AND** Step 1.6 finds a checked item naming a file that a commit of the issue added and a later commit of the issue deleted
- **WHEN** the close would proceed
- **THEN** `/idd-close` does not close the issue, and `idd-all` reports that the PR was merged but the issue was left open, with the Step 1.6 warning and the command `/idd-close #<N>`

#### Scenario: A distribution sync nobody agreed to is skipped

- **GIVEN** `/idd-close` runs with the orchestrated directive
- **AND** Step 6.5 detects a plugin distribution
- **WHEN** Step 6.5 asked and nobody answered
- **THEN** no distribution command is executed, and the run report lists the command that would have run

#### Scenario: A manual close of an issue with an open condition

- **GIVEN** a condition of `idd-close-conditions` does not hold
- **WHEN** a user runs `/idd-close #<N>` without the orchestrated directive and says to go on
- **THEN** every existing question in `/idd-close` is asked as before

##### Example: the Step 1.6 row of the orchestrated close table

- **GIVEN** the table of stops under `## Orchestrated close` in `skills/idd-close/SKILL.md`
- **WHEN** the `close-semantic-final-state` suite reads the row for Step 1.6
- **THEN** the row names a checked item whose artifact the issue deleted and a final-state check that could not run, and its default is to stop without closing
