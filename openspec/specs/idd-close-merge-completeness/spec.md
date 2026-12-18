# idd-close-merge-completeness Specification

## Purpose

How `idd-close` Step 1.55 finds the branch heads whose content must have landed in the default branch before an issue is closed, and what it says when it finds none or cannot look.

## Requirements

### Requirement: Step 1.55 tells a failed lookup from an absent pull request

`idd-close` Step 1.55 SHALL look up the merged pull requests whose body mentions the issue (`#N` not preceded by a repository-reference character and not followed by a digit, created at or after the issue) and hand the head commit of the pull request to `scripts/check-merge-completeness.sh`. The step SHALL read the issue's creation time itself. The lookup has only these three results, and no fourth SHALL be inferred from similarity:

| result | when | what the step prints |
| --- | --- | --- |
| found | at least one merged pull request matches | nothing of its own; the helper's result decides |
| none | the list was read and no pull request matches, and no local `idd/<N>-*` branch exists | one `note: Step 1.55 skipped — no merged PR / feature branch for #N …` line |
| failed | the issue's creation time cannot be read, `gh pr list` fails, or its output is not JSON the filter can read | one `note: Step 1.55 could not look up the merged pull requests for #N …; close continues` line, and never the `no merged PR` line |

A failed lookup SHALL NOT stop the close. When the lookup failed and a local `idd/<N>-*` branch exists, that branch SHALL still be checked. The bash block of the step SHALL be marked in the skill and SHALL be executed as written by a suite, under bash and zsh.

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

<!-- @trace
source: idd-375-merge-lookup-runs
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh
-->

---
### Requirement: Step 1.55 checks every merged pull request that mentions the issue

When more than one merged pull request matches the lookup, `idd-close` Step 1.55 SHALL hand the head commit of every one of them to `scripts/check-merge-completeness.sh`. It SHALL NOT check the first one only, and it SHALL NOT pick one by its branch name or by a `Refs #N` line. With more than one candidate the step SHALL print one line that gives their number and names each pull request. Each warning about commits that did not land, and each could-not-verify note, SHALL name the pull request (or say that it is the local branch) it is about. Commits that did not land on any one candidate SHALL lead to the same question as before (an orchestrated close stops). A head that is not a commit id SHALL NOT be handed to git; the lookup then counts as failed.

#### Scenario: the first candidate is another issue's pull request

- **WHEN** two merged pull requests mention issue 777, the first only in a sentence and with a head that landed, the second with `Refs #777` and a head commit that never reached the default branch
- **THEN** the helper runs for both heads, and the warning names the second pull request

##### Example: every candidate is checked

| candidates for the issue, in the order gh returns them | helper runs | reported |
| --- | --- | --- |
| #520 (mention only, head landed), #530 (`Refs #777`, head has a commit that never landed) | 2 | one count line naming `#520 #530`; the warning names PR #530 |
| #530 (unlanded), #520 (landed) | 2 | the warning names PR #530 |
| #520 (landed), #400 (landed) | 2 | no warning |
| #400 only | 1 | no count line |
| one candidate whose head is `--baseline` | 0 | the could-not-look-up line |

<!-- @trace
source: idd-533-check-every-merged-pr
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh
-->