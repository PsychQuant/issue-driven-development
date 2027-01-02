# Spawn Manifest Contract

> Canonical contract for `.claude/.idd/state/chain-spawned-issues.json` — the cross-skill manifest written by 4 spawning sub-skills (and by `/idd-all` Phase 4, as `idd-verify`, for the follow-up issues of a verify report) and read by the chain of `/idd-all` (`scripts/chain-queue.py`, #457).

**Source**: `add-idd-all-chain-skill` Spectra change (capability `idd-spawn-manifest`).

## File location

```
<repo-root>/.claude/.idd/state/chain-spawned-issues.json
```

The file lives **inside the target repo's git tree** under the `.claude/.idd/state/` namespace (per IDD v2.35.0+ namespace migration). The file is made by `chain-queue.py start` (`/idd-all` Step 0.7) when the chain of the run is on, and deleted when the chain is done. Sub-skills MUST NOT create it — if it doesn't exist, sub-skills are NOT in chain context and skip manifest writes.

## Schema (v2)

```json
{
  "schema_version": 2,
  "session_id": "<run_id of the root>",
  "root_issues": [<integer>, ...],
  "traversal": "dfs",
  "in_flight": <integer or null>,
  "spawned": [
    {
      "issue_number": <integer>,
      "spawned_by": "<sub-skill name>",
      "spawn_step": "<step identifier>",
      "spawn_kind": "<enum>",
      "same_file_as_root": <boolean>,
      "same_skill_as_root": <boolean>,
      "root_id": <integer>,
      "filed_at": "<ISO-8601 UTC>",
      "title": "<string>"
    }
  ]
}
```

### Top-level fields

| Field | Type | Description |
|-------|------|-------------|
| `schema_version` | integer | Always `2` for the v2 contract. Future schema breaking changes increment this. Sub-skills MUST refuse to write when this doesn't match the version they were built against (`EXPECTED_SCHEMA_VERSION=2` in the v2 cohort). |
| `session_id` | string (hex) | The `run_id` of the run of the root, written by `chain-queue.py start`. Sub-skills MUST NOT modify it. `chain-queue.py` refuses a manifest whose `session_id` or `root_issues` is not that of its chain, and `start` does not overwrite the manifest of another chain that has not ended. |
| `root_issues` | array of integer (>0) | One element: the issue `/idd-all` was started on. It stays an array because the v2 schema has one. |
| `traversal` | string | Always `"dfs"`: what an issue files runs before the issues that waited already. |
| `in_flight` | integer (>0) or `null` | The issue the chain runs now. `null` while none does: from `start` until the first issue after the root begins, and between two issues. Written by `chain-queue.py` (`next` sets it, `record` clears it). |
| `spawned` | array | Append-only list of spawn entries. Initially empty. |

### Spawn entry fields

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `issue_number` | integer (>0) | yes | GitHub issue number of the spawned issue. |
| `spawned_by` | enum string | yes | One of: `"idd-implement"`, `"idd-verify"`, `"idd-plan"`, `"idd-diagnose"`. |
| `spawn_step` | string | yes | Human-readable step identifier matching the sub-skill's spawn step. Examples: `"Step 5.7 sister bug sweep"`, `"Phase 4 follow-up findings triage"`, `"Step 2.5 tangential observations"`, `"Step 3.6 sister concern surfacing"`. |
| `spawn_kind` | enum string | yes | One of: `"sister-bug"` / `"follow-up-finding"` / `"tangential"` / `"sister-concern"` / `"upstream-tracking"`. Determines chain eligibility. |
| `same_file_as_root` | boolean | yes | True only if the spawn references the same source files as the root. Recorded for the reader; it does not decide whether the issue joins (#457). |
| `same_skill_as_root` | boolean | yes | True only if the spawn references the same skill / module as the root. Recorded for the reader, as above. |
| `root_id` | integer (>0) | yes | The root, `root_issues[0]`. A sub-skill passes the number of the issue it works on: the root itself, or the issue `in_flight`, which `manifest-append.sh` records under the root. Any other number is refused (exit 2). |
| `filed_at` | ISO-8601 string | yes | UTC timestamp of `gh issue create` completion. Format: `2026-05-08T03:14:22Z`. |
| `title` | string | yes | Spawned issue title (raw, no formatting). |

## Spawn kind taxonomy

| Kind | Sub-skill source | Joins the chain |
|------|------------------|------------------------|
| `sister-bug` | `idd-implement` Step 5.7 | yes |
| `follow-up-finding` | `idd-verify` Phase 4 | yes |
| `tangential` | `idd-plan` Step 2.5 | yes |
| `sister-concern` | `idd-diagnose` Step 3.6 | yes |
| `upstream-tracking` | `idd-diagnose` Step 3.6 (cross-cutting variant) | no |

The two lists above are closed: `spawned_by` has only these four skills and `spawn_kind` only these five kinds, and no further value is to be added by similarity. `scripts/manifest-append.sh` exits 2 for any other value, before it reads the manifest. A caller SHALL NOT hide that exit code (`2>/dev/null || true`): "no manifest" is already exit 0, so nothing needs to be swallowed for the silent skip.

`idd-close` does not write the manifest (#539). The follow-up issues its Step 3.6 files for a Diagnosis's residue are opened when an issue is closed, and `/idd-all` closes the issues of a chain after the merge: the branch they would be solved on is gone by then.

## Which entries join

Every entry joins whose `spawn_kind` is not `upstream-tracking`, within 10 issues and 3 levels (`references/chain-flow.md`). `chain-queue.py record` reads the entries that were added while the issue ran. Entries that do not join stay filed, and the report of the run lists them.

## Atomic write contract

Sub-skills MUST update the manifest using the read-modify-write pattern via atomic file replacement:

1. Acquire (or skip — single-process, sequential within chain context)
2. Read current manifest content
3. Validate `schema_version` matches expected (v2)
4. Parse JSON, append entry to `spawned` array
5. Write updated content to a temp file in the same directory (e.g. `chain-spawned-issues.json.tmp.<pid>`)
6. Atomically rename the temp file over the original (`mv` / `os.rename`)

Sub-skills MUST NOT use direct in-place writes (`>` redirection or simple file overwrites) that risk truncation on interrupt.

## Chain context detection

Sub-skills detect chain context with this rule:

```bash
MANIFEST="$REPO_ROOT/.claude/.idd/state/chain-spawned-issues.json"
if [ -f "$MANIFEST" ]; then
  # Verify schema version (v2 cohort)
  schema=$(jq -r '.schema_version // empty' "$MANIFEST")
  if [ "$schema" = "2" ]; then
    # Chain context active — write manifest entry alongside existing audit trail
    IN_CHAIN=true
  fi
fi
```

When chain context is NOT detected, sub-skills behave identically to baseline (existing audit trail, no manifest interaction).

## Backward compatibility

The manifest is **additive** — sub-skill audit trails (Sister Bugs Filed / Tangential Observations / Sister Concerns Filed / Closing Follow-ups Filed) remain unchanged. Manifest entries are a **supplement** for the chain, not a replacement.

## Example

`/idd-all #28`: #28 filed #34, and #34, which the chain runs now, filed #41:

```json
{
  "schema_version": 2,
  "session_id": "a3f1c29be07d5846",
  "root_issues": [28],
  "traversal": "dfs",
  "in_flight": 34,
  "spawned": [
    {
      "issue_number": 34,
      "spawned_by": "idd-implement",
      "spawn_step": "Step 5.7 sister bug sweep",
      "spawn_kind": "sister-bug",
      "same_file_as_root": false,
      "same_skill_as_root": true,
      "root_id": 28,
      "filed_at": "2026-05-08T03:14:22Z",
      "title": "refactor: 抽出 generic plugin-presence detector helper"
    },
    {
      "issue_number": 41,
      "spawned_by": "idd-verify",
      "spawn_step": "idd-all Phase 4 follow-up",
      "spawn_kind": "follow-up-finding",
      "same_file_as_root": false,
      "same_skill_as_root": false,
      "root_id": 28,
      "filed_at": "2026-05-08T04:21:08Z",
      "title": "docs: explicit document plugin-presence trust model"
    }
  ]
}
```

## Related

- `references/chain-flow.md` — what the chain of `/idd-all` does with the entries
- `openspec/specs/idd-spawn-manifest/spec.md` — frozen spec contract (after archive)
