# idd-close-routing-outcome Specification

## Purpose

What decides the outcome record `idd-close` Step 4.5 writes for an issue when `idd-route` is installed.

## Requirements

### Requirement: The routing outcome of a close is decided by a closed table

When `idd-route` is installed, `idd-close` Step 4.5 SHALL write one outcome record for the issue, decided by the rows below and by nothing else. No row SHALL be added by similarity. When a row says that nothing is written, the step SHALL print one line that begins with `routing outcome not recorded:` and gives the reason, and the close SHALL go on.

| the issue's pull request | what was read | outcome |
| --- | --- | --- |
| there is one | its state is `MERGED` | `merged` |
| there is one | its state is `OPEN` or `CLOSED` | `abandoned` |
| there is one | its state could not be read (gh fails, or prints another word) | nothing is written |
| there is none | a commit on the default branch of `origin` names the issue | `merged` |
| there is none | no commit on the default branch of `origin` names the issue | `abandoned` |
| there is none | the default branch of `origin` could not be read | nothing is written |

The issue's pull request is the number the caller gave; without one, it is the merged pull request that declares the issue, as Step 1.5's existing-work lookup reported it (evidence `E3`; the newest when there are several). A pull request that only mentions the issue is not the issue's pull request. A value that is not a number SHALL NOT be handed to gh. The state SHALL be read with `gh pr view <number> --repo <the issue's repository> --json state`.

A commit names the issue when its message has `#N` not preceded by a repository-reference character and not followed by a digit, or the issue's own repository written in front (`owner/repo#N`). The default branch's name SHALL be the one `origin` answers for itself, and the commit read SHALL be the one a fetch of that branch returned. An issue reference that is not a number writes nothing.

The bash block of the step SHALL be marked in the skill and executed as written by a suite, under bash and zsh.

#### Scenario: an issue closed on the direct-commit path

- **WHEN** the issue has no pull request and a commit on the default branch of `origin` ends its subject with `(#42)`
- **THEN** the record for issue 42 says `merged`

#### Scenario: an issue closed without a change

- **WHEN** the issue has no pull request and no commit on the default branch of `origin` names it
- **THEN** the record says `abandoned`

##### Example: where the outcome comes from

| caller's number | Step 1.5 found | gh says | commits on origin's default branch | outcome |
| --- | --- | --- | --- | --- |
| 7 | — | `MERGED` | — | `merged` |
| 7 | — | `CLOSED` | — | `abandoned` |
| 7 | — | `OPEN` | — | `abandoned` |
| 7 | — | fails, prints nothing, or prints `true` | — | none; one line with the reason |
| none | `E3` with pull request 9 | `MERGED` | — | `merged`; gh was asked about 9 |
| none | `E3` whose number is not a number | — | — | gh is not asked |
| none | nothing | not asked | one names `#42` | `merged` for issue 42 |
| none | nothing | not asked | one names `owner/repo#43` | `merged` for issue 43 |
| none | nothing | not asked | `#42` and `#420` only | `abandoned` for issue 4 |
| none | nothing | not asked | one names `other/repo#44` | `abandoned` for issue 44 |
| none | nothing | not asked | `#45` only in a commit that was never pushed | `abandoned` for issue 45 |
| none | nothing | not asked | not in a git repository | none; one line with the reason |

<!-- @trace
source: idd-601-routing-outcome-without-pr
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/agent-routing.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh
-->