## MODIFIED Requirements

### Requirement: Spawn manifest file SHALL exist at a fixed path with a versioned schema

When the chain of an `/idd-all` run is on, `chain-queue.py start` MUST make a JSON file at `.claude/.idd/state/chain-spawned-issues.json` (relative to the target repo root) with this top-level shape:

```json
{
  "schema_version": 2,
  "session_id": "<run_id of the root>",
  "root_issues": [<integer>, ...],
  "traversal": "dfs",
  "in_flight": <integer or null>,
  "spawned": []
}
```

The `schema_version` field MUST be `2` for the v2 contract. Future schema breaking changes MUST increment this integer; sub-skills reading the file MUST refuse to write entries when `schema_version` does not match the value they were built against (`EXPECTED_SCHEMA_VERSION=2` for the v2 cohort).

The `session_id` field MUST be the `run_id` of the run of the root, which `close-stage.py init` made; sub-skills MUST NOT modify `session_id` after initialization. `chain-queue.py` MUST refuse a manifest whose `root_issues` or `session_id` is not that of the chain it works on, and `chain-queue.py start` MUST NOT overwrite the manifest of a chain of another root that has not ended (capability `idd-all-chain`, requirement "A chain belongs to one run").

The `root_issues` field MUST be an array with exactly one element: the issue `/idd-all` was started on. The v1 singular `root_issue: <integer>` field is removed in v2.

The `traversal` field MUST be `"dfs"`.

The `in_flight` field MUST be the issue the chain runs now, and `null` while it runs none: from `chain-queue.py start` until the first issue after the root, and between two issues. `chain-queue.py next` sets it, also when it gives the same issue again, and `record` clears it.

The file MUST be deleted when the chain has ended, and by the clean-up of its root: an issue filed later does not join. With the chain off there MUST be no file.

The `spawned` field MUST be an array of spawn entries (initially empty).

The v1 schema (with singular `root_issue: <integer>` field, no `traversal` field, and spawn entries lacking `root_id`) is no longer supported. Manifests written with `schema_version=1` SHALL cause the helper script and `chain-queue.py` to refuse to operate (fail-fast with a clear migration hint pointing to v2 documentation).

#### Scenario: a run with a chain makes the manifest

- **WHEN** `/idd-all #28` starts and its chain is on
- **THEN** before any sub-skill runs, the manifest exists with `schema_version=2`, the `run_id` of the run of #28 as `session_id`, `root_issues=[28]`, `traversal="dfs"`, `in_flight=null` and `spawned=[]`
- **AND** the singular `root_issue` field is absent (v1 field removed)

#### Scenario: a run without a chain makes none

- **WHEN** `/idd-all #28 --no-chain` starts
- **THEN** there is no manifest, and the sub-skills file their issues as outside a chain

#### Scenario: v1 manifest on disk causes fail-fast

- **GIVEN** an existing v1 manifest at `.claude/.idd/state/chain-spawned-issues.json` with `schema_version=1` and singular `root_issue` field
- **WHEN** the chain or any sub-skill attempts to read or append to the manifest
- **THEN** the operation fails with exit status indicating schema mismatch
- **AND** the error output contains the expected schema_version (`2`) and the actual schema_version observed (`1`)
- **AND** the error output suggests deleting or migrating the v1 manifest before re-running the chain

### Requirement: Each spawned issue SHALL produce one append-only entry in the manifest

When any of the four sub-skills (`idd-implement` / `idd-verify` / `idd-plan` / `idd-diagnose`) files a follow-up issue during chain context, the sub-skill MUST append exactly one entry to the manifest's `spawned` array. The entry MUST include all required fields:

```json
{
  "issue_number": <integer>,
  "spawned_by": "<sub-skill name>",
  "spawn_step": "<step identifier per sub-skill>",
  "spawn_kind": "<one of: sister-bug | follow-up-finding | tangential | sister-concern | upstream-tracking>",
  "same_file_as_root": <boolean>,
  "same_skill_as_root": <boolean>,
  "root_id": <integer>,
  "filed_at": "<ISO-8601 timestamp>",
  "title": "<spawned issue title>"
}
```

Required field semantics:

- `issue_number`: GitHub issue number of the spawned issue (must be `> 0`).
- `spawned_by`: One of `"idd-implement"`, `"idd-verify"`, `"idd-plan"`, `"idd-diagnose"`.
- `spawn_step`: A human-readable identifier matching the sub-skill's spawn step (e.g. `"Step 5.7 sister bug sweep"`, `"Phase 4 follow-up findings triage"`).
- `spawn_kind`: One of the five enumerated values; sub-skills MUST classify their spawn type.
- `same_file_as_root`: True only if the spawn references the same source files as the root. It is recorded for the reader and does not decide whether the issue joins.
- `same_skill_as_root`: True only if the spawn references the same skill / module as the root; recorded for the reader, as above.
- `root_id`: The integer issue number of the root, the one value of `root_issues`. This field is new in v2.
- `filed_at`: ISO-8601 UTC timestamp of when the GitHub issue was created.
- `title`: The spawned issue's title (raw, no formatting).

Entries MUST be append-only — sub-skills MUST NOT modify or remove existing entries.

A sub-skill SHALL pass the number of the issue it works on. `scripts/manifest-append.sh` SHALL record an entry of the issue in flight under the root, and SHALL exit 2 for a number that is neither the root nor the issue in flight. Nothing is read from the environment: a variable does not live from one Bash call to the next.

#### Scenario: an issue the chain runs files another one

- **GIVEN** the manifest has `root_issues=[28]` and `in_flight=34`
- **AND** `idd-implement` Step 5.7 while it works on #34 files the sister bug #41
- **WHEN** it appends the entry for #41 with #34 as the ninth argument
- **THEN** the entry has `root_id=28`

#### Scenario: spawn entry under single-root chain has root_id equal to the lone root

- **GIVEN** the manifest has `root_issues=[28]`
- **AND** `idd-verify` Phase 4 spawns follow-up issue #41 while processing root #28
- **WHEN** Phase 4 appends the manifest entry for #41
- **THEN** the entry has `root_id=28`

### Requirement: All four sub-skills SHALL conformantly write the manifest under chain context

The four spawning sub-skills (`idd-implement`, `idd-verify`, `idd-plan`, `idd-diagnose`) MUST detect chain context (presence of the manifest file at the fixed path AND `schema_version=2`) and MUST append a manifest entry whenever they file a follow-up issue. Sub-skills MUST NOT silently skip the manifest write.

When chain context is NOT detected (manifest file absent), sub-skills MUST behave identically to their pre-chain baseline — no manifest write attempted, existing audit-trail comments unchanged.

When the manifest file exists but `schema_version` is not `2` (for example a stale v1 manifest on disk), sub-skills MUST fail-fast with exit status indicating schema mismatch (sub-skills MUST NOT silently fall back to v1 write semantics, MUST NOT silently skip the write, and MUST NOT overwrite the file with a v2 shape).

The helper script `manifest-append.sh` SHALL accept exactly nine positional arguments. The ninth argument is `root_id` (integer `> 0`), added in v2. Sub-skills invoking `manifest-append.sh` with fewer than nine arguments SHALL cause the helper to exit with status 2 (usage error).

#### Scenario: sub-skill outside chain context skips manifest write

- **GIVEN** the manifest file does not exist at `.claude/.idd/state/chain-spawned-issues.json`
- **WHEN** `idd-implement` Step 5.7 files a sister bug
- **THEN** Step 5.7 emits its existing audit trail comment (Sister Bugs Filed section)
- **AND** does NOT attempt to write a manifest entry (no error, baseline behavior preserved)

#### Scenario: sub-skill in v2 chain context writes both manifest and audit trail with nine arguments

- **GIVEN** the manifest file exists with `schema_version=2`
- **WHEN** `idd-verify` Phase 4 follow-up triage files issue #41 while working on #44, the root
- **THEN** the sub-skill invokes `manifest-append.sh` with nine positional arguments including `44` as the ninth
- **AND** the manifest gains a new entry for #41 with `root_id=44`
- **AND** the existing audit trail comment is also posted (both writes succeed)

#### Scenario: helper rejects eight-argument invocation under v2

- **GIVEN** the manifest exists with `schema_version=2`
- **WHEN** a caller invokes `manifest-append.sh` with only eight positional arguments (omitting `root_id`)
- **THEN** the helper exits with status 2
- **AND** the helper's stderr indicates the usage error and lists the expected nine arguments

#### Scenario: helper rejects v1 manifest on disk under v2 helper

- **GIVEN** a stale v1 manifest exists with `schema_version=1`
- **WHEN** any sub-skill invokes `manifest-append.sh` with nine arguments
- **THEN** the helper exits with status 1 (schema mismatch)
- **AND** the helper's stderr lists expected version `2` and actual version `1`

### Requirement: Only the four spawning skills write the manifest

The values of `spawned_by` (`idd-implement`, `idd-verify`, `idd-plan`, `idd-diagnose`) and of `spawn_kind` (`sister-bug`, `follow-up-finding`, `tangential`, `sister-concern`, `upstream-tracking`) are closed lists; no value SHALL be added to either by similarity. `scripts/manifest-append.sh` SHALL exit 2 for any other value before it reads the manifest. `idd-all` Phase 4 files the follow-up issues of a verify report and passes `idd-verify`. Every other skill that calls the script SHALL pass its own name as `spawned_by`. None SHALL hide the script's exit code 2.

`idd-close` SHALL NOT call `scripts/manifest-append.sh`. The follow-up issues its Step 3.6 files for a Diagnosis's residue are opened when an issue is closed; the issues of a chain are closed after the merge, when the branch they were solved on is gone.

#### Scenario: a residue follow-up is filed at close

- **WHEN** `idd-close` Step 3.6 files a follow-up issue for a residue
- **THEN** the manifest is not written and no command's exit code is discarded

##### Example: who may write the manifest

| `spawned-by` | `spawn-kind` | manifest file | exit status |
| --- | --- | --- | --- |
| `idd-close` | `residue-followup` | absent | 2, with `invalid spawned-by: 'idd-close'` |
| `idd-implement` | `residue-followup` | absent | 2, with `invalid spawn-kind: 'residue-followup'` |
| each of the four skills | `sister-bug` | absent | 0 |
| `idd-implement` | each of the five kinds | absent | 0 |
