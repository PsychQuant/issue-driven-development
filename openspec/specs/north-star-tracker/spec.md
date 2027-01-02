# north-star-tracker Specification

## Purpose

Defines the **north-star tracker** convention for an *ordered, progressively-emerging* multi-stage roadmap — the cell of IDD's multi-issue-structure design space that neither `--bundle-mode` (ordered but upfront-all-children) nor milestone-first (`#83`, flat) covers. Governs: the `## Roadmap` checklist format on a `north-star`-labeled tracker issue, where an unfiled stage is a plain bullet and a filed stage is `- [x] Stage N: … → #M` (the `#M` reference is the emerged-vs-not signal); the file-on-start emergence rule (a stage becomes its own full-lifecycle issue only when work begins, never upfront); and the shared `idd-list` tracker-phase display rule that surfaces a tracker (`north-star`/`epic` label) as `tracking` with roadmap progress `<filed>/<total> stages` instead of the misleading `(no phase)` + `/idd-update` suggestion — a fix shared with `#83`'s milestone-tracked epics.

## Requirements

### Requirement: North-star tracker roadmap-checklist format

A north-star tracker issue (carrying the `north-star` label) SHALL carry a `## Roadmap` section containing an ordered checklist of stages. An UNFILED stage SHALL be an unchecked item that contains no issue reference (e.g. `- [ ] Stage 2: transfers`). A FILED stage SHALL be a checked item that links its own issue with a trailing reference (e.g. `- [x] Stage 1: core → #7`). The presence of the `#<number>` reference on a roadmap item is the canonical signal that the stage has emerged into a filed issue; its absence means the stage is roadmap-only and not yet filed.

#### Scenario: roadmap with one stage filed and two pending

- **WHEN** a north-star tracker's `## Roadmap` lists Stage 1 as a checked item linking an issue and Stages 2 and 3 as unchecked items with no issue reference
- **THEN** Stage 1 is treated as filed (emerged) and Stages 2 and 3 are treated as roadmap-only (not yet emerged)

##### Example: counting filed vs roadmap-only stages

- **GIVEN** a `## Roadmap` containing `- [x] Stage 1: core → #7`, `- [ ] Stage 2: transfers`, and `- [ ] Stage 3: realtime`
- **WHEN** the roadmap is parsed
- **THEN** the filed count is 1 (Stage 1 → #7) and the total is 3, yielding progress `1/3 stages`

---
### Requirement: Progressive file-on-start emergence

A north-star stage SHALL be filed as its own GitHub issue — running the full IDD lifecycle — only when work on that stage begins, NOT at tracker-creation time. When a stage is filed, the tracker's corresponding roadmap item SHALL be updated to a checked item linking the new issue. This progressive emergence is the defining difference from `idd-issue --bundle-mode`, which files all children upfront at epic-creation time; a north-star roadmap MUST be able to grow stage by stage without listing every child in advance.

#### Scenario: a pending stage is started and filed

- **WHEN** Stage 2 of a north-star tracker begins and is filed as issue #42
- **THEN** the tracker's `## Roadmap` item for Stage 2 is updated from an unchecked, unreferenced bullet to `- [x] Stage 2: <description> → #42`, and no stage beyond Stage 2 is required to have been filed in advance

---
### Requirement: idd-list tracker-phase display

When `idd-list` encounters an open issue that is a tracker — it carries a tracker label (`north-star` or `epic`), or the first `**Phase**:` line of its body has the value `tracking` — it SHALL display a `tracking` phase instead of `(no phase)` and SHALL NOT suggest running `/idd-update` on that issue. When the issue body contains a parseable `## Roadmap` checklist, `idd-list` SHALL additionally show roadmap progress as `<filed>/<total> stages`, where `<filed>` is the number of checked items carrying an `#<number>` reference and `<total>` is the number of roadmap items. This same display rule SHALL apply to milestone-tracked epic trackers surfaced by the milestone-first SOP (issue-driven-development#83), so the tracker-phase fix is shared rather than north-star-specific.

#### Scenario: north-star tracker is listed without no-phase noise

- **WHEN** `idd-list` lists an open issue labeled `north-star` whose body has a `## Roadmap` with one filed and two pending stages
- **THEN** the issue is shown with a `tracking` phase and roadmap progress `1/3 stages`, and the output does NOT show `(no phase)` or a `/idd-update` suggestion for that issue

##### Example: tracker display string

- **GIVEN** open issue #7 labeled `north-star` with a `## Roadmap` of `- [x] Stage 1 → #10`, `- [ ] Stage 2`, `- [ ] Stage 3`
- **WHEN** `idd-list` derives its phase line
- **THEN** #7 is displayed as `[tracking] 1/3 stages` rather than `(no phase)` with an idd-update hint


<!-- @trace
source: idd-357-epic-is-a-tracker
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/issue-last.py
  - plugins/issue-driven-dev/scripts/tracker-check.py
  - plugins/issue-driven-dev/references/milestone-first-tracking.md
  - plugins/issue-driven-dev/references/issue-last.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/bundle-flags.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-list/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/tracker.py
  - plugins/issue-driven-dev/references/north-star-tracker.md
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/fixtures/body-tracking.md
  - plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/bundle-epic-create/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-last/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/fixtures/body-tracking.html
-->

---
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


<!-- @trace
source: idd-357-epic-is-a-tracker
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/issue-last.py
  - plugins/issue-driven-dev/scripts/tracker-check.py
  - plugins/issue-driven-dev/references/milestone-first-tracking.md
  - plugins/issue-driven-dev/references/issue-last.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/bundle-flags.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-list/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/tracker.py
  - plugins/issue-driven-dev/references/north-star-tracker.md
tests:
  - plugins/issue-driven-dev/scripts/tests/rest-queue/fixtures/body-tracking.md
  - plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/bundle-epic-create/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-last/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/fixtures/body-tracking.html
-->

---
### Requirement: The skills that start work do not run a tracker

A tracker SHALL NOT be diagnosed, implemented or verified. `/idd-all` (for an issue it is given, `--in-chain` included, and for every issue of rest mode), `/idd-diagnose` (for every issue it is given, also when called directly, before its Clarity gate), `/idd-implement` (for every issue it is given) and `/idd-verify` (for every issue the user names) SHALL ask `scripts/tracker-check.py check` before they create anything for the issue, and SHALL stop for that issue when the script does not exit 0. The skills SHALL NOT decide by themselves from a label or from the body. `/idd-all-chain` Phase 0.4 SHALL NOT ask whether a tracker root has a Diagnosis (the loop queues its children instead); a root that `tracker-check.py` cannot read SHALL be asked about as before.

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


<!-- @trace
source: idd-357-fix2
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/lib/issuerefs.py
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/scripts/lib/heading_keep.py
  - plugins/issue-driven-dev/scripts/pr-ref-index.py
  - plugins/issue-driven-dev/references/issue-last.md
  - plugins/issue-driven-dev/scripts/issue-last.py
  - plugins/issue-driven-dev/references/milestone-first-tracking.md
  - plugins/issue-driven-dev/scripts/routing-record.py
  - plugins/issue-driven-dev/scripts/run-log-local.sh
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/references/north-star-tracker.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/issue-ref.py
tests:
  - plugins/issue-driven-dev/scripts/tests/issue-last/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-list-merged-work/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-refs/test.sh
  - plugins/issue-driven-dev/scripts/tests/multi-finding-third-party/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
  - plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-routing-record/test.sh
  - plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh
  - plugins/issue-driven-dev/scripts/tests/target-place/test.sh
-->

---
### Requirement: A tracker in the queue of a chain is not run and its open children are queued

When the issue `/idd-all-chain` takes from its queue is a tracker (`scripts/tracker-check.py check` exits 3), the chain SHALL NOT call `/idd-all` for it and SHALL NOT count it as a failure. It SHALL record the issue as a tracker and put the open children of the tracker in front of the queue, in the order the body of the tracker lists them, each under the root of the tracker and one level below it. A child that already has a place in the chain (a root of its own, or an issue already queued or run) SHALL NOT be queued a second time. An issue for which the script exits with another code SHALL go on as before.

`tracker-check.py children --repo <owner/repo> <N>` SHALL print the open children of the tracker, one number per line, in the order of the body. A closed child SHALL be left out; a child whose state cannot be read SHALL be left out and named on stderr. It SHALL exit 0, 1 when the tracker itself cannot be read, and 2 for a usage error, more than one issue number included.

A tracker root SHALL be left out of the `Refs` line of the cluster pull request, as a meeting is, and the reports of the chain SHALL label it as a tracker.

#### Scenario: the root of the chain is the Epic of an ordered bundle

- **WHEN** `/idd-all-chain #4` runs, #4 is a tracker, and its body lists #5 (open), #6 (closed) and #7 (open) in this order
- **THEN** `/idd-all` is not called for #4, and it is called for #5 and then for #7, both under root #4

##### Example: what the chain runs

| Queue at the start | Trackers | Issues run, in order (issue:root:depth) |
| ------------------ | -------- | --------------------------------------- |
| #4 (children #5 open, #6 closed, #7 open) | #4 | 5:4:1, 7:4:1 |
| #1, #4 | #4 | 1:1:0, 5:4:1, 7:4:1 |
| #5, #4 | #4 | 5:5:0, 7:4:1 |
| #12 (its only child is closed) | #12 | (none) |
| #2 (label `epic`, no task list) | #2 | (none) |
| #1 (a plain issue) | (none) | 1:1:0 |
| #99 (cannot be read) | (none) | 99:99:0 (left to `/idd-all`, which stops on it) |

<!-- @trace
source: idd-357-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/scripts/tracker-check.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh
-->