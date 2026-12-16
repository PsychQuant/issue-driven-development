## MODIFIED Requirements

### Requirement: PR path preserves v2.40.0 behavior

When the resolved path is `PR`, `idd-all` SHALL behave identically to v2.40.0 up to and including PR creation: enforce a feature branch off the default branch, pass an unattended hint to every sub-skill invocation when the interaction is `unattended` (on the PR path it is `attended` only in a Claude Code cloud session that a person attends), push the branch, and create a PR after verify PASS. `idd-all` SHALL be the one that pushes and opens the pull request: it SHALL call `idd-implement`, directly or through `idd-plan`, with `--pr-by-caller`, and `idd-implement` SHALL then neither push nor open one, so that no pull request exists before verify and `pr-check` have run. After the PR is created, the run SHALL continue under the requirement "Clean verify leads to merge and close"; callers such as `/loop` automation therefore observe the issue closed, not left open at verified, unless the run carries `--review`, stops at a guardrail, or stops because its intent was not confirmed or someone else became involved (requirements "The close stage merges only runs whose intent was confirmed" and "The close stage stops when someone else became involved").

#### Scenario: PR path enforces feature branch

- **GIVEN** resolved path is `PR`
- **AND** the working tree is on the default branch with no uncommitted changes
- **WHEN** Phase 0.5 completes
- **THEN** `idd-all` checks out a new branch named `idd/<N>-<slug>` per `references/pr-flow.md`

#### Scenario: PR path passes unattended hint

- **GIVEN** resolved interaction is `unattended`
- **WHEN** `idd-all` invokes any sub-skill via the `Skill` tool
- **THEN** the args string includes an `UNATTENDED MODE` directive instructing the sub-skill to suppress `AskUserQuestion` calls and converge in one round

#### Scenario: PR path opens PR after verify PASS

- **GIVEN** Phase 4 verify reports zero blocking findings
- **AND** resolved path is `PR`
- **WHEN** Phase 5 executes
- **THEN** `idd-all` runs `git push -u origin <branch>` and opens the pull request over REST (`POST repos/<owner>/<repo>/pulls`) with a body containing `Refs #<N>` and forbidding any `Closes` / `Fixes` / `Resolves` trailer

##### Example: the pull request is opened by idd-all after verify

- **GIVEN** a feature branch with commits and the Step 5.5 block of `idd-implement`
- **WHEN** it runs with `PR_BY_CALLER` filled in as `yes`, which the skill does when its arguments hold `--pr-by-caller`
- **THEN** it ends with 0, nothing is pushed and GitHub is not called; and `idd-all` and `idd-plan` name `--pr-by-caller` where they call `idd-implement`
