# in-place-correction Specification

## Purpose

Defines how `/idd-edit --correct` replaces content in an issue comment or issue body that is wrong, so that downstream readers (humans and AI sessions) stop inheriting the error. It also fixes which regions can never be corrected and requires every other IDD skill to propose corrections rather than apply them.

## Requirements

### Requirement: Protected regions SHALL NOT be corrected

The helper SHALL refuse a correction with exit code 6 when any of the following holds (closed list): (1) the target section — or, for `--scope whole-comment`, the whole comment — is or contains `## Current Status` (which owns the rest of the body), a heading beginning with `### Clarity Surface` or a heading nested under it, or the replacement introduces a line beginning with either (both the original and the replacement are read line by line, fenced or not, because `idd-update` and `idd-clarify` find their heading by exact line match); (2) the verbatim blocks of the original region and of the replacement are not identical as multisets; (3) for `--scope whole-comment`, the comment's opening line — its first non-blank line that is not an IDD marker, such as `## Diagnosis` — is an ATX heading the replacement does not keep as its opening line; (4) a non-blank line follows a verbatim block in the replacement directly, joining the quotation as a lazy continuation, where the original had no such line; (5) for `--section`, the replacement contains a top-level heading of the target's level or higher, or a top-level thematic break, which would split the section; (6) the replacement places a verbatim block inside a code block or an HTML block where the original did not. A verbatim block is a maximal run of consecutive lines starting with `>` in which some line contains one of seven labels. The list is closed and SHALL NOT be extended by analogy: (a) `Original text`; (b) `**Original`, which matches the decision-template label `**Original**` and every bold label that starts with Original, such as `**Original observation**`; (c) the reply-template label `**Point ` (a reviewer's words quoted verbatim, verify #351 round 7); (d) `**原始`; (e) `**原文`; (f) `(verbatim)`; (g) `（逐字）`. Each label is matched as text anywhere in a line of the run. A label on the line before the quote does not make the quote a verbatim block. The bare words `verbatim`, `逐字`, `原文` and `原始` are not labels, and a quotation labelled `**Quoted residue**` (an AI quoting its own analysis) is not a verbatim block. The refusal message SHALL name the protected region and the skill that owns it (`idd-update` for Current Status, `idd-clarify` for Clarity Surface) or state what the replacement must keep. A verbatim block of the replaced region that the replacement keeps SHALL be written with the original's bytes, its line endings included, except that one whose lines end in a lone carriage return SHALL be written with LF, so the blank line after it is not joined to it.

#### Scenario: Correction that would swallow a section after an unclosed fence

- **WHEN** the target section contains a fence that is never closed and `## Current Status` follows it
- **THEN** `check-correction` SHALL exit 6, because the section then runs to the end and contains `## Current Status`

#### Scenario: Whole-comment correction that drops the opening heading

- **WHEN** a comment opens with `## Diagnosis` and the whole-comment replacement does not start with that line
- **THEN** the helper SHALL exit 6

#### Scenario: Whole-comment correction that drops a managed region

- **WHEN** a comment contains a `### Clarity Surface` block and `/idd-edit comment:<id> --correct --scope whole-comment` supplies a replacement without it
- **THEN** the helper SHALL exit 6 naming `idd-clarify`

#### Scenario: Managed section refused

- **WHEN** a user invokes `/idd-edit issue:351 --correct --section "## Current Status" --body "..."`
- **THEN** the helper SHALL exit 6 and the message SHALL name `idd-update` as the owner of that section

#### Scenario: Managed heading nested below the target ends it

- **WHEN** `## Related` is followed by a nested `### Clarity Surface` table and a user invokes `/idd-edit issue:351 --correct --section "## Related" --body "..."`
- **THEN** only the lines between `## Related` and `### Clarity Surface` SHALL be replaced, and the `### Clarity Surface` block SHALL be unchanged

#### Scenario: Verbatim block preserved in replacement

- **WHEN** the original `## Problem` section contains an `Original text` blockquote and the replacement contains that blockquote byte-identical with a changed interpretation paragraph
- **THEN** the helper SHALL accept the replacement

##### Example: verbatim check outcomes

| Original section | Replacement | Result |
| --- | --- | --- |
| blockquote with `Original text` + paragraph A | same blockquote + paragraph B | accepted |
| blockquote with `Original text` + paragraph A | blockquote with one character changed + paragraph A | exit 6 |
| blockquote with `Original text` + paragraph A | paragraph B only | exit 6 |
| blockquote without `Original text` + paragraph A | paragraph B only | accepted |

#### Scenario: Quotation keeps its own line endings

- **WHEN** the original section holds an `Original text` blockquote with CRLF line endings and the replacement holds the same blockquote with LF line endings
- **THEN** the check SHALL accept the replacement (quotations are compared with line endings normalised) and the composed body SHALL contain the blockquote with the original's CRLF bytes

##### Example: verbatim labels

Each row is a section whose quote has the label line shown, followed by a line of quoted words.

| Label line inside the quote | Replacement keeps the quote | Replacement changes one word of it | Replacement drops it |
| --- | --- | --- | --- |
| `**Original text**:` | accepted | exit 6 | exit 6 |
| `**Original**:` | accepted | exit 6 | exit 6 |
| `**Point 1**（review）：` | accepted | exit 6 | exit 6 |
| `**Original observation**:` | accepted | exit 6 | exit 6 |
| `**Original request (a user, a session)**:` | accepted | exit 6 | exit 6 |
| `**Original reviewer finding:**` | accepted | exit 6 | exit 6 |
| `**原始需求（逐字）**：` | accepted | exit 6 | exit 6 |
| `**原文（使用者回饋）**：` | accepted | exit 6 | exit 6 |
| `**User clarification (verbatim)**:` | accepted | exit 6 | exit 6 |
| `使用者的話（逐字）：` | accepted | exit 6 | exit 6 |
| `**Quoted residue**:` | accepted | accepted | accepted |
| `**Incident verbatim**:` | accepted | accepted | accepted |
| `copied verbatim from the log:` | accepted | accepted | accepted |
| `原文如下：` | accepted | accepted | accepted |
| `**Note**:` | accepted | accepted | accepted |
| a label `使用者原話（逐字）：` on the line before the quote, none inside | accepted | accepted | accepted |

The frozen corpus `plugins/issue-driven-dev/scripts/tests/in-place-correction/verbatim-corpus.tsv` holds the shapes of the 822 blockquote runs of this repository's issues and issue comments as read on 2026-12-18. Of its 213 quotations of a person's words that carry a label inside the quote, the seven labels protect 211 (the three labels before protected 187); of its 609 other runs they protect none. The test SHALL fail when fewer than 97 of 100 such quotations are protected or when any other run is protected.


<!-- @trace
source: idd-410-verbatim-labels
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
  - plugins/issue-driven-dev/references/discussions-intake.md
  - plugins/issue-driven-dev/skills/idd-reorganize/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/rules/append-vs-modify.md
tests:
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/verbatim-corpus.tsv
-->

---
### Requirement: Correction marker SHALL carry only the backup id and sit at the end of the replaced region

After a correction the replaced region SHALL end with exactly one new marker of the form `<!-- idd:edit mode="correct" backup-id="<backup-id>" date="<YYYY-MM-DD>" -->`, where the date is the local date, as in the other modes' markers (the backup id keeps its UTC time with `Z`); `emit-audit-marker` SHALL use the same local date. The marker SHALL NOT contain a filesystem path; `emit-audit-marker` SHALL refuse with exit 2 a `backup-id` value that does not match the backup id pattern. For `--scope whole-comment` the marker SHALL be the last line of the comment; for `--section` the marker SHALL be the last line of the replaced section, before the next heading of the same or higher level. Every whole-line IDD marker (`<!-- idd:… -->`, correction markers included) present in the replaced region outside a fenced or indented code block SHALL be kept once, in order, immediately before the new marker — except that for `--scope whole-comment` the markers before the comment's first text line (a dashboard comment's line 1) SHALL stay at the top — so every earlier backup id and every marker other skills look for stays; a marker the replacement already contains as its own HTML block outside a code block SHALL NOT be repeated (a copy inside another HTML block, such as a `<script>` or `<div>` block, is not counted, so the live marker is carried), and a marker inside a fenced example is text, neither carried nor counted. `compose-correction` SHALL refuse with exit 6 when the composed body would parse differently outside the replaced region, or when a marker it carries, adds or counts as kept would not start its own HTML block or would sit in a code block in the composed body — the result of a replacement that leaves a fence or an HTML comment open.

#### Scenario: Replacement that leaves a fence open

- **WHEN** the replacement text ends inside an open fenced code block
- **THEN** `compose-correction` SHALL exit 6 and nothing SHALL be previewed or written

#### Scenario: Second correction of the same section

- **WHEN** a section that already ends with a correction marker for backup id A is corrected again and archived as backup id B
- **THEN** the section SHALL end with the marker for A followed by the marker for B, and B's marker SHALL be the last line of the section

#### Scenario: Section marker survives a later idd-update

- **WHEN** a body section `## Expected` is corrected and `/idd-update` later rewrites `## Current Status`
- **THEN** the correction marker SHALL still be present, because it sits inside `## Expected` and not in the managed zone

#### Scenario: Marker contains no path

- **WHEN** any correction completes
- **THEN** the new marker SHALL match `backup-id="(comment|issue)-[0-9]+(-body)?-[0-9]{8}T[0-9]{6}Z(-[0-9]+)?"` and SHALL NOT contain the character `/`


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: Skills that detect errors SHALL propose corrections, not apply them

`idd-verify`, `idd-diagnose`, `idd-reorganize` and `idd-implement` SHALL, when their analysis (for `idd-implement`: the implementation, as when the root cause turns out not to be the one the Diagnosis names) shows that a statement already published in the issue body or an issue comment is wrong, add a `### Proposed Corrections` block to their own report (for `idd-implement`: the Implementation Complete comment). These four skills are the whole list; `idd-close` has no such step, because it runs right after `idd-verify`, which has one. `idd-implement` SHALL follow the rules as `idd-verify` Step 3.5 states them, by reference, and SHALL NOT carry a copy of them. Each entry SHALL name the target (`comment:<id>` or `issue:<N>`), the section heading, a one-line statement of what is wrong, and the exact `/idd-edit ... --correct` command; when the target is not the invoking user's own content or is a verify report (requirement "A verify report SHALL NOT be corrected in place"), or the wrong text is in an issue body and belongs to no heading, the entry SHALL instead give `/idd-comment --type errata --target-comment <id>` for a comment or `/idd-comment --type correction` for an issue body (untitled text in the user's own comment is reachable with `--scope whole-comment`). In attended mode the skill SHALL ask the user, per entry, whether to run the command now; in unattended mode the skill SHALL only list the entries and SHALL NOT invoke `/idd-edit`. These skills SHALL NOT write to the archive or PATCH the target themselves. The posted command is a proposal collaborators can edit: a skill that runs it SHALL rebuild the arguments from its own values (the target id all digits, the section an ATX heading line) and SHALL NOT paste the published cell. In attended mode the user's choice to run the command is the confirmation: the question SHALL show the full replacement text, the replacement SHALL be written to a new directory made for that run, the command SHALL carry `--repo` and `--note`, and `/idd-edit --correct` SHALL then write after its preview without asking a second time unless a privacy hit, the #272 question or the `enforce` level makes it ask.

#### Scenario: Unattended verify lists but does not apply

- **WHEN** `/idd-verify` runs under the unattended contract and finds that the diagnosis comment names the wrong root-cause file
- **THEN** the verify report SHALL contain a `### Proposed Corrections` entry with the `/idd-edit comment:<id> --correct --section "### Root Cause / Analysis"` command, and the diagnosis comment SHALL be unchanged

#### Scenario: Attended diagnose applies after the user agrees

- **WHEN** `/idd-diagnose` in attended mode proposes one correction and the user selects "run now"
- **THEN** the skill SHALL invoke `/idd-edit` with that command, and the question SHALL show the full replacement text, the command SHALL carry `--repo` with the skill's repository and a `--note`, and `/idd-edit --correct` SHALL show its preview and write without asking a second time unless a privacy hit, the #272 question or the `enforce` level makes it ask; the user's choice of "run now" is the confirmation

#### Scenario: Unattended implement finds another root cause

- **WHEN** `/idd-implement` runs under the unattended contract and the fix shows that the root cause is in another file than the Diagnosis names
- **THEN** the Implementation Complete comment SHALL contain a `### Proposed Corrections` entry for the Diagnosis comment, and the Diagnosis comment SHALL be unchanged

##### Example: which skills propose corrections and where the rules are

| skill | has a Proposed Corrections step | where its rules are written |
| --- | --- | --- |
| `idd-verify` | yes, Step 3.5 | in its own SKILL.md |
| `idd-diagnose` | yes | in its own SKILL.md |
| `idd-reorganize` | yes | in its own SKILL.md |
| `idd-implement` | yes, Step 5.2, in the Implementation Complete comment | a reference to `idd-verify` Step 3.5; no copy |
| `idd-close` | no | — |


<!-- @trace
source: idd-379-implement-proposed-corrections
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
-->

---
### Requirement: idd-comment errata SHALL route by comment author

`/idd-comment --type errata --target-comment <id>` SHALL resolve the target comment's author. When the target is a verify report (requirement "A verify report SHALL NOT be corrected in place"), whoever posted it, the skill SHALL do as for a comment of anyone else, and SHALL NOT propose a note on it. Otherwise, when the author is the authenticated `gh` user, the skill SHALL delegate to `/idd-edit comment:<id> --correct --repo <the repository it checked the author in>` with the supplied scope or section and a `--note`, and SHALL NOT post a separate errata comment. When the author is anyone else, the repository OWNER and a bot included, the skill SHALL post the errata comment only and SHALL NOT attempt to modify the target comment. When `/idd-edit` refuses the correction or its write fails (exit 4), the skill SHALL post the errata comment instead and state that the in-place correction did not succeed — summarising the correction file, except when the refusal was `egress`, where it SHALL state only that the correction was refused by the egress gates and SHALL NOT restate its content; when its arguments are rejected (exit 2, 3 or 5, which includes a correction file the path gate refused) the skill SHALL post nothing, SHALL NOT read the correction file by other means, and SHALL report the argument error; when `/idd-edit` exits 7 (written but not confirmed) it SHALL report that and post nothing; when it exits 9 (declined) it SHALL post nothing and report it. When the author cannot be determined, the skill SHALL post the errata comment and SHALL NOT modify the target. After posting an errata comment because the in-place correction of the user's own comment did not succeed (exit 4), the skill SHALL propose `/idd-edit comment:<id> --prepend-note` pointing to the errata comment, under that skill's own preview and confirmation; anyone else's comment, the OWNER's and a bot's included, SHALL receive no note (user decision 2026-10-17).

#### Scenario: Own comment corrected in place

- **WHEN** a user runs `/idd-comment #351 --type errata --target-comment 5805214375 --section "### Strategy" --correction-file fixed.md` and comment 5805214375 was written by the authenticated `gh` user
- **THEN** no new comment SHALL be posted and `/idd-edit comment:5805214375 --correct --section "### Strategy"` SHALL run, showing its preview and writing without asking

#### Scenario: Own comment, correction refused

- **WHEN** the errata target is the user's own plain comment and `/idd-edit --correct` exits 4 with a reason other than `egress`
- **THEN** the skill SHALL post an errata comment summarising the correction and stating that the in-place correction did not succeed, then propose `/idd-edit --prepend-note` pointing to it

##### Example: the errata pointer on the user's own comment

| The comment begins with | Pointer proposed | Where the note goes |
| ----------------------- | ---------------- | ------------------- |
| `stale analysis` | yes | on top |
| `## Diagnosis` | yes | below the heading |

#### Scenario: Own comment, correction declined or unverified

- **WHEN** `/idd-edit --correct` exits 9 (declined) or 7 (written but not confirmed)
- **THEN** the skill SHALL post nothing and report the outcome

#### Scenario: The run's own verify report

- **WHEN** the errata target is a comment by the authenticated `gh` user that opens with `## Verify: #42`
- **THEN** the skill SHALL post the errata comment, SHALL NOT call `/idd-edit`, and the report SHALL be unchanged

#### Scenario: Collaborator comment left untouched

- **WHEN** the errata target comment was authored by anyone other than the authenticated `gh` user — a collaborator, the repository OWNER, or a bot
- **THEN** the skill SHALL post the errata comment, SHALL NOT call `/idd-edit`, and the target comment SHALL be unchanged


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
### Requirement: Correction targets SHALL be resolved one per iteration

`parse-args` SHALL refuse with exit 2 an invocation that combines an `issue:<N>` target with any other target, or that names more than one `issue:<N>` target, and SHALL refuse with exit 3 a `--correct` invocation carrying both `--scope` and `--section`. Each target SHALL be processed as its own iteration whose archive kind, PATCH endpoint and verification are derived from that target, never from state set by another target.

#### Scenario: Mixed targets refused

- **WHEN** a user invokes `/idd-edit issue:351 comment:5 --correct --section "## Expected" --body x`
- **THEN** the helper SHALL exit 2 and nothing SHALL be archived or PATCHed

#### Scenario: Issue-only correction runs

- **WHEN** a user invokes `/idd-edit issue:351 --correct --section "## Expected" --body-file fixed.md`
- **THEN** exactly one iteration SHALL run, archive kind `issue`, PATCH through the issue-edit path, and the report SHALL show `edited: 1`

---
### Requirement: Only the invoking user's own content SHALL be correctable

A target SHALL be correctable only when its author has the same login as the authenticated `gh` user. The repository OWNER's content SHALL be refused when someone else runs the correction, and a bot's comment SHALL always be refused: both are a third party's words to the person running it, answered with `/idd-comment --type errata` (user decision 2026-10-17; before it, any OWNER content passed, so a collaborator with write access could rewrite the owner's words and keep the only archive on their own machine). For an issue-body target the author is the issue author — an approximation the user accepted on 2026-10-17 (text written later into someone else's issue body is not correctable in place; it is answered with `/idd-comment --type correction`). The refusal SHALL say that content written under another GitHub account of the user's is corrected by switching to that account (`gh auth switch`). Any other author SHALL be refused with exit 4, and the refusal SHALL NOT suggest `--override-user-content`, which `--correct` does not accept and which SHALL NOT change the result. Under `--correct`, when the author is not a bot and the authenticated `gh` user cannot be determined, `validate-target` SHALL exit 1 instead of guessing, and `correct-prepare` SHALL report the target as `REASON=author-unknown`. `correct-prepare` SHALL fetch the target before applying the author gate, so a target that cannot be read is reported as `fetch-failed`, not as `author-unknown`.

#### Scenario: Maintainer's own comment in an organization repository

- **WHEN** the target comment's author is `kiki830621` with `author_association` `MEMBER` and the authenticated `gh` user is `kiki830621`
- **THEN** the author gate SHALL pass

#### Scenario: The owner's comment, corrected by a collaborator

- **WHEN** the target comment's author is the repository OWNER `repo-owner` and the authenticated `gh` user is a collaborator `kiki830621`
- **THEN** the helper SHALL exit 4 and the refusal SHALL point to `/idd-comment --type errata`

#### Scenario: Review bot comment

- **WHEN** the target comment was written by `coderabbitai[bot]`
- **THEN** the helper SHALL exit 4 and the refusal SHALL point to `/idd-comment --type errata`

#### Scenario: Issue opened by an outside reporter

- **WHEN** a user invokes `/idd-edit issue:42 --correct --section "## Actual" ...` and issue 42 was opened by someone other than the authenticated user
- **THEN** the helper SHALL exit 4 and the issue body SHALL be unchanged


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: Corrected sections SHALL stop at a thematic break or a managed heading

Section boundaries SHALL come from the pinned CommonMark parser (`markdown-it-py` 4.0.0, `scripts/requirements-egress.txt`) with the GFM table rule enabled, as in the gh-egress scanner, not from the leading characters of a line. For `--correct`, a section SHALL end at the first of: the next top-level ATX heading of the same or a higher level, the next top-level thematic break, or the next `## Current Status` or `### Clarity Surface` line outside a code or HTML block — so that separators, the audit blocks below them, and regions owned by other skills are never replaced. A line inside a fenced or indented code block or an HTML block SHALL NOT end a section. A setext heading inside the section being corrected, or one the replacement adds, SHALL be refused with exit 6 and reported as `REASON=setext`, not `protected`: a paragraph line over `---` is a heading to the parser and a separator to a reader, so the two disagree about where the section ends. `--replace` keeps its existing reach and replaces through a setext heading. When the `--section` heading occurs more than once outside code and HTML blocks, `section-replace`, `check-correction` and `compose-correction` SHALL exit 9 (`section-ambiguous`) and change nothing, instead of picking the first. When the parser is missing or a different version, `section-replace`, `check-correction` and `compose-correction` SHALL exit 8 and change nothing. Known limitation (user decision 2026-10-17), for issue bodies only: text that belongs to no heading — below the last thematic break of an issue body (such as the IC_R011 `**Source**` footnote), or before its first heading — cannot be reached by `--section`, and an issue body has no whole-body scope (in a comment such text is reachable with `--scope whole-comment`); a skill that finds an error there SHALL propose `/idd-comment --type correction` (an issue body has no comment id for `--type errata`) instead of `/idd-edit --correct`.

#### Scenario: A heading inside an HTML comment

- **WHEN** the section being corrected contains a multi-line `<!--` comment with a `## hidden` line, followed by more prose
- **THEN** the section SHALL run past the comment to the next real heading, and no `-->` SHALL be left behind

#### Scenario: A comment line inside a fence

- **WHEN** the section being corrected contains a fenced code block with the lines `# a shell comment` and `---`, followed by more prose before the next heading
- **THEN** the whole section, the fence and the prose after it included, SHALL be replaced, and the next heading SHALL remain

#### Scenario: Heading that occurs twice

- **WHEN** the comment has two `### Strategy` sections and `--section "### Strategy"` is corrected
- **THEN** the target SHALL be refused as `section-ambiguous` and nothing archived or written

#### Scenario: Setext heading inside the section

- **WHEN** the section being corrected contains a paragraph line followed by `---`
- **THEN** the helper SHALL exit 6, `correct-prepare` SHALL report `REASON=setext`, and the target SHALL be unchanged

#### Scenario: CRLF outside the corrected section

- **WHEN** a comment written with CRLF line endings and no final newline has its `## Notes` section corrected
- **THEN** the next section SHALL keep its CRLF endings and the body SHALL still end without a newline

#### Scenario: Last section before the separator

- **WHEN** `## Related` is followed by `---`, `### Linked-Context Siblings` and `---`, and `## Related` is corrected
- **THEN** both `---` lines and the `### Linked-Context Siblings` block SHALL remain in the result


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: idd-update SHALL rebuild Key Decisions from current comments

`idd-update` SHALL derive `### Key Decisions` from the comments as they currently read on every run, instead of keeping every earlier entry, so that a decision corrected at its source disappears from the summary on the next run.

#### Scenario: Corrected decision leaves the summary

- **WHEN** a Diagnosis comment that stated a decision is corrected with `/idd-edit --correct` and `/idd-update` runs afterwards
- **THEN** `### Key Decisions` SHALL NOT contain the corrected statement


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: One /idd-edit run SHALL keep its state in the helper

Every mode of `/idd-edit` SHALL run as five helper commands, each one tool call: `run-start` (parse the arguments with the parse-args gates, resolve the targets and the privacy tier, print `RUN=`, `REPO=`, `SCRUB=` and one `TARGET=` or `PICK=` line per target), `prepare` per target, `apply` when the target may be written, or `discard` when the user declines, and `finish`. The run's state — the parsed arguments, each target's progress and outcome — SHALL live in a private run directory created by `run-start`, never in shell variables, arrays or loops of the skill: each skill block SHALL be a single command that reads no shell variable other than `CLAUDE_PLUGIN_ROOT` and takes only values an earlier block printed. `apply` SHALL require `--scrub-attested`, given after the privacy self-review of the preview, at least as strict as the run's tier, and SHALL write at the attested tier in every mode. A body carrying both `type=reply` and `points-from=user-pasted` (idd-comment's reply marker) falls under #272 at every tier, as idd-comment applies it: `prepare` SHALL print `FLOOR=272` whenever the new body or the current one carries both markers (a replacement that drops the marker is still asked), check it at no less than `warn`, and print no `SCRUB=` line the skill could copy into `apply`; the skill SHALL ask the user the #272 question (may this third-party text be posted; about the text this edit adds — the quoted points already on GitHub stay as they are, and declining cancels only this edit; a redact option in every mode, for the body file's text) before applying, and SHALL attest `warn` instead of a run tier of `light`; `apply` SHALL refuse an attested `light` for such a body with exit 2, without recording an outcome, and SHALL never raise the tier on the caller's behalf (verify #351 rounds 11–12). In every mode `apply` SHALL run the author gate again and fetch the target again before writing, and SHALL refuse as `changed-since-preview` when the target no longer equals the text it was prepared from, so that an edit made after the preview is never overwritten. `finish` SHALL print the outcome report, remove the run directory and any working copy a prepared but unapplied correction left, and exit with the run's exit code; a target `run-start` listed but nobody prepared (`not-prepared`) and a `PICK` nobody resolved (`not-picked`) SHALL count as refusals; a prepared target that was neither applied nor discarded (`not-applied`) SHALL count with the declines (exit 9), since nothing was written (the user may have confirmed and `apply` returned exit 2), so a caller does not act on an edit that never landed. `apply` SHALL accept an attested tier at least as strict as the run's (`enforce` ≥ `warn` ≥ `light`) and SHALL treat a `--state` that does not match the prepared state as a usage error (exit 2) without recording an outcome, so the correctly copied value can be retried. An explicit empty value (`--state ""`) SHALL be accepted. `run-start` SHALL list a target named twice once. The run directory SHALL be found by its own path and ownership, not by the temporary directory of the call that uses it, because sandboxed and unsandboxed tool calls see different temporary directories. A `--replace` marker SHALL name its backup by its directory name and file name (`idd-edit-backup/<file>`, or the fallback directory's name), never by a local absolute path. A backup directory this user owns with group or other permissions (left by 3.4.0) SHALL be made private rather than refused; when the name belongs to someone else, `idd-edit-backup-<uid>` and then a fresh private `idd-edit-backup-*` directory SHALL be used, and `prepare` prints the path as `BACKUP=`. `prepare` SHALL accept only a target `run-start` listed, or a comment chosen for an open `PICK` (`--pick N`), which SHALL be a comment of issue N; each PICK SHALL be settled by its own record, never by counting extra targets. A chosen comment whose body or author cannot be read (`fetch-failed`, `author-unknown`) SHALL be reported and not recorded, so the PICK stays open; a pick that names a target the run already has SHALL print `RESULT=merged`. PICK numbers SHALL be one to eighteen ASCII digits compared as numbers (`#007` is `#7`); anything else is a usage error (exit 2). The stale-run cleanup SHALL never remove the run being served or the working copies its ledger names, and recording an outcome SHALL refresh the run directory's modification time. A run directory's `run.json` SHALL pass the same gates as the arguments (mode, repository shape, tier, the override's reason, scope, section, targets) and its `body.md` SHALL be a regular file, or the directory is not a run (exit 2); the ledger and working copies `prepare` adds are the run's own. `run-start` SHALL refuse with exit 3 a `--scope` other than `whole-comment` in every mode, so it never starts a run its later steps refuse. A `--correct` run SHALL hand the run's own text to `correct-prepare` rather than its path, so it works from a call whose temporary directory differs from the one that started the run. Backups of `--append`, `--replace` and `--prepend-note` SHALL be kept after the run under the user's temporary directory in `idd-edit-backup/`.

#### Scenario: Apply block run in a fresh shell

- **WHEN** an agent runs the SKILL's `apply` block in a new zsh process with an empty environment, filling in only the RUN, TARGET, SCRUB and STATE values earlier blocks printed
- **THEN** the correction SHALL be written and `finish` SHALL exit 0

#### Scenario: A refusal is not reported as success

- **WHEN** `prepare` refuses the only target and the agent runs `finish` in a new shell
- **THEN** `finish` SHALL exit 4, so that idd-comment's errata path posts the errata

#### Scenario: Reply quoting user-pasted points in a private repository

- **WHEN** the run's tier is `light` and the target comment carries `<!-- idd:comment type=reply … points-from=user-pasted … -->`, and the user runs `--append` or `--correct` on it
- **THEN** `prepare` SHALL check the composed body at `warn`, print `FLOOR=272` and no `SCRUB=` line, `apply --scrub-attested light` SHALL exit 2 and write nothing, and after the user answers the #272 question `apply --scrub-attested warn` SHALL write it

#### Scenario: Reply quoting user-pasted points in a public repository

- **WHEN** the run's tier is `warn` and the target comment carries the same marker
- **THEN** `prepare` SHALL still print `FLOOR=272`, and the skill SHALL ask the #272 question before applying

#### Scenario: A run idle for a day

- **WHEN** a `--correct` run prepared and discarded one target, its directory was last modified two days ago, and `prepare` is called for its second target
- **THEN** the run directory SHALL survive the stale-run cleanup and `finish` SHALL still report both targets

---
### Requirement: Parsed arguments SHALL evaluate to exactly the given values

The skill passes the user's arguments to `run-start` as single-quoted words, and `run-start` parses them in-process; the `parse-args` subcommand is kept for compatibility (no IDD skill evaluates its output any more), and its output SHALL still evaluate exactly under bash or zsh. A leading `~`, `$HOME` or `${HOME}` in a `--body-file` value SHALL be read as the user's home directory, since single quotes keep the shell from expanding it. Every value `parse-args` emits SHALL evaluate to exactly the value given: a value containing a newline, any other control character or any non-ASCII character SHALL be emitted in ANSI-C quoting, with every non-ASCII character written as its UTF-8 byte escapes so the result does not depend on the shell's locale, and every `=` SHALL be escaped (zsh expands `=cmd` at the start of a word and after `:`). A `--body-file` containing a NUL byte SHALL be refused with exit code 5. An invocation without a target, or a `--correct` whose text is empty or only whitespace, SHALL be refused with exit code 2, and a `--scope` other than `whole-comment` in any mode with exit code 3; `run-start` SHALL also refuse with exit code 2 an invocation without a mode, and a `--correct` whose text is only the target heading. A caller that evaluates `parse-args` output SHALL stop when the evaluation fails.

#### Scenario: NUL byte in a body file

- **WHEN** `--body-file` names a file whose content is `x`, a NUL byte, then `;touch PWNED`
- **THEN** `parse-args` SHALL exit 5 and no command from the file SHALL run

#### Scenario: Equals sign after a colon under zsh

- **WHEN** `--body 'a:=ls'` is parsed and the output is evaluated by zsh
- **THEN** `BODY_INPUT` SHALL equal `a:=ls`

<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: /idd-edit --correct SHALL replace a bounded region after reporting the preview

The `/idd-edit` skill SHALL accept a `--correct` mode whose target is either a comment (`comment:<id>`) or an issue body (`issue:<N>`). For a comment target the invocation SHALL carry exactly one of `--scope whole-comment` or `--section <heading>`. For an issue-body target the invocation SHALL carry `--section <heading>`; `--scope whole-comment` and any whole-body scope SHALL be refused with exit code 3. In every `/idd-edit` mode a `--section` value SHALL be a markdown heading line (one to six `#`, whitespace, then the title); any other value SHALL be refused with exit code 2. A `--correct` invocation without replacement text (`--body` or a non-empty `--body-file`) SHALL be refused with exit code 2. The flow SHALL run in the helper, not in skill shell code: `correct-prepare` reads the target, applies the author gate, the protected-region checks and `gh-egress.sh check` on the composed body (attesting only the logins the target already mentions), and writes the preview into a working directory private to the user; `correct-apply` runs after the preview has been reported; `correct-discard` runs when the user declines. Before the preview `correct-prepare` SHALL check that the archive can be written (the same location checks the archive itself applies) and refuse the target as `archive` when it cannot, so an applied correction is not refused for a reason known in advance. `correct-prepare` SHALL require `--scrub-attested` (the skill resolves the tier per the privacy-scrubbing rule; the helper SHALL NOT default it) and SHALL print the SHA-256 of its state file as `STATE=`. Because the preview and the apply are separate tool calls, the run's `prepare` SHALL print `WORK=`, `PREVIEW=`, `DIFF=` and `STATE=`, and the skill SHALL pass the printed `STATE` to `apply --state` in a later call (see the requirement on runs). `apply` SHALL treat a `--state` that does not match the state file as a usage error (exit 2) without recording an outcome — it cannot tell a mistyped value from a state file changed after the preview, so a value copied again that still does not match means the preview is no longer trustworthy and the target SHALL be discarded, the run finished, and the target prepared again in a new run (a run prepares a target once) — and SHALL refuse as `differs-from-preview` when a field of the state file is malformed. `correct-apply` SHALL read the state file once, hashing and parsing the same bytes, and SHALL run the author gate and the protected-region checks again before it fetches the target the second time, refusing with the same reasons as `correct-prepare`. A replacement that is empty once a leading copy of the target heading, the visible lines of earlier corrections and whole-line IDD markers are removed SHALL be refused with exit 2 (by `run-start` in a run); outside a run, one that holds only a copy of the comment's top marker SHALL be refused as `empty`. Text outside the replaced region SHALL be written back byte for byte (line endings and the presence of a final newline included), and for `--scope whole-comment` the IDD markers at the top of the original SHALL stay at the top, a copy of them in the replacement being dropped. A body the egress gates would reject SHALL be refused as `egress` before the preview, so it is never applied or archived. The skill SHALL show the diff from the current text to the previewed body (its lines end at `\r\n`, `\r` or `\n`, as GitHub reads them; a lone `\r` is shown as a line end) and the full previewed body — the composed body with a placeholder in place of the backup id — in the conversation and then apply without asking for confirmation (#424 D1), except that it SHALL ask with NO as the default when the run's privacy level is `enforce` (no write permission, or it cannot be read); it SHALL hold the target back instead when its privacy review of the added text finds a hit at `enforce` or `warn`, newly added third-party verbatim text at `light`, or a credential at any level, and the user does not approve it, or when the reply-tier question of #272 is not confirmed; `correct-apply` SHALL refuse as `differs-from-preview` when any file of the working directory changed or when composing again with the placeholder no longer gives the preview, and only then composes the body with the real backup id. The working directory SHALL be removed at the end of `correct-apply` and by `correct-discard`, and `correct-apply` SHALL accept only a directory `correct-prepare` created (a direct child of the user's temporary directory with its prefix, owned by the user, closed to others; a run's `apply` accepts the working directory its own ledger names under any temporary directory, since sandboxed and unsandboxed calls see different ones). When the replacement text begins with the target heading line, that line SHALL NOT appear twice. The run's exit code SHALL be the exit code of `finish`, first match wins: 4 when a target was refused or its write failed, 7 when a write could not be read back as sent, 9 when at least one target was discarded after its preview, and 0 otherwise; argument errors keep parse-args' codes (2, 3, 5) from `run-start`, which also exits 1 when the comments of an `#N --last` target cannot be read. Working directories SHALL be created by the helper under the user's temporary directory, and the helper's `--body-file`/`--from-file` path gate SHALL accept files strictly below the user's own temporary directory even where it lives under `/var` (macOS), while still refusing the system and credential paths; credential directories SHALL be matched without regard to letter case (macOS's default file system opens `~/.SSH` as `~/.ssh`), under both `HOME` and the account's home directory, by the path as given and as resolved (a link inside a credential directory is refused), system paths without regard to case on the resolved path, and gh's token store SHALL be refused in every location gh uses for it (`GH_CONFIG_DIR`, `$XDG_CONFIG_HOME/gh`, `~/.config/gh`), the escape hatch included. The skill SHALL write the archive and PATCH the target only after the preview has been reported and the privacy review has passed; a discarded target SHALL leave both the target and the archive directory unchanged.

#### Scenario: Section flag that is not a heading

- **WHEN** a user invokes `/idd-edit comment:1 --correct --section "Expected" --body-file fixed.md`
- **THEN** the parser SHALL exit 2 and nothing SHALL be fetched or written

#### Scenario: Comment section corrected after the preview is reported

- **WHEN** a user invokes `/idd-edit comment:5805214375 --correct --section "### Strategy" --body-file new.md` on a comment the user wrote
- **THEN** the skill SHALL show the diff and the preview, SHALL NOT ask for confirmation, SHALL archive the comment's prior full text, replace only the `### Strategy` section with the content of `new.md`, and exit 0

#### Scenario: Issue body whole-scope refused

- **WHEN** a user invokes `/idd-edit issue:351 --correct --scope whole-comment --body "..."`
- **THEN** the helper SHALL exit 3 with a message stating that issue-body corrections require `--section <heading>`, and no archive file SHALL be created

#### Scenario: Privacy review holds the target back

- **WHEN** a valid `--correct` command's replacement adds an unpublished result, the run's privacy level is `warn` or `enforce`, and the user does not approve it
- **THEN** the target SHALL be unchanged, no file SHALL be created under the archive directory, the skill SHALL NOT restate the text, and `finish` SHALL exit 9

#### Scenario: Repository the user cannot write to

- **WHEN** the run's privacy level is `enforce` because the user has no write permission or the permission cannot be read
- **THEN** the skill SHALL ask for confirmation with NO as the default

---
### Requirement: The target SHALL be re-read before the write

After the preview and before archiving, `correct-apply` SHALL fetch the target again and compare it byte-for-byte with the previewed text. When they differ, it SHALL refuse that target as changed since preview, write no archive and PATCH nothing. When either fetch — the one before the preview or the one after the preview — fails, the target SHALL be refused as `fetch-failed` and nothing written; an empty working copy SHALL never be compared, archived or written. Working copies SHALL live in a directory private to the run. After the PATCH `correct-apply` SHALL read the target back; when the read fails or differs from what was sent, the target SHALL be reported as unverified and SHALL NOT count as edited. Every fetch SHALL take the `body` field of the API's JSON response exactly as returned, with no newline added or removed; a response without a `body` field, or a comment whose `body` is null, SHALL be a failed fetch (an issue body may be null, which reads as empty). The read-back SHALL equal the sent body byte for byte; any other content, extra newlines included, SHALL be reported as unverified. An error after the archive is written SHALL be reported as unverified with the backup id, never as nothing changed. When gh fails the PATCH itself, `correct-apply` SHALL read the target again: when it still equals the archived text the target SHALL be reported as a failed write (not a refusal), making the run exit 4; when it differs, or cannot be read, the target SHALL be reported as unverified (exit 7), because the write may have landed.

#### Scenario: Both fetches fail

- **WHEN** `gh api` fails while fetching the target before the preview
- **THEN** the target SHALL be reported as `fetch-failed`, no archive SHALL be written, and the target SHALL be unchanged

#### Scenario: The write lands before gh reports an error

- **WHEN** gh exits non-zero for the write but the target already holds the new body
- **THEN** the target SHALL be reported as unverified (exit 7) with its backup id, not as a failed write

#### Scenario: Concurrent edit during preview

- **WHEN** `idd-update` rewrites the issue body after the preview and before `correct-apply`
- **THEN** the correction SHALL be refused as changed since preview and the body SHALL keep `idd-update`'s version

---
### Requirement: A correction SHALL NOT change what a details element folds

The helper SHALL read the opening and closing tags of the HTML element `details` from the HTML tokens of the pinned Markdown parser (HTML blocks and inline HTML), and from nowhere else: a tag in a code span, a fenced or indented code block or an HTML comment is text. Inline HTML in a table cell is read like inline HTML anywhere else. An inline token to which the parser gives no line SHALL NOT be skipped: its tags count at the line of the nearest token before it that has one (the row of the cell). The same reading serves the inline formatting tags and the HTML check of `--append` on an issue body. The tag name SHALL be matched without regard to letter case and SHALL end at whitespace, `/` or `>`. The number of `details` elements open at the start of a line is the count of opening tags before that line minus the closing tags before it, where a closing tag with no element open closes nothing. Only `details` is tracked by this requirement; it SHALL NOT be extended by analogy to other elements.

For `--section`, `compose-correction` SHALL refuse with exit 6 when, at any line after the replaced section or at the end of the body, the number of open `details` elements in the composed body differs from the number at the corresponding place in the original. `prepare` SHALL record that refusal as `REASON=unclosed-block`. For `--scope whole-comment` this comparison is not made, because nothing follows the replaced region.

`check-correction` SHALL count a verbatim block as hidden, under item (6) of the protected-regions requirement, when one of its lines starts while a `details` element is open, and SHALL refuse with exit 6 when the replacement hides a verbatim block that the original did not hide. The replacement is read as starting with the number of open `details` elements the original has at the start of the replaced region, so a quotation the original already kept inside `details` MAY stay there. This holds for `--section` and for `--scope whole-comment`.

#### Scenario: A replacement leaves details open above Current Status

- **GIVEN** an issue body whose `## Expected` section is followed by `---` and `## Current Status`
- **WHEN** the replacement for `## Expected` holds `<details><summary>more</summary>` and no `</details>`
- **THEN** `compose-correction` exits 6, names `<details>` in its message, and nothing is previewed or written

#### Scenario: A closed pair hides the quotation

- **GIVEN** a `## Problem` section that holds an `Original text` quotation outside any `details` element
- **WHEN** the replacement keeps the quotation byte for byte but puts `<details>` before it and `</details>` after it
- **THEN** `check-correction` exits 6

##### Example: <details> in a correction

| Original | Replacement (`--section` unless stated) | check-correction | compose-correction |
| --- | --- | --- | --- |
| `## Expected`, then `---` and `## Current Status` | new text, then `<details><summary>more</summary>`, no closing tag | 0 | 6 |
| same | new text, then a closed `<details>…</details>` pair around more new text | 0 | 0 |
| same | `<DETAILS open>` left open | 0 | 6 |
| same | `<details>` inside a paragraph, left open | 0 | 6 |
| same | a `<details` tag split over two lines, left open | 0 | 6 |
| same | `<details>a</details >` | 0 | 0 |
| same | `<details>` only in a code span, in a fence, in an HTML comment, and `<detailsx>` | 0 | 0 |
| `## Problem` with an `Original text` quotation | a closed pair around the unchanged quotation | 6 | not run |
| same | an open `<details>` before the unchanged quotation | 6 | not run |
| same | the unchanged quotation, then a closed pair around new text | 0 | 0 |
| `## Problem` whose quotation already sits in a closed pair | the same pair and quotation, new text after | 0 | 0 |
| `<details>` opened above `## Notes`, its `</details>` inside `## Notes` | new text without `</details>` | 0 | 6 |
| same | new text followed by `</details>` | 0 | 0 |
| `## Expected` is the last section of the body | `<details>` left open | 0 | 6 |
| a whole comment (`--scope whole-comment`) | `<details>` left open | 0 | 0 |

##### Example: inline HTML in a table cell

| Replacement for `## Expected` (a table under a line of text) | compose-correction |
| --- | --- |
| a cell holds `1 <s>k` | 6 |
| a cell holds `<details>2` | 6 |
| cells hold `1 <s>k</s>` and `<b>2</b>` | 0 |

| Parser output | `_Blocks` of `text`, a blank line, `\| a \| b \|`, `\|---\|---\|`, `\| 1 <s>k \| <details>2 \|` |
| --- | --- |
| the inline tokens of table cells carry no line | finds `details` and `s`, both at line 4 (counted from 0), and records that the text holds inline HTML |

| Text for `issue:<N> --append` | prepare |
| --- | --- |
| a table with the cell `<b>40 s</b>` | `REASON=protected` |


<!-- @trace
source: idd-441-fix1
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
tests:
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
  - plugins/issue-driven-dev/scripts/tests/edit-run/test.sh
-->

---
### Requirement: A replacement SHALL pair its inline formatting tags

`compose-correction` SHALL refuse with exit 6, for `--section` and for `--scope whole-comment`, a replacement in which a tag of the following closed list does not pair: `s`, `strike`, `b`, `i`, `u`, `em`, `strong`, `code`, `tt`, `small`, `big`, `font`, `nobr`, `a`. These are the fourteen names; the list SHALL NOT be extended by analogy to other elements. A name does not pair when the replacement holds more opening than closing tags of that name, or holds a closing tag at a place where no element of that name is open. Each name is counted on its own; how elements of different names nest is not checked. Only the replacement is read: an unpaired tag elsewhere in the original SHALL NOT cause a refusal. The tags SHALL be read the way the `details` tags are (the parser's HTML blocks and inline HTML, letter case ignored, the name ending at whitespace, `/` or `>`), so a tag in a code span, a code block, an HTML comment or an autolink is text and `<br>` is not `<b>`. The refusal message SHALL list the names that do not pair. `prepare` SHALL record the refusal as `REASON=unclosed-block`.

#### Scenario: A strike-through left open

- **GIVEN** a section followed by `## Current Status`
- **WHEN** the replacement is `foo <s>bar`
- **THEN** `compose-correction` exits 6, its message names `<s>`, and nothing is previewed or written

##### Example: inline formatting tags in a replacement

| Replacement | compose-correction |
| --- | --- |
| `foo <s>bar` | 6 |
| `new <X>text` for each of the fourteen names X | 6 |
| `new <X>text</X> more` for each of the fourteen names X | 0 |
| `new </b>text<b> more` | 6 |
| `new <S>text <A HREF="…">link` | 6, the message lists `<a>, <s>` |
| `<br>`, `<span>`, `<img>`, `<abbr>`, `<summary>`, `<sub>` unclosed; `<b>` in a code span; `<i>` in a fence; `<u>` in an HTML comment; an autolink | 0 |
| `one <b>bold`, a blank line, `still </b> two` | 0 |
| `foo <s>bar` as a whole-comment replacement | 6 |
| a clean replacement, while another section of the original holds an unclosed `<b>` | 0 |

<!-- @trace
source: idd-441-inline-format-tags
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/edit-run/test.sh
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
-->

---
### Requirement: A refusal about quotations says what happened to them

When the verbatim blocks of the replacement are not those of the original region, `check-correction` SHALL exit 6 with one of two messages. When a block of the original is missing from the replacement (dropped, or changed in any byte), the message SHALL say that a quotation is not preserved and SHALL name a missing block. When no block is missing and the replacement holds one the original does not, the message SHALL say that the replacement adds a quotation, SHALL name the added block, and SHALL say where the words go instead: a decision comment, with ordinary text in the section.

#### Scenario: A quotation is added and none is touched

- **GIVEN** a `## Problem` section with one `Original text` quotation
- **WHEN** the replacement keeps that quotation byte for byte and holds a second one
- **THEN** `check-correction` exits 6, the message says a quotation is added and names the second one, and it does not say that a quotation was not preserved

##### Example: a quotation the replacement adds

| Replacement | Message |
| --- | --- |
| the quotation of the section, and a new one | adds a quotation; names the new one; names the decision comment |
| a new quotation in place of the old one | does not preserve a quotation; names the old one |
| a section without a quotation gets one | adds a quotation |

<!-- @trace
source: idd-788-added-quotation
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
-->

---
### Requirement: Quoted attributes and the open attribute count when tags are read

When the correction checks read HTML tags, a quoted attribute value SHALL be part of its tag whatever it holds: `<details title="a < b">` is one opening tag, and the `<s>` in `<span title="<s>">` is no tag. A tag of the tracked list whose quotes do not pair SHALL still count as a tag. For `--section`, `compose-correction` SHALL also refuse with exit 6 (`REASON=unclosed-block`) when a `details` element that is open after the replaced section starts expanded in one text and collapsed in the other; it starts expanded when its opening tag has the attribute `open`, in any letter case and with any value. `check-correction` SHALL compare how many times each verbatim block is hidden, not whether one is: it SHALL refuse with exit 6 when a block is hidden more often in the replacement than in the original region.

#### Scenario: The closing tag stands below the section

- **GIVEN** a section that opens `<details open>`, whose `</details>` stands below the next heading
- **WHEN** the replacement opens `<details>` there
- **THEN** `compose-correction` exits 6, because the text below the section would start collapsed

#### Scenario: One of two equal quotations is already folded

- **GIVEN** a section with the same quotation twice, once inside a closed `details` pair
- **WHEN** the replacement puts both inside the pair
- **THEN** `check-correction` exits 6

##### Example: what stays folded and what is a tag

| Original section | Replacement | Exit |
| --- | --- | --- |
| `<details open>`, closed below the section | `<details open>` | 0 |
| same | `<details>` | 6 |
| same | `<details title="open">` | 6 |
| `<details>`, closed below the section | `<details open>` | 6 |
| `<details open="">`, closed below the section | `<details class="x" OPEN>` | 0 |
| a closed `<details open>` pair | a closed `<details>` pair | 0 |
| text | `<details title="a < b">`, left open | 6 |
| text | the same with `</details>` | 0 |
| text | `<span title="<s>">x</span>` | 0 |
| text | `<a title="x > y">`, left open | 6 |
| text | `<details title="a>` in an HTML block, left open | 6 |
| the same quotation twice, one folded | one folded | 0 |
| same | both folded | 6 |

<!-- @trace
source: idd-800-rare-tags
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
-->

---
### Requirement: A body file in the user's own temporary directory is read whatever TMPDIR is

The `--body-file` path check of `/idd-edit` SHALL accept a file below one of two directories even where they lie under `/var`: the temporary directory of the helper's own process, and, on macOS, the one the system gives the account (`getconf DARWIN_USER_TEMP_DIR`). This is a closed list. The directory itself, and a directory that is `/` or one of the refused system prefixes, SHALL NOT count. Every other path under `/var`, `/etc` and the credential directories SHALL be refused as before, with exit 5. A refusal as a system path SHALL name the temporary directories that are accepted.

#### Scenario: The file was written in another environment

- **GIVEN** a body file in the macOS temporary directory of the account
- **WHEN** the helper runs with `TMPDIR=/tmp`
- **THEN** the file is read

##### Example: where a body file may be

| Path, with `TMPDIR=/tmp` | Exit |
| --- | --- |
| a file in `DARWIN_USER_TEMP_DIR` (macOS only) | 0 |
| the cache directory beside it (`…/C/…`, macOS only) | 5 |
| `/etc/hosts` | 5 |
| `/var/log/…` | 5, and the message names the directories that are accepted |

<!-- @trace
source: idd-801-own-temp-dir
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
tests:
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
-->

---
### Requirement: Backups of an edit are kept for seven days

Every run of `/idd-edit`, whatever its mode, SHALL delete at its start the backups in its backup directory whose names carry a time more than 7 days ago. It SHALL delete only regular files of this user whose name is one the helper writes (`comment-<id>-<unix time>.md` or `issue-<N>-body-<unix time>.md`, with an optional counter), and SHALL leave everything else, the correction archive included. A file it cannot delete does not stop the edit. The number of days is fixed and is not a setting.

#### Scenario: An old backup

- **GIVEN** a backup made 8 days ago and one made 6 days ago
- **WHEN** another comment is edited
- **THEN** the first is deleted, the second is kept, and the edit goes on

##### Example: which backups the next edit deletes

| File in the backup directory | Afterwards |
| --- | --- |
| `comment-9-<8 days ago>.md` | deleted |
| `issue-9-body-<8 days ago>.md` | deleted |
| `comment-9-<8 days ago>-2.md` | deleted |
| `comment-9-<6 days ago>.md` | kept |
| `notes-<8 days ago>.md`, `comment-9-<8 days ago>.txt` | kept |
| a symbolic link named `comment-10-<8 days ago>.md` | kept |

<!-- @trace
source: idd-378-backup-retention
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/edit-run/test.sh
  - plugins/issue-driven-dev/scripts/tests/auto-tag/test.sh
-->

---
### Requirement: A comment mark inside a quoted value opens no comment

When the correction checks read HTML tags, they SHALL read comments and tags in one pass from left to right. A `<!--` inside a quoted attribute value belongs to the tag, and a tag inside a comment is none.

#### Scenario: The title of a details element holds a comment mark

- **WHEN** a replacement leaves `<details title="a <!-- b" open>` open and has a comment later in the same HTML block
- **THEN** `compose-correction` exits 6

##### Example: comments and quoted values

| HTML block of the replacement | Exit |
| --- | --- |
| `<details title="a <!-- b" open>`, left open, no later comment in the block | 6 |
| the same with `<!-- c -->` below it | 6 |
| `<details>` and `<s>` inside a comment over two lines | 0 |

<!-- @trace
source: idd-802-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/lib/diagnosis.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/issue-body.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
tests:
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/check.py
  - plugins/issue-driven-dev/scripts/tests/manifest-append-callers/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-body/test.sh
  - plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh
  - plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh
  - plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh
-->

---
### Requirement: Proposed corrections that nobody dealt with are listed at close

Before it publishes the closing summary, `idd-close` SHALL run `scripts/open-corrections.py --repo <repository> --issue N` and SHALL show what it prints. The step SHALL NOT ask, SHALL NOT stop the close and is no gate; an orchestrated close runs it and lists the lines in its output. The closing summary SHALL carry one line for each proposal the script calls open, `- 待處理：<target> <section> — <link>`, and one for each it calls not known, `- 不知道：<target> <section> — <link>`, which SHALL NOT be written as 待處理; when the row names no target, the text of its Target and Section cells stands there. When the user says that a proposal is not taken, its line is `- 不採用：<target> <section> — <reason>` instead.

A proposal is a row of the first table below a heading `Proposed Corrections`, outside a fenced code block (a table after it is replacement text), in a comment by an OWNER, MEMBER or COLLABORATOR on the issue or on a pull request that a `## Verify (via PR #P)` comment of the issue points at (the first five; a `## Verify (via …)` comment that names no pull request SHALL be said to be not followed). The same target and section listed again is one proposal, the newest. Its Section cell SHALL be read as a heading, as several headings with `、` between them, or as the whole text; only an empty cell, `（整則）` and `whole-comment` mean the whole text, and no other wording SHALL be taken for it. Because the comment that holds the table is not edited afterwards, the state SHALL NOT be written into it; it is read from what happened later, and only these four states exist:

- **applied**: each section the row names (or the whole text), in the target as it is now, holds the marker of an `/idd-edit --correct` made after the proposal, and the target's author has one of the three associations; or an errata comment for that target was posted after the proposal by such an account; or, for a proposal about the text of the issue, a correction comment (`/idd-comment --type correction`) on that issue was.
- **declined**: a comment by such an account, posted after the proposal, has the line `- 不採用：<target> <section> — <reason>`.
- **not known**: the target is neither the body of the issue nor a comment that was read, or the row names no target; or its Section cell is neither a heading nor the whole text, or names a heading that the target does not have.
- **open**: every other one.

Two limits follow. The marker of a correction of a whole comment stands at the end of the comment, so it does not settle a proposal for one section of it. An errata or a correction comment names no section, so one settles every earlier proposal for its target.

The script SHALL print the Target and Section cells and the address of the comment, and no other text of a table. What could not be read SHALL be said and SHALL NOT be printed as "none".

#### Scenario: an issue is closed with a correction nobody applied

- **GIVEN** an unattended verify that listed a correction of `### Root Cause` in the Diagnosis, and nobody applied it
- **WHEN** `/idd-close` runs
- **THEN** the proposal is listed as open, the closing summary has a line for it, and the close goes on

##### Example: the state of a proposed correction

The proposal is `comment:10`, `### Root Cause`, of 10:00 on 2026-10-02.

| What followed | State |
| --- | --- |
| nothing | open |
| the section holds a correction marker of 11:00 on that day | applied |
| the section holds a marker of 09:00; another section holds one of 11:00; the marker is in a code fence; the target is by an account that cannot write | open |
| an errata comment for `comment:10`, by an account that can write | applied |
| an errata comment for another comment, or by an account that cannot write | open |
| the line `- 不採用：comment:10 ### Root Cause — <reason>` by an account that can write | declined |
| that line for another section, without the section, by an account that cannot write, or from before the proposal | open |
| the row names a comment that is not on this issue, another issue, or no target | not known |
| the Section cell is `Root Cause / Analysis`, `「### Root Cause」` or a heading the comment does not have, whatever markers there are | not known |
| the row names two headings, and a marker of 11:00 is in both; in one of them | applied; open |
| the Section cell is empty, `（整則）` or `whole-comment`, and a marker of 11:00 is anywhere in the comment | applied |
| the row names `issue:5`, `## Expected`, and a correction comment on issue 5 by an account that can write follows | applied |

---
### Requirement: A verify report SHALL NOT be corrected in place

`validate-target` with the mode `--correct` SHALL refuse a comment that is a verify report with exit 4, also when the authenticated `gh` user wrote it, and `correct-prepare` SHALL then report the target as `REASON=R5` and leave the comment as it is. A verify report is a comment whose first line begins with `## Verify: #` and a digit; blank lines and lines that hold one whole HTML comment are not counted as its first line, as the verify gate reads it. The refusal SHALL point to `/idd-comment --type errata` and SHALL say that no note is put on the report either.

The reason: the gate that merges and closes reads only a report that was not edited after it was posted (capability `idd-pr-hitl-modes`), so a corrected sentence would turn a clean report into one that cannot be read and cost a whole round of verify. The other modes of `/idd-edit`, which show a preview and ask, are not refused.

#### Scenario: A sentence of the run's own verify report is wrong

- **GIVEN** a verify report posted by the authenticated `gh` user, with a wrong sentence outside its findings
- **WHEN** `/idd-edit comment:<id> --correct` or `/idd-comment --type errata --target-comment <id>` runs on it
- **THEN** the report is not edited, and the refusal points to an errata comment

##### Example: which comments --correct takes for a verify report

| The user's own comment begins with | `validate-target … --correct` |
| --- | --- |
| `## Verify: #42`, also with text after the number, with blank lines or a `<!-- idd:comment type=verify -->` line before it, or with CRLF line ends | exit 4 |
| `## Diagnosis`; `## Verification: #42`; `## Verify (via PR #7)`; `> ## Verify: #42`; `Verify: #42`; nothing | exit 0 |
| `## Implementation Complete`, with a `## Verify: #42` line further down | exit 0 |