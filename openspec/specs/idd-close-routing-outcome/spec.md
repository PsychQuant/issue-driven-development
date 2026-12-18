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

---
### Requirement: Step 4.5 writes abandoned only on what it read whole

When neither the caller nor Step 1.5 handed a pull request to the block of Step 4.5, the block SHALL look the issue's merged pull request up itself: it SHALL ask for the merged pull requests with an explicit limit of 1000, and a pull request counts when a line of its body outside a code fence begins with `Refs`, `Closes`, `Fixes` or `Resolves` (in any letter case) and has `#N` not preceded by a repository-reference character and not followed by a digit; with several, the highest number is taken. A shell variable of an earlier step SHALL NOT be the only source.

The outcome `abandoned` on the path without a pull request SHALL be written only when both of these hold, and in every other case nothing is written and one `routing outcome not recorded:` line gives the reason:

1. the lookup of the merged pull requests succeeded and was read whole (a list that fills the limit without a match was not read whole);
2. `git log` over the fetched tip of the default branch exited with status 0 and the clone is not shallow.

A commit that names the issue and is seen SHALL still give `merged`, whichever of the two does not hold.

#### Scenario: the block runs in a Bash call of its own

- **WHEN** no pull request number is given, `$EW_JSON` is empty, and a merged pull request's body has the line `Refs #99`
- **THEN** gh is asked for that pull request's state and the record for issue 99 says `merged`

#### Scenario: a shallow clone

- **WHEN** the clone holds only the newest commit of the default branch and that commit does not name the issue
- **THEN** nothing is written, and one line says that the history could not be searched whole

##### Example: the block finds the pull request and the history itself

| merged pull requests the lookup returns for the issue | commits on the default branch | clone | outcome |
| --- | --- | --- | --- |
| one whose body has the line `Refs #99`, one that only mentions `#99` | none names it | full | `merged`; gh was asked about the declaring one |
| only mentions, `Refs other/repo#99`, `Refs #990` | none names it | full | `abandoned`; no pull request is asked about |
| one whose only `Refs #99` is inside a code fence | none names it | full | `abandoned` |
| 34 that only mention it, then one with `closes #99` | — | full | the 35th is found |
| the lookup fails | none names it | full | none; one line with the reason |
| the lookup fails | one names `#42` | full | `merged` |
| none | the one that names `#42` is below the cut | shallow | none; one line with the reason |
| none | the newest commit names `#46` | shallow | `merged` |
| none | `git log` fails | full | none; one line with the reason |

<!-- @trace
source: idd-601-fix1
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/agent-routing.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh
-->