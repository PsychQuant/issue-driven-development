## MODIFIED Requirements

### Requirement: Skills that detect errors SHALL propose corrections, not apply them

`idd-verify`, `idd-diagnose`, `idd-reorganize` and `idd-implement` SHALL, when their analysis (for `idd-implement`: the implementation, as when the root cause turns out not to be the one the Diagnosis names) shows that a statement already published in the issue body or an issue comment is wrong, add a `### Proposed Corrections` block to their own report (for `idd-implement`: the Implementation Complete comment). These four skills are the whole list; `idd-close` has no such step, because it runs right after `idd-verify`, which has one. `idd-implement` SHALL follow the rules as `idd-verify` Step 3.5 states them, by reference, and SHALL NOT carry a copy of them. Each entry SHALL name the target (`comment:<id>` or `issue:<N>`), the section heading, a one-line statement of what is wrong, and the exact `/idd-edit ... --correct` command; when the target is not the invoking user's own content, or the wrong text is in an issue body and belongs to no heading, the entry SHALL instead give `/idd-comment --type errata --target-comment <id>` for a comment or `/idd-comment --type correction` for an issue body (untitled text in the user's own comment is reachable with `--scope whole-comment`). In attended mode the skill SHALL ask the user, per entry, whether to run the command now; in unattended mode the skill SHALL only list the entries and SHALL NOT invoke `/idd-edit`. These skills SHALL NOT write to the archive or PATCH the target themselves. The posted command is a proposal collaborators can edit: a skill that runs it SHALL rebuild the arguments from its own values (the target id all digits, the section an ATX heading line) and SHALL NOT paste the published cell. In attended mode the user's choice to run the command is the confirmation: the question SHALL show the full replacement text, the replacement SHALL be written to a new directory made for that run, the command SHALL carry `--repo` and `--note`, and `/idd-edit --correct` SHALL then write after its preview without asking a second time unless a privacy hit, the #272 question or the `enforce` level makes it ask.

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

