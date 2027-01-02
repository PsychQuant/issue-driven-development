# idd-issue-last Specification

## Purpose

Defines `/idd-issue last`: the mode of `/idd-issue` that gathers one topic — the one just discussed in the conversation, or the issues named — into one issue of type `meeting` to decide on. Governs which argument forms select the mode, what is gathered and what is left out, the sections and labels of the drafted text and the check it passes before it is sent, and how a rerun finds the existing discussion issue and adds a comment to it. The mechanical rules are in `scripts/issue-last.py`; the procedure is in `references/issue-last.md`.

## Requirements

### Requirement: The last mode is selected by a closed list of argument forms

`/idd-issue` SHALL enter the last mode only for the two forms `last` and `last #N #M …` (closed list; no third form SHALL be inferred from similarity). The arguments SHALL be classified by `scripts/issue-last.py args -- <arguments>`, which prints one JSON object with `mode` (`last`, `other` or `refuse`), `sources` (the issue numbers named, sorted, without repeats) and `reason`, and exits 0 for `last` and `other` and 1 for `refuse`.

The mode is `last` only when the first positional argument is exactly the word `last` and every other positional argument is an issue number, with or without `#`. Every other call is `other` and SHALL behave as `/idd-issue` did before, a description that starts with the word `last` included. In the last mode the flags `--target`, `--mention`, `--cwd` and `--evidence` (#625, capability `evidence-modes`) SHALL be accepted with a value each (closed list); `--open` and `--draft` SHALL be refused as not available; every other flag SHALL be refused as not combinable with `last`. A refused call SHALL create nothing.

#### Scenario: a description that starts with the word

- **WHEN** `/idd-issue last login is slow` is called
- **THEN** the mode is `other` and the call creates an issue from the description as before

#### Scenario: a form that was proposed and is not available

- **WHEN** `/idd-issue last --open` is called
- **THEN** the mode is `refuse`, the reason says that `--open` is not available and that the issues can be named, and nothing is created

##### Example: argument forms

| Arguments | Mode | Sources | Exit |
| --------- | ---- | ------- | ---- |
| `last` | last | (none) | 0 |
| `last #61 #77 #103` | last | 61, 77, 103 | 0 |
| `last 77 61 #77` | last | 61, 77 | 0 |
| `last #5 --target o/r` | last | 5 | 0 |
| `--target=o/r last #5` | last | 5 | 0 |
| `last #12 --evidence sourced` | last | 12 | 0 |
| `last --evidence=sourced` | last | (none) | 0 |
| `the login page is slow` | other | (none) | 0 |
| `last login is slow` | other | (none) | 0 |
| `Last` | other | (none) | 0 |
| (no argument) | other | (none) | 0 |
| `#5 last` | other | (none) | 0 |
| `last --open` | refuse | (none) | 1 |
| `last --draft` | refuse | (none) | 1 |
| `last --bundle-mode ordered` | refuse | (none) | 1 |
| `last --parent 5` | refuse | (none) | 1 |
| `last --multi-finding` | refuse | (none) | 1 |
| `last #5 --opne` | refuse | (none) | 1 |
| `last --target` | refuse | (none) | 1 |
| `last --evidence` | refuse | (none) | 1 |


<!-- @trace
source: idd-775-issue-last
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/issue-last.py
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - docs/commands.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/issue-last.md
tests:
  - plugins/issue-driven-dev/scripts/tests/issue-last/test.sh
-->

---
### Requirement: The last mode gathers one topic into one meeting issue

In the last mode `/idd-issue` SHALL produce at most one issue, of type `meeting`, whose title states the question to decide. With issues named, the material SHALL be those issues of the target repository, read through `scripts/issue-last.py sources`; an issue that cannot be read SHALL be reported as a gap and SHALL NOT be dropped without a word. Without issues named, the material SHALL be the topic the user was last discussing in the visible conversation: every stretch of the conversation on that topic SHALL be included, also when another topic was discussed in between, and stretches on other topics SHALL be left out.

No issue SHALL be created when there is nothing to gather, and the user SHALL be told why. The cases are a closed list: none of the issues named could be read; the material holds nothing that is still to be decided; the visible conversation holds no topic that can be told.

The last mode SHALL NOT enter the multi-finding flow, SHALL NOT run the bundle step, the auto-milestone step or the linked-context sister sweep, SHALL NOT open any other issue, and SHALL NOT edit, close or comment on a source issue. Target resolution, the privacy check, the mention check, the label check and the dispatch through `scripts/gh-egress.sh` SHALL be the ones of `/idd-issue`.

#### Scenario: a topic discussed in two stretches

- **WHEN** the conversation discussed topic A, then topic B, then topic A again, and the user calls `/idd-issue last`
- **THEN** the issue covers both stretches on A, does not cover B, and its Coverage section says so

#### Scenario: one of the issues named cannot be read

- **WHEN** `/idd-issue last #61 #77 #404` is called and #404 cannot be read
- **THEN** one issue is created from #61 and #77, and its Coverage section says that #404 could not be read

#### Scenario: nothing is left to decide

- **WHEN** everything in the material has been decided
- **THEN** no issue is created and the user is told that there is nothing left to decide


<!-- @trace
source: idd-775-issue-last
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/issue-last.py
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - docs/commands.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/issue-last.md
tests:
  - plugins/issue-driven-dev/scripts/tests/issue-last/test.sh
-->

---
### Requirement: The drafted text is checked before it is sent

Before an issue is created or a comment is posted in the last mode, the drafted text SHALL pass `scripts/issue-last.py check`, which exits 0 when the text may be sent and 1, with one reason per line on stderr, when it may not.

For an issue (`--kind issue`) the text SHALL hold these sections outside code blocks, in this order (closed list): `## Problem`, `## Type`, `## Coverage`, `## Topics`, `## Open decisions`. None SHALL be empty. `## Type` SHALL be `meeting`. `## Topics` SHALL hold at least one `###` topic, and every topic SHALL hold at least one statement that carries one of the four labels `**Verified**`, `**AI suggestion**`, `**Decided**`, `**Open**` (closed list), so that a reader can tell a verified fact from a suggestion of the AI, a decision of the user and a question still open. `## Open decisions` SHALL list at least one item. The text SHALL hold the marker line for the sources given, every source SHALL be referred to, and `## Coverage` SHALL name every issue that could not be read.

For a comment (`--kind comment`) the text SHALL hold `## Coverage` and `## Topics`, with the same rules for topics, sources and unreadable issues, and needs no marker.

#### Scenario: a draft with nothing to decide

- **WHEN** the `## Open decisions` section of a drafted issue lists no item
- **THEN** the check exits 1 and says that without an open question no issue is created

##### Example: the drafted text

| Draft | Kind | Exit |
| ----- | ---- | ---- |
| all five sections, a labelled statement in every topic, the marker, every source referred to, the unreadable issue named in Coverage | issue | 0 |
| a conversation draft, marker `sources=conversation`, no sources | issue | 0 |
| no marker line | issue | 1 |
| a marker for other sources than the ones given | issue | 1 |
| no `## Coverage`, or an empty one | issue | 1 |
| an unreadable issue that Coverage does not name | issue | 1 |
| `## Open decisions` without an item | issue | 1 |
| `## Type` is `feature` | issue | 1 |
| a topic without a labelled statement | issue | 1 |
| `## Topics` without a `###` topic | issue | 1 |
| a source that is never referred to | issue | 1 |
| the sections in another order | issue | 1 |
| the whole draft inside a code block | issue | 1 |
| `## Coverage` and `## Topics`, no marker | comment | 0 |
| no `## Coverage` | comment | 1 |


<!-- @trace
source: idd-775-issue-last
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/issue-last.py
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - docs/commands.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/issue-last.md
tests:
  - plugins/issue-driven-dev/scripts/tests/issue-last/test.sh
-->

---
### Requirement: A rerun adds to the existing discussion issue

A discussion issue SHALL carry one marker line, alone on its line and outside code blocks, of the shape `<!-- idd:last v=1 sources=<numbers, sorted, comma-separated> -->`, or `sources=conversation` when no issue was named. `scripts/issue-last.py marker` SHALL print it.

Before an issue is created, `scripts/issue-last.py find` SHALL list the issues of the target repository over REST, without the search endpoint, and SHALL count as a discussion issue only one whose body holds the marker and whose author can write to the repository (author association `OWNER`, `MEMBER` or `COLLABORATOR`); a pull request is not one. With sources given, the match SHALL be the open discussion issue whose sources are exactly the ones given, the lowest number when there are several; a closed one SHALL be listed apart and SHALL NOT be the match. Without sources the helper SHALL list the open discussion issues and SHALL decide no match: whether one of them is on the same topic is the model's judgement. When the list cannot be read the helper SHALL exit 3 and nothing SHALL be created.

When a discussion issue on the same topic exists, no new issue SHALL be created: the new material SHALL be posted on it as one comment through `/idd-comment --repo <the repository the duplicate was found in> --type note` (with `--target` nothing is written back, and a bare number would let `/idd-comment` take the repository of the current directory), as the write-back rule of the `issue-write-back` capability has it for new information, without asking first, and the report SHALL say so. When it cannot be told whether a candidate is on the same topic, a new issue SHALL be created and its Coverage section SHALL link the candidate.

#### Scenario: the same issues are gathered again

- **WHEN** `/idd-issue last #61 #77 #103` is called and an open discussion issue with exactly these sources exists
- **THEN** no issue is created, one comment with the new material is posted on that issue, and the report names it

#### Scenario: the duplicate is in the target repository

- **WHEN** `/idd-issue last #61 --target them/up` runs in a clone of `mine/other` and `find` matches `them/up#200`
- **THEN** the comment is posted with `/idd-comment #200 --repo them/up`, never on `mine/other#200`

#### Scenario: a marker written by an account that cannot write

- **WHEN** the only issue that holds the marker for the sources was opened by an account without write access
- **THEN** it is not a discussion issue, and a new issue is created

#### Scenario: the list of issues cannot be read

- **WHEN** `issue-last.py find` cannot read the issues of the repository
- **THEN** it exits 3, and no issue is created and no comment is posted

##### Example: which issue is the match

| Issue | State | Author can write | Marker | Match for sources 61, 77, 103 |
| ----- | ----- | ---------------- | ------ | ----------------------------- |
| #200 | open | yes | `sources=61,77,103` | yes (the lowest number) |
| #201 | open | no | `sources=61,77,103` | no |
| #202 | closed | yes | `sources=61,77,103` | no, listed as closed |
| #203 | open | yes | `sources=conversation` | no |
| #204 | open | yes | the marker only inside a code block | no |
| #205 | open | yes | `sources=61,77` | no (the match for 61, 77) |
| #207 | a pull request | yes | `sources=61,77,103` | no |
| #208 | open | yes | the marker after other text on its line | no |
| #209 | open | yes | `sources=61,77,103` | no (#200 is lower) |

<!-- @trace
source: idd-775-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/scripts/issue-last.py
  - plugins/issue-driven-dev/references/issue-last.md
  - plugins/issue-driven-dev/scripts/issue-ref.py
  - plugins/issue-driven-dev/scripts/lib/heading_keep.py
  - plugins/issue-driven-dev/references/milestone-first-tracking.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/references/north-star-tracker.md
  - plugins/issue-driven-dev/scripts/pr-ref-index.py
  - plugins/issue-driven-dev/scripts/routing-record.py
  - plugins/issue-driven-dev/scripts/lib/issuerefs.py
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/scripts/run-log-local.sh
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-routing-record/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-refs/test.sh
  - plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-last/test.sh
  - plugins/issue-driven-dev/scripts/tests/multi-finding-third-party/test.sh
  - plugins/issue-driven-dev/scripts/tests/target-place/test.sh
  - plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-list-merged-work/test.sh
-->