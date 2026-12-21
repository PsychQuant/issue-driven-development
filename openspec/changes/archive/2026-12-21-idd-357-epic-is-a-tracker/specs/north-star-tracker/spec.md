## ADDED Requirements

### Requirement: One rule decides what a tracker is

An issue SHALL be a tracker when one of two signals holds, and by nothing else (closed list; no third signal SHALL be inferred from similarity): (1) it carries the label `north-star` or `epic`, letter case aside; (2) the first `Phase` line that GitHub's rendering of its body shows outside code blocks has the value `tracking`. A label that only contains one of the two words (`epic-candidate`) is not a tracker label. The rule SHALL have one implementation, `scripts/lib/tracker.py`, read by `scripts/tracker-check.py` and by `scripts/rest-queue.py`.

#### Scenario: a tracker without a label

- **WHEN** an issue carries no label and its body starts with the line `**Phase**: tracking`
- **THEN** the issue is a tracker

#### Scenario: a Phase line inside a code block

- **WHEN** the only `**Phase**: tracking` line of a body stands inside a fenced code block, and the issue carries no tracker label
- **THEN** the issue is not a tracker

##### Example: the two signals

| Labels | First Phase line outside code | Tracker |
| ------ | ----------------------------- | ------- |
| `bug`, `epic` | (none) | yes, by the label `epic` |
| `North-Star` | (none) | yes, by the label `north-star` |
| (none) | `tracking` | yes, by the Phase line |
| (none) | `diagnosed` | no |
| `epic-candidate`, `not-epic` | (none) | no |
| (none) | `tracking`, inside a code block only | no |

---
### Requirement: The skills that start work do not run a tracker

A tracker SHALL NOT be diagnosed, implemented or verified. `/idd-all` (for an issue it is given, `--in-chain` included, and for every issue of rest mode), `/idd-implement` (for every issue it is given) and `/idd-verify` (for the issue the user names) SHALL ask `scripts/tracker-check.py check` before they create anything for the issue, and SHALL stop for that issue when the script does not exit 0. The skills SHALL NOT decide by themselves from a label or from the body.

`tracker-check.py check --repo <owner/repo> <N>...` SHALL print one line per issue and exit with one of these codes (closed list): 0 when none of the issues is a tracker; 3 when at least one is a tracker and every issue was read; 1 when an issue could not be read, a body that GitHub did not render included, unless a tracker label already decides; 2 for a usage error, in which case nothing is read from GitHub. Exit 1 takes precedence over exit 3.

The line of a tracker SHALL say that it is not diagnosed, implemented or verified. When the body of the tracker holds task-list entries that start with an issue number, outside code blocks, the line SHALL count how many of these children are closed and name the open ones; a child that could not be read SHALL be listed as unknown and SHALL NOT count as closed. When every child is closed and the tracker is open, the line SHALL say that the tracker can be closed with `/idd-close`. The line SHALL NOT name any other skill.

#### Scenario: /idd-all is given the Epic of a bundle

- **WHEN** `/idd-all #12` runs and #12 is a tracker with children #13 (closed) and #14 (open)
- **THEN** the run stops before a branch, a marker or a record is made, and the user is told that #12 is a tracker and that 1 of 2 children is closed, with #14 named as open

#### Scenario: every child is closed

- **WHEN** `tracker-check.py check` reads an open tracker whose two children are closed
- **THEN** it exits 3 and its line says that the tracker can be closed with `/idd-close`

#### Scenario: the issue cannot be read

- **WHEN** `tracker-check.py check` cannot read one of the issues it is given
- **THEN** it exits 1, the reason is on stderr, and the calling skill stops as it does for a tracker

##### Example: exit codes

| Issues given | Exit |
| ------------ | ---- |
| a plain issue | 0 |
| a tracker by label | 3 |
| a tracker by Phase line | 3 |
| a plain issue, a tracker, a plain issue | 3 |
| an issue that cannot be read | 1 |
| a tracker and an issue that cannot be read | 1 |
| a body with text that GitHub did not render, no tracker label | 1 |
| a body with text that GitHub did not render, label `epic` | 3 |
| no issue, issue `0`, `1x`, a repository that is not `owner/name` | 2 |

## MODIFIED Requirements

### Requirement: idd-list tracker-phase display

When `idd-list` encounters an open issue that is a tracker — it carries a tracker label (`north-star` or `epic`), or the first `**Phase**:` line of its body has the value `tracking` — it SHALL display a `tracking` phase instead of `(no phase)` and SHALL NOT suggest running `/idd-update` on that issue. When the issue body contains a parseable `## Roadmap` checklist, `idd-list` SHALL additionally show roadmap progress as `<filed>/<total> stages`, where `<filed>` is the number of checked items carrying an `#<number>` reference and `<total>` is the number of roadmap items. This same display rule SHALL apply to milestone-tracked epic trackers surfaced by the milestone-first SOP (issue-driven-development#83), so the tracker-phase fix is shared rather than north-star-specific.

#### Scenario: north-star tracker is listed without no-phase noise

- **WHEN** `idd-list` lists an open issue labeled `north-star` whose body has a `## Roadmap` with one filed and two pending stages
- **THEN** the issue is shown with a `tracking` phase and roadmap progress `1/3 stages`, and the output does NOT show `(no phase)` or a `/idd-update` suggestion for that issue

##### Example: tracker display string

- **GIVEN** open issue #7 labeled `north-star` with a `## Roadmap` of `- [x] Stage 1 → #10`, `- [ ] Stage 2`, `- [ ] Stage 3`
- **WHEN** `idd-list` derives its phase line
- **THEN** #7 is displayed as `[tracking] 1/3 stages` rather than `(no phase)` with an idd-update hint
