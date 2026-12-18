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
| a string (a path from the marketplace root) | the directory exists and is the repository root or lies inside it |
| `{"source": "github", "repo": R}` with `R` an `OWNER/REPO` on github.com | `R` is the repository that `origin` names |
| `{"source": "url", "url": U}` with `U` a git URL | `U` is the repository that `origin` names |
| `{"source": "git-subdir", "url": U}` with `U` a git URL or the `OWNER/REPO` shorthand | `U` is the repository that `origin` names |

Two repositories are the same when host and `OWNER/REPO` are equal, letter case and a trailing `.git` aside. The name of a member is the `name` of its entry. An object entry that names another repository is judged and is not a member.

Every other entry is not judged: the source types `npm`, `archive` and `command`; any other or missing type; a `repo` or `url` that cannot be read as a repository; every repository entry when the `origin` of the repository cannot be read; a `source` that is neither a string nor an object; an entry that is not an object; a member with no name or with a control character in its name; and a `marketplace.json` that is not valid JSON, cannot be read, or whose `plugins` is not a list. The command SHALL print one `unjudged` row for each, with the reason, and SHALL NOT print a URL.

#### Scenario: a plugin published by a git-subdir entry is closed

- **WHEN** the repository being closed is listed by a `git-subdir` entry whose `url` is the repository's origin, in a `marketplace.json` above its root
- **THEN** the distribution type is `plugin`, the plugin name is the entry's `name`, and the sync is offered

##### Example: path sources

- **GIVEN** a repository with its own `marketplace.json` listing `./plugins/alpha`, `./plugins/beta`, `./plugins/beta-extra` and a directory that does not exist
- **WHEN** the scan runs from the root, from `plugins/beta` and from `plugins/beta-extra`
- **THEN** the verdict is `member`, the candidates are the three existing plugins in manifest order, and the plugin that holds the working directory comes first
- **AND** a repository below a marketplace directory that lists it as `./tool` is a member under that entry's name only
- **AND** a repository with no `marketplace.json` up to `$HOME` gets the verdict `none`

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
source: idd-549-object-marketplace-source
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/scripts/lib/resolve-plugin-candidates.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/distribution-detection/test.sh
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
-->

---
### Requirement: The scan prints one verdict and its candidates

The command SHALL print exactly one `verdict` row, first: `member` when there is at least one candidate, `undetermined` when there is none and at least one entry was not judged, `none` otherwise. It SHALL print one `candidate` row for each member, with the plugins whose directory is an ancestor of `--cwd` first, deepest first, then in manifest order. The checks of these rows are in the Examples of the requirement above.

#### Scenario: several plugins in one repository

- **WHEN** the repository lists three plugins by path and the working directory is inside the second
- **THEN** the verdict is `member` and the second plugin is the first candidate

### Requirement: The audit line says when detection did not judge

When Step 6.5 finds nothing to sync, the `- **Detected**:` line of the `### Distribution Sync` audit SHALL be one of these texts and no other:

| text | when |
| --- | --- |
| `not a distribution repo (skipped)` | the scan judged every entry it found, none is this repository, and there is no wrapper in `bin/` |
| `not determined: N marketplace entry/entries could not be judged (skipped)` | no entry is this repository and at least one entry was not judged |
| `not determined: the marketplace check gave no answer (skipped)` | the scan did not run, or printed no `detected` row |
| `not determined: a marketplace lists this repository but the plugin name could not be read (skipped)` | a candidate came back without a name |

The audit SHALL NOT read `not a distribution repo` when the scan did not judge. Whenever an entry was not judged, every `### Distribution Sync` block the step writes (nothing to sync, prompt switched off, held for remote CI, after the prompt) SHALL carry a `- **Marketplace entries not judged**:` bullet that names each entry with its reason.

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

<!-- @trace
source: idd-549-object-marketplace-source
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/scripts/lib/resolve-plugin-candidates.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/distribution-detection/test.sh
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
-->