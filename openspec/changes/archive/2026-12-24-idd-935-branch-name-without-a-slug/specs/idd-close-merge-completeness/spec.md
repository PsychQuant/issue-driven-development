## MODIFIED Requirements

### Requirement: Step 1.55 tells a failed lookup from an absent pull request

`idd-close` Step 1.55 SHALL look up the merged pull requests whose body mentions the issue (`#N` not preceded by a repository-reference character and not followed by a digit, created at or after the issue) and hand the head commit of the pull request to `scripts/check-merge-completeness.sh`. The step SHALL read the issue's creation time itself. The lookup has only these three results, and no fourth SHALL be inferred from similarity:

| result | when | what the step prints |
| --- | --- | --- |
| found | at least one merged pull request matches | nothing of its own; the helper's result decides |
| none | the list was read and no pull request matches, and no local `idd/<N>` or `idd/<N>-*` branch exists | one `note: Step 1.55 skipped — no merged PR / feature branch for #N …` line |
| failed | the issue's creation time cannot be read, `gh pr list` fails, or its output is not JSON the filter can read | one `note: Step 1.55 could not look up the merged pull requests for #N …; close continues` line, and never the `no merged PR` line |

A failed lookup SHALL NOT stop the close. When no pull request matches or the lookup failed, and there are local `idd/<N>` or `idd/<N>-*` branches, every one of them SHALL be checked, not only the first: `idd/<N>` sorts first, and `idd-worktree.sh` makes an empty one when gh is not available. The step SHALL name them when there are several, and SHALL name the branch whose commits did not land. The bash block of the step SHALL be marked in the skill and SHALL be executed as written by a suite, under bash and zsh.

#### Scenario: a merged pull request exists

- **WHEN** one merged pull request's body has `Refs #353` and it was created after issue 353
- **THEN** `check-merge-completeness.sh` is called with that pull request's head commit, and the step does not say that there is no merged pull request

#### Scenario: gh fails

- **WHEN** `gh pr list` exits with an error
- **THEN** the step prints the could-not-look-up line, does not print the `no merged PR` line, and the close continues

##### Example: the three results of the lookup

| what gh returns for issue 353 | helper called | line printed |
| --- | --- | --- |
| one merged pull request, body `Refs #353`, created after the issue | yes, with its head commit | none of the two notes |
| one merged pull request, body `see other/repo#353 and #3530` | no | `no merged PR / feature branch` |
| one merged pull request, body `Refs #353`, created before the issue | no | `no merged PR / feature branch` |
| an empty list | no | `no merged PR / feature branch` |
| `gh pr list` exits 1 | no | `could not look up the merged pull requests for #353` |
| text that is not JSON | no | `could not look up the merged pull requests for #353` |
| the issue's creation time cannot be read | no | `could not look up the merged pull requests for #353` |

#### Scenario: the local branch has no slug

- **GIVEN** no merged pull request mentions issue 778, and the clone has a local branch `idd/778` (its title has no ASCII letter or digit) and one of another issue, `idd/7780-z`
- **WHEN** the step runs for 778
- **THEN** `check-merge-completeness.sh` is called with the branch `idd/778`, and the step does not say that there is no feature branch

#### Scenario: an empty local branch beside one with work

- **GIVEN** no merged pull request mentions issue 778, and the clone has `idd/778` without a commit of its own and `idd/778-z` with a commit that never landed
- **WHEN** the step runs for 778
- **THEN** both are checked, and the step reports the commit of `idd/778-z` as not landed
