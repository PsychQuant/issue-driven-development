## MODIFIED Requirements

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
