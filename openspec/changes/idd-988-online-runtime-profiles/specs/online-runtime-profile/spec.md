## ADDED Requirements

### Requirement: Online execution and dispatch are separate axes

A named-issue or directly authorized from-scratch portable online run SHALL select an observed host, interaction and
single/multi mode independently. Explicit single SHALL NOT dispatch. Explicit
multi with unconfirmed dispatch SHALL stop rather than fall back. Auto SHALL
select multi only with dispatch available; otherwise single. All online runs
SHALL be PR-only, without merge/close. Existing native invocations remain
unchanged.

#### Scenario: an unattended single-agent runtime

- **GIVEN** a Dot runtime that cannot dispatch reviewers, but can execute the canonical non-review gates
- **WHEN** online preflight selects auto
- **THEN** its mode is single, its review is pending-independent and it reports no verified result

#### Scenario: explicit multi without dispatch

- **WHEN** an explicit multi preflight has unavailable or unknown dispatch
- **THEN** it exits 3 with a dispatch blocker, without silently changing to single

### Requirement: Task scope is independent of agent dispatch and attendance

Scope SHALL be chain (default) or node. Chain SHALL follow only canonically
eligible spawned issues, at most ten issues in one cluster, subject to
per-member actionability, ownership, dependencies and existing-work checks.
Node SHALL execute only the selected issue, still recording follow-ups. A
chain plan lacking verified chain-executor capability SHALL stop, not
downgrade. Rest remains backlog selection, not a scope. Portable online
runs SHALL NOT merge or close, even in chain mode.

#### Scenario: explicit node on a single-agent host

- **WHEN** node is selected and other required capabilities are available but the chain executor is unavailable
- **THEN** the plan is ready, max_issues is one, and no dispatch or verification is implied

#### Scenario: unavailable chain executor

- **WHEN** default chain is selected and its executor is unknown or unavailable
- **THEN** preflight reports a chain_executor blocker and does not run node instead

### Requirement: Capability observations do not authorize publication

Plan input SHALL use closed enums and known capability keys. Missing observations
SHALL be unknown. Required repo/evidence, checkout/test, spec, durable state and
egress/publication gate capabilities SHALL be checked; attended also requires
observed human presence. A plan SHALL never assert that a gate ran, that
publication is authorized, or that verification completed. Canonical gates
SHALL run independently against exact target and payload.

#### Scenario: read-only connector

- **WHEN** read succeeds but write, isolated checkout or gate capability is missing
- **THEN** the plan is diagnosis-only and no publication candidate exists

### Requirement: Exact-boundary draft handoff

Handoff SHALL validate versioned receipt and freshly re-read issue/repo/PR,
workflow revision, base/head, scope, exact ordered membership (root first), an open linked draft PR and every member open. A mismatch
SHALL stop. A matching receipt MAY route to test or independent review according
to recorded test status, never a verification verdict. Evidence must still be
resolved by the next worker, and no new PR, merge or close is authorized.

#### Scenario: stale head

- **WHEN** a single-agent draft receipt names head A and the current PR names head B
- **THEN** handoff blocks rather than treating head A's review or tests as B's

#### Scenario: same open draft and passed tests

- **WHEN** the current draft matches the receipt and recorded tests passed
- **THEN** the output is resume-review, never verified

#### Scenario: child state changed

- **WHEN** a chain receipt lists the root and one child, but the child is closed, unknown or missing from current membership
- **THEN** the handoff blocks without creating another PR or dropping the child

### Requirement: Direct-request intake and issue creation are one workflow

A direct new request SHALL be prepared using the canonical idd-issue rules,
exact payload approval, durable request ID, trusted lookup and gated issue
creation. Re-read and persist the actual issue number before running the same
diagnose/implement/verify path. Unknown, conflicting, closed or ambiguous
lookup SHALL stop before creation. A unique matching open issue SHALL be
resumed rather than created again, including after a lost response. Approval
and lookup observations SHALL bind repo, request and exact payload digest.
An intake routing helper SHALL NOT authorize a GitHub write.

#### Scenario: same request before and after a lost create response

- **GIVEN** an actual approved payload and a stable durable request ID
- **WHEN** authoritative lookup first returns none and then returns a unique open matching issue after a lost response
- **THEN** the first route is create-candidate and the second is resume-existing using the returned issue number
- **AND** neither result grants create authorization on its own

#### Scenario: same marker but changed payload

- **WHEN** a unique lookup names the same request but another payload digest
- **THEN** intake blocks until reconciled, not a new issue or an automatic resume


### Requirement: Durable one-shot local intake reservation

The local intake writer SHALL require an owner-private persistent directory
and a previously initialized, pinned journal identity. It SHALL validate
the canonical intake observations and use one durable transaction that binds
request ID, repository and original creation payload. Only one contender may
receive dispatch_reserved=true after committing outcome-unknown. This is
coordination, not creation authorization. A missing or invalid journal,
changed identity/payload, ambiguous/unknown/closed lookup, or stale bound
readback SHALL fail closed. Empty search results after reservation SHALL
NOT authorize replay even across restarts. The same verified open issue
may bind the record and resume without another POST. The journal SHALL
NOT store credentials or issue bodies, and SHALL NOT claim coordination
across separate hosts without a proven shared single-writer authority.

#### Scenario: two callers with earlier empty lookup

- **WHEN** two local processes use the same durable journal and stable request ID
- **THEN** one durable reservation is emitted; the other waits for readback
- **AND** the local fake host records exactly one dispatch attempt

#### Scenario: accepted response lost

- **WHEN** the server accepts that attempt but the readback is temporarily absent
- **THEN** restart and repeated empty lookups cannot emit another reservation
- **AND** an exact trusted open receipt later resumes the same issue

#### Scenario: journal replaced or corrupted

- **WHEN** the database is missing, reinitialized with a different identity,
  malformed or its bound state inconsistent
- **THEN** the adapter stops with no reservation and does not recreate it

### Requirement: Native user-authenticated intake lookup

The GitHub.com native user adapter SHALL verify a pinned numeric repository
and authenticated writer identity, enumerate both open and closed issues
using bounded REST pagination rather than indexed search, and treat any
failure or incomplete scan as unknown. The request marker SHALL be a unique
standalone line in the exact approved issue body. Any untrusted or malformed
matching marker SHALL block; two valid matches SHALL be ambiguous. A unique
candidate SHALL be independently re-read and its exact title/body digest
calculated, not trusted from the marker. A changed or closed issue SHALL NOT
be considered a matching open approved creation receipt. A negative listing
SHALL NOT grant permission to repeat a journal-reserved dispatch.

#### Scenario: delayed or failed lookup after a lost response

- **WHEN** a previously reserved request is absent from a fresh all-state list
- **THEN** it cannot reserve another dispatch
- **AND** a later exact trusted open issue readback resumes the same number
- **AND** a subsequent body edit blocks until original creation evidence is reconciled

#### Scenario: a candidate on a later page

- **WHEN** the matching issue is on page two, including closed issues
- **THEN** the adapter returns the actual state and exact digest after an individual read
- **AND** failed or repeated pagination is unknown, not no match

#### Scenario: a copied marker or repository identity change

- **WHEN** a matching marker is in a PR, a different author's issue, or a different repository
- **THEN** lookup is unknown and no reservation may be made

#### Scenario: immutable native receipt across restarts

- **GIVEN** a native request reserved against a verified numeric repository and writer ID, or bound to a verified numeric issue ID and original payload digest
- **WHEN** a later readback changes one of those identities despite matching the visible repository, issue number or marker, or strips native identity
- **THEN** the journal SHALL refuse to bind, resume or reserve another dispatch
- **AND** a number-only or older journal SHALL NOT be upgraded or recreated from a later mutable readback alone


### Requirement: Native fixed-writer create and positive receipt

A native user-authenticated GitHub.com fixed writer SHALL require actual
host-approved request bytes, a canonical privacy/hold/issue-preparation
gate, pinned repository/user identity, persisted request ID and private
journal identity. It SHALL obtain lookup itself; only the single existing
durable reservation winner may invoke canonical egress, once. It SHALL
record a validated original creation receipt on the existing reservation
before subsequent live lookup; this SHALL NOT mark it unique or verified.
A stale, edited, absent, ambiguous or identity-mismatched readback SHALL
block continuation and SHALL NOT create another issue. A matching open
all-state and individual readback MAY resume the issue without another
POST. An unknown or refused egress attempt SHALL not be retried on absence.
This primitive SHALL NOT assert the person's approval, manufacture a privacy
attestation, bypass a hold, or authenticate a host.

#### Scenario: actual fixed writer contenders

- **GIVEN** the same durable request, approved payload, pinned identity and two concurrent callers
- **WHEN** each invokes the native writer and the canonical egress fixture accepts one POST
- **THEN** at most one POST occurs and the exact open issue is resumed only after fresh authoritative readback

#### Scenario: positive creation response before edited readback

- **WHEN** the canonical egress receives a matching positive response, but the live body changes before readback
- **THEN** the original digest and numeric identity are durably recorded, resume blocks, and no second POST is sent

#### Scenario: lost response and repeated absence

- **WHEN** canonical egress has an uncertain response and subsequent lookups return none
- **THEN** all restarts remain pending without replay; exact unique open readback may later resume


### Requirement: Common execution authority before checkout

Direct intake continuation and periodic or named selection SHALL use one
approved authority keyed by immutable repo/issue IDs, not by request IDs or
per-clone state. A Workboard-backed path SHALL use the existing Workboard
claim/lease and collector. An opt-in fixed-host primitive SHALL serialize the
root reservation and each admitted chain member using the same owner-private,
pinned persistent journal. A missing, mismatched or unavailable authority
SHALL block before checkout. The same root or admitted member SHALL NOT start
another execution for a changed selector/scope. Refused owned children SHALL
be retained separately as blocked/not-run; the candidate SHALL bind the exact
ordered admitted membership and numeric issue identities, refused membership,
branch, repo and base/head. The fixed-local publication reservation SHALL also
bind the pinned numeric writer, exact UTF-8 title/body digest and approval
observation for the full candidate digest. It SHALL reject missing/denied or
mismatched approval and text before reserving publication; a digest is not
independent proof of human authorization. An older journal without these
bindings SHALL remain held pending trusted reconciliation, never be reset.

The trusted fixed-local pre-checkout adapter SHALL derive open/clear only
from fresh pinned numeric repository/writer/issue readback and the canonical
existing-work lookup; selector-supplied observations SHALL NOT authorize a
reservation. It SHALL pin the GitHub.com read host and use an isolated bare
observation repository with all remote branches, not a user's worktree or a
workflow checkout. A missing PR body or merge state, malformed/ambiguous
response, wrong repository or missing default branch SHALL NOT yield clear.
Only the durable winner MAY expose an execution token after repeating
the authoritative observations and checking the reservation. Uncertainty
after a reservation SHALL hold that run without exposing a token or creating
another reservation. Host eligibility, actual workflow authorization and
dispatch integration remain separate requirements; this does not establish
GitHub atomicity or cross-host visibility of unpublished work.

A fixed-local owner SHALL freeze its candidate after actual remote head
readback before requesting one gated draft publication. A timeout or lost
response SHALL NOT release execution or publication reservation. Authoritative
exact unique open draft readback MAY resolve its identity without another POST;
any mismatch or ambiguity SHALL retain the hold. This primitive SHALL NOT
authorize publication, independently establish host identity, reassign a
potentially live worker, or report verification. A live host adapter SHALL
enforce the single scheduling and publishing paths; the offline primitive
alone is not that integration.

#### Scenario: independent selectors race one root

- **WHEN** native intake has read back an approved new issue and patrol sees it as clear, and both reach the authority before checkout
- **THEN** only one root run, branch and workspace may begin, and human main/WIP is unchanged
- **AND** a member already owned by another run is reported blocked, not counted as completed

#### Scenario: actual existing work changes or cannot be read

- **WHEN** a source selects an open root but the canonical PR/branch check is blocked, resume, malformed or unavailable
- **THEN** it receives no execution token or checkout reservation
- **AND** if evidence changes after the one reservation, all selectors hold pending trusted reconciliation; no second execution starts.

#### Scenario: accepted draft with lost report

- **WHEN** the winner freezes its exact pushed candidate and the draft response is lost
- **THEN** a restart or other contender cannot start again or reserve another POST
- **AND** exact authoritative readback of the pinned open draft returns the original ID and head for handoff, not a review verdict
- **AND** ambiguous, absent, stale or substituted receipt stays blocked.

### Requirement: Fixed-local native chain-child admission

For a trusted fixed-local coordinator forwarding a canonical fresh spawn
event after a successfully processed parent, the native admission adapter
SHALL validate the exact root/parent/child identifiers, original authority
and writer, and canonical spawn shape and eligibility, excluding upstream
tracking. It SHALL derive depth from the durable parent relation, enforce
the existing depth and total member caps, and use the same ownership index
as root selection. No selector-supplied open/clear status may authorize
admission. It SHALL observe actual pinned open identities and canonical
existing work before and after the single durable reservation. Filed-only
or refused children remain separate from admitted members; a late or
unconfirmed blocker preserves the admitted member as not-run and SHALL NOT
release it as a parent or start it again. The raw journal admission SHALL
NOT bypass the native adapter for native runs. Before candidate freeze the trusted host SHALL quiesce admission and reconcile all spawn events. The final draft includes
all admitted and refused members and the pinned writer; none of these
observations is a verification or publication permission. Provenance of
the append-only spawn event, actual parent success, live host scheduling,
host authorization and aggregate exact-head review remain separate
prerequisites. The native adapter is not a full chain executor.

#### Scenario: child and independent root selector race

- **GIVEN** eligible child #43 of the native root and a patrol selector for #43
- **WHEN** both obtain apparent clear evidence before racing to reserve
- **THEN** exactly one ownership record wins; if the root selector wins the
  child stays refused, not admitted
- **AND** the chain root cannot silently omit the refused child from its candidate.

#### Scenario: remote blocker after child reservation

- **WHEN** the remote PR or identity changes after the native child's reservation
- **THEN** no member-admitted result is returned and that member remains in
  the admitted journal as not-run, cannot act as parent, and cannot be retried.

### Requirement: Fixed-local native draft readback

A fixed-local GitHub.com coordinator SHALL reconcile from fresh authenticated
REST observations, not caller-supplied PR status. It SHALL bind the frozen
candidate and journal identity before reads, require the authorized writer,
same numeric repository, exact head/base refs and commit SHAs, exact open
member identities and exactly one linked open draft from all-state head and
individual reads. Canonical Refs declarations SHALL match admitted members.
It SHALL re-read refs/member and host identity and re-open the pinned journal
before reconciliation. Unknown, closed, conflicting or moved observations
SHALL remain held. No POST, dispatch, ownership transfer, verification,
merge or close is authorized. Observations are not an atomic remote snapshot
or independent proof of actual authorization or old-owner quiescence. Both
list and individual PR reads SHALL match the original reserved text digest,
not merely issue references. The configured writer SHALL match the durable
writer binding before any remote read. A subsequent title/body edit requires
a distinct reconciliation protocol instead of being treated as original text.

#### Scenario: outcome unknown after draft publication

- **GIVEN** a frozen publication candidate and the authorized actor's matching remote draft
- **WHEN** a new invocation reads and reconciles that exact draft
- **THEN** it returns the original PR identity and no second execution or publication reservation
- **AND** a mismatched member, remote ref, or duplicate even closed draft blocks.


#### Scenario: publication text or writer changed after an uncertain POST

- **GIVEN** a durable candidate reserved with exact approved title and body, base/head and numeric writer identity
- **WHEN** the remote draft preserves the branch, SHAs and member Refs but its title, body or numeric writer differs from that reservation
- **THEN** readback stays blocked, including on restart or a subsequent attempt with a different writer configuration
- **AND** no replacement reservation, replay, verification or takeover is granted.


### Requirement: Fixed-local native draft publication adapter

An already-authorized trusted GitHub.com fixed-local coordinator SHALL use
the same execution journal and exact prepare packet, not a standalone
publication grant or a new authority. It SHALL validate the owner, pinned
authority, approval observation, exact publication text and admitted Refs
before publication and read fresh repo/writer, base/head, member issue
identities and the all-state branch PR list before a first reservation. A
preexisting PR or ambiguous/unavailable read SHALL block first dispatch.
Only the one durable prepare winner SHALL call the canonical gated pinned
draft transport after repeating remote preflight. On an exact positive
creation receipt it SHALL pin the original PR number and numeric ID before
fresh list/individual reconciliation; a substituted identity SHALL NOT
resume. Loss, timeout, refusal, restart and empty readback SHALL NOT replay
the POST. Output SHALL NOT expose tokens or manuscript/PR text, grant
verification, ownership transfer, merge or close. The actual host's
authorization and canonical pre-checkout/dispatch integration remain
required; no cross-host claim or atomic GitHub ref CAS is asserted.

#### Scenario: competing authorized local invocations

- **GIVEN** two invocations of the same fixed host with the exact authorized candidate and owner
- **WHEN** both independently observe no PR before racing to reserve publication
- **THEN** at most one actual gated draft POST occurs
- **AND** subsequent invocations reconcile only the exact same candidate and PR.

#### Scenario: positive reply, temporarily absent list

- **GIVEN** the exact gated transport returns a positive receipt but fresh PR listing is temporarily empty
- **WHEN** the candidate later appears with a different PR numeric ID
- **THEN** reconciliation remains held and no further POST occurs
- **AND** the original receipt identity can resume only after fresh exact readback.
