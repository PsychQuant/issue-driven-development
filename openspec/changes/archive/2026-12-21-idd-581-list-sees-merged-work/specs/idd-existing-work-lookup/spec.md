## ADDED Requirements

### Requirement: The helper can take the state and creation time of issues from a listing

`check-existing-work.sh` SHALL accept `--issues-file F` before the repository argument, where F is a JSON array of issue objects a caller has already listed. For an issue number whose entry in F carries both a state (`OPEN` or `CLOSED`, any letter case) and a creation time (`createdAt`), the helper SHALL use those two values and SHALL NOT read the issue again; any other number SHALL be read as without the flag. With the flag the issue numbers MAY be left out: the helper SHALL then answer for every entry of F whose state is `OPEN`, and when F holds none it SHALL print an answer without issues, exit 0 and fetch no PR list. A file that cannot be read, is not JSON, or is not an array of objects SHALL be a usage error (exit 2). The matching, the evidence kinds and the verdicts SHALL be the same with and without the flag.

#### Scenario: A listing of twenty open issues

- **WHEN** a caller that has already fetched twenty open issues with their creation times calls the helper once with `--issues-file` and no issue number
- **THEN** the helper SHALL fetch the open PR list and the merged PR list once each
- **AND** it SHALL NOT read any of the twenty issues again

##### Example: issue metadata from a listing gives the same answer without a read per issue

The file lists #12 and #14 as OPEN with a creation time, #16 as CLOSED, and #17 as OPEN without a creation time. A merged PR has the line `Closes #12`.

| Call | Issues in the answer | Issues read one by one |
| --- | --- | --- |
| `--issues-file F`, no number | 12, 14, 17 | 17 |
| `--issues-file F 12 18` | 12, 18 | 18 |
| no flag, `12 14 17` | 12, 14, 17 | 12, 14, 17 |
| `--issues-file` of a file that only lists a CLOSED issue, no number | none, exit 0, no PR list fetched | none |

- **GIVEN** the file and the PR of the text above
- **WHEN** the helper is called as in the first and as in the third row
- **THEN** both answers hold the same verdict and evidence for 12, 14 and 17, and #12 has the merged PR as E3

### Requirement: idd-list SHALL show an open issue that a merged PR already declares

`idd-list` SHALL ask the helper, in one call for the whole listing with `--skip-branches` and `--issues-file`, about the open issues it lists, and SHALL NOT match merged PRs with a pattern of its own. `scripts/pr-ref-index.py` SHALL copy the answer into its output: `merged` names, for each open issue, the merged PRs that are E3 evidence not excused by a later reopen, and `merged_lookup` carries a status and the issues the helper could not answer for. The status SHALL be one of `ok`, `not-run` (no answer was handed over), `unreadable` (the answer is missing, empty or not the helper's JSON) and `not-applicable` (a listing of closed issues); an open issue the answer leaves out SHALL count as unknown, never as clear. A listing of closed issues SHALL NOT call the helper.

What the listing shows is a closed list of three rows:

- An issue in `merged` whose group is actionable or undiagnosed, whose phase is not `tracking` and which no open PR declares SHALL be listed under the actionable group with the next step `/idd-close #N` and the note `already merged in PR #P`; it SHALL NOT be offered a diagnose or implement command.
- Any other issue in `merged` SHALL keep its row as it is, with the note `already merged in PR #P` added and no further command.
- When the lookup is incomplete (`merged_lookup.unknown` is not empty, or the status is `not-run` or `unreadable`) the suggestions SHALL stay as they are and the footer SHALL print the reason.

#### Scenario: The work of an open issue was merged

- **GIVEN** an open issue 12 without a Diagnosis, and a merged PR 30 with the line `Closes #12`
- **WHEN** `/idd-list` lists issue 12
- **THEN** its next step SHALL be `/idd-close #12` with the note `already merged in PR #30`
- **AND** it SHALL NOT be `/idd-diagnose #12`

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
