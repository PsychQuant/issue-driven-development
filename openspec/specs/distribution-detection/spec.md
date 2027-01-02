# distribution-detection Specification

## Purpose

How `idd-close` Step 6.5 decides whether the repository being closed ships through a plugin marketplace, under which plugin name, and what its audit says when there is nothing to sync.

## Requirements

### Requirement: Marketplace membership is judged from path and repository sources

`idd-close` Step 6.5 SHALL decide whether the repository being closed is a plugin of a marketplace by running `scripts/marketplace-members.py scan --repo-root <root> [--cwd <dir>]`, which is the only implementation of that decision: the skill, `references/distribution-detection.md` and `scripts/lib/resolve-plugin-candidates.sh` SHALL call it and SHALL NOT carry a filter of their own over `marketplace.json`.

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
| `github`, `repo` `acme/tool` | `https://github.com/acme/tool.git`; `https://github.com/Acme/Tool`; `git@github.com:acme/tool.git` |
| `url`, `https://github.com/acme/tool` | `https://github.com/acme/tool.git` |
| `url`, `git@github.com:acme/tool.git` | `https://github.com/acme/tool` |
| `url`, on another host | the same URL on that host |
| `git-subdir`, `url` the shorthand `acme/tool` | `https://github.com/acme/tool.git` |
| `git-subdir`, `url` an https URL | `ssh://git@github.com/acme/tool.git` |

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
source: idd-815-bare-name-under-plugin-root
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/references/distribution-detection.md
tests:
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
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


<!-- @trace
source: idd-866-done-without-a-change
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/no-repo-change.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/references/agent-routing.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/no-repo-change/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
-->

---
### Requirement: In a marketplace host only the plugins the issue touched are candidates

`scripts/marketplace-members.py scan` SHALL accept `--issue N` and, with it, `--github-repo R`; `idd-close` Step 6.5 SHALL pass the number of the issue being closed and the repository the issue lives in. In a marketplace host the command SHALL narrow the candidates to the plugins whose source directory holds a file that the issue's change touched. A changed file is inside a source directory when its path is that directory or below it; a path that only begins with the directory's name is not inside it. When the change touched `.claude-plugin/marketplace.json` itself, every candidate SHALL be kept.

Narrowing removes a sync offer without asking, so it SHALL happen only when all six of these hold. The list is closed; when any of them does not hold, the candidates SHALL be the ones the command prints without `--issue`, and a case SHALL NOT be narrowed by its likeness to one of these:

1. `N` is a number.
2. The `marketplace.json` that lists the candidates is the repository's own (`<root>/.claude-plugin/marketplace.json`), and the directory of every candidate in the repository is known: a path entry, or a `git-subdir` of this repository whose `path` is a directory in it with files that git tracks, whatever `ref` or `sha` it names.
3. `<root>` is the top of a git working tree.
4. The issue's change was found: a merged pull request that declares the issue and whose file list was read whole (only with `--github-repo`), or the commit lookup of `idd-close` Step 1.6 (`git log -E --grep` with the bounded pattern of `scripts/lib/issuerefs.py`, #348) finds at least one commit.
5. What was found changed at least one file.
6. When no candidate was touched: every entry of that `marketplace.json` is accounted for, which means that none was left not judged and every path entry is a directory in the repository.

With `--github-repo R` the command SHALL look up the merged pull requests that declare the issue before it reads the local history: in `R` by the reference `#N` or `R#N` when `origin` of the repository is `R`, and in the repository of `origin` by the full form `R#N` only when `origin` is another repository on github.com. A pull request declares the issue when a line of its body outside a code fence begins with `Refs`, `Closes`, `Fixes` or `Resolves` and holds the reference, and it was created at or after the issue; a pull request that only mentions the issue SHALL NOT be read. The outcomes are these four, and a case SHALL NOT be given one of them by its likeness to another:

| the lookup gave | read |
| --- | --- |
| at least one declaring pull request, and for each the number of files read equals its `changed_files` | the files of those pull requests together with the files of the local commits that cite the number |
| a declaring pull request whose file list was not read whole, or a list of pull requests that was cut and holds a declaring one | nothing is narrowed, and a `note` row says which was not read whole |
| at least one declaring pull request read whole, and `git log` of the local history failed | nothing is narrowed, and a `note` row says that the local history could not be read |
| the list was read whole and no pull request declares the issue | the local commits alone |
| the lookup failed, the list was cut with no declaring pull request in it, or `origin` is not a repository on github.com | the local commits alone |

A local commit cites the number when `issuerefs.git_ere` of `scripts/lib/issuerefs.py` says so, the pattern of the commit lookup of `idd-close` Step 1.6: its message holds `#N`, not preceded by one of `[A-Za-z0-9_/-]` and not followed by a digit, or, with `--github-repo R`, the issue's own `R#N`. A commit that names the number only with another repository in front does not cite it; the command SHALL NOT carry a pattern of its own for the local history. Without `--github-repo` the command does not know which repository the issue lives in: `#N` alone counts, and it SHALL NOT ask GitHub for anything. With a `--github-repo` that names no repository, the empty one included, it SHALL NOT narrow, and a `Commits read` note SHALL say that the repository is not known.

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

#### Scenario: the change names the issue with its repository in front

- **WHEN** the commits or the merged pull request of an issue of `acme/h2` name it only as `acme/h2#131`, and the scan runs with that repository
- **THEN** they are the issue's change, as they would be with `#131`

##### Example: the issue's repository written in front of the number

| the change of issue 131 of `acme/h2` | result |
| --- | --- |
| a local commit `docs: a note for beta (acme/h2#131)` that changed `plugins/beta/note.md`, no pull request | `member`, candidate `beta`; the note names the 1 commit citing #131 |
| a local commit `docs: a note for beta (x/other#131)` that changed the same file, no pull request | `member`, both plugins, no note |
| merged PR #21 says only `Refs acme/h2#131`; its 1 file is `plugins/alpha/skill.md` | `member`, candidate `alpha`; the note names merged PR #21 |

- **GIVEN** a host with the plugins `alpha` and `beta`, whose `origin` is `acme/h2`
- **WHEN** the scan runs with `--issue 131 --github-repo acme/h2`
- **THEN** the result is the one of the row
- **AND** without `--github-repo` the commit of the first row is not read, and both plugins stay
- **AND** with `--github-repo ''` or `--github-repo acme`, a commit that names the issue by its number alone does not narrow either, and the note says that the repository of the issue is not known

<!-- @trace
source: idd-993-own-repo-reference
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/scripts/lib/issueprs.py
  - plugins/issue-driven-dev/scripts/lib/issuerefs.py
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/scripts/ic-stale.py
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/scripts/lib/workdirs.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
-->