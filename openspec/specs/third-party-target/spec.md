# third-party-target Specification

## Purpose

Defines what IDD leaves behind, and what it does not, when an issue is in a repository the user cannot write to, or when the command runs in a directory that is not a clone of the repository of the issue: where the target is remembered, which of IDD's own notes stay out of the issue, and where the local record of such an issue is kept.

## Requirements

### Requirement: One script answers where the current directory stands and whether the user may write

`scripts/target-place.py` SHALL answer two separate questions about the repository of an issue (`R`), and the skills SHALL take the answers from it and not derive them themselves.

`relation --repo R [--cwd DIR]` SHALL print one word and exit 0. There are only these four answers; no fifth is derived from them:

| answer | condition |
| --- | --- |
| `same` | the directory is inside a git work tree whose remote `origin` names `R` (letter case aside, with or without `.git`) |
| `fork` | `origin` names another GitHub repository, and GitHub reports `R` as its parent |
| `cross-a` | the directory is not inside a git work tree |
| `cross-b` | every other case: no `origin`, a URL that is not a GitHub repository, another repository that is not a fork of `R`, or a repository GitHub does not let the user read |

`access --repo R` SHALL read the repository through the REST API and print `write` when GitHub reports admin, maintain or push permission for the user, and `third-party` in every other case, including when the repository could not be read or `gh` could not be started. Only the permission decides: neither the visibility of the repository nor its owner is looked at.

`name --repo R` SHALL print `R` as `OWNER/REPO` (`HOST/OWNER/REPO` when `R` names a host) without asking GitHub. A value that is not a repository SHALL be a usage error in every subcommand: exit code 2 and nothing on stdout.

A skill SHALL ask `access` in the same Bash block that would write, and SHALL treat a helper that could not run as `third-party`.

#### Scenario: a clone of another repository

- **WHEN** `relation --repo them/up` runs in a clone whose `origin` is `mine/other`, which is not a fork
- **THEN** it prints `cross-b`

#### Scenario: the permissions cannot be read

- **WHEN** `access --repo gone/away` runs and GitHub answers HTTP 404
- **THEN** it prints `third-party`, exits 0, and stderr names the repository

##### Example: the relation of the current directory to the repository of the issue

| current directory | `relation --repo them/up` |
| --- | --- |
| not a git repository | `cross-a` |
| a clone whose `origin` is `https://github.com/them/up.git`, or a folder below its top | `same` |
| a clone whose `origin` is `git@github.com:Them/Up` | `same` |
| a clone whose `origin` is `mine/fork`, a fork of `Them/Up` | `fork` |
| a clone whose `origin` is `mine/other`, not a fork | `cross-b` |
| a clone without `origin`, with a local path as `origin`, or whose `origin` GitHub answers 404 for | `cross-b` |

- **GIVEN** the directory of the row
- **WHEN** `relation --repo them/up` runs there
- **THEN** it prints the word of the row and exits 0

##### Example: who has write access

| what GitHub reports for the repository | `access` |
| --- | --- |
| `admin: true` | `write` |
| `push: true` without admin | `write` |
| `pull: true` only, or `triage: true` without push | `third-party` |
| no `permissions` in the answer | `third-party` |
| HTTP 404, or `gh` cannot be started | `third-party`, exit 0 |

- **GIVEN** the answer of the row
- **WHEN** `access --repo <the repository>` runs
- **THEN** it prints the word of the row, and the only call it made is `gh api repos/<the repository>`


<!-- @trace
source: idd-363-cross-target-no-trace
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/references/third-party-target.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/dashboard-comment.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/target-place/test.sh
  - plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh
-->

---
### Requirement: A target is stored only in a clone or a fork of it

`idd-issue` SHALL NOT write the target of an issue into the configuration of the current directory, nor write `.git/info/exclude` there, unless `target-place.py remember --repo <target>` prints `write`. `remember` SHALL print `write` in these cases only (closed list): the relation is `same`; the relation is `fork`; or `--tracking` was given and the directory is inside a git work tree. `--tracking` is given in one case only: the directory is a clone of a repository the user cannot write to, and the user chose their own tracking repository in the third-party menu of Step 0.5.E, whose configuration stays in that clone and is excluded from git. In every other case `remember` SHALL print `skip` and one line on stderr that says this target is not remembered; `idd-issue` SHALL pass that line on, use the target for this invocation only, and treat a helper that could not run as `skip`.

Step 0.5.E of `idd-issue` SHALL NOT run its detection outside a git work tree: it SHALL print one line that asks for a target and says it is not remembered, call no GitHub API, and write nothing. A target the user names in words in the invocation SHALL be taken as `--target`.

#### Scenario: an issue for someone else's repository, filed from a folder that is not a repository

- **WHEN** `/idd-issue` runs in a folder that is not a git repository and the user names `them/up` as the target
- **THEN** the issue is created in `them/up`, no `.claude/.idd/local.json` is written in the folder, and the output has the line that the target is not remembered

##### Example: when the target is stored in the current directory

| current directory | target | `--tracking` | `remember` |
| --- | --- | --- | --- |
| a clone of `them/up` | `them/up` | no | `write` |
| a clone of `mine/fork`, a fork of `them/up` | `them/up` | no | `write` |
| not a git repository | `them/up` | no | `skip`, with the line on stderr |
| a clone of `mine/other` | `them/up` | no | `skip`, with the line on stderr |
| a clone of `them/up` | `mine/own` | yes | `write` |
| not a git repository | `mine/own` | yes | `skip` |

- **GIVEN** the directory, target and flag of the row
- **WHEN** `remember` runs
- **THEN** it prints the word of the row and exits 0; `write` prints nothing on stderr

##### Example: a folder that is not a git repository

- **GIVEN** a folder that is not inside a git work tree
- **WHEN** the Step 0.5.E block of `idd-issue` runs there, in bash, in `/bin/bash` 3.2 and in zsh
- **THEN** it exits 0 with a line that says the target is not remembered, the detection below it does not run, `gh` is not called, and nothing is made in the folder
- **AND** in a clone the detection runs as before

##### Example: the target is not stored in an unrelated directory

| current directory | target | tracking choice | the Step 0.5.F block prints |
| --- | --- | --- | --- |
| not a git repository | `them/up` | no | `remember: skip` and the line for the user |
| a clone of `mine/other` | `them/up` | no | `remember: skip` |
| a clone of `them/up` | `them/up` | no | `remember: write` |
| a clone of `them/up` | `mine/own` | yes | `remember: write` |
| a clone of `them/up` | `mine/own` | no | `remember: skip` |
| a clone of `them/up`, the helper cannot run | `them/up` | no | `remember: skip` |

- **GIVEN** the row
- **WHEN** the Step 0.5.F block runs, in bash, in `/bin/bash` 3.2 and in zsh
- **THEN** it prints what the row says
- **AND** the exclude block of the third-party clone, run outside a git work tree, fails and makes nothing


<!-- @trace
source: idd-363-cross-target-no-trace
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/references/third-party-target.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/dashboard-comment.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/target-place/test.sh
  - plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh
-->

---
### Requirement: The Clarity Surface stays out of an issue the user cannot write to

When `access` for the repository of the issue is not `write`, `idd-clarify` Step 6 SHALL NOT write the body of the issue: it SHALL print the `### Clarity Surface` block in the terminal, print one line that says the block was not written, store the block nowhere, and exit 0. With `write` the body is written as before. When `/idd-clarify` fails in Step 4.6 of `idd-issue` and `access` is not `write`, `idd-issue` SHALL NOT append the deferred placeholder to the body and SHALL NOT read the body for that write; it SHALL say in its output that the Clarity step did not complete. The Clarity gate of `idd-diagnose` is not changed by this requirement.

#### Scenario: a new issue in a repository the user can only read

- **WHEN** `/idd-issue` creates issue 9 in `them/up`, which the user can only read
- **THEN** Step 4.6 delegates to `/idd-clarify #9 --repo them/up`, the rows are shown in the terminal, and the body of issue 9 is not edited

##### Example: the Clarity Surface of an issue the user cannot write to

| repository | what the Step 6 block of `idd-clarify` does |
| --- | --- |
| `them/up`, read only | exit 0; no edit is sent; the block and its rows are printed, the rest of the body is not; a line says it was not written; no file appears below the home folder or in the current directory |
| `mine/own`, admin | the edit of the body is sent, as before |
| a repository whose permissions cannot be read | no edit is sent |
| `mine/own`, but the helper cannot run | no edit is sent |

- **GIVEN** the repository of the row and a new body that holds a `### Clarity Surface` block followed by another section
- **WHEN** the Step 6 block runs, in bash, in `/bin/bash` 3.2 and in zsh
- **THEN** the result is the one of the row

##### Example: idd-clarify failed on an issue the user cannot write to

| repository | `/idd-clarify` | what the Step 4.6 block of `idd-issue` does |
| --- | --- | --- |
| `them/up`, read only | fails | no edit is sent, `gh issue view` is not called, the output says there is no write access |
| `mine/own`, admin | fails | the deferred placeholder is appended, as before |
| `them/up` | succeeds | nothing more is sent |
| `mine/own`, multi-finding mode | not run | the step is skipped, as before |

- **GIVEN** the row, with the Skill call of the block replaced by its exit code
- **WHEN** the block runs, in bash, in `/bin/bash` 3.2 and in zsh
- **THEN** the result is the one of the row, and the Skill call of the block passes `--repo $GITHUB_REPO`


<!-- @trace
source: idd-363-cross-target-no-trace
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/references/third-party-target.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/dashboard-comment.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/target-place/test.sh
  - plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh
-->

---
### Requirement: No milestone is made in a repository the user cannot write to

Step 4.5 of `idd-issue` SHALL create a milestone and assign issues to it only when `access` for the repository is `write`. Otherwise it SHALL call no milestone API, edit no issue, and print one line with the reason. Step 3.5 (c) SHALL skip its milestone question in the same case.

#### Scenario: a document filed as several issues in someone else's repository

- **WHEN** `/idd-issue report.docx --target them/up` creates two issues and the user can only read `them/up`
- **THEN** no milestone is created in `them/up` and the output says why

##### Example: no milestone in a repository the user cannot write to

| repository | what the Step 4.5 block does |
| --- | --- |
| `them/up`, read only | the milestones API is not called, no issue is edited, one line says no milestone is made |
| `mine/own`, admin | the milestone is created and both issues are assigned to it, as before |

- **GIVEN** the repository of the row and two new issues
- **WHEN** the Step 4.5 block runs, in bash, in `/bin/bash` 3.2 and in zsh
- **THEN** the result is the one of the row


<!-- @trace
source: idd-363-cross-target-no-trace
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/references/third-party-target.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/dashboard-comment.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/target-place/test.sh
  - plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh
-->

---
### Requirement: Current Status and the dashboard stay out of an issue the user cannot write to

When `access` for the repository of the issue is not `write`, `idd-update` Step 5 SHALL NOT edit the body of the issue. It SHALL write the `## Current Status` block to the local record of the issue through `target-place.py record`, print one line that names the file and says the body was not changed, and exit 0; when the record cannot be written it SHALL exit non-zero and say so. With `write` the body is edited as before. In the same case the skills that post or update the dashboard comment (`idd-diagnose`, `idd-implement`, `idd-verify`, `idd-close`) SHALL post none, update none and store none, and SHALL say so in one line; `references/dashboard-comment.md` holds the check. Comments written for the maintainers of the repository (the Diagnosis, the implementation and verify reports) and pull requests are not affected.

The local record of an issue SHALL be the folder `.claude/.idd/<owner>/<repo>/<N>/` below the user's home folder, with owner and repository in lower case. It is outside every repository, and nothing is written in the current directory. `record --repo R --number N --name NAME` SHALL write the text on stdin to the file `NAME` in that folder, replacing it as a whole, and print the path. `NAME` SHALL be one of a closed list, which this requirement starts with `current-status.md`; any other name, and an `N` that is not an issue number, SHALL be a usage error. An empty text SHALL NOT be recorded (exit 1), and nothing SHALL be written when a symbolic link is on the way from `.claude/.idd` to the folder (exit 1).

#### Scenario: a diagnosis of an issue in someone else's repository

- **WHEN** `/idd-diagnose` finishes for issue 4199 of `them/up`, which the user can only read, and runs `idd-update`
- **THEN** the Diagnosis comment is posted as before, the body of issue 4199 is not edited, no dashboard comment is posted, and the Current Status block is in `.claude/.idd/them/up/4199/current-status.md` below the home folder

##### Example: Current Status of an issue the user cannot write to

| repository | what the Step 5 block of `idd-update` does |
| --- | --- |
| `them/up`, read only | exit 0; no edit is sent; the block is in the local record of issue 7; the output names the file; nothing is written in the current directory |
| `mine/own`, admin | the edit of the body is sent, as before; no local record |
| a repository whose permissions cannot be read | no edit is sent; the block is in the local record |

- **GIVEN** the repository of the row and a Current Status block for issue 7
- **WHEN** the Step 5 block runs, in bash, in `/bin/bash` 3.2 and in zsh, with the home folder set to a temporary folder
- **THEN** the result is the one of the row

##### Example: the local record

- **GIVEN** a home folder that is a temporary folder
- **WHEN** `record --repo Them/Up --number 4199 --name current-status.md` runs with a text on stdin, from a folder that is not a repository
- **THEN** it prints `<home>/.claude/.idd/them/up/4199/current-status.md`, the file holds the text, and nothing is written in the folder it ran in
- **AND** a second `record` replaces the file
- **AND** a name outside the closed list, a path as a name, and the numbers `0`, `042`, `4a`, `-1` and the empty one exit 2
- **AND** an empty text exits 1 and makes no file
- **AND** when `<home>/.claude/.idd/them/up` is a symbolic link to another folder, `record` exits 1 and writes nothing through it

##### Example: no dashboard comment on an issue the user cannot write to

- **GIVEN** `references/dashboard-comment.md` and the four lifecycle skills
- **WHEN** their text is read
- **THEN** the contract asks `target-place.py access` before the first post and before an update, and says a third-party issue gets none
- **AND** the dashboard step of each of the four skills says that no comment is posted without write access

<!-- @trace
source: idd-363-cross-target-no-trace
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/references/third-party-target.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/dashboard-comment.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/target-place/test.sh
  - plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh
-->

---
### Requirement: The sister sweep writes nothing into a repository the user cannot write to

When `access` for the repository of the new issue is not `write`, Step 4.7 of `idd-issue` (the linked-context sister sweep) SHALL, by default, write nothing to that repository. These are the things it does not do, and the list is closed:

1. It SHALL NOT write the `### Linked-Context Siblings Filed` block into the body of the issue. It SHALL store the block in the local record of the issue, in the file `linked-context-siblings.md`, which this requirement adds to the closed list of record names. With no candidate, no record is written.
2. It SHALL NOT create a sibling issue. The Step 5 report SHALL list each candidate as a suggestion.

A candidate SHALL be filed in that repository only after the user, in the same run and after seeing the listed candidates, said explicitly which ones to file. An earlier authorisation, a configuration, and the low-bar filing default of capability `idd-ic-r011-checkpoint` do not count. In unattended mode the skill SHALL NOT ask and SHALL NOT file. The block of the step SHALL print `sweep: write` or `sweep: third-party`, and `sweep: unattended` in addition when the run is unattended and the answer is not `write`; a helper that could not run counts as `third-party`. With `write` the step goes on as before.

#### Scenario: a sibling concern noticed while filing in someone else's repository

- **WHEN** `/idd-issue` creates issue 9 in `them/up`, which the user can only read, and the sweep finds one sibling concern
- **THEN** the body of issue 9 is not edited, no issue is created for the concern, the audit block is in `.claude/.idd/them/up/9/linked-context-siblings.md` below the home folder, and the report lists the concern as a suggestion

#### Scenario: an unattended run

- **WHEN** the same happens in an unattended run
- **THEN** nothing is asked and nothing is filed in `them/up`

##### Example: the sister sweep of an issue the user cannot write to

| repository | candidates | unattended | what the Step 4.7 block does |
| --- | --- | --- | --- |
| `them/up`, read only | one | no | prints `sweep: third-party` and not `sweep: unattended`; the audit block is in the local record of issue 9; no edit is sent; the only call to GitHub is the permission read; nothing is written in the current directory |
| `them/up`, read only | none | no | prints `sweep: third-party`; no record is made |
| `them/up`, read only | one | yes | prints `sweep: unattended` as well |
| `mine/own`, admin | one | yes | prints `sweep: write` and not `sweep: unattended`; no local record |
| permissions unreadable | one | no | prints `sweep: third-party` |

- **GIVEN** the row
- **WHEN** the Step 4.7 block runs, in bash, in `/bin/bash` 3.2 and in zsh, with the home folder set to a temporary folder
- **THEN** the result is the one of the row

##### Example: the rule of the sister sweep is written down

- **GIVEN** `references/third-party-target.md`, `references/ic-r011-checkpoint.md` and `references/working-tree-writers.md`
- **WHEN** their text is read
- **THEN** the first has a section on the sister sweep that says filing upstream needs a confirmation in the same run and never happens in unattended mode, and names `linked-context-siblings.md`
- **AND** the second lists this case as the fifth in which the default file path is not taken, and points to the first
- **AND** the third names `linked-context-siblings.md` as a record that `idd-issue` writes

---
### Requirement: The sweeps of the other skills write nothing into a repository the user cannot write to

When `access` for the repository of the issue is not `write`, these steps SHALL, by default, file no issue there and write no block of IDD's own bookkeeping there. The list is closed:

| step | not written | local record |
| --- | --- | --- |
| `idd-diagnose` Step 3.4 (`clarify now`) | `## Clarification (added during diagnose)` in the issue body | `clarification.md` |
| `idd-diagnose` Step 3.6 | sister issues; `### Sister Concerns Filed` in the Diagnosis comment | `sister-concerns.md` |
| `idd-plan` Step 2.5 | follow-up issues; `### Tangential Observations` in the plan comment | `tangential-observations.md` |
| `idd-implement` Step 5.7 | sister issues; `### Sister Bugs Filed` in the Implementation Complete | `sister-bugs.md` |
| `idd-verify` Step 5b | follow-up issues; the follow-up ledger comment | `follow-up-findings.md` |

What the maintainer is meant to read SHALL be posted as before: the Diagnosis, the Implementation Complete, the verify report and the pull request. The candidates SHALL be in the output of the skill. Filing one upstream needs what the requirement on the sister sweep of `idd-issue` needs: the user, in the same run, after seeing them; never in unattended mode.

Each step SHALL ask `target-place.py sweep --repo R --number N --name <record> [--cwd DIR]` before it files or writes, with the block it would write on standard input, redirected from a file that was written without a shell (`/dev/null` when there is none). The text of the block SHALL NOT stand in the command, in a here-document or otherwise: it can quote an issue or a comment, and a line equal to the end mark would end the data. The last line of its output SHALL be `sweep: write`, `sweep: third-party` or `sweep: unattended` (third-party, and the session of `DIR` is unattended). In the last two it SHALL have stored a block that is not empty in the local record; the five names above are added to the closed list of record names. A caller that gets no such line SHALL take it for `sweep: third-party`.

#### Scenario: an unattended run on someone else's issue

- **WHEN** `/idd-all` diagnoses, implements and verifies an issue of a repository the user can only read, and each step finds one sister concern
- **THEN** no issue is filed there, no bookkeeping block is posted, and the concerns are in the local record and in the output

##### Example: the sweeps of the other skills

- **GIVEN** the block of each of the five steps, cut out of its SKILL.md with its values filled in, in bash, `/bin/bash` 3.2 and zsh

| repository | session | last line | local record |
| --- | --- | --- | --- |
| read only | attended | `sweep: third-party` | the block as written |
| read only | unattended | `sweep: unattended` | the block as written |
| admin | attended | `sweep: write` | none |
| permissions unreadable, empty block | attended | `sweep: third-party` | none |

- **THEN** each prints and stores what the row says, and nothing is sent

##### Example: the audit text is no part of a command

- **GIVEN** an audit text with a line `IDD_SWEEP`, a line `EOF`, and lines that are shell commands
- **WHEN** the block of `idd-diagnose` Step 3.6 runs with it, in a repository the user can only read
- **THEN** none of the commands runs, and the local record holds the text as it is
- **AND** each of the five blocks takes the text from a file, and none has a here-document

<!-- @trace
source: idd-859-fix1
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-plan/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/third-party-target.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh
-->

---
### Requirement: Someone else's clone is recognised before the target is asked

Before they ask where issues go, Step 0.5.E of `idd-issue`, which runs when no configuration applies, and `idd-config init` SHALL find out what the repository of `origin` is to the user. The first match counts:

1. a fork: GitHub says that it is one, and its answer holds the `nameWithOwner` of the parent;
2. someone else's repository: the login of the user is known and is not the owner, and the permission of the user (`viewerPermission`) is none of `WRITE`, `MAINTAIN` and `ADMIN`;
3. the user's own: every other repository, so also one of an organization that the user may write to.

The permission SHALL come from the same `gh repo view` call as the answer about the fork. Outside a Claude Code cloud session, when the login is known and is not the owner, a permission that is empty or cannot be read SHALL count as none, and one line on stderr SHALL say so.

Three limits are known, outside a Claude Code cloud session:

- No fork is taken for one. `gh repo view --json parent` prints the `id`, the `name` and the `owner` of the parent and no `nameWithOwner`, so the login and the permission decide for a fork too.
- `idd-issue` writes down 2 and 3 only for a repository that GitHub says is no fork. For a fork, and when `gh repo view` fails, none of its three conditions holds, and which question comes is up to the model.
- An HTTP error is taken for a login. When `gh api user` prints nothing, because GitHub cannot be reached, the login is not known, so no repository counts as someone else's. When GitHub answers with an HTTP error, `gh` prints that answer where the login is read: it is not the owner, so the permission alone decides, also in the user's own repository.

In someone else's clone both skills SHALL ask, with the same three choices: that repository, with the warning that everybody can see the issue there; a repository of the user's own for tracking, which the user names and which neither skill makes; or no issues on GitHub, and then there is no target and the user is told that the skills which need GitHub cannot be used there. In the user's own repository `origin` SHALL be taken without a question.

The question itself is asked by the model, and no test runs it. What the two skills write down for it is compared as text: the order of the cases, that someone else's clone gets a question and the user's own repository none, the target of every choice and of the user's own repository, the warning, and what the user is told.

#### Scenario: The kind of clone decides which question comes

- **WHEN** Step 0.5.E of `idd-issue` or `idd-config init` runs in a clone of a repository that GitHub says is no fork and that the user can only read, and the login of the user is known
- **THEN** the three choices for someone else's clone are asked, and not the three choices for a fork

##### Example: whose clone it is

The login is `me`. "No case" says that none of the conditions that `idd-issue` writes down holds.

| `origin` | permission | `idd-config init` | `idd-issue` |
| --- | --- | --- | --- |
| `me/own` | `ADMIN` | the user's own | the user's own |
| `org/x` | `WRITE`, `MAINTAIN` or `ADMIN` | the user's own | the user's own |
| `them/up` | `READ` or `TRIAGE` | someone else's | someone else's |
| `org/up`, a fork of `them/up` | `READ` | someone else's | no case |
| `org/up`, a fork of `them/up` | `ADMIN` | the user's own | no case |
| `org/up`, a fork, and the answer names `them/up` as `scripts/lib/gh-rest.sh` does | `READ` or `ADMIN` | a fork | a fork |

- **GIVEN** the clone of the row, and the answers that `gh` gives there
- **WHEN** the detection of the skill and the conditions of its cases run, in bash and in `zsh -f`
- **THEN** the case is the one of the row, and nothing is on stderr

#### Scenario: A permission that cannot be read

- **WHEN** outside a Claude Code cloud session the login of the user is known, and GitHub does not say what the user may do in a repository of another owner
- **THEN** the user is told so, and the repository counts as someone else's, for `idd-issue` only when GitHub says that it is no fork

##### Example: the permission is missing

| `origin` | what is missing | `idd-config init` | `idd-issue` | line on stderr |
| --- | --- | --- | --- | --- |
| `them/up` | the permission is empty | someone else's | someone else's | yes |
| `them/up` | `gh repo view` fails | someone else's | no case | yes |
| `org/x` | `gh repo view` fails | someone else's | no case | yes |
| `me/own` | `gh repo view` fails | the user's own | no case | no |

#### Scenario: The login cannot be read

- **WHEN** `gh api user` fails
- **THEN** what `gh` printed decides: nothing leaves the login unknown, and the answer of an HTTP error counts as a login that is not the owner

##### Example: no answer and an HTTP error

| `origin` | `gh api user` | permission | `idd-config init` | `idd-issue` | line on stderr |
| --- | --- | --- | --- | --- | --- |
| `them/up` | no connection | `READ` | the user's own | the user's own | no |
| `them/up` | an HTTP error | `READ` | someone else's | someone else's | no |
| `me/own` | an HTTP error | `ADMIN` | the user's own | the user's own | no |
| `me/own` | an HTTP error | `gh repo view` fails too | someone else's | no case | yes |

---
### Requirement: The configuration of someone else's clone stays out of that repository

When the user picked a target in someone else's clone, the configuration SHALL go to `.claude/.idd/local.json` in the folder the skill runs in, and SHALL hold `"pr_policy": "never"`, because nothing shows that a branch could be pushed there. The folder `.claude/.idd/` and the older names `.claude/issue-driven-dev.local.json` and `.claude/issue-driven-dev.local.md` SHALL be written to the exclude file that `git rev-parse --git-path info/exclude` names, through `scripts/git-ignore-block.sh`; `idd-issue` and `idd-config` SHALL use the same marker, so that the file holds one block. No tracked file SHALL be changed, and so not `.gitignore` either: a change there is a change of someone else's repository. An exception is a configuration file that the repository already tracks, a known limit: it is changed, because the exclude file does not count for a tracked file.

This keeps the configuration out of sight at the top of the clone only, a known limit: the three patterns have a slash in the middle, so git reads them from the top of the work tree. They do not ignore a configuration that is written in a folder below the top, and `git status -uall` lists it unless another rule ignores it.

`idd-issue` SHALL do this only when `scripts/target-place.py remember` says `write` (requirement "A target is stored only in a clone or a fork of it").

`idd-issue` writes its configuration file from prose, which no test runs; the path and the `pr_policy` in that prose are compared as text.

#### Scenario: The configuration of someone else's clone

- **WHEN** the user picks a target in someone else's clone that tracks no configuration and ignores none by a rule of its own
- **THEN** the next run there finds the configuration; git sees no new or changed file when the skill ran at the top of the clone, and the configuration when it ran below the top

##### Example: git does not see the configuration

| Where the skill runs | What `git status -uall` lists afterwards |
| --- | --- |
| the top of the clone | nothing |
| the folder `pkg/a` of it | `pkg/a/.claude/.idd/local.json` |

- **GIVEN** a clone with a tracked `.gitignore`, and the target `me/track`
- **WHEN** the configuration of `idd-config` and the exclude call of `idd-config` or of `idd-issue` run there, in bash and in `zsh -f`
- **THEN** `git status -uall` lists what the row says
- **AND** at the top `.claude/.idd/local.json` holds `me/track` and `"pr_policy": "never"`, git ignores it and the two older names, and the exclude file holds the block once
