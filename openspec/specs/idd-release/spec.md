# idd-release Specification

## Purpose

What a person sees before a new version of a plugin goes out, who decides, and how it is published and checked.

## Requirements

### Requirement: The check puts the facts of a release side by side

`scripts/release-scope.py check` SHALL print, for a repository whose `.claude-plugin/marketplace.json` installs plugins of that repository, what is installed now, what was merged into the default branch since, what the changelog says about it, and the state of the issues it names. It SHALL read the default branch as `origin` has it, and SHALL NOT change a file, a branch or a tag of the clone, whatever `marketplace.json` holds. It SHALL decide nothing: it prints one row per fact, and a program or a person can read each alone.

What is installed now SHALL be read from the entry: the commit of its `ref` when that is a tag, or its `sha`; for a path, and for a `ref` that is a branch, the release tag of the version, and without one the commit that set the version. An entry of another repository is not one of this repository; an earlier name of this repository is this repository. When the folder of the plugin was renamed since, the folder of then counts for what was there then.

Each pull request or direct commit that changed the folder of the plugin on the default branch SHALL be one row `change`, with the issues it is about: a number in the title, a line that starts with a word such as `Refs`, and a number behind such a word elsewhere in the text or in the list below it, also as `OWNER/REPO#N` or as an address of this repository. Code, a comment of HTML and a title that somebody wrote are no proof of it: GitHub says which pull request brought a commit. A merge of the default branch into the branch of a pull request says with its title what it brought, and not what the change is about; a merge of another branch into it says what the change is about. The rows `problem` SHALL name what does not fit: no entry at all, an issue or a change that no entry names, an entry that a released version got after its release and not one that only reads differently, an issue that is still open, usage that stops working while no entry is marked BREAKING, a check of the branch that has not passed, a version on the branch that is higher than the installed one, and a tag that the entry names and that is not there. A line that the published commit already has in its changelog SHALL NOT count as an entry of the next version. The word BREAKING is a mark in bold, in brackets, in a heading and at the start of an entry; a sentence about the word is none, and code is none. In small letters it is a mark in brackets and at the start of an entry or a heading, when it stands alone or as `breaking change` or `breaking for …`. A heading with nothing below it is none. One mark ends the problem `unmarked`: whether each thing that stops working has its entry, `/idd-release` SHALL say after reading both lists.

A plugin that downloads an executable SHALL have a row `binary` for each sign of that: a version in `plugin.json`, or a file below `bin/` or `hooks/` that downloads a release. `/idd-release` SHALL then suggest the number of the release of that executable, unless the repository describes another way. Every heading of the files in the root of the repository that is about its own releases SHALL be a row `steps`. `/idd-release` SHALL read those sections before a person decides, and say what has to be done before the release.

#### Scenario: A person asks what the next version holds

- **WHEN** the check runs for one plugin
- **THEN** every merge since the published commit is listed with its issues and the folders it changed
- **AND** each other plugin of the repository has one row with the number of its changes, so that one that needs a version of its own is seen

##### Example: the rows of one plugin

- **GIVEN** `alpha` 1.2.0 installed from the tag `alpha-v1.2.0`; after it a squashed PR #10 (`Refs #5`) that adds the skill `three` with an entry that names #5 and puts an entry for #7 under `[1.2.0]`, a merged PR #11 whose commit names #6, and a commit of PR #12 that names nothing and hides the skill `two` from the menu; #5 is open; one change of `beta`, and none of `gamma`
- **WHEN** `check --plugin alpha` runs
- **THEN** there are three rows `change`: PR #12 with `names no issue`, PR #11 with #6 and PR #10 with #5
- **AND** #5 is `open` and `changelog: pending`, and #6 is `closed` and `changelog: no`
- **AND** there is `breaks` for `/two`, `new` for `/three`, and `suggest` with `major` and 2.0.0
- **AND** the problems are: no entry for #6, none for PR #12, the late entry for #7, #5 still open, and the unmarked break
- **AND** `other` says one change for `beta` and none for `gamma`
- **AND** the answer is the same from a checkout of another branch with changed files, and the working tree is as it was

##### Example: what names an issue

| | the change is about |
| --- | --- |
| a commit that no pull request brought, with `Refs #21` in its text | #21 |
| a pull request whose text has `- a thing. Refs acme/shop#21` and `- this fixes #22, #23`, and #24 in its title | #21 to #24 |
| `Refs #6` in code, `<!-- Closes #6 -->`, or `other/repo#6` | not #6 |
| `**Closes** #21`, or `Fixes:` with the list `- #22 the first (see #7)`, `- [x] #23` below it | #21 to #23 |
| a commit written by hand, `Merge pull request #30 from acme/x`, for which GitHub names no pull request | the commit, which names that pull request |
| the two commits of a pull request that was rebased, also when only the first one changed the plugin | one row, the pull request |
| `Merge main (#22)` inside a pull request | not #22 |
| `Merge PR #31: … (#24)` inside a pull request | #24, and it names PR #31 |
| a commit that no pull request brought, and its title ends with the number of a merged one | the commit, which names that pull request |
| a commit that names an issue that cannot be read | that number, `not read`; it is not among those that name none |

##### Example: what an entry is

| in the changelog | |
| --- | --- |
| an entry below a fenced block that has the heading of the released version in it | pending |
| a new entry under the released version, with or without a number | `late` |
| an entry of the released version in other words, also when it names one more issue now | no problem |

##### Example: where the published version is read

| entry of `alpha` 1.2.0 | published commit |
| --- | --- |
| `git-subdir` with `ref`: its tag | the commit of the tag |
| `git-subdir` with a `sha` | that commit |
| a path, and there is a tag `alpha-v1.2.0` | the commit of the tag, also when only `origin` has the tag |
| a path, and there is no tag | the commit that set the version |
| a path, and the folder was renamed since | the same, and a skill that is gone since is `gone` |
| `github` or `url` with this repository, or the path `./` | the tag `v1.2.0`; the folder is the root |
| `git-subdir` with `ref`: a branch | as for a path |
| `git-subdir` with `ref`: a tag that is not there | as for a path, with the problem `not-there` |
| `git-subdir` of an earlier name of the repository | as under its name of today |
| `git-subdir` of another repository | no row |
| a folder that is not on the default branch any more | `unknown`, with the folder |

---
### Requirement: The lowest number that fits is computed, and a person may choose a higher one

The row `suggest` SHALL hold the lowest version number that the facts allow, with one reason. It is counted from the version that is installed. `/idd-release` SHALL NOT suggest a lower one without saying which fact does not count, and why. An option that disappears from `argument-hint` is shown for a person to judge, and does not raise the number, because that line is a summary.

#### Scenario: The lowest version number that fits

- **WHEN** something that a user of the installed version has does not work any more, or an entry or a commit marks a breaking change
- **THEN** the number is the next major one; below 1.0.0 it is the next minor one

##### Example: what raises the number

| since 1.2.0 | `suggest` |
| --- | --- |
| a fix | `patch`, 1.2.1 |
| a fix, and an old entry that says BREAKING and was there in 1.2.0 | `patch`, 1.2.1 |
| a new skill, or a new option in an `argument-hint` | `minor`, 1.3.0 |
| an entry under `### Added`, also below a deeper heading | `minor`, 1.3.0 |
| a heading `### Added` with nothing new below it | `patch`, 1.2.1 |
| a skill, a command, an agent or an MCP server is gone | `major`, 2.0.0 |
| a skill can no longer be typed, or Claude can no longer run it | `major`, 2.0.0 |
| a new entry that is marked BREAKING, a commit `feat!:`, or a commit with the footer `BREAKING CHANGE:` | `major`, 2.0.0 |
| an entry that starts with `**Breaking:**` or has `(breaking)` or `（BREAKING）` in it, or one below `### Breaking changes` | `major`, 2.0.0 |
| an entry that only speaks of the word BREAKING, also in code, or of breaking something; an empty heading `### Breaking` | not raised |
| an option is gone from an `argument-hint` | `patch`, 1.2.1, with a row `look` |
| `plugin.json` on the branch says 1.3.0 already | counted from 1.2.0, with the problem `raised` |
| a skill of a plugin at 0.4.0 is gone | `major`, 0.5.0 |

---
### Requirement: What was not read is said

When something cannot be read, the check SHALL say so in a row `unknown`, go on with the rest, and exit with 1. It SHALL NOT take a thing it could not read for one that is in order: checks of the branch that were not read have no row `ci`. A repository without a marketplace of its own, and a plugin name that is not in it, SHALL give exit code 3.

#### Scenario: Something cannot be read

- **WHEN** GitHub does not answer for one issue
- **THEN** the issue is named in `unknown`, every other row is there, and the exit code is 1

##### Example: the answers that are not complete

| | answer |
| --- | --- |
| an issue, the pull request of a commit, or the checks of the branch cannot be read | `unknown`, the other rows, exit code 1 |
| another repository that an entry names cannot be read | `unknown` with the name of the entry, the other plugins, exit code 1 |
| another repository that an entry names is not there for this account | it is another repository; exit code 0 |
| the repository itself does not answer | `unknown`, and every row that needs no answer, exit code 1 |
| a `.mcp.json` of the plugin that is no JSON | `unknown`, and the rows of the changelog, exit code 1 |
| a `sha` in `marketplace.json` that is no commit, or a folder no command can be given | `unknown` with the name of the plugin, the other plugins, exit code 1 |
| a plugin without a version | `unknown`: each commit of the branch is a version of its own |
| a folder of skills that is a link or a submodule | `look`; what was in it is not called gone |
| a tag that an entry names and that is not there | the problem `not-there`, also when nothing changed since and when another plugin was asked for |
| one check failed, also when another one of the same name passed, or is still running | `ci` with its name, and the problem `ci` |
| GitHub has no check for the commit | `ci` with `none`, and the problem `ci`, which says whether the repository has workflows |
| a shallow clone | `unknown` with the command that fetches the rest, exit code 1 |
| an entry of this repository names a folder that is not on the branch | `unknown` with the folder, the other plugins, exit code 1; also with `--plugin` |
| no `marketplace.json`, none of its plugins is in this repository, or no plugin of that name | the reason on stderr, exit code 3 |
| nothing changed since the published versions | one row `nothing` for each plugin, exit code 0 |

---
### Requirement: Only a person publishes

`/idd-release` SHALL show the check, and then ask a person, with exactly three options for each plugin: publish, not now, or deal with one item first. Before a person chose to publish it SHALL change no file of the repository, commit nothing and push nothing. In an unattended run, when another skill or a loop called it, and when nobody answers, it SHALL print the check and end. It SHALL NOT offer to publish while `release-scope.py ready` has a row `stop`, as it always has in a cloud session.

What a person decided on is what goes out. `release-scope.py ready` SHALL stop the release when something stands against it, among it that the default branch has moved since the check, whoever moved it. It SHALL run before the question, after the steps that the repository asks for before a release and directly before the first file is changed, and with `--prepared` before `harness-devtools:plugin-deploy` is called and each time it stopped. With `--prepared` it SHALL show each commit that goes out with the release, with its files, and the files that are not committed; what is more than the changelog, the READMEs and the version numbers SHALL go to the person before it goes out. When the default branch has moved, `/idd-release` SHALL NOT rebase the commits of the release, whatever that skill advises: it SHALL drop them and start again with the check.

The steps the repository describes for its own releases SHALL be followed, also those for after the release. The version, the tag and the push SHALL be left to `harness-devtools:plugin-deploy`, and `/idd-release` SHALL NOT push or tag by itself, also not when that skill stops. A release that does not go out SHALL NOT leave its commits, its changed files or its tag in the clone, and commits and files that are not of this release SHALL NOT be dropped. While it is not known whether the release went out, nothing SHALL be dropped.

#### Scenario: A person chooses to publish

- **WHEN** a person chose to publish and `ready` prints `ok`
- **THEN** `/idd-release` writes the version section of the changelog and the versions in the READMEs into a commit that it does not push, and calls `harness-devtools:plugin-deploy` with the version the person chose

##### Example: what stands against it

| | `ready` |
| --- | --- |
| nothing | `ok`, exit code 0 |
| a cloud session | `stop`, exit code 1 |
| the default branch moved after the check | `stop`, start again |
| the same, with `--prepared`, and the commits of the release are here | `stop` twice: start again, and the command that drops these commits; the same after a rebase |
| the checkout has commits that `origin` does not have | `stop`, with the commits and the command that drops them; with `--prepared` a row `local` for each, with its files, and `ok` |
| with `--prepared`, `origin` has the commits of the checkout already, also when somebody pushed on top of them | `stop`: the release is out, and the check of the installed one is next |
| `origin` cannot be read | `stop`, with the reason |
| the checkout is behind `origin`, or on another branch | `stop` |
| a file that is not committed | `stop` |
| the plugin is not in `plugins/<name>`, the only place `plugin-deploy` publishes from | `stop` |
| `harness-devtools` is missing, or older than 3.5.0 | `stop`, with the commands that install or update it, and that Claude Code has to be restarted |

#### Scenario: Nobody is there to decide

- **WHEN** the unattended mark is set for the repository
- **THEN** the skill prints the check, asks nothing and publishes nothing

##### Example: the block that decides it

| mark | the block of Step 3 prints |
| --- | --- |
| set by `mark_unattended` | `UNATTENDED: print the check, ask nothing, publish nothing` |
| not set | `ATTENDED` |

- **AND** no other skill of the plugin calls `idd-release`

---
### Requirement: A released version is installed once more

After a release `release-scope.py installed` SHALL install the plugin from its marketplace into an empty configuration, as somebody new does, and compare the version and the commit with the released ones. For a source that is a path Claude Code records the tip of the default branch, so a later commit of that branch in which the folder of the plugin is the same SHALL count as the released one. It SHALL leave the configuration of the user alone, and SHALL pass on what Claude Code warns about, such as a dependency it did not find, each dependency that is missing and that it did not name, and the errors it has when it loads the plugin: a plugin of the right version that does not load is no good release. When they differ, `/idd-release` SHALL say what is installed, SHALL NOT delete the tag or force a push, and the repair is the next version.

#### Scenario: A released version is installed once more

- **WHEN** the plugin was published
- **THEN** the answer is `ok`, `wrong` with both versions and commits, or `unknown` with the reason

##### Example: the answers

| installed | answer | exit code |
| --- | --- | --- |
| the version and the commit | `ok` | 0 |
| the same, and Claude Code cannot load it, such as for a hook that is broken | a row `warning` for each error, and `ok` | 0 |
| the same, and a dependency is missing that `marketplace.json` does not allow | a row `warning` with its name, and `ok` | 0 |
| the version, and a later commit of the default branch with the same files of the plugin | `ok`, and it says so | 0 |
| another version, or another commit | `wrong`, with what was expected | 1 |
| the version and another commit, and the clone cannot be read to compare them | `unknown`, with the reason | 2 |
| nothing: the marketplace or the plugin cannot be installed, or there is no `claude` | `unknown`, with the reason | 2 |
