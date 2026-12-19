## ADDED Requirements

### Requirement: No section of a spec is lost in the archive

Spectra's archive writes only `## Purpose` and `## Requirements` into a main spec and drops any other `##` section of the delta without saying so. Two subcommands SHALL guard against that; headings inside code fences are not headings.

`spec-change.py delta-check --cwd <dir> --change <name>` SHALL read the deltas of the open change and report each `##` section whose title is not `Purpose`, `Requirements` or one of the four operations (`ADDED`, `MODIFIED`, `REMOVED`, `RENAMED` followed by `Requirements`), with the file and what to do: put the text under `## Purpose` as a `###` section, or under its requirement. It SHALL also run `spectra validate <name>` and report a failure of it. It SHALL print one JSON line with `status` `ok` (exit 0), `fix` with a list (exit 1) or `error` (exit 2: the change is not in the working tree, a delta cannot be read, or no Spectra command), and SHALL change nothing. The contract SHALL run it after the unpark and before `spectra-apply`, and again before `spectra archive`; on `fix` the wrapper corrects its own delta and runs it again, without stopping to ask.

`spec-change.py archive-settle --cwd <dir> --change <name> --issue <N>` SHALL run after the archive is confirmed and before it is committed. For every delta of the archived change it SHALL compare the main spec with the delta and with the main spec at HEAD, and SHALL answer `mismatch` (exit 1, one line for each item) when a `##` section of either is absent from the main spec, or a requirement under `ADDED` or `MODIFIED` is absent, or one under `REMOVED` is still there. On `mismatch` it SHALL write nothing, and the wrapper SHALL stop without committing. It SHALL answer `error` (exit 2) when the change is not archived in the working tree or a file cannot be read, and `ok` (exit 0) otherwise.

#### Scenario: a fixture shared by every Example

- **GIVEN** a delta for a new capability with `## Purpose`, `## Fixture` and `## ADDED Requirements`
- **WHEN** the wrapper reaches apply
- **THEN** `delta-check` names `## Fixture`, the wrapper moves it under `## Purpose` as `### Fixture`, and the main spec holds it after the archive

##### Example: sections of a delta that an archive drops

| delta | `delta-check` |
| --- | --- |
| `## Purpose` with a `###` section, `## ADDED Requirements` | `ok` |
| the same and `## Fixture` | `fix`, names the file, `Fixture` and `### Fixture` |
| `## Not a heading` inside a code fence | `ok` |
| `## Fixture`, and the main spec already has a section of that name | `fix` |
| `spectra validate` fails | `fix`, with its output |
| no open change of that name | `error` |

##### Example: what the main specs hold after the archive

| delta | main spec after the archive | `archive-settle` |
| --- | --- | --- |
| adds `Beta` | has `Beta` | `ok` |
| has `## Fixture` | without it | `mismatch`, names `Fixture` |
| adds `Beta`; the main spec at HEAD has `## Notes` | without `## Notes` | `mismatch`, names `Notes` |
| modifies `Beta` | without `Beta` | `mismatch` |
| removes `Alpha` | still has `Alpha` | `mismatch` |
| the change is not under `changes/archive/` | any | `error` |
