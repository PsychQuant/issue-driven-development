## ADDED Requirements

### Requirement: A finding that needs a maintainer's decision stops the run

The Action column of a Findings table SHALL accept a fifth value, `Needs decision`: a finding that stands and whose fix would change the scope a Decision lists or the limit it accepts. A report with such a row SHALL NOT be clean: its verdict is FAIL, its verdict line states how many there are, and a PASS verdict or a missing count SHALL make it `unparseable`. The gate SHALL report the count and, for each row, its number and what it says.

When the newest round has such a row, `next` SHALL answer `stop` with `merge: false`, with or without a stop mode and whatever round it is, and the reason SHALL name the rows. `idd-all` SHALL make no further fix pass, SHALL open the pull request as for any round that is not clean (a security vulnerability among the Blocking or Needs decision rows aborts instead), and SHALL list each row among the action items of the run report. The close stage SHALL NOT merge on such a report. After the maintainer's Decision comment a new `/idd-all` run goes on with the issue and counts its rounds from one.

#### Scenario: Verify finds that the change is wider than the Decision

- **GIVEN** an unattended run whose first verify round has one `Needs decision` row
- **WHEN** `next` is asked
- **THEN** the run stops, the pull request is open and not merged, and the report lists the row as an action item

##### Example: a Needs decision row in the verify gate

| Verdict line | Row | Status |
| --- | --- | --- |
| FAIL, states 1 needs decision | in the Findings table | not_clean |
| PASS, states 1 needs decision | in the Findings table | unparseable |
| FAIL, does not state it | in the Findings table | unparseable |
| FAIL | a line outside the table starts with the words | unparseable |

##### Example: next when a finding needs a decision

| Stop mode | Round | `decision` | `merge` |
| --- | --- | --- | --- |
| none | 1 of 2 | stop | false |
| `early` | 1 | stop | false |
| `exhaustive-blocking` | 1 | stop | false |
| `exhaustive-all` | 1 | stop | false |

## MODIFIED Requirements

### Requirement: Verify gate parsing fails closed

The verify gate SHALL read the verify master comment as GitHub renders it (the comment's `body_html`), so that every table a person sees on GitHub is a table the gate reads and nothing GitHub hides is read, and SHALL report exactly one of `clean`, `not_clean`, or `unparseable`, together with the counts of Blocking, In-scope fix, Follow-up and Rejected findings, the count of Follow-up findings of severity CRITICAL, HIGH, P0 or P1, and whether the verify ran degraded (`process_gaps`: the words `process gaps` or `cross-model pass incomplete` anywhere in the visible text, in any case, or a reviewers line that says fewer reviewers completed than were dispatched). Every line of visible text counts — in a paragraph, a list item, a heading, a summary or raw text in a details block — except code blocks. It SHALL report `unparseable` when the verdict line or the classification table cannot be found, when there is more than one verdict-like line outside table cells or the verdict line is inside a quote, list or details block (verdict-like: a line that opens with a bold upper-case word, also after an emoji or inside italics; a line that starts with PASS, PASSED, FAIL, FAILED or CONDITIONAL in upper case; a line that starts with a `Verdict:` label; a heading that holds one of those words), when a line, a heading or a bold label outside the tables starts with a class name (Blocking, In-scope fix, Follow-up, Rejected, Needs decision, plural forms and any case included, also after an emoji), when a table has a `Severity` column and no `Action` column, when a PASS report does not carry exactly one line `X / Y reviewers completed` with Y above zero and X not above Y, when a classification value is not one of Blocking, In-scope fix, Follow-up, Rejected or Needs decision, when the verdict is PASS while the table contains a Blocking finding, when the verdict is FAIL while the table has no Blocking, In-scope fix or Needs decision finding, when a cell naming one of the five classes stands in a table without an `Action` column or a line of text with pipes names one outside any table, when a table header ends in a decorated `Action`, when the verdict line does not state its blocking count, states counts that differ from the tables (findings tables inside a details block count), or omits the rejected count while the tables have a Rejected finding, when a table has an `Action` column that is not its last column, when a PASS report has no coverage line, more than one, or one that says fewer requirements were addressed than exist, and, when the commit to be merged is given, when the report does not carry exactly one top-level `**Reviewed**` line whose head is that full commit and, when a base is given, whose range starts at that base. It SHALL report `clean` only when the verdict is PASS, the tables hold no Blocking finding and every In-scope fix finding has severity LOW, INFO or P3; it SHALL report `not_clean` when the verdict is FAIL or an In-scope fix finding of any other severity remains (decision of 2026-11-10, comment 6761657951: a merge is held by Blocking findings and by In-scope fix findings above LOW, not by LOW ones). The severity of a row is the most severe severity word in its Severity cell, in the order CRITICAL, P0, HIGH, P1, MEDIUM, P2, LOW, P3, INFO; an In-scope fix or Follow-up row whose Severity cell has no such word is `unparseable`. The count of In-scope fix findings that did not hold the merge SHALL be reported as `low_in_scope`. The same verdict words and class names in the middle of a sentence are not read (a named limit: the gate reads where a line starts, not what a sentence means). A Rejected finding, a serious Follow-up finding and a degraded verify do not change the status; the close stage stops on them. `idd-all` SHALL treat `unparseable` exactly like a failed guardrail: no merge, no close, and the reason in the run report.

#### Scenario: Classification table is missing

- **WHEN** the gate reads a verify comment whose verdict line says PASS but which has no classification table
- **THEN** the gate reports `unparseable` with the reason that the table was not found, and `idd-all` stops at verified

#### Scenario: Verdict contradicts the table

- **WHEN** the gate reads a verify comment whose verdict line says PASS and whose table has one Blocking row
- **THEN** the gate reports `unparseable` with the reason that the verdict contradicts the table

#### Scenario: A second verdict or a finding outside the table

- **GIVEN** a report whose verdict line says PASS with 0 blocking, an empty findings table, complete coverage and `6 / 6 reviewers completed`
- **WHEN** one more block is added to it
- **THEN** the gate reports the status in the table below

##### Example: the added block and the status

| Added block | status |
| --- | --- |
| nothing | clean |
| `❌ **FAIL** — 2 blocking` | unparseable |
| `***FAIL***` | unparseable |
| `Verdict: FAIL` | unparseable |
| `FAIL — the cross-check did not hold` | unparseable |
| the heading `## Verify: #42 — round 2 → FAIL` in place of `## Verify: #42` | unparseable |
| `### Blocking findings (2)` and a list | unparseable |
| `### ❌ Blocking` and a list | unparseable |
| `- Blocking: the merge is wrong` | unparseable |
| `**Blocking finding**: the merge is wrong` | unparseable |
| `### Follow-ups` and a list | unparseable |
| a table `# / Severity / Finding` with a CRITICAL row | unparseable |
| a sentence: 第 1 輪判定 FAIL，那一輪的 2 項 Blocking 都已修 | clean |

#### Scenario: A degraded verify is reported

- **GIVEN** a report that is otherwise clean
- **WHEN** the gate reads its reviewers line and looks for the degraded markers
- **THEN** it reports the values in the table below

##### Example: reviewers line, markers and the result

| Reviewers line | Marker in the report | status | `process_gaps` |
| --- | --- | --- | --- |
| `6 / 6 reviewers completed` | none | clean | false |
| `5 / 6 reviewers completed` | none | clean | true |
| `6 / 6 reviewers completed` | `### Process gaps` | clean | true |
| `6 / 6 reviewers completed` | `### ⚠ Process Gaps` | clean | true |
| `6 / 6 reviewers completed` | `**Process Gaps**: …` | clean | true |
| none | none | unparseable | — |
| `0 / 0 reviewers completed` | none | unparseable | — |
| `7 / 6 reviewers completed` | none | unparseable | — |
| two reviewers lines | none | unparseable | — |

#### Scenario: Low in-scope findings do not hold a merge

- **GIVEN** a report whose verdict line says PASS, with 0 Blocking findings and complete coverage
- **WHEN** the gate reads the Severity cells of its In-scope fix rows
- **THEN** it reports the status in the table below

##### Example: status by the In-scope fix rows

| Severity cells of the In-scope fix rows | status | `low_in_scope` |
| --- | --- | --- |
| no In-scope fix row | clean | 0 |
| `LOW` | clean | 1 |
| `INFO`, `LOW`, `P3` | clean | 3 |
| `MEDIUM` | not_clean | 0 |
| `LOW`, `HIGH` | not_clean | 1 |
| `LOW (one reviewer says HIGH)` | not_clean | 0 |
| `P2` | not_clean | 0 |
| `soon` | unparseable | — |
