# plugin-release-source Specification

## Purpose

What a person gets who installs a plugin from this repository's marketplace: a version that was released, and not what the default branch holds at that moment. A pull request can be merged without a decision to release it.

## Requirements

### Requirement: Every plugin is installed from a released version

Each entry of `.claude-plugin/marketplace.json` SHALL install its plugin from a released version. Its `source` SHALL be a `git-subdir` with the https url of this repository, the directory of the plugin, and exactly one of these two:

- `ref`: the release tag of the version of the entry, `<name>-v<version>`.
- `sha`: a full commit id. This SHALL be used only for a version that was released without a tag.

The `version` of the entry SHALL be the version in the plugin's `plugin.json` at that tag or commit. A path, a branch, and a source without `ref` and `sha` SHALL NOT be used: each of them installs the default branch or another moving commit. `plugin.json` on the default branch may hold a later version than the entry.

`scripts/marketplace-pins.py check` SHALL decide whether the entries do so. It SHALL ask the repository at the `url` for the tag or the commit, and not the local clone, because a tag that was not pushed is there for nobody else. CI SHALL run it on every pull request and on every push to the default branch.

#### Scenario: a pull request is merged before the next release

- **WHEN** a pull request that changes a plugin is merged, and `marketplace.json` still names the last release
- **THEN** a new installation gets the last release, and the merged change reaches nobody until the next release

##### Example: the plugins of this repository

- **GIVEN** the `marketplace.json` of this repository
- **WHEN** its entries are read
- **THEN** `issue-driven-dev` and `idd-route` are `git-subdir` entries of `https://github.com/PsychQuant/issue-driven-development.git`, with the paths `plugins/issue-driven-dev` and `plugins/idd-route`
- **AND** each names the tag `<name>-v<version>`, or a commit id of 40 digits

##### Example: a merge after the release

- **GIVEN** the tag `issue-driven-dev-v1.0.0`, an entry of version 1.0.0 that names it, and a later commit on the default branch whose `plugin.json` says 2.0.0
- **WHEN** the check runs
- **THEN** it prints `ok`, 1.0.0 and the tag, and exits 0

#### Scenario: an entry does not install a released version

- **WHEN** the check runs on an entry that installs the default branch, or a version other than the one it says
- **THEN** it prints `wrong` with the name of the entry and the reason, and exits 1

##### Example: the answer for each source

- **GIVEN** a repository where the tag `issue-driven-dev-v1.0.0` holds 1.0.0, a later commit holds 2.0.0, and a branch is named `issue-driven-dev-v9.0.0`

| version of the entry | `source` | answer | exit code |
| --- | --- | --- | --- |
| 1.0.0 | the commit of the tag, as `sha` | `ok` | 0 |
| 1.0.0 | a path | `wrong` | 1 |
| 1.0.0 | a `github` source | `wrong` | 1 |
| 1.0.0 | neither `ref` nor `sha`, or both | `wrong` | 1 |
| 1.0.0 | `ref`: `main` | `wrong` | 1 |
| 2.0.0 | `ref`: the tag of 1.0.0 | `wrong` | 1 |
| 2.0.0 | `ref`: a tag that is not in the repository | `wrong` | 1 |
| 9.0.0 | `ref`: the name of a branch that looks like a tag | `wrong` | 1 |
| 1.0.0 | `sha`: a short id, or a commit that the repository does not have | `wrong` | 1 |
| 1.0.0 | `sha`: the commit that holds 2.0.0 | `wrong` | 1 |
| 1.0.0 | a path that is not there or leads out of the repository, or a url that is not https | `wrong` | 1 |
| 1.0.0 | a url that cannot be read | `unknown` | 2 |

- **AND** a `marketplace.json` that is missing or lists no plugin gives exit code 2

<!-- @trace
source: idd-998-pin-install-source
updated: 2027-01-01
code:
  - .claude-plugin/marketplace.json
  - .github/workflows/tests.yml
  - README.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - scripts/marketplace-pins.py
tests:
  - plugins/issue-driven-dev/scripts/tests/marketplace-pins/test.sh
-->

---
### Requirement: A release moves the entry and its tag together

The commit that releases a version SHALL set the version in `plugin.json`, and in the entry both the version and the `ref`. The tag SHALL be that commit. The commit and the tag SHALL reach GitHub in one `git push --atomic`, because nobody can install the plugin while the entry names a tag that is not there. README SHALL give the commands.

#### Scenario: a version is released

- **WHEN** a person follows the commands of README after the commit of the release
- **THEN** the default branch and the tag are both updated, or neither is

##### Example: the commit and its tag

- **GIVEN** a commit that raises the version of `issue-driven-dev` in both files and names its new tag in the entry
- **WHEN** the commands of README run
- **THEN** the tag is that commit, the default branch has it, and the check prints `ok` with the new version
- **AND** when the remote refuses the tag, because one of that name exists there, the default branch has not moved and the commands fail

<!-- @trace
source: idd-998-pin-install-source
updated: 2027-01-01
code:
  - .claude-plugin/marketplace.json
  - .github/workflows/tests.yml
  - README.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - scripts/marketplace-pins.py
tests:
  - plugins/issue-driven-dev/scripts/tests/marketplace-pins/test.sh
-->
