# idd-all-chain Specification

## Purpose

Defines the **chain-solve orchestration skill** (`/idd-all-chain`) — how a root issue and its *auto-emergent* spawn (sister bugs, verify follow-ups, mid-plan tangentials, sister concerns surfaced mid-work) are driven through ONE cluster branch and ONE review PR instead of N scattered PRs that lose holistic review context. Governs: chain-eligibility heuristics over `idd-spawn-manifest` fields (same-file / same-skill / sister-bug), per-root verify-failure halt with partial-commit preservation, collapsed per-issue PR sections, DFS/BFS traversal under hard per-root depth and global issue caps, and a Phase 4 forest-tree final report for multi-root chains. Stops at verified — never auto-closes or auto-merges.

## Requirements

### Requirement: idd-all-chain skill SHALL drive root issue plus auto-emergent spawn through one cluster branch and one PR

The `idd-all-chain` skill SHALL accept one or more root issue arguments (`/idd-all-chain #N` or `/idd-all-chain #N #M #P [--bfs] [--cwd <path>]`) and run a chain-solve workflow that:

1. Creates a single cluster branch from the default branch. When N=1 the branch is named `idd/chain-<N>-<slug>` (backward compatible). When N>1 the branch is named `idd/chain-multi-<hash8>-<root1-slug>`, where `hash8` is the first 8 hex characters of `sha256` over the sorted-ascending root numbers joined by `-`, and `root1-slug` is the slug of the lowest root issue's title. The slug comes from `scripts/lib/branchname.py`; when the title has no ASCII letter or digit it is empty, and the branch SHALL be `idd/chain-<N>` or `idd/chain-multi-<hash8>`, without a trailing `-`. A title that cannot be read SHALL stop the chain before the branch is made. On branch-name collision the chain shell SHALL retry with `hash16` (first 16 hex characters); on double collision the shell SHALL abort with a manual cleanup hint.
2. Recursively invokes `/idd-all #M --in-chain` for each root issue and each chain-eligible spawned issue, using either DFS or BFS traversal as specified below.
3. Stops processing the chain queue when the queue is empty, the per-root depth limit (`chain_max_depth=3`) is reached for the current subtree, or the total issues cap (`chain_max_issues=10`) is reached for the whole chain.
4. Opens exactly one pull request after the chain completes, covering all chained issues across all root subtrees; none when the cluster branch has no commit. A meeting is not one of those issues (requirement "A meeting in a chain is an outcome of its own").
5. Stops at verified state and SHALL NOT auto-close any issue (user retains close authority per IDD discipline).

The skill MUST NOT alter the existing `/idd-all` skill's single-issue lifecycle behavior. `/idd-all` invocations that name an issue and carry no `--in-chain` flag MUST behave identically to v2.46.0+ baseline. An invocation without an issue is rest mode, which capability `idd-all-rest` defines.

The skill SHALL accept an optional `--bfs` flag that selects BFS traversal mode (level-by-level across all root subtrees). When `--bfs` is absent the skill SHALL use DFS traversal mode (process one root subtree fully before advancing to the next root). In DFS mode the chain queue SHALL push newly spawned issues to the **front** of the queue. In BFS mode the chain queue SHALL push newly spawned issues to the **back** of the queue. The default mode is DFS.

Each root issue SHALL have its own independent depth counter starting at zero. Spawn entries SHALL inherit `depth = parent_depth + 1` within their root subtree. The `chain_max_depth` cap applies per-root subtree. The `chain_max_issues` cap applies to the union of all root subtrees combined.

#### Scenario: single-root invocation is backward compatible

- **GIVEN** issue #28 is OPEN
- **WHEN** user invokes `/idd-all-chain #28`
- **THEN** the chain shell creates branch `idd/chain-28-<slug>` (single-root naming)
- **AND** initializes manifest with `root_issues=[28]` and `traversal="dfs"`
- **AND** processes the chain in identical observable behavior to v2.55.0 single-root chain runs

#### Scenario: multi-root invocation uses hash branch naming and DFS by default

- **GIVEN** issues #44, #45, #50 are all OPEN
- **WHEN** user invokes `/idd-all-chain #44 #45 #50`
- **THEN** the chain shell creates branch `idd/chain-multi-<hash8>-<root-44-slug>` where `hash8` is computed from `sha256` of `44-45-50`
- **AND** initializes manifest with `root_issues=[44,45,50]` and `traversal="dfs"`
- **AND** processes root #44's full subtree (including any DFS-eligible spawns) before advancing to root #45
- **AND** advances to root #50 only after #45's subtree completes

#### Scenario: multi-root with explicit BFS flag

- **GIVEN** issues #44, #45, #50 are all OPEN
- **WHEN** user invokes `/idd-all-chain #44 #45 #50 --bfs`
- **THEN** the manifest records `traversal="bfs"`
- **AND** the chain queue uses push-back semantics
- **AND** roots #44, #45, #50 are processed in input order at the top level before any spawns are processed

##### Example: DFS vs BFS queue order with a single spawn

| Mode | Initial queue | Pop #44 | Spawn #X (from #44) added | Next pop |
| ---- | ------------- | ------- | ------------------------- | -------- |
| DFS  | [44, 45, 50]  | [45, 50] (current=44) | push-front: [X, 45, 50]   | X |
| BFS  | [44, 45, 50]  | [45, 50] (current=44) | push-back: [45, 50, X]    | 45 |

#### Scenario: per-root depth cap enforced

- **GIVEN** chain max-depth cap is 3
- **AND** root #44 has a chain of spawns: #44 → #X (depth 1 in #44 subtree) → #Y (depth 2) → #Z (depth 3) → #W would be depth 4
- **WHEN** the chain shell processes #Z
- **THEN** #W is filed as a follow-up issue with manifest entry (audit preserved)
- **AND** #W is NOT added to the chain queue (per-root depth limit enforced)
- **AND** the chain continues processing root #45's subtree independently

#### Scenario: total max-issues cap caps the whole chain

- **GIVEN** chain max-issues cap is 10
- **AND** roots #44 and #45 between them produce 10 processed issues in their combined subtrees
- **WHEN** an 11th spawn is filed
- **THEN** the 11th spawn is recorded in the manifest with its `root_id` set
- **AND** the 11th spawn is NOT added to the chain queue (total cap enforced)
- **AND** Phase 4 report lists the 11th spawn under "filed only, not chained (max-issues cap)"

#### Scenario: the lowest root's title has no slug

- **GIVEN** the title of the lowest root issue has no ASCII letter or digit
- **WHEN** user invokes `/idd-all-chain #28`, or `/idd-all-chain #44 #45 #50`
- **THEN** the chain shell creates branch `idd/chain-28`, or `idd/chain-multi-<hash8>`


<!-- @trace
source: idd-842-standing-requirements
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/lib/unattended-state.sh
  - plugins/issue-driven-dev/scripts/catch-up.sh
  - plugins/issue-driven-dev/references/unattended-contract.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/claim-tree/test.sh
  - plugins/issue-driven-dev/scripts/tests/unattended-state/test.sh
-->

---
### Requirement: idd-all-chain SHALL halt the chain on verify failure and preserve partial commits

When any chained `/idd-all #M --in-chain` invocation completes with verify FAIL state, other than one that the requirement "A verify FAIL without a Blocking finding does not halt its root" lets go on, the chain shell MUST scope the halt to the failing root's subtree only (not the entire queue), preserve all commits already made on the cluster branch, and continue processing the chain queue for other root subtrees whose work is independent. Specifically the shell MUST:

1. Identify the `root_id` of the failing issue (from the manifest entry, or from `root_issues[0]` if the failing issue is a root itself)
2. Add that `root_id` to the `FAIL_ROOTS[]` set
3. Remove from the chain queue all pending issues whose `root_id` matches the failing root's `root_id` (the failing subtree is halted)
4. Continue processing the chain queue for other root subtrees (their work is not affected)
5. Preserve all commits already made on the cluster branch (the shell MUST NOT rebase, revert, or modify existing commits)

The shell MUST emit a final report in Phase 4 listing the per-root status: PASS, FAIL, OPEN (the root went on with In-scope fixes left open) or SKIPPED; a root that is a meeting or a tracker is listed as that.

When verify FAIL occurs on the only root subtree of the chain (single-root invocation or all other root subtrees already completed), behavior is equivalent to halting the entire queue.

#### Scenario: verify FAIL in one root subtree halts only that subtree

- **GIVEN** the chain queue contains pending issues from root #44 subtree and root #45 subtree
- **AND** root #44's spawn #X reaches verify FAIL
- **WHEN** the chain shell observes the FAIL
- **THEN** `FAIL_ROOTS` contains 44
- **AND** all pending issues with `root_id=44` are removed from the queue
- **AND** the queue continues processing issues with `root_id=45`
- **AND** the cluster branch retains all commits from both #44's partial work and #45's complete work
- **AND** Phase 4 report shows root #44 as `FAIL (verify FAIL at #X)` and root #45 as `PASS`

##### Example: the queue after a sub-run of root 5 ended

| Sub-run | Before | After | Root 5 |
| --- | --- | --- | --- |
| #6 ends at `verified` | #6, #12 | #6, #12 | goes on |
| #6 ends at `diagnosed`, a bug | #6, #12 | #12 | failed |
| #7 ends at `needs-fix`, no report the gate can read | #6, #12 | #12 | failed |

#### Scenario: single-root verify FAIL still halts the whole queue

- **GIVEN** `/idd-all-chain #28` is invoked (single root)
- **AND** `/idd-all #28 --in-chain` reaches Phase 4 verify and reports blocking findings
- **WHEN** the chain shell observes the FAIL
- **THEN** the chain queue is fully halted (no other root subtrees exist)
- **AND** the cluster branch retains partial commits made so far
- **AND** Phase 4 report shows root #28 as `FAIL (verify FAIL at #28)`


<!-- @trace
source: idd-350-integration-findings-e
updated: 2026-12-25
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/scripts/diagnosis-resume.py
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/checkout-keeps-ignored/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh
-->

---
### Requirement: idd-all-chain SHALL produce a cluster PR with collapsed per-issue sections

After the chain queue is processed (full success, per-root partial failure, or any combination), `idd-all-chain` Phase 3 SHALL open exactly one pull request, unless the cluster branch has no commit or the requirement "An open security vulnerability keeps the cluster branch in the clone" holds it back, whose body contains:

1. PR title:
   - When N=1: `chain: <root title>` (backward compatible)
   - When N>1: `chain (multi-root): N issues — <root#1 title>` where `<root#1 title>` is the title of the lowest-numbered root issue
2. `Refs #<root_1> #<root_2> ... #<chained_1> #<chained_2> ...` listing all chained issue numbers (all roots first, then their spawns), without the meetings
3. A `## Cluster overview` section with a table summarizing each issue (issue number, `root_id` it belongs to, spawn source, phase, head commit)
4. A `## Per-issue details` section using collapsed `<details>` HTML elements per issue
5. A `## Review status` checklist where the final box reads `- [x] **Verify-gated**: per-issue verify PASS — cluster ready to merge → /idd-close #<root> #<chained_1> ... per issue after merge` (default), or with `--review` opt-in `awaiting human acceptance (re-opened confirmation loop per --review)` (per #108 Foresay doctrine; section heading swapped from `## Pending review` in v2.66.0). The requirement "A verify FAIL without a Blocking finding does not halt its root" says what the boxes read when an issue is left open

The PR body SHALL NOT contain `Closes #N` / `Fixes #N` / `Resolves #N` trailers (per existing IDD discipline against auto-close).

#### Scenario: single-root cluster PR uses chain prefix

- **GIVEN** chain solved root #28 with spawn #34
- **WHEN** Phase 3 opens the cluster PR
- **THEN** the PR title is `chain: <#28 title>`
- **AND** the body contains `Refs #28 #34`

#### Scenario: multi-root cluster PR uses chain (multi-root) prefix

- **GIVEN** chain solved roots #44, #45, #50 with one additional spawn #X from root #44
- **WHEN** Phase 3 opens the cluster PR
- **THEN** the PR title is `chain (multi-root): 4 issues — <#44 title>`
- **AND** the body contains `Refs #44 #45 #50 #X`
- **AND** the cluster overview table includes a `root_id` column showing #X belongs to root_id=44

No executable check: Phase 3 and Phase 4 are blocks the model runs with state it carries between calls; the `run-route` suite runs the dispatch that fills that state, and both blocks with a state it sets and a stand-in for `gh-egress.sh`; no suite opens a cluster pull request.


<!-- @trace
source: idd-350-integration-findings-e
updated: 2026-12-25
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/scripts/diagnosis-resume.py
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/checkout-keeps-ignored/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh
-->

---
### Requirement: idd-all-chain SHALL provide chain-eligible heuristic based on spawn manifest fields

For each spawned issue, the chain shell MUST evaluate eligibility using the spawn manifest's `same_file_as_root`, `same_skill_as_root`, and `spawn_kind` fields. The eligibility rule:

```
chain_eligible(spawned, root) =
    spawned.same_file_as_root == true
    OR spawned.same_skill_as_root == true
    OR spawned.spawn_kind == "sister-bug"
```

Spawned issues that fail eligibility MUST still be filed as follow-up issues (existing sub-skill audit trail behavior preserved) but MUST NOT be added to the chain queue.

#### Scenario: same-file spawn is eligible

- **GIVEN** spawn manifest entry for #34 reports `same_file_as_root=true`
- **WHEN** the chain shell evaluates eligibility
- **THEN** #34 is added to the chain queue

#### Scenario: cross-cutting tracking spawn is ineligible

- **GIVEN** spawn manifest entry for #29 reports `same_file_as_root=false`, `same_skill_as_root=false`, `spawn_kind="upstream-tracking"`
- **WHEN** the chain shell evaluates eligibility
- **THEN** #29 is NOT added to the chain queue
- **AND** #29 remains a filed follow-up issue (sub-skill behavior preserved)

<!-- @trace
source: add-idd-all-chain-skill
updated: 2026-05-10
code:
  - .spectra.yaml
  - .agents/skills/spectra-ingest/SKILL.md
  - plugins/issue-driven-dev/scripts/manifest-append.sh
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/CLAUDE.md
  - .agents/skills/spectra-archive/SKILL.md
  - .agents/skills/spectra-audit/SKILL.md
  - .agents/skills/spectra-apply/SKILL.md
  - plugins/issue-driven-dev/.claude-plugin/plugin.json
  - plugins/issue-driven-dev/references/spawn-manifest.md
  - .agents/skills/spectra-commit/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/skills/idd-plan/SKILL.md
  - .agents/skills/spectra-discuss/SKILL.md
  - .claude-plugin/marketplace.json
  - .agents/skills/spectra-drift/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - docs/design-patterns/default-dilemma.md
  - plugins/issue-driven-dev/references/chain-flow.md
  - .agents/skills/spectra-debug/SKILL.md
  - .agents/skills/spectra-propose/SKILL.md
  - .agents/skills/spectra-ask/SKILL.md
  - AGENTS.md
-->

---
### Requirement: idd-all-chain SHALL emit a Phase 4 final report with forest-tree visualization for multi-root chains

When the chain shell completes the queue (success or per-root failure), Phase 4 SHALL emit a final report containing:

1. A traversal mode line indicating the chosen mode (`Forest summary (traversal: dfs)` or `Forest summary (traversal: bfs)`).
2. A forest visualization: one tree per root issue. Each node shall display the issue number, depth within its root subtree, spawn source (sub-skill + spawn kind) for non-root nodes, and a status icon (`✓` for PASS, `✗` for FAIL, `△` for a verify FAIL that left only In-scope fixes open and went on, `⊘` for filed but not processed, `◆` for a meeting or a tracker).
3. A per-root summary listing each root's final status: `PASS (N spawn processed)` / `FAIL (verify FAIL at #X — subtree halted)` / `OPEN (went on; In-scope fixes left at #X; N spawn processed)` / `SKIPPED (max-issues cap or root not OPEN)` / `MEETING` / `TRACKER`.
4. A flat list of filed-only-not-chained issues (those that hit a cap or eligibility filter).

For single-root chains (N=1), the forest visualization SHALL contain exactly one tree, and the per-root summary SHALL contain exactly one entry.

#### Scenario: multi-root forest report shows per-root status

- **GIVEN** roots #44 (PASS, 2 spawn processed), #45 (FAIL at #48), #46 (verify FAIL with one LOW In-scope fix left, 0 spawn), #50 (filed but unprocessed due to max-issues cap)
- **WHEN** Phase 4 emits the report
- **THEN** the report contains a `Forest summary (traversal: dfs)` header
- **AND** lists a `✓` node for root #44 with its two `✓` descendant nodes
- **AND** lists a `✗` node for root #45 with the failing spawn #48 shown as `✗`
- **AND** lists a `△` node for root #46
- **AND** lists a `⊘` node for root #50 that says it is filed but unprocessed
- **AND** the per-root summary lists `#44: PASS (2 spawn processed)`, `#45: FAIL (verify FAIL at #48 — subtree halted)`, `#46: OPEN (went on; In-scope fixes left at #46; 0 spawn processed)`, `#50: SKIPPED (max-issues cap or root not OPEN)`

##### Example: forest tree output for the scenario above

```
Forest summary (traversal: dfs):

  ✓ root #44 (depth 0)
      ✓ #34 (depth 1, idd-implement Step 5.7 (sister-bug))
        ✓ #41 (depth 2, idd-verify Phase 4 (follow-up-finding))
  ✗ root #45 (depth 0) — FAIL at #48
      ✗ #48 (depth 1, idd-plan Step 2.5 (tangential))
  △ root #46 (depth 0) — verify FAIL with 0 Blocking, went on
  ⊘ root #50 (depth 0) — filed but unprocessed

Per-root PASS/FAIL:
  #44: PASS (2 spawn processed)
  #45: FAIL (verify FAIL at #48 — subtree halted)
  #46: OPEN (went on; In-scope fixes left at #46; 0 spawn processed)
  #50: SKIPPED (max-issues cap or root not OPEN)
```


<!-- @trace
source: idd-350-integration-findings-e
updated: 2026-12-25
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/scripts/diagnosis-resume.py
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/checkout-keeps-ignored/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh
-->

---
### Requirement: A chain that cannot use the main folder runs in a standalone clone

`idd-all-chain` Step 0.5 SHALL keep its floor: it stops when the working tree is not clean or not on the default branch, and it SHALL NOT stash or check out a shared tree to make room. For that case the skill SHALL name one way to isolate the cluster branch, a standalone clone made by `scripts/idd-clone.py create <lowest root> --repo-root <dir>`, and SHALL NOT recommend a git linked worktree: the spec preflight stops in a linked worktree of a repository that keeps specs. The text SHALL say where the clone is (`.claude/worktrees/clone-<lowest root>/` of the main folder), that the chain is started again with `--cwd` set to it, and that `idd-close` of that root, run from the main folder, removes it once everything in it is on origin; a close that runs inside the clone keeps it. The chain itself SHALL remove no folder.

`references/worktree-isolation.md` SHALL say the same, and SHALL say that a worktree made by hand with `git worktree add` is not removed by any step and is only listed by `idd-workdirs.py list`.

#### Scenario: the main folder holds another session's work

- **GIVEN** a main folder that is not clean
- **WHEN** a person follows Step 0.5 of `idd-all-chain` for roots #34 and #36
- **THEN** the chain runs in `.claude/worktrees/clone-34/`, and closing #34 from the main folder removes that folder once the cluster branch is on origin

##### Example: where the cluster branch is isolated

| Text | Says |
| --- | --- |
| `idd-all-chain` Step 0.5 | the `idd-clone.py create <lowest root>` command, `--cwd`, the place `.claude/worktrees/clone-<lowest root>/`, that `idd-close` of that root removes it when run from the main folder, and that a shared tree is never cleared by hand |
| `idd-all-chain` Step 0.5 | no recommendation of `git worktree add` |
| `references/worktree-isolation.md`, the section on the cluster branch | the place, `idd-clone.py cleanup` at the close of that root, and that a worktree made with `git worktree add` is only listed |

<!-- @trace
source: idd-850-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-workdirs/test.sh
-->

---
### Requirement: idd-all-chain reads every argument in bash and zsh

`/idd-all-chain` Step 0.1 SHALL read every argument it is given under both bash and zsh, and SHALL take its lowest root without a 0-based array index, so the roots, `--bfs`, `--review` and `--cwd` parse the same in both shells.

#### Scenario: The last root and the lowest root under zsh

- **GIVEN** the Step 0.1 block run under zsh
- **WHEN** the arguments are `#12 #7 --bfs`
- **THEN** both roots and `--bfs` are read, and the lowest root is 7

##### Example: idd-all-chain reads the last argument in both shells

| Arguments | Under bash and under zsh |
| --- | --- |
| `#12 #7 --bfs` | roots 7 12, `TRAVERSAL=bfs`, `LOWEST_ROOT=7` |
| `#3 --review` | roots 3, `REVIEW_FLAG=--review`, `LOWEST_ROOT=3` |
| `#3 --cwd /tmp/x #9` | roots 3 9, `CWD_FLAG=/tmp/x` |

---
### Requirement: A meeting in a chain is an outcome of its own

After each `/idd-all #M --in-chain` whose issue is not at `verified`, the chain shell SHALL ask `scripts/run-route.sh` which route the run took. On `meeting` it SHALL record the issue as a meeting, SHALL NOT mark its root as failed, SHALL NOT remove an issue from the queue, and SHALL go on to read the issues the run spawned. Every other answer, `unknown` included, SHALL be handled as a failure as before, unless the requirement "A verify FAIL without a Blocking finding does not halt its root" applies.

The helper SHALL answer `code` when the checked-out branch has a commit of the issue that is not on the base (the commit that records the attachment manifest of a meeting does not count), `meeting` when there is none and the latest trusted Diagnosis records meeting, `other` when there is none and the Diagnosis records another type or is missing, and `unknown` when git or GitHub did not answer.

The final report SHALL list each meeting with the next step `/idd-all` gives: an attended `/idd-plan`, or `/idd-close`. The cluster pull request SHALL NOT name a meeting in its `Refs` line: once merged, it would read as work that landed for that issue. When the cluster branch has no commit the chain shell SHALL NOT push it and SHALL NOT open a pull request.

#### Scenario: a meeting among the roots

- **WHEN** a chain over root #5, a meeting, and root #12 runs, and the run of #5 stops at diagnosed
- **THEN** #12 is processed, the report names #5 as a meeting that waits for a person, and the pull request names #12 only

##### Example: the route a run took

| commits of the issue on the branch | latest trusted Diagnosis | answer |
| --- | --- | --- |
| none (other commits name #55 or mention the issue) | meeting | `meeting` |
| none | bug | `other` |
| one with `(#7)` at the end of its subject | meeting | `code` |
| one with a line `Refs #8` | meeting | `code` |
| only the attachment manifest of a meeting | meeting | `meeting` |
| none | GitHub does not answer | `unknown` |

<!-- @trace
source: idd-384-meeting-in-a-chain
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/run-route.sh
  - plugins/issue-driven-dev/references/chain-flow.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
-->

---
### Requirement: A verify FAIL without a Blocking finding does not halt its root

A run with `--in-chain` fixes Blocking findings only, so it can end at `needs-fix` with nothing left that it may fix. After a chained run that ends at phase `needs-fix`, the chain shell SHALL read the newest verify report this account posted on the issue with `scripts/verify-gate.py`, through `close-stage.py gate`, and only a report about the commit at `HEAD`. When the report has 0 Blocking and 0 Needs decision rows, says that every requirement is addressed, has at least one In-scope fix row, and none of its rows left open is a security vulnerability, the shell SHALL record the issue as left open, SHALL NOT mark its root as failed, SHALL NOT remove an issue from the queue, and SHALL go on to read the issues the run spawned. In every other case, a report that cannot be read and a missing answer about security vulnerabilities included, the issue SHALL be handled as a failure as before.

The issue goes into the cluster pull request with phase `needs-fix`. Neither the pull request nor the final report SHALL say that every verify passed: the pull request SHALL say at which issues In-scope fixes are left open, in place of the box `**Verify-gated**`, and the final report SHALL list each such issue with the number, the severity and the finding of every open In-scope fix row and the address of the report, and SHALL NOT call its root `PASS`: it is `OPEN`, or `FAIL` when another issue of that root failed.

#### Scenario: a root is left with one In-scope fix

- **GIVEN** a chain whose root #5 spawned #6 and #7
- **WHEN** the run of #6 ends at `needs-fix`, and its newest report has 0 Blocking rows and one MEDIUM In-scope fix, row 4
- **THEN** #7 is processed, the pull request says that #6 is left open, and the final report names row 4 of #6

##### Example: which verify FAIL lets a root go on

| Phase of the issue | Its newest verify report | The root |
| --- | --- | --- |
| `needs-fix` | 0 Blocking, one In-scope fix, MEDIUM or LOW | goes on, and the row is named |
| `needs-fix` | 0 Blocking, one In-scope fix that is a security vulnerability, or nobody said whether it is | is halted |
| `needs-fix` | one Blocking row and one In-scope fix | is halted |
| `needs-fix` | one In-scope fix and one Needs decision row | is halted |
| `needs-fix` | one In-scope fix, and `1 / 2 requirements addressed` | is halted |
| `needs-fix` | one In-scope fix, about another commit than `HEAD` | is halted |
| `needs-fix` | the gate cannot read it, or there is none | is halted |
| `implemented` | 0 Blocking, one MEDIUM In-scope fix | is halted |


<!-- @trace
source: idd-350-integration-findings-e
updated: 2026-12-25
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/scripts/diagnosis-resume.py
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/checkout-keeps-ignored/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh
-->

---
### Requirement: idd-all-chain handles a used-up Codex quota once for the whole chain

`idd-all-chain` SHALL accept `--accept-no-cross-model` and SHALL pass it to every sub-run. Before it makes the cluster branch it SHALL probe the cross-model seat once, and when the quota is used up and the flag was not given it SHALL ask whether to go on without the seat. A sub-run does not run the start-up probe of `idd-all` again; it is unattended, so the probe of each verify round does not stop it; an issue verified without the seat counts as verified, and the cluster pull request names those issues. A sub-run that ends with `Verify stopped:` all the same has no `verified` phase and is handled as a failed root, while the other roots go on.

#### Scenario: A chain on an account without quota

- **GIVEN** `idd-all-chain #5 #9` and a used-up quota
- **WHEN** the person answers that it should go on
- **THEN** every sub-run goes on without a second question, and the cluster pull request names the issues verified without the seat

##### Example: the flag of a chain reaches its sub-runs

| Call | Passed to each sub-run |
| --- | --- |
| `idd-all-chain #5 --accept-no-cross-model` | `--accept-no-cross-model` |
| `idd-all-chain #5` | nothing |

##### Example: a sub-run of a chain does not probe again

| Run | Start-up probe |
| --- | --- |
| `/idd-all #5` | yes |
| `/idd-all #5 --in-chain` | no |

<!-- @trace
source: idd-633-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
  - plugins/issue-driven-dev/scripts/plugin-dirs.py
  - plugins/issue-driven-dev/scripts/lib/reviewrules.py
  - plugins/issue-driven-dev/scripts/lib/verifyhistory.py
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/scripts/verify-round.py
tests:
  - plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh
  - plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh
-->

---
### Requirement: An open security vulnerability keeps the cluster branch in the clone

After each chained run the model that runs the chain SHALL say whether one of the Blocking, In-scope fix and Needs decision rows of the newest verify report about the commit at `HEAD` is a security vulnerability, as Phase 4 of `idd-all` judges it. The shell SHALL hand that answer to `scripts/chain-outcome.sh`. On yes, and without an answer whenever `close-stage.py gate` does not say that this commit is clean, the root of the issue SHALL be a failed root, also with 0 Blocking rows, and the issue SHALL be recorded in the git configuration of the clone, `branch.<cluster branch>.iddwithheld`, whatever phase the issue body says. When the script cannot answer, the shell SHALL write the record itself. Two runs without an answer are not recorded: the one of a meeting, and one that surely added nothing, which is a run of an issue that is no meeting where `HEAD` is still the commit the run began at, no commit of the cluster branch names the issue, and the comments of the issue could be read and hold no verify report of this account. While that record is there Phase 3 SHALL push nothing and SHALL open no pull request, also when other roots passed and where another requirement says that one pull request is opened. The final report SHALL name the issue, SHALL say that a security vulnerability is open or not ruled out, SHALL say that the branch is only in this clone and how a person goes on, and SHALL NOT call the cluster ready to merge. The commits stay on the cluster branch.

#### Scenario: a root is left with a security vulnerability

- **GIVEN** a chain whose root #5 spawned #6, and a second root #12
- **WHEN** the run of #6 ends at `needs-fix` with 0 Blocking rows and one In-scope fix
- **THEN** root #5 goes on, and the branch is published, only when the row says so

##### Example: which rows keep the cluster branch in the clone

| Is the open row a security vulnerability | Root #5 | Phase 3 |
| --- | --- | --- |
| no | goes on | pushes the branch and opens the pull request |
| yes | failed | pushes nothing and opens none |
| nobody said | failed | pushes nothing and opens none |

##### Example: which runs without an answer keep the cluster branch in the clone

| Phase in the issue body | What the run left | Recorded |
| --- | --- | --- |
| `needs-fix`, `implemented`, `verified` or none | a report about `HEAD` that is not clean | yes |
| `implemented` | a report about another commit | yes |
| `implemented` | a new commit and no report | yes |
| `diagnosed` | no commit and no report | no |
| `diagnosed` | no commit and no report, and GitHub does not answer | yes |
| `diagnosed` | no commit, and a report that is not clean | yes |
| `implemented` | no new commit and no report, and the branch has a commit of the issue | yes |
| `verified` | a report about `HEAD` that is clean | no |
| any | `chain-outcome.sh` does not run | yes |

---
### Requirement: A chained issue counts as verified only when the gate says so

The chain shell SHALL take the phase of an issue from the one `## Current Status` section of its body, from the text right below that heading, as `scripts/lib/current_status_splice.py` reads it. A body with no such section, with two of them, or without exactly one phase there has no phase. The phase alone SHALL NOT make an issue verified: `close-stage.py gate` SHALL also say that the commit at `HEAD` is clean. Otherwise the issue SHALL be handled as one that did not end at `verified`.

#### Scenario: the issue body says verified and the commit is not

- **GIVEN** a chained run of #6 that ended
- **WHEN** its issue body and its newest verify report are as in the row
- **THEN** #6 counts as verified only when both say so

##### Example: when a chained issue counts as verified

| Issue body | Newest verify report | #6 |
| --- | --- | --- |
| Current Status: `verified` | PASS about `HEAD` | verified |
| Current Status: `verified`; another phase in the original text | PASS about `HEAD` | verified |
| Current Status: `verified` | PASS about another commit | failed |
| Current Status: `verified` | none | failed |
| Current Status: `needs-fix`; the original text says `verified` | PASS about `HEAD` | failed |
| two Current Status sections, one in a code block, or none | PASS about `HEAD` | failed |
| Current Status: `implemented` | PASS about `HEAD` | failed |
