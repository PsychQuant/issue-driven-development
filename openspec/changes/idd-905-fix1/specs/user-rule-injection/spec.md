## MODIFIED Requirements

### Requirement: SessionStart rule injection is minimal and canonical-aligned

The plugin SHALL ship a SessionStart hook (`hooks/hooks.json` + `hooks/session-start-commit-rule.sh`) whose output is at most 5 lines, containing the commit issue-reference iron rules, a pointer to the canonical rule file, and one line on issue write-back with the installed path of `rules/issue-write-back.md`. The hook content SHALL be statically defined except that installed path, and token-aligned with the canonical rule files. After a context compaction a second SessionStart hook prints at most one line (capability `skill-section-reader`); the 5 lines SHALL be the limit of both together.

#### Scenario: Hook artifact is wired for SessionStart

- **WHEN** the drift-guard test inspects the shipped hook artifacts
- **THEN** `hooks/hooks.json` wires exactly one SessionStart command entry without a matcher, to the executable hook script, whose direct execution prints at most 5 lines containing the issue-reference discipline and the canonical rule file path (artifact-level coverage; runtime hook discovery is Claude Code's contract — `hooks/hooks.json` is the documented auto-discovery location)
- **AND** the only other SessionStart entry is the one with the matcher `compact`

#### Scenario: Drift guard enforces alignment

- **WHEN** the drift-guard test runs
- **THEN** it asserts the hook output is ≤ 5 lines AND the key tokens (`(#N)`, `Refs #N`, close-keyword adjacency warning, `/idd-close`, canonical path) appear in both the hook output and `plugins/issue-driven-dev/rules/commit-issue-reference.md`

##### Example: the lines of a session that starts after a compaction

- **GIVEN** a session that used `/idd-all`
- **WHEN** its context is compacted, and every command that `hooks/hooks.json` has for that start runs
- **THEN** two commands run, one of them names the skills to read back, and together they print at most 5 lines
