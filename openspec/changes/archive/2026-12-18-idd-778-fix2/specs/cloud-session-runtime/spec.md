## MODIFIED Requirements

### Requirement: Every text a cloud run posts passes a privacy check that needs no installation

Before a text is posted in a cloud session, the agent SHALL read it sentence by sentence. `gh-egress.sh` SHALL itself run `idd_cloud_privacy_scan` of `scripts/lib/cloud-session.sh`, one `grep` line that needs nothing installed, on the exact title, body and every other text value it would send (labels, assignees, milestone), and SHALL refuse with exit 16 when it prints a line, in a public and in a private repository alike, for every verb, `check` included; a sub-skill's post goes through the same wrapper. In an attended session a line that is not a credential SHALL pass only when `--shown` names `idd_cloud_shown_sum` of exactly what is sent; a credential SHALL never pass, and an unattended session SHALL refuse every line. A grep that cannot run (exit 2) or a file that cannot be read SHALL be an error of the scan (exit 2 of the helpers), never clean and never released by `--shown`: gh-egress SHALL refuse it with exit 12. A text known to come from a private conversation, a private repository or another person's own words SHALL be a doubt (row 2 of the show-first list); no output SHALL NOT by itself mean that the text is clean. A token, a password or a private key SHALL NOT be posted, committed or pushed, whatever the answer. The helper's own pattern SHALL NOT match its own source line. Outside a cloud session the wrapper SHALL NOT run this scan.

#### Scenario: a text holds a local path

- **WHEN** a text holds an absolute path below `/Users/` or `/home/`
- **THEN** the scan prints it, and the text is a doubt

##### Example: what the mechanical privacy line prints

| Text holds | Printed |
| --- | --- |
| a home path on macOS or Linux, or a temporary folder | yes |
| a GitHub token, an API key or a bearer value | yes |
| a URL with a user name and a password | yes |
| an email address | yes |
| the placeholder `/Users/<name>/` | no |
| a path inside the repository, an issue number, an ordinary URL | no |
| a file that cannot be read | yes (a doubt) |

##### Example: a failed scan is an error that no approval releases

| Case | Result |
| --- | --- |
| grep exits 2 (a pattern it cannot use) | an error of the scan (2), not a hit (1) |
| a file that cannot be read | an error of the scan (2) |
| the secret scan on a token | printed |
| the secret scan on an email address | not printed |

##### Example: what gh-egress sends in a cloud session

| Session | Hold | Text | `--shown` | Exit |
| --- | --- | --- | --- | --- |
| cloud | none | plain words | — | 0 |
| cloud | none | a token, an email address, a home path in a body file, a temporary path in a title | — | 16, nothing sent |
| cloud | none | a token, with `check` | — | 16 |
| cloud | none | a label that is an email address | — | 16 |
| cloud, unattended | none | an email address | its digest | 16 |
| cloud, attended | none | an email address | none | 16 |
| cloud, attended | none | an email address | its digest | 0 |
| cloud, attended | none | a token | its digest | 16, nothing sent |
| local | none | an email address | — | 0 |
| cloud, unattended | show-first | any | — | 17, names the reason |
| cloud, attended | show-first | any | none, or the sha256 of another text | 17 |
| cloud, attended | show-first | a body file, no title | `idd_cloud_shown_sum` of an empty title and its exact bytes | 0 |
| cloud, attended | show-first | a title and a body file | the sha256 of the body alone | 17: the title is part of what is sent |
| cloud, attended | show-first | a title and a body file | `idd_cloud_shown_sum` of the title and the body | 0 |
| cloud, attended | show-first | a title, a body file and a label | `idd_cloud_shown_sum` of the title and the body only | 17 |
| cloud, attended | security | a Verify report | its sha256 | 17, nothing sent |
| cloud, attended | a file that cannot be read | any | — | 17 |
| local | security | plain words | — | 0 |

## ADDED Requirements

### Requirement: The publish gate releases nothing it could not check, and nothing unattended

In a cloud session `scripts/publish-gate.sh` SHALL stop (exit 2) when `--sha` is not the present tip of `refs/heads/BRANCH`, or the branch is not there, and SHALL still push the frozen commit as `SHA:refs/heads/BRANCH`. An error of the commit check (`doubt: error:`: a temporary directory or file that cannot be made, a git log that fails, also one a later command of a pipe would have hidden, a grep that exits 2) or of the scan of the pull request text SHALL stop it (exit 2), whatever is approved. In an unattended session `--person-approved` and `--shown` SHALL count for nothing, in the gate and in `keep-commits.sh`: what needs an approval stops there. A credential found in the commits or in the pull request text SHALL write the session's `security` hold as well as the branch's withheld record. `keep-commits.sh --security yes` SHALL write the `security` hold first, before it looks at the branch, the withheld record, an approval or whether anything is ahead of origin. Phase 5 SHALL stop on any exit of `keep-commits.sh --check` but 0, locally too.

#### Scenario: an approval in an unattended session

- **WHEN** the gate runs unattended with `--person-approved` naming the tip of a branch whose commits hold a home path
- **THEN** it exits 3 and nothing is pushed

##### Example: the frozen commit is the branch's tip

| State | Result |
| --- | --- |
| `--sha` is the tip | pushed as `SHA:refs/heads/BRANCH` |
| the branch moved past `--sha` | exit 2, nothing new pushed |
| the branch is not there | exit 2 |

##### Example: a credential the gate finds holds the session

| Where | Result |
| --- | --- |
| a token in a commit, approved | exit 3, the hold is `security` |
| a token in the pull request body | exit 3, the hold is `security` |

##### Example: nothing is approved in an unattended session

| Step | Result |
| --- | --- |
| the gate, a doubt in the text, `--shown` of it | exit 3 |
| the gate, a home path in a commit, an approval of the tip | exit 3, not pushed |
| `keep-commits.sh`, the same | exit 3, not pushed |

##### Example: a failed scan is an error that no approval releases (gate)

| Failure | Result |
| --- | --- |
| `git log --raw` fails, the tip approved | exit 2, `doubt: error:`, not pushed |
| the authors' `git log` fails | exit 2, not pushed |

##### Example: a security finding holds the session before anything else

| `keep-commits.sh --security yes` | Hold |
| --- | --- |
| the branch is already on origin at its tip | `security` (the step ends with exit 0) |
| the branch is not there | `security` |

##### Example: Phase 5 stops on any answer of the withheld check but 0

| `keep-commits.sh --check` exits | Phase 5 |
| --- | --- |
| 2 | stops: nothing pushed, no pull request |
