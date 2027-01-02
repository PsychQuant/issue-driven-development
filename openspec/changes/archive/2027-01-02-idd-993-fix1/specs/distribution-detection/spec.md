## MODIFIED Requirements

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

A local commit cites the number when `issuerefs.git_ere` of `scripts/lib/issuerefs.py` says so, the pattern of the commit lookup of `idd-close` Step 1.6: its message holds `#N`, not preceded by one of `[A-Za-z0-9_/-]` and not followed by a digit, or, with `--github-repo R`, the issue's own `R#N`. A commit that names the number only with another repository in front does not cite it; the command SHALL NOT carry a pattern of its own for the local history. Without `--github-repo` the command does not know which repository the issue lives in: `#N` alone counts, and it SHALL NOT ask GitHub for anything. With a `--github-repo` that names no repository, the empty one included, it SHALL NOT narrow. When conditions 2 and 3 hold, a `Commits read` note SHALL then say that the repository is not known, also when `N` is not a number: a block that runs in a new shell loses both values.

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
| a local commit `docs: a note for beta (acme/h2#131)` that changed `plugins/beta/note.md`, no pull request | `member`, candidate `beta`; note `**Plugins touched by the commits citing #131**: beta (of 2 in this marketplace); read from the local history (no merged pull request declares #131)` |
| a local commit `docs: a note for beta (x/other#131)` that changed the same file, no pull request | `member`, both plugins, no note |
| merged PR #21 says only `Refs acme/h2#131`; its 1 file is `plugins/alpha/skill.md` | `member`, candidate `alpha`; the note names merged PR #21 |

- **GIVEN** a host with the plugins `alpha` and `beta`, whose `origin` is `acme/h2`
- **WHEN** the scan runs with `--issue 131 --github-repo acme/h2`
- **THEN** the result is the one of the row
- **AND** without `--github-repo` the commit of the first row is not read, and both plugins stay
- **AND** with `--github-repo ''` or `--github-repo acme`, a commit that names the issue by its number alone does not narrow either, and the note says that the repository of the issue is not known; with `--issue ''` and `--github-repo ''` the note is the same
