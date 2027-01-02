# skill-entry-points Specification

## Purpose

Which skills a person types as a command and which ones only Claude calls, and how the texts of the plugin name them.

## Requirements

### Requirement: A person types a closed list of commands

Five skills of the plugin `issue-driven-dev` SHALL be commands that a person types: `idd-issue`, `idd-all`, `idd-list`, `idd-close` and, because only a person decides on a release, `idd-release`. This is a closed list and SHALL NOT be extended by similarity. Every other skill of the plugin SHALL carry `user-invocable: false` in its frontmatter, which keeps it out of the `/` menu and keeps Claude Code from running it when a person types its name, while Claude and other skills can still call it. No skill of the plugin SHALL carry `disable-model-invocation`, which would stop Claude as well.

The plugin README, the plugin `CLAUDE.md`, `references/usecase-routing.md` and `docs/commands.md` SHALL name these five, and SHALL say that everything else is asked for in words. The README's Quick Start SHALL tell a person to type only these five. A change that adds, removes or renames an entry point SHALL change these documents too.

#### Scenario: A person opens the slash menu

- **WHEN** a person types `/idd-` in a session with the plugin
- **THEN** the menu offers `idd-issue`, `idd-all`, `idd-list`, `idd-close` and `idd-release`, and no other skill of the plugin
- **AND** Claude can still call every skill of the plugin

##### Example: the frontmatter of each skill

| Skill | `user-invocable` | `disable-model-invocation` |
| --- | --- | --- |
| `idd-issue`, `idd-all`, `idd-list`, `idd-close`, `idd-release` | not there | not there |
| every other directory below `skills/` with a `SKILL.md`, a new one included | `false` | not there |

---
### Requirement: A skill synchronises the status itself

No skill and no row of `references/usecase-routing.md` SHALL tell a person to run `/idd-update`. A skill that needs the `## Current Status` of an issue to be up to date SHALL call `idd-update` itself:

- an unattended `/idd-all` run on a meeting issue calls it before it prints the Action items; when the body still does not show the phase `diagnosed`, the item says that the synchronisation of this run did not reach the body, if the run diagnosed it, and names the next step all the same;
- `/idd-plan` on a meeting issue calls it before it drafts a plan, and then looks for a Meeting Plan itself, with `scripts/meeting-deliverable.py`: the latest `## Meeting Plan` comment by an OWNER, MEMBER or COLLABORATOR, with no `## Plan Aborted` comment by such an author after it. When there is one, `/idd-plan` SHALL stop without a second one, unless the user says that the plan is to be written again. The phase SHALL NOT decide this: `planning` is written for an `## Implementation Plan` of any author too. When the comments cannot be read, `/idd-plan` SHALL stop;
- the way back from a closed issue relies on `idd-comment`, which synchronises after its note.

`idd-list` SHALL NOT synchronise: it changes no issue.

#### Scenario: The status of an issue has to be synchronised

- **WHEN** a step of a skill finds the status of an issue out of date, or the user says that it is
- **THEN** Claude runs `idd-update`, and nobody is asked to type it

##### Example: the places that told a person to run it

| Place | Before | Now |
| --- | --- | --- |
| `idd-update`, description and last section | can also be run by hand | Claude calls it when the user asks for a synchronisation |
| `idd-list`, an issue without a phase | run `/idd-update` first | the phase is shown, no command |
| `idd-list`, a meeting whose plan was posted and not synchronised | run `/idd-update` first | `/idd-plan` synchronises and stops when the plan is there |
| `idd-close`, the way back from closed | a third command | `idd-comment` synchronises |
| `idd-all`, the Action item of a meeting | run `/idd-update` first | the run synchronises before it prints the item |
| `idd-diagnose` and `idd-comment`, last step | or run it by hand | the skill calls it |
| `usecase-routing.md`, rows 17 and 31 | the command | said in words, called by Claude |
| `docs/commands.md`, a blocked issue | clear `### Blocking` through `/idd-update` | the person says that the blocker is gone, Claude clears it |

#### Scenario: A meeting has an Implementation Plan of a stranger

- **WHEN** `/idd-plan` runs on a meeting issue on which an account without write access posted `## Implementation Plan` or `## Meeting Plan`
- **THEN** neither comment stops it: the Meeting Plan is drafted

##### Example: what stops a second Meeting Plan

The block of `idd-plan` Step 1 runs as written, with a stand-in for `gh`. A trusted author is an OWNER, MEMBER or COLLABORATOR.

| comments after the Diagnosis | exit | `/idd-plan` |
| --- | --- | --- |
| `## Implementation Plan`, of any author | 0 | goes on |
| `## Meeting Plan` of a stranger | 0 | goes on |
| `## Meeting Plan` of a trusted author | 3, names the comment | stops |
| the same, then `## Plan Aborted` of a trusted author | 0 | goes on |
| the same, then `## Plan Aborted` of a stranger | 3 | stops |
| the same, aborted by a trusted author, then a new `## Meeting Plan` of one | 3, names the new one | stops |
| cannot be read | 1 | stops |
