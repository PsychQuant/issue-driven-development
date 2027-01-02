# idd-route-candidates Specification

## Purpose

Which agents `idd-route recommend` is asked to choose between. `idd-verify` records the model that did the work; the candidates come from those records, so that a new model needs no edit.

## Requirements

### Requirement: The candidates are the recorded agents

`idd-diagnose` Step 3.7, and `/idd-route:recommend` when the user gives no `--candidates`, SHALL ask `idd-route recommend` about the agents recorded in the repository's stats file and in the global stats file, as `scripts/route-candidates.py` prints them. No skill or document of the two plugins SHALL hold a list of Claude models to choose from.

Of the names that `idd-route` puts in one family (it replaces the minor version, so `claude-opus-4.7` and `claude-opus-4.8` are both `claude-opus-4.x`), only the one recorded last SHALL be listed; of two records with the same time, the later line counts. Codex agents SHALL come first, then Claude agents, then others; within each group the one recorded last SHALL come first. When no codex agent is recorded `codex-xhigh` SHALL be listed, and when no Claude agent is recorded `claude` SHALL be listed. `codex-gpt-5.5-xhigh`, the former name of `codex-xhigh`, SHALL NOT be listed. A stats file that does not exist holds no record, and a line without a usable agent name SHALL be left out.

#### Scenario: a model that was not used before

- **GIVEN** a stats file whose last record names `claude-fable-5`, a model that no skill names
- **WHEN** `idd-diagnose` reaches Step 3.7
- **THEN** `claude-fable-5` is one of the candidates

##### Example: what the stats files hold

| recorded, the latest first | candidates |
| --- | --- |
| nothing, or no file | `codex-xhigh,claude` |
| `claude-fable-5` | `codex-xhigh,claude-fable-5` |
| `codex-xhigh` | `codex-xhigh,claude` |
| `claude-fable-5`, `claude-opus-5.5`, `claude-opus-4.7`, `codex-xhigh` | `codex-xhigh,claude-fable-5,claude-opus-5.5,claude-opus-4.7` |
| `claude-opus-4.8`, `claude-opus-4.7` | `codex-xhigh,claude-opus-4.8` |
| `claude-opus-4.7`, `claude-opus-4.8` | `codex-xhigh,claude-opus-4.7` |
| `other-agent-2`, `gpt-6-high`, `claude-fable-5` | `gpt-6-high,claude-fable-5,other-agent-2` |
| `codex-gpt-5.5-xhigh` | `codex-xhigh,claude` |
| lines that are no JSON object, have no agent, or have one that is no name (`a,b`) | those lines are left out |
| a file that cannot be read | the script prints no list and exits 1; Step 3.7 goes on with `codex-xhigh,claude` |

#### Scenario: the script is in the other plugin

- **WHEN** `/idd-route:recommend` runs without `--candidates`
- **THEN** it takes the script from the `issue-driven-dev` plugin beside it, and when that plugin is not there it does not call the binary and says to install the plugin or to pass `--candidates`

##### Example: where the skill finds the script

| `issue-driven-dev` | result |
| --- | --- |
| in the plugin cache as 3.9.0 and 3.10.0 | the script of 3.10.0 is used |
| in the same checkout | its script is used |
| not there | the binary is not called; one line says how to install it |
| there, and a stats file cannot be read | the binary is not called; the reason and one line are printed |
| any, and the user gave `--candidates` | the given list is used as it is |
| any, and the line for `--candidates` was left as the placeholder | the same as not given |
