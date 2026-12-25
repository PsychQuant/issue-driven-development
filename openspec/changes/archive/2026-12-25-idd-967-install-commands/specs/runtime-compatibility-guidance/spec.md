## ADDED Requirements

### Requirement: Install commands name the marketplaces that plugin.json declares

The plugin depends on plugins of other marketplaces, and `plugins/issue-driven-dev/.claude-plugin/plugin.json` names the marketplace of each. An install command in the text of the plugin (the root README, and the README, skills, references and scripts of `plugins/issue-driven-dev`) SHALL agree with that file:

- A command that installs one of the dependencies, `claude plugin install <name>@<marketplace>`, SHALL name the marketplace that plugin.json declares for it. Unless that is `claude-plugins-official`, which Claude Code adds by itself, the same line SHALL add the marketplace first.
- A code block that installs `issue-driven-dev` itself SHALL first add its own marketplace and that of every dependency, because Claude Code does not load the plugin while one of them is missing.

The changelog is a record and is not read for this.

#### Scenario: a reader runs an install command from the text

- **WHEN** a person runs an install command that a skill prints or a document shows
- **THEN** Claude Code finds the plugin in the marketplace the command names
- **AND** after a block that installs `issue-driven-dev`, the plugin loads

##### Example: the hint for a missing dependency

- **GIVEN** plugin.json declares `parallel-ai-agents` in the marketplace `parallel-ai-agents`
- **WHEN** the install commands of the dependencies are read from the text of the plugin
- **THEN** each names the declared marketplace, and `parallel-ai-agents@psychquant-claude-plugins` is reported as wrong

##### Example: the blocks that install the plugin

- **GIVEN** plugin.json declares dependencies in `claude-plugins-official`, `parallel-ai-agents` and `codex-pro`
- **WHEN** the code blocks with `claude plugin install issue-driven-dev@issue-driven-development` are read
- **THEN** each has a `claude plugin marketplace add` line for all three before that command, and a block without one of them is reported
