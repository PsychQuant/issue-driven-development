# idd-config-lookup Specification

## Purpose

Which IDD configuration file applies to a directory, and which repository it targets. One script answers for every skill and script.

## Requirements

### Requirement: One script answers which IDD configuration is in effect

`scripts/find-idd-config.sh` SHALL be the one implementation of the lookup of the IDD configuration, and skills, references and scripts SHALL call it and SHALL NOT walk up the directories themselves. `scripts/spec-change.py` is the one exception, for `spec_archive` only: that entry lies in the configuration of the issue repository, so its walk crosses repositories.

`find-idd-config.sh path [--cwd DIR]` SHALL print the path of the JSON configuration file in effect, and `find-idd-config.sh repo [--configured] [--cwd DIR]` the target repository as `OWNER/REPO`. Exit status 0 means that the answer is on stdout, 1 that there is none, 2 a wrong call. `DIR` defaults to the working directory and its real path SHALL be used.

A configuration file is one of these three and no other: `.claude/.idd/local.json`, `.claude/issue-driven-dev.local.json`, and `.claude/issue-driven-dev.local.md`, in that order within one directory. `path` SHALL never print the third, and SHALL say on stderr when it is the one that was found; `repo` SHALL read its `github_repo`.

Inside a git repository only the directories from `DIR` up to the top of that repository SHALL be searched, nearest first. `path` answers with the nearest JSON file, `repo` with the first `github_repo`. A configuration above the repository, of another repository or of a directory that is in no repository, SHALL NOT be in effect, with exactly two exceptions that SHALL NOT be extended by similarity. Both need that the repository holds no configuration file at all, and both look at the nearest configuration above and at no other:

1. it lies in a git repository whose `origin` names the same repository as this one's `origin`, letter case aside;
2. this repository is a submodule, the configuration lies in its superproject, and it sets `"submodules": "off"`; `repo` then falls back to the superproject's `origin` and SHALL NOT use the submodule's.

When the nearest configuration above is not in effect, `path` SHALL name it on stderr. Without `--configured`, `repo` SHALL fall back to the `origin` of the repository, read as the capability `issue-attachments` says for `process-attachments.sh`; with it, only a configuration answers. Outside any git repository the search SHALL go up to `$HOME` or `/`, whichever comes first.

`idd-issue`, `idd-all` and `idd-verify` SHALL treat exit status 1 of `path` as "no configuration" and go on.

#### Scenario: a repository inside another one that has a configuration

- **WHEN** `/idd-issue` runs in a clone without a configuration that lies below a repository whose configuration names `outer-owner/outer`
- **THEN** that configuration is not in effect, one line on stderr names it, and the target is the `origin` of the clone

#### Scenario: a directory that holds several repositories

- **WHEN** a directory in no git repository holds a configuration, and the skill runs in a git repository below it without its own
- **THEN** that configuration is not in effect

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
source: idd-830-one-config-lookup
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-report/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/skills/idd-list/SKILL.md
  - plugins/issue-driven-dev/scripts/check-closed-without-summary.sh
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/rules/process-attachments.md
  - plugins/issue-driven-dev/scripts/find-idd-config.sh
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/skills/idd-edit/SKILL.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/find-idd-config/test.sh
-->