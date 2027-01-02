## MODIFIED Requirements

### Requirement: A cloud session keeps one hold that the places of egress read

A cloud session SHALL keep one hold, a file at `$IDD_CLOUD_HOLD` or else `$HOME/.claude/.idd/cloud-hold`, of kind `show-first` or `security`, which `gh-egress.sh` and `scripts/publish-gate.sh` SHALL read before anything leaves. `/idd-all` SHALL write a `show-first` hold when a condition of the show-first list holds (Step 0.5 `cloud-start` writes it for row 3). A `show-first` hold SHALL say how long it counts (#995): `run`, for the whole session, for rows 1 and 7; `issue`, for the issue it was written for, with its number, for rows 2 to 6. A hold that names no scope, or none that can be read, SHALL count for the whole session, a hold for the whole session SHALL NOT be narrowed to an issue by a later one, one that names no issue SHALL NOT be given a number by a later one, and a `security` hold always counts for the whole session. `cloud-start` SHALL clear only a hold that names another issue than the one that begins; one for the whole session, one of the issue itself, and one that names no issue SHALL stay until the person clears it, and the run SHALL print its reason. A security finding SHALL write a `security` hold (`keep-commits.sh --security yes`, and `idd-verify` before it posts its report in a cloud session); then nothing of the session SHALL be posted or pushed, the Verify report included, and no flag SHALL release it; it SHALL be cleared only when the person says so. A `security` hold SHALL NOT be lowered to `show-first`, and a file that cannot be read SHALL count as `security`. What a person saw SHALL be named by one digest, `idd_cloud_shown_sum` of `scripts/lib/cloud-session.sh`: the sha256 of the sent texts joined by one NUL each, in a fixed order (gh-egress: the title, the exact body bytes, then every other text value in argument order; the publish gate: the title, then the body); a missing title is empty. Outside a cloud session the hold SHALL NOT be read.

#### Scenario: a security finding during verify

- **WHEN** a finding is a security vulnerability in a cloud session
- **THEN** the hold is `security`, and gh-egress refuses the Verify report

##### Example: the hold of a cloud session

| Step | Kind |
| --- | --- |
| no file | none |
| set show-first | show-first |
| set security, then show-first | security |
| clear without `security` | security (refused) |
| clear `security` | none |
| a file that holds something else | security |

##### Example: how long a hold counts

| The hold that is there | Step | The hold then |
| --- | --- | --- |
| show-first, `issue` with the number 7 | #8 begins | none |
| show-first, `issue` with the number 7 | #7 begins again | the same, and its reason is printed |
| show-first, `issue` without a number | another issue begins | the same |
| show-first, `run` | another issue begins | the same, and its reason is printed |
| show-first, no scope in the file | another issue begins | the same |
| security | another issue begins | the same |
| show-first, `issue` without a number | set show-first for #8 | show-first, `issue` without a number |
| show-first, `issue` | set show-first for the run | show-first, `run` |
| show-first, `run` | set show-first for an issue | the same, with the reason it had |
| show-first, `run` | the person clears it | none |

##### Example: a security finding holds every post of the session

| Step | Result |
| --- | --- |
| `keep-commits.sh --security yes` | the hold is `security` |
| then gh-egress posts a Verify report | exit 17, nothing posted |
