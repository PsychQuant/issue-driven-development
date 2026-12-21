## MODIFIED Requirements

### Requirement: One helper SHALL answer whether work already exists for an issue

A script `scripts/check-existing-work.sh <owner/repo> <issue-number>...` SHALL return, for every issue number given, a verdict and the list of evidence it found, as JSON on stdout. It SHALL fetch the open PRs, the merged PRs and the remote branches once for the whole call and match every issue on the client side. It SHALL be the only implementation of this matching: no calling skill SHALL carry its own matcher for "which PR addresses issue N". The exit status SHALL be 0 whenever a result was produced, including a result whose verdict is `unknown`, 1 when no result could be produced at all, and 2 for a usage error.

The rule for whether a text references `#N` has two layers, mentioned and declared, and SHALL have one definition: the module `scripts/lib/issuerefs.py`. The helper SHALL import it and SHALL NOT define the pattern itself. When the module cannot be loaded the helper SHALL exit 1 with nothing on stdout and name the module on stderr, so that its callers read the result as `unknown`.

#### Scenario: Several issues in one call

- **WHEN** the helper is called with three issue numbers
- **THEN** the PR lists and the branch list SHALL be fetched once, not once per issue
- **AND** the JSON SHALL contain one entry per issue number

#### Scenario: A caller needs the matching rule

- **WHEN** a skill other than the helper needs to know which PR addresses an issue
- **THEN** it SHALL call the helper and SHALL NOT embed its own pattern

#### Scenario: The module is missing

- **WHEN** the helper runs and `scripts/lib/issuerefs.py` cannot be loaded
- **THEN** it SHALL exit 1, print nothing on stdout and name `issuerefs.py` on stderr

## ADDED Requirements

### Requirement: The idd-list index SHALL use the same matching rule

`scripts/pr-ref-index.py`, which builds the issue→PR index of `idd-list` Step 3.5 from the open PRs fetched once, SHALL import `scripts/lib/issuerefs.py` and SHALL NOT define a `#N` pattern of its own; neither SHALL `skills/idd-list/SKILL.md`. What the index does with a reference is a closed list, and only these three:

- **Declared** (a line outside a fenced block starts with `Refs`, `Closes`, `Fixes` or `Resolves` and holds `#N`): the PR covers the issue. Only a declared issue of the listed state SHALL get an entry in `issue_to_prs`, and only declared issues SHALL count as members of a cluster.
- **Mentioned only**: the PR SHALL NOT appear under the issue and SHALL NOT make or widen a cluster. Such pairs SHALL be reported in `mentions`, and `idd-list` SHALL print one footer line `N mention-only refs not shown` when N, the number of such pairs whose issue is in the current view, is greater than 0.
- **The PR was created before the issue**: neither of the two; the issue SHALL be named in `dropped.pr_older_than_issue`.

`idd-list` Step 2 SHALL fetch each issue's creation time for that comparison. When one of the two creation times is missing the comparison SHALL NOT be applied to that pair, the pair SHALL be counted in `time_check_skipped`, and stderr SHALL say so.

#### Scenario: A PR that only mentions an issue

- **GIVEN** an open PR whose body has the line `Refs #42` and, in another paragraph, `Follow-ups recorded, not changed: #43, #44`
- **WHEN** the index is built for a listing that holds 42, 43 and 44
- **THEN** only 42 SHALL have that PR in `issue_to_prs`
- **AND** the PR SHALL NOT be a cluster

#### Scenario: A cross-repository reference

- **GIVEN** an open PR whose body is `Fixes codex-pro#7 upstream`
- **WHEN** the index is built for a listing that holds 7
- **THEN** 7 SHALL have no entry in `issue_to_prs` and none in `mentions`

##### Example: the index and the helper split the same PR bodies the same way

Every issue is OPEN and was created at 2026-10-01; every PR is open and was created later unless the row says otherwise.

| PR body | in `issue_to_prs` (helper: E1) | in `mentions` (helper: E2) |
| --- | --- | --- |
| `Fixes codex-pro#7 upstream` | none | none |
| `see PsychQuant/foo#12` | none | none |
| `Refs #42`, then a paragraph `Follow-ups recorded, not changed: #43, #44` | 42 | 43, 44 |
| `Refs #45`, then a `~~~` block holding `Refs #46` | 45 | 46 |
| `refs #51`, `CLOSES #52`, `Fixes: #53`, `  Resolves #54`, one per line | 51, 52, 53, 54 (one cluster) | none |
| `- Closes #61` | none | 61 |
| `Refs #60`, PR created 2026-09-01 | none (`dropped.pr_older_than_issue` holds 60) | none |

- **GIVEN** the PR bodies of the table
- **WHEN** `pr-ref-index.py` and `check-existing-work.sh --skip-branches` both read them
- **THEN** for every issue the PRs in `issue_to_prs` equal the helper's E1 evidence and the PRs in `mentions` equal its E2 evidence
