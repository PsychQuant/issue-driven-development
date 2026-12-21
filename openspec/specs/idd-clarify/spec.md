# idd-clarify Specification

## Purpose

Define the `/idd-clarify` skill — the composable primitive that scans an existing GitHub issue body for terminology / ambiguity / missing-context gaps and emits a `### Clarity Surface` annotation block. The skill is the third IDD quality axis (terminology / semantic accuracy alongside IC_R007 verbatim source preservation and IC_R010 confidence-tagged routing). Standalone primitive — also delegated by `/idd-issue` Step 4.6 (mandatory auto-invoke on issue creation) and gated by `/idd-diagnose` Step 0.5 (hard refuse + reason-pattern accept for unattended-auto-deferred rows per #137 v2.74.0+).

Two invocation modes: **scan mode** (no `--status` flag — emits annotation block) and **update mode** (`--status resolved|dismissed=<idx>,<reason>` — mutates a single row's status enum). v2.74.0+ adds Step 4.8.A unattended detection (Path D from #137): when `is_unattended` of `scripts/lib/unattended-state.sh` says so (the `IDD_ALL_UNATTENDED` variable, then the state file of an unattended run; a terminal on standard input is not tested, #222), scan mode emits `deferred` rows with reason literal cited from `rules/append-vs-modify.md` § Reason pattern registry (`unattended-auto-Step-4.6-deferred`) instead of `surfaced`, enabling unattended chain to proceed-with-warn instead of silent break at downstream Step 0.5 gate.

Sourced from #135 (initial composable primitive) + #137 (unattended-mode contract codification + spec creation).

## Requirements

### Requirement: /idd-clarify SHALL operate in two dispatch modes (scan / update)

The `/idd-clarify` skill SHALL dispatch on presence of `--status` flag at invocation time. Without `--status` → scan mode: parse issue body for terminology / ambiguity / missing-context candidates against the terminology library; emit `### Clarity Surface` annotation block at issue body tail. With `--status action=row[,reason]` → update mode: locate the named row in the existing block and mutate only its status enum field, preserving all other row content.

#### Scenario: Scan mode without status flag

- **WHEN** `/idd-clarify #42` is invoked with no `--status` flag
- **THEN** the skill SHALL execute scan mode and emit a `### Clarity Surface` block to the issue body

#### Scenario: Update mode with status flag

- **WHEN** `/idd-clarify #42 --status resolved=2,user-confirmed-canonical-term` is invoked
- **THEN** the skill SHALL execute update mode, locate row 2 in the existing `### Clarity Surface` block, and change its status from previous value to `resolved` with the reason field set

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

Update mode SHALL modify only the status enum field of the named row. The skill SHALL NOT alter the Source quoted excerpt (IC_R007 verbatim preservation), Type field, Question for you field, or any other row content. Update mode SHALL NOT alter any other row in the `### Clarity Surface` block beyond the named row. Update mode SHALL NOT alter any issue body content outside the `### Clarity Surface` block.

No executable check: update mode is carried out by the model that follows SKILL.md; this requirement names the third column by the name the skill writes since #294 (`Question for you`), and the suite `clarify-question-column` checks that column in the examples of the skill.

#### Scenario: Update mode preserves Source field

- **WHEN** `/idd-clarify #42 --status resolved=2,reason text` is invoked and row 2 has Source `"particularly important variables in MLM"`
- **THEN** after invocation, row 2 Source SHALL still be `"particularly important variables in MLM"` verbatim — only the Status field SHALL change to `resolved`

#### Scenario: Update mode does not affect other rows

- **WHEN** update mode targets row 2, and rows 1 and 3 exist in the block
- **THEN** rows 1 and 3 SHALL remain unchanged in all fields after the update completes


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
### Requirement: Step 4.6 mandatory auto-delegation from /idd-issue

`/idd-issue` Step 4.6 SHALL auto-delegate to `/idd-clarify $NEW_ISSUE_NUMBER --repo $GITHUB_REPO` after the issue is created and before Step 4.7 Sister Sweep, unless `--multi-finding` mode is active. This delegation SHALL be mandatory (not advisory) per #135 v4 design D2. Failure of `/idd-clarify` SHALL NOT silently bypass — when the user can write to the repository of the issue, `/idd-issue` SHALL emit a deferred placeholder row into the issue body so downstream `/idd-diagnose` Step 0.5 gate catches the gap. When the user cannot write to that repository, neither the `### Clarity Surface` block nor the placeholder is written into the body (capability `third-party-target`, requirement "The Clarity Surface stays out of an issue the user cannot write to"); `/idd-issue` then says in its output that the Clarity step did not complete.

#### Scenario: Auto-delegation succeeds

- **WHEN** `/idd-issue` creates issue #50 with a text-based source in a repository the user can write to
- **THEN** `/idd-issue` Step 4.6 SHALL invoke `/idd-clarify #50 --repo <that repository>` automatically, and the resulting `### Clarity Surface` block SHALL appear in the issue body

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

`/idd-clarify` SHALL NOT modify source blockquotes (lines beginning with `>`) per IC_R007 verbatim preservation, and SHALL NOT modify any existing `### ` heading content beyond emitting its own `### Clarity Surface` block at the body tail. Scan mode appends; update mode modifies only the targeted row's status field within its own emitted block.

#### Scenario: Source blockquote untouched

- **WHEN** scan mode runs on an issue whose body contains `> verbatim user statement`
- **THEN** the blockquote SHALL appear unchanged in the body after scan mode emits its `### Clarity Surface` block

#### Scenario: Pre-existing heading untouched

- **WHEN** scan mode runs on an issue whose body contains `## Problem` and `## Expected` sections
- **THEN** both sections SHALL appear unchanged in the body after scan mode emits its `### Clarity Surface` block at the body tail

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
