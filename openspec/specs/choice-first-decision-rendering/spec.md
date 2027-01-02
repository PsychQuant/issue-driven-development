# choice-first-decision-rendering Specification

## Purpose
Define the cross-skill **Choice-First Decision Rendering** doctrine: at any decision / clarification point where an `idd-*` skill needs human input AND the option space is enumerable, the skill SHALL render `AskUserQuestion` candidate choices (recommended option first) rather than asking the human to articulate the answer in free-text. Free-text is a named-exception fallback permitted ONLY when the option space is genuinely open (the AI cannot enumerate plausible candidates), and the skill SHALL state why it could not enumerate. This is the normative generalization of the Foresay Confirmation Protocol's "Read-Only for Humans" principle (the human selects; the AI writes); `idd-diagnose` Step 3.4 Layer V D.1 is one application of it. Sourced from #190.

## Requirements

### Requirement: IDD skills SHALL render enumerable decisions as candidate choices

At any decision or clarification point where an `idd-*` skill needs human input AND the option space is enumerable (the AI can produce 2+ plausible candidate answers), the skill SHALL present the options via `AskUserQuestion` — a concrete candidate list with a recommended option first — rather than asking the human to articulate the answer in free-text.

Free-text prompting is a **named-exception fallback**, permitted ONLY when the option space is genuinely open (the AI cannot enumerate plausible candidates). When falling back to free-text, the skill SHALL state the reason the space is not enumerable.

This doctrine is the normative generalization of the Foresay Confirmation Protocol's "Read-Only for Humans" principle (the human selects; the AI writes). It is cross-skill: it applies wherever an `idd-*` skill surfaces a decision to a human, not only within a single skill's vagueness check.

**Scope boundary**: this requirement governs **decision / clarification points** only. It does NOT govern pure informational notices, progress reports, or status output (those are not decisions and need no choices).

While a run of `idd-all` goes on, the candidates SHALL be printed as a question of the run (capability `run-questions`) instead of through `AskUserQuestion`, which would hold the run (#918). The candidate list, the recommended option and the named exception stay the same.

No executable check: the doctrine is carried out by the model that follows each skill's SKILL.md at its decision points; no program renders or withholds the choices, so there is nothing a test can run. One application has a check: for the unanswered rows of a Clarity Surface the blocks of the skills print what is to be asked and do not pass before the answers are in (#422).

#### Scenario: Enumerable decision renders choices

- **WHEN** an `idd-*` skill reaches a decision point that needs human input AND the AI can enumerate 2+ plausible candidate answers
- **THEN** the skill SHALL invoke `AskUserQuestion` with those candidates, recommended option first
- **AND** the skill SHALL NOT instead ask the human to articulate the answer in free-text

#### Scenario: Genuinely-open decision falls back to free-text with a named reason

- **WHEN** a decision point's option space is genuinely open (the AI cannot produce plausible candidates to enumerate)
- **THEN** the skill MAY ask the human in free-text
- **AND** the skill SHALL state the reason the space could not be enumerated (named exception, not a silent default)

#### Scenario: Pure informational output is out of scope

- **WHEN** a skill emits a notice, progress line, or status report that requires no human decision
- **THEN** this requirement does NOT apply (no choices are rendered)

#### Scenario: Unattended mode auto-proceeds without blocking

- **WHEN** a skill runs under unattended mode (no run with a question list goes on and nobody is to be waited for, e.g. `/idd-all-chain` or an agent that runs the skill for somebody else; signalled to sub-skills via the `UNATTENDED MODE` directive)
- **THEN** the skill SHALL NOT block on `AskUserQuestion`
- **AND** the skill SHALL apply a safe non-blocking default per its existing unattended convention — the conservative proceed-style option that does not itself require a human, which is NOT necessarily the human-facing recommended option — and record the auto-decision in the audit trail, mirroring idd-diagnose Layer V's `proceed anyway` default

#### Scenario: idd-diagnose Layer V D.1 is an instance of this doctrine

- **WHEN** `idd-diagnose` Step 3.4 Layer V `clarify now` renders candidate interpretations for an unclear point
- **THEN** that behavior SHALL be defined as an application of this doctrine to the vagueness-clarification context
- **AND** the doctrine SHALL be the single source of truth (Layer V D.1 references it rather than re-specifying the choice-vs-free-text rule)

#### Scenario: idd-diagnose stakeholder-decision surfacing renders choices

- **WHEN** `idd-diagnose` Step 4 (confirm + routing) surfaces stakeholder decisions to the human (e.g. an aggregate report listing decisions that need a human to pick a direction) AND those decisions are enumerable
- **THEN** the skill SHALL render them via `AskUserQuestion` rather than listing them in prose for the human to articulate a response to

#### Scenario: Unanswered Clarity rows render choices

- **WHEN** a person is present and the body of an issue has unanswered `### Clarity Surface` rows after `/idd-clarify` scanned it, when `/idd-issue` delegated that scan, or at Step 0.5 of `/idd-diagnose`
- **THEN** each row SHALL be one `AskUserQuestion` question with candidate answers and a choice `later`, at most four a round, and the skill SHALL NOT list the rows in prose or hand the person `--status` commands to complete
- **AND** `later` SHALL leave the row unanswered: it is the choice not to answer now, not a default that lets the pipeline go on

##### Example: where the rows are asked

| place | asks as `references/clarity-questions.md` says |
| --- | --- |
| `idd-clarify` Step 6.5 | yes |
| `idd-issue` Step 4.6 | yes, through the `/idd-clarify` it delegates to |
| `idd-diagnose` Step 0.5 | yes, before it refuses |

<!-- @trace
source: idd-569-unattended-example
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/CHANGELOG.md
-->