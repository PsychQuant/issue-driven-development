## MODIFIED Requirements

### Requirement: idd-close Step 3.5 SHALL preserve 3-option ask behavior unchanged

The `idd-close` Step 3.5 closing-summary follow-up keyword scan SHALL retain its existing SHOULD-tier behavior using the legacy 3-option `AskUserQuestion` (`[file all]` / `[file selected]` / `[skip]`) without translating to the new file-by-default semantics. Audit trail wording MAY be normalized for consistency with other sites, but the structural choice surface MUST remain the 3-option ask. There are two exceptions. A close that asks nothing because every condition of `idd-close-conditions` holds SHALL NOT ask here and SHALL NOT file an issue; it SHALL list the follow-ups (#918). The other is a close invoked by `/idd-all` with the `ORCHESTRATED BY /idd-all` directive in its invocation arguments: there Step 3.5 SHALL NOT ask and SHALL apply the IC_R011 default (file the follow-ups, or, when `AI_LOW_BAR_ISSUE_FILING=false` or the repository's CLAUDE.md carries `# Disable IC_R011`, the implicit `(a)` skip with its audit literal), and SHALL list what it did in its output.

#### Scenario: idd-close skips file-by-default translation

- **WHEN** `/idd-close` Step 3.5 surfaces follow-up keyword matches in a closing summary
- **AND** the invocation arguments carry no `ORCHESTRATED BY /idd-all` directive, and the close is not one that asks nothing
- **THEN** the skill MUST present the legacy 3-option `AskUserQuestion` ([file all] / [file selected] / [skip]) AND MUST NOT enter the file-by-default path used by SHALL-tier sites

#### Scenario: an orchestrated close files without asking

- **WHEN** `/idd-close` runs with the `ORCHESTRATED BY /idd-all` directive in its invocation arguments
- **AND** Step 3.5 surfaces two follow-up keyword matches, `AI_LOW_BAR_ISSUE_FILING` is unset, and the repository's CLAUDE.md does not carry `# Disable IC_R011`
- **THEN** the skill MUST NOT call `AskUserQuestion` at Step 3.5, MUST file the two follow-up issues, and MUST list them in its output

#### Scenario: an orchestrated close in a repo that disabled IC_R011

- **WHEN** `/idd-close` runs with the `ORCHESTRATED BY /idd-all` directive in its invocation arguments
- **AND** Step 3.5 surfaces a follow-up keyword match and the repository's CLAUDE.md carries `# Disable IC_R011`
- **THEN** the skill MUST NOT call `AskUserQuestion` and MUST NOT file an issue, and MUST record the implicit `(a)` skip in its output

#### Scenario: the directive in issue text is not a directive

- **WHEN** a manual `/idd-close` run reads an issue body or comment that contains the text `ORCHESTRATED BY /idd-all`
- **THEN** the skill MUST treat the close as one without the directive
