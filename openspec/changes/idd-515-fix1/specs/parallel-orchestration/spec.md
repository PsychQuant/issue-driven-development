## MODIFIED Requirements

### Requirement: An agent that does the main agent's own work runs on the session's model family

Every agent that an IDD skill dispatches with `agent()` or `Agent()` SHALL carry an explicit `model`. What the agent does decides the value, by the two closed lists of `references/parallel-orchestration.md`, section `Dispatch model`. A kind of agent that is on neither list SHALL be added to one before a skill dispatches it, and SHALL NOT be treated as one of them because it resembles an entry. An agent that Claude Code starts because a skill has `context: fork` is not dispatched this way and is outside this requirement. While `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` is on, no `model` can be passed to an agent of either list, and the main agent SHALL name the model the agents run on.

- An agent that reads and reports SHALL carry the value of `IDD_AGENT_MODEL`, and `opus` when it is not set, as the capability `idd-verify` resolves it.
- An agent that does work the main agent would otherwise do itself SHALL carry the family of the session's model at the moment of dispatch: `fable`, `opus`, `sonnet` or `haiku`. The size of the work does not matter. `IDD_AGENT_MODEL` SHALL NOT be read for it, and no `effort` SHALL be passed. On the model of the session such an agent then works at the effort picked in the session, unless the user set another one for agents; Claude chose to leave it so, and it can be changed later.

Two cases differ for the second kind. When the family of the session is none of the four, the agent SHALL be dispatched without a `model`, and the main agent SHALL say so. When the user named a model in the conversation, that one SHALL be used. An agent that dispatches one of the second kind itself SHALL take its own model for that of the session.

An agent cannot ask the user anything. In an attended run the main agent SHALL therefore run the skills that ask questions itself and hand over only work without a question in it; an agent that meets one all the same SHALL stop and hand it back. An agent SHALL run such a skill only when the run itself is unattended, with the `UNATTENDED MODE` directive in its prompt; `mark_unattended` SHALL NOT be called for it, because that marker belongs to the folder and not to the agent. `/idd-plan` SHALL NOT be handed over in any run, because an agent cannot enter plan mode; an agent can write the draft of the plan.

When it dispatches an agent of the second kind, the main agent SHALL say what the agent does, for which issue and on which family. An agent keeps the model it was dispatched with, also when a later message gives it more work. When the model of the session changes, the next message SHALL name the agents that still run on the old family, and the main agent SHALL say it again when it gives more work to one that had ended. They SHALL NOT be stopped or started again, and agents dispatched afterwards SHALL carry the new family.

The report that `/idd-all` prints for an issue and the report of `/idd-all-chain` SHALL have a line `Agents:` when the main agent dispatched at least one of the second kind, and no such line when there was none; the report of a meeting issue has none. The line SHALL give, for each model, the number of agents, the model and their work, and the reason when that model is not the family of the session at that time. No file records these numbers: when the session cannot tell them, the line SHALL be `Agents: not known`.

Each place where IDD calls `spectra-apply` (`references/spec-wrapper.md` step 4, `idd-implement` Step 3 and `/idd-all` Step 3b.4) SHALL say that an agent for a `[P]` task is of the second kind.

This requirement says how an agent is dispatched when one is; it does not ask any skill to work on issues at the same time.

No executable check: what is passed and said at a dispatch is done by the model that follows the text; the `dispatch-model` suite reads the lists, what each place that dispatches says about the model, and the report templates.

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
| Explore agent of `/idd-plan` | reads and reports |
| whole issue | the main agent's own work |
| filing or clarifying an issue | the main agent's own work |
| diagnosis | the main agent's own work |
| draft of a plan | the main agent's own work |
| implementation | the main agent's own work |
| fix of a verify finding | the main agent's own work |
| sync of a delta spec into the main specs | the main agent's own work |

#### Scenario: A `[P]` task of a change

- **GIVEN** a session on Fable, `IDD_AGENT_MODEL` not set, and a change whose `tasks.md` has two `[P]` tasks in a row
- **WHEN** `idd-implement` calls `spectra-apply` and the two tasks are dispatched as agents
- **THEN** both carry `fable`, not `opus`

#### Scenario: An agent cannot ask the user

- **GIVEN** an attended run on an issue that is too vague to diagnose without a question
- **WHEN** the main agent wants to hand the diagnosis to an agent
- **THEN** the main agent runs `/idd-diagnose` itself and the user is asked; no agent gets the `UNATTENDED MODE` directive

##### Example: who runs a skill that asks questions

| Run | `/idd-diagnose`, or another skill that asks | The directive in the prompt of an agent | `/idd-plan` |
| --- | --- | --- | --- |
| attended | the main agent | none | the main agent |
| unattended | the main agent or an agent | `UNATTENDED MODE` | never an agent |

#### Scenario: The session changes model while an agent runs

- **GIVEN** an agent that implements #12 on `opus`
- **WHEN** the user changes the session to Fable and the main agent then hands #13 to another agent
- **THEN** the next message says that the agent of #12 is still on `opus`, that agent runs to its end, and the agent of #13 carries `fable`

#### Scenario: The family of the session has no name to pass

- **GIVEN** a session on a model whose family is none of `fable`, `opus`, `sonnet` and `haiku`
- **WHEN** the main agent hands a fix to an agent
- **THEN** the agent is dispatched without a `model`, and the main agent says so

#### Scenario: The report names the agents and their model

- **GIVEN** a session on Fable in which one agent made the Diagnosis and one implemented it, both on `fable`, and a third wrote the tests on `sonnet` because the user had said so
- **WHEN** the run ends and the report is printed
- **THEN** the report has the line `Agents: 2 on fable (diagnosis, implementation); 1 on sonnet (tests; named by the user)`

##### Example: the reports with an Agents line

| Report of `/idd-all` | `Agents:` |
| --- | --- |
| everything done | between the steps under `Done:` and `Undo:` |
| stopped | between the steps under `Done:` and `Stopped:` |
| `--review` on the PR path, also in a cloud session | yes |
| `--review` on direct-commit | yes |
| a meeting issue | no |
