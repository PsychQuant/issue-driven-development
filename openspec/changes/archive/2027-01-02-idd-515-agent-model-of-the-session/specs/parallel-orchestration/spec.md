## ADDED Requirements

### Requirement: An agent that does the main agent's own work runs on the session's model family

Every agent that an IDD skill dispatches SHALL carry an explicit `model`. What the agent does decides the value, by the two closed lists of `references/parallel-orchestration.md`, section `Dispatch model`. A kind of agent that is on neither list SHALL be added to one before a skill dispatches it, and SHALL NOT be treated as one of them because it resembles an entry.

- An agent that reads and reports SHALL carry the value of `IDD_AGENT_MODEL`, and `opus` when it is not set, as the capability `idd-verify` resolves it.
- An agent that does work the main agent would otherwise do itself SHALL carry the family of the session's model at the moment of dispatch: `fable`, `opus`, `sonnet` or `haiku`. The size of the work does not matter. `IDD_AGENT_MODEL` SHALL NOT be read for it, and no `effort` SHALL be passed.

Three cases differ for the second kind. When the family of the session is none of the four, the agent SHALL be dispatched without a `model`, and the main agent SHALL say so. While `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` is on, no `model` can be passed, and the main agent SHALL name the model the agent runs on. When the user named a model in the conversation, that one SHALL be used.

When it dispatches such an agent, the main agent SHALL say what the agent does, for which issue and on which family. When the model of the session changes while such an agent runs, the next message SHALL name the agents that are still on the old family; they SHALL NOT be stopped or started again, and agents dispatched afterwards SHALL carry the new family. The report that `/idd-all` prints for an issue and the report of `/idd-all-chain` SHALL have a line `Agents:` with the number of such agents, their family and their work when at least one was dispatched, and no such line otherwise; the report of a meeting issue has none.

Each place where IDD calls `spectra-apply` (`references/spec-wrapper.md` step 4, `idd-implement` Step 3 and `/idd-all` Step 3b.4) SHALL say that an agent for a `[P]` task is of the second kind.

This requirement says how an agent is dispatched when one is; it does not ask any skill to work on issues at the same time.

No executable check: what is passed and said at a dispatch is done by the model that follows the text; the `dispatch-model` suite reads the lists, the places that point at them and the report templates.

#### Scenario: The work of the agent decides its model

- **GIVEN** a session on Fable with `IDD_AGENT_MODEL=sonnet`
- **WHEN** the main agent hands the implementation of an issue to an agent, and `/idd-verify` then dispatches its reviewers
- **THEN** the agent that implements carries `fable` and the reviewers carry `sonnet`

##### Example: which list names an agent

| Agent | List |
| --- | --- |
| verify reviewer | reads and reports |
| Devil's Advocate | reads and reports |
| driver of the cross-model seat | reads and reports |
| fan-out investigator | reads and reports |
| fan-out synthesis | reads and reports |
| fan-out skeptic | reads and reports |
| `spectra-audit` lens | reads and reports |
| whole issue | the main agent's own work |
| diagnosis | the main agent's own work |
| plan | the main agent's own work |
| implementation | the main agent's own work |
| fix of a verify finding | the main agent's own work |
| sync of a delta spec into the main specs | the main agent's own work |

#### Scenario: A `[P]` task of a change

- **GIVEN** a session on Fable, `IDD_AGENT_MODEL` not set, and a change whose `tasks.md` has two `[P]` tasks in a row
- **WHEN** `idd-implement` calls `spectra-apply` and the two tasks are dispatched as agents
- **THEN** both carry `fable`, not `opus`

#### Scenario: The session changes model while an agent runs

- **GIVEN** an agent that implements #12 on `opus`
- **WHEN** the user changes the session to Fable and the main agent then hands #13 to another agent
- **THEN** the next message says that the agent of #12 is still on `opus`, that agent runs to its end, and the agent of #13 carries `fable`

#### Scenario: The family of the session has no name to pass

- **GIVEN** a session on a model whose family is none of `fable`, `opus`, `sonnet` and `haiku`
- **WHEN** the main agent hands a fix to an agent
- **THEN** the agent is dispatched without a `model`, and the main agent says so

#### Scenario: The report names the agents and their model

- **GIVEN** a run in which one agent made the Diagnosis and one implemented it, both on `fable`
- **WHEN** the run ends and the report is printed
- **THEN** the report has the line `Agents: 2 on fable (diagnosis, implementation)`

##### Example: the reports with an Agents line

| Report of `/idd-all` | `Agents:` |
| --- | --- |
| everything done | between the steps under `Done:` and `Undo:` |
| stopped | between the steps under `Done:` and `Stopped:` |
| `--review` on the PR path, also in a cloud session | yes |
| `--review` on direct-commit | yes |
| a meeting issue | no |
