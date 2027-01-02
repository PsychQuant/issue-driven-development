# idd-clarify Specification

## Purpose

Define the `/idd-clarify` skill — the composable primitive that scans an existing GitHub issue body for terminology / ambiguity / missing-context gaps and emits a `### Clarity Surface` annotation block. The skill is the third IDD quality axis (terminology / semantic accuracy alongside IC_R007 verbatim source preservation and IC_R010 confidence-tagged routing). Standalone primitive — also delegated by `/idd-issue` Step 4.6 (mandatory auto-invoke on issue creation) and gated by `/idd-diagnose` Step 0.5 (hard refuse + reason-pattern accept for unattended-auto-deferred rows per #137 v2.74.0+).

Two invocation modes: **scan mode** (no `--status` flag — emits annotation block) and **update mode** (`--status resolved|dismissed=<idx>,<reason>` — mutates a single row's status enum). v2.74.0+ adds Step 4.8.A unattended detection (Path D from #137): when `is_unattended` of `scripts/lib/unattended-state.sh` says so (the `IDD_ALL_UNATTENDED` variable, then the state file of an unattended run; a terminal on standard input is not tested, #222), scan mode emits `deferred` rows with reason literal cited from `rules/append-vs-modify.md` § Reason pattern registry (`unattended-auto-Step-4.6-deferred`) instead of `surfaced`, enabling unattended chain to proceed-with-warn instead of silent break at downstream Step 0.5 gate.

Sourced from #135 (initial composable primitive) + #137 (unattended-mode contract codification + spec creation).

## Requirements

### Requirement: /idd-clarify SHALL operate in two dispatch modes (scan / update)

The `/idd-clarify` skill SHALL dispatch on presence of `--status` flag at invocation time. Without `--status` → scan mode: parse issue body for terminology / ambiguity / missing-context candidates against the terminology library; emit `### Clarity Surface` annotation block at issue body tail, and then, with a person present, ask the unanswered rows (requirement "The unanswered rows are asked where a person can answer"). With `--status action=row[,reason]` → update mode: locate the named row and mutate only its status enum field, preserving all other row content; the summary of the body follows in the same write (requirement "The summary of an issue body follows its Clarity rows"). `--status` MAY be given several times; every one SHALL be kept, and they SHALL be written in one write or not at all. A `--status` without a value SHALL be refused, not read as scan mode. Update mode SHALL ask nothing: it is the interface for scripts and other non-interactive use, a thin wrapper of `scripts/clarity-rows.py apply`.

#### Scenario: Scan mode without status flag

- **WHEN** `/idd-clarify #42` is invoked with no `--status` flag
- **THEN** the skill SHALL execute scan mode and emit a `### Clarity Surface` block to the issue body

#### Scenario: Update mode with status flag

- **WHEN** `/idd-clarify #42 --status resolved=2,user-confirmed-canonical-term` is invoked
- **THEN** the skill SHALL execute update mode, locate row 2 in the existing `### Clarity Surface` block, and change its status from previous value to `resolved` with the reason field set

#### Scenario: Several rows in one call

- **WHEN** `/idd-clarify #42 --status resolved=1,a --status dismissed=3` is invoked
- **THEN** both rows change in one write, and when one of the two cannot be applied neither is written

##### Example: every --status reaches the helper

| Arguments | `STATUS_ARGS` after Step 1 |
| --- | --- |
| `#8 --status 'resolved=1,a b' --status dismissed=3` | `--status`, `resolved=1,a b`, `--status`, `dismissed=3` |
| `#8 --status` | `--status` and an empty value: update mode, and the helper refuses it |
| `#8` | empty: scan mode |

<!-- @trace
source: idd-352-fix3
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/clarity-rows/test.sh
  - plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh
-->

---
### Requirement: Scan mode SHALL detect three classes (terminology / ambiguity / missing-context)

Scan mode SHALL examine the issue body for three distinct gap categories: (1) terminology — domain terms matching the canonical library's source-term + context pattern; (2) ambiguity — phrases with multiple plausible interpretations or critical under-specified variables; (3) missing-context — analysis or implementation requirements naming inputs whose source is not declared. Each detected candidate becomes a row in the emitted `### Clarity Surface` table with status field set to `surfaced` (attended) or `deferred` (unattended, per Step 4.8.A).

#### Scenario: Terminology candidate detected

- **WHEN** scan mode finds a body excerpt matching a library entry (e.g. body says "particularly important variables" and library lists this as source-term in context "MLM analysis", suggested canonical "feature importance")
- **THEN** the emitted row SHALL contain `terminology | "<quoted excerpt>" | feature importance | surfaced` (attended) or `terminology | "<quoted excerpt>" | feature importance | deferred | unattended-auto-Step-4.6-deferred` (unattended per Step 4.8.A)

#### Scenario: Empty surface case

- **WHEN** scan mode finds no candidates in any of the three classes
- **THEN** the skill SHALL still emit a `### Clarity Surface` block containing a single row `(none) | — | no issues detected | passed`, ensuring downstream `/idd-diagnose` Step 0.5 gate can distinguish "never ran clarify" from "ran and passed"

---
### Requirement: Step 4.8.A SHALL detect unattended mode and write deferred rows with registry-cited reason

In scan mode, Step 4.8.A SHALL execute before Step 5a and decide whether the invocation is unattended with `is_unattended` of `scripts/lib/unattended-state.sh`, the one detector of `references/unattended-contract.md`: the `IDD_ALL_UNATTENDED` environment variable first, then the state file an unattended `/idd-all` run writes, with the freshness check that function carries. Standard input that is not a terminal SHALL NOT count as unattended: the Bash tool of the harness never has one (#222), so a run decided by it would always be unattended. When detected as unattended, Step 5a SHALL write each detected row with `status=deferred` and `reason` field set to the literal `unattended-auto-Step-4.6-deferred` cited from `plugins/issue-driven-dev/rules/append-vs-modify.md` § Reason pattern registry, instead of writing `surfaced`. The unattended variant SHALL use the 5-column table schema (Type / Source / Question for you / Status / Reason).

#### Scenario: Unattended detection via env var

- **WHEN** `IDD_ALL_UNATTENDED=1 /idd-clarify #42` is invoked
- **THEN** Step 4.8.A SHALL set `IS_UNATTENDED=true` and Step 5a SHALL emit detected rows with `status=deferred` + `reason=unattended-auto-Step-4.6-deferred`

#### Scenario: Unattended detection via the state file of an unattended run

- **WHEN** `/idd-clarify #42` is invoked without `IDD_ALL_UNATTENDED`, in a repository where an unattended `/idd-all` run wrote its state file
- **THEN** Step 4.8.A SHALL set `IS_UNATTENDED=true` and behave the same as the env var case

#### Scenario: Standard input without a terminal is attended

- **WHEN** `/idd-clarify #42 < /dev/null` is invoked with `IDD_ALL_UNATTENDED` unset and no state file of an unattended run
- **THEN** Step 4.8.A SHALL set `IS_UNATTENDED=false` and Step 5a SHALL emit rows with `status=surfaced` using the 4-column schema (no Reason column)

##### Example: how Step 4.8.A decides

| `IDD_ALL_UNATTENDED` | state file of an unattended run | standard input | `IS_UNATTENDED` |
| --- | --- | --- | --- |
| `1` | none | not a terminal | `true` |
| unset | none | not a terminal | `false` |
| unset | written by `mark_unattended` | not a terminal | `true` |
| unset | cleared again by `clear_unattended` | not a terminal | `false` |


<!-- @trace
source: idd-428-clarify-spec-drift
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-path-refs/test.sh
  - plugins/issue-driven-dev/scripts/tests/clarify-unattended/test.sh
-->

---
### Requirement: Reason literal SHALL cite the central registry

The unattended-mode reason literal SHALL be cited from `plugins/issue-driven-dev/rules/append-vs-modify.md` § Reason pattern registry. The literal SHALL appear in that registry exactly once as the single source of truth. SKILL.md implementations SHALL reference the literal by cite (with cross-link to the registry section), not by inline duplication that would risk typo drift between sites.

#### Scenario: Registry contains exactly one literal definition

- **WHEN** `grep -c "unattended-auto-Step-4.6-deferred" plugins/issue-driven-dev/rules/append-vs-modify.md` is run
- **THEN** the result SHALL equal `1`

#### Scenario: Implementing skills cite the registry

- **WHEN** `/idd-clarify` SKILL.md Step 4.8.A is read
- **THEN** the SKILL.md SHALL contain a cite reference to `rules/append-vs-modify.md` § Reason pattern registry rather than embedding the literal as a standalone constant detached from the registry

---
### Requirement: Update mode SHALL preserve IC_R007 verbatim discipline

Update mode SHALL modify only the status enum field of the named rows. The skill SHALL NOT alter the Source quoted excerpt (IC_R007 verbatim preservation), Type field, Question for you field, or any other row content. Update mode SHALL NOT alter any other row beyond the named ones, nor any issue body content outside the `### Clarity Surface` blocks, with one exception: the item of the summary that says what a person has to do (requirement "The summary of an issue body follows its Clarity rows"). The same holds for the answers written after the rows were asked.

The rows are written by `scripts/clarity-rows.py` (requirement "One helper lists the unanswered rows and writes several back at once"). This requirement names the third column by the name the skill writes since #294 (`Question for you`), and the suite `clarify-question-column` checks that column in the examples of the skill.

#### Scenario: Update mode preserves Source field

- **WHEN** `/idd-clarify #42 --status resolved=2,reason text` is invoked and row 2 has Source `"particularly important variables in MLM"`
- **THEN** after invocation, row 2 Source SHALL still be `"particularly important variables in MLM"` verbatim — only the Status field SHALL change to `resolved`

#### Scenario: Update mode does not affect other rows

- **WHEN** update mode targets row 2, and rows 1 and 3 exist in the block
- **THEN** rows 1 and 3 SHALL remain unchanged in all fields after the update completes

##### Example: what an answer changes

| The body | Changed by an answer to row 2 |
| --- | --- |
| has no summary | the Status cell of row 2 |
| has a summary, and row 2 is the last one without an answer | that cell, and the item of the summary |

<!-- @trace
source: idd-352-fix3
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/clarity-rows.py
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/clarity-rows/test.sh
-->

---
### Requirement: Step 4.6 mandatory auto-delegation from /idd-issue

`/idd-issue` Step 4.6 SHALL auto-delegate to `/idd-clarify $NEW_ISSUE_NUMBER --repo $GITHUB_REPO` after the issue is created and before Step 4.7 Sister Sweep, unless `--multi-finding` mode is active. This delegation SHALL be mandatory (not advisory) per #135 v4 design D2. Failure of `/idd-clarify` SHALL NOT silently bypass — when the user can write to the repository of the issue, `/idd-issue` SHALL emit a deferred placeholder row into the issue body so downstream `/idd-diagnose` Step 0.5 gate catches the gap. When the user cannot write to that repository, neither the `### Clarity Surface` block nor the placeholder is written into the body (capability `third-party-target`, requirement "The Clarity Surface stays out of an issue the user cannot write to"); `/idd-issue` then says in its output that the Clarity step did not complete.

With a person present the delegated `/idd-clarify` SHALL ask the unanswered rows at once, as a standalone scan does, and Step 4.7 SHALL start after that. The issue exists by then, so this is no confirmation of its creation. A row left for later, a question nobody answered and answers that could not be written are no failure of `/idd-clarify`: no placeholder row is added for them, and the report of `/idd-issue` lists the rows that are still unanswered.

#### Scenario: Auto-delegation succeeds

- **WHEN** `/idd-issue` creates issue #50 with a text-based source in a repository the user can write to
- **THEN** `/idd-issue` Step 4.6 SHALL invoke `/idd-clarify #50 --repo <that repository>` automatically, and the resulting `### Clarity Surface` block SHALL appear in the issue body

#### Scenario: The rows of a new issue are asked

- **WHEN** `/idd-issue` creates an issue with a person present and the delegated scan writes two `surfaced` rows
- **THEN** both are asked before Step 4.7, and a row left for later stays `surfaced` without a deferred placeholder

#### Scenario: Auto-delegation skipped in multi-finding mode

- **WHEN** `/idd-issue source.docx` triggers multi-finding mode (≥2 findings detected)
- **THEN** Step 4.6 SHALL NOT auto-delegate (per #135 v4 design D3 — cost prevention to avoid N × prompt multiplication)

##### Example: the delegation passes the repository of the issue

- **GIVEN** the Step 4.6 block of `idd-issue`
- **WHEN** its Skill call is read
- **THEN** the arguments are the new issue number followed by `--repo $GITHUB_REPO`


<!-- @trace
source: idd-363-cross-target-no-trace
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/references/third-party-target.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/dashboard-comment.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/target-place/test.sh
  - plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh
-->

---
### Requirement: Source preservation guard SHALL apply across all modes

`/idd-clarify` SHALL NOT modify source blockquotes (lines beginning with `>`) per IC_R007 verbatim preservation, and SHALL NOT modify any existing `### ` heading content beyond emitting its own `### Clarity Surface` block at the body tail. Scan mode appends; update mode modifies only the targeted row's status field within its own emitted block. The one other thing either mode changes is the item of the summary that says what a person has to do (requirement "The summary of an issue body follows its Clarity rows").

#### Scenario: Source blockquote untouched

- **WHEN** scan mode runs on an issue whose body contains `> verbatim user statement`
- **THEN** the blockquote SHALL appear unchanged in the body after scan mode emits its `### Clarity Surface` block

#### Scenario: Pre-existing heading untouched

- **WHEN** scan mode runs on an issue whose body contains `## Problem` and `## Expected` sections
- **THEN** both sections SHALL appear unchanged in the body after scan mode emits its `### Clarity Surface` block at the body tail

<!-- @trace
source: idd-352-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/clarity-rows.py
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/clarity-rows/test.sh
-->

---
### Requirement: idd-clarify takes the repository of the issue from --repo

`/idd-clarify` Step 1 SHALL read `--repo VALUE` and `--repo=VALUE` under bash and zsh, and SHALL stop with exit code 64 when the flag has no value. When `--repo` was given, Step 2 SHALL take the repository from it through `scripts/target-place.py name`, SHALL NOT read the configuration or the `origin` of the current directory, and SHALL NOT require the current directory to be a git repository; a value that is not a repository SHALL stop the skill. Without `--repo`, Step 2 resolves the repository from the current directory as before, and a directory that is not a git repository still stops it.

#### Scenario: an issue of another repository, from a clone of an unrelated one

- **WHEN** `/idd-clarify #422 --repo o/r` runs in a clone of `x/y`
- **THEN** issue 422 of `o/r` is read, and issue 422 of `x/y` is neither read nor written

##### Example: --repo names the repository of the issue

| arguments, current directory | result |
| --- | --- |
| `#8 --repo o/r` | Step 1: `NUMBER=8`, `REPO_FLAG=o/r` |
| `--repo=o/r #8` | Step 1: the same |
| `#8 --status resolved=1,ok --repo o/r` | Step 1: `REPO_FLAG=o/r`, `STATUS_ACTION=resolved` |
| `#8 --cwd /x` | Step 1: `REPO_FLAG` empty, `CWD_FLAG=/x` |
| `#8 --repo`, or `--repo= #8` | Step 1 stops with 64 and an `ABORT` line |
| `--repo them/up`, a folder that is not a git repository | Step 2: the repository is `them/up` |
| `--repo them/up`, a clone of `mine/other` | Step 2: the repository is `them/up` |
| `--repo 'not a repo'` | Step 2 stops |
| no `--repo`, a folder that is not a git repository | Step 2 stops with "not a git repo", as before |
| no `--repo`, a clone of `mine/other` | Step 2: the repository is `mine/other`, as before |

- **GIVEN** the row
- **WHEN** the block of the step runs, in bash, in `/bin/bash` 3.2 and in zsh
- **THEN** the result is the one of the row

<!-- @trace
source: idd-363-cross-target-no-trace
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/references/third-party-target.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/dashboard-comment.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/target-place/test.sh
  - plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh
-->

---
### Requirement: A new block holds only values the readers know

Before `/idd-clarify` writes a new `### Clarity Surface` block, it SHALL give that block to `scripts/clarity-gate.py --check-block` and SHALL write it only when the command exits 0. The command SHALL exit 0 only when the text is one block with one table, the text holds nothing but the block (nothing before its heading, nothing after its end), the table has exactly one `Type` and exactly one `Status` column and at least one row, every Type is exactly `terminology`, `ambiguity`, `missing-context` or `(none)`, and every Status is one of the five values that the gate of `/idd-diagnose` reads (`surfaced`, `deferred`, `resolved`, `dismissed`, `passed`). Otherwise it SHALL exit 1 and name each fault on its error output, with the row and the value. It SHALL NOT rewrite a value: the skill corrects the block and runs the check again.

#### Scenario: the model writes a type of its own

- **GIVEN** a scan that wrote the row `| **Terminology — x** | … | open |`
- **WHEN** the check runs
- **THEN** it names row 1 with its Type and its Status, nothing is written to the issue, and the skill writes `terminology` and `surfaced`

##### Example: what the check of a new block refuses

| block | exit |
| --- | --- |
| one row of each of the three types, `surfaced` | 0 |
| the row `(none)`, `passed` | 0 |
| the five columns of an unattended run, `deferred` with its reason | 0 |
| a Type in bold with a suffix | 1, names the row |
| a Type outside the list | 1 |
| the Status `open` | 1 |
| no table, no Status column, no row, or no block | 1 |
| two Status columns | 1 |
| a section after the block, or text before it | 1 |

---
### Requirement: The row lookup reads a body with CRLF line ends

`/idd-clarify --status` SHALL find a row by its position also when the lines of the issue body end in CRLF, as they do after an edit in the browser.

#### Scenario: a body edited in the browser

- **WHEN** the body has CRLF line ends and `--status resolved=2` is given
- **THEN** the second row of the table is found, and no row of the section after the block

No executable check: the test runs the two statements cut out of the skill as they are written (suite `clarity-block-and-row`, group E); it carries no marker because this requirement has no Example.

---
### Requirement: idd-clarify reads every argument in bash and zsh

`/idd-clarify` Step 1 SHALL read every argument it is given under both bash and zsh, including the value that follows `--status` or `--cwd`, so a trailing flag is never dropped.

#### Scenario: A trailing status update under zsh

- **GIVEN** the Step 1 block run under zsh
- **WHEN** the arguments are `#8 --status resolved=2,checked`
- **THEN** the issue, the action, the row and the reason are all read, as under bash

##### Example: idd-clarify reads the last argument in both shells

| Arguments | Under bash and under zsh |
| --- | --- |
| `#8 --status resolved=2,checked` | `NUMBER=8`, `STATUS_ACTION=resolved`, `STATUS_ROW_IDX=2`, `STATUS_REASON=checked` |
| `--cwd=/tmp/x #8` | `NUMBER=8`, `CWD_FLAG=/tmp/x` |
| `#8 --status dismissed=3` | `STATUS_ACTION=dismissed`, `STATUS_ROW_IDX=3`, `STATUS_REASON=` (empty) |
| `#8 --cwd /tmp/x` | `NUMBER=8`, `CWD_FLAG=/tmp/x` |
| `#8 --cwd '#scratch'` | `NUMBER=8`, `CWD_FLAG=#scratch` (the value is taken, not read as an issue number) |

---
### Requirement: A block of the skill that stops, stops by itself

Every bash block of `/idd-clarify` that calls `abort` SHALL define it above the first call, print the message on stderr, and exit non-zero: 64 in the argument block, 1 in the others. No line after the call SHALL run.

#### Scenario: no issue number

- **WHEN** `/idd-clarify` is called without an issue number, or with `#12abc`
- **THEN** the argument block exits 64 and no later line of it runs

#### Scenario: a row that is not a number

- **WHEN** update mode is called with a row that is not a number
- **THEN** the block exits non-zero before a new status is computed

##### Example: the argument block stops by itself

| arguments | exit | later lines run |
| --- | --- | --- |
| none | 64 | no |
| `#12abc` | 64 | no |

<!-- @trace
source: idd-437-abort-defined
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/idd-tree-lock.sh
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - .github/workflows/tests.yml
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/references/cross-repo-cwd.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh
  - plugins/issue-driven-dev/scripts/tests/skill-abort-defined/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-tree-lock/test.sh
-->

---
### Requirement: One helper lists the unanswered rows and writes several back at once

`scripts/clarity-rows.py` SHALL be the one program that lists the unanswered rows of an issue body and the one that writes their Status cells. The body comes on standard input; it reads and writes nothing on GitHub.

Rows SHALL be numbered from 1 over the whole body: the data rows of the first table of the first `### Clarity Surface` block, then those of every further table with a Status column, in that block and in later ones. A second scan adds a second block and the gate reads both, so a row of either has a number.

`list --issue N` SHALL take the verdict from `scripts/clarity-gate.py`. When the gate proceeds, or refuses and no row can be asked, it SHALL print what the gate printed and exit as the gate did (0 or 1). Otherwise it SHALL exit 10 and print `clarity #N: ASK=a OTHER=b` and one JSON object for each row the gate counts as unresolved and that has a Status cell: its round (at most four rows each), number, identifier, type, source, question and status. In a block whose header has no `Question for you` column (written before #294) the question is the cell of the `Suggested canonical` column. A row deferred with the registered reason does not stop the gate and SHALL NOT be listed. Exit 10 is not a pass. Text of the issue SHALL be printed without control characters.

`apply` SHALL take either `--status action=row[,reason]`, once or several times, or `--answers FILE`, a JSON list of entries with row, identifier, action (`resolved`, `dismissed` or `later`) and, except for `later`, a reason. It SHALL print the new body, in which only the Status cells of the rows that were answered differ, and the summary as requirement "The summary of an issue body follows its Clarity rows" says; `later` SHALL leave its row as it is. It SHALL be all or nothing: when one entry is refused, no body is printed. It SHALL exit 2 on usage or a file of another form, 3 without a block, 4 for a row that does not exist, and 5 when the identifier is not that of the row as it now stands, so that an answer lands neither on another row nor on one that was answered in the meantime.

#### Scenario: Rows of two blocks are answered in one write

- **GIVEN** a body with two `### Clarity Surface` blocks and five unanswered rows
- **WHEN** the rows are listed and an answers file with some of them is applied
- **THEN** the rows are numbered on over both blocks, the fifth is in the second round, and one new body holds every answer

##### Example: what the helper lists

| body | exit | listed |
| --- | --- | --- |
| rows 1 to 4: `surfaced`, `resolved …`, `surfaced`, `open`; in a second block rows 5 and 6: `surfaced`, `deferred` | 10 | 1, 3, 4, 5 in round 1, and 6 in round 2 |
| all rows resolved, or no block | 0 | the output of the gate |
| only a row deferred with the registered reason | 0 | the output of the gate |
| a table without a Status column | 1 | the refusal of the gate |
| a row without a Status cell and a `surfaced` one | 10 | the second, with `OTHER=1` |
| a `surfaced` row under the older header `Type \| Source \| Suggested canonical \| Status` | 10 | the row, with the suggested word as its question |

##### Example: what the helper writes

The first body of the example above.

| entries | exit | result |
| --- | --- | --- |
| row 1 `resolved`, row 3 `later`, row 5 `dismissed`, with their identifiers | 0 | the Status cells of rows 1 and 5 change, nothing else |
| rows 1 and 3, and the question of row 3 has changed since | 5 | no body |
| rows 1 and 3, and row 1 was answered by somebody else since | 5 | no body |
| `later` for each row | 0 | the body as it was, byte for byte |
| `--status resolved=1,x --status resolved=9,x` | 4 | no body |
| an entry without an identifier, without a reason, or with the action `surfaced` | 2 | no body |

<!-- @trace
source: idd-352-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/clarity-rows.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/clarity-rows/test.sh
-->

---
### Requirement: The unanswered rows are asked where a person can answer

After scan mode wrote its block, `/idd-clarify` SHALL run Step 6.5, whether it was invoked by the user or delegated by `/idd-issue`. When `is_unattended_for` of `scripts/lib/unattended-state.sh` holds for the folder the run works in (the `--cwd` of the call, else the current folder), when that function cannot be loaded, or when the caller passed the `UNATTENDED MODE` directive, it SHALL ask nothing and read nothing. It SHALL ask nothing either when the user cannot write to the repository, because an answer would have no place; the block of the step checks that before it reads the body. An unattended `/idd-all` SHALL pass the directive to `/idd-issue` and `/idd-diagnose`, and `/idd-issue` SHALL hand it on to the `/idd-clarify` it delegates to, which is not told the folder of the run.

Otherwise it SHALL ask every row that `scripts/clarity-rows.py list` prints, with `AskUserQuestion`: one question for each row, at most four a round, each with a choice `later`. The choices for each type are in `references/clarity-questions.md`, the one text on how the rows are asked; when no plausible answer can be named, the question SHALL say why, and the answer is typed. A question that was dismissed, that nobody answered, or that could not be asked counts as `later`. The answers of all rounds SHALL be written in one write, through `scripts/gh-egress.sh`, which is told the logins the body mentioned when it was read, and no other.

`later` SHALL leave the row unanswered: it is no new status, and the gate of `/idd-diagnose` keeps refusing. Rows left for later SHALL NOT make `/idd-clarify` fail. When the write is refused or fails, the step SHALL say so and name the file that still holds the answers.

#### Scenario: The rows of a scan are asked

- **GIVEN** a scan that wrote two `surfaced` rows, with a person present
- **WHEN** Step 6.5 runs
- **THEN** both are asked in one round, and the answers are written to the issue at once

##### Example: after a scan

Both blocks of Step 6.5 run as written, with stand-ins for `gh` and `gh-egress.sh`.

| situation | exit | written |
| --- | --- | --- |
| a person is present, two unanswered rows | 10, both listed | not yet |
| `IDD_ALL_UNATTENDED=1` | 0, nothing read or listed | no |
| the marker of an unattended run is in the clone, the session elsewhere | 0, nothing read or listed | no |
| no write access | 0, the body is not read, nothing listed | no |
| the detector cannot be loaded | 0, nothing listed | no |
| the first `later`, the second `resolved` | 0 | the second |
| both `later` | 0 | no |
| both answered, the write is refused | 1, names the answers file | no |
| both answered, the body has an `@login` of its own | 0 | both |

#### Scenario: An unattended run hands its signal on

- **WHEN** an unattended `/idd-all` calls `/idd-issue` or `/idd-diagnose`, or an `/idd-issue` that got the directive delegates to `/idd-clarify`
- **THEN** the arguments of the call end with the `UNATTENDED MODE` line

##### Example: the calls that carry the directive

| text | says that the line is added |
| --- | --- |
| `idd-all` Phase 1 | yes, when unattended |
| `idd-all` Phase 2 | yes, when unattended |
| `idd-issue` Step 4.6 | yes, when its caller passed it |

---
### Requirement: The summary of an issue body follows its Clarity rows

An issue body may open with a summary that says what a person has to do (capability `plain-summary`). While a row of its `### Clarity Surface` has no answer (`surfaced`, `deferred` with any reason, a value the gate does not know, or no Status cell), that item SHALL begin with the sentence `ASK` of `scripts/clarity-rows.py`, in the language of the item; when every row has an answer the sentence SHALL be gone, and `沒有` or `Nothing` stands there when nothing else is left. An item whose text stands in a list below its line, directly or behind a blank line, and not on it, gets the sentence on that line, and an empty line again. When the sentence cannot be taken back, because the summary or the fold has another form by then, the answers SHALL be written all the same, the sentence stays, and one line on stderr SHALL say that the summary was not changed. Nothing else in the body SHALL change for it, and a body without such a summary SHALL stay as it is.

Whoever adds rows to an issue body SHALL pass the new body through `clarity-rows.py summary` in the same write: Step 6 of `/idd-clarify`, Step 4.6 of `/idd-issue` with its placeholder, and `/idd-issue --multi-finding`, which drafts the rows itself, before it creates the issue. `clarity-rows.py apply` SHALL do the same by itself, except when every entry is `later`. When the body has such a summary and no `python3` on PATH has the pinned Markdown parser, both SHALL exit 6 and print no body.

#### Scenario: The summary of the body follows the rows

- **GIVEN** an issue body whose summary asks nothing of a person
- **WHEN** a scan adds a `surfaced` row, and later the row is answered
- **THEN** the summary first asks a person to answer the rows, and then asks nothing again

##### Example: what the summary asks for

| The rows | The item before | The item after |
| --- | --- | --- |
| one is `surfaced`, `open`, or deferred with the registered reason | 沒有, or Nothing in English | `ASK` in that language |
| the same | another sentence | `ASK`, then the other sentence |
| some were answered by `apply`, one is left | `ASK` | `ASK` |
| all were answered by `apply` | `ASK`, or `ASK` and another sentence | 沒有, or the other sentence |
| `later` for each row | 沒有 | 沒有: the body as it was, byte for byte |
| one waits, then it is answered by `apply` | empty, with a list below it, also behind a blank line | `ASK`, then empty again; the list stays |
| all were answered by `apply`, and somebody edited the body so that its fold is not whole | `ASK` | `ASK`; the answers are written, and one line says that the summary was not changed |
| one waits in the draft of a `--multi-finding` issue | 沒有 | `ASK` |
| one waits, the first `python3` on PATH has no parser for Markdown, a later one has | 沒有 | `ASK` |
| one waits, no `python3` on PATH has the parser | 沒有 | exit 6, no body |

<!-- @trace
source: idd-352-fix3
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/clarity-rows.py
  - plugins/issue-driven-dev/scripts/lib/summary_fold.py
  - plugins/issue-driven-dev/scripts/lib/parser_python.py
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/references/plain-summary.md
  - plugins/issue-driven-dev/rules/append-vs-modify.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/clarity-rows/test.sh
-->
