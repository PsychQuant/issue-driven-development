## MODIFIED Requirements

### Requirement: Composable verification profiles selectable at the skill layer

`idd-verify` SHALL accept a `--profile <name>` flag selecting a verification profile — a four-tuple of lens set, devil's-advocate focus, default input source, and freshness mechanism — with built-in profiles `code` (default), `prose`, and `academic` defined in `references/verify-profiles.md` as the single source of truth. When `--profile` is absent or `code`, the four lenses `requirements`, `logic`, `security` and `regression` with their texts, the input auto-detection and the git diff-freshness gate SHALL be as they are without profiles; the spec context of the requirement "Reviewers check behaviour against the specs" is added to them. An unknown profile name (neither built-in nor config-defined) SHALL abort with the list of available profiles rather than silently falling back. Repo-local custom profiles MAY be registered under the `verify_profiles` config field; a custom profile whose name collides with a built-in SHALL be ignored with a warning (built-in wins).

#### Scenario: default invocation is unchanged

- **WHEN** `idd-verify #42` runs with no `--profile` flag
- **THEN** the ensemble uses the existing requirements/logic/security/regression lenses and git input auto-detection, as without profiles
- **AND** the reviewers also get the spec context

##### Example: the lenses of the default profile

| What is asked for | What is given |
| --- | --- |
| the prompts of the lenses, with no profile named | one for each of `requirements`, `logic`, `security` and `regression`, with the task of that seat and no task of another |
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
