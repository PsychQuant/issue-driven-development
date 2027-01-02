# distribution-detection Specification

## Purpose

How `idd-close` Step 6.5 decides whether the repository being closed ships through a plugin marketplace, under which plugin name, and what its audit says when there is nothing to sync.

## Requirements

### Requirement: Marketplace membership is judged from path and repository sources

`idd-close` Step 6.5 SHALL decide whether the repository being closed is a plugin of a marketplace with `scripts/distribution-sync.py detect`, which runs `scripts/marketplace-members.py scan --repo-root <root> [--cwd <dir>]`. The scan is the only implementation of that decision: `scripts/distribution-sync.py` and `scripts/lib/resolve-plugin-candidates.sh` SHALL call it, and neither they nor the skill nor `references/distribution-detection.md` SHALL carry a filter of their own over `marketplace.json`.

The command SHALL read each `.claude-plugin/marketplace.json` from the repository root up to `$HOME` (or `/`), and SHALL stop at the first one that lists the repository. It SHALL NOT look for a `marketplace.json` anywhere else.

An entry SHALL be judged by its `source`. Only these four forms are judged, and a form outside this list SHALL NOT be judged by its likeness to one of them:

| `source` | a member when |
| --- | --- |
| a string (a directory of the marketplace, read by the two rules below) | the directory is the repository root or lies inside it |
| `{"source": "github", "repo": R}` with `R` an `OWNER/REPO` on github.com | `R` is the repository that `origin` names |
| `{"source": "url", "url": U}` with `U` a git URL | `U` is the repository that `origin` names |
| `{"source": "git-subdir", "url": U}` with `U` a git URL or the `OWNER/REPO` shorthand | `U` is the repository that `origin` names |

A string SHALL be read by these two rules, which are Claude Code's, and by no third:

1. A bare name (a string with no `/` that is not `.` or `..`) is read under `metadata.pluginRoot` when the marketplace sets one.
2. Every other string is a path from the marketplace root. So is a bare name when the marketplace sets no `pluginRoot`, and a bare name that is no directory under `pluginRoot`.

A string that names an existing directory outside the repository is judged and is not a member.

Two repositories are the same when host and `OWNER/REPO` are equal, letter case and a trailing `.git` aside. The name of a member is the `name` of its entry. An object entry that names another repository is judged and is not a member.

Every other entry is not judged: the source types `npm`, `archive` and `command`; any other or missing type; a `repo` or `url` that cannot be read as a repository; every repository entry when the `origin` of the repository cannot be read; a `source` that is neither a string nor an object; a string that names no existing directory by either rule, and an empty string; a bare name when `metadata.pluginRoot` is set but is not a relative path that stays inside the marketplace, or when `metadata` is not an object; an entry that is not an object; a member with no name or with a control character in its name; and a `marketplace.json` that is not valid JSON, cannot be read, or whose `plugins` is not a list. The command SHALL print one `unjudged` row for each, with the reason, and SHALL NOT print a URL.

#### Scenario: a plugin published by a git-subdir entry is closed

- **WHEN** the repository being closed is listed by a `git-subdir` entry whose `url` is the repository's origin, in a `marketplace.json` above its root
- **THEN** the distribution type is `plugin`, the plugin name is the entry's `name`, and the sync is offered

##### Example: path sources

- **GIVEN** a repository with its own `marketplace.json` listing `./plugins/alpha`, `./plugins/beta`, `./plugins/beta-extra` and a directory that does not exist
- **WHEN** the scan runs from the root, from `plugins/beta` and from `plugins/beta-extra`
- **THEN** the verdict is `member`, the candidates are the three existing plugins in manifest order, and the plugin that holds the working directory comes first
- **AND** the entry whose directory does not exist has an `unjudged` row with the reason `its path names no directory in the marketplace`
- **AND** a repository below a marketplace directory that lists it as `./tool` is a member under that entry's name only
- **AND** a repository with no `marketplace.json` up to `$HOME` gets the verdict `none`

##### Example: bare names under pluginRoot

- **GIVEN** a repository whose own `marketplace.json` sets `"metadata": {"pluginRoot": "./plugins"}` and lists `formatter` (a directory under `plugins/`), `./plugins/linter`, `./tools/extra` and `legacy` (a directory at the root only)
- **WHEN** the scan runs
- **THEN** the verdict is `member`, the four are candidates in manifest order, and there is no `unjudged` row
- **AND** with `"pluginRoot": "plugins"` and `formatter` as the only entry, the verdict is `member`
- **AND** when a directory of the same name exists at the root and under `pluginRoot`, a commit that changed only the one at the root did not touch the plugin, and a commit that changed the one under `pluginRoot` did
- **AND** without `pluginRoot`, a bare name is read from the marketplace root

##### Example: a path that names no directory

| entry `source` | `metadata` | result |
| --- | --- | --- |
| `formatter`, `./gone`, an empty string; none is a directory | `{"pluginRoot": "./plugins"}` | `undetermined`; the reasons are `its path names no directory in the marketplace` (twice) and `its path is empty`; the `detected` row is `not determined: 3 marketplace entries could not be judged (skipped)` |
| `formatter`, a directory under `plugins/` of the marketplace, outside the repository | `{"pluginRoot": "./plugins"}` | `none`, no `unjudged` row |
| `team/formatter`, a directory only under `plugins/` | `{"pluginRoot": "./plugins"}` | `undetermined`: a source with a `/` is not read under `pluginRoot` |
| `formatter` (a directory at the root and under `plugins/`) beside `./other` | `pluginRoot` is a number, empty, an absolute path, or `../elsewhere`; or `metadata` is a string | `member` with `other` only; `formatter` is not judged: `metadata.pluginRoot is not a directory path inside the marketplace` |

- **GIVEN** a marketplace with the entries and the `metadata` of the row
- **WHEN** the scan runs for a repository in or below it
- **THEN** the result is the one of the row

##### Example: object sources that name this repository

| entry `source` | origin of the repository |
| --- | --- |
| `git-subdir`, `url` a full https URL, beside an entry for another repository | the same URL |
| `github`, `repo` `acme/tool` | `https://github.com/acme/tool.git`; `https://github.com/Acme/Tool`; `git@<host>:acme/tool.git` |
| `url`, `https://github.com/acme/tool` | `https://github.com/acme/tool.git` |
| `url`, `git@<host>:acme/tool.git` | `https://github.com/acme/tool` |
| `url`, on another host | the same URL on that host |
| `git-subdir`, `url` the shorthand `acme/tool` | `https://github.com/acme/tool.git` |
| `git-subdir`, `url` an https URL | `ssh://git@<host>/acme/tool.git` |

In the table `<host>` stands for github.com.

- **GIVEN** a marketplace directory with the entry of the row, and the repository below it with the origin of the row
- **WHEN** the scan runs
- **THEN** the verdict is `member` and the only candidate is the entry's name

##### Example: object sources that name another repository

- **GIVEN** an entry for another repository name, another owner, the same path on another host, or a longer name that begins the same
- **WHEN** the scan runs
- **THEN** the verdict is `none`, there is no `unjudged` row, and the `detected` row is `not a distribution repo (skipped)`

##### Example: entries that are not judged

| entry | reason printed |
| --- | --- |
| type `npm`, `archive`, `command` | `source type <type> names no repository to compare` |
| type `svn` | `source type svn is not a known type` |
| an object without `source`, or with one that is not a word | `source has no type` |
| `github` without `repo`, or with a URL in `repo` | `its repo could not be read as a repository` |
| `url` with the shorthand, a `file://` URL; `git-subdir` with three path parts | `its url could not be read as a repository` |
| a `github` entry, the repository has no origin or a local path as origin | `the origin of this repository could not be read` |
| `source` is a number | `source is neither a path nor an object` |

- **GIVEN** a marketplace directory whose only entry is the one of the row
- **WHEN** the scan runs
- **THEN** the verdict is `undetermined`, there is no candidate, the `unjudged` row gives the entry's name and the reason
- **AND** the `detected` row is `not determined: 1 marketplace entry could not be judged (skipped)` and the `note` row names the entry
- **AND** an entry without a name is listed as `entry <position>`, a URL with a credential in it is not printed, and a member beside an unjudged entry keeps the verdict `member` with the `note` row

##### Example: a marketplace file that cannot be read

- **GIVEN** a `marketplace.json` that is not valid JSON, and one whose `plugins` is an object
- **WHEN** the scan runs
- **THEN** the exit status is 0, the verdict is `undetermined`, and the `unjudged` row is `marketplace.json` with `not valid JSON` or `plugins is not a list`

<!-- @trace
source: idd-781-idd-close-smaller
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/distribution-sync.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
  - plugins/issue-driven-dev/scripts/tests/distribution-sync/test.sh
-->

---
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


<!-- @trace
source: idd-574-host-untouched-plugins
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
-->

---
### Requirement: The audit line says when detection did not judge

When Step 6.5 finds nothing to sync, the `- **Detected**:` line of the `### Distribution Sync` audit, which `scripts/distribution-sync.py` writes, SHALL be one of these texts and no other:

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

- **GIVEN** the two commands of Step 6.5 as `idd-close` writes them (`distribution-sync.py detect` and `distribution-sync.py record`), with their placeholders filled in, a stand-in for `gh` that keeps the patched comment, and the fixture repositories of the Examples above
- **WHEN** they run in bash, in `/bin/bash` 3.2 and in zsh
- **THEN** a `git-subdir` member gives `plugin` with the entry's name and writes no audit before the prompt
- **AND** with `IDD_DISTRIBUTION_SYNC_PROMPT=false` the audit has `- **Detected**: plugin` and the bullet for the other, unjudged entry
- **AND** an `npm`-only marketplace gives `n/a` with `not determined: 1 marketplace entry could not be judged (skipped)`, the bullet between the Detected line and the At line, and no `not a distribution repo`
- **AND** a repository without a marketplace gives `not a distribution repo (skipped)` and no bullet
- **AND** a plugin root without `marketplace-members.py` gives `not determined: the marketplace check gave no answer (skipped)`
- **AND** a `github` member with an MCP wrapper gives `plugin+mcp`, and a host with three plugins gives `plugin` with the first candidate as the name

##### Example: the audit of a host close

- **GIVEN** the same commands and the host of the Examples above
- **WHEN** they run with the issue number 31, 42, 64 (from inside `plugins/beta`) and 97
- **THEN** 31 gives `n/a` with `- **Detected**: no plugin touched (skipped)` and the `- **Commits read**:` bullet, and no `not a distribution repo`
- **AND** 42 gives `plugin` with the name `alpha`, 64 gives `plugin` with the name `beta`, and 97, which no commit cites, gives `plugin` with the name `alpha`
- **AND** a host with a wrapper in `bin/` and an untouched plugin gives `cli`, and with the prompt switched off its audit has `- **Detected**: cli` and the `- **Commits read**:` bullet
- **AND** the same host with an `npm` entry besides gives `plugin+cli` with the plugin's name, and its audit has the `- **Marketplace entries not judged**:` bullet and no `Commits read`

##### Example: the audit of an issue that left no change

- **GIVEN** the same commands, a host with plugins, and a `no-repo-change.py` that answers `none` for issue 97
- **WHEN** they run with the issue number 97
- **THEN** the type is `n/a`, nothing is asked, and the audit has `- **Detected**: no change in the repository (skipped)`

<!-- @trace
source: idd-781-idd-close-smaller
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/distribution-sync.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
  - plugins/issue-driven-dev/scripts/tests/distribution-sync/test.sh
-->

---
### Requirement: In a marketplace host only the plugins the issue touched are candidates

`scripts/marketplace-members.py scan` SHALL accept `--issue N` and, with it, `--github-repo R`; `scripts/distribution-sync.py detect`, which `idd-close` Step 6.5 runs, SHALL pass the number of the issue being closed and the repository the issue lives in. In a marketplace host the command SHALL narrow the candidates to the plugins whose source directory holds a file that the issue's change touched. A changed file is inside a source directory when its path is that directory or below it; a path that only begins with the directory's name is not inside it. When the change touched `.claude-plugin/marketplace.json` itself, every candidate SHALL be kept.

Narrowing removes a sync offer without asking, so it SHALL happen only when all six of these hold. The list is closed; when any of them does not hold, the candidates SHALL be the ones the command prints without `--issue`, and a case SHALL NOT be narrowed by its likeness to one of these:

1. `N` is a number.
2. The `marketplace.json` that lists the candidates is the repository's own (`<root>/.claude-plugin/marketplace.json`), and the directory of every candidate in the repository is known: a path entry, or a `git-subdir` of this repository whose `path` is a directory in it with files that git tracks, whatever `ref` or `sha` it names.
3. `<root>` is the top of a git working tree.
4. The issue's change was found: a merged pull request that declares the issue and whose file list was read whole (only with `--github-repo`), or the commit lookup of `idd-close` Step 1.6 (`git log -E --grep` with the bounded pattern of `scripts/lib/issuerefs.py`, #348) finds at least one commit.
5. What was found changed at least one file.
6. When no candidate was touched: every entry of that `marketplace.json` is accounted for, which means that none was left not judged and every path entry is a directory in the repository.

With `--github-repo R` the command SHALL look up the merged pull requests that declare the issue before it reads the local history: in `R` by the reference `#N` when `origin` of the repository is `R`, and in the repository of `origin` by the full form `R#N` only when `origin` is another repository on github.com. A pull request declares the issue when a line of its body outside a code fence begins with `Refs`, `Closes`, `Fixes` or `Resolves` and holds the reference, and it was created at or after the issue; a pull request that only mentions the issue SHALL NOT be read. The outcomes are these four, and a case SHALL NOT be given one of them by its likeness to another:

| the lookup gave | read |
| --- | --- |
| at least one declaring pull request, and for each the number of files read equals its `changed_files` | the files of those pull requests together with the files of the local commits that cite the number |
| a declaring pull request whose file list was not read whole, or a list of pull requests that was cut and holds a declaring one | nothing is narrowed, and a `note` row says which was not read whole |
| at least one declaring pull request read whole, and `git log` of the local history failed | nothing is narrowed, and a `note` row says that the local history could not be read |
| the list was read whole and no pull request declares the issue | the local commits alone |
| the lookup failed, the list was cut with no declaring pull request in it, or `origin` is not a repository on github.com | the local commits alone |

A local commit cites the number when its message holds `#N` as `scripts/lib/issuerefs.py` defines it: not preceded by one of `[A-Za-z0-9_/-]` and not followed by a digit (`issuerefs.git_ere`, the pattern of the commit lookup of `idd-close` Step 1.6). A commit that names the issue only as `R#N`, with a repository in front, does not cite it; the command SHALL NOT carry a pattern of its own for the local history. Without `--github-repo` the command SHALL NOT ask GitHub for anything.

Every changed path SHALL be read: a file that a commit or a pull request moved counts at its old and its new path, and a merge commit counts with what it changed against its first parent.

When the conditions hold and no plugin was touched, the command SHALL print the verdict `untouched`, no `candidate` row, the `detected` row `no plugin touched (skipped)`, and a `note` row that names what was read: the pull requests with the number of their files, and the number of local commits with their short hashes. When some plugins were touched and others were not, it SHALL print the verdict `member`, the touched plugins as candidates in their usual order, and a `note` row that names them, the number of plugins listed and what was read. With `--github-repo`, a `note` row about the local commits alone SHALL end with the reason only the local history was read.

The wrapper half of the detection is not changed: a host with a release wrapper in `bin/` is `mcp` or `cli` when no plugin was touched.

#### Scenario: an issue that changed only a CLI is closed in a marketplace host

- **WHEN** the repository holds its own `marketplace.json` and two plugins, and the commits citing the issue changed only files outside both plugins
- **THEN** no sync is offered, and the audit reads `no plugin touched (skipped)` with the commits that were read

#### Scenario: no commit cites the issue

- **WHEN** no merged pull request declares the issue and `git log` finds no commit that cites it
- **THEN** the distribution type is `plugin` and the sync is offered, as without `--issue`

#### Scenario: the local default branch was not updated after a squash merge

- **WHEN** the issue's pull request was squash-merged on GitHub, the local history holds no commit of the issue, and an older local commit mentions the number
- **THEN** the files of the merged pull request decide which plugins were touched, and the audit names the pull request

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

##### Example: a host that installs its plugins from tags

| entries of the host | the issue's commits changed | result |
| --- | --- | --- |
| `alpha` and `beta` as `git-subdir` of this repository with a `ref`, one by its URL and one as `OWNER/REPO` with the path `./plugins/beta/` | files outside both | `untouched` |
| the same | `plugins/alpha/skills/trick.md`, `README.md` | `member`, candidate `alpha`, and the note that names it |
| the same | a file in each | `member`, both plugins, no note |
| `alpha` as above, `beta` as a path | `plugins/beta/c.md` | `member`, candidate `beta` |
| `alpha` as above, `other` as `plugins/beta` of another repository | `plugins/beta/c.md` | `untouched`, since `other` is no plugin of this repository |
| `alpha` as above, `beta` with a path that is missing, absolute, outside the repository or empty | files outside both | `member`, both plugins: nothing is narrowed |
| `alpha` as above, `beta` with the path of a folder that holds no file of git: the plugin was renamed, or the folder is build output | files outside both | `member`, both plugins: nothing is narrowed |

- **GIVEN** the host above with the entries of the row
- **WHEN** the scan runs with the issue's number
- **THEN** the result is the one of the row
- **AND** the plugin whose directory holds the working directory is the first candidate, as with path entries

##### Example: no positive evidence keeps the answer

- **GIVEN** the host above
- **WHEN** the scan runs without `--issue`, with an issue no commit cites, with an issue whose only commit changed no file, with an empty number, with `31 --all` as the number, and with `--issue 3` (a number that the commits citing `#31` do not cite)
- **THEN** each time the verdict is `member` with both plugins and no note
- **AND** a host directory that is not a git repository, a host that is a directory inside a larger working tree, a repository whose marketplace is above it, and a repository listed by a `github` entry keep their plugin when the commits citing the issue changed only other files
- **AND** a plugin at the root of the host (`"./"`) is touched by any changed file
- **AND** a host with one untouched plugin and one `npm` entry keeps its plugin, with the one `note` row about the entry that was not judged
- **AND** a host with one untouched plugin and a path entry that names no directory keeps its plugin, and is narrowed as usual when the plugin was touched

##### Example: every changed path of every commit is read

- **GIVEN** the host above, a commit citing `#208` that moved `plugins/alpha/a.md` to `docs-a.md`, and for `#529` a merge commit that brought a change of `plugins/beta/c.md` made by a commit that does not cite the issue, followed by a commit that cites it and changed only `README.md`
- **WHEN** the scan runs with `--issue 208` and with `--issue 529`
- **THEN** the verdict is `member` both times, with `alpha` as the only candidate for 208 and `beta` as the only candidate for 529

##### Example: the merged pull request is read before the local history

| GitHub answers for the issue | local commits citing it | result |
| --- | --- | --- |
| merged PR #12 declares `#31`; its 2 files are `cli/main.swift` and `plugins/beta/skill.md` | two, outside both plugins | `member`, candidate `beta`; note `**Plugins touched by merged PR #12 of acme/h2 (2 files) and the 2 commits citing #31 in the local history**: beta (of 2 in this marketplace)` |
| merged PR #13 declares `#97`; its 1 file is `cli/main.swift` | none | `untouched`; note `**Commits read**: merged PR #13 of acme/h2 (1 file; no commit citing #97 in the local history) changed no plugin source directory and not .claude-plugin/marketplace.json` |
| the same, the file was moved out of `plugins/alpha/` | none | `member`, candidate `alpha` |
| the same, the file is `.claude-plugin/marketplace.json` | none | `member`, both plugins |
| merged PR #13 says `changed_files` 5 and lists 1 file | none | `member`, both plugins; note `**Commits read**: the files of merged PR #13 of acme/h2 could not be read whole; the candidates were not narrowed` |
| a merged pull request that only mentions `#31`, and one that declares it but was created before the issue | two, outside both plugins | `untouched`; the note ends with `; read from the local history (no merged pull request declares #31)`, and the files of neither pull request are asked for |
| no answer | two, outside both plugins | `untouched`; the note ends with `; read from the local history (the merged pull requests could not be read)` |
| the issue lives in `x/issues`; in `acme/h2`, PR #15 says `Refs #31` and PR #16 says `Refs x/issues#31` and changed `plugins/alpha/skill.md` | two, outside both plugins | `member`, candidate `alpha`; the files of PR #15 are not asked for |

- **GIVEN** the host of the Examples above, whose `origin` is `acme/h2`, and a stand-in for `gh` that answers as in the row
- **WHEN** the scan runs with that issue's number and `--github-repo acme/h2` (`x/issues` in the last row)
- **THEN** the result is the one of the row
- **AND** without `--github-repo` the stand-in is not called and the note has no `read from` clause

<!-- @trace
source: idd-781-idd-close-smaller
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/distribution-sync.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
  - plugins/issue-driven-dev/scripts/tests/distribution-sync/test.sh
-->

---
### Requirement: Step 6.5 finds and records through one script

`idd-close` Step 6.5 SHALL take what it knows about the distribution from `scripts/distribution-sync.py detect` and SHALL write the `### Distribution Sync` audit with `scripts/distribution-sync.py record`. Neither the skill nor `references/distribution-detection.md` SHALL hold a copy of what the script does. The question to the person, the gate on remote CI and the call of the skills that publish stay in the skill.

`detect` SHALL judge the repository whose working tree the command runs in, or the one of `--repo-root`. `--cwd` SHALL NOT change which repository is judged; it decides which of several plugins comes first, and it names the clone that `scripts/no-repo-change.py` reads. `detect` SHALL print one JSON object with the type, the plugin, the candidates, the text of the `- **Detected**:` line, the further lines of the audit, and `ask`, and SHALL keep the same object in a file that `record` reads. `ask` SHALL be `true` only when there is something to sync and `IDD_DISTRIBUTION_SYNC_PROMPT` is not `false`; the object then also holds the labels of the three answers and the skills that publish, a binary before the plugin that points at it.

`record` SHALL compose the audit from that file, the answer and the notes, append it to the closing comment as it stands on GitHub, and send the whole comment through `scripts/gh-egress.sh`, with the names Step 4 had confirmed. `--choice` SHALL take one of the four words of the Example "the audit of each choice", or the answer of the person in their own words. Each `--note` SHALL be one more line of the audit, before its `- **At**:` line; when it is given more than once, all of them are written, in their order. The person's own words and a note can be any text of one line and SHALL be written as they are, with one exception: bytes that are not UTF-8 are written as U+FFFD, because `gh-egress.sh` sends nothing but UTF-8. Three texts are refused, and no others: one with a line break (LF or CR) in it, an empty one, and one with `<` or `>` in it, as in any other argument. The issue is closed by then: a comment that cannot be read or changed SHALL be a warning and exit 0. When the wrapper refuses because a person sees the text first (its exit 16 or 17), the text SHALL be kept in a file, and the command that sends that file SHALL be printed.

Each of the two SHALL stand in the skill as one command whose values are placeholders in single quotes, and the skill SHALL write every value of the two, also those that are added only when they apply, as `--name='value'`: after a blank, a value that begins with `-` is taken for an option. A value with `<` or `>` in it counts as a placeholder that was not filled in, whichever argument it belongs to, and SHALL end the command with exit 2, before GitHub is asked for anything. A `--cwd` that is relative, empty or not there, and an `--issue` that is no number, SHALL NOT stop `detect`. `record` SHALL end with exit 2, before GitHub is asked for anything, when a value cannot be used; the last row of the Example "a lost audit does not stop the close" lists them. Step 4 SHALL print the number of the closing comment, which `record` needs, together with the number of its issue.

When there is nothing to sync, or remote CI is not green, the skill SHALL go on with its next step, the cleanup of Step 6.7.

#### Scenario: a close in a repository that is not distributed

- **WHEN** the scan judged every entry it read and none of them is this repository, and no file in its `bin/` downloads a release
- **THEN** nobody is asked, and the closing comment gets `- **Detected**: not a distribution repo (skipped)`

##### Example: the script answers as the block did

- **GIVEN** the bash that stood in Step 6.5 until this script, kept beside the test, and repositories for every type: wrappers with and without an extension, a compiled binary, a file below a folder of `bin/`, a `bin/` with more file names than one command takes, plugins with and without a wrapper, a host whose issue touched none, one or both of its plugins, an entry that is not judged, and a folder that is no git repository
- **WHEN** the bash and the script run for the same repository and the same issue
- **THEN** the type, the plugin and the candidates are the same, and so are the arguments and the comment that reach `gh-egress.sh`
- **AND** the same holds when both commands run in a working directory that was deleted and `--cwd` names it, when `--cwd` is relative, empty or another folder that is not there, when a value of `detect` begins with `-`, when the issue is no number or the repository is not `OWNER/REPO`, when the scan is missing, when a candidate has no name, and when the question is switched off

#### Scenario: the person answers the question

- **WHEN** something can be synced and the person picks one of the three answers, or answers in their own words
- **THEN** the audit names the answer, and for one of the three the command that publishes

##### Example: the audit of each choice

| `--choice` | `- **Choice**:` | `- **Outcome**:` |
| --- | --- | --- |
| `chain` | `chain to <commands> now` | ``invoked `<commands>`, see chained skill output above`` |
| `skip` | `skip — I'll sync manually later` | ``pending — run `<commands>` when ready`` |
| `not-applicable` | `not applicable — this issue doesn't ship` | `this fix doesn't reach user-facing distribution surface` |
| `held` | no such line; `- **Detected**:` ends with `; held, remote CI not green` | no such line |
| any other text of one line, as the next Example says | the text as it is | that of the answer it begins like (`chain to `, `skip`, `not applicable`), else empty |

- **GIVEN** a repository of each type (`plugin`, `mcp`, `cli`, `plugin+mcp`, `plugin+cli`), where `<commands>` are the skills that publish it, in their order
- **WHEN** `record` runs with the choice of the row
- **THEN** the audit has the lines of the row, and for every row but `held` it is the one the old bash wrote
- **AND** with `--candidate 2` in a host with two plugins the command names the second one

##### Example: any one line is written as it is

| the text | in the audit |
| --- | --- |
| has a tab in it, or any other ASCII character but LF, CR, `<` and `>`, quotes and control characters among them | the text as it is |
| begins with `-`: `-none`, `--note`, `--`, `-have the binary only`, `- only the binary` | the text as it is |
| has characters beyond ASCII, such as `先發 binary → 再發 plugin` | the text as it is |
| has bytes that are not UTF-8 | the text, with U+FFFD in the place of those bytes |
| has a line break, also as its last character | none: exit 2, nothing was read and nothing was sent |
| is empty | none: the same |
| has `<` or `>` in it, such as `binary -> plugin` | none: the same |

- **GIVEN** the command that runs `record` as the skill writes it, with `--choice` and `--note` added as the skill writes them
- **WHEN** it runs in bash and in zsh with the text of the row as the answer of the person, and as the first of two notes
- **THEN** the audit holds both as the row says, and the second note behind the first
- **AND** apart from the notes, and from U+FFFD where the row names it, the comment is the one the old bash wrote

#### Scenario: the closing comment cannot be changed

- **WHEN** GitHub does not give the comment, or `gh-egress.sh` refuses it
- **THEN** the close is complete, and a warning says that the audit is missing

##### Example: a lost audit does not stop the close

| case | exit | what is left |
| --- | --- | --- |
| no `--comment-id` | 0 | a warning; nothing was read |
| the comment cannot be read | 0 | a warning; nothing was sent |
| `gh-egress.sh` ends with 1, 10 or 11 | 0 | a warning with that number |
| `gh-egress.sh` ends with 16 or 17 | 0 | a warning, the whole text in a file, and the command that sends it with `--shown`, the privacy level and the confirmed names, where a quote in a name or a path does not end the value |
| a question without `--choice`, a choice where nothing was asked, a candidate that is not in the list, a choice or a note that the Example "any one line is written as it is" refuses, a file that lacks what `record` reads from an answer of `detect` (a known type, `ask`, which is never `true` for `n/a`, the text of the `- **Detected**:` line, the candidates, at least one for a plugin, and the further lines, each text one line of UTF-8), a `--repo` that is not `OWNER/REPO`, a `--comment-id` that is no number, a `--scrub-attested` that is no privacy level | 2 | nothing was read and nothing was sent |

#### Scenario: a command of the skill is run as it is written

- **WHEN** an agent runs a command of Step 6.5 and leaves a placeholder in it
- **THEN** the command stops and names the value, and no audit is written for the wrong issue

##### Example: placeholders stop the two commands

- **GIVEN** the two bash blocks that name `distribution-sync.py` in `idd-close`, each of them one command
- **WHEN** they run as written in bash and in zsh
- **THEN** the exit status is 2, nothing is printed on stdout, GitHub is not asked, and stderr says that the value was not filled in
- **AND** the same holds when only one value is left, in any argument of the two that takes text
- **AND** with the values filled in, `detect` prints its answer and `record` sends the comment

<!-- @trace
source: idd-781-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/distribution-sync.py
  - plugins/issue-driven-dev/scripts/block-values.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/distribution-sync/test.sh
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
  - plugins/issue-driven-dev/scripts/tests/distribution-detection/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-cloud/test.sh
-->
