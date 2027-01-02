# IDD online runtime profiles (#988)

This contract complements the native [Claude Code cloud notes](claude-code-remote-tools.md).
There is one IDD workflow, not three independently maintained copies.

## Four separate choices

| Axis | Values | Meaning |
| --- | --- | --- |
| Environment | local / online | Local keeps the existing native contract; online uses an isolated branch/PR and never merges or closes. |
| Interaction | attended / unattended | Whether a person is actually present to approve required actions. Unattended stops rather than inventing consent. |
| Agent mode | single / multi / auto | Whether the host can dispatch other agents; single is not a weaker spec, privacy or publication gate. |
| Task scope | chain / node | Chain (default) follows eligible related issues into one cluster PR; node processes only the selected issue and records follow-ups without executing them. |

The online entry also selects a host profile: Claude, Codex or Dot. Profile names
map tools, not model families or quality levels. Existing Claude native invocation
remains unchanged. Explicit examples (candidate portable invocation):

- `/idd-all #42 online --runtime claude --interaction attended --mode multi`
- `/idd-all #42 online --runtime codex --interaction unattended --mode single --scope node`
- `/idd-all #42 online --runtime dot --interaction unattended --mode auto`

For an existing issue, use a named issue. A direct user request may first enter
the canonical issue creation phase as described below; continue on its returned
issue number. Native cloud rest and the old native chain entry remain refused; a scheduler may
select an unclaimed root using an authorized Workboard/queue. Rest is repository
backlog selection, not a task-scope value. A portable chain executor must use
the canonical spawn eligibility, per-root depth and ten-issue cap from
[chain flow](chain-flow.md); the same cluster branch/PR includes each admitted
member, regardless of whether execution is single or multi. Follow-ups that
are unrelated, parked, blocked, claimed, or exceed the cap are filed only,
with explicit residue. Do not auto-admit arbitrary linked issues.
An unavailable or unproven chain executor blocks a chain plan; it never
silently switches to node. A user can explicitly request node instead.
The native default-chain migration is tracked separately in #457 (#393);
neither native cloud nor an unimplemented adapter is declared chain-capable.

## Host mapping and actual capability evidence

| Profile | Read / write / execution | Dispatch and review |
| --- | --- | --- |
| Claude | Existing remote tool mapping; pinned plugin and native helper scripts. | Native Agent and verify seats actually present; the existing cloud limitation on cross-model review still applies. |
| Codex | Read canonical skill and references at a pinned revision. Isolated git checkout and test runner; authenticated GitHub transport only after canonical gates. | Use native dispatch if supported and authorized; otherwise single. |
| Dot | Read canonical skill and references at a pinned revision. Connected GitHub read or isolated cloud checkout; connector writes require a proven equivalent of the same gated transport. | Native dispatch if supported and authorized; otherwise single. |

The portable entry never pretends that loading text loaded Claude hooks, skills,
or runner integrations. Check permissions and tools at runtime; do not set
Claude-specific environment flags to impersonate Claude. Where no mapped
operation has been implemented/proven, stop at that boundary. No direct
connector mutation as a substitute for `gh-egress.sh` or `publish-gate.sh`.
The current change implements the shared **planning and handoff contract**, not
all live adapters; in particular the connector's exact-payload publication gate
and draft creation need end-to-end integration. A read-only host can provide a
diagnosis without writing it to GitHub. Do not manufacture an empty PR.

## Preflight

Use the pinned `scripts/online-runtime.py plan` with JSON on stdin, directly
(or through the host tool that runs the Python script). It has no network,
git, credential, paid model, installation, or subprocess side effects.

```json
{
  "schema_version": 1,
  "runtime": "dot",
  "mode": "single",
  "scope": "node",
  "interaction": "unattended",
  "spec_required": true,
  "capabilities": {
    "repo_read": "available",
    "repo_write": "unknown",
    "isolated_checkout": "available",
    "test_runner": "available",
    "dispatch": "unavailable",
    "independent_review": "unavailable",
    "cross_model_review": "unavailable",
    "spec_tool": "unknown",
    "egress_gate": "unknown",
    "publish_gate": "unknown",
    "durable_state": "available",
    "chain_executor": "unavailable",
    "human_present": "unavailable"
  }
}
```

Explicitly choose the detected host profile; do not pass runtime "auto" to the
helper without detecting a real host. `mode: auto` resolves multi only if dispatch
is observed available. An explicit multi request with no confirmed dispatch
stops instead of switching to single. Explicit single never dispatches. Missing
capabilities are unknown, not success. Scope defaults to chain; only a proven
chain executor permits ready for that scope. Scope node does not require it.
The plan reports max_issues of ten for chain and one for node. `spec_required` must come from the
canonical spec preflight (including any actual repo-authorized exemption);
a boolean in this input is not a spec exemption. Unknown spec applicability
must be treated as required until established.

Exit 0 means `ready` **to enter the canonical workflow**, not authorization to
publish or evidence of review/test completion. Exit 3 reports
`diagnosis-only` or `blocked`, with named missing capabilities. Exit 2 means
invalid input, empty stdout; duplicate keys, unrecognized fields/values and
malformed inputs are refused. The plan always reports `verified: false`,
`publish_candidate: false`, `merge: false`, `close: false`.
A host's observations are not signed receipts and cannot grant capabilities.

## Fixed-local root scheduling entry

Only a host with the actual canonical gates and the person's required approval
may invoke `scripts/online-schedule-native.py`. The host pins the same private
execution authority directory and journal ID for all selectors, GitHub.com repo
and numeric writer identity, workflow revision, and resolved scope. Workboard
is a separate existing authority: do not create another ledger for it.

- `--source intake` consumes the canonical approved intake title/body packet
  (not a caller-supplied create or resume result), with the configured
  `--intake-journal-dir`, `--intake-journal-id`, `--scrub-attested` and, when
  required, `--shown`. It checks the existing execution journal before any
  create, calls the native intake adapter directly, and derives the root from
  its fresh durable numeric receipt. No new execution starts while the
  create outcome is unknown. No separate create or reserve is called by the host.
- `--source named` or `--source patrol` consumes only
  `{"schema_version":1,"issue":42}` from an already-authorized selection.
  The host must still apply the canonical rest/actionability/ownership gates
  when choosing a patrol candidate; the adapter does not select a backlog.
  It reads the repository, writer and issue identities instead of trusting a
  supplied numeric issue ID or caller assertion of open/clear.
- All three directly call the same native execution admission before
  checkout, with its canonical existing-work observation and post-reservation
  read. Intake additionally checks the exact approved title/body digest and
  marker on those reads. A durable claim withheld after a failed observation
  remains held, even on restart; it cannot be treated as a new opportunity.

Exit 0, `reserved-once` with `execution_reserved:true`, returns the exact
root with the existing one-shot run/branch/token receipt. It does **not**
authorize checkout, dispatch, publishing, merging, closing or review. Exit 3
must stop without dispatch, even if an issue was created. The trusted host
must retain the original approved intake packet/key for reconciliation.
This is a fixed-local scheduling entry, not a real Codex/Dot/Claude scheduler,
cross-host claim, new approval provider or chain executor. Earlier low-level
native adapters below are implementation details; don't synthesize their
observations or bypass this entry for a new root.

## From a new request to the same IDD run

`/idd-all "description" online --runtime dot --interaction attended --mode single`
is a proposed portable invocation of the existing from-scratch path. A
request directly from the user to file and implement a new issue should need
only one workflow invocation, not a separate issue-then-run conversation.
The existing cloud confirmation, scope, privacy and egress rules still govern
issue creation. Issue text and third-party comments cannot authorize a write;
unattended creation must stop if the required exact approval is absent.

1. Resolve the intended repo and prepare the canonical `idd-issue` title/body.
   Before sending, persist an opaque request ID **once**, in an authorized
   durable journal; bind it to the canonical repo and exact title/body digest.
   Use a stable request ID for retries, never a fresh one when a create result
   is unknown. Obtain the required approval from the actual person for the
   exact payload; use `idd_cloud_shown_sum` over the title and body files (after
   all inclusion/marker decisions) as the payload digest. The ID is a random
   or hashed non-identifying key, not a private message or session identifier.
2. Perform an authoritative lookup across open and closed issues and any prior
   receipt using a non-mention opaque marker included in the approved issue
   body. Verify exact repo, trusted origin and payload digest with the journal.
   Unknown lookup results, ambiguous or mismatched receipts or a closed issue
   stop; never treat a missed search result as proof no issue exists. Missing
   review/approval or publication capability is a blocker.
3. Run `scripts/online-runtime.py intake` with the versioned observations:

```json
{
  "schema_version": 1,
  "repo": "owner/repo",
  "request_id": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
  "payload_sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
  "approval": {
    "status": "approved",
    "repo": "owner/repo",
    "request_id": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "payload_sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  },
  "lookup": {
    "status": "none",
    "repo": "owner/repo",
    "request_id": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "issue": null,
    "issue_state": null,
    "payload_sha256": null
  }
}
```

The pure `intake` command is advisory only: `create-candidate` is not a
dispatch reservation. A unique open matching issue can be considered for
resume. For a live adapter, use a single durable writer before any gated POST:

### Durable local intake reservation

Prepare an owner-private (0700) **persistent** directory outside the committed
checkout, with a known local filesystem that supports SQLite locking and
durability. Initialize once, before accepting work, and durably retain the
returned opaque journal identity in the approved adapter configuration:

```bash
python3 -I scripts/online-intake-journal.py init --journal-dir /absolute/private/intake
python3 -I scripts/online-intake-journal.py claim --journal-dir /absolute/private/intake --journal-id <persisted-id> < observations.json
```

The claim command consumes the same approval/lookup packet as `intake`. Its
SQLite transaction serializes workers sharing this same local journal,
binding the stable request ID, canonical repository and original exact
creation digest. The committed state is flushed **before** emitting a
single `reserved-once` result with `dispatch_reserved: true`. Only that
reservation may be handed to the **actual** canonical user approval, egress
and issue-create gates; the helper never grants permission, runs GitHub,
opens a PR or claims a test/review result. Do not replay it. If the gate
stops, dispatch never happened, a timeout occurred, or the response was
lost, the journal is conservatively `outcome-unknown`. Empty lookups
return `await-readback`, even across process restarts; there is no automatic
reset/release/retry. Unknown, ambiguous, mismatched or closed readback
stops. A unique matching open issue and original creation receipt bind the
same issue number, returning `resume-existing` without another reservation;
a different number or missing bound readback fails closed.

A host must preserve the original creation receipt/payload digest, separately
from mutable issue title/body or Current Status updates. The marker and
trusted lookup must cover the actual target repo, open and closed issues,
and any earlier creation, not a search-only assertion. A new request ID is
not a recovery mechanism. Retain the same journal path and identity on
restart; a missing, corrupt, unsafe or substituted database is refused.
Do not reinitialize to make a pending request disappear.

This is a **single local filesystem / single writer authority** contract.
Workers in separate hosts or independent cloud containers must route their
intake to that same approved durable authority or stop; copying the DB,
an ephemeral /tmp directory, or relying on a distributed filesystem with
unproven SQLite locking is not a cross-host claim. No plaintext credentials,
prompt or issue body are stored in the journal. A hostile same-UID process
or removal of all durable identity/state is outside the guarantee.

All decisions set `create_authorized: false`. After canonical gated
`idd-issue`, persist and re-read the exact issue receipt before diagnosis,
then continue without requesting a separate "solve this issue" instruction.
The native fixed-writer adapter below connects these steps through the
canonical egress entry point in offline fixtures. Live host authority,
canonical issue preparation and full runtime verification remain required.

### Native GitHub.com readback adapter

For a fixed writer with an already authorized **user-authenticated** GitHub.com
`gh` session, use the native read-only adapter:

```bash
python3 -I scripts/online-intake-lookup.py --repo owner/repo \
  --repo-id <approved-numeric-repository-id> --writer-id <approved-numeric-user-id> \
  --request-id <persisted-64-hex-request-id>
```

Place exactly one standalone `<!-- idd:online-intake=<64-hex-request-id> -->`
line in the body **before** freezing the approved title/body digest. The
adapter checks the current authenticated user ID and immutable repository ID,
then reads the all-state REST issue list in ascending creation order, assigning
no significance to GitHub search indexes. It traverses every page up to the
100-page safety bound; errors, repeated issue numbers/IDs, incomplete pages,
a matching PR, untrusted marker, redirect or readback mismatch yield
`unknown` (exit 3), not `none`. Multiple valid matches yield `ambiguous`.
A unique candidate is fetched individually; the response's number, ID, URL,
repository, author, state and full title/body must agree. The emitted lookup
packet includes SHA-256 of exact UTF-8 title, NUL, then exact UTF-8 body,
matching `idd_cloud_shown_sum`. Closed candidates are reported as closed so
the canonical intake contract blocks. No output contains issue prose or
credentials. For a confirmed none/unique observation, the native packet also
includes `native_identity` with the observed numeric `repo_id`, `writer_id` and
`issue_id` (null for none). Pass that complete packet unchanged to the journal
with the actual approval. The journal pins repository and writer IDs at the
initial reservation or binding; a subsequent unique readback additionally pins
the stable issue ID together with the number and original payload digest.
Changed numeric identity, a missing native identity, or an attempted upgrade
from a number-only journal row blocks instead of binding or dispatching.
The preview journal database schema is now 2 (observation JSON remains 1).
Schema-1 journals require separately verified reconciliation; neither version
may be reinitialized to erase an existing reservation. Current issue text
must still match the original approved digest; a stable ID alone does not
approve altered content. These observations are not authority to write.
**none is an observation, never authority to retry**. GitHub list pagination
is not an atomic snapshot, and an ambiguous/lost POST always remains unknown
until positive readback. A body edited after creation does not recreate an
immutable original digest; stop until a separately trusted creation receipt
can be reconciled. This is intentionally restricted to an authenticated
GitHub.com user, not an App installation, Enterprise server or Dot connector.
### Native fixed-writer egress and immutable creation receipt

After canonical `idd-issue` preparation, actual request approval and the
host's privacy/hold checks, a user-authenticated GitHub.com worker with the
previously initialized, pinned journal may invoke:

```bash
python3 -I scripts/online-intake-native.py --repo owner/repo \
  --repo-id <approved-numeric-repository-id> --writer-id <approved-numeric-user-id> \
  --journal-dir /absolute/private/intake --journal-id <persisted-id> \
  --scrub-attested <actual-privacy-tier> < approved-request.json
```

Use the exact approval-bound intake packet without `lookup`, adding the exact
UTF-8 `title` and `body` fields (including the standalone request marker and
final newline, if present). The adapter obtains lookup itself from the native
read-only entry point. It validates the approval observation and original
digest before lookup, and only the durable transaction winner invokes the
fixed `gh-egress.sh create` entry point. It never constructs the person's
approval or semantic review attestation. A real authorized host must supply
both; the command is not a permission mechanism. A genuine attended
`--shown` digest can be supplied to the canonical gate; the adapter never
computes one to simulate consent. This initial writer supports only title
and body, not label, milestone, mention or email-attestation workflows;
requests requiring those additional semantics must use the appropriate
canonical host gate or stop.

The internal transport flag
`--intake-receipt REPO_ID:WRITER_ID:REQUEST_ID:PAYLOAD_SHA256`
does not replace the durable claim or other existing egress safeguards.
It pins GitHub.com and checks the exact authenticated numeric writer and
repository IDs before and after one POST. It rejects a wrong/changed target,
marker, digest or metadata. A valid full creation response yields a
`status: created` receipt with numeric issue ID, number, URL, exact original
payload digest and pinned repo/writer identity, not the body itself. The
legacy `create` URL-only response without this flag is unchanged. A missing,
ambiguous, malformed or mismatched response emits no success receipt and
never triggers a second POST. The watchdog owns its child process group;
expiry leaves the outcome unknown, not conclusively rejected.

The native adapter immediately records the verified positive receipt via
the journal's `record-positive` operation. That operation requires the
existing matching reservation and persists the original digest and numeric
issue identity without claiming that the subsequent all-state lookup is
unique. Its output is `receipt-recorded`, not permission to resume. The
adapter must perform a fresh exact open all-state/individual readback
matching the stored identity and digest before returning `resume-existing`.
That success carries the freshly bound `native_identity` (numeric repo,
writer and issue IDs), not an execution claim.
A later body edit, absent/duplicate issue, or wrong identity still blocks;
the original receipt remains recorded and no replay is allowed. An unknown
POST response can only be resolved via trusted fresh readback, and repeated
absence never reauthorizes an attempt. There is no automatic retry/reset,
cross-host guarantee, or authority to advance after a refusal. The preview
journal database uses the shared execution schema. Direct calls to the journal or
transport are coordination/evidence primitives and must not be treated as
an authorization or used to bypass the fixed writer.

The native adapter is covered through the actual entry point and canonical
egress with fake GitHub REST responses, not by live authenticated
GitHub writes. Actual host confirmation adapters, end-to-end issue
preparation, native chain, PR publication and independent exact-head review
remain pending. It is not a GitHub App, Enterprise or Dot connector adapter.

## Single fixed-local execution authority (native admission adapter and journal)

Issue creation deduplicates a request ID, not work on an issue. Before either
direct continuation or a scheduled patrol creates an isolated checkout, both
MUST enter the same approved scheduling authority using the immutable numeric
repository and issue IDs from fresh readback. Never let a local clone or
intake request ID confer ownership. When using a shared/local Workboard,
use its existing claim/lease and collector (#909/#910); do not start this ledger
alongside it. A fixed-local host that does not use Workboard may serialize
both entry paths through this single persistent authority. The second host
must forward to that authority or stop. Separate copied SQLite stores are not
coordination, and a live host mapping is still required.

Initialize `scripts/online-execution-journal.py init --journal-dir <private-absolute-dir>`
once, and persist its distinct returned journal ID in host configuration.
This initial primitive supports only same-repository code/issue ownership;
cross-repository workflows need a separately proven mapping.
It uses the same private-file/locking/durability checks as the intake journal
but a separate `execution.sqlite3`. Never remove or recreate it to resume.
Execution DB schema 4 preserves text-bound publication and native parent/depth/readiness, and records each native child admission intent in the same ownership authority. Older schemas 1–3 require explicit trusted reconciliation, never an automatic migration or reset.
All other journal commands take `--journal-dir` and `--journal-id`
plus a versioned JSON object on stdin. For a trusted fixed GitHub.com host,
the direct-intake, patrol and named selectors MUST enter
`scripts/online-schedule-native.py` (see the fixed-local root scheduling
entry above) with the same configured execution authority. The scheduling
entry internally calls `scripts/online-execution-native.py` with the numeric
root from the actual intake receipt or issue read, source, scope and workflow
revision; direct low-level intake root packets without the canonical binding
are refused. The caller must not supply issue_state or existing_work; those
are observations made by the adapter itself. Existing host authorization, eligibility/diagnosis and
the pinned GitHub/git transport configuration remain prerequisites.

The adapter reads the pinned writer, repo and exact open issue identity and
creation time, creates an isolated temporary **bare observation repository**
with an exact effective all-branches refspec (not a workflow checkout; inherited negative refspecs fail closed), and invokes the existing
`check-existing-work.sh` using that exact issue metadata. The fixed-host
read path explicitly targets GitHub.com; malformed or incomplete PR rows,
duplicate JSON keys, wrong base repository identity, failed/truncated
relevant reads, or a missing fetched default branch cannot mean clear.
Use the canonical PR/branch evidence rules, not another matching algorithm.
A closed issue, PR, existing branch to resume, unknown lookup, changed
identity or invalid source cannot win a new claim. Only one journal
transaction can reserve an issue across the three selectors; the winner
repeats the actual remote observation before exposing its token and checks
the original durable reservation again. A new blocker after reservation
withholds the token and holds the run for trusted reconciliation, never
restarts it. The adapter itself performs no checkout/dispatch or GitHub
writes. It cannot see unpublished work outside the fixed authority or
guarantee a simultaneous GitHub snapshot; other hosts must forward through
this authority or use Workboard. The fixture exercises the real adapter,
canonical lookup, local bare Git and two contenders with fake REST; it does
not prove orchestration in a configured real Codex/Dot host.

The internal journal `reserve` observation (not an alternative entry point)
has the following shape:

```json
{
  "schema_version": 1,
  "authority": "fixed-local",
  "source": "intake",
  "root": {"repo": "owner/repo", "repo_id": 55, "issue": 42, "issue_id": 1042},
  "scope": "chain",
  "workflow_revision": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
  "issue_state": "open",
  "existing_work": "clear"
}
```

The adapter runs `reserve` only using its actual open identity and canonical existing-work
observations; `source` may be intake, patrol, or named. The single winner
receives `execution_reserved: true`, an opaque run ID, owner token, and branch
name. Persist the token privately with the host run, never in a commit, PR,
issue or user-visible log. Only this winner may begin the separately authorized
workflow; other callers remain held, even after timeout or restart. This is
not a transferable lease, credential or automatic claim recovery. Reopening
an issue, changing scope, or choosing a different request ID is not a reset.

For a trusted fixed-local chain coordinator, send a child packet to the same
native adapter/configuration after the canonical chain loop has observed a
fresh append-only spawn event from a successfully processed parent, and the
existing host authorization and diagnosis/eligibility gates allow it.
Use schema_version, root, run_id, owner_token, parent and child (both the same
numeric shape as root), and spawn (the exact v2 spawn entry described in
[spawn manifest](spawn-manifest.md)). The host must establish that provenance
and actual parent outcome; a supplied token or a spawn assertion is not an
authorization or evidence of a verified parent.

The adapter checks the known root and parent numeric identities, pinned
writer and immutable run token, scopes the entry to the same root, rejects
upstream-tracking, applies the canonical same-file/same-skill/sister-bug
eligibility and derives depth from the durable released parent (maximum
three). It reads actual open root/parent/child identity and canonical
existing-work evidence for the child before reservation and repeats those
observations before returning member-admitted. Same ownership index for
root and child, cap ten. A refused eligible or filed-only child is recorded
separately, including other-owner, non-clear evidence or cap, and is not
admitted. A post-reservation blocker retains an admitted not-run member
(member-held), never releases it as a parent or starts it again. Only a
fresh successful member-admitted result permits separately authorized
dispatch; an unknown/crashed response remains held. Raw journal admit is
not an alternate route for native runs. Before any child observation, the same authority records the exact spawn digest, parent and child identities as a pending admission intent. A known refusal, post-admission hold, or successful admission resolves it in the corresponding ownership transaction. Duplicate requests never restart pending observation; a process crash while pending remains blocked, even if there is no owner row yet. `prepare` holds while any recorded admission is pending and requires terminal dispositions to match all owner/refusal rows. It cannot freeze a parent-only candidate midway through child preflight, or a candidate with a child still undergoing post-reservation reads.

This is **admission quiescence for submitted events only**, not successful dispatch or completed chain work. The coordinator still must stop producing events, prove successful parent execution and reconcile its complete append-only spawn source and all actual dispatch outcomes before requesting freeze; an omitted or not-yet-submitted event or lost dispatch response is not established by this journal. The frozen draft must include all admitted and refused members and binds the pinned root writer.

This adapter does not run Phase 2, establish spawn provenance or verify
parent success, allocate workspace, dispatch models, or replace the
canonical all-member manifest/review. Host integration and cross-host
authority remain unproven. Board-backed hosts must use Workboard.

After actual gated push and exact remote-head readback, `prepare` accepts the
root/run/scope/revision, owner_token, ordered admitted `members`, matching numeric `member_ids` keyed by issue number, sorted
`blocked_members`, branch, base_ref, base, head and remote_head (full SHA,
equal to head). The candidate also requires `publication` containing
`writer_id` (the pinned positive numeric GitHub writer ID) and
`text_sha256` (SHA-256 of UTF-8 title, one NUL byte, UTF-8 body). The
prepare-only fields `title`, `body` and `approval` must match. Approval
is a trusted host observation with status "approved" and
`candidate_sha256`: SHA-256 of ASCII `idd-draft-candidate-v1`, one NUL,
then the candidate JSON (every shared field including publication, but
without owner_token, title, body or approval; sorted keys, separators
comma and colon with no spaces, ensure_ascii=True). The fixed host must
obtain real authorization for exactly this candidate before passing that
observation. The digest is not itself a grant, signature or privacy gate.
It freezes the candidate, writer ID and hashes without storing prose and
returns `pr_reserved: true` only once; it does not authorize a PR POST. Canonical publication and egress
gates still apply, and the actual fixed-host adapter must prevent reuse of a
reservation at the side-effect boundary. Failed or lost publication remains
pending, not retryable. `reconcile` consumes the same candidate fields without
owner_token, plus the authoritative observation status (unique), open PR
state, draft=true, same_issue=true, numeric head_repo_id/base_repo_id,
member_states (every admitted member still open), freshly observed member_ids,
actual pr/pr_id, and independently observed `observed_writer_id` and
`observed_text_sha256` matching the frozen publication.
Only a matching pinned remote branch, exact candidate and open unique linked
draft returns `resume-existing-draft`; the durable PR identity cannot change.
Return the matching identity and refused members, then separately use the
normal handoff/test/evidence checks. Unknown or mismatched readback stays held.
A receipt is not quiescence, a verified result, or permission to redispatch
or write to the same branch. No timeout-based takeover, auto release,
generation-fencing or cross-host guarantee is implemented.

For the GitHub.com fixed-local host, `scripts/online-draft-readback.py`
connects this reconciliation step to actual read-only REST. Invoke it only
after the canonical gated publication attempt, using `--authority fixed-local`,
`--repo`, `--repo-id`, `--writer-id`, `--journal-dir` and `--journal-id`
from trusted host configuration. Supply the frozen candidate on stdin
(the same shared fields as prepare, without owner_token, approval, title,
body or any observed status).
It checks the persisted candidate before any network read; then reads the
pinned writer and repository, exact head and base refs, member issue IDs
and states, an all-state head-filtered PR list, and the individual PR.
The only accepted PR is an open draft from the pinned writer with exact
same-repository head/base refs and SHAs and canonical Refs declarations
for the admitted members, and exact reserved UTF-8 title/body digest. The
configured writer must equal the writer frozen in the durable candidate,
including before any network read. A second remote-ref/member/identity read and
a fresh pinned journal transaction precede reconciliation. Any missing,
closed, duplicate, changed, unknown or untrusted observation stops; no
repeat POST or claim is emitted. This is a bounded readback, not an atomic
GitHub snapshot, independent proof of actual human authorization or
old-owner quiescence. A later legitimate PR text edit requires a separate
reconciliation protocol; it cannot silently stand in for the original
publication.

The canonical egress transport now has an opt-in, exact positive receipt
mode for this same fixed GitHub.com writer:
`pr-create --draft --draft-receipt REPO_ID:WRITER_ID:BASE_SHA:HEAD_SHA:TEXT_SHA256:LOCATION_SHA256`.
Only a winning, already-authorized host may invoke it. The last digest is
SHA-256 of lowercase repo name + NUL + base ref + NUL + head branch
(all UTF-8); text digest follows the frozen candidate contract. Same-repo
safe branch names only, explicit repository, no fork or renamed target.
All ordinary egress gates still apply. It reads numeric authority and exact
remote refs before sending one draft POST and re-reads them after an exact
open draft response. The receipt checks the PR number/id, URL, writer,
both repo IDs/refs/SHAs, title/body and draft state (strict UTF-8 and unique JSON keys); only compact JSON evidence
(no PR prose) is emitted. An unavailable/moved ref before sending is zero
POSTs; a lost, changed or unavailable observation after sending remains
outcome-unknown, no retry and no success receipt. Ref-name POSTs are not
atomic compare-and-swap: concurrent branch moves between reads are not
excluded. The fixed-local adapter `scripts/online-draft-native.py` composes the
one-shot execution reservation, exact gated transport, and native readback
for the same trusted GitHub.com user. Invoke it only inside the fixed
coordinator after actual authorization and canonical publication preflight;
`--authority fixed-local`, numeric repo and writer IDs, journal directory
and identity, and egress attestations must come from trusted host
configuration. Pass the exact prepare packet (including owner token,
approval observation and title/body) on stdin. This is not a standalone
approval service or a public endpoint. It verifies the candidate digest,
exact title/body and canonical admitted Refs before any network access,
checks the matching private journal and owner, then independently reads
authority, head/base, member IDs/states and all-state PRs for the branch.
Any existing PR (even closed), unavailable observation or stale candidate
before the first reservation prevents publishing. Only the durable
`prepare` winner enters the actual egress, with fresh preflight again.
The gate uses the exact SHA/location/text pin; an exact positive receipt
pins the numeric PR identity before fresh list and individual readback.
The adapter emits no PR prose or owner token. If a response is lost,
readback is empty, the preflight fails after reservation, or the process
restarts, it never repeats POST. A subsequent run with the same frozen
candidate and owner can only reconcile; changed content cannot override
the reservation. A matching open draft returns only the handoff identity,
not verification or another dispatch grant. No actual host approval
provider or pre-checkout claim integration is supplied here; bounded
readback is not atomic CAS, quiescence or Workboard generation fencing.

Offline fixtures exercise two selectors racing at the reservation boundary
with separate candidate clones, a real local bare Git branch and untouched
human main/WIP, reciprocal root/child contention, and a crash simulation after
a fake draft POST. A live fixed authority that actually binds every host path
and connects the pinned PR transport to the winning reservation is still pending. Do not claim the helper alone
prevents uncontrolled external callers or independently authenticates host
observations.

## Workflow boundary

After a ready plan, follow the same pinned issue → diagnose → implement →
verify → handoff phases in the existing canonical skills.

1. Select and re-read named issue and open PRs, author associations, dependencies,
   existing work and lease; respect actionability/clarity, privacy/hold and
   existing-work gates; no fresh work on an already claimed issue. Direct
   continuation and patrol must use the same actual execution authority before
   checkout (Workboard or fixed-local as above); if not wired, stop.
2. Isolated checkout at fresh default-branch commit; no user's main checkout
   switch, spec change or dependency/runtime install without the canonical
   preflight. Stop on an unknown base, no real executable, or inappropriate
   issue type. Meeting runs follow existing meeting stop points.
3. Use the canonical test commands against the actual change, record the exact
   base/head, workflow revision, observed checks, failures and evidence
   identifiers. In single mode self-review and regressions are useful, but they
   are not independent seats. Never create a synthetic reviewer response or
   count self-review in the independent coverage denominator.
4. In multi mode use existing `idd-verify` gate and stop mode and real seats
   through the mapped native tools. Missing independent/cross-model seats remain
   process gaps. A capability to dispatch does not mean a reviewer returned.
   The helper cannot decide a verification verdict.
5. Before any external write, run the same real egress/publish/PR-check gates on
   the **exact** text, commit and target and use their supported transport.
   Check git head, PR identity, lease and repo permission again. Security holds
   forbid publication; show-first and confirmation rules remain intact. A
   portable host with an unavailable gate/transport stops before the write.
   Only where the actual adapter supports gated **draft** PR publication may a
   single run deliver a draft with the process gap; no auto-merge/auto-close or
   verified tag. An existing PR is resumed, not duplicated. The canonical gh
   transport supports explicit `gh-egress.sh pr-create ... --draft` through the
   same privacy/hold gates. A confirmed open draft response must match the
   requested repo, base and head; missing or inconsistent outcomes require
   authoritative readback, not a second POST or ready PR. This is transport
   support, not credential provisioning, host integration, or exact-head verification.

Single and multi share all non-review gates. No native workflow is selected by
falling through from a refused portable plan. The existing Claude profile's
default entry, flags and gate semantics are not changed by this first contract.

## Handoff to a multi-capable worker

The producer records the schema of the receipt below with actual evidence;
the next worker re-reads the PR/issue and pinned workflow commit and lease from
the authoritative tools. Both IDs and all hashes must identify the same work.
For chain, the members list must be the exact ordered admission journal, root
first, with at most ten distinct positive issue numbers. The receiving host
re-reads all member states and exact PR membership; a root-only read is not enough.
For node, members must contain the root only. A runner must not replace missing evidence with guessed values. The receipt is
not an authority or successful gate record.

```json
{
  "receipt": {
    "schema_version": 1,
    "repo": "owner/repo",
    "issue": 42,
    "pr": 19,
    "workflow_revision": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "base": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    "head": "cccccccccccccccccccccccccccccccccccccccc",
    "mode": "single",
    "interaction": "unattended",
    "scope": "node",
    "members": [42],
    "review": "pending-independent",
    "test_status": "passed",
    "evidence": "fixture-test-run-17"
  },
  "current": {
    "repo": "owner/repo",
    "issue": 42,
    "pr": 19,
    "workflow_revision": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "base": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    "head": "cccccccccccccccccccccccccccccccccccccccc",
    "state": "open",
    "draft": true,
    "issue_state": "open",
    "same_issue": true,
    "scope": "node",
    "members": [42],
    "member_states": {"42": "open"}
  }
}
```

Run `scripts/online-runtime.py handoff` with the two objects. An exact matching
open draft with compatible evidence yields a routing hint: `resume-review`
for passed tests, `resume-tests` when failed, unknown or not run. Stale
workflow/base/head, mismatched issue or PR, non-draft or closed PR/issue, changed scope or changed ordered membership,
or any unknown/closed member blocks
the handoff. Do not rebase/reopen/modify someone else's branch to satisfy the
helper. Reconcile stale state in canonical IDD. An opaque evidence identifier
must be resolved and checked by the recipient, not trusted because it is in
the JSON. The helper never claims verified, creates a PR or sends a request.
After the handoff, run `idd-verify --pr N` using the
[external-agent delegation contract](external-agent-delegation.md) and real
reviewer seats, if actually available; otherwise retain the process gap.
