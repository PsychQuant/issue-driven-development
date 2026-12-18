## ADDED Requirements

### Requirement: Only the four spawning skills write the manifest

The values of `spawned_by` (`idd-implement`, `idd-verify`, `idd-plan`, `idd-diagnose`) and of `spawn_kind` (`sister-bug`, `follow-up-finding`, `tangential`, `sister-concern`, `upstream-tracking`) are closed lists; no value SHALL be added to either by similarity. `scripts/manifest-append.sh` SHALL exit 2 for any other value before it reads the manifest. A skill that calls the script SHALL pass its own name as `spawned_by` and SHALL NOT hide the script's exit code 2.

`idd-close` SHALL NOT call `scripts/manifest-append.sh`. The follow-up issues its Step 3.6 files for a Diagnosis's residue are opened when an issue is closed; a chain stops at verified and does not close, so no chain run is left to read such an entry.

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
