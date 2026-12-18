# idd-issue-labels Specification

## Purpose

TBD - created by archiving change 'idd-439-labels-checked-before-create'. Update Purpose after archive.

## Requirements

### Requirement: Every label of a new issue is checked against the repository first

Before `idd-issue` creates an issue (Step 3.A, and in Step 3.G the primary issue and every tracking issue), it SHALL ask `scripts/issue-labels.py resolve` which labels exist in the repository that issue goes to, and SHALL pass to the create only the labels that command prints. A label that does not exist SHALL NOT fail the create: the issue is created without it, and one line on stderr names the label that was left out. `idd-issue` SHALL NOT ask the person about a missing label and SHALL NOT create the label.

The label of an issue type is taken from a closed list. Only these five rows exist, and no other label name is derived from a type; the names of a row are tried from left to right and the first that exists is attached:

| type | label names, in order |
| --- | --- |
| bug | `bug` |
| feature | `feature`, `enhancement` |
| refactor | `refactor` |
| docs | `docs`, `documentation` |
| meeting | `meeting` |

A value that is not one of the five types gets no label. A label passed as it is (`--label`) is attached when it exists. The label is attached in the repository's own spelling. A lookup that fails (network, permission, rate limit) is not a missing label: the label is left out and the line on stderr says that the lookup failed; for a type, the names after the one whose lookup failed are not tried. When `issue-labels.py` cannot be run, the issue is created without labels and stderr says that the labels could not be checked. In group mode each repository is asked on its own. The existence check SHALL be one exact REST lookup of the label name, never a search, and `label_exists()` of Step 3.5 SHALL call the same script (`exists`: exit 0 the label exists, 1 it does not, 2 the lookup failed). The Step 5 report SHALL list the labels that were attached and, for a label that was left out, the reason.

#### Scenario: a default repository and the type feature

- **WHEN** an issue of type `feature` is created in a repository that has GitHub's default labels
- **THEN** the issue is created with the label `enhancement`

#### Scenario: a type whose label the repository does not have

- **WHEN** an issue of type `refactor` is created in a repository that has GitHub's default labels
- **THEN** the issue is created without a label, and stderr says that the repository has no label `refactor`

##### Example: a type becomes a label the repository has

| repository's labels | type | label attached |
| --- | --- | --- |
| GitHub's default set | bug | `bug` |
| GitHub's default set | feature | `enhancement` |
| GitHub's default set | docs | `documentation` |
| has `feature` and `enhancement` | feature | `feature` (`enhancement` is not looked up) |
| has `docs` and `documentation` | docs | `docs` |
| has `Bug` | bug | `Bug` |

- **GIVEN** a repository with the labels of the row
- **WHEN** `issue-labels.py resolve --repo <repository> --type <type>` runs
- **THEN** it prints the label of the row, one line, and exits 0

##### Example: a type with no label in the repository is left out

| repository's labels | type | stdout | stderr |
| --- | --- | --- | --- |
| GitHub's default set | refactor | nothing | names `refactor`, says the issue is created without a label for that type |
| GitHub's default set | meeting | nothing | names `meeting`, says the issue is created without a label for that type |
| GitHub's default set | chore | nothing | says that `chore` is not one of the issue types; no request is made |

- **GIVEN** a repository with the labels of the row
- **WHEN** `issue-labels.py resolve` runs with the type of the row
- **THEN** it exits 0 with the output of the row

##### Example: a label passed as it is goes through the same check

- **GIVEN** a repository that has `Bug` and `P0` and has no `P1`
- **WHEN** `issue-labels.py resolve --type bug --label P0 --label P1 --label bug` runs
- **THEN** it prints `Bug` and `P0`, each once, and stderr says that the repository has no label `P1`

##### Example: a lookup that fails is not a missing label

- **GIVEN** a repository where the lookup of one label answers HTTP 502
- **WHEN** `issue-labels.py resolve` runs with that label and with `--type bug`
- **THEN** it exits 0, prints `bug`, and stderr says that the lookup of that label failed, with gh's message, and does not say that the label is missing

##### Example: the create block attaches only labels that exist

| shell | repository's labels | type | create |
| --- | --- | --- | --- |
| bash, `/bin/bash` 3.2 (both with `-eu`), zsh | GitHub's default set | feature | created with `--label enhancement`; stdout is the issue number alone |
| bash, `/bin/bash` 3.2 (both with `-eu`), zsh | GitHub's default set | refactor | created with no `--label` and no empty argument; stderr names `refactor` |
| bash, `/bin/bash` 3.2 (both with `-eu`) | has `Bug` | bug | created with `--label Bug` |
| bash with `-eu` | any, and `issue-labels.py` is not there | bug | created with no `--label`; stderr says the labels could not be checked |

- **GIVEN** the Step 3.A create block cut out of the skill, a stub `gh` that knows the repository's labels, and a stub gh-egress that refuses a label the repository does not have
- **WHEN** the block runs in the shell of the row
- **THEN** the create is as the row says

##### Example: every repository of a group is checked on its own

- **GIVEN** a group whose primary repository has GitHub's default labels and whose two tracking repositories each have a `feature` label
- **WHEN** the Step 3.G block runs with the type `feature`
- **THEN** the primary issue is created with `enhancement` and each tracking issue with `feature`

<!-- @trace
source: idd-439-labels-checked-before-create
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/issue-labels.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/label-exists/test.sh
  - plugins/issue-driven-dev/scripts/tests/group-primary-guard/test.sh
  - plugins/issue-driven-dev/scripts/tests/bundle-epic-create/test.sh
  - plugins/issue-driven-dev/scripts/tests/baseline-tag-guard/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-labels/test.sh
-->