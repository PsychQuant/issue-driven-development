# append-vs-modify-discipline Specification

## Purpose

Defines the action-scoped modify discipline that governs every IDD plugin action that modifies existing artifacts (issue bodies, comments, files, state fields). Every modify-action SHALL declare exactly one scope category from a canonical 7-category enumeration (`state-field-update`, `bounded-section-replace`, `audit-block-append`, `inline-replace-before-publish`, `verbatim-preserve`, `append-only`, `free-rewrite`). Undeclared modify-actions SHALL be refused at runtime regardless of actor identity (default-refuse), and `/idd-edit --replace` SHALL require an explicit `--scope` or `--section` flag. The discipline also defines authoritative-source resolution for checklist gates (Implementation Complete > Current Status > top-level Todo/Tasks/Checklist) with a legacy-scan fallback for pre-discipline issues, plus retroactive category labeling of existing IDD skills. Sourced from change `add-action-scoped-modify-discipline`.

**Implementation status (v2.74.0)**: discipline declared at spec level. Runtime enforcement landed for `bounded-section-replace` (`/idd-update` REPLACE), `state-field-update` (`/idd-clarify` status mutation, `spectra task done`), `audit-block-append` (5 IC_R011 PATCH sites), `inline-replace-before-publish` (`/idd-close` Step 3.5), Path C authoritative-source gate logic across 4 gate sites. **`/idd-edit` runtime enforcement of `--scope` / `--section` (Requirement 4) + user-authored verbatim-preserve guard (Requirement 5) deferred to follow-up issue [#154](https://github.com/PsychQuant/issue-driven-development/issues/154)** after 3 verify iterations (R1/R2/R3 on PR #153) showed bash-incremental impl introduces new bugs each pass. AI/user invocation SHALL apply Requirements 4-5 as discipline (read spec + apply manually) until #154 ships runtime gate. Requirements 4-5 SHALL be re-verified for runtime conformance when #154 closes.

## Requirements

### Requirement: Every modify-action SHALL declare a scope category

Every IDD plugin action that modifies existing artifacts (issue bodies, comments, files, state fields) SHALL declare exactly one scope category from the canonical 8-category enumeration. The category declaration SHALL appear in the action's SKILL.md normative description as an inline note of the form `(category: <name>)` or `(category: <name>, scope: <identifier>)`. Actions without a declared category SHALL be treated as `(undeclared)` and SHALL be refused per the default-refuse requirement.

#### Scenario: Action declares scope in SKILL.md

- **WHEN** a plugin author writes a new skill that modifies an issue body's `## Current Status` section
- **THEN** the SKILL.md modify-action description SHALL include an inline note `(category: bounded-section-replace, scope: "## Current Status")`

#### Scenario: Action without declared scope

- **WHEN** a skill executes a modify-action whose SKILL.md description has no `(category: ...)` inline note
- **THEN** the action SHALL be refused at runtime with error message citing the missing declaration and pointing to `plugins/issue-driven-dev/rules/append-vs-modify.md`


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: Undeclared modify-actions SHALL be refused (default-refuse)

Modify-actions not classified into one of the 8 canonical categories SHALL be refused by both (a) the skill spec gate (skill author's responsibility) and (b) future tooling-layer enforcement (out of scope for this change but reserved as enforcement surface). The default-refuse SHALL apply regardless of which actor (AI or human user) invokes the action.

#### Scenario: Raw bash sed substitution with no scope declaration

- **WHEN** a skill executes `sed -i 's|X|Y|' issue-body.md` followed by `gh issue edit --body ...` without declaring scope category
- **THEN** the action SHALL be refused at skill review time (analyzer / dogfood) with the rationale that the substitution has no bounded scope

#### Scenario: Actor identity does not exempt scope requirement

- **WHEN** a user explicitly invokes a skill that performs a modify-action without declared scope
- **THEN** the action SHALL be refused with the same error as AI invocation; actor identity SHALL NOT serve as exemption


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: /idd-edit --replace SHALL require scope flag

**Implementation status (v2.74.0)**: discipline declared; runtime enforcement deferred to [#154](https://github.com/PsychQuant/issue-driven-development/issues/154). AI / user invocations SHALL apply this requirement as discipline (include `--scope` / `--section` in invocation patterns) until #154 ships bash runtime gate. Scenarios below describe intended runtime behavior post-#154 — they are NOT currently enforced by `idd-edit/SKILL.md` (which is at pre-#150 baseline). Re-verify for runtime conformance when #154 closes.

The `/idd-edit` skill SHALL require explicit scope when invoked with `--replace` mode. The skill SHALL accept either `--scope whole-comment` (explicit acknowledgment of full-comment overwrite) OR `--section <heading-within-comment>` (limit replacement to a named subsection within the comment). Invocations of `--replace` without either flag SHALL be refused. The `--append` and `--prepend-note` modes SHALL NOT require scope flags because their scope is inherently bounded (trailing block / leading errata marker respectively).

#### Scenario: idd-edit --replace without scope flag

- **WHEN** a user invokes `/idd-edit comment:NNN --replace --body "..."` with no `--scope` and no `--section` flag
- **THEN** the skill SHALL exit with non-zero status and error message "Refuse: --replace requires --scope whole-comment OR --section <heading> (action-scoped discipline per plugins/issue-driven-dev/rules/append-vs-modify.md)"

#### Scenario: idd-edit --replace --scope whole-comment

- **WHEN** a user invokes `/idd-edit comment:NNN --replace --scope whole-comment --body "..."`
- **THEN** the skill SHALL proceed to replace the entire comment body as a `bounded-section-replace` action with explicit whole-comment scope acknowledgment

#### Scenario: idd-edit --replace --section <heading>

- **WHEN** a user invokes `/idd-edit comment:NNN --replace --section "### Sister Concerns Filed" --body "..."`
- **THEN** the skill SHALL proceed to replace only the named subsection within the comment as a `bounded-section-replace` action scoped to that subsection

#### Scenario: idd-edit --append without scope flag

- **WHEN** a user invokes `/idd-edit comment:NNN --append --body "..."`
- **THEN** the skill SHALL proceed normally; `--append` is `audit-block-append` category with inherent trailing-block scope and does not require explicit scope flag


<!-- @trace
source: add-action-scoped-modify-discipline
updated: 2026-05-25
code:
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/MANIFESTO.md
  - .agents/skills/spectra-archive/SKILL.md
  - plugins/issue-driven-dev/rules/append-vs-modify.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
-->

---
### Requirement: /idd-edit SHALL refuse modifications to user-authored comments

The `/idd-edit` skill SHALL refuse modifications targeting comments authored by users whose `author_association` is not `OWNER`, who are not in the known-bot allowlist (`github-actions[bot]`, `dependabot[bot]`, and other repo-configured bots), and whose login differs from the authenticated `gh` user (a maintainer's own comment in an organization repository is `MEMBER`, and it passes in every mode). This protection SHALL apply to all modes (`--append`, `--prepend-note`, `--replace`, `--correct`). For `--append`, `--prepend-note`, and `--replace`, invocations targeting user-authored comments SHALL be refused unless the caller provides `--override-user-content` flag together with `--reason="<rationale>"` documenting the explicit decision to modify user content. For `--correct`, no override SHALL exist: the parser SHALL refuse the combination of `--correct` and `--override-user-content` with exit code 2, and a `--correct` invocation targeting content by anyone other than the authenticated `gh` user — the OWNER (when someone else runs it) and a bot included — SHALL be refused with exit code 4. This requirement is the comment-level instance of the `verbatim-preserve` category, aligned with IC_R007 (verbatim source preservation).

#### Scenario: idd-edit targets user-authored comment

- **WHEN** a user invokes `/idd-edit comment:NNN --replace --scope whole-comment --body "..."` and comment NNN was authored by a non-OWNER user (e.g. an external collaborator)
- **THEN** the skill SHALL exit with non-zero status and error message "Refuse: comment NNN was authored by <user> (non-OWNER, non-bot) and is verbatim-preserve per IC_R007; pass --override-user-content --reason='...' to explicitly modify user content"

#### Scenario: idd-edit targets bot-authored comment

- **WHEN** a user invokes `/idd-edit comment:NNN --append --body "..."` and comment NNN was authored by `github-actions[bot]`
- **THEN** the skill SHALL proceed; bot-authored comments are not subject to the verbatim-preserve refusal

#### Scenario: Correction of a bot comment is refused

- **WHEN** a user invokes `/idd-edit comment:NNN --correct --scope whole-comment --body "..."` and comment NNN was authored by `coderabbitai[bot]`
- **THEN** the helper SHALL exit 4 and the refusal SHALL point to `/idd-comment --type errata`; comment NNN SHALL be unchanged

#### Scenario: idd-edit override of user-authored comment

- **WHEN** a user invokes `/idd-edit comment:NNN --replace --scope whole-comment --body "..." --override-user-content --reason="Reformatted at original author's email request 2026-05-25"`
- **THEN** the skill SHALL proceed with the override and SHALL append an audit marker to the comment recording the override + reason + timestamp

#### Scenario: Correction of a collaborator comment has no override

- **WHEN** a user invokes `/idd-edit comment:NNN --correct --scope whole-comment --body "..." --override-user-content --reason="..."`
- **THEN** the parser SHALL exit 2 stating that `--correct` cannot override user-authored content, and comment NNN SHALL be unchanged


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: Gate logic SHALL resolve authoritative source

Gate sites that check checklist completeness SHALL resolve an `authoritative_source` by the following priority order: (1) `## Implementation Complete > ### Checklist`, (2) `## Current Status > ### Tasks`, (3) `## Todo` / `## Tasks` / `## Checklist` top-level headings. When an authoritative source resolves, the gate SHALL only evaluate items in that source and SHALL treat earlier sources (Strategy, Implementation Plan) as superseded snapshots not subject to gate evaluation.

A candidate SHALL resolve only when its heading is present **and** it contains at least one parsable checklist item. A heading with zero items SHALL be treated as absent, and resolution SHALL continue to the next candidate. This definition SHALL apply identically at every consumer; a consumer SHALL NOT define its own emptiness rule.

The participants in this resolution SHALL be described by role rather than as a uniform set of gate sites. Exactly one participant produces the first candidate (`idd-implement` Step 5a, Checklist Sync); three participants consume the resolution (`idd-close` Step 0, `idd-verify` checklist scan, `idd-update` body sync). A producer does not evaluate the resolution and SHALL NOT be counted among the consumers.

Every candidate in the priority order SHALL have a named producer. A candidate that no tool produces cannot resolve in practice, which silently collapses the priority order to its remaining layers.

#### Scenario: Implementation Complete checklist supersedes Strategy

- **WHEN** an issue body contains both `## Strategy` (with unchecked items) and `## Implementation Complete > ### Checklist` (with all items checked)
- **THEN** the gate SHALL evaluate only the `## Implementation Complete > ### Checklist` and SHALL pass (Strategy is superseded snapshot)

#### Scenario: Multiple authoritative source candidates with different priorities

- **WHEN** an issue body contains both `## Current Status > ### Tasks` and `## Implementation Complete > ### Checklist`
- **THEN** the gate SHALL choose `## Implementation Complete > ### Checklist` per priority order, ignoring `## Current Status > ### Tasks`

#### Scenario: A candidate heading exists but carries no items

- **WHEN** an issue body contains a `## Current Status > ### Tasks` heading with no checklist items beneath it, and no higher-priority candidate
- **THEN** that candidate SHALL NOT resolve
- **AND** resolution SHALL continue to the next candidate, falling back to scanning all checklist-bearing sections if none resolves

##### Example: Emptiness is decided by item count, not heading presence

| Candidate state | Resolves? |
| --- | --- |
| heading absent | no |
| heading present, 0 items | no |
| heading present, 1 unchecked item | yes |
| heading present, 3 checked items | yes |

---
### Requirement: Gate SHALL fall back to legacy scan when no authoritative source exists

When no authoritative source can be resolved (e.g., legacy issues created before this discipline shipped), the gate SHALL fall back to scanning all checklist-bearing sections (Strategy, Implementation Plan, Implementation Complete, Todo, Tasks, Checklist, Current Status > Tasks) as the pre-discipline behavior. This fallback SHALL preserve backward compatibility for issues that predate the rule.

#### Scenario: Legacy issue without Implementation Complete

- **WHEN** an issue body contains only `## Strategy` (with mixed checked/unchecked items) and no Implementation Complete section
- **THEN** the gate SHALL fall back to scanning Strategy + other legacy sections per pre-discipline behavior


<!-- @trace
source: add-action-scoped-modify-discipline
updated: 2026-05-25
code:
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/MANIFESTO.md
  - .agents/skills/spectra-archive/SKILL.md
  - plugins/issue-driven-dev/rules/append-vs-modify.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
-->

---
### Requirement: Action category labels SHALL be retroactively applied to existing skills

Existing IDD skills with modify-actions SHALL have their actions retroactively labeled with the appropriate category in SKILL.md inline notes. The retroactive labeling SHALL cover at minimum: `/idd-update` (`bounded-section-replace`), `/idd-clarify` (`state-field-update`), `/idd-close` Step 3.5 inline replace (`inline-replace-before-publish`), IC_R011 audit PATCH in each skill (`audit-block-append`), `spectra task done` checkbox flip (`state-field-update`).

#### Scenario: /idd-update SKILL.md retroactively labeled

- **WHEN** a plugin contributor reads the `/idd-update` SKILL.md after this change ships

- **THEN** the modify-action description for `## Current Status` replacement SHALL contain inline note `(category: bounded-section-replace, scope: "## Current Status")`

#### Scenario: IC_R011 audit PATCH retroactively labeled in each skill

- **WHEN** a plugin contributor reads `/idd-diagnose` SKILL.md Step 3.6 (sister concern surfacing)
- **THEN** the PATCH-to-diagnosis-comment action SHALL contain inline note `(category: audit-block-append, scope: "### Sister Concerns Filed")`

<!-- @trace
source: add-action-scoped-modify-discipline
updated: 2026-05-25
code:
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/MANIFESTO.md
  - .agents/skills/spectra-archive/SKILL.md
  - plugins/issue-driven-dev/rules/append-vs-modify.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
-->

---
### Requirement: Canonical category enumeration SHALL be normative

The 8 categories SHALL be: `state-field-update`, `bounded-section-replace`, `audit-block-append`, `inline-replace-before-publish`, `verbatim-preserve`, `append-only`, `free-rewrite`, `in-place-correction`. The rule file `plugins/issue-driven-dev/rules/append-vs-modify.md` SHALL contain definitions, scope boundaries, and at least two example actions per category. New categories SHALL only be added via follow-up changes that update the rule file and amend this specification.

#### Scenario: Category definitions exist in rule file

- **WHEN** a plugin contributor reads `plugins/issue-driven-dev/rules/append-vs-modify.md`
- **THEN** the file SHALL contain each of the 8 categories with definition + scope boundary + at least 2 worked example actions from existing IDD skills

##### Example: state-field-update definition shape

- **GIVEN** the category `state-field-update`
- **WHEN** a plugin contributor reads the category section
- **THEN** the section SHALL contain: (a) definition text "changes machine-readable state field (phase / timestamp / status enum / checkbox boolean), does not modify prose", (b) example actions list including `/idd-update` Current Status phase change and `/idd-clarify` status field update


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: verbatim-preserve SHALL cover only original-source quotations and third-party content

The `verbatim-preserve` category SHALL cover exactly two kinds of content: (1) blockquote runs that quote original source text, identified by a line within the run containing one of exactly seven labels — `Original text`, `**Original` (the decision template's `**Original**` and every bold label that starts with Original), `**Point ` (the reply template's quotation of a reviewer), `**原始`, `**原文`, `(verbatim)` or `（逐字）`; the list is closed and SHALL NOT be extended by analogy, and a label outside the run does not count — and (2) comments and issue bodies authored by anyone other than `OWNER`, a bot, or the authenticated `gh` user. A bot's comment is outside `verbatim-preserve`, but it is still a third party's words, so `in-place-correction` SHALL NOT rewrite it. Issue-body prose in an issue opened by the authenticated `gh` user — interpretation paragraphs, Expected, Actual, Impact, including text an IDD skill wrote there — SHALL NOT be `verbatim-preserve`; it SHALL be correctable through `in-place-correction`. For `in-place-correction` a narrower rule applies on top of (2): only content by the authenticated `gh` user is correctable, so an issue body opened by anyone else — the OWNER's included when someone else runs it — is not. Attributing a whole issue body to the person who opened it is an approximation, accepted by the user on 2026-10-17: text a maintainer or an IDD skill later wrote into someone else's issue body is not correctable in place (it is answered with `/idd-comment --type correction`), and text a collaborator wrote into the user's own issue body is.

#### Scenario: Interpretation paragraph is correctable

- **WHEN** the plain-language interpretation under `## Problem` is confirmed wrong and the `Original text` blockquote above it is unchanged in the replacement
- **THEN** `/idd-edit issue:<N> --correct --section "## Problem"` SHALL be accepted

#### Scenario: Original quotation is not correctable

- **WHEN** a replacement for `## Problem` alters the `Original text` blockquote
- **THEN** the correction SHALL be refused as `verbatim-preserve`

##### Example: the seven verbatim labels

Each row is a blockquote run in a section the invoking user wrote; the correction drops the run.

| A line of the run holds | The run is `verbatim-preserve` | The correction |
| --- | --- | --- |
| `**Original text**:` | yes | refused |
| `**Original**:` | yes | refused |
| `**Original observation**:` | yes | refused |
| `**Point 1**（review）：` | yes | refused |
| `**原始需求（逐字）**：` | yes | refused |
| `**原文（使用者回饋）**：` | yes | refused |
| `**User clarification (verbatim)**:` | yes | refused |
| `使用者的話（逐字）：` | yes | refused |
| `**Quoted residue**:` | no | accepted |
| `copied verbatim from the log:` | no | accepted |
| `原文如下：` | no | accepted |


<!-- @trace
source: idd-410-fix1
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/rules/append-vs-modify.md
tests:
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
-->

---
### Requirement: in-place-correction SHALL replace errors only after archiving the prior version

The `in-place-correction` category SHALL cover replacing content that is wrong, as the user states in a discussion or agrees to when an IDD skill proposes it, in an issue body or a comment whose author is the authenticated `gh` user (never a bot's comment, and not the OWNER's unless the OWNER runs it), including content that would otherwise fall under `append-only` (published comments) or the issue body above the `---` separator. An action in this category SHALL (a) archive the prior full text of the target before writing, (b) report its diff and preview, (c) leave a marker that identifies the archive entry without a filesystem path and a visible line stating the date and what is now correct, and (d) refuse the regions that remain `verbatim-preserve`. `/idd-edit --correct` SHALL be the only action declared in this category; other skills SHALL reach it by invoking `/idd-edit`.

#### Scenario: Correction declared in idd-edit

- **WHEN** a plugin contributor reads `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`
- **THEN** the `--correct` mode description SHALL contain the inline note `(category: in-place-correction)`

#### Scenario: Another skill attempts a direct correction

- **WHEN** a skill other than `idd-edit` replaces published comment text to fix an error without invoking `/idd-edit --correct`
- **THEN** the action SHALL be refused at skill review time as an undeclared or misdeclared modify-action

---
### Requirement: idd-edit --append SHALL add to an issue body above Current Status

`/idd-edit` SHALL accept the target `issue:<N>` (the issue body) with exactly two modes, `--correct` and `--append`; with `--replace` or `--prepend-note` `run-start` SHALL exit 2 and name the two modes. This list of two SHALL NOT be extended by analogy. A target written `#N` SHALL keep meaning a comment of issue N.

For `issue:<N> --append` the helper SHALL insert the new text immediately above the Current Status block: above the top-level ATX heading whose line is `## Current Status`, and above a thematic break written `---` that stands right above that heading with only blank lines between. When the body has no such heading the text SHALL go at the end. The inserted text SHALL be a section of its own: the line `## Edit <YYYY-MM-DD>` (local date), a blank line, `**Edit <YYYY-MM-DD>**: <reason>`, a blank line, the text, a blank line, and the marker `<!-- idd:edit mode="append" target="issue-body" date="<YYYY-MM-DD>" -->`; with `--override-user-content` the override marker follows after a blank line. No line of the body SHALL be dropped: the section goes in after the blank lines that stand above the Current Status block (or at the end of a body that has none), so the new body is the old one with the section put in at one place. A blank line SHALL be added before the section only when the line above it is not blank, and one blank line SHALL follow the section when something stands below it. Every byte the body held before SHALL be kept, above and below the section, with its line endings; in a body that uses CRLF the section SHALL use CRLF.

The run SHALL be the one comments get: the author gate, a backup (named `issue-<N>-body-<unix time>.md` in the backup directory), the preview and diff, the confirmation, the egress checks, the re-read before the write and the read-back after it.

`prepare` SHALL refuse with `REASON=protected`, writing nothing, in these five cases and no others: (1) a line of the text begins with `## Current Status` or `### Clarity Surface`; (2) the text holds HTML, in a block or inline, other than a whole-line IDD marker — `idd-update` does not rebuild a body that has HTML above Current Status; (3) with the section inserted, a line below it would parse differently than before (code or HTML block, heading, thematic break), the Current Status heading would not be the same single heading, or a marker of the section would not be its own HTML block; (4) the body has more than one top-level `## Current Status` heading; (5) the body has a carriage return that is not part of CRLF.

#### Scenario: A measurement is added to an issue that has a Clarity Surface table

- **GIVEN** an issue body the user opened, whose `### Clarity Surface` table is followed by `---` and `## Current Status`
- **WHEN** the user confirms `/idd-edit issue:<N> --append --body-file <file> --reason "add the measurement"`
- **THEN** the body holds, in this order, the Clarity Surface table, `## Edit <date>`, the reason line, the text, the marker, `---` and `## Current Status`
- **AND** the block idd-clarify reads ends before `## Edit <date>`
- **AND** a later rebuild of Current Status by idd-update keeps the text

##### Example: --append on an issue body

| Body before | Text to append | Result |
| --- | --- | --- |
| Problem, Clarity Surface table, `---`, `## Current Status` | one Markdown paragraph | written above the `---`; everything else byte for byte the same |
| the same body after one append | a second paragraph | written below the first section, above the `---` |
| `## Problem` only, no Current Status | one paragraph | written at the end; the marker is the last line |
| a CRLF body with `---` and `## Current Status` | one paragraph | written with CRLF; old lines keep CRLF |
| any | a line `## Current Status` | `REASON=protected` |
| any | a line `### Clarity Surface` | `REASON=protected` |
| body with a Current Status block | text that leaves a code fence open | `REASON=protected` |
| any | text with `<details>…</details>` | `REASON=protected`, the message names idd-update |
| a body with two `## Current Status` headings | one paragraph | `REASON=protected` |
| an issue opened by someone else, no override | one paragraph | `REASON=R5` |

| Invocation | run-start |
| --- | --- |
| `issue:<N> --append …` | prints `TARGET=issue:<N>` |
| `issue:<N> --replace --scope whole-comment …` | exit 2, names `--correct or --append` |
| `issue:<N> --replace --section '## Problem' …` | exit 2 |
| `issue:<N> --prepend-note …` | exit 2 |
| `#N --last --append …` | the target is the last comment of issue N |

##### Example: no line of the body is dropped

| Body before | New body |
| --- | --- |
| `## Problem`, `x`, three blank lines, `---`, `## Current Status` … | begins with `## Problem`, `x`, the three blank lines, then `## Edit <date>`; ends with the old text from `---` on |
| `## Problem`, `x`, two blank lines, no Current Status | begins with the whole old body, blank lines included, then `## Edit <date>` |
| Problem, Clarity Surface table, one blank line, `---`, `## Current Status` | begins with the old text up to the `---`, then `## Edit <date>`; ends with the old text from `---` on |

<!-- @trace
source: idd-347-fix1
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
  - plugins/issue-driven-dev/scripts/tests/edit-run/test.sh
-->

---
### Requirement: A checklist file outside the current work tree SHALL be refused as a task source

A tool that accepts an external checklist file as the source for `## Current Status > ### Tasks` SHALL resolve the given path to an absolute path and SHALL refuse it when it does not lie within the top level of the current work tree.

Refusal SHALL report both the given path and the resolved top level. Reporting only the refusal leaves the operator unable to tell a misconfiguration from a genuine boundary violation.

Refusal SHALL NOT abort the surrounding operation; the tool SHALL continue without emitting the section, which restores the behaviour that applied before any external source was offered.

The hazard this guards against is not hypothetical. A checklist path obtained by querying an external tool has been observed to point into a sibling work tree of the same repository, because that tool's registry is not scoped to the working directory. Consuming such a path makes a gate report the completion state of unrelated work.

The failure direction is what makes this mandatory rather than defensive: a gate reading a foreign checklist that happens to be complete admits work that is not finished. An over-strict gate is noticed and complained about; an over-permissive one is not.

#### Scenario: The checklist path points into a sibling work tree

- **WHEN** a checklist path resolves outside the top level of the current work tree
- **THEN** the source SHALL be refused
- **AND** the message SHALL name both the given path and the current top level
- **AND** no `### Tasks` section SHALL be emitted
- **AND** the surrounding operation SHALL continue

#### Scenario: The checklist path lies within the current work tree

- **WHEN** a checklist path resolves within the top level of the current work tree and contains at least one checklist item
- **THEN** the source SHALL be accepted
- **AND** a `### Tasks` section SHALL be emitted carrying that file's checklist items

#### Scenario: No checklist file is offered

- **WHEN** no external checklist file is given
- **THEN** no `### Tasks` section SHALL be emitted
- **AND** all other behaviour SHALL be unchanged

#### Scenario: The offered file carries no items

- **WHEN** an accepted checklist file contains zero parsable checklist items
- **THEN** no `### Tasks` section SHALL be emitted, because a section that cannot resolve is noise rather than information

---
### Requirement: The layout of an external checklist source SHALL NOT be hardcoded

A tool that consumes an external checklist SHALL receive a path. It SHALL NOT construct that path from a change identifier plus a directory convention, and SHALL NOT contain the external tool's directory names.

The path SHALL be obtained by querying the external tool for it. Constructing the path relocates knowledge of the external layout rather than removing it, and a layout change would then fail silently.

Knowledge of which external tool to query MAY reside in an orchestrator that already invokes that tool by name. It SHALL NOT reside in a general-purpose component used on paths that do not involve the external tool at all.

#### Scenario: A layout change in the external tool

- **WHEN** the external tool changes where it stores its checklist files
- **THEN** the consuming tool SHALL be unaffected, because it received a path rather than derived one

#### Scenario: Selecting among several candidate sources

- **WHEN** the external tool reports several in-progress units of work
- **THEN** the path SHALL NOT be inferred by assuming exactly one is active

An external tool has been seen to report six units of work in progress at once; "take the only active one" would then select arbitrarily, and the checklist would describe unrelated work.

---
### Requirement: A prepended note stays below the opening of an IDD comment

`/idd-edit --prepend-note` SHALL put its note below the lines an IDD comment opens with, so that the first line stays what every reader that recognises the comment by it looks for. Blank lines and lines that begin with an HTML comment are stepped over when the opening is read. A comment opens as an IDD comment only in these two ways, a closed list that SHALL NOT be extended by analogy:

1. its first such line is a whole-line marker `<!-- idd:comment … -->`, `<!-- idd:dashboard … -->` or `<!-- idd:followup-ledger … -->`; the note goes below the markers and below the heading that follows them, if one does;
2. its first such line is a heading of one to six `#`, in any case and with any characters other than letters and digits before the words, that begins with `Diagnosis`, `Implementation Complete`, `Implementation Plan`, `Meeting Plan`, `Strategy (meeting deliberation)`, `Verify`, `Closing Summary`, `Decision`, `Spec tasks (change` or `Follow-up Findings Filed`; the note goes below that heading.

A new reader that recognises a comment by its first line SHALL add its opening to this list in the same change. Below an opening the note SHALL have no `---`, which would end the section of the heading for `--correct --section`, and every line of the reason SHALL be quoted. Any other comment SHALL get the note on top, followed by `---`, as before. Nothing of the comment SHALL be lost in either place.

#### Scenario: An Implementation Complete with a note is still selected

- **WHEN** `/idd-edit --prepend-note` runs on a comment that begins with `<!-- idd:comment type=implementation-complete -->` and `## Implementation Complete`
- **THEN** `spec-change.py ic` selects the comment as it did before the note

##### Example: where a prepended note goes

| The comment begins with | Where the note goes |
| ----------------------- | ------------------- |
| `<!-- idd:comment type=implementation-complete -->`, `## Implementation Complete` | below the heading |
| `## Diagnosis (re-run)` | below the heading |
| `###🔍 diagnosis` | below the heading |
| `<!-- idd:followup-ledger v1 {…} -->`, `### Follow-up Findings Filed` | below the heading |
| `<!-- idd:comment type=decision -->`, `## 決定（2026-12-19）` | below the heading |
| `stale analysis` | on top, then `---` |
| `## Analysis` | on top, then `---` |
| `## Misdiagnosis of the bug` | on top, then `---` |
| `Some text.`, with `## Diagnosis` further down | on top, then `---` |
| `> ## Diagnosis` | on top, then `---` |

<!-- @trace
source: idd-365-note-below-opening
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/rules/append-vs-modify.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/check.py
-->

---
### Requirement: An update of Current Status keeps the audit blocks below it

When `idd-update` replaces the `## Current Status` block of an issue body, it SHALL keep every audit block that stands below that heading, and SHALL write it, its text unchanged, above the new block. An audit block is a top-level `###` section whose heading starts with `Clarity Surface`, `Linked-Context Siblings` or `Chain pre-flight`. This is a closed list of three and SHALL NOT be extended by similarity. The block ends before the next top-level heading of level 1 to 3; the blank lines and the `---` that end it are not part of it. Every other `###` section below the heading is status that an earlier run wrote, and SHALL be replaced with it. When an audit block that would move holds HTML, nothing SHALL be written, as for the text above the heading.

Text above the heading that holds HTML SHALL NOT be rebuilt: nothing is written, since where GitHub ends the HTML cannot be told. Two forms are no obstacle, and this list is closed: a comment that is whole on one line, and a whole fold as `idd-issue` writes it around the details of an issue. Such a fold opens with `<details>` and `<summary>…</summary>` on two lines and a blank line, ends with a line `</details>` and a blank line or the end of the text, stands at the top level, and holds no other HTML; a tag in code is no HTML. A blank line above `</details>` is not required: GitHub ends the fold there without one too. It SHALL be kept unchanged, like the rest of the text above the heading.

#### Scenario: Clarify ran after the first update

- **GIVEN** an issue body with `## Current Status`, and below it a `### Clarity Surface` table with a `surfaced` row
- **WHEN** `idd-update` runs
- **THEN** the table stands above the new `## Current Status`, and `clarity-gate.py` gives the same answer as before the update

##### Example: audit blocks around Current Status

| Below the old Current Status | Above the new one |
| --- | --- |
| `### Clarity Surface` table | the original text, then the table |
| `### Clarity Surface`, `---`, `### Linked-Context Siblings Filed` | the original text, then both blocks in that order |
| `### Chain pre-flight: diagnosis bypassed`, `### Commits` | the original text, then the chain block; `### Commits` is gone |
| `### Clarity Surface`, with `### Linked-Context Siblings Filed` above the heading | both blocks |
| a fenced example that holds `### Clarity Surface` | the original text only |
| `### Clarity Surface` followed by `<details>` | nothing is written |

#### Scenario: A body whose details are in a fold

- **GIVEN** an issue body with a summary on top and its other sections in one fold
- **WHEN** `idd-update` runs for the first time and again later
- **THEN** both times the summary and the fold are kept unchanged and the new `## Current Status` stands below them

##### Example: which folds stand above Current Status

| The body | Written |
| --- | --- |
| summary, fold | yes, the block below the fold |
| summary, fold, an earlier `## Current Status` | yes, the earlier block is replaced |
| a `### Clarity Surface` table below the fold, or below the earlier `## Current Status` | yes, the table between the fold and the new block |
| two whole folds; a fold with a marker of `/idd-edit --correct` in it; lines that end in CRLF | yes |
| text right above the `</details>` of the fold; a `</details>` in a code block of the fold | yes |
| the earlier `## Current Status` is in the fold | no |
| no `</details>`, a `</details>` alone, or one inside a list | no |
| text on the line of the `</details>` or right below it | no |
| a code block in the fold that is not closed | no |
| a `<details>`, another HTML block or a tag in the fold | no |
| no `<summary>`, a tag in it, no blank line after it, or `<details open>` | no |

<!-- @trace
source: idd-352-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/lib/current_status_splice.py
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh
  - plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh
-->

---
### Requirement: Current Status says whether something else changed it

When `idd-update` writes the `## Current Status` block into an issue body, `scripts/lib/current_status_splice.py` SHALL put a seal right below its heading: the line `<!-- idd:status sha256=… -->`, with a digest of the block without that line. White space at the end of a line, blank lines at the end of the block and the kind of line end SHALL NOT count, and neither SHALL an audit block that stands below the heading (requirement "An update of Current Status keeps the audit blocks below it"). A seal that was copied along with the text of an earlier block SHALL be replaced. The same block written twice SHALL give the same body.

A block whose digest does not agree with its seal, and a block without one, SHALL be read as changed by something else than `idd-update`. When `idd-update` writes over a block that has a seal that does not agree, the new block SHALL carry, below its seal and covered by it, the mark `<!-- idd:status-changed sha256=… -->` with a digest of the block that was replaced, and every later update SHALL keep that mark. A block without any seal, as an older `idd-update` wrote it, SHALL leave no mark.

The seal has no key. It shows a change by something else than `idd-update`; it does not show that a change was forged: whoever may edit the body can compute the seal again. No reader SHALL take a seal that agrees as evidence of who wrote the block.

#### Scenario: something else writes below Current Status

- **GIVEN** an issue body that `idd-update` wrote
- **WHEN** a person adds a line at the end of the body
- **THEN** the seal no longer agrees with the block, and after the next `idd-update` it agrees again and a mark says that the block before it was changed

##### Example: the seal and the block

| The body | The seal |
| --- | --- |
| has no `## Current Status` | there is no block |
| as `idd-update` wrote it | agrees |
| as `idd-update` wrote it from a block that still held an old seal | agrees, and there is one |
| one character of the block was changed | does not agree |
| `idd-update` wrote over that block, once or twice | agrees, and one mark stands below it |
| holds a `## Current Status` a person wrote | does not agree |
| `idd-update` wrote over that block, which has no seal | agrees, without a mark |
