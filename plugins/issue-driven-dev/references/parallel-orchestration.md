# Parallel Orchestration Discipline

> The **conflict-class discipline** for safely draining a backlog of independent issues — consumed by `idd-all`'s multi-issue batch mode (conflict-class-ordered) and by `idd-diagnose` (the `### Conflict Class` field + the opt-in parallel-diagnose fan-out). This file is the single source of truth both sides cite.

**Source**: `idd-all-batch` Spectra change (capability `parallel-orchestration`). Origin: issue-driven-development#182, surfaced from real dogfooding (ai_martech L4 session, 2026-06-01).

## Honest scope — what is real today vs deferred (CRITICAL)

This discipline has **two halves with very different maturity**, and conflating them is the trap this doc exists to prevent:

| Half | Status | Mechanism |
|------|--------|-----------|
| **Read-only diagnose fan-out** | ✅ **real today** | the Workflow tool (deterministic parallel agents + synthesis, exactly like `idd-verify`'s canonical pai-ensemble engine（#219 後 vendored fork 已刪，引擎 = parallel-ai-agents plugin）) |
| **Concurrent *stateful* lanes** (run N full `idd-all` pipelines at once) | ⛔ **deferred** | no primitive exists — within-window agent teams is `## Deferred: Case A` in [`worktree-isolation.md`](worktree-isolation.md) (#167); `TeamCreate` was abandoned by `idd-verify` after #47/#52; a Workflow `agent()` is a single subagent turn that cannot host `idd-all`'s skill orchestration or nest the verify ensemble |

So **`idd-all #a #b #c` batch mode is sequential, not concurrent.** The same holds for rest mode (`/idd-all` with no issue, or `rest`; #478): it runs the open issues that are ready one at a time. The conflict-class taxonomy below is a **forward-looking safety contract**: it tells you what is safe to parallelize *when you do so manually* (separate Claude sessions / worktrees) or *when a real concurrent-lane primitive eventually lands*. It does NOT assert that any skill auto-parallelizes stateful work today. Do not write a spec or skill that `SHALL`s a concurrency engine that does not exist.

## Dispatch model

Every agent that an IDD skill dispatches (workflow `agent()` or manual `Agent()`) SHALL carry an explicit `model`; it never inherits the session's model implicitly（永不隱式繼承）. Which value it carries depends on what the agent does. An agent that does work the main agent would otherwise have to do itself is on the second list below; one that checks such work, or looks at a question from one more side, is on the first. An agent that Claude Code starts because a skill has `context: fork`, such as `spectra-verify`, is not dispatched this way and is on neither.

Both lists are closed. A skill that is to dispatch another kind of agent adds it to one of them first; a kind that is on neither is not treated as one of them because it resembles an entry.

While `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` is on, no `model` can be passed to an agent of either list. Say which model the agents run on.

This section says how an agent is dispatched when one is. It does not make any skill run issues at the same time: what the table above defers stays deferred.

### Agents that read and report (#205)

- **verify reviewer**: each lens of `/idd-verify`, on both backends
- **Devil's Advocate** of `/idd-verify`
- **driver of the cross-model seat**: the agent that runs Codex for `/idd-verify`; the model of Codex itself is another setting
- **fan-out investigator** of `/idd-diagnose`, one for each subsystem
- **fan-out synthesis**: the agent that merges what the investigators found
- **fan-out skeptic**: the agents that try to refute a hypothesis
- **`spectra-audit` lens**: its three agents
- **Explore agent of `/idd-plan`**: reads the code before the plan is written

`model` is the value of `IDD_AGENT_MODEL`, and `opus` when it is not set; any other value than `sonnet`, `opus`, `haiku` or `fable` stops. The block that resolves it is in [`idd-verify`](../skills/idd-verify/SKILL.md)〈Dispatch model 解析〉. There are many of these agents and they read a lot, so they do not follow the session to a more expensive model.

### Agents that do the main agent's own work (#515)

- **whole issue**: from the diagnosis to the pull request, or a part of that way, such as an agent that coordinates `/idd-verify`
- **filing or clarifying an issue**: `/idd-issue` or `/idd-clarify` in place of the main agent
- **diagnosis** of an issue by one agent in place of the main agent, or a part of one: reading the code for it, or writing its draft; that is no fan-out
- **draft of a plan**: the text of the Implementation Plan; `/idd-plan` itself is not handed over, because an agent cannot enter plan mode
- **implementation**: all of it or a part, an agent that only writes the tests and an agent for one `[P]` task of `spectra-apply` included
- **fix of a verify finding**
- **sync of a delta spec into the main specs**

`model` is the family of the session's model at the moment of dispatch: `fable`, `opus`, `sonnet` or `haiku`, never a version. The size of the work does not matter. `IDD_AGENT_MODEL` is not read. No `effort` is passed: on the session's own model the agent works at the effort picked in the session, unless the user set another one for agents. Claude chose to leave it so; it can be changed later. Two cases differ:

- The family of the session is none of these four: leave `model` out and say so. Claude Code then chooses: the model in the definition of the agent, else `CLAUDE_CODE_SUBAGENT_MODEL`, else the model of the session.
- The user named a model for such an agent in the conversation: use that one.

An agent that dispatches one of these itself takes its own model for that of the session.

An agent cannot ask the user anything. In an attended run the main agent therefore runs the skills that ask questions itself, those of a whole issue included, hands over only work without a question in it, and gives no agent an unattended signal. Of a diagnosis, such work is reading the code or writing the draft. An agent that meets a question all the same stops and hands it back. Only when the run itself is unattended may an agent run such a skill, with the `UNATTENDED MODE` directive in its prompt ([`unattended-contract.md`](unattended-contract.md), #422).

Some bash blocks of the skills read the marker of a folder, and none can read a prompt. In a folder that the agent shares with the run, only the run sets it: `mark_unattended` once more would empty the `Not sent:` list. In a folder of its own, such as a clone, the agent of an unattended run calls `mark_unattended` there before it starts. At its end it hands over the `Not sent:` lines of that folder, for the report of the run, and then calls `clear_unattended` there. The prompt tells it so.

### What is said about them (#515)

- **At dispatch**, one sentence: what the agent does, for which issue, and its model, for example "An agent implements #12, model `fable`."
- **When the session changed its model** while such an agent runs: the next message names the agents that still run on the old one. An agent keeps the model it was dispatched with, also when a later message gives it more work; say it again then. It is not stopped and not started again. Agents dispatched from then on carry the new family.
- **In the report** that `/idd-all` prints for an issue (a meeting issue has none), and in the one of `/idd-all-chain`: one line `Agents:`, so that the cost can be seen. It counts the agents that the main agent dispatched itself, one entry for each model. An entry on another model than the session has when the report is printed says why: `Agents: 2 on fable (diagnosis, implementation); 1 on sonnet (tests; named by the user)`, or, when the session changed after the dispatch, `Agents: 1 on opus (implementation; dispatched before the session changed to fable); 1 on fable (fix)`. When the session's family had no name to pass, the model is `default`, with that reason: `Agents: 1 on default (fix; the family of the session has no name to pass)`. No file records these numbers: when the session cannot tell them, for example after its conversation was summarized or in a rerun, the line is `Agents: not known`. No line when there was none.

## Why the taxonomy exists — the hard part is physical-resource serialization

A working folder per session ([`worktree-isolation.md`](worktree-isolation.md): a standalone clone from `scripts/idd-clone.py`, or a git linked worktree for the work where the spec preflight does not stop) cleanly solves *parallel file edits*: each folder has its own index. It does **not** solve shared **physical** resources — a single-writer DB lock, a serial cloud-upload endpoint, one external queue, or a shared submodule that multiple checkouts symlink to. The conflict-class taxonomy is the missing piece that tells you which issues are safe to parallelize and which must serialize — the part "just give each issue a folder of its own" never covers.

## Conflict-class taxonomy

Classify each issue by the physical resources its *implementation* touches (not by how its issue body is written — see Adversary discipline below).

| Class | Meaning | If you parallelize |
|-------|---------|--------------------|
| `A_parallel_safe` | independent file edits, no shared mutable resource | safe to run concurrently (one working folder each) |
| `B_resource_serialize` | touches a single-writer resource (DB lock, serial cloud upload, one external queue) | MUST serialize within the resource |
| `C_shared_module_coord` | edits a shared submodule / vendored dep consumed by others | serialize + cross-verify the consumers |
| `D_diagnose_first` | scope unclear; MUST be read before it can be bucketed | read-only diagnose first, then re-bucket |
| `E_verified_close` | already done; needs verification + close only | cheap, run anytime |

**Same-file rule**: two issues that edit the same source file are **not** independent `A_parallel_safe` issues — treat them as one serialized group, consistent with [`batch-and-cluster.md`](batch-and-cluster.md) cluster eligibility (same-file → bundle). Same-file is the most common false-`A`.

**Resource granularity for `B`/`C`**: serialization is **per named resource**, not per class — two `B` issues writing *different* DBs do not contend, so they are independent of each other (each still serializes against anything touching *its* DB). This is why the justification MUST name the resource.

## The `### Conflict Class` Diagnosis field contract

`idd-diagnose` SHALL emit a `### Conflict Class` section in its Diagnosis Report:

```markdown
### Conflict Class

`B_resource_serialize` — writes to the shared SQLite `runs.db` (single-writer lock); cannot run concurrently with #204 which migrates the same DB.
```

Rules:

- Value is **exactly one** of the five taxonomy keys.
- A one-line justification follows. For `B_resource_serialize` and `C_shared_module_coord` the justification MUST **name the shared resource** (the DB / endpoint / submodule). Naming the resource is what makes a serialize-class auditable rather than asserted.
- **Default-on-absence**: a consumer parsing a Diagnosis whose `### Conflict Class` is absent or unparseable SHALL default the issue to `D_diagnose_first` and **surface** that fallback (print it) — never fail silently, never default to a parallel class. (Conflict class and `### Complexity` are orthogonal fields — see the consumption note below.)

### Adversary discipline (audit lenses)

The `### Conflict Class` field is an interface; evaluate it through the three lenses from `.claude/rules/attribute-assessment.md`:

| Lens | Risk | Mitigation |
|------|------|------------|
| **Scoundrel** | Mislabel a resource-touching issue `A_parallel_safe` to force fast parallelization | The class describes the *substance* (what the implementation touches), not issue-body style. `B`/`C` require a **named** resource. The label is *advisory* — a false `A` is only dangerous if a human then actually parallelizes it; the same-file group rule catches the common case, but a false `A` on *different files sharing one runtime resource* is NOT auto-detected — the human applying parallelism is the last check (this discipline does not claim a dispatcher falsifies the label). |
| **Lazy Developer** | Default everything to `A_parallel_safe` to skip analysis | The conservative default is `D_diagnose_first`, **not** `A`. Absent/unclear → read first. |
| **Confused Developer** | Score "how hard is the issue" instead of "what does it touch" | The axis is **physical resources touched at implement time**, not difficulty, priority, or size. |

## How `idd-all` multi-issue mode consumes it (sequential, today)

`/idd-all #a #b #c` reads each issue's `### Conflict Class` and processes the backlog **sequentially**, ordered by this discipline:

1. Default any absent/unparseable class to `D_diagnose_first` (surfaced).
2. Re-bucket `D_diagnose_first` issues via a read-only diagnose pass before ordering.
3. Order: `E` / `D`-resolved cheap items first; `B`/`C` touching the same named resource adjacent (so a reviewer sees them together); same-file issues grouped; `A` order unconstrained. Then, before the first issue starts, ask `scripts/issue-overlap.py` which issues name the same files in their Diagnoses (#374). It reads only a Diagnosis that is already posted on the issue: the read-only pass of point 2 posts none, so an issue that nobody diagnosed before is not compared, and that is said. To have a fresh batch compared, run `/idd-diagnose #A #B` first. Each group it prints could be one cluster PR (`idd-implement #A #B --pr`): an attended run on the PR path of an account that can push asks, per group, and leaves a group out of the batch when the person chooses the cluster PR; any other run only reports it (on direct-commit there is no rebase to save). The question says that one member that `idd-implement` stops (a tracker, a parked, blocked or meeting issue) stops the whole cluster command. The grouping never changes without the person's answer. The steps are in the skill's 〈開始之前：指到同一批檔案的 issue〉.
4. Run each through the normal `idd-all` pipeline one at a time. `A_parallel_safe` issues MAY be given a standalone clone (`idd-clone.py create <N>`) so the resulting branches can be **manually** advanced in parallel later. Not an `idd-worktree.sh` linked worktree: the spec preflight stops there (#480, #839; [`worktree-isolation.md`](worktree-isolation.md) § Linked worktree 還適用於哪些工作).
5. Each issue ends where a single-issue run of the same type ends (#392): merged and closed when its verify gate reports `clean` and the merge guardrails pass; left at verified when it stops at the gate or a guardrail; at diagnosed or planning, with no verify and no PR, for a `type=meeting` issue. In PR mode, after each issue ends (merged or not), run `git checkout -q --no-overwrite-ignore <default>`, `git fetch -q origin <default>`, `git merge -q --ff-only --no-overwrite-ignore origin/<default>` before starting the next one; if that fails, stop the batch and report the failed step. A direct-commit batch does not switch branches: every issue stays on the branch the user started on.

**Rest mode** (`/idd-all` with no issue, or `rest`; #478) is the other way to form the sequence. It does not read the Conflict Class: `scripts/rest-queue.py` first hands out the open pull requests the run may take over (#940), so that the issues begin at a default branch that has them, then puts every open issue in exactly one class, runs the candidates that have a Diagnosis first and then the others, each by ascending issue number, and re-reads the open issues after every issue, so an issue opened during the run is picked up. Of point 5 only the first sentence applies (each issue ends where a single-issue run ends). A rest run takes one path for all its issues (PR by default, direct-commit when the user chose it, #583); the sentence about a direct-commit batch does not apply on either, since the commits of an issue that stops stay in its own directory, and it does not use the two git commands of point 5 at all: each issue runs in a directory of its own (a clone that `rest-queue.py next` makes below `.claude/worktrees/`), the working tree the run was started in is not used, and rest mode removes no directory: `rest-queue.py report` names the directory of every issue, and a person deletes it. What each location the plugin writes is treated as is listed in [working-tree-writers.md](working-tree-writers.md). Spec: capability `idd-all-rest`.

Ordering does not buy *safety* (sequential is always safe); it buys review ergonomics + pre-isolation for later manual parallelism. The taxonomy's real payoff is as the parallel-safety contract, not this sequential outer loop.

## Opt-in parallel-diagnose fan-out (`idd-diagnose`) — real today

For an issue whose root cause spans **N independent subsystems / hypotheses**, `idd-diagnose` supports an opt-in path that fans out one read-only investigator per subsystem (Workflow tool) + a synthesis agent merging findings into one Diagnosis Report. This is the half that genuinely runs concurrently today (read-only, no shared state).

- The single-agent path stays the **default** for simple issues.
- Synthesis MUST cite concrete file references from **≥2** independent investigator legs (the value of fan-out is cross-leg recontextualization — one leg's reads correct another's framing).
- **Adversarial-verify variant**: for high-stakes findings, fan out N skeptics to refute each hypothesis before it enters the report.
- Opt-in only: auto-detecting "N subsystems" is fuzzy, and fan-out multiplies token spend.

## When parallel beats sequential (for manual parallelization)

| Worth parallelizing (manually, across sessions, each in a folder of its own) | Keep sequential / single-agent |
|------------------------------------------------------------|-------------------------------|
| Backlog with a real mix of independent (`A`) + resource-bound (`B`/`C`) work | ≤3 issues, or all touching one resource |
| RCA genuinely spans independent subsystems read in parallel | single-subsystem RCA |
| The independent legs dominate wall-clock | coordination cost > the parallelism win |

Default is sequential. Parallelism is an **explicit, opt-in, currently-manual** act — never automatic.

## See also

- `plugins/issue-driven-dev/skills/idd-all/SKILL.md` — `## Multi-issue batch mode` (the sequential consumer)
- `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md` — `### Conflict Class` emitter + the fan-out opt-in
- [`worktree-isolation.md`](worktree-isolation.md) — `idd-worktree.sh` + the **Deferred: Case A** (within-window agent teams) that gates true concurrent lanes (#167)
- [`chain-flow.md`](chain-flow.md) — `idd-all-chain` (contrast: sequential auto-emergent ripple, one cluster PR)
- [`batch-and-cluster.md`](batch-and-cluster.md) — pre-known cluster-PR + the existing sequential "batch mode"
- `.claude/rules/attribute-assessment.md` — the Likert/adversary discipline the conflict-class field follows
