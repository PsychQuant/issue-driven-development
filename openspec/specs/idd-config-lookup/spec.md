# idd-config-lookup Specification

## Purpose

Which IDD configuration file applies to a directory, and which repository it targets. One script answers for every skill and script.

## Requirements

### Requirement: One script answers which IDD configuration is in effect

`scripts/find-idd-config.sh` SHALL be the one implementation of the lookup of the IDD configuration, and skills, references and scripts SHALL call it and SHALL NOT walk up the directories themselves. `scripts/spec-change.py` is the one exception, for `spec_archive` only: that entry lies in the configuration of the issue repository, so its walk crosses repositories.

`find-idd-config.sh path [--cwd DIR]` SHALL print the path of the JSON configuration file in effect, and `find-idd-config.sh repo [--configured] [--source] [--cwd DIR]` the target repository as `OWNER/REPO`. With `--source` it SHALL print in place of the name where the name comes from: the path of the configuration file that names it, the legacy `.md` included, or `origin`; the exit status SHALL be the same. Exit status 0 means that the answer is on stdout, 1 that there is none, 2 a wrong call, 3 that it cannot be told.

Exit status 3 SHALL be given, with the file or git's reason on stderr and nothing on stdout, in exactly these three cases, and no fourth SHALL be inferred: (1) a `.git` is found in `DIR` or above it and git cannot read the repository, its remotes or its superproject, or passes over that `.git` and names a repository around it, which SHALL NOT be taken for "in no git repository" (a directory that `GIT_CEILING_DIRECTORIES` excludes is not looked at); (2) a configuration file that the search reads is there and cannot be read, or is a JSON file that does not hold exactly one JSON value, an object, or is the `.md` and is not UTF-8 or has a front matter that does not end, which SHALL NOT be taken for a file without the key, so that neither a later file nor the `origin` answers instead; (3) `jq` or `python3` is missing or fails where its answer is needed. An `.md` without a front matter, or with a front matter that has no `github_repo`, names nothing and is no failure; neither is a repository without an `origin`. A configuration above the repository SHALL be read only when it concerns this repository (the two exceptions below), so a damaged one of another repository does not matter. `DIR` defaults to the working directory and its real path SHALL be used.

A configuration file is one of these three and no other: `.claude/.idd/local.json`, `.claude/issue-driven-dev.local.json`, and `.claude/issue-driven-dev.local.md`, in that order within one directory. `path` SHALL never print the third, and SHALL say on stderr when it is the one that was found; `repo` SHALL read its `github_repo`.

Inside a git repository only the directories from `DIR` up to the top of that repository SHALL be searched, nearest first. `path` answers with the nearest JSON file, `repo` with the first `github_repo`. A configuration above the repository, of another repository or of a directory that is in no repository, SHALL NOT be in effect, with exactly two exceptions that SHALL NOT be extended by similarity. Both need that the repository holds no configuration file at all, and both look at the nearest configuration above and at no other:

1. it lies in a git repository whose `origin` names the same repository as this one's `origin`, letter case aside;
2. this repository is a submodule, the configuration lies in its superproject, and it sets `"submodules": "off"`; `repo` then falls back to the superproject's `origin` and SHALL NOT use the submodule's.

When the nearest configuration above is not in effect, `path` SHALL name it on stderr. Without `--configured`, `repo` SHALL fall back to the `origin` of the repository, read as the capability `issue-attachments` says for `process-attachments.sh`, the git proxy of a Claude Code cloud session included; with it, only a configuration answers. Outside any git repository the search SHALL go up to `$HOME` or `/`, whichever comes first.

`idd-issue`, `idd-all` and `idd-verify` SHALL treat exit status 1 of `path` as "no configuration" and go on. On 2 and 3 a caller SHALL NOT go on with another repository or other settings: `idd-issue`, `idd-all`, `idd-clarify` and `process-attachments.sh` SHALL stop with the reason, also in an unattended run; `idd-verify` SHALL set no verified tag; `check-closed-without-summary.sh` SHALL say that nothing was checked, and in gate mode answer as for any other failed read.

#### Scenario: a repository inside another one that has a configuration

- **WHEN** `/idd-issue` runs in a clone without a configuration that lies below a repository whose configuration names `outer-owner/outer`
- **THEN** that configuration is not in effect, one line on stderr names it, and the target is the `origin` of the clone

#### Scenario: a directory that holds several repositories

- **WHEN** a directory in no git repository holds a configuration, and the skill runs in a git repository below it without its own
- **THEN** that configuration is not in effect

#### Scenario: the nearest configuration is damaged

- **WHEN** the nearest `local.json` of the repository is not JSON, and another one at its top names a repository
- **THEN** `path` and `repo` exit 3 and name the damaged file, and `/idd-issue` creates no issue

#### Scenario: the origin of a cloud session is its git proxy

- **WHEN** a clone without a configuration has the `origin` `http://local_proxy@127.0.0.1:41729/git/p-owner/p` in a Claude Code cloud session
- **THEN** `repo` answers `p-owner/p`

##### Example: an origin at the git proxy of a cloud session

| `CLAUDE_CODE_REMOTE` | `origin` | `repo` |
| --- | --- | --- |
| `true` | `http://local_proxy@127.0.0.1:41729/git/p-owner/p` | `p-owner/p` |
| `true` | `http://localhost/p-owner/p.git` | `p-owner/p` |
| `true` | `http://127.0.0.1.example.com/git/p-owner/p` | exit 1 |
| `true`, and `GH_HOST` is `ghe.example.com` | `http://127.0.0.1:41729/git/p-owner/p` | exit 1 |
| `1` or `false` | `http://local_proxy@127.0.0.1:41729/git/p-owner/p` | exit 1 |

- **GIVEN** a repository without a configuration, with the environment and the `origin` of the row
- **WHEN** `find-idd-config.sh repo` runs in it
- **THEN** it answers as the row says, and stderr does not hold the user part of the URL

##### Example: where the target comes from

| configuration files of the repository | `repo --source` |
| --- | --- |
| `local.json` names a repository | the path of `local.json` |
| none | `origin`; with `--configured` exit 1 |
| only the legacy `.md`, which names one | the path of the `.md` |
| `local.json` without `github_repo`, and the legacy `.md` names one | the path of the `.md` |

- **GIVEN** a repository with an `origin` on github.com and the files of the row
- **WHEN** `find-idd-config.sh repo --source` runs in it
- **THEN** it answers as the row says

##### Example: when the lookup stops

| what is there | `path` and `repo` |
| --- | --- |
| the nearest JSON configuration holds `{not json`, `[1]`, `null`, `"x"` or nothing | exit 3, the file is named |
| the same for the legacy JSON file, when there is no `local.json` beside it | exit 3 |
| the nearest JSON configuration holds two objects, or an object and another value | exit 3 |
| an empty `.git` directory between `DIR` and the repository git names | exit 3, the place of the `.git` is named |
| `local.json` is a directory, or a link that leads nowhere | exit 3 |
| no `jq`, and a JSON configuration | exit 3, `jq` is named |
| `.claude` is a directory that cannot be searched | exit 3 |
| the `.md` begins a front matter and does not end it, or is not UTF-8, or there is no `python3` | `repo` exits 3, the file is named |
| the `.md` has no front matter, or one without `github_repo` | `repo` answers with the `origin` |
| no `python3`, and only the `origin` could answer | `repo` exits 3 without printing the URL |
| git fails at listing the remotes, at reading `origin`, or at naming the superproject | `repo` exits 3 |
| a repository without an `origin` and without a configuration | exit 1, not 3 |
| a submodule, or another clone of the same repository, and the configuration above is damaged | exit 3 |
| another repository, and the configuration above is damaged | as if it were not there |
| `.git` is a file that names a directory which does not exist | exit 3, the place of the `.git` is named |
| the same, and `GIT_CEILING_DIRECTORIES` names that directory | as in no repository |

##### Example: which configuration is in effect

| directory | configuration files | `path` | `repo` |
| --- | --- | --- | --- |
| `outer/docs/deep`, in a repository with origin `outer-owner/outer` | `outer/.claude/.idd/local.json` names `outer-owner/outer` | that file | `outer-owner/outer` |
| `outer/tools/inner/src`, another repository, origin `inner-owner/inner` | only the one of `outer` | exit 1; stderr names the file of `outer` | `inner-owner/inner`; with `--configured` exit 1 |
| the same | its own `local.json` holds only `ci` | its own file | `inner-owner/inner` |
| the same | its own legacy JSON file, and then also `local.json` | the legacy file; then `local.json` | (not asked) |
| the same | its own legacy `.md` names `md-owner/md` | exit 1; stderr names the `.md` | `md-owner/md` |
| `outer/.claude/worktrees/wt`, origin `Outer-Owner/Outer` over ssh | only the one of `outer` | the file of `outer` | `outer-owner/outer`; when that file names no `github_repo`, `Outer-Owner/Outer` |
| `ws/proj`, a repository with origin `proj-owner/proj` | only `ws`, in no repository | exit 1 | `proj-owner/proj` |
| `ws/notes`, in no repository | `ws` names `ws-owner/ws` | the file of `ws` | `ws-owner/ws` |
| `outer/lib`, a submodule with origin `lib-owner/lib` | only the one of `outer` | exit 1 | `lib-owner/lib` |
| the same | the one of `outer` sets `"submodules": "off"` | the file of `outer` | `outer-owner/outer` |
| a repository without an origin | none | exit 1 | exit 1 |

<!-- @trace
source: idd-830-one-object-one-boundary
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/scripts/lib/attachment_links.py
  - plugins/issue-driven-dev/scripts/find-idd-config.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/find-idd-config/test.sh
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
-->

---
### Requirement: An old configuration file that git tracks stays where it is

A `.claude/issue-driven-dev.local.json` that git tracks SHALL NOT be migrated to `.claude/.idd/local.json`, and no skill SHALL print the migration hint or offer to migrate for it (#960): it is there for whoever has nothing but what is in git, and a commit of the new path makes `idd-ci-gate.sh` exit 4. `scripts/migrate-idd-config.sh` SHALL leave it alone with `--scan` and `--apply`, SHALL say that git tracks it, and SHALL count that as no failure. A file is tracked when `git ls-files --error-unmatch` finds it from its own directory; every other old file, one outside any repository included, SHALL be treated as before.

#### Scenario: the tool meets a committed configuration

- **WHEN** `migrate-idd-config.sh --apply` runs over a folder with a repository that tracks its old configuration file
- **THEN** that file stays, nothing is written at the new path, and the tool exits 0

##### Example: what the tool does with the old file

| the old file | `--scan` | `--apply` |
| --- | --- | --- |
| tracked by git | says that git tracks it | leaves it, counts it as left alone |
| in a repository, not tracked | `would migrate` | moves it |

- **GIVEN** two repositories, one for each row
- **WHEN** the tool runs over the folder that holds them
- **THEN** it does as the row says and exits 0