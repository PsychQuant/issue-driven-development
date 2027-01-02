# skill-size Specification

## Purpose

Keeps a `SKILL.md` that was made smaller from growing back: its steps belong in `scripts/`, the reasons behind them in `references/`, and the text that is loaded with every run has a limit.

## Requirements

### Requirement: A slimmed SKILL.md has a size limit that rises only with a reason

The suite `skill-size` SHALL hold each `SKILL.md` that has a row in `scripts/tests/skill-size/limits.tsv` to the number of bytes in that row, and SHALL fail when the file is larger. A change that makes a skill smaller by moving its steps into `scripts/` or its reasons into `references/` SHALL give the skill its row: the size it has then, rounded up to the next multiple of 4096.

The reason in a row SHALL read `<limit in KB> KB since #<issue>: <why>`, with the KB of the limit in the same row. A limit that is raised therefore makes the suite fail until its reason was touched as well, and the suite sees that from the file alone, also in a checkout that holds a single commit. It does not see whether more than the number in the reason was written again: that is for the review.

A skill without a row SHALL NOT be judged; the suite names it. What is moved and what stays is not something the suite can judge: it stops growth, and does not say that the text that is left is the right one.

#### Scenario: a shortened skill grows

- **WHEN** a later change makes the `SKILL.md` larger than its limit
- **THEN** the suite fails, names the skill, its size and its limit, and says where steps and reasons belong

##### Example: what the check says about a size

| size in bytes | limit | result |
| --- | --- | --- |
| 8192 | 8192 | passes |
| 8193, in a text of three-byte characters | 8192 | fails |
| 4097 | 8192 | passes |
| 4096 | 8192 | passes, and the suite says that the limit can be 4096 |

#### Scenario: a limit is raised

- **WHEN** a change raises the number in a row and leaves the reason as it was
- **THEN** the suite fails and says how the reason has to begin

##### Example: the reason has to be that of this limit

| limit | reason | result |
| --- | --- | --- |
| 12288 | `8 KB since #7: two steps are scripts now` | fails |
| 12288 | `12 KB since #9: a new step asks two questions` | passes |
| 12288 | `12 KB since #7: two steps are scripts now`, only the number was changed | passes: the suite does not see it |
| 12288 | none, no words after the issue, or no issue | fails |
| 9000 | any | fails: not a multiple of 4096 |

#### Scenario: a skill has no row

- **WHEN** a skill was not shortened yet
- **THEN** it may be of any size, and the output names it

##### Example: it is named and not judged

- **GIVEN** a skill of 99,999 bytes without a row beside one that is within its limit
- **WHEN** the check runs
- **THEN** it passes and lists the first one under `not judged, no row yet`
- **AND** a row whose skill does not exist, two rows for one skill, a limit that is no number, and a file without rows fail
- **AND** a file of limits or a folder of skills that cannot be read ends with exit 2

<!-- @trace
source: idd-781-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/tests/skill-size/check.py
  - plugins/issue-driven-dev/scripts/tests/skill-size/limits.tsv
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/close-retroactive.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/skill-size/test.sh
-->
