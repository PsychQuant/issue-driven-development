## RENAMED Requirements

- FROM: ### Requirement: A person types four commands
  TO: ### Requirement: A person types a closed list of commands

## MODIFIED Requirements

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
