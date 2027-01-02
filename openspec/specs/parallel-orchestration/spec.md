# parallel-orchestration Specification

## Purpose

Defines the **conflict-class discipline** for safely draining a backlog of independent issues — layered onto existing `idd-diagnose` + `idd-all` rather than a standalone orchestrator skill (per issue-driven-development#182's Non-Goal, confirmed when the 6-AI verify ensemble caught the standalone-skill design freezing a `SHALL` on a non-existent concurrency primitive). Governs: the **A–E conflict-class taxonomy** (`A_parallel_safe` / `B_resource_serialize` / `C_shared_module_coord` / `D_diagnose_first` / `E_verified_close`), classified by the physical resources an issue's implementation touches, with same-file issues grouped and `B`/`C` serialized per *named* resource; the `### Conflict Class` Diagnosis field contract that `idd-diagnose` emits and `idd-all` consumes (absent/unparseable defaults to `D_diagnose_first`, surfaced, never a parallel default; orthogonal to `### Complexity`); the opt-in parallel-diagnose fan-out (the one half genuinely concurrent today — N read-only investigators via the Workflow tool + a synthesis agent citing ≥2 legs); the `idd-all` multi-issue batch mode, a conflict-class-**ordered sequential** backlog drain; and the explicit **deferral of concurrent stateful execution** — no within-window concurrent-lane primitive exists, so the taxonomy is a forward-looking safety contract for manual or future parallelization, not a live auto-concurrency engine.

## Requirements

### Requirement: Conflict-class taxonomy

The system SHALL define a five-class taxonomy that classifies an issue by the physical resources its implementation touches, so that a backlog drain can decide which issues are safe to parallelize and which must serialize. The classes SHALL be:

| Class | Meaning | If parallelized |
|-------|---------|-----------------|
| `A_parallel_safe` | independent file edits, no shared mutable resource | safe to run concurrently (one working folder each) |
| `B_resource_serialize` | touches a single-writer resource (DB lock, serial cloud upload, one external queue) | MUST serialize per named resource |
| `C_shared_module_coord` | edits a shared submodule or vendored dependency consumed by others | serialize and cross-verify consumers |
| `D_diagnose_first` | scope unclear; MUST be read before it can be bucketed | read-only diagnose first, then re-bucket |
| `E_verified_close` | already done; needs verification and close only | cheap; anytime |

The taxonomy SHALL be recorded in a single reference document (`plugins/issue-driven-dev/references/parallel-orchestration.md`) cited by both the diagnose-side emitter and the `idd-all` batch-mode consumer. Two issues that edit the same source file SHALL be treated as a single serialized group rather than as independent `A_parallel_safe` issues. Serialization for `B_resource_serialize` and `C_shared_module_coord` SHALL be per named resource: two issues touching different resources of the same class do not contend.

#### Scenario: same-file issues are not parallel-safe

- **WHEN** two issues in a backlog both modify the same source file
- **THEN** they are treated as one serialized group, not as independent `A_parallel_safe` issues

#### Scenario: classifying a mixed backlog

- **GIVEN** issue X edits `parser.rs`, issue Y edits `formatter.rs`, issue Z edits `parser.rs`, issue W runs a database migration, and issue V has unclear scope
- **WHEN** each issue is classified
- **THEN** X and Z are one serialized group (same file), Y is `A_parallel_safe`, W is `B_resource_serialize`, and V is `D_diagnose_first`


<!-- @trace
source: idd-839-fix1
updated: 2026-12-21
tests:
  - plugins/issue-driven-dev/scripts/tests/linked-worktree-guidance/test.sh
-->

---
### Requirement: Conflict-class Diagnosis field contract

`idd-diagnose` SHALL emit a `### Conflict Class` section in its Diagnosis Report whose value is exactly one of the five taxonomy keys, accompanied by a one-line justification that names the shared resource when the class is `B_resource_serialize` or `C_shared_module_coord`. A consumer that parses a Diagnosis whose `### Conflict Class` field is absent or unparseable SHALL default the issue to `D_diagnose_first` and SHALL surface that fallback rather than failing silently or defaulting to any parallel class. The `### Conflict Class` field and the `### Complexity` field are orthogonal; a consumer SHALL NOT infer one from the other.

#### Scenario: diagnosis emits a parseable conflict class

- **WHEN** `idd-diagnose` completes RCA on an issue whose implementation edits only independent files
- **THEN** the Diagnosis Report contains `### Conflict Class` with value `A_parallel_safe` and a one-line justification

#### Scenario: missing conflict class defaults conservatively

- **WHEN** a consumer parses a Diagnosis that has no `### Conflict Class` section
- **THEN** the issue is treated as `D_diagnose_first` and the fallback is surfaced in the consumer output


<!-- @trace
source: idd-all-batch
updated: 2026-06-04
code:
  - .claude-plugin/marketplace.json
  - plugins/issue-driven-dev/.claude-plugin/plugin.json
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/CLAUDE.md
  - plugins/issue-driven-dev/references/parallel-orchestration.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
-->

---
### Requirement: Opt-in parallel-diagnose fan-out

`idd-diagnose` SHALL support an opt-in path that, for an issue whose root cause spans N independent subsystems or hypotheses, fans out one read-only investigator per subsystem in parallel (via the Workflow tool) and then runs a synthesis agent that merges their findings into a single Diagnosis Report. This path SHALL remain opt-in; the single-agent diagnose path SHALL stay the default for simple issues. The synthesis output SHALL cite concrete file references drawn from at least two independent investigator legs. Every agent dispatched under this fan-out (investigators, the synthesis agent, and adversarial-variant skeptics) SHALL carry an explicit dispatch model resolved per the idd-verify dispatch-model rule — `IDD_AGENT_MODEL` when set and valid, `opus` otherwise, with invalid values failing loudly — never inheriting the session's main-loop model implicitly.

#### Scenario: multi-subsystem RCA fans out and synthesizes

- **WHEN** the parallel-diagnose fan-out is opted into for an issue whose root cause spans three independent subsystems
- **THEN** three read-only investigators run in parallel and a synthesis agent produces one Diagnosis Report citing file references from at least two of the legs
- **AND** every dispatched agent carries an explicit model designation (default `opus`)

#### Scenario: fan-out dispatch never inherits the session model

- **GIVEN** a session running on a tier above opus and `IDD_AGENT_MODEL` unset
- **WHEN** the parallel-diagnose fan-out dispatches its investigators and synthesis agent
- **THEN** each agent is dispatched with an explicit `opus` designation rather than the session's main-loop model

#### Scenario: a three-subsystem root cause

- **GIVEN** an issue whose root cause spans a code-generator contract, a build-cache selective-skip footgun, and a sister-occurrence sweep
- **WHEN** the parallel-diagnose fan-out is opted into
- **THEN** investigator-1 traces the generator, investigator-2 traces the cache footgun, investigator-3 scans for sister generators, and the synthesis agent merges them into one Diagnosis citing exact file references from at least investigator-1 and investigator-2

---
### Requirement: idd-all multi-issue batch mode (conflict-class-ordered, sequential)

`idd-all` SHALL accept two or more distinct issue references and process them as a conflict-class-ordered **sequential** backlog drain. It SHALL read each issue's `### Conflict Class` (defaulting absent/unparseable to `D_diagnose_first`, surfaced), order the sequence by the discipline (`E_verified_close` and re-bucketed `D_diagnose_first` items first, `B_resource_serialize`/`C_shared_module_coord` issues touching the same named resource adjacent, same-file issues grouped, `A_parallel_safe` order unconstrained), and run each issue through the normal `idd-all` pipeline one at a time. Before the first issue starts it SHALL do what the requirement "Issues started together that name the same files are suggested as one cluster PR" says; an issue that an attended user moved to a cluster PR there is not run in the batch. Giving an `A_parallel_safe` issue a folder of its own is optional, so that the resulting branches can be advanced in parallel by hand later; the text SHALL name a standalone clone from `scripts/idd-clone.py create` for it and SHALL NOT offer a git linked worktree from `idd-worktree.sh`, where the spec preflight stops. Each issue SHALL end where a single-issue run of the same type ends: a non-meeting issue whose verify gate reports `clean` is merged and closed per the `idd-pr-hitl-modes` requirement "Clean verify leads to merge and close"; a non-meeting issue that stops at a guardrail stays at verified; a `type=meeting` issue stops at diagnosed or planning, runs no verify, and opens no PR. In PR mode, after each issue ends (merged or not), `idd-all` SHALL check out the default branch and fast-forward it to origin's before starting the next issue, and SHALL stop the batch and report if that fails. Neither step SHALL write over a file git ignores (#587), and neither runs when the issue was worked on in a clone of its own (#842). In direct-commit mode `idd-all` SHALL NOT switch branches between issues: every issue stays on the branch the user started on.

#### Scenario: a mixed backlog is drained in conflict-class order

- **WHEN** `/idd-all` is invoked on five issues classified `A_parallel_safe`(parser.rs), `A_parallel_safe`(formatter.rs), `A_parallel_safe`(parser.rs, same file as the first), `B_resource_serialize`(DB migration), and `E_verified_close`
- **THEN** the two `parser.rs` issues are grouped, the `E` issue is ordered early, and all five are processed sequentially through the normal `idd-all` pipeline, each one merged and closed when its verify gate reports `clean`

#### Scenario: a meeting issue in the batch

- **WHEN** `/idd-all` is invoked on a backlog that contains one `type=meeting` issue
- **THEN** that issue stops at diagnosed or planning with no verify and no PR, and the other issues continue through their own pipelines

#### Scenario: the default branch cannot be fast-forwarded between issues

- **WHEN** the first issue of a PR-mode batch is merged and the fast-forward of the default branch then fails
- **THEN** `idd-all` stops the batch before starting the second issue and the report names the failed update

#### Scenario: a direct-commit batch stays on the user's branch

- **WHEN** a direct-commit batch starts on `wip/foo` and its first issue stops at verified because the fix is not on the default branch
- **THEN** the second issue is also committed on `wip/foo`, and `idd-all` does not check out the default branch between the two

No executable check: the batch loop is prose the model follows; the commands it names are read by the `checkout-keeps-ignored` suite, which runs no batch.


<!-- @trace
source: idd-839-linked-worktree-guidance
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/references/cross-repo-cwd.md
  - plugins/issue-driven-dev/references/parallel-orchestration.md
  - plugins/issue-driven-dev/references/pr-flow.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/linked-worktree-guidance/test.sh
-->

---
### Requirement: Concurrent stateful execution is deferred

The discipline SHALL NOT claim that any skill auto-parallelizes stateful implement or verify lanes, because no concurrent-lane primitive exists: within-window agent teams is a deferred case in `worktree-isolation.md` and `TeamCreate` was abandoned by `idd-verify`. The `idd-all` batch mode SHALL be sequential. Only the read-only parallel-diagnose fan-out (Workflow tool) SHALL be described as concurrent today. The conflict-class taxonomy SHALL be documented as a forward-looking safety contract for manual parallelization or a future primitive, not as a live auto-concurrency engine.

#### Scenario: the discipline does not freeze a non-existent concurrency engine

- **WHEN** the reference doc or any consuming skill describes draining a backlog of stateful issues
- **THEN** it describes sequential execution (or manual parallelization guided by the taxonomy), and does NOT specify a requirement mandating a within-window concurrent-stateful-lane mechanism

<!-- @trace
source: idd-all-batch
updated: 2026-06-04
code:
  - .claude-plugin/marketplace.json
  - plugins/issue-driven-dev/.claude-plugin/plugin.json
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/CLAUDE.md
  - plugins/issue-driven-dev/references/parallel-orchestration.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
-->

---
### Requirement: Issues started together that name the same files are suggested as one cluster PR

When several issues are started together, `/idd-all #A #B` and `idd-implement #A #B` SHALL run `scripts/issue-overlap.py` with all their numbers before work on any of them starts. The program SHALL read the newest Diagnosis by a trusted author of each issue, take the files named under `### Impact` and the class under `### Conflict Class`, and print the issues that name the same file as one group (a chain of shared files is one group) with every shared file, the issues that name it, and the command `idd-implement #A #B --pr`.

It SHALL only read. It reads only what is posted: an issue that was not diagnosed before is not compared, and neither skill SHALL diagnose one for this. It SHALL say which issue was not compared and why: no Diagnosis by a trusted author, comments that could not be read, no `### Impact`, no file named, or class `E_verified_close`. A class that is absent or not one of the five SHALL count as `D_diagnose_first` and be marked. A shortened path SHALL count as a tracked file of the clone only when exactly one fits; a name that several files fit, a pattern, and a bare name that no file has SHALL be printed as not used. A file that the Diagnosis itself lists as not changed, names under a label that is wholly about user flows, or strikes out SHALL NOT count and SHALL be printed as not used with that reason; such a label holds until the next label or heading, and a sentence that only contains such a word SHALL be read. A name that no tracked file fits (a file to be added, or one that is gone) SHALL be printed with the path it is compared as: the longer name when it is the end of exactly one longer such name in the batch, otherwise itself when it has a folder. `CHANGELOG`, `README`, `plugin.json` and `marketplace.json` in any folder SHALL NOT make a group. Text of an issue SHALL appear only between backticks on an indented line, without control characters.

`/idd-all` SHALL resolve the repository, the folder, the path and the interaction of the batch before it runs the program. An attended run on the PR path of an account that can push SHALL ask for each group whether its issues are run one at a time as they are or become one cluster PR, and SHALL say in the question that one member that `idd-implement` stops (a tracker, a parked, blocked or meeting issue) stops the whole cluster command; a group for which the user chose the cluster PR is left out of the batch and its command is listed when the batch ends. Any other run (unattended, direct-commit, no push access or an access that could not be read) SHALL report the groups, SHALL NOT ask, SHALL NOT change grouping or order, and SHALL go on. `idd-implement` SHALL print the result and go on with the list it was given, which it always makes one cluster PR. A program that did not answer SHALL be reported and SHALL NOT stop the run. Neither skill SHALL look for other open pull requests that change the same files, and a single issue, rest mode and `--in-chain` SHALL NOT ask.

#### Scenario: Two of three issues name the same file

- **GIVEN** three issues whose Diagnoses name files under `### Impact`
- **WHEN** `scripts/issue-overlap.py` is asked about them
- **THEN** the two that name the same file are one group with that file and the command, and the third is in no group

##### Example: the batch of three

| Issue | `### Impact` names | Result |
| --- | --- | --- |
| #1 | `p/skills/all/SKILL.md`, `p/scripts/route.py`, `p/CHANGELOG.md` | `overlap: #1 #2 -> idd-implement #1 #2 --pr` |
| #2 | `skills/all/SKILL.md:120-131`, `CHANGELOG.md` | the same group, `shared: p/skills/all/SKILL.md (#1 #2)` |
| #3 | `scripts/gate.sh`, `CHANGELOG.md` | no group |

#### Scenario: A Diagnosis that cannot be compared

- **WHEN** some of the issues have no Diagnosis that can be compared
- **THEN** each of them is named with its reason, the others are compared, and the exit code is 0

##### Example: what is said of each

| Issue | Printed |
| --- | --- |
| no `### Conflict Class` | compared, `class=D_diagnose_first (not given)` |
| a class that is none of the five | compared, `class=D_diagnose_first (not given: none of the five classes)` |
| `### Impact` without a file | `not compared: its Diagnosis names no file that can be compared` |
| no `### Impact` | `not compared: its Diagnosis has no ### Impact section` |
| class `E_verified_close` | `not compared: class E_verified_close: nothing left to implement` |
| a Diagnosis by an account that cannot write | `not compared: no Diagnosis by a trusted author (1 by others not read)` |
| comments that could not be read | `not compared: could not read the comments of #N: …` |

#### Scenario: What a Diagnosis says is not changed

- **WHEN** an `### Impact` section names a file as not changed, struck out, or under the user flows
- **THEN** the file makes no group and is printed as not used with that reason, while a sentence that only contains such a word is read

##### Example: a label, a remark and a sentence

| `### Impact` of #1, while #2 names `gate.sh` | Result |
| --- | --- |
| `- 不影響：` with `gate.sh` in its item, or `**不影響的檔案**` with a list below it | no group, `gate.sh` not used (listed as not changed) |
| `gate.sh` followed by `：不變` | no group, `gate.sh` not used (listed as not changed) |
| `gate.sh` struck out | no group, `gate.sh` not used (struck out) |
| `- 使用者流程：` with `gate.sh` in its item | no group, `gate.sh` not used (listed under the user flows) |
| `- Changes the merge flow in` and `gate.sh` | the group of #1 and #2 |

#### Scenario: Two issues add the same file

- **WHEN** two Diagnoses name one file that git does not track, one of them with a shorter path
- **THEN** they are one group, and each name is printed with the path it is compared as

##### Example: a new file in three spellings

| Issue | Names | Printed |
| --- | --- | --- |
| #1 | `p/scripts/new.py` | no tracked file fits, compared as written |
| #2 | `scripts/new.py` | no tracked file fits, read as `p/scripts/new.py` |
| #3 | `new.py`, `p/old/gone.sh` | no tracked file fits, read as `p/scripts/new.py`; no tracked file fits, compared as written |

The three are one group that shares `p/scripts/new.py`.

#### Scenario: An unattended batch only reports

- **GIVEN** `/idd-all #1 #2 #3` runs unattended and #1 and #2 name the same file
- **WHEN** the batch starts
- **THEN** the group is reported, each issue is run with a pull request of its own, and the group and its command are listed again when the batch ends

No executable check: what the skill does with the answer is prose the model follows; the `issue-overlap` suite runs the block that asks.

#### Scenario: A direct-commit batch does not ask

- **GIVEN** the same batch in an attended run on direct-commit
- **WHEN** the batch starts
- **THEN** the group is reported with the note that commits on one branch have no rebase cost, nothing is asked, and the three issues are run in this batch

No executable check: the same as above.

#### Scenario: The user moves a group to a cluster PR

- **GIVEN** the same batch in an attended run on the PR path, by an account that can push
- **WHEN** the user chooses the cluster PR for the group of #1 and #2
- **THEN** only #3 is run in this batch, and `idd-implement #1 #2 --pr` is listed when it ends

No executable check: the same as above.

---
### Requirement: An agent that does the main agent's own work runs on the session's model family

Every agent that an IDD skill dispatches with `agent()` or `Agent()` SHALL carry an explicit `model`. What the agent does decides the value, by the two closed lists of `references/parallel-orchestration.md`, section `Dispatch model`. A kind of agent that is on neither list SHALL be added to one before a skill dispatches it, and SHALL NOT be treated as one of them because it resembles an entry. An agent that Claude Code starts because a skill has `context: fork` is not dispatched this way and is outside this requirement. While `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` is on, no `model` can be passed to an agent of either list, and the main agent SHALL name the model the agents run on.

- An agent that reads and reports SHALL carry the value of `IDD_AGENT_MODEL`, and `opus` when it is not set, as the capability `idd-verify` resolves it.
- An agent that does work the main agent would otherwise do itself SHALL carry the family of the session's model at the moment of dispatch: `fable`, `opus`, `sonnet` or `haiku`. The size of the work does not matter. `IDD_AGENT_MODEL` SHALL NOT be read for it, and no `effort` SHALL be passed. On the model of the session such an agent then works at the effort picked in the session, unless the user set another one for agents; Claude chose to leave it so, and it can be changed later.

Two cases differ for the second kind. When the family of the session is none of the four, the agent SHALL be dispatched without a `model`, and the main agent SHALL say so. When the user named a model in the conversation, that one SHALL be used. An agent that dispatches one of the second kind itself SHALL take its own model for that of the session.

An agent cannot ask the user anything. In an attended run the main agent SHALL therefore run the skills that ask questions itself, hand over only work without a question in it, and give no agent an unattended signal; an agent that meets a question all the same SHALL stop and hand it back. Of a diagnosis, such work is reading the code or writing the draft, which belongs to `diagnosis` on the second list. An agent SHALL run a skill that asks only when the run itself is unattended, with the `UNATTENDED MODE` directive in its prompt. `/idd-plan` SHALL NOT be handed over in any run, because an agent cannot enter plan mode; an agent can write the draft of the plan.

Some bash blocks of the skills read the marker of a folder (`references/unattended-contract.md`), and none can read a prompt. In a folder that an agent shares with the run, only the run SHALL set the marker: `mark_unattended` once more would empty the `Not sent:` list. An agent of an unattended run that works in a folder of its own, such as a clone, SHALL call `mark_unattended` there before it starts. At its end it SHALL hand over the `Not sent:` lines of that folder for the report of the run, and then call `clear_unattended` there.

When it dispatches an agent of the second kind, the main agent SHALL say what the agent does, for which issue and on which family. An agent keeps the model it was dispatched with, also when a later message gives it more work. When the model of the session changes, the next message SHALL name the agents that still run on the old family, and the main agent SHALL say it again when it gives more work to one that had ended. They SHALL NOT be stopped or started again, and agents dispatched afterwards SHALL carry the new family.

The report that `/idd-all` prints for an issue and the report of `/idd-all-chain` SHALL have a line `Agents:` when the main agent dispatched at least one of the second kind, and no such line when there was none; the report of a meeting issue has none. The line SHALL give, for each model, the number of agents, the model and their work, and the reason when that model is not the family of the session at the time the report is printed, also when the session changed its model after the dispatch. When the family of the session had no name to pass, the line SHALL give `default` as the model, with that reason. No file records these numbers: when the session cannot tell them, the line SHALL be `Agents: not known`.

Each place where IDD calls `spectra-apply` (`references/spec-wrapper.md` step 4, `idd-implement` Step 3 and `/idd-all` Step 3b.4) SHALL say that an agent for a `[P]` task is of the second kind.

This requirement says how an agent is dispatched when one is; it does not ask any skill to work on issues at the same time.

No executable check: what is passed and said at a dispatch is done by the model that follows the text; the `dispatch-model` suite reads the lists and the rules beside them, the sentences in the skills and in `references/spec-wrapper.md` that link to that section, and the report templates.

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

| Run | `/idd-diagnose`, or another skill that asks | The directive in the prompt of an agent | The marker in a folder shared with the run | The marker in a folder of the agent's own | `/idd-plan` |
| --- | --- | --- | --- | --- | --- |
| attended | the main agent | none | none | none | the main agent |
| unattended | the main agent or an agent | `UNATTENDED MODE` | set by the run only | set by the agent, and cleared at its end | never an agent |

#### Scenario: An agent of an unattended run works in its own clone

- **GIVEN** an unattended run with one post on its `Not sent:` list, and an agent of it that runs `/idd-clarify` in a clone of its own
- **WHEN** the agent starts
- **THEN** it sets the marker in its clone, the step writes the rows as it does in the folder of the run, and the list of the run still has its post

#### Scenario: The session changes model while an agent runs

- **GIVEN** an agent that implements #12 on `opus`
- **WHEN** the user changes the session to Fable and the main agent then hands #13 to another agent
- **THEN** the next message says that the agent of #12 is still on `opus`, that agent runs to its end, and the agent of #13 carries `fable`

#### Scenario: The family of the session has no name to pass

- **GIVEN** a session on a model whose family is none of `fable`, `opus`, `sonnet` and `haiku`
- **WHEN** the main agent hands a fix to an agent
- **THEN** the agent is dispatched without a `model`, the main agent says so, and the report gives its model as `default`

#### Scenario: The report names the agents and their model

- **GIVEN** a session on Fable in which one agent made the Diagnosis and one implemented it, both on `fable`, and a third wrote the tests on `sonnet` because the user had said so
- **WHEN** the run ends and the report is printed
- **THEN** the report has the line `Agents: 2 on fable (diagnosis, implementation); 1 on sonnet (tests; named by the user)`

##### Example: what the line says

| The session when the report is printed | The agents | `Agents:` |
| --- | --- | --- |
| on Fable | two on `fable`, one on `sonnet` because the user had said so | `2 on fable (diagnosis, implementation); 1 on sonnet (tests; named by the user)` |
| on Fable, and on Opus when it dispatched the first agent | one on `opus`, one on `fable` | `1 on opus (implementation; dispatched before the session changed to fable); 1 on fable (fix)` |
| on a model whose family has no name to pass | one without a `model` | `1 on default (fix; the family of the session has no name to pass)` |
| cannot tell them | some | `not known` |

##### Example: the reports with an Agents line

| Report of `/idd-all` | `Agents:` |
| --- | --- |
| everything done | between the steps under `Done:` and `Undo:` |
| stopped | between the steps under `Done:` and `Stopped:` |
| `--review` on the PR path, also in a cloud session | yes |
| `--review` on direct-commit | yes |
| a meeting issue | no |
