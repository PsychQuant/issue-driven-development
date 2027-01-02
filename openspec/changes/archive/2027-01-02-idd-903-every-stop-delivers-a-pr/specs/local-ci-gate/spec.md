## MODIFIED Requirements

### Requirement: idd-all stops at the gate unless it passes

`idd-all` SHALL run the gate after verify and before opening a PR or finishing, and SHALL post the record to the PR or issue through `gh-egress.sh`. It SHALL continue only on exit 0, or on exit 10 by following remote CI. On exit 3, a run SHALL ask for the command (capability `run-questions`), may list candidates found in the repository without running them, and SHALL write the config only after the person gave the command; without an answer it SHALL stop and report. On exit 1, 2 or 4 it SHALL stop and report. A run on the PR path that stops here SHALL leave a draft pull request with its receipt (capability `idd-run-receipt`, #903); it is not one to merge.

#### Scenario: A run without a command

- **WHEN** `idd-all` receives exit 3, asks, and nobody answers
- **THEN** it stops, reports how to set `ci.command`, and writes no config


<!-- @trace
source: idd-local-ci-gate
updated: 2026-11-02
code:
  - CLAUDE.md
-->

---
