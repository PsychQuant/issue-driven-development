**GitHub-side tracker**: #421

## Why

The run log of `/idd-issue` multi-finding mode keeps each finding's quote verbatim, and it is committed to git by default for cross-machine continuity. When the source is a chat, a transcript or a letter, a quote is a third party's own words, and a commit puts them on the remote — which the privacy rule forbids even in a private repository. The skill said neither which rule wins nor how a run could follow the stricter one.

## What Changes

- The Stage 3 preview marks each row whose quote is not the invoking user's own words with `[third party]` (the model judges each row; the person can change it with `[Edit row N]`). The number of marked rows after confirmation is `THIRD_PARTY_FINDINGS`.
- Stage 4.5 runs `scripts/run-log-local.sh` first: any count other than exactly 0 (an unset or non-numeric count included) gives the decision `third-party-local`, which overrides every other decision (the env-var bypass and the unattended skip-commit included). The run log is written locally, never `git add`ed, and its path is added to `.git/info/exclude`.
- The run log format does not change; no side file; old committed run logs are not touched. The general gate for content entering a repository stays in #395.

## Non-Goals

- A locator form of the quote, a `quote_kind` field or a verbatim side file (the Diagnosis' option A): the maintainer chose the smaller option.
- The Stage 4 requirement that the unarchived `add-privacy-scrubbing-gate` change modifies (#433): this change does not touch it.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-issue-multi-finding-source`: the Stage 3 preview and the commit default of the run log.

## Impact

- Affected specs: `idd-issue-multi-finding-source`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/run-log-local.sh`
  - New: `plugins/issue-driven-dev/scripts/tests/multi-finding-third-party/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/usecase-routing.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
