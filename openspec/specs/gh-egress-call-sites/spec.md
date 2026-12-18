# gh-egress-call-sites Specification

## Purpose

TBD - created by archiving change 'idd-427-wire-remaining-egress'. Update Purpose after archive.

## Requirements

### Requirement: The plan, clarify, residue and chain-audit writes go through the wrapper

The four writes below SHALL be dispatched by `scripts/gh-egress.sh` with `--scrub-attested "$SCRUB_LEVEL"`, after the privacy self-review of `rules/privacy-scrubbing.md`, and SHALL NOT call `gh issue` directly. None of them SHALL be piped into another command: the status of a pipeline is that of its last command, and a refusal would read as success. Each of the four skills SHALL list a `privacy_scrub_gate` task in its Step 0 task list.

| Skill | Write | Verb | When the wrapper refuses or gh fails |
| --- | --- | --- | --- |
| `idd-plan` Step 2 | the Implementation Plan comment | `comment` | the skill stops and does not enter Plan Mode |
| `idd-clarify` Step 6 | the annotated issue body | `edit` | the skill aborts; the issue body is unchanged |
| `idd-close` Step 3.6 | a residue follow-up issue | `create` | that item is recorded as `Not filed`, never as `Filed` |
| `idd-all-chain` Step 0.4 | the proceed-anyway audit block in the root issue body | `edit` | one warning line is printed, the chain goes on, and the Phase 4 report lists the audit that was not written |

`idd-all-chain` SHALL NOT write the root issue body when it could not read the current body.

#### Scenario: The clarify write is refused

- **WHEN** `idd-clarify` Step 6 runs with an empty `NEW_BODY`
- **THEN** `gh-egress.sh edit` exits 15, the skill aborts, and the issue body is unchanged

#### Scenario: A residue follow-up cannot be filed

- **WHEN** `gh-egress.sh create` refuses the residue follow-up of `idd-close` Step 3.6
- **THEN** the audit block records `Not filed` with the title and the reason, and no issue number is used for that item

##### Example: the four writes that went around the wrapper

| Skill file | The raw line that is gone | What is there instead |
| --- | --- | --- |
| `skills/idd-plan/SKILL.md` | `gh issue comment $NUMBER --repo $GITHUB_REPO --body "$IMPLEMENTATION_PLAN"` | `gh-egress.sh" comment … --scrub-attested "$SCRUB_LEVEL"` |
| `skills/idd-clarify/SKILL.md` | `gh issue edit "$NUMBER" --repo "$GITHUB_REPO" --body "$NEW_BODY"`, piped into `tail -1` | `gh-egress.sh" edit …`, no pipe |
| `skills/idd-close/SKILL.md` | `NEW_ISSUE_URL=$(gh issue create --repo "$GITHUB_REPO"` | `NEW_ISSUE_URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create --repo "$GITHUB_REPO"`, and a `Not filed: ` line |
| `skills/idd-all-chain/SKILL.md` | `gh issue edit "$ROOT_ISSUE" -R "$GITHUB_REPO" --body "$NEW_BODY"` | `gh-egress.sh" edit …`, and `audit not written` when the body cannot be read |
| all four | — | `TaskCreate(name="privacy_scrub_gate"` in Step 0 |

<!-- @trace
source: idd-427-wire-remaining-egress
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-plan/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh
-->