## MODIFIED Requirements

### Requirement: idd-list SHALL show an open issue that a merged PR already declares

`idd-list` SHALL ask the helper, in one call for the whole listing with `--skip-branches` and `--issues-file`, about the open issues it lists, and SHALL NOT match merged PRs with a pattern of its own. `scripts/pr-ref-index.py` SHALL copy the answer into its output: `merged` names, for each open issue, the merged PRs that are E3 evidence not excused by a later reopen, and `merged_lookup` carries a status and the issues the helper could not answer for. The status SHALL be one of `ok`, `not-run` (no answer was handed over), `unreadable` (the answer is missing, empty or not the helper's JSON) and `not-applicable` (a listing of closed issues); an open issue the answer leaves out SHALL count as unknown, never as clear. Whether the merged PRs were read is its own question: when the helper's errors name the merged PR list (it failed, or reached its limit where that matters), every open issue without a merged declaring PR SHALL count as unknown, also one whose verdict an open PR settled at `blocked`. A listing of closed issues SHALL NOT call the helper.

What the listing shows is a closed list of three rows:

- An issue in `merged` whose group is actionable or undiagnosed, whose phase is not `tracking` and which no open PR declares SHALL be listed under the actionable group with the next step `/idd-close #N` and the note `already merged in PR #P`; it SHALL NOT be offered a diagnose or implement command.
- Any other issue in `merged` SHALL keep its row as it is, with the note `already merged in PR #P` added and no further command.
- When the lookup is incomplete (`merged_lookup.unknown` is not empty, or the status is `not-run` or `unreadable`) the suggestions SHALL stay as they are and the footer SHALL print the reason.

#### Scenario: The work of an open issue was merged

- **GIVEN** an open issue 12 without a Diagnosis, and a merged PR 30 with the line `Closes #12`
- **WHEN** `/idd-list` lists issue 12
- **THEN** its next step SHALL be `/idd-close #12` with the note `already merged in PR #30`
- **AND** it SHALL NOT be `/idd-diagnose #12`

#### Scenario: The merged PR list failed and an open PR declares the issue

- **GIVEN** an open PR declares issue 15, so the helper answers `blocked` for it, and the merged PR list failed
- **WHEN** `/idd-list` lists issue 15
- **THEN** the footer SHALL name issue 15 among the issues whose merged-PR lookup is incomplete

#### Scenario: The merged PR list could not be read

- **GIVEN** the helper answers `unknown` for issue 12 because the merged PR list failed
- **WHEN** `/idd-list` lists issue 12
- **THEN** the suggestion for 12 SHALL be the one it gets without the lookup
- **AND** the footer SHALL name issue 12 and the reason

##### Example: the listing names the merged PR the helper names

Issues 12 to 15 are OPEN. Merged PRs: 30 `Closes #12`; 31 `Refs #13`, and #13 was reopened after it merged; 33 `Fixes #15`; 34 mentions #14 in a sentence. Open PR 32 has `Refs #15`.

| Issue | `merged` | The helper asked directly (`/idd-all`) |
| --- | --- | --- |
| 12 | PR 30 | E3 PR 30, verdict `blocked` |
| 13 | none | E3 PR 31, excused |
| 14 | none | no E3 |
| 15 | PR 33 (and its row keeps open PR 32) | E3 PR 33 |

- **GIVEN** the issues and PRs of the text above
- **WHEN** the Step 3.5 block of the skill runs, and the helper is called with the four numbers as arguments
- **THEN** for every issue the PRs in `merged` equal the helper's E3 evidence that is not excused
