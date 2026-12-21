## ADDED Requirements

### Requirement: test_command takes the shared source check and not the gate's three further conditions

`plan` SHALL decide whether the work tree's own `.claude/.idd/local.json` may supply `test_command` by calling `scripts/lib/configsource.py`, the check `idd-ci-gate.sh` calls for `ci.command`, and SHALL NOT carry a copy of it. The CI gate applies three further conditions. `plan` SHALL NOT apply them; the three, and why each is the gate's alone, are a closed list:

1. **A filter or an include in the clone's own git config.** The gate refuses it because the gate checks a commit out, and a filter would run during that checkout. `plan` checks nothing out and runs nothing.
2. **The ordinary `<root>/.git` shape.** The gate refuses a symlinked `.git`, `--separate-git-dir` and worktrees of a bare repository because it adds a worktree to that repository and its verdict lets a merge go on. `plan` prints a command for the session to run in the directory it is already in.
3. **A linked worktree reads the main work tree's config.** The gate does so because it runs the command in a checkout of its own, so one config speaks for every worktree. `plan` composes for the work tree that holds `--cwd`; the config at the top of that work tree is the one that applies to it, and a `test_command` in any other file is refused (exit 6) as before.

#### Scenario: A filter in the clone's git config

- **GIVEN** a repository whose own untracked config sets `ci.command` and `project_tests.test_command`, and whose git config sets `filter.x.smudge`
- **WHEN** the gate's `status` and `plan` run there
- **THEN** the gate exits 4 and `plan` exits 0 with the configured command

##### Example: the gate's further conditions and test_command

| Working copy | `idd-ci-gate.sh status` | `project-test.py plan` |
| ------------ | ----------------------- | ---------------------- |
| the clone's git config sets `filter.x.smudge` | exit 4 | exit 0, the configured `test_command` |
| made with `--separate-git-dir` | exit 4 | exit 0, the configured `test_command` |
| a linked worktree with a config of its own; the main work tree has another | exit 0, from the main work tree's config | exit 0, the `test_command` of the linked worktree's own config |
| a linked worktree without a config of its own | exit 0, from the main work tree's config | the main work tree's `test_command` is not taken |
