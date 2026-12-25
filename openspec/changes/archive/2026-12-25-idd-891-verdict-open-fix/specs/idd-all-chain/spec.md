## MODIFIED Requirements

### Requirement: idd-all-chain SHALL halt the chain on verify failure and preserve partial commits

When any chained `/idd-all #M --in-chain` invocation completes with verify FAIL state, other than one that the requirement "A verify FAIL without a Blocking finding does not halt its root" lets go on, the chain shell MUST scope the halt to the failing root's subtree only (not the entire queue), preserve all commits already made on the cluster branch, and continue processing the chain queue for other root subtrees whose work is independent. Specifically the shell MUST:

1. Identify the `root_id` of the failing issue (from the manifest entry, or from `root_issues[0]` if the failing issue is a root itself)
2. Add that `root_id` to the `FAIL_ROOTS[]` set
3. Remove from the chain queue all pending issues whose `root_id` matches the failing root's `root_id` (the failing subtree is halted)
4. Continue processing the chain queue for other root subtrees (their work is not affected)
5. Preserve all commits already made on the cluster branch (the shell MUST NOT rebase, revert, or modify existing commits)

The shell MUST emit a final report in Phase 4 listing per-root PASS / FAIL / SKIPPED status.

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

#### Scenario: single-root verify FAIL still halts the whole queue

- **GIVEN** `/idd-all-chain #28` is invoked (single root)
- **AND** `/idd-all #28 --in-chain` reaches Phase 4 verify and reports blocking findings
- **WHEN** the chain shell observes the FAIL
- **THEN** the chain queue is fully halted (no other root subtrees exist)
- **AND** the cluster branch retains partial commits made so far
- **AND** Phase 4 report shows root #28 as `FAIL (verify FAIL at #28)`

### Requirement: idd-all-chain SHALL produce a cluster PR with collapsed per-issue sections

After the chain queue is processed (full success, per-root partial failure, or any combination), `idd-all-chain` Phase 3 SHALL open exactly one pull request, unless the cluster branch has no commit, whose body contains:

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

## ADDED Requirements

### Requirement: A verify FAIL without a Blocking finding does not halt its root

A run with `--in-chain` fixes Blocking findings only, so it can end at `needs-fix` with nothing left that it may fix. After a chained run that ends at phase `needs-fix`, the chain shell SHALL read the newest verify report this account posted on the issue with `scripts/verify-gate.py`, through `close-stage.py gate`, and only a report about the commit at `HEAD`. When the report has 0 Blocking and 0 Needs decision rows, says that every requirement is addressed, and has at least one In-scope fix row, the shell SHALL record the issue as left open, SHALL NOT mark its root as failed, SHALL NOT remove an issue from the queue, and SHALL go on to read the issues the run spawned. In every other case, a report that cannot be read included, the issue SHALL be handled as a failure as before.

The issue goes into the cluster pull request with phase `needs-fix`. Neither the pull request nor the final report SHALL say that every verify passed: the pull request SHALL say at which issues In-scope fixes are left open, in place of the box `**Verify-gated**`, and the final report SHALL list each such issue with the number, the severity and the finding of every open In-scope fix row and the address of the report, and SHALL NOT call its root `PASS`: it is `OPEN`, or `FAIL` when another issue of that root failed.

#### Scenario: a root is left with one In-scope fix

- **GIVEN** a chain whose root #5 spawned #6 and #7
- **WHEN** the run of #6 ends at `needs-fix`, and its newest report has 0 Blocking rows and one MEDIUM In-scope fix, row 4
- **THEN** #7 is processed, the pull request says that #6 is left open, and the final report names row 4 of #6

##### Example: which verify FAIL lets a root go on

| Phase of the issue | Its newest verify report | The root |
| --- | --- | --- |
| `needs-fix` | 0 Blocking, one In-scope fix, MEDIUM or LOW | goes on, and the row is named |
| `needs-fix` | one Blocking row and one In-scope fix | is halted |
| `needs-fix` | one In-scope fix and one Needs decision row | is halted |
| `needs-fix` | one In-scope fix, and `1 / 2 requirements addressed` | is halted |
| `needs-fix` | one In-scope fix, about another commit than `HEAD` | is halted |
| `needs-fix` | the gate cannot read it, or there is none | is halted |
| `implemented` | 0 Blocking, one MEDIUM In-scope fix | is halted |
