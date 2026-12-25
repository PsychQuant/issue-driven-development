# runtime-compatibility-guidance Specification

## Purpose

TBD - created by archiving change 'codify-claude-canonical-runtime'. Update Purpose after archive.

## Requirements

### Requirement: Claude Code is the canonical IDD runtime

IDD skills SHALL treat Claude Code as the canonical runtime for workflow semantics. Other agent runtimes that load the same skill source tree through compatibility shells MUST preserve the Claude-defined workflow semantics or explicitly mark any degraded fallback.

#### Scenario: non-Claude runtime cannot provide an equivalent primitive

- **WHEN** a non-Claude runtime encounters a Claude-native primitive that it cannot faithfully emulate
- **THEN** it documents the behavior as degraded rather than silently weakening the workflow gate
- **AND** it does not redefine the canonical skill semantics

##### Example: structured user choice is unavailable

- **GIVEN** Claude Code exposes `AskUserQuestion` with structured choices
- **AND** Codex support only has a plain-text user prompt available for that workflow
- **WHEN** a skill requires the user to choose between `diagnose`, `implement`, and `verify`
- **THEN** the Codex mapping documents the fallback as degraded
- **AND** the skill still treats the Claude Code behavior as canonical

---
### Requirement: Shared skills tree remains canonical

The repository SHALL keep `plugins/issue-driven-dev/skills/` as the canonical source tree for IDD skill behavior. Platform-specific support MUST prefer compatibility references, adapters, or plugin shell metadata before introducing a forked skill tree.

#### Scenario: Codex support needs tool interpretation

- **WHEN** Codex support needs to interpret a Claude-native tool contract
- **THEN** the mapping is documented in a reference file or adapter layer
- **AND** `skills-codex/` is not introduced unless a specific incompatibility is documented

---
### Requirement: Runtime tool mappings are explicit

The plugin documentation SHALL provide runtime tool mapping references for Claude Code and Codex. The Codex mapping MUST name unsupported or degraded behavior explicitly.

#### Scenario: maintainer reviews runtime compatibility

- **WHEN** a maintainer needs to assess whether a skill can run under Codex
- **THEN** they can compare `references/claude-code-tools.md` and `references/codex-tools.md`
- **AND** both references use the same tool-contract vocabulary
- **AND** Codex-specific limitations are visible in the mapping

---
### Requirement: Documentation avoids full-parity claims

The plugin documentation SHALL distinguish between loading the shared skill tree and achieving full runtime parity. Documentation MUST NOT imply that a compatibility shell makes every Claude-native skill contract fully equivalent in another runtime.

#### Scenario: user reads runtime support docs

- **WHEN** a user reads the plugin README
- **THEN** they see that Claude Code is the canonical runtime
- **AND** they see that other runtimes are compatibility consumers of the same skills
- **AND** they see references for runtime tool mappings

##### Example: README points to compatibility references

- **GIVEN** a user opens `plugins/issue-driven-dev/README.md`
- **WHEN** they read the runtime support section
- **THEN** they see that `skills/` is shared across supported shells
- **AND** they see links to `references/claude-code-tools.md` and `references/codex-tools.md`

---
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
