## MODIFIED Requirements

### Requirement: Composable verification profiles selectable at the skill layer

`idd-verify` SHALL accept a `--profile <name>` flag selecting a verification profile — a four-tuple of lens set, devil's-advocate focus, default input source, and freshness mechanism — with built-in profiles `code` (default), `prose`, and `academic` defined in `references/verify-profiles.md` as the single source of truth. When `--profile` is absent, the profile SHALL be `code`. Under `code` the lenses SHALL be `requirements`, `logic`, `security` and `regression`, and the task of each SHALL be the one `TASKS` in `scripts/lib/reviewrules.py` holds for it on the manual fan-out, and the one the skill's `customLenses` hold for it on the Workflow engine; without an input option the input SHALL be detected from git; and a review of commits SHALL have the freshness gate of the requirement "The diff-freshness gate reads the reviewed source again". The spec context of the requirement "Reviewers check behaviour against the specs" is given to them in addition. An unknown profile name (neither built-in nor config-defined) SHALL abort with the list of available profiles rather than silently falling back. Repo-local custom profiles MAY be registered under the `verify_profiles` config field; a custom profile whose name collides with a built-in SHALL be ignored with a warning (built-in wins).

#### Scenario: default invocation is unchanged

- **WHEN** `idd-verify #42` runs with no `--profile` flag
- **THEN** the ensemble uses the requirements/logic/security/regression lenses with their tasks and detects the input from git
- **AND** the reviewers also get the spec context

##### Example: the lenses of the default profile

| What is asked for | What is given |
| --- | --- |
| the prompts of the lenses, with no profile named | one for each of `requirements`, `logic`, `security` and `regression`, with the whole task `TASKS` holds for that seat and no line of the task of another seat |
| under `code`, the prompt of a name that is none of the five seats (the four and `devils-advocate`) | exit 64 |

#### Scenario: prose profile verifies a document without a git worktree

- **WHEN** `idd-verify #42 --profile prose --file report.md` runs in a non-git directory
- **THEN** the ensemble runs the prose lens set (factual-accuracy-vs-source, format compliance, PII/PHI leak, citation support) against the file content, and the master comment posts to the config-resolved repo's issue

#### Scenario: unknown profile fails loud

- **WHEN** `idd-verify #42 --profile porse` runs and no such profile exists
- **THEN** the skill aborts listing available profiles; no ensemble is dispatched

#### Scenario: custom profile cannot shadow a built-in

- **GIVEN** config `verify_profiles` defines a profile named `code`
- **WHEN** `idd-verify #42` resolves profiles
- **THEN** the built-in `code` profile wins and a warning names the ignored config entry
