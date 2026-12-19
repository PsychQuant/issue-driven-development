## ADDED Requirements

### Requirement: The gate says how to repair a tracked configuration

When `.claude/.idd/local.json` is tracked by git, the gate SHALL exit 4 as before, and its message SHALL say how to repair it and in which order: stop tracking the file, ignore it, bring that commit to the default branch, and only then set `ci.command`.

#### Scenario: a configuration an earlier version left tracked

- **WHEN** `idd-ci-gate.sh status` runs in a repository that tracks `.claude/.idd/local.json`
- **THEN** it exits 4 and the message names `git rm --cached .claude/.idd/local.json` and says that `ci.command` is set after the commit is on the default branch

##### Example: the message for a tracked configuration

- **GIVEN** a repository that tracks `.claude/.idd/local.json`, which sets `ci.command`
- **WHEN** `idd-ci-gate.sh status` runs
- **THEN** it exits 4, and stderr holds `git rm --cached .claude/.idd/local.json` and `Set ci.command only after that`
