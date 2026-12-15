## Problem

With GIT_CONFIG in the environment, git config reads and writes the file it names, not the configuration of the repository it runs in. The two helpers of a rest run give it to no process they start (#667), but the other steps of an issue's pipeline (the commits, the git config reads and writes of the model and the sub-skills) run in the session's environment and inherit it.

## Root Cause

rest-queue.py start refuses the six variables that name a repository location; GIT_CONFIG, which has the same effect for git config, is not among them.

## Proposed Solution

start refuses to begin a run while GIT_CONFIG is set: exit code 3, a reason line that names the variable and says what it does, and no run state. The maintainer chose this on 2026-12-09 over listing it as something a rest run does not guard against. The second kind of the closed list of six now names it; a GIT_CONFIG set after start is not guarded, as for the other variables.

## Non-Goals

- A run that names its issue does not go through start and is not changed.
- GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM and GIT_CONFIG_COUNT: they do not move the file git config uses for a repository.

## Success Criteria

- start with GIT_CONFIG set exits 3, names it and writes no run state; next with GIT_CONFIG set after start still leaves the named file as it was.

## Impact

- Affected specs: idd-all-rest
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py
  - Modified: plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/spawn-audit/sitecustomize.py
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
