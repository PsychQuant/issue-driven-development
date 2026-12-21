## ADDED Requirements

### Requirement: idd-all says so when the session is not in auto permission mode

An unattended `/idd-all` run SHALL be run with the session in `auto` permission mode. The plugin SHALL read the mode in a hook, because a skill cannot read it. When `/idd-all` starts, typed by the user or invoked through the Skill tool, and the session's mode is neither `auto` nor `bypassPermissions`, the hook SHALL add one line of context that names the mode and says how to start a session in `auto` mode. In every other case it SHALL print nothing. The hook SHALL NOT deny or block a prompt or a tool call, and SHALL exit 0 on any input, including input it cannot read. `idd-all` SHALL print that line to the user before its first tool call, and SHALL put it in the run report of an unattended run. It SHALL use only the line that came with this invocation: a line left in the context by an earlier turn does not count, because the mode may have changed since.

#### Scenario: An unattended run starts in the default mode

- **GIVEN** the session's permission mode is `default`
- **WHEN** the user types `/idd-all #5`
- **THEN** the hook adds one line that names `default` and `--permission-mode auto`
- **AND** the prompt is not blocked

#### Scenario: Input the hook cannot read

- **WHEN** the hook receives input that is not a JSON object, or that has no permission mode
- **THEN** it prints nothing and exits 0

##### Example: what the hook prints

| What starts | Permission mode | Printed |
| --- | --- | --- |
| typed `/idd-all #5` | `default` | one line |
| typed `/idd-all #5` | `acceptEdits` | one line |
| typed `/idd-all #5` | `plan` | one line |
| typed `/idd-all #5` | `dontAsk` | one line, saying the call is denied |
| typed `/idd-all #5` | `auto` | nothing |
| typed `/idd-all #5` | `bypassPermissions` | nothing |
| the Skill tool with `idd-all` | `default` | one line |
| typed `/idd-list` | `default` | nothing |
| the Skill tool with `idd-verify` | `default` | nothing |
| typed `/idd-all #5` | absent | nothing |

### Requirement: A rejected plan leaves the issue at diagnosed

When the user rejects or aborts the plan that `idd-plan` presents, the phase of the issue SHALL stay `diagnosed`. `idd-plan` SHALL NOT set it to `needs-fix`: that phase SHALL mean that a verify did not pass, and nothing else. The comment that records the abort SHALL have the heading `## Plan Aborted`, and `idd-plan` SHALL post it before it synchronises the status of the issue, so that the synchronisation sees it; `idd-update` and `idd-list` SHALL read a `## Plan Aborted` comment by an account that can write as the phase `diagnosed`, whatever plan comment precedes it.

#### Scenario: The plan is rejected

- **GIVEN** an issue with a Diagnosis and an Implementation Plan comment
- **WHEN** the user rejects the plan in plan mode
- **THEN** `idd-plan` posts a comment with the heading `## Plan Aborted`
- **AND** the phase of the issue is `diagnosed`, and the next step the list suggests is to plan again

##### Example: phase by the last comment

| Last phase comment | Phase |
| --- | --- |
| `## Diagnosis` | `diagnosed` |
| `## Implementation Plan` | `planning` |
| `## Plan Aborted` after `## Implementation Plan` | `diagnosed` |
| `## Verify` that did not pass | `needs-fix` |
