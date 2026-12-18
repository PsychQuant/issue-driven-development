## ADDED Requirements

### Requirement: In a marketplace host only the plugins the issue touched are candidates

`scripts/marketplace-members.py scan` SHALL accept `--issue N`, and `idd-close` Step 6.5 SHALL pass the number of the issue being closed. In a marketplace host the command SHALL narrow the candidates to the plugins whose source directory holds a file changed by the commits that cite `#N`. A changed file is inside a source directory when its path is that directory or below it; a path that only begins with the directory's name is not inside it. When those commits changed `.claude-plugin/marketplace.json` itself, every candidate SHALL be kept.

Narrowing removes a sync offer without asking, so it SHALL happen only when all six of these hold. The list is closed; when any of them does not hold, the candidates SHALL be the ones the command prints without `--issue`, and a case SHALL NOT be narrowed by its likeness to one of these:

1. `N` is a number.
2. The `marketplace.json` that lists the candidates is the repository's own (`<root>/.claude-plugin/marketplace.json`), and every candidate is a path entry.
3. `<root>` is the top of a git working tree.
4. `git log --grep="#N"` runs and finds at least one commit.
5. Those commits changed at least one file.
6. When no candidate was touched: every entry of that `marketplace.json` is accounted for, which means that none was left not judged and every path entry is a directory in the repository.

Every changed path of every commit SHALL be read: a file that a commit moved counts at its old and its new path, and a merge commit counts with what it changed against its first parent.

When the conditions hold and no plugin was touched, the command SHALL print the verdict `untouched`, no `candidate` row, the `detected` row `no plugin touched (skipped)`, and a `note` row that gives the number of commits read and their short hashes. When some plugins were touched and others were not, it SHALL print the verdict `member`, the touched plugins as candidates in their usual order, and a `note` row that names them and the number of plugins listed.

The wrapper half of the detection is not changed: a host with a release wrapper in `bin/` is `mcp` or `cli` when no plugin was touched.

#### Scenario: an issue that changed only a CLI is closed in a marketplace host

- **WHEN** the repository holds its own `marketplace.json` and two plugins, and the commits citing the issue changed only files outside both plugins
- **THEN** no sync is offered, and the audit reads `no plugin touched (skipped)` with the commits that were read

#### Scenario: no commit cites the issue

- **WHEN** `git log --grep` finds no commit for the issue
- **THEN** the distribution type is `plugin` and the sync is offered, as without `--issue`

##### Example: a host whose issue touched no plugin

- **GIVEN** a host with the plugins `alpha` and `beta`, two commits citing `#31` that changed `cli/main.swift`, `tests/cli-test.sh` and `tests/baseline.txt`, and one commit citing `#75` that changed `plugins/alphabet/notes.md` and `plugins/alpha.md`
- **WHEN** the scan runs with `--issue 31` and with `--issue 75`
- **THEN** the verdict is `untouched`, there is no candidate, the `detected` row is `no plugin touched (skipped)`
- **AND** the `note` row is `**Commits read**: the 2 commits citing #31 (<short hashes>) changed no plugin source directory and not .claude-plugin/marketplace.json`, with `the 1 commit` for `#75`

##### Example: a host whose issue touched some plugins

| commits citing the issue changed | candidates | note |
| --- | --- | --- |
| `plugins/alpha/skills/trick.md`, `README.md` | `alpha` | `**Plugins touched by the commits citing #42**: alpha (of 2 in this marketplace)` |
| `plugins/alpha/a.md`, `plugins/beta/b.md` | `alpha`, `beta` | none |
| `.claude-plugin/marketplace.json` only | `alpha`, `beta` | none |

- **GIVEN** the host above and a commit as in the row
- **WHEN** the scan runs with that issue's number
- **THEN** the verdict is `member`, and the candidates and the note are those of the row

##### Example: no positive evidence keeps the answer

- **GIVEN** the host above
- **WHEN** the scan runs without `--issue`, with an issue no commit cites, with an issue whose only commit changed no file, with an empty number, and with `31 --all` as the number
- **THEN** each time the verdict is `member` with both plugins and no note
- **AND** a host directory that is not a git repository, a host that is a directory inside a larger working tree, a repository whose marketplace is above it, and a repository listed by a `github` entry keep their plugin when the commits citing the issue changed only other files
- **AND** a plugin at the root of the host (`"./"`) is touched by any changed file
- **AND** a host with one untouched plugin and one `npm` entry keeps its plugin, with the one `note` row about the entry that was not judged
- **AND** a host with one untouched plugin and a path entry that names no directory keeps its plugin, and is narrowed as usual when the plugin was touched

##### Example: every changed path of every commit is read

- **GIVEN** the host above, a commit citing `#208` that moved `plugins/alpha/a.md` to `docs-a.md`, and for `#529` a merge commit that brought a change of `plugins/beta/c.md` made by a commit that does not cite the issue, followed by a commit that cites it and changed only `README.md`
- **WHEN** the scan runs with `--issue 208` and with `--issue 529`
- **THEN** the verdict is `member` both times, with `alpha` as the only candidate for 208 and `beta` as the only candidate for 529

## MODIFIED Requirements

### Requirement: The scan prints one verdict and its candidates

The command SHALL print exactly one `verdict` row, first: `untouched` when the candidates of a marketplace host were narrowed to none, `member` when there is at least one candidate, `undetermined` when there is none and at least one entry was not judged, `none` otherwise. It SHALL print one `candidate` row for each member, with the plugins whose directory is an ancestor of `--cwd` first, deepest first, then in manifest order.

#### Scenario: several plugins in one repository

- **WHEN** the repository lists three plugins by path and the working directory is inside the second
- **THEN** the verdict is `member` and the second plugin is the first candidate

##### Example: the verdict and the order of candidates

- **GIVEN** a repository that lists `alpha`, `beta` and `beta-extra` by path, a repository with no marketplace, and one whose only marketplace entry is an `npm` source
- **WHEN** the scan runs, for the first from inside `plugins/beta`
- **THEN** each output has exactly one `verdict` row and it is the first row: `member`, `none`, `undetermined`
- **AND** the candidates of the first are `beta`, `alpha`, `beta-extra`
- **AND** a marketplace host whose commits citing the issue touched no plugin has the one verdict row `untouched`

### Requirement: The audit line says when detection did not judge

When Step 6.5 finds nothing to sync, the `- **Detected**:` line of the `### Distribution Sync` audit SHALL be one of these texts and no other:

| text | when |
| --- | --- |
| `not a distribution repo (skipped)` | the scan judged every entry it found, none is this repository, and there is no wrapper in `bin/` |
| `no plugin touched (skipped)` | a marketplace host whose commits citing the issue touched no plugin, and there is no wrapper in `bin/` |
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
