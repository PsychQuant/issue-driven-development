## MODIFIED Requirements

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

## ADDED Requirements

### Requirement: An open security vulnerability keeps the cluster branch in the clone

After a chained run that ends at phase `needs-fix`, the model that runs the chain SHALL say whether one of the Blocking or In-scope fix rows of its newest verify report is a security vulnerability, as Phase 4 of `idd-all` judges it; no answer SHALL count as yes. On yes the root of the issue SHALL be a failed root, also with 0 Blocking rows, and the shell SHALL record the issue in the git configuration of the clone, `branch.<cluster branch>.iddwithheld`. While that record is there Phase 3 SHALL push nothing and SHALL open no pull request, also when other roots passed and where another requirement says that one pull request is opened. The final report SHALL name the issue, SHALL say that the branch is only in this clone and how a person goes on, and SHALL NOT call the cluster ready to merge. The commits stay on the cluster branch.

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
