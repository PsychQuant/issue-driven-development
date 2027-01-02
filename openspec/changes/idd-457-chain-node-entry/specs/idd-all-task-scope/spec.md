## ADDED Requirements

### Requirement: Independent task scope and root selection

For a named root or user-authorized new issue, IDD SHALL resolve scope
chain by default or node by explicit prefix/flag or target task_scope config.
Explicit selection wins over config. Node SHALL file follow-ups without
executing them. Chain SHALL process eligible descendants in the same
isolated cluster branch and PR. Internal children SHALL use node. Rest
SHALL remain repository backlog selection; a request for unsupported
chain-rest SHALL fail closed. A bare multiple-issue invocation without an
explicit scope selection or scope configuration SHALL preserve the legacy
separate-PR node batch. An explicit fixed named group (`--one-pr`, when
supported by the canonical parser) SHALL preserve all named arguments and
their order and enter the node-side group handler; it SHALL NOT become an
emergent chain, even if the target config defaults to chain. Explicit chain
or BFS with `--one-pr` SHALL refuse. The chain path SHALL reject any
unsupported option instead of silently dropping it.

#### Scenario: explicit node without chain

- **WHEN** idd-all receives node #42 or #42 --scope node
- **THEN** its normal single-issue pipeline runs, with no new cluster

#### Scenario: default chain for user-authorized new issue

- **WHEN** a new description is provided and scope is omitted
- **THEN** the canonical issue creation phase runs once; the exact open issue
  returned by GitHub becomes the root of the same chain invocation
- **AND** uncertain creation stops for reconciliation rather than retrying

#### Scenario: scope cannot be honored

- **WHEN** chain is selected but native cloud, direct commit, an incompatible
  flag or a non-clear existing-work guard prevents its execution
- **THEN** the run stops before mutation, without silently switching to node

#### Scenario: fixed named group versus emergent cluster

- **WHEN** the canonical parser accepts #82 #80 --one-pr
- **THEN** route to the fixed group with #82 first and #80 second, preserving
  --one-pr; do not enter the chain engine or admit a discovered third issue
- **AND** an unavailable canonical group handler, explicit chain or BFS
  with --one-pr stops before mutation

#### Scenario: multi-root list compatibility

- **WHEN** no scope or scope configuration is selected and #82 #80 is given
- **THEN** the existing separate-PR batch runs, not an implicit cluster
- **AND** explicit chain #82 #80 selects the multi-root cluster

### Requirement: Bounded admission and partial outcomes

Cluster admission SHALL bind a typed spawn to the current root, reject
duplicate, malformed and upstream tracking entries, and use existing
same-file/same-skill/sister-bug eligibility. The total admission cap is ten,
including roots and already admitted entries; depth is at most three.
Bundle children SHALL obey the same cap/depth. Before running each admitted
member, re-read open issue and existing-work status. Blocked members SHALL
not be reported as successful. Do not run the user's working main checkout.

#### Scenario: duplicate spawn and cross-cutting upstream tracker

- **WHEN** a queued issue is spawned again, or upstream tracking is marked
  same-file
- **THEN** neither is admitted; a valid new eligible member may be admitted

#### Scenario: a previously admitted member was removed from the queue

- **WHEN** nine distinct members have been admitted, including a purged child
- **THEN** admit at most one additional distinct member

### Requirement: Cluster review boundary

The frontdoor SHALL hand off to the existing cluster engine in review-only
mode and report actual per-node outcomes. It SHALL NOT claim aggregate
verification or automatically close or merge solely because member issues
report verified. The separately required #393 aggregate gate MUST bind the
final cluster head and every member before enabling automatic close.

#### Scenario: Partial cluster and exact candidate handoff

- **WHEN** a cluster has one verified member, a failed descendant with a
  partial commit and a never-dispatched admitted member
- **THEN** the PR identifies the full candidate merge-base and head,
  enumerates all admitted members with their node phases, includes the
  failed descendant's partial commit reference for review, and does not
  count a reference from before the candidate range
- **AND** it publishes the pinned candidate commit without force and
  refuses PR creation if the pushed ref cannot be read back at that SHA
- **AND** even legacy chain calls without the review flag report aggregate
  verification as pending. Exact independent verification must re-read
  actual PR base/head and all member evidence; this handoff is not PASS
  or permission to merge, close, or claim execution ownership.


### Requirement: Exact aggregate PR review input

For a chain PR, `idd-verify` SHALL freeze the observed open PR body, head and base tip, actual merge-base, and all admitted member rows before dispatch. It SHALL review every admitted code member, including failed and not-run nodes; meetings and trackers SHALL be listed separately. A reference mention or a per-node verdict SHALL NOT imply aggregate review. A known chain with no readable manifest, stale range, missing member reference or incomplete history SHALL hold the review instead of falling back to optional Refs scope.

The independent canonical review SHALL read the frozen Git range, not a moving remote diff. It SHALL re-observe the chain source before aggregation and immediately before publication. A changed body, base tip, head or member set SHALL require a new round. Its rendered report SHALL contain exactly one coverage section per code member, the precise scope and held/non-code lists, and a total equal to the per-member counts. A held member, incomplete coverage, missing cross-model review or degraded canonical gate SHALL NOT permit an aggregate PASS. With missing canonical rendering the chain report SHALL NOT be posted. No observation or report grants merge or close authority.

#### Scenario: Partial descendant and purged queue item

- **WHEN** the frozen handoff names a verified root, a failed descendant with a partial commit, a not-run member without a Refs trailer, and a meeting
- **THEN** the review scope includes the first three code members; the meeting is recorded separately and the failed/not-run members remain held
- **AND** an independent FAIL report may document all their coverage, but a PASS report cannot conceal either held member

#### Scenario: Same head, changed PR body or base tip

- **WHEN** the PR head stays constant but the member table, body or base tip changes after freezing
- **THEN** the existing aggregate result cannot be posted; a fresh review round is required

#### Scenario: Code or non-code member changes with the same PR head

- **WHEN** a chain review freezes the actual member repository ID, issue IDs, states, observed update revisions, and title/body digests
- **THEN** code member requirements JSON and canonical context SHALL be generated from the same successfully re-observed inputs, not a subsequent moving issue read
- **AND** missing or changed issue observations, changed local materialized inputs or unavailable requirements SHALL hold dispatch, aggregation or publication until a new round
- **AND** a code member already closed at freeze SHALL be held; meeting/tracker members remain non-code
- **AND** the check SHALL NOT imply freshness of comment-only requirements, attachment bytes or an atomic GitHub read/post transaction
