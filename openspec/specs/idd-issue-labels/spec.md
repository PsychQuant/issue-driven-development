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

---
### Requirement: The type an existing issue declares is read with the same table

`scripts/issue-labels.py type-signals --repo R --issue N` SHALL read issue N over REST and print one line that says which type its labels and its body `## Type` declare. It SHALL use the table of issue types and label names of this capability read the other way, built from the same data as `resolve` and not kept as a second copy: a label whose name, without regard to letter case, is a name of a row is a type label of that row's type, and the same word as a body value is that type. So `enhancement` is `feature` and `documentation` is `docs`, for a label and for a body value. A name that is not in the table is not a type label, and a body value that is not in the table is not a signal. Only the name `meeting` gives `meeting`.

The line is `#N type signals: LABEL=… LABEL_NAMES=… BODY=… DECLARES_MEETING=… RESOLVED=…`. Every value comes from the closed sets below; no field holds text taken from the issue.

| field | values |
| --- | --- |
| `LABEL` | one of the five types · `none` (no type label) · `conflict` (type labels of two or more different types) |
| `LABEL_NAMES` | the type labels the issue carries, lower-cased, in table order, comma-separated · `-` |
| `BODY` | one of the five types · `none` (no `## Type` heading outside a code fence, or no line under it) · `out-of-set` (the first non-empty line under the heading does not begin with a word of the table) · `ambiguous` (it begins with one and names a different type before the first bracket) |
| `DECLARES_MEETING` | `yes` when a label is `meeting` or the body Type line has the word meeting · `no` |
| `RESOLVED` | see the next table |

`RESOLVED` is decided by these four rows, in this order, and by nothing else:

| condition | `RESOLVED` |
| --- | --- |
| `LABEL` is one of the five types | that type |
| otherwise, `BODY` is `bug`, `feature`, `refactor` or `docs` | that type |
| otherwise, `BODY` is `meeting` | `body-meeting` |
| otherwise | `infer` |

The leading word of the body Type line is read as `idd_diagnosis_type` reads `### Type`: after leading spaces and a run of `*`, `_` or backtick, the run of ASCII letters, which a letter, a digit, `_` or `-` must not follow. Exit status 0: the line was printed. Exit status 1: the issue could not be read; stdout is `#N type signals: unavailable` and stderr has the reason. Exit status 2: a usage error (the issue is not a number, no repository); nothing is printed and no request is made.

`idd-diagnose` Step 1 SHALL run this command before it writes `### Type` and SHALL write the type by the printed `RESOLVED`: a type is written as it is; `body-meeting` is written as `meeting` only when the body-meeting trust check of Step 1 says the issue author is trusted, and otherwise the type is inferred from the content; `infer` means the type is inferred from the content. A type inferred from the content SHALL NOT be `meeting`. When the line says `unavailable`, Step 1 SHALL run the command once more; if it still says so, the diagnosis SHALL NOT stop: the labels and the body that Step 1 already read are judged by the same table and the same rows, and the Diagnosis says that they were read by hand. The first word under `### Type` of a Diagnosis SHALL be one of `bug`, `feature`, `refactor`, `docs`, `meeting`; a label name such as `enhancement` SHALL NOT be written there.

#### Scenario: a default repository's enhancement label

- **WHEN** `idd-diagnose` runs on an issue whose only type label is `enhancement` and whose body says `## Type` / `bug`
- **THEN** the printed line has `RESOLVED=feature`, and the Diagnosis records `feature`

#### Scenario: a body that says meeting

- **WHEN** an issue has no type label and its body says `## Type` / `meeting`
- **THEN** the printed line has `RESOLVED=body-meeting`, never `RESOLVED=meeting`, and the trust check of Step 1 decides

##### Example: the type signals of an issue

| labels | body Type line | `LABEL` | `LABEL_NAMES` | `BODY` | `DECLARES_MEETING` | `RESOLVED` |
| --- | --- | --- | --- | --- | --- | --- |
| `bug` | no heading | `bug` | `bug` | `none` | `no` | `bug` |
| `enhancement`, `question` | no heading | `feature` | `enhancement` | `none` | `no` | `feature` |
| `documentation` | no heading | `docs` | `documentation` | `none` | `no` | `docs` |
| `question`, `P1` | no heading | `none` | `-` | `none` | `no` | `infer` |
| `bug` | `feature` | `bug` | `bug` | `feature` | `no` | `bug` |
| `meeting`, `bug` | no heading | `conflict` | `bug,meeting` | `none` | `yes` | `infer` |
| `enhancement`, `bug` | `refactor` | `conflict` | `bug,enhancement` | `refactor` | `no` | `refactor` |
| `enhancement`, `feature` | no heading | `feature` | `feature,enhancement` | `none` | `no` | `feature` |
| none | `enhancement` | `none` | `-` | `feature` | `no` | `feature` |
| none | `feature（enhancement）` | `none` | `-` | `feature` | `no` | `feature` |
| none | `**Bug** (regression in the docs build)` | `none` | `-` | `bug` | `no` | `bug` |
| none | `chore`; `bugfix` | `none` | `-` | `out-of-set` | `no` | `infer` |
| none | `{bug / feature / refactor / docs / meeting}` | `none` | `-` | `out-of-set` | `yes` | `infer` |
| none | `bug / feature` | `none` | `-` | `ambiguous` | `no` | `infer` |
| none | a `## Type` heading inside a code fence | `none` | `-` | `none` | `no` | `infer` |
| `meeting` | no heading | `meeting` | `meeting` | `none` | `yes` | `meeting` |
| none | `meeting` | `none` | `-` | `meeting` | `yes` | `body-meeting` |
| `bug` | `meeting` | `bug` | `bug` | `meeting` | `yes` | `bug` |
| the issue cannot be read | | stdout `#N type signals: unavailable`, exit status 1 | | | | |
| issue `7/../x` | | nothing printed, no request, exit status 2 | | | | |

- **GIVEN** an issue with the labels and the body of the row
- **WHEN** `issue-labels.py type-signals --repo R --issue N` runs
- **THEN** it prints the line with the values of the row

##### Example: Step 1 prints the signals before it writes the type

| issue | the block of `idd-diagnose` Step 1 prints |
| --- | --- |
| #11, label `enhancement`, body `bug` | `#11 type signals: LABEL=feature LABEL_NAMES=enhancement BODY=bug DECLARES_MEETING=no RESOLVED=feature` |
| #12, no label, body `meeting` | a line with `RESOLVED=body-meeting` |
| #13, labels `bug` and `meeting`, body `chore` | a line with `LABEL=conflict LABEL_NAMES=bug,meeting BODY=out-of-set DECLARES_MEETING=yes RESOLVED=infer` |
| an issue that cannot be read | `#N type signals: unavailable`, no `RESOLVED` |
| issue number `7/../x` | `type signals: unavailable`, no request |

- **GIVEN** the block is run with only the issue number, the repository and the plugin root set
- **WHEN** it runs under bash and under `zsh -f`
- **THEN** it prints what the row says

<!-- @trace
source: idd-385-type-source
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/issue-labels.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/actionability-gate.md
tests:
  - plugins/issue-driven-dev/scripts/tests/type-source/test.sh
-->

---
### Requirement: The epic label of a bundle is looked up over REST

Before `--bundle-mode` creates the epic, `idd-issue` SHALL ask `scripts/issue-labels.py exists` whether the repository has the label `epic`, and SHALL NOT use `gh label list`. The epic carries the label only when the answer is yes. When the label does not exist, and when the lookup failed, the epic SHALL be created without it, and one line on stderr SHALL say which of the two it was.

#### Scenario: A session without GraphQL

- **GIVEN** a repository with the label `epic`, in a session where every GraphQL call fails
- **WHEN** `--bundle-mode` creates the epic
- **THEN** the epic is created with the label

##### Example: the epic label of a bundle

| Labels of the repository | Epic created with `--label epic` | stderr |
| --- | --- | --- |
| `bug`, `epic`, `feature` | yes | nothing about the label |
| `bug`, `feature` | no | the label does not exist |
| `epic-candidate`, `not-epic` | no | the label does not exist |
| the lookup fails | no | the lookup failed, not that the label is missing |

<!-- @trace
source: idd-806-rest-lookups
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/baseline-tag-remote-head/test.sh
  - plugins/issue-driven-dev/scripts/tests/baseline-tag-target/test.sh
  - plugins/issue-driven-dev/scripts/tests/bundle-epic-create/test.sh
  - plugins/issue-driven-dev/scripts/tests/baseline-tag-guard/test.sh
-->