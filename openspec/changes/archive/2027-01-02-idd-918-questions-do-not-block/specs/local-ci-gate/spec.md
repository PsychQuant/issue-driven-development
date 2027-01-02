## MODIFIED Requirements

### Requirement: idd-all stops at the gate unless it passes

`idd-all` SHALL run the gate after verify and before opening a PR or finishing, and SHALL post the record to the PR or issue through `gh-egress.sh`. It SHALL continue only on exit 0, or on exit 10 by following remote CI. On exit 3, a run SHALL ask for the command (capability `run-questions`), may list candidates found in the repository without running them, and SHALL write the config only after the person gave the command; without an answer it SHALL stop and report. On exit 1, 2 or 4 it SHALL stop and report.

#### Scenario: A run without a command

- **WHEN** `idd-all` receives exit 3, asks, and nobody answers
- **THEN** it stops, reports how to set `ci.command`, and writes no config

### Requirement: idd-all checks the gate's configuration before it implements

`idd-all` SHALL ask the gate's `status`, through `scripts/ci-preflight.sh`, at two places, and SHALL NOT run the command at either.

At Step 0.65 (after the mode is resolved, once per run; in rest mode once for the whole run) the answer is a notice and SHALL NOT stop the run: with no command on a local machine the run SHALL print the question for the command at once, without waiting, and SHALL say that code work will stop before Phase 3 without one; with a gate error it SHALL tell the user at once. `idd-all` calls the script with `--interaction unattended` on both paths (#918); a caller that holds a person's answer open may still pass `attended`.

At Phase 2.9 (code work only, after the diagnosis has routed the issue to Phase 3a, 3p (`/idd-plan`, which goes on to the implementation by itself) or 3b and before anything is implemented; an issue of type meeting does not pass it) the rows are a closed list, the ones Phase 4.5 applies to the same exit codes:

| Gate status | Session | Interaction | `ci-preflight.sh --stage implement` exits | idd-all |
| ----------- | ------- | ----------- | ----------------------------------------- | ------- |
| configured (0) or remote (10) | any | any | 0 | goes on to Phase 3 |
| not configured (3) | cloud | any | 0 | goes on to Phase 3; remote CI decides |
| not configured (3) | local | attended | 3 | asks for the command, writes the config only after confirmation, asks the gate again; without a command it stops and reports |
| not configured (3) | local | unattended | 3 | waits for the question of Step 0.65; with the command it writes the config and asks the gate again; without an answer it stops, writes no config, implements nothing, runs no verify round, and reports how to set `ci.command` or `ci.mode` |
| error (4, or a code outside the list) | any | any | 4 | stops and reports the gate's message |

A missing or unknown `--stage`, `--interaction` or `--cwd` SHALL exit 2 without a routing line and SHALL NOT be read as "go on".

A run state that is too old (requirement "Clean verify leads to merge and close" of `idd-pr-hitl-modes`) still requires a new verify report even when the head and the merge base are unchanged; `references/close-stage-rerun.md` documents why.

#### Scenario: Unattended run on a repository without a command

- **WHEN** `idd-all` on a local machine reaches Phase 2.9 for a code issue, no `ci.command` is set, and nobody answers the question
- **THEN** it stops before Phase 3, nothing is implemented, no verify round runs, no config is written, and the report says how to set `ci.command` or `ci.mode`

#### Scenario: A meeting issue is not stopped

- **WHEN** the issue's diagnosis says type meeting and no `ci.command` is set
- **THEN** Phase 2.9 is not run and the run proceeds as a meeting run does

##### Example: what ci-preflight.sh prints and exits with

| Stage | Gate status | Session | Interaction | Exit | The routing line says |
| ----- | ----------- | ------- | ----------- | ---- | --------------------- |
| start | configured | local | unattended | 0 | go on |
| start | remote | local | unattended | 0 | go on; remote CI decides |
| start | not configured | local | unattended | 0 | tell the user now; code work will stop before Phase 3 |
| start | not configured | local | attended | 0 | ask for the command now |
| start | not configured | cloud | unattended | 0 | go on; remote CI decides |
| start | error | local | unattended | 0 | the gate cannot run here; tell the user now |
| implement | configured | local | unattended | 0 | go on to Phase 3 |
| implement | not configured | local | unattended | 3 | stop, go to Phase 6; nothing was implemented or verified |
| implement | not configured | local | attended | 3 | ask for the command, then run the block again |
| implement | not configured | cloud | unattended | 0 | go on to Phase 3; remote CI decides |
| implement | error | local | attended | 4 | stop, go to Phase 6 |
| implement | configured | local | (empty) | 2 | no routing line |
