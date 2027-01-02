# plugin-release-source Specification

## Purpose

What a person gets who installs a plugin from this repository's marketplace: a version that was released, and not what the default branch holds at that moment. A pull request can be merged without a decision to release it.

## Requirements

### Requirement: Every plugin is installed from a released version

Each entry of `.claude-plugin/marketplace.json` SHALL install its plugin from a released version. Its `source` SHALL be a `git-subdir` with the https url of this repository, the directory of the plugin, and exactly one of these two:

- `ref`: the release tag of the version of the entry, `<name>-v<version>`. The repository SHALL NOT have a branch of the same name, because Claude Code would install the branch.
- `sha`: a full commit id. This SHALL be used only for a version that has no release tag, and it SHALL be the commit that set this version in `plugin.json`: none of its parents has the version. A later commit can have the same version and other files, and so can a merge of the default branch into a pull request.

The tag or commit SHALL be in the history of the default branch. The name and the `version` of the entry SHALL be those in the plugin's `plugin.json` there. A path, a branch, and a source without `ref` and `sha` SHALL NOT be used: each of them installs the default branch or another moving commit. `plugin.json` on the default branch may hold a later version than the entry.

`scripts/marketplace-pins.py check` SHALL decide whether the entries do so. It SHALL ask the repository at the `url` for the tag or the commit, and not the local clone, because a tag that was not pushed is there for nobody else. When it cannot read that repository, it SHALL answer `unknown` and not `ok`. That the `url` is the one of this repository SHALL be tested on the file itself. CI SHALL run it on every pull request and on every push to the default branch.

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

- **GIVEN** a repository where the tag `issue-driven-dev-v1.0.0` holds 1.0.0, a later commit on the default branch sets 2.0.0 and has no tag, other commits follow it, one of them a merged pull request that had merged 2.0.0 into its own branch, and a branch is named `issue-driven-dev-v9.0.0`

| version of the entry | `source` | answer | exit code |
| --- | --- | --- | --- |
| 1.0.0 | `ref`: its tag | `ok` | 0 |
| 2.0.0 | `sha`: the commit that set it | `ok` | 0 |
| 2.0.0 | `sha`: the commit after it, where `plugin.json` still says 2.0.0 | `wrong` | 1 |
| 2.0.0 | `sha`: the commit that merged 2.0.0 into that pull request | `wrong` | 1 |
| 1.0.0 | `sha`: the commit of its tag | `wrong` | 1 |
| 3.0.0 | `sha` or `ref`: a commit of an open pull request, or a tag on it | `wrong` | 1 |
| 2.0.0 | `sha`: a short id, the id of a tag and not of a commit, or an id that the repository does not have | `wrong` | 1 |
| 2.0.1 | `sha`: the commit that set 2.0.0 | `wrong` | 1 |
| 1.0.0 | a path | `wrong` | 1 |
| 1.0.0 | a `github` source | `wrong` | 1 |
| 1.0.0 | neither `ref` nor `sha`, or both, also when one of them is `null` | `wrong` | 1 |
| 1.0.0 | `ref`: `main` | `wrong` | 1 |
| 2.0.0 | `ref`: the tag of 1.0.0 | `wrong` | 1 |
| 2.0.0 | `ref`: a tag that is only in the local clone | `wrong` | 1 |
| 9.0.0 | `ref`: the name of a branch that looks like a tag | `wrong` | 1 |
| 1.0.0 | `ref`: its tag, while a branch of the same name exists | `wrong` | 1 |
| 1.0.0 | `ref`: its tag, and the path as `./plugins/issue-driven-dev/` | `ok` | 0 |
| 2.0.0 | a path that is not there, leads out of the repository or ends in `.` or `..`, or a url that is not https | `wrong` | 1 |
| 1.0.0 | a url that cannot be read | `unknown` | 2 |

- **AND** an entry whose name is not the one in that `plugin.json` is `wrong`
- **AND** every entry gets its line, and one that is `wrong` gives exit code 1 whatever the others are
- **AND** the answers do not depend on the git settings of the computer: a hook's `GIT_DIR`, `safe.bareRepository` or another default hash
- **AND** a `marketplace.json` that is missing or lists no plugin gives exit code 2

<!-- @trace
source: idd-998-touched-plugin
updated: 2027-01-02
code:
  - .claude-plugin/marketplace.json
  - .github/workflows/tests.yml
  - README.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/CLAUDE.md
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - scripts/marketplace-pins.py
tests:
  - plugins/issue-driven-dev/scripts/tests/marketplace-pins/test.sh
-->

---
### Requirement: A release moves the entry and its tag together

The commit that releases a version SHALL set the version in `plugin.json`, and in the entry both the version and the `ref`. The tag SHALL be that commit. The commit and the tag SHALL reach GitHub in one `git push --atomic`, because nobody can install the plugin while the entry names a tag that is not there. README SHALL give the commands, and say that every tag which a refused push left in the local clone is deleted before the next try.

#### Scenario: a version is released

- **WHEN** a person follows the commands of README after the commit of the release
- **THEN** the default branch and the tag are both updated, or neither is

##### Example: the commit and its tag

- **GIVEN** a commit that raises the version of `issue-driven-dev` in both files and names its new tag in the entry
- **WHEN** the commands of README run
- **THEN** the tag is that commit, the default branch has it, and the check prints `ok` with the new version
- **AND** when the remote refuses the tag, because one of that name exists there, the default branch has not moved and the commands fail
- **AND** while the local clone still has that tag, the commands fail again and push nothing

<!-- @trace
source: idd-998-touched-plugin
updated: 2027-01-02
code:
  - .claude-plugin/marketplace.json
  - .github/workflows/tests.yml
  - README.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - scripts/marketplace-pins.py
tests:
  - plugins/issue-driven-dev/scripts/tests/marketplace-pins/test.sh
-->
