# plain-summary Specification

## Purpose

What a person sees first in the three long texts IDD writes: an issue body, a Diagnosis and a verify report. A short summary in plain words stands on top; the text that skills and scripts read stands below it, complete, in one fold.

## Requirements

### Requirement: Issue bodies, Diagnoses and verify reports open with a short plain summary

The issue body that `idd-issue` writes, the Diagnosis that `idd-diagnose` posts and the report that `idd-verify` posts SHALL open with a summary of three to five list items in plain words, and the other sections SHALL stand below it, complete and in their usual order, in one `<details>` fold. This is a closed list of three and SHALL NOT be extended by similarity: a discussion issue, an Epic, a follow-up issue, `## Implementation Complete` and `## Closing Summary` stay as they are. Text that was already posted SHALL NOT be rewritten for it.

The summary SHALL say what the person is asked to do, and say so when there is nothing. It SHALL NOT say anything that the text below it does not say; an issue body whose source names no sign of completion leaves that item out. `references/plain-summary.md` holds the rules for the three skills. Whether a summary reads well is for a person to judge; no check decides it.

#### Scenario: A person opens an issue that went through the pipeline

- **WHEN** a person opens an issue whose body, Diagnosis and verify report these skills wrote
- **THEN** the first thing in each of the three, below its title, is the summary, and every other section is as complete as before

##### Example: what each template holds

| Text | The summary stands | Its items | Name of the fold | Outside the fold, above it |
| --- | --- | --- | --- | --- |
| issue body | first | 問題, 要的結果, 怎麼算完成, 要你做的事 | 原文與細節 | nothing |
| issue body from a discussion | first | the same four | the same; the quotation of the discussion is in it | nothing |
| Diagnosis | below `## Diagnosis` | 原因, 做法, 風險, 要你做的事 | 完整診斷 | nothing |
| verify report, of a branch or of a PR | below the title | 結果, 還要修的, 要你做的事 | 審查細節 | Engine and the reviewers line, the verdict, Reviewed, the coverage line |

<!-- @trace
source: idd-352-plain-summary
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/references/plain-summary.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/plain-summary/test.sh
  - plugins/issue-driven-dev/scripts/tests/baseline-tag-guard/test.sh
-->

---
### Requirement: The fold has one form, and what is added later keeps it

The fold SHALL be written as `<details>` and `<summary>name</summary>` on two lines, a blank line after them, and a blank line before and after `</details>`. Its name SHALL be one of the three above, or in English `Original text and details`, `Full diagnosis`, `Review details`. The fold of an issue body SHALL hold no other HTML.

The block that `idd-diagnose` Step 3.4 adds to a Diagnosis after it was posted SHALL become the last section in the fold, above the `</details>` that closes it. A Diagnosis without this fold SHALL get the block at its end.

`/idd-edit --correct` of a section that holds a line of the fold SHALL write only when the replacement keeps that line.

#### Scenario: The Vagueness Pre-check of a folded Diagnosis

- **GIVEN** a Diagnosis posted from a cloud session, which adds two lines of its own below `</details>`
- **WHEN** Step 3.4 adds `### Vagueness Pre-check`
- **THEN** it is the last section in the fold, and the two lines stay below the fold

##### Example: where the block goes

| The comment | The block stands |
| --- | --- |
| ends with the fold, or has the two lines of a cloud session below it | above the `</details>` of the fold |
| has another `<details>` in the fold | above the `</details>` of the fold |
| has a section with a `<details>` of its own below the fold | above the `</details>` of the fold |
| names `<details>` in a code block or a code span in the fold | above the `</details>` of the fold |
| has no fold, or a `<details>` with another name | at the end |
| shows the fold in a code block only, or never closes it | at the end |

#### Scenario: A section next to the fold is corrected

- **WHEN** `/idd-edit issue:<N> --correct` replaces the summary of an issue body, or the last section in its fold
- **THEN** it writes the replacement only when the lines of the fold in that section are in it

##### Example: which replacement is written

| Section | The replacement | Written |
| --- | --- | --- |
| `## 摘要` | ends with `<details>` and `<summary>…</summary>` | yes |
| `## 摘要` | the new items only | no, exit 6 |
| the last one in the fold | ends with `</details>` | yes |
| the last one in the fold | the new text only | no, exit 6 |
| another one in the fold | the new text | yes |

<!-- @trace
source: idd-352-plain-summary
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/references/plain-summary.md
  - plugins/issue-driven-dev/scripts/lib/diagnosis_fold.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/plain-summary/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
-->

---
### Requirement: The summary of a verify report does not change what the gate reads

`scripts/verify-gate.py` SHALL give the same answer for a report with the summary and the fold as for the same report without them. For this the lines it reads from the top level (the reviewers line, the verdict, Reviewed and the coverage line) SHALL stand outside the fold, and `### Process Gaps` SHALL stand below it. The summary SHALL NOT begin an item or its label with a word the gate reads as a verdict or a class, and SHALL NOT name `Process Gaps` or `cross-model pass incomplete`.

#### Scenario: A verify report with a summary and a fold

- **WHEN** the gate reads a report whose summary and fold are as `idd-verify` writes them
- **THEN** status and counts are those of the verdict line and the Findings table in the fold

##### Example: what the gate reads

| The report | Answer |
| --- | --- |
| PASS with two Follow-up rows, findings in the fold | clean, 0 / 0 / 2 |
| FAIL with a Blocking and a Follow-up row, findings in the fold | not_clean, 1 / 0 / 1 |
| FAIL with two In-scope fix rows, findings in the fold | not_clean, 0 / 2 / 0 |
| the first item of the summary is labelled 結論 | unparseable |
| the verdict line is in the fold | unparseable |
| the summary names Process Gaps | clean, and the round counts as degraded |

##### Example: where Process Gaps stands

| `### Process Gaps` with the one line about the cross-model seat | `only_quota_gap` |
| --- | --- |
| right below the fold | true |
| right above the fold | false |

<!-- @trace
source: idd-352-plain-summary
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/references/plain-summary.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/plain-summary/test.sh
-->
