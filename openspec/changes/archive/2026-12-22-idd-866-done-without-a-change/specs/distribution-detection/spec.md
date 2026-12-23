## MODIFIED Requirements

### Requirement: The audit line says when detection did not judge

When Step 6.5 finds nothing to sync, the `- **Detected**:` line of the `### Distribution Sync` audit SHALL be one of these texts and no other:

| text | when |
| --- | --- |
| `not a distribution repo (skipped)` | the scan judged every entry it found, none is this repository, and there is no wrapper in `bin/` |
| `no plugin touched (skipped)` | a marketplace host whose commits citing the issue touched no plugin, and there is no wrapper in `bin/` |
| `no change in the repository (skipped)` | a plugin or a wrapper was detected, and `scripts/no-repo-change.py` answers that the issue was done without a change in the repository (capability `idd-close-routing-outcome`) |
| `not determined: N marketplace entry/entries could not be judged (skipped)` | no entry is this repository and at least one entry was not judged |
| `not determined: the marketplace check gave no answer (skipped)` | the scan did not run, or printed no `detected` row |
| `not determined: a marketplace lists this repository but the plugin name could not be read (skipped)` | a candidate came back without a name |

The audit SHALL NOT read `not a distribution repo` when the scan did not judge. Every `### Distribution Sync` block the step writes (nothing to sync, prompt switched off, held for remote CI, after the prompt) SHALL carry the `note` rows of the scan as bullets: `- **Marketplace entries not judged**:` with each entry and its reason whenever an entry was not judged, `- **Commits read**:` when a host's plugins were untouched, and `- **Plugins touched by the commits citing #N**:` when a host's candidates were narrowed.

#### Scenario: the only entry is an npm source

- **WHEN** the marketplace above the repository lists one plugin by an `npm` source
- **THEN** no sync is offered, and the audit reads `not determined: 1 marketplace entry could not be judged (skipped)` with the entry named

##### Example: the audit line of idd-close Step 6.5

- **GIVEN** the Step 6.5 detection block of `idd-close` as written, a stand-in for `gh` that keeps the patched comment, and the fixture repositories of the Examples above
- **WHEN** the block runs in bash, in `/bin/bash` 3.2 and in zsh
- **THEN** a `git-subdir` member gives `plugin` with the entry's name and writes no audit before the prompt
- **AND** with `IDD_DISTRIBUTION_SYNC_PROMPT=false` the audit has `- **Detected**: plugin` and the bullet for the other, unjudged entry
- **AND** an `npm`-only marketplace gives `n/a` with `not determined: 1 marketplace entry could not be judged (skipped)`, the bullet between the Detected line and the At line, and no `not a distribution repo`
- **AND** a repository without a marketplace gives `not a distribution repo (skipped)` and no bullet
- **AND** a plugin root without the script gives `not determined: the marketplace check gave no answer (skipped)`
- **AND** a `github` member with an MCP wrapper gives `plugin+mcp`, and a host with three plugins gives `plugin` with the first candidate as the name

##### Example: the audit of a host close

- **GIVEN** the same block and the host of the Examples above
- **WHEN** it runs with the issue number 31, 42, 64 (from inside `plugins/beta`) and 97
- **THEN** 31 gives `n/a` with `- **Detected**: no plugin touched (skipped)` and the `- **Commits read**:` bullet, and no `not a distribution repo`
- **AND** 42 gives `plugin` with the name `alpha`, 64 gives `plugin` with the name `beta`, and 97, which no commit cites, gives `plugin` with the name `alpha`
- **AND** a host with a wrapper in `bin/` and an untouched plugin gives `cli`, and with the prompt switched off its audit has `- **Detected**: cli` and the `- **Commits read**:` bullet
- **AND** the same host with an `npm` entry besides gives `plugin+cli` with the plugin's name, and its audit has the `- **Marketplace entries not judged**:` bullet and no `Commits read`

##### Example: the audit of an issue that left no change

- **GIVEN** the same block, a host with plugins, and a `no-repo-change.py` that answers `none` for issue 97
- **WHEN** the block runs with the issue number 97
- **THEN** the type is `n/a`, nothing is asked, and the audit has `- **Detected**: no change in the repository (skipped)`
