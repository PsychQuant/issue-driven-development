# plain-summary Specification

## Purpose

What a person sees first in the three long texts IDD writes: an issue body, a Diagnosis and a verify report. A short summary in plain words stands on top; the text that skills and scripts read stands below it, complete, in one fold.

## Requirements

### Requirement: Issue bodies, Diagnoses and verify reports open with a short plain summary

The issue body that `idd-issue` writes, the Diagnosis that `idd-diagnose` posts and the report that `idd-verify` posts SHALL open with a summary of three to five list items in plain words, and the other sections SHALL stand below it, complete and in their usual order, in one `<details>` fold. This is a closed list of three and SHALL NOT be extended by similarity: a discussion issue, an Epic, the short body of a tracking issue, a follow-up issue, `## Implementation Complete` and `## Closing Summary` stay as they are. Text that was already posted SHALL NOT be rewritten for it. Above the summary of an issue body stand `> Tracking primary` and `> Blocked by`, and the `### Chain pre-flight` section when `/idd-all-chain` finds no `---` in the first 50 lines.

The summary SHALL say what the person is asked to do, and say so when there is nothing. Apart from that item it SHALL NOT say anything that the text below it does not say; an issue body whose source names no sign of completion leaves that item out. `references/plain-summary.md` holds the rules for the three skills. Whether a summary reads well is for a person to judge; no check decides it.

A later step that leaves something for a person to do in such a text SHALL put it in front of that item in the same write, in place of `沒有`, `Nothing` or `None`. These are three, and the list SHALL NOT be extended by similarity: rows of `### Clarity Surface` in an issue body (capability `idd-clarify`, requirement "The summary of an issue body follows its Clarity rows"), a `#### Layer V Deferred Record`, and the `### Proposed Corrections` of an unattended `idd-diagnose`. A text without such a summary SHALL get none. When a text has the fold and the item is not found above it, because the summary or the fold has another form, the summary SHALL stay as it is, the step SHALL say so in one line on stderr, and what it adds is added all the same.

Not covered is the `#### Choice Default Record` of an unattended `idd-diagnose` Step 4 that is posted as a comment of its own: the Diagnosis is not written again for it, so its summary does not name that decision. The last report of `/idd-all` lists it.

#### Scenario: A person opens an issue that went through the pipeline

- **WHEN** a person opens an issue whose body, Diagnosis and verify report these skills wrote
- **THEN** the first thing in each of the three, below its title, is the summary, and every other section is as complete as before

##### Example: what each template holds

| Text | The summary stands | Its items | Name of the fold | Outside the fold, above it |
| --- | --- | --- | --- | --- |
| issue body | first | 問題, 要的結果, 怎麼算完成, 要你做的事 | 原文與細節 | nothing |
| issue body from a discussion | first | the same four | the same; the quotation stands below it | nothing |
| Diagnosis | below `## Diagnosis` | 原因, 做法, 風險, 要你做的事 | 完整診斷 | nothing |
| verify report, of a branch or of a PR | below the title | 結果, 還要修的, 要你做的事 | 審查細節 | Engine and the reviewers line, the verdict, Reviewed, the coverage line |

#### Scenario: A later step leaves something to do

- **GIVEN** a Diagnosis whose summary asks nothing of a person
- **WHEN** an unattended Step 3.4 adds the Vagueness Pre-check with a `#### Layer V Deferred Record`
- **THEN** the summary asks a person to look at it, in the same write

##### Example: what the summary asks then

| The item before | What is added | The item after |
| --- | --- | --- |
| 沒有, or Nothing or None in English | a deferred record | the sentence about it, in the language of the item |
| another sentence | a deferred record | the sentence about it, then the other one |
| that sentence already | a deferred record | the same |
| 沒有 | a Vagueness Pre-check without the record | 沒有 |
| 沒有 | a sentence the caller gives (Proposed Corrections) | that sentence |
| there is no summary | a deferred record | there is no summary |
| one with the colon within the bold label, one behind `*`, or any above a fold with an open `<details>` in it | a deferred record | as it was; the record is added, and one line says that the summary was not changed |

<!-- @trace
source: idd-352-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/references/plain-summary.md
  - plugins/issue-driven-dev/scripts/lib/summary_fold.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/plain-summary/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh
  - plugins/issue-driven-dev/scripts/tests/baseline-tag-guard/test.sh
-->

---
### Requirement: The fold has one form, and what is added later keeps it

The fold SHALL be written as `<details>` and `<summary>name</summary>` on two lines, a blank line after them, and a blank line before and after `</details>`. Its name SHALL be one of the three above, or in English `Original text and details`, `Full diagnosis`, `Review details`. The fold of an issue body SHALL hold no other HTML.

The function `folds` in `scripts/lib/current_status_splice.py` SHALL be the one reader of the fold. It takes the structure from the Markdown parser the plugin pins, so a tag in a code block or a code span is text, and a closing tag ends the `<details>` opened last. A fold without a blank line above its `</details>` SHALL be read all the same, since GitHub ends it there too. When the `python3` that runs `scripts/lib/summary_fold.py` or `scripts/clarity-rows.py` lacks that parser, the first `python3` on PATH that has it SHALL read the fold; when none has, they SHALL print no text and say what is missing.

The quotation of a discussion post SHALL stand below the fold, under a heading of its own and word for word, whatever it holds: below the fold the text of somebody else cannot end it. A quotation of another source that holds HTML stands there too; it is not changed for the rule that the fold holds no other HTML. `idd-update` treats such a body like every other one with HTML above Current Status.

The block that `idd-diagnose` Step 3.4 adds to a Diagnosis after it was posted SHALL become the last section in the fold, above the `</details>` that closes it. A Diagnosis without this fold SHALL get the block at its end.

`/idd-edit --correct` of a section that holds a line of the fold SHALL refuse a replacement after which another `<details>` is open below the section than before, so one that leaves out the `<details>` or the `</details>`. It does not check the `<summary>` line: without it the replacement is written, and `idd-update` refuses that body until the line is back. `/idd-edit --replace --section` checks neither.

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
| names `<details>` or `</details>` in code in the fold: a block, one in a list item or in a quote, a span, one over two lines | above the `</details>` of the fold |
| has no blank line above the `</details>` of the fold | above it |
| has no fold, or a `<details>` with another name | at the end |
| shows the fold in a code block only, or never closes it | at the end |
| has the fold, and the first `python3` on PATH has no parser for Markdown while a later one has | above the `</details>` of the fold |
| has the fold, and no `python3` on PATH has the parser | nowhere: exit 4, and nothing is printed |

#### Scenario: An issue from a discussion

- **GIVEN** a post of somebody else with `</details>` in its text
- **WHEN** `/idd-issue --from-discussion` builds the body
- **THEN** the post cannot end the fold: it stands below it, word for word

##### Example: where the quotation goes

| The post | The body |
| --- | --- |
| has no HTML, or names a tag in code only | the summary, the fold with the other sections, then `## Provenance` with the post |
| has a `</details>`, a `<details>` or an HTML comment | the same |
| has a `</details>` below twelve levels of lists or twenty of quotes, or in a block the parser does not know | the same |

#### Scenario: A section next to the fold is corrected

- **WHEN** `/idd-edit issue:<N> --correct` replaces the summary of an issue body, or the last section in its fold
- **THEN** it refuses a replacement that leaves out the `<details>` or the `</details>` of that section

##### Example: which replacement is written

| Section | The replacement | Written |
| --- | --- | --- |
| `## 摘要` | ends with `<details>` and `<summary>…</summary>` | yes |
| `## 摘要` | the new items only | no, exit 6 |
| `## 摘要` | ends with `<details>`, without the `<summary>` line | yes, and then `idd-update` refuses the body |
| the last one in the fold | ends with `</details>` | yes |
| the last one in the fold | the new text only | no, exit 6 |
| another one in the fold | the new text | yes |

<!-- @trace
source: idd-352-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/references/plain-summary.md
  - plugins/issue-driven-dev/references/discussions-intake.md
  - plugins/issue-driven-dev/scripts/lib/current_status_splice.py
  - plugins/issue-driven-dev/scripts/lib/summary_fold.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/plain-summary/test.sh
  - plugins/issue-driven-dev/scripts/tests/plain-summary/random_folds.py
  - plugins/issue-driven-dev/scripts/tests/baseline-tag-guard/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
-->

---
### Requirement: The summary of a verify report does not change what the gate reads

`scripts/verify-gate.py` SHALL give the same answer for a report with the summary and the fold as for the same report without them. For this the lines it reads from the top level (the reviewers line, the verdict, Reviewed and the coverage line) SHALL stand outside the fold, and `### Process Gaps` SHALL stand below it. The summary SHALL use no words the gate reads: none that it takes for a verdict or a class at the beginning of an item or its label, no line that begins with a count of requirements (`N / M requirements addressed`), no count of reviewers (`N / M reviewers`), neither `Process Gaps` nor `cross-model pass incomplete`, and nothing that says that a reviewer failed or that somebody stood in for one. `references/plain-summary.md` gives examples of such words, and a sentence that is safe; which words count is decided by `scripts/verify-gate.py` and `scripts/lib/quotaseat.py`.

`scripts/verify-round.py check`, which `idd-verify` runs before it posts the report, SHALL refuse a report that GitHub renders and the gate cannot read, for example one whose summary has a second verdict. Words that leave the report readable it does not refuse: they make the round count as degraded, or keep the gate from seeing that only the cross-model seat is missing.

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
| the summary counts the requirements within a sentence | clean, 0 / 0 / 2 |
| a line of the summary begins with that count | unparseable |
| the summary names Process Gaps | clean, and the round counts as degraded |

##### Example: where Process Gaps stands

| `### Process Gaps` with the one line about the cross-model seat | `only_quota_gap` |
| --- | --- |
| right below the fold | true |
| right above the fold | false |

##### Example: what the summary may say about a missing review

The report of the example above, with `### Process Gaps` in its place.

| The summary says | `only_quota_gap` |
| --- | --- |
| 有一位審查者沒有交出結果。 | true |
| One review is missing. | true |
| one reviewer did not return a result, one reviewer gave no result, or the seat failed | false |
| 5 / 6 reviewers | false |
| a self review, or 代審 | false |

<!-- @trace
source: idd-352-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/references/plain-summary.md
  - plugins/issue-driven-dev/references/external-agent-delegation.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/plain-summary/test.sh
-->
