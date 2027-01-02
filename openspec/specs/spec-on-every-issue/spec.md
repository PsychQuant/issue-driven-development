# spec-on-every-issue Specification

## Purpose

Defines how every issue that IDD implements leaves a change in the repository's specs, whatever tier its Diagnosis records: which cases are exempt, how the spec change is produced through Spectra behind IDD's own wrappers, when the change is archived, and how each added or modified requirement is tied to an executable check. It exists so that a later change has a written requirement and a runnable check to be judged against.

## Requirements

### Requirement: The spec directory is resolved the way Spectra resolves it

Every path this capability names under `openspec/` is relative to the spec directory Spectra uses for the repository (a value in quotes is read whole; ` #` starts a comment only outside quotes), and `scripts/spec-change.py` SHALL resolve it the same way: the value of an uncommented `spec_dir:` line in `.spectra.yaml` at the top of the repository, or `openspec` when the file has no such line or does not exist. `archived` and `links` SHALL read `.spectra.yaml` at the revision they check; `preflight` SHALL read it in the working tree. A value that is absolute, empty, starts with `-` or `:`, names the repository root (`.`), or leaves the repository (a `..` component) SHALL be an `error`, not a fallback to `openspec`, and so SHALL a `.spectra.yaml` that exists but is not a regular file (a directory or a symbolic link), in the working tree or at the revision. Paths are given to git literally, never as pathspec magic.

#### Scenario: A repository initialised by Spectra 3

- **GIVEN** `.spectra.yaml` has `spec_dir: docs/spectra` and the change was archived under `docs/spectra/changes/archive/`
- **WHEN** `spec-change.py archived` runs on that revision
- **THEN** it looks under `docs/spectra/` and prints `pass`

##### Example: spec directory by .spectra.yaml

| `.spectra.yaml` at the revision | Spec directory | Result |
| --- | --- | --- |
| `spec_dir: docs/spectra` | `docs/spectra` | read there |
| `spec_dir: "docs/specs"` | `docs/specs` | read there |
| a file whose only `spec_dir` line is commented out | `openspec` | read there |
| no `.spectra.yaml` | `openspec` | read there |
| `spec_dir: /srv/specs` | not applicable | `error` |
| `spec_dir: ../specs` | not applicable | `error` |
| `spec_dir:` with no value | not applicable | `error` |
| `spec_dir: -x` | not applicable | `error` |
| `spec_dir: .` | not applicable | `error` |
| `spec_dir: "docs/my # specs"` (a ` #` inside the quotes) | `docs/my # specs` | read there |
| `spec_dir: # a comment` | not applicable | `error` |
| `spec_dir: ":(top)openspec"` | not applicable | `error` |
| a directory named `.spectra.yaml` at the revision | not applicable | `error` |
| a symbolic link named `.spectra.yaml` at the revision | not applicable | `error` |

---
### Requirement: Every implemented issue leaves a spec change or a declared exemption

When an issue is implemented, the step that finishes the implementation SHALL post a `## Implementation Complete` comment that carries the marker `<!-- idd:comment type=implementation-complete -->` and exactly one line that starts with `**Spec**:`. The line SHALL take one of four forms: `**Spec**: change <name>` followed by further names separated by commas when the issue has more than one change (each name is a Spectra change the branch archives); `**Spec**: no behaviour change`; `**Spec**: third-party clone`; or `**Spec**: declined by the repository owner`, only as requirement "The owner of a repository can decline specs once" states. The tier of the Diagnosis (Simple, Plan, Spectra or SDD-warranted) SHALL NOT decide which form is used; it decides only which steps come before the implementation. An issue whose trusted Diagnosis records the type meeting is not implemented and has no such comment.

`no behaviour change` SHALL be declared only in one of four cases, and no other case SHALL be treated as one of them because it resembles it: (a) the change touches only documentation or narrative text that nothing executes; (b) the deliverable is a one-off analysis, a script with no caller together with its report; (c) the change touches only tests or CI configuration; (d) a refactor after which, for every skill, script, hook and rule in the repository, none of these differ: the text it prints or posts, its exit code, the files it writes or deletes, the remote calls it makes, the questions it asks, and the steps it runs. A skill file, a rule file and a reference that a skill executes are not documentation: rewording one is case (d) only when every step, question, command and output of the skill stays the same. An issue that is done and left no change in the repository at all (its work was elsewhere, such as a clean-up of one machine) is case (d), and its comment SHALL also carry the line `**Repository change**: none` (capability `idd-close-routing-outcome`). `third-party clone` SHALL be declared when the session account cannot write to the repository.

Which form applies to a deliverable:

| Diagnosis | Deliverable | `**Spec**:` line |
| --- | --- | --- |
| Simple | a script prints a different message | `change idd-<N>-<slug>` |
| Plan | a helper shared by four callers returns a different value | `change idd-<N>-<slug>` |
| Spectra | a new skill | `change <name>` |
| Simple | a step of a SKILL.md is reworded so that the skill asks one question fewer | `change idd-<N>-<slug>` |
| Simple | a typo in `README.md` | `no behaviour change` (a) |
| Simple | a one-off analysis script and its report | `no behaviour change` (b) |
| Simple | a new case in an existing test suite | `no behaviour change` (c) |
| Plan | a function is split in two and every output stays the same | `no behaviour change` (d) |
| any tier, in a clone the account cannot write to | any | `third-party clone` |

`scripts/spec-change.py declared --file <comment>` SHALL read the comment and print one JSON line with `form` (`change`, `no-behaviour-change`, `third-party-clone`, `declined`, `legacy` or `invalid`) and `changes` (the names, in order). A comment without the marker and without a `**Spec**:` line is `legacy`: it was posted before this capability and is not held to it. A line inside a code fence is not read; fences are judged as for the link check (three or more backticks or tildes at any indentation, closed only by a line of the same character at least as long with nothing after it), and lines end only at `\n`, `\r\n` or `\r`. The command SHALL exit 0 for the first five forms, 1 for `invalid` and 2 when the file cannot be read.

#### Scenario: A Simple-tier fix leaves a spec change

- **GIVEN** an issue whose Diagnosis records `Simple` and whose fix changes what a script prints
- **WHEN** `idd-implement` finishes
- **THEN** the branch changes a file under `openspec/specs/` and the Implementation Complete comment carries the marker and `**Spec**: change idd-<N>-<slug>`

#### Scenario: A typo fix declares the exemption

- **GIVEN** an issue whose only change corrects a typo in `README.md`
- **WHEN** `idd-implement` finishes
- **THEN** no file under `openspec/specs/` changes and the comment carries `**Spec**: no behaviour change`

##### Example: reading the Spec line

| Comment | `form` | `changes` | Exit |
| --- | --- | --- | --- |
| marker, `**Spec**: change idd-42-fix-timeout` | `change` | `idd-42-fix-timeout` | 0 |
| marker, `**Spec**: change idd-42-fix-timeout, idd-42-fix2` | `change` | both names, in that order | 0 |
| marker, `**Spec**: no behaviour change` | `no-behaviour-change` | empty | 0 |
| marker, `**Spec**: third-party clone` | `third-party-clone` | empty | 0 |
| no marker, no `**Spec**:` line | `legacy` | empty | 0 |
| no marker, `**Spec**: no behaviour change` | `no-behaviour-change` | empty | 0 |
| marker, no `**Spec**:` line | `invalid` | empty | 1 |
| marker, two `**Spec**:` lines | `invalid` | empty | 1 |
| marker, `**Spec**: change` with no name | `invalid` | empty | 1 |
| marker, `**Spec**: change ../x` | `invalid` | empty | 1 |
| marker, `**Spec**: nothing to see` | `invalid` | empty | 1 |
| marker, the only `**Spec**:` line is inside a code fence | `invalid` | empty | 1 |
| marker, the only `**Spec**:` line is inside a four-backtick fence that also holds a three-backtick line | `invalid` | empty | 1 |
| marker, `**Spec**: no behaviour change` follows other text on the same line after U+2028 | `invalid` | empty | 1 |
| the file does not exist | no JSON line | not applicable | 2 |


<!-- @trace
source: idd-866-done-without-a-change
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/no-repo-change.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/references/agent-routing.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/no-repo-change/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
-->

---
### Requirement: Spec changes go through Spectra behind IDD wrappers

`idd-implement` SHALL be the wrapper for the Simple tier, and for a Plan-tier issue in an unattended run; `idd-plan` SHALL be the wrapper for the Plan tier in an attended run. Both SHALL follow one shared contract kept in `references/spec-wrapper.md`. Which phase of `idd-all` invokes which skill stays stated once, in the dispatch table of `skills/idd-all/SKILL.md`; this requirement constrains what the invoked skills do. A wrapper SHALL create one Spectra change per issue, named `idd-<N>-<slug>`, SHALL produce the proposal, the spec delta and the tasks through Spectra's propose workflow, and SHALL implement the tasks through Spectra's apply workflow, with the test of each Example written before the code it checks. The Implementation Plan comment (the Plan tier, or `idd-implement` Step 2) SHALL carry exactly one line that starts with `**Spec plan**:`, in one of five forms: `proposed (change <name>)`, which `idd-plan` writes before plan mode and replaces with `change <name>` once the maintainer approves; `change <name>`; `no behaviour change (<a|b|c|d>)`; `third-party clone`; or `declined by the repository owner`. Later steps read the decision from that line. `idd-implement` posts its own plan line before it proposes, and a fix round posts a plan line naming `change idd-<N>-fix<k>` before it proposes the fix change, so a run that is cut off finds a plan that names its change; in an attended Plan-tier run through `idd-plan`, the change is proposed only after `idd-plan` has written `change <name>` on approval. `scripts/spec-change.py plan --comments <file>` SHALL read it: from the comments as the REST API returns them, it takes the newest comment by an `OWNER`, `MEMBER` or `COLLABORATOR` whose body starts, after leading whitespace, with the heading `## Implementation Plan` (followed by the end of the line, a space or `(`), reads its `**Spec plan**:` line outside code fences, and prints one JSON line with `form` (`proposed`, `change`, `no-behaviour-change`, `third-party-clone`, `declined`, `none` when there is no such comment or line, or `invalid`) and `change`, exiting 0, 1 for `invalid`, or 2 when the file cannot be read. Before it proposes or posts anything, `idd-implement`, finding an open change of the issue, SHALL run that command and SHALL go on with the change only when the form is `change` with the same name; under any other form it SHALL stop and say how to go on: run `/idd-plan`, which asks what to do with the open change (requirement "An open change is shown or discarded before a plan names it") and presents the Implementation Plan for approval again. `idd-plan` does not run this check: a fixed bash block in its Step 2 SHALL look up the issue's open `idd-<N>-` change through `scripts/spec-change.py open-change`, the same command the contract's step 3 calls (it runs `spectra list --json` and `spectra list --parked --json`), and SHALL print one line that starts with `→ idd-plan change lookup: ` and ends with the name of the issue's open change, with `new` when there is none, or with `stop: ` and a reason when either list cannot be read or is not JSON. The block SHALL carry the issue number and the directory of the working tree as values of its own and check both with `scripts/block-values.py`, with no default for either. When the number was not filled in, is empty, starts with `0` or is not a decimal number, or the directory was not filled in or does not exist, the block SHALL print the `stop: ` line without running either list command: the name filter would otherwise match nothing, or another issue's change, or the changes of the directory the shell happens to be in would be read, and the issue would be reported as having no open change. When the line names an open change, `idd-plan` SHALL NOT put it into its plan before the requirement "An open change is shown or discarded before a plan names it" allows it; when the line says `stop:`, it stops. When the list of changes cannot be read, or is not JSON, the wrapper SHALL stop rather than treat the issue as having none. Invoked directly on a Plan-tier issue that has no open change, in an attended run, `idd-implement` SHALL offer `/idd-plan` before it proposes; in an unattended run, or when `idd-all` or `idd-plan` calls it, it does not ask. Having a change skips only the TaskList it would otherwise build. When Spectra's propose workflow leaves the change parked, the wrapper SHALL take it out of the parked state itself before apply, and only that change. In a run that `references/unattended-contract.md` marks as unattended, the wrapper SHALL tell Spectra's propose and apply skills not to ask questions and to record each choice they would have asked about as a line starting with `ASSUMPTION:` in the artifact. For the Simple tier the wrapper SHALL use the light form: no discuss step and no design artifact. For the Plan tier in an attended run, `idd-plan` SHALL present the Implementation Plan for approval in plan mode and SHALL NOT propose; on approval it SHALL hand the issue and the change name to `idd-implement`, which proposes in the light form and applies, as in the Simple tier. After it proposes, `idd-implement` SHALL NOT edit a plan comment whose heading is `## Implementation Plan (Plan tier)`, which is the plan the maintainer approved: it SHALL post the tasks of the change in a separate comment that starts with `## Spec tasks (change <name>)`, one task per line and without checkboxes, unless an `OWNER`, `MEMBER` or `COLLABORATOR` has already posted such a comment for that change. The newest plan, whose heading decides this, is the comment that `scripts/spec-change.py plan` reads: a plan or a `## Spec tasks` comment posted by an account without write access counts as neither. Where the newest plan is the one `idd-implement` posted itself, it replaces the list of that comment with the tasks and leaves its single `**Spec plan**:` line as it is. A new proposal is not approved in plan mode; the text of an open change is (requirement "An open change is shown or discarded before a plan names it"). A Plan-tier issue in an unattended run goes to `idd-implement` as it does today and takes the light form. For the Spectra tier the existing chain of discuss, propose and apply stays as it is, preceded by the same preflight as the other tiers; that preflight SHALL run before any check that Spectra is installed, so that a third-party clone proceeds without Spectra, and Spectra's propose skill SHALL receive the same instructions on Examples, unique titles and test markers as in the other tiers. When a Spectra-tier issue is run by hand from the hand-off that `idd-diagnose` prints, the same preflight SHALL run before `/spectra-discuss`, and the issue SHALL be closed out as the contract's steps 5 and 6 say. When the issue has a change, the checklist of its Implementation Complete comment, headed `### Checklist (synced from tasks.md)`, SHALL copy the checkbox lines of the archived `tasks.md` of each change in order; the Spectra tier posts no `### Checklist` and its checklist lives in the issue body under `## Current Status` > `### Tasks`. The preflight call SHALL turn the account's permission into `--can-write` the same way in the shared contract and in `idd-all` Phase 3b, and SHALL stop on any outcome other than `ready`, `third-party`, `declined`, and `init-openspec` and `install-spectra` as requirements "An issue that needs no spec goes on without Spectra" and "The run makes the spec directory itself" handle them. Under `init-openspec`, `idd-plan` runs neither that lookup of an open change, which Spectra refuses there, nor `spec-change.py init`. Outside the wrappers and the shared contract, no IDD skill SHALL depend on the arguments or the output of Spectra's propose or apply skills for the Simple and Plan tiers.

The preflight call, the unattended check, the unpark and `idd-plan`'s lookup of an open change are fixed bash and are checked by the Examples below. No executable check: choosing what to propose, the routing questions, posting the Spec tasks comment and the apply itself are carried out by a model that follows SKILL.md; what they leave behind is checked by the Examples of the other requirements of this capability (the Spec line, the archive, the links), and that neither a Spec tasks comment nor a plan posted by an account without write access is read as the newest plan is checked by the Example on reading the Spec plan line.

#### Scenario: A Simple issue uses the light form

- **GIVEN** an issue whose Diagnosis records `Simple`
- **WHEN** `idd-implement` runs
- **THEN** it creates the change `idd-<N>-<slug>` with a proposal, a spec delta and tasks, creates no design artifact, runs no discuss step, and applies the tasks

#### Scenario: A Plan issue keeps its approval in an attended run

- **GIVEN** an attended run and an issue whose Diagnosis records `Plan`
- **WHEN** `idd-plan` runs
- **THEN** it asks for approval of the Implementation Plan in plan mode without proposing, and only after approval hands the issue and the change name to `idd-implement`, which proposes in the light form, posts the tasks of the change in a separate `## Spec tasks` comment, leaves the approved plan comment as it is, and applies

#### Scenario: An unattended run does not stop on Spectra's questions

- **GIVEN** an unattended `/idd-all` run on a Simple issue, and a change that Spectra's propose workflow left parked
- **WHEN** the wrapper reaches apply
- **THEN** it unparks the change, and Spectra's apply skill receives the instruction not to ask whether to continue

#### Scenario: A Spectra-tier issue in a third-party clone without Spectra

- **GIVEN** a clone the session account cannot write to, no `spectra` command on PATH, and a Diagnosis that records `Spectra`
- **WHEN** `idd-all` reaches Phase 3b
- **THEN** the preflight prints `third-party` before any check for Spectra, Phase 3b does not run, and the issue is implemented on the Simple path with `**Spec**: third-party clone`

##### Example: the preflight call routes by permission and Spectra

| Permission `gh` reports | `spectra` on PATH | Spec directory | Printed status | The run |
| --- | --- | --- | --- | --- |
| `WRITE` | yes | present | `ready` | proceeds |
| `ADMIN` | no | present | `install-spectra` | stops |
| `READ` | no | absent | `third-party` | proceeds without a spec change |
| `TRIAGE` | yes | present | `third-party` | proceeds without a spec change |
| nothing (the call failed) | yes | present | `error` | stops |
| `SOMETHING_ELSE` | yes | present | `error` | stops |

##### Example: contract steps 3 and 4 run as written

| `IDD_ALL_UNATTENDED` | Parked changes | Step 3 prints | Step 4 unparks |
| --- | --- | --- | --- |
| `1` | `idd-7-x` | `unattended` | `idd-7-x` |
| unset | `idd-7-x` | `attended` | `idd-7-x` |
| unset | `idd-8-y` only | `attended` | nothing |
| unset | none | `attended` | nothing |

##### Example: reading the Spec plan line

| Comments, oldest first | `form` | `change` | Exit |
| --- | --- | --- | --- |
| an `## Implementation Plan` by an `OWNER` with `**Spec plan**: change idd-7-x` | `change` | `idd-7-x` | 0 |
| a plan with `**Spec plan**: no behaviour change (a)` | `no-behaviour-change` | empty | 0 |
| a plan with `**Spec plan**: third-party clone` | `third-party-clone` | empty | 0 |
| a plan with `**Spec plan**: proposed (change idd-7-x)` | `proposed` | `idd-7-x` | 0 |
| the owner's plan naming `idd-7-x`, then a newer `## Implementation Planning notes` comment | `change` | `idd-7-x` | 0 |
| the owner's plan naming `idd-7-x`, then a newer `## Spec tasks (change idd-7-x)` comment | `change` | `idd-7-x` | 0 |
| a plan with `**Spec plan**: rejected (change idd-7-x left parked)` | `invalid` | empty | 1 |
| the owner's plan naming `idd-7-x`, then a newer plan by a `CONTRIBUTOR` naming `idd-7-y` | `change` | `idd-7-x` | 0 |
| no Implementation Plan comment | `none` | empty | 0 |
| a plan whose only `**Spec plan**:` line is inside a code fence | `none` | empty | 0 |
| a plan with two `**Spec plan**:` lines | `invalid` | empty | 1 |
| the file is not JSON | no JSON line | not applicable | 2 |

##### Example: an open change is checked against the newest plan

| Open change of the issue | Newest plan's `**Spec plan**:` line | Step 3 prints |
| --- | --- | --- |
| none | not read | `propose` |
| `idd-7-x` | `change idd-7-x` | `go on with idd-7-x` |
| `idd-7-x` | `proposed (change idd-7-x)` | a stop that names `/idd-plan` |
| `idd-7-x` | `change idd-7-y` | a stop that names `/idd-plan` |
| `idd-7-x` | no plan comment | a stop |
| the change list cannot be read | not read | a stop, not `propose` |
| the change list is not JSON | not read | a stop, not `propose` |

##### Example: idd-plan looks up the open change of the issue

| Issue | Active changes | Parked changes | The block prints |
| --- | --- | --- | --- |
| 7 | `idd-7-x` | none | `→ idd-plan change lookup: idd-7-x` |
| 7 | none | `idd-7-x` | `→ idd-plan change lookup: idd-7-x` |
| 7 | none | none | `→ idd-plan change lookup: new` |
| 7 | `idd-7-a` | `idd-7-b` | a line that starts with `→ idd-plan change lookup: stop:` |
| 7 | `idd-70-x` | none | `→ idd-plan change lookup: new` |
| 70 | `idd-7-x` | none | `→ idd-plan change lookup: new` |
| 7 | the list command fails | none | a line that starts with `→ idd-plan change lookup: stop:` |
| 7 | none | the list command fails | a line that starts with `→ idd-plan change lookup: stop:` |
| 7 | text that is not JSON | none | a line that starts with `→ idd-plan change lookup: stop:` |
| 7 | none | text that is not JSON | a line that starts with `→ idd-plan change lookup: stop:` |
| not filled in | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| empty | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| `abc` | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| `#7` | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| `.*` | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| `07` | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| 7, the directory not filled in | `idd-7-x` where the shell is | none | a line that starts with `→ idd-plan change lookup: stop:` |
| 7, a directory that does not exist | `idd-7-x` where the shell is | none | a line that starts with `→ idd-plan change lookup: stop:` |

In every row the block prints exactly one line and does not read the issue's comments. In the first ten rows it runs only the two list commands, in the directory it carries; in the last eight, where it carries no usable issue number or directory, it runs neither.

---
### Requirement: The change is archived on the branch before verify

After apply and before `idd-verify`, the wrapper (for the Spectra tier, `idd-all`) SHALL run Spectra's verify skill for the change, SHALL archive the change with `spectra archive`, SHALL confirm that the archive landed in the working tree it is about to commit, and SHALL commit the result on the same branch, so that the commit `idd-verify` reviews contains the updated files under `openspec/specs/` and the archived change. When Spectra's verify reports a critical issue, the change SHALL NOT be archived until the issue is fixed. No archive commit SHALL be added to the default branch after the merge.

`scripts/spec-change.py archived --file <comment> --cwd <dir> --ref <rev>` SHALL answer whether every change the comment declares is archived at that revision: for each name, `openspec/changes/<name>/` is absent and exactly one directory under `openspec/changes/archive/` is named `<YYYY-MM-DD>-<name>`. It SHALL print one JSON line with `status` (`pass`, `refuse` or `error`) and the names that are not archived, and SHALL exit 0, 1 or 2 in that order. A comment whose form is `no-behaviour-change`, `third-party-clone`, `declined` or `legacy` passes; an `invalid` comment is refused.

#### Scenario: The reviewed commit carries the applied spec

- **GIVEN** a Simple-tier run whose tasks are all complete and whose Spectra verify reports no critical issue
- **WHEN** the wrapper archives the change and commits
- **THEN** `spec-change.py archived` with `--ref HEAD` prints `pass`, and `idd-verify` reviews that commit

#### Scenario: A critical issue holds the archive

- **GIVEN** Spectra's verify reports that a requirement of the change has no implementation
- **WHEN** the wrapper reads the report
- **THEN** it does not archive, and `openspec/changes/idd-<N>-<slug>/` is still present

##### Example: whether the declared changes are archived at a commit

| `**Spec**:` line | At the revision: `openspec/changes/<name>/` | At the revision: directories under `openspec/changes/archive/` | `status` | Exit |
| --- | --- | --- | --- | --- |
| `change idd-42-fix-timeout` | absent | `2026-11-10-idd-42-fix-timeout` | `pass` | 0 |
| `change idd-42-fix-timeout` | present | none for this name | `refuse` | 1 |
| `change idd-42-fix-timeout` | present | `2026-11-10-idd-42-fix-timeout` | `refuse` | 1 |
| `change idd-42-fix-timeout` | absent | none for this name | `refuse` | 1 |
| `change idd-42-fix` | absent | only `2026-11-10-idd-42-fix-timeout` | `refuse` | 1 |
| `change idd-42-a, idd-42-b` | both absent | only `2026-11-10-idd-42-a` | `refuse`, naming `idd-42-b` | 1 |
| `no behaviour change` | not read | not read | `pass` | 0 |
| `third-party clone` | not read | not read | `pass` | 0 |
| a legacy comment | not read | not read | `pass` | 0 |
| an invalid comment | not read | not read | `refuse` | 1 |
| `change idd-42-fix-timeout` | the revision does not exist | not read | `error` | 2 |


<!-- @trace
source: idd-626-owner-declines-specs
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-plan/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: Added and modified requirements carry an executable check

`scripts/spec-change.py links --base <rev>` SHALL compare the files under `openspec/specs/` at `<rev>` and at `--head` (default `HEAD`). For every requirement that is new or whose text differs between the two, it SHALL require one of two things: at least one `##### Example:` under the requirement, where each such Example has a title that is unique within its capability and a tracked file at the head revision, outside `openspec/` and not ending in `.md`, that contains the marker `spec-example: <capability> / <Example title>` (a tracked file of a submodule counts, as the paragraph "Submodules" below describes), or one of the markers of requirement "The link check reads Spectra's own test markers"; or a line under the requirement that starts with `No executable check:` followed by a reason. A requirement that does not differ SHALL NOT be checked. A marker counts only when nothing but whitespace, or the comment closer `-->` or `*/`, follows the Example title on its line. Lines inside a code fence are not read as `##### Example:` or `No executable check:` lines; a fence opened by three or more backticks or tildes, at any indentation (as inside a list item), closes only on a line of the same character, at least as long, with nothing but whitespace after it; lines end only at `\n`, `\r\n` or `\r`. A requirement heading indented by up to three spaces SHALL be read as a requirement, as Spectra reads it. Paths SHALL be read as git stores them, never in git's quoted form, so a capability whose directory name is not ASCII is checked like any other. Two requirements with the same name in one capability SHALL make the command print `error`. So SHALL a code fence at the head revision that never closes, since the requirements after it would go unchecked. Outside code fences, a heading that starts with `### Requirement` but does not have the form `### Requirement: <name>` with a non-empty name SHALL make the command print `error`, and so SHALL a head revision at which the spec directory's `specs/` holds no tracked file, and a path under the spec directory's `specs/` that is not valid UTF-8 (the reason says so and carries no text of an exception). Such a path elsewhere under the spec directory does not change the answer. The command SHALL print one JSON line with `status` (`ok`, `missing` or `error`) and a list naming each requirement or Example that lacks its check, and SHALL exit 0, 1 or 2 in that order. `--base` is required: the caller names the range, so that a run on the default branch is checked against the commit it started from. The marker ties an Example to a test by name only; whether the test exercises what the Example states is judged by the reviewers of `idd-verify`.

Submodules. The tracked files at the head revision include the tracked files of every submodule of the repository at the commit that the head revision records for it, and in the same way the files of a submodule of a submodule. The command SHALL read that recorded commit, not the commit the submodule's working tree is on. It SHALL find the submodules itself, from the entries of the head revision's tree that record a commit; it SHALL NOT rely on git's own recursion into submodules, which passes over a submodule that is not checked out without saying so; the answer SHALL be the same whether or not the git configuration turns that recursion on (`submodule.recurse`). A file of a submodule is named by the submodule's path followed by the file's path, and the two exclusions (under the spec directory, ending in `.md`) apply to that name. A submodule whose own path is under the spec directory SHALL NOT be searched and SHALL NOT count as one that could not be searched: none of its files could count. Nor SHALL a submodule be searched, or count as one that could not be searched, when its directory, after symbolic links are resolved, is the spec directory of the main repository or lies under it, whatever its path is named: a symbolic link, or another spelling of the name on a volume that does not distinguish letter case, can lead into the spec directory from a path that is not under it by name. This is decided after conditions 1 and 2 of the paragraph "Which submodules can be searched" below, and in the way of condition 2: the spec directory is one of the directories passed before the top directory is met, and directories are compared, not names. A spec directory that cannot be examined has nothing under it.

Order of the search. For each Example the command SHALL search the main repository first. When the marker is found there, the Example has its check and the command SHALL NOT run git in any submodule for it, so for a repository whose markers are all in its own files no entry that records a commit is listed and no submodule is examined, whatever its head revision records. Only when the marker is not found in the main repository are the submodules searched, and a marker found in one submodule settles the Example whatever the state of the others. When the marker of an Example is found, the Example has its check, whether or not every submodule could be searched. The submodules inside a submodule are read from a listing of every tree of its recorded commit, and that listing is made only when the outer one meets its own six conditions. Each of them is then searched whenever its own six conditions hold, also when the search of the outer one failed. When the listing fails, because a tree of the recorded commit cannot be read, the submodules inside it are unknown, even when the top tree shows them.

Which submodules can be searched. A submodule SHALL be searched only when all six of these hold: (1) its path, as the tree records it, is relative and has no empty, `.` or `..` component; (2) its directory, after symbolic links are resolved, is the top directory of the main repository or lies under it, which means that the top directory is met when going from the resolved directory to its parent directory, to the parent of that one, and so on; and no directory passed before the top directory is met (the resolved directory itself, unless it is the top directory, and each directory between the two) is one of two directories, the one that `git rev-parse --absolute-git-dir` prints and the one that `git rev-parse --git-common-dir` prints when run at the top directory (in a linked worktree these are two different directories); (3) the directory itself is not a symbolic link; (4) the directory holds an entry named `.git` of its own; (5) git, run in the directory, reports that same directory as the top of its own working tree; (6) its object store holds the recorded commit. In conditions 2 and 5 directories are compared, not names: two paths name the same directory when the operating system reports the same device and the same inode for both, however each path is spelled (on a volume that does not distinguish letter case, for one, a path written in another letter case names the same directory). A directory on the way up that cannot be examined (one that does not exist, for one) is passed over: it is neither the top directory nor one of the two. The two directories of condition 2 are a closed list: no other directory is refused under that condition. No git directory of a submodule is added to the list: when the git directory of a submodule is itself one of the two, or lies under one of them, condition 2 applies to it as written, and otherwise a directory inside it is searched when the six conditions hold. The top directory is not compared with the two, so when the top directory is one of them, or lies inside one of them, neither it nor the directories under it are refused for that reason. A directory that resolves to the top directory itself meets condition 2. The command SHALL NOT run git in a directory that fails any of the first four: a directory of ordinary tracked files can be shaped like a git directory, and git would read, and act on, the configuration it holds. Nor SHALL it run git in the directory of any submodule when git is older than 2.45, the first version that honours `GIT_NO_LAZY_FETCH`, or when the version cannot be read: a submodule for which the first four hold then counts as one that could not be searched. In the directory of a submodule the command SHALL run git with `safe.bareRepository` set to `explicit`, with lazy fetching turned off (`GIT_NO_LAZY_FETCH=1`), and with the variables `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`, `GIT_ALTERNATE_OBJECT_DIRECTORIES` and `GIT_COMMON_DIR` removed from the environment it inherited. Before it searches a submodule the command SHALL ask git which objects of the recorded commit (its trees and the contents of its files) the object store lacks or cannot open, without fetching any: an object whose file is present but cannot be opened (for example an empty file) counts as lacking. A submodule is searched even when some are lacking, and a file that counts, found by a search that ran to its end (exit code 0 or 1), settles the Example. What a search printed before it ended with another exit code SHALL NOT be used, so that the answer for one state of the repository is the same on every run. When no file that counts is found in it, the submodule counts as one that could not be searched if its object store lacks an object of the recorded commit, if the search exits with a code other than 0 or 1, or if the trees of the recorded commit cannot all be listed. What git writes to its error stream SHALL NOT change whether a submodule counts as searched, nor the reason reported for it. In the main repository a search that exits with a code other than 0 or 1 is `error`, as before; its reason is `git grep failed: ` followed by the first 200 characters of what git wrote to its error stream, also as before.

What is reported. When the marker is not found and every submodule was searched, the Example is reported as lacking its check, as before. When it is not found and at least one submodule could not be searched, the command SHALL print `error` and name the first such Example it meets, the submodules that could not be searched and the reason for each: an Example whose candidate files were not all read is not reported as lacking its check. The submodules are named by path, in the order of their paths and joined by `; `; a submodule of a submodule is named by its path under the outer one; when more than five could not be searched, the first five are named and the number of the others is stated; a path longer than 200 characters is cut to its first 200 followed by `...`. The reason is one of six: the path leaves the repository (conditions 1 and 2); the submodule is not checked out (conditions 3 and 4, or git names another directory as the top); git is older than 2.45 (stated also when its version cannot be read); git refused to open it (the git command of condition 5 fails); the recorded commit is not in its object store (condition 6); the recorded commit could not be read (its object store lacks or cannot open an object of it, or the search or the listing of its trees failed). The reason given for a submodule SHALL NOT carry text from git's error stream. The path of a submodule that is not valid UTF-8 is handled like any other path, and the command still prints one JSON line. A repository whose head revision records no submodule is searched in its own tracked files only: none of the rules for submodules changes its answer.

#### Scenario: An Example without a test is reported

- **GIVEN** a range that adds a requirement with one Example titled `status by exit code` to the capability `local-ci-gate`
- **AND** no tracked file outside `openspec/` contains `spec-example: local-ci-gate / status by exit code`
- **WHEN** `spec-change.py links` runs on that range
- **THEN** it prints `status` `missing`, names that Example, and exits 1

##### Example: what the link check reports

| Requirement in the range | Examples | Marker at the head revision | `No executable check:` line | `status` |
| --- | --- | --- | --- | --- |
| added | one | in `scripts/tests/x/test.sh` | absent | `ok` |
| added | one | absent | absent | `missing` |
| added | one | only in a file under `openspec/` | absent | `missing` |
| added | one | only in a file ending in `.md` | absent | `missing` |
| added | none | not applicable | absent | `missing` |
| added | none | not applicable | present, with a reason | `ok` |
| added | none | not applicable | present, with nothing after the colon | `missing` |
| added | one, with no title | not applicable | absent | `missing` |
| added | two with the same title as an Example elsewhere in the capability | present | absent | `missing` |
| changed | two | present for one, absent for the other | absent | `missing` |
| unchanged, with no Example | none | not applicable | absent | `ok` |
| removed in the range | not applicable | not applicable | not applicable | `ok` |
| no file under `openspec/specs/` differs | not applicable | not applicable | not applicable | `ok` |
| added | one | only a marker naming a longer title that starts with this one | absent | `missing` |
| added, under the heading `### Requirement Missing colon` | not applicable | not applicable | not applicable | `error` |
| any; `openspec/specs/` holds no tracked file at the head revision | not applicable | not applicable | not applicable | `error` |
| added, its only `##### Example:` line inside a code fence | none outside fences | not applicable | absent | `missing` |
| added, its only `No executable check:` line inside a code fence | none | not applicable | only inside a fence | `missing` |
| added, after a fence of four backticks that a line of three backticks does not close | its Example inside that fence | not applicable | absent | `missing` |
| added, under the heading `  ### Requirement: Alpha` (two leading spaces) | none | not applicable | absent | `missing` |
| added, its only `No executable check:` line inside a fence indented four spaces in a list item | none | not applicable | only inside that fence | `missing` |
| added, in a capability whose directory name is not ASCII (`中文能力`) | none | not applicable | absent | `missing` |
| added, in a capability whose directory name holds a double quote (`quo"te`) | none | not applicable | absent | `missing` |
| added, in a capability whose directory name is not valid UTF-8 | not applicable | not applicable | not applicable | `error`, with a reason that says so |
| added; a tracked path under the spec directory but outside `specs/` is not valid UTF-8 | one | in `scripts/tests/x/test.sh` | absent | `ok` |
| added; a tree of the head revision outside the spec directory cannot be read | one | absent | absent | `error`; the reason is `git grep failed: ` followed by the first 200 characters of what git wrote to its error stream |
| added twice with the same name in one capability | not applicable | not applicable | not applicable | `error` |
| any, after a code fence that never closes | not applicable | not applicable | not applicable | `error` |
| `--base` names a revision that does not exist | not applicable | not applicable | not applicable | `error` |
| `--base` is not given | not applicable | not applicable | not applicable | usage error, exit 64 |

##### Example: markers in submodules

| Where the marker of the Example is at the head revision | Submodules recorded at the head revision | `status` |
| --- | --- | --- |
| in a tracked file of a submodule, at the commit the head revision records | one, checked out | `ok` |
| in a tracked file of a submodule of a submodule | both checked out | `ok` |
| in a tracked file of a submodule whose path holds a space | one, checked out | `ok` |
| only in the recorded commit of a submodule whose working tree is on a later commit without it | one, checked out | `ok` |
| only in a later commit of a submodule, which its working tree is on, not in the recorded commit | one, checked out | `missing` |
| only in a file of a submodule that ends in `.md` | one, checked out | `missing` |
| nowhere | one, checked out | `missing` |
| nowhere in the main repository | one, not checked out | `error`, naming the Example and the submodule's path |
| in a tracked file of the main repository | one, not checked out | `ok` |
| nowhere in the main repository | one, checked out, whose object store lacks the recorded commit | `error`, naming the Example and the submodule's path |
| in a tracked file of the main repository | one, checked out, whose object store lacks the recorded commit; `submodule.recurse` is true in the repository's git configuration | `ok` |
| nowhere in the main repository | one, checked out, whose object store lacks the recorded commit; `submodule.recurse` is true in the repository's git configuration | `error`, naming the Example and the submodule's path |
| only in the recorded commits of two submodules | two, neither checked out | `error`, naming the Example and both paths, joined by `; ` |
| only in a submodule of a submodule | the outer one checked out, the inner one not | `error`, naming the Example and the inner submodule by its path under the outer one |
| only in a tracked file of a submodule that is mounted under `openspec/` | one, checked out | `missing` |
| in a tracked file of the main repository | one whose path is not valid UTF-8, not checked out | `ok` |
| nowhere | one whose path is not valid UTF-8, not checked out | `error` on one JSON line, exit 2 |
| in a tracked file of the main repository | one, checked out, holding the recorded commit but not the tree of that commit | `ok` |
| nowhere in the main repository | one, checked out, holding the recorded commit but not the tree of that commit | `error`, naming the Example and the submodule's path, with no text from git's error stream |
| nowhere | one, checked out, whose object store lacks the content of one file of the recorded commit | `error`, naming the Example and the submodule's path, with no text from git's error stream |
| nowhere | one, checked out, whose recorded commit records a second submodule; at that second path the working tree holds ordinary files shaped like a git directory (`HEAD`, `config`, `objects/`, `refs/`) and no `.git` entry, and that `config` names a command to run | `error`, naming the second path as not checked out; the command named in that `config` does not run |
| in a tracked file of the main repository | the same two, with the same files at the second path | `ok`; no git command runs in the directory of a submodule, and the command named in that `config` does not run |
| only in a repository outside the main repository, at a path with a `..` component that the head revision's tree records as a submodule | that one | `error`, naming the path as one that leaves the repository; the same answer when nothing is at that outside path |
| only in a repository outside the main repository, reached through a symbolic link in the working tree that is part of a recorded submodule path | that one | `error`, naming the path as one that leaves the repository |
| in a tracked file of a submodule whose path ends in a space | one, checked out | `ok` |
| nowhere | one, not checked out, mounted under `openspec/` | `missing` |
| only in a tracked file of a submodule | one, checked out elsewhere inside the working tree of the main repository, whose own directory is a symbolic link to that checkout | `error`, naming the Example and the submodule's path as not checked out |
| in a tracked file of a submodule | one, checked out; the variable `GIT_DIR` is set to the git directory of the main repository | `ok` |
| only in the recorded commits of seven submodules | seven, none checked out | `error`, naming the Example, the first five paths in order and the number of the other two |
| nowhere | one whose directory holds a `.git` entry that git cannot open | `error`, naming the Example and the submodule's path as one git refused to open |
| nowhere | one whose directory holds an empty `.git` directory and, beside it, ordinary files shaped like a git directory (`HEAD`, `config`, `objects/`, `refs/`) whose `config` names a command to run | `error`, naming the submodule's path as one git refused to open; the command named in that `config` does not run |
| in a tracked file of the main repository | one, checked out as a partial clone that never fetched the file contents of the recorded commit | `ok`; nothing is fetched into the submodule |
| nowhere | one, checked out as a partial clone that never fetched the file contents of the recorded commit | `error`, naming the Example and the submodule's path; nothing is fetched into the submodule |
| nowhere | one, not checked out, whose path is longer than 200 characters | `error`, naming the first 200 characters of the path followed by `...` |
| in a tracked file of one submodule | two; the one with the marker checked out, the other not | `ok` |
| only in a file ending in `.md` of a submodule | one, checked out, whose object store lacks the content of another file of the recorded commit | `error`, naming the Example and the submodule's path |
| only in a tracked file of a submodule | one whose `.git` entry git opens, with the working tree of that git directory set to the parent directory, so that git names the parent as the top | `error`, naming the Example and the submodule's path as not checked out |
| only in a submodule of a submodule | three recorded paths: `a`, checked out; its own submodule `a/inner`, not checked out; and `a-b`, not checked out | `error`, naming `a-b` before `a/inner` |
| nowhere | one, at a path with a `.` component that the head revision's tree records | `error`, naming the path as one that leaves the repository |
| in a tracked file of a submodule | one, checked out; the six variables named above are all set to the git directory, working tree, index and object store of the main repository | `ok` |
| only in the recorded commit of a submodule, which the checked-out submodule's own object store lacks | one, checked out; the variable `GIT_ALTERNATE_OBJECT_DIRECTORIES` names an object store that holds that commit | `error`, naming the Example and the submodule's path, with the recorded commit as not in its object store |
| only in a submodule of a submodule, checked out and complete | the outer one checked out, its object store lacking the content of one unrelated file of its recorded commit | `ok` |
| nowhere | the same two | `error`, naming the Example and the outer submodule's path only, with its recorded commit as one that could not be read |
| in a tracked file of one submodule | two; the other one is not checked out and comes first in the order of the paths | `ok` |
| in a tracked file that counts, of a submodule whose object store lacks the content of another file of the recorded commit | one, checked out | `ok` |
| nowhere | one, checked out, holding every object of the recorded commit; git writes to its error stream during the search (`GIT_TRACE=1`) | `missing` |
| only in a tracked file of a submodule | one, checked out; git reports a version older than 2.45, or one that cannot be read | `error`, naming the Example and the submodule's path with git as older than 2.45; no git command runs in the directory of the submodule |
| in a tracked file of the main repository | one, checked out; git reports a version older than 2.45 | `ok` |
| nowhere | one, checked out, whose object store holds a damaged copy of the content of one file of the recorded commit (the object file is present and is not a compressed object, so the search ends with exit code 128) | `error`, naming the Example and the submodule's path, with its recorded commit as one that could not be read |
| only in a tracked file of a submodule; the object that holds the content of that file is present but empty (zero bytes); depending on its version, git either skips the file and ends the search with exit code 0 or 1, or ends the search with exit code 128 | one, checked out | `error`, naming the Example and the submodule's path, with its recorded commit as one that could not be read |
| nowhere | one, checked out, holding every object of the recorded commit; one of its tracked files has a name with a carriage return followed by `?` | `missing` |
| in a tracked file of a submodule | one, checked out, whose object store holds a damaged copy of the content of another file, so that the search ends with exit code 128 | `error`, naming the Example and the submodule's path, with its recorded commit as one that could not be read; the same answer on each of three runs |
| only in a submodule of a submodule, checked out and complete | the outer one checked out, its object store lacking a tree below the top of its recorded commit | `error`, naming the Example and the outer submodule's path only, with its recorded commit as one that could not be read |
| nowhere | one, checked out; the object that holds the content of one file is damaged in its body, so that git lists it and opens it, and the search ends with exit code 128 | `error`, naming the Example and the submodule's path, with its recorded commit as one that could not be read |
| only in a repository placed inside the git directory of the main repository, reached through a symbolic link in the working tree that is part of a recorded submodule path | that one | `error`, naming the path as one that leaves the repository; git is not run in that directory |
| only in a repository placed inside the git directory of the main repository; the command runs in a linked worktree whose top directory holds the main repository, and a symbolic link in that worktree that is part of a recorded submodule path leads into that git directory | that one | `error`, naming the path as one that leaves the repository; git is not run in that directory |
| only in a repository placed inside the git directory of a submodule whose `.git` entry is a directory, reached through a symbolic link in that submodule that is part of a submodule path its recorded commit records | the outer one, checked out, and that one | `ok` |
| in a tracked file of a submodule | one, checked out; the git directory of the main repository was made apart from its working tree and the top directory lies inside it | `ok` |
| only in an earlier commit of the main repository, which the head revision records as a submodule at a path that a symbolic link in the working tree leads back to the top directory | that one | `ok` |
| in a tracked file of a submodule that is checked out inside the working tree and reached through a symbolic link in the working tree that is part of its recorded path; the link's target names the top directory in another letter case, on a volume that does not distinguish letter case | that one | `ok` |
| in a tracked file of a submodule | one, checked out; the directory it is checked out in differs from the recorded path in letter case only, on a volume that does not distinguish letter case, and git, run there, names the directory as it is named on disk | `ok` |
| only in a repository outside the top directory, reached through a symbolic link in the working tree that is part of a recorded submodule path; the link's target names that outside directory in another letter case, on a volume that does not distinguish letter case | that one | `error`, naming the path as one that leaves the repository; git is not run in that directory |
| only in a repository placed inside the git directory of the main repository, reached through a symbolic link in the working tree that is part of a recorded submodule path; the link's target names the top directory in another letter case, on a volume that does not distinguish letter case | that one | `error`, naming the path as one that leaves the repository; git is not run in that directory |
| only in a tracked file of a submodule whose recorded path names the spec directory in another letter case, so that its directory lies under `openspec/`, on a volume that does not distinguish letter case | one, checked out | `missing`; git is not run in that directory |
| only in a tracked file of a submodule that is checked out under `openspec/` and reached through a symbolic link in the working tree that is part of its recorded path | that one | `missing`; git is not run in that directory |


<!-- @trace
source: idd-754-links-spectra-scenario
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/spec-change.py
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: A fix after a verify round goes through the same wrapper

A fix made after a verify round SHALL leave the specs agreeing with the behaviour on the same branch. When the fix adds or modifies a requirement, it SHALL be made as a further Spectra change of the same issue, named `idd-<N>-fix<k>` where `k` is the number of the verify round, through the same wrapper in the light form, archived before the next verify round; the next Implementation Complete comment SHALL list every change of the issue on its `**Spec**:` line. When a requirement that states the behaviour already exists with an Example, the fix SHALL add or correct the test that carries the Example's marker and needs no further change. When verify finds that a `no behaviour change` declaration does not hold, the fix SHALL create the issue's first change, named `idd-<N>-<slug>`, through the same wrapper, SHALL post an Implementation Plan whose `**Spec plan**:` line names that change before the propose, so that an interrupted run finds it, SHALL archive it before the next verify round, and the next Implementation Complete comment SHALL declare `change <name>`. A fix for a Blocking finding SHALL leave a requirement that states the property the finding showed was violated, with an Example whose test fails on the commit before the fix.

What a fix round leaves:

| Finding | Before the fix | The fix round leaves | Further change |
| --- | --- | --- | --- |
| Blocking: the behaviour is wrong and no requirement states it | no requirement | an added requirement, an Example, a test that failed before the fix | `idd-<N>-fix<k>` |
| Blocking: the behaviour is wrong; a requirement states it and has no Example | a requirement with no Example | the requirement gains an Example, and its test | `idd-<N>-fix<k>` |
| Blocking: the behaviour is wrong; a requirement and an Example state it | the test is missing or does not check it | the corrected test with the marker | none |
| a lower finding whose fix changes behaviour that no requirement states | no requirement | an added or modified requirement, an Example, a test | `idd-<N>-fix<k>` |
| HIGH: a `no behaviour change` declaration does not hold | no change | the issue's first change, archived; the next comment declares it | `idd-<N>-<slug>` |
| a finding fixed by wording in documentation only | not applicable | no spec change | none |

No executable check: whether a requirement states the violated property, and whether its test failed before the fix, are judged by the reviewers of the next verify round; the link check of the fix round's range covers the added requirement.

#### Scenario: A Blocking finding becomes a requirement with a check

- **GIVEN** verify round 2 reports as Blocking that a script exits 0 on a failed lookup, and no requirement states its exit codes
- **WHEN** the fix round runs
- **THEN** the branch gains the archived change `idd-<N>-fix2` whose requirement states the exit code, with an Example and a test that fails on the commit before the fix, and the new Implementation Complete comment lists both changes

---
### Requirement: A repository without Spectra stops and a third-party clone proceeds

Before a wrapper creates any artifact or commit for an implementation, it SHALL run `scripts/spec-change.py preflight --cwd <dir> --can-write <yes|no>`, which prints one JSON line with `status`. Spectra's command is `spectra` (the desktop app) or `spxa` (the npm package `@kaochenlong/spxa`); the preflight SHALL count either one on PATH as Spectra, except as requirement "A missing Spectra command names its cause" states for an installed desktop app. `third-party` (the session account cannot write to the repository): the wrapper SHALL NOT create `openspec/`, SHALL NOT install anything, SHALL implement the issue as it was implemented before this capability, and SHALL declare `**Spec**: third-party clone`. `declined` (requirement "The owner of a repository can decline specs once"): the wrapper SHALL proceed as for `third-party`, with that requirement's declaration. `linked-worktree` (the working tree is a git linked worktree, where Spectra writes into the main working tree): the wrapper SHALL stop before it creates anything, and SHALL print the reason. `install-spectra` (neither command on PATH, or the command found cannot print the text of the skills the wrapper follows, as requirement "Spectra's skills are followed from their own text when the session lacks them" states) and `init-openspec` (no `openspec/` directory): the wrapper SHALL first decide whether the issue needs a spec, as requirement "An issue that needs no spec goes on without Spectra" states; when it does, the wrapper SHALL, under `init-openspec`, make the directory itself as requirement "The run makes the spec directory itself" states, and SHALL, under `install-spectra`, stop before it creates anything and print the reason and how to install Spectra; `install-spectra` stops unless the install step of requirement "An attended run installs spxa after the person agrees once" installs `spxa` and the preflight run again prints `ready`. `error` (the directory is not a git repository, `.spectra.yaml` cannot be read, or it names a spec directory that is absolute, empty, starts with `-` or leaves the repository): the wrapper SHALL stop and report it. The wrapper SHALL also stop when the command prints nothing, prints something that is not one JSON line, prints a status not named here, or prints a status with an exit code that does not belong to it. `ready`: the wrapper proceeds. The command SHALL exit 0 for `ready`, `third-party` and `declined`, 1 for `linked-worktree`, `install-spectra` and `init-openspec`, and 2 for `error`. The wrapper SHALL pass `--can-write yes` only when the account's permission on the repository reads as write, maintain or admin, and `--can-write no` only when it reads as read, triage or none; when the permission cannot be read, the wrapper SHALL stop before it runs the preflight.

#### Scenario: The maintainer's own repository has no Spectra

- **GIVEN** a repository the session account can write to and neither `spectra` nor `spxa` on PATH
- **WHEN** `idd-implement` starts on a Simple-tier issue that changes behaviour in an unattended run
- **THEN** preflight prints `install-spectra`, the wrapper stops with the message, and no commit is made

##### Example: preflight by write access and Spectra state

| `--can-write` | Linked worktree | Spectra's command on PATH | `openspec/` exists | `status` | Exit |
| --- | --- | --- | --- | --- | --- |
| `no` | no | `spectra` | yes | `third-party` | 0 |
| `no` | yes | none | no | `third-party` | 0 |
| `yes` | yes | `spectra` | yes | `linked-worktree` | 1 |
| `yes` | no | none | yes | `install-spectra` | 1 |
| `yes` | no | none | no | `install-spectra` | 1 |
| `yes` | no | `spectra` | no | `init-openspec` | 1 |
| `yes` | no | `spectra` | yes | `ready` | 0 |
| `yes` | no | `spxa` only | yes | `ready` | 0 |
| `yes` | no | `spxa` only | no | `init-openspec`, the message names `spec-change.py init` and `spxa init` | 1 |
| `yes` | `--cwd` is not a git repository | any | any | `error` | 2 |
| `yes` | no | `spectra` | yes, but `.spectra.yaml` cannot be read | `error` | 2 |
| a value other than `yes` or `no` | any | any | any | usage error | 64 |


<!-- @trace
source: idd-503-init-by-the-run
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: Close requires the issue's change to be archived

`idd-close` SHALL fetch the issue's comments with `gh api --paginate`, SHALL choose the Implementation Complete comment with `spec-change.py ic` (requirement "One way to choose the Implementation Complete comment"), and SHALL run `spec-change.py archived` on it with `--ref` set to the default branch as the remote has it. It SHALL close the issue only when the command prints `pass`. On `refuse` it SHALL stop and name the changes that are not archived or the fault in the `**Spec**:` line; on `error` it SHALL stop and say the default branch could not be read. For a comment that declares a change, it SHALL first ask `spec-change.py archive-ref` which branch to read (requirement "A repository without a remote can opt into its local default branch"). When the answer is `remote` and `has_remote` is not exactly true (false when the repository has no remote at all; missing or not a boolean when the answer cannot be trusted), it SHALL stop without fetching and say that the repository has no remote, with the reason `archive-ref` gave; git would otherwise read a local path named `origin` as the remote. When the answer is `remote` and `has_remote` is true, it SHALL read the default branch by fetching it from the remote and checking the commit that fetch returned, and SHALL stop when `gh repo view` cannot name the default branch or the fetch fails; the reason it prints SHALL then include the reason `archive-ref` gave for answering `remote`, so that a repository meant for the local branch whose entry was not found says why. When the answer is `local`, it SHALL check the commit `archive-ref` returned for the configured branch, not `HEAD`, SHALL NOT fetch, and SHALL print that a local ref was used, with the branch, the commit and the entry's key, and without the configuration file's path. When the answer is `error`, or `archive-ref` prints nothing a JSON reader can take, it SHALL stop and print the reason. For any other comment the default branch is not read, since `archived` answers from the comment alone. When the comments cannot be fetched or `ic` exits 2, it SHALL stop and say the comments could not be read; it SHALL NOT treat that as an issue with no Implementation Complete comment. An issue with no Implementation Complete comment is not held to this rule. A retroactive close (`idd-close --retroactive`, for an issue that is already closed) skips this gate, as it skips the gates before it.

#### Scenario: An unarchived change holds the close

- **GIVEN** an Implementation Complete comment with the marker and `**Spec**: change idd-42-fix-timeout`
- **AND** `openspec/changes/idd-42-fix-timeout/` still exists on the default branch
- **WHEN** `idd-close` runs its gates
- **THEN** it does not close the issue and says the change is not archived

#### Scenario: A repository without a remote, opted in

- **GIVEN** the code repository has no remote and the IDD configuration above it maps the repository's path to `{"ref": "local", "branch": "master"}`
- **AND** the change is archived on `master`
- **WHEN** `idd-close` runs its gates
- **THEN** the gate passes without fetching and prints the local branch and commit it checked

##### Example: the close gate reads the default branch

| Newest Implementation Complete comment | On the default branch | Close gate |
| --- | --- | --- |
| marker, `**Spec**: change idd-42-fix-timeout` | the change is archived | passes |
| marker, `**Spec**: change idd-42-fix-timeout` | archived on the issue's branch only, not yet merged | stops, naming the change |
| marker, no `**Spec**:` line | not read | stops, naming the missing line |
| no marker, no `**Spec**:` line | not read | passes |
| the issue has no Implementation Complete comment | not read | passes |
| the comments could not be fetched | not read | stops, saying the comments could not be read |
| marker, `**Spec**: change idd-42-fix-timeout` | the default branch cannot be fetched | stops, saying the default branch could not be read |
| marker, `**Spec**: no behaviour change` | the default branch cannot be fetched | passes; the branch is not read |
| marker, `**Spec**: change idd-42-fix-timeout` | the remote's default branch dropped the archive, the local tracking ref did not move | stops, naming the change |
| marker, `**Spec**: change idd-42-fix-timeout` | no remote; the configuration opts the repository into its local `master`, where the change is archived | passes; prints `local ref master@<commit>` |
| marker, `**Spec**: change idd-42-fix-timeout` | no remote; the configuration opts in, the change is not archived on `master` | stops, naming the change |
| marker, `**Spec**: change idd-42-fix-timeout` | no remote; opted into `master`; `HEAD` is on the issue's branch, where the change is archived, and `master` does not have it | stops, naming the change |
| marker, `**Spec**: change idd-42-fix-timeout` | no remote and no `spec_archive` entry for the repository | stops, saying the default branch could not be read |
| marker, `**Spec**: change idd-42-fix-timeout` | the repository has a remote and the configuration opts it into `local` | stops and prints the reason |
| marker, `**Spec**: change idd-42-fix-timeout` | no remote and no entry; a directory named `origin` beside it holds a repository whose default branch has the change archived | stops, saying the repository has no remote; nothing is fetched |

---
### Requirement: One way to choose the Implementation Complete comment

`scripts/spec-change.py ic --comments <file>` SHALL read the comments of an issue as GitHub's REST API returns them (one JSON array, or several arrays one after another as `gh api --paginate` prints them) and SHALL print the body of the newest comment whose `author_association` is `OWNER`, `MEMBER` or `COLLABORATOR` and whose body starts, after leading whitespace, with the marker `<!-- idd:comment type=implementation-complete -->` or with `## Implementation Complete` not directly followed by an ASCII letter, a digit, `_` or `-`. It SHALL print nothing when no comment qualifies. The author association stands in for write access: the comments API does not report a commenter's permission, and a member or collaborator can lack write access to the repository. A comment whose body is not a string is not chosen. The command SHALL exit 0 in both cases and 2, printing nothing, when the file cannot be read, is empty, is not such JSON, or nests too deeply to read. `idd-verify` and `idd-close` SHALL choose the comment with this command and with no other selection.

#### Scenario: The newest trusted comment wins

- **GIVEN** an Implementation Complete comment by the owner, and a later one by a member
- **WHEN** `spec-change.py ic` reads the comments
- **THEN** it prints the member's comment

##### Example: choosing the Implementation Complete comment

| Comments, oldest first | Printed | Exit |
| --- | --- | --- |
| an Implementation Complete by an `OWNER`, then one by a `MEMBER` | the `MEMBER`'s body | 0 |
| an Implementation Complete by a `COLLABORATOR`, then one by a `CONTRIBUTOR` | the `COLLABORATOR`'s body | 0 |
| a body that starts with the marker, by an `OWNER` | that body | 0 |
| a body that starts with a blank line and then the marker, by an `OWNER` | that body | 0 |
| an Implementation Complete, then `## Implementation Completeness review`, both by an `OWNER` | the first body | 0 |
| an Implementation Complete, then `## Implementation Complete (auto-posted …)`, both by an `OWNER` | the second body | 0 |
| a `## Diagnosis` by an `OWNER` only | nothing | 0 |
| no comments | nothing | 0 |
| two pages printed one after the other, the newest Implementation Complete on the second | the comment on the second page | 0 |
| the file does not exist | nothing | 2 |
| the file is not JSON | nothing | 2 |
| the file is empty | nothing | 2 |
| JSON nested a hundred thousand arrays deep | nothing | 2 |

---
### Requirement: A repository without a remote can opt into its local default branch

`spec-change.py archive-ref --cwd <dir>` SHALL decide which branch the spec checks read for the repository that holds `<dir>`. The repository's path is its main working tree: for a linked worktree (its git directory differs from the common git directory), the first worktree `git worktree list --porcelain` lists; when that entry is bare, the linked worktree's own top level; when that entry is the common git directory itself, git does not record where the main working tree is (a repository whose git directory was made apart with `--separate-git-dir` under a name other than `.git`, or a submodule), so no key is guessed and the answer is `remote`, with a reason saying the main working tree is not recorded; a git directory made apart under the name `.git` is reported by git as the directory that holds it, and that directory is then the key, since git treats it as a working tree of the same repository; otherwise (not a linked worktree) its top level, including a repository made with `--separate-git-dir`. It SHALL find the IDD configuration by walking up from that path, the way the skills walk up: at each directory below `/`, `.claude/.idd/local.json` first and then `.claude/issue-driven-dev.local.json`, stopping after the home directory, and SHALL use the first file found. The key it looks up is that path relative to the directory that holds the configuration's `.claude/` directory, with both paths resolved through symbolic links. A key in the file SHALL match when it names the same path after `.` and `..` segments and trailing `/` are normalised; `.` names the directory of the configuration itself; a key that is empty, only `/`, or has leading or trailing whitespace matches nothing. When the repository's own path cannot be written as a key (it has leading or trailing whitespace), the answer is `remote`; it SHALL NOT fall back to `.`. Reasons name the configuration file by its path relative to the repository, not by an absolute path. It SHALL print one JSON line and exit as follows:

- `remote` (exit 0), with a `reason`, when no configuration file is found; when the file found cannot be read as a JSON object (it is empty, `null`, not JSON, not valid UTF-8, or nested too deeply; a UTF-8 byte order mark is read as usual); when the file has no `spec_archive` field or the field is `null`; when `spec_archive` has no entry for the key; or when the repository's path cannot be written as a key. Every `remote` answer carries `has_remote`, true when the repository has a remote; callers read the default branch as the remote has it only when it is true, and a repository without any remote stops there, with this reason.
- `local` (exit 0), with `branch`, `ref` (the commit `refs/heads/<branch>` points at, whatever `HEAD` is), `config` and `key`, when exactly one entry matches the key, it is `{"ref": "local", "branch": "<name>"}`, the repository has no remote, and the branch exists.
- `error` (exit 2), with a `reason`, when `spec_archive` is not an object; when more than one key matches, including the same key written twice; when `spec_archive` itself, or a key of the matching entry, is written twice in the file (duplicates are found while the file is parsed, never by a marker kept in the data, so no key the file holds can imitate one); when the matching entry is not an object, its `ref` is not `local`, or its `branch` is missing, not a string, or not a valid branch name (`git check-ref-format --branch` must accept it unchanged, so revision syntax such as `master~1` or `master@{0}` is refused); when the repository has a remote; when the branch does not exist; or when `<dir>` is not inside a git repository.

A repository has a remote when `git remote` lists a name for which a `url`, a `pushurl` or a `vcs` (a remote helper) is set in the git configuration it reads, whatever its value (an empty or blank `url` counts), or a legacy `remotes/<name>` or `branches/<name>` file in its git directory; a `remote` section without either (for example a global `remote.origin.prune`) does not count. The repository having a remote turns an entry into an error, not a silent `remote`, so that an entry written for a repository without a remote cannot outlive the reason it was written for.

`spec-change.py link-base --cwd <dir> --issue <N>` SHALL give the base of the link check (`spec-change.py links --base`) in local mode. It SHALL resolve the configuration as `archive-ref` does first, and print `remote` (exit 0) or the same `error` (exit 2) when `archive-ref` would, without reading `<N>`. In local mode it SHALL print `ok` (exit 0) with `base` and `from`: the commit of the baseline tag when that tag exists and is an ancestor of `HEAD` other than `HEAD` itself (`from: baseline-tag`); otherwise the parent of the oldest commit in the history of `HEAD` whose message names issue `<N>`: `#<N>` with no letter, digit, `_`, `/` or `-` right before the `#`, the rule of `references/pr-issue-matching.md`, or `<owner>/<repo>#<N>` where `<owner>/<repo>` is the configuration's `github_repo` (letter case ignored), the form a commit in a separate code repository uses for the issue repository's issues; in both forms no digit follows the number (`from: first-commit`). When that oldest commit has no parent, `base` SHALL be git's empty tree for the object format of the repository, which `links` SHALL accept as `--base` so that the files of the root commit are in the range; `links` accepts no other tree. `<owner>/<repo>#<N>` for any other repository does not count. The baseline tag is the configuration's `auto_tag.baseline_format` with `{N}` replaced by `<N>`, or `idd-<N>-baseline` when that field is absent, not a string containing `{N}`, or does not give a valid tag name. Commit messages SHALL be read so that no byte a message can hold hides a commit, with signature display turned off, the output encoding fixed to UTF-8 whatever `i18n.logOutputEncoding` says, and `HEAD` separated from paths, and every commit and parent read SHALL be a hexadecimal object id. It SHALL print `error` (exit 2) when neither base exists, or when `<N>` is not a positive integer written in digits; an empty `<N>` is a usage error (exit 64), like any empty argument of `spec-change.py`. It SHALL NOT fall back to `merge-base` with the branch: on a direct-commit run that is `HEAD` itself, and the range would be empty.

`references/spec-wrapper.md` step 5 SHALL ask `link-base` first, with the issue number taken from `NUMBER`, or from `N` when `NUMBER` is empty, and SHALL use its `base` when it prints `ok`, SHALL keep the fetch of the default branch when it prints `remote` with `has_remote` true, SHALL stop without fetching when it prints `remote` with `has_remote` not exactly true, saying the repository has no remote, and SHALL stop with the reason when it prints `error` or nothing a JSON reader can take, without also printing the message about a failed fetch. When the fetch of the default branch fails it SHALL stop with the message about a failed fetch and add `link-base`'s reason when there is one. `references/config-protocol.md` SHALL document the `spec_archive` field, the key, and why an entry is accepted only for a repository without a remote.

#### Scenario: An entry for a repository that later gained a remote

- **GIVEN** a configuration entry `{"ref": "local", "branch": "master"}` for a repository
- **AND** a remote was added to that repository afterwards
- **WHEN** `archive-ref` runs for it
- **THEN** it prints `error` and names the remote, instead of reading the local branch

##### Example: how a spec_archive entry resolves

| Configuration found | Entry for the repository's path | Repository | `archive-ref` |
| --- | --- | --- | --- |
| none | — | no remote | `remote` |
| a file without `spec_archive` | — | no remote | `remote` |
| `spec_archive` names another path only | — | no remote | `remote` |
| `spec_archive` names this path | `{"ref": "local", "branch": "master"}` | no remote, `master` exists | `local`, `master` and its commit |
| `spec_archive` names this path as `./sub/` | `{"ref": "local", "branch": "master"}` | no remote, `master` exists | `local` |
| `spec_archive` names this path | `{"ref": "local", "branch": "master"}` | has a remote `origin` | `error`, naming the remote |
| `spec_archive` names this path | `{"ref": "local", "branch": "trunk"}` | no remote, no branch `trunk` | `error` |
| `spec_archive` names this path | `{"ref": "remote", "branch": "master"}` | no remote | `error` |
| `spec_archive` names this path | `{"ref": "local"}` | no remote | `error` |
| `spec_archive` is a list | — | no remote | `error` |
| the file is not JSON | — | no remote | `remote`, saying the file could not be read |
| the file is empty, or holds `null` | — | no remote | `remote` |
| the file starts with a UTF-8 byte order mark | `{"ref": "local", "branch": "master"}` | no remote, `master` exists | `local` |
| `spec_archive` names this path as `sub` and as `./sub/` | both `{"ref": "local", "branch": "master"}` | no remote | `error`, more than one entry |
| `spec_archive` names this path | `{"ref": "local", "branch": "master~1"}` | no remote | `error`, not a branch name |
| `spec_archive` names this path as ` sub` | `{"ref": "local", "branch": "master"}` | no remote | `remote` |
| `spec_archive` names this path | `{"ref": "local", "branch": "master"}` | no remote; the global git configuration has `[remote "origin"]` with only `prune = true` | `local` |
| `spec_archive` names the main working tree | `{"ref": "local", "branch": "master"}` | asked from a linked worktree of it | `local` |
| the new file without `spec_archive`, the legacy file beside it with an entry | — | no remote | `remote` (the new file wins) |
| a file above the home directory with an entry | — | no remote | `remote` (not read) |
| `spec_archive` has `.` | `{"ref": "local", "branch": "master"}` | another repository below, whose directory name ends in a space | `remote` (no fallback to `.`) |
| `spec_archive` names this path twice, written as the same key | `{"ref": "local", "branch": "master"}` | no remote | `error`, more than one entry |
| `spec_archive` names this path | `{"ref": "local", "branch": "master"}` | its only remote has a `pushurl` and no `url` | `error`, naming the remote |
| `spec_archive` names this path | `{"ref": "local", "branch": "master"}` | a legacy `remotes/origin` file in its git directory | `error`, naming the remote |
| `spec_archive` names this path | `{"ref": "local", "branch": "master"}` | made with `--separate-git-dir` | `local`, keyed by its top level |
| `spec_archive` names the linked worktree's own path; the main working tree was made with `--separate-git-dir meta.git` | `{"ref": "local", "branch": "master"}` | asked from that linked worktree; no remote | `remote`, `has_remote` false, saying the main working tree is not recorded |
| `spec_archive` names `store`; the main working tree was made with `--separate-git-dir store/.git` | `{"ref": "local", "branch": "master"}` | asked from a linked worktree; no remote | `local`, keyed by `store`, at the same repository's `master` |
| `spec_archive` names the linked worktree's own path; the main repository is bare | `{"ref": "local", "branch": "master"}` | asked from that linked worktree; no remote | `local`, keyed by its own path |
| `spec_archive` names this path | `{"ref": "local", "branch": "master"}` | its only remote has the `url` ` ` (a blank) | `error`, naming the remote |
| `spec_archive` names this path | `{"ref": "local", "branch": "master"}` | its only remote has an empty `url` | `error`, naming the remote |
| `spec_archive` written twice at the top level | — | no remote | `error`, more than one entry |
| `spec_archive` names this path | `{"ref": "local", "branch": "master", "branch": "master"}` | no remote | `error`, more than one entry |
| `spec_archive` names this path, and the file also holds a key that looks like an internal marker | `{"ref": "local", "branch": "master"}` | no remote | `local` |
| `"spec_archive": null` | — | has a remote | `remote` |
| `spec_archive` names this path | `{"ref": "local", "branch": "master"}` | its only remote has a `vcs` and no `url` | `error`, naming the remote |
| none | — | no remote | `remote`, `has_remote` false |

##### Example: where the local link check starts

| Repository (opted into local `master`) | `link-base --issue 14` |
| --- | --- |
| tag `idd-14-baseline` on an ancestor of `HEAD` | `ok`, the tag's commit, `from: baseline-tag` |
| no tag; commits `base`, `a (#14)`, `b (Refs #14)` | `ok`, the commit `base`, `from: first-commit` |
| no tag; the only commit naming a 14 says `#142` | `error` |
| no tag; the first commit with `#14` is the root commit | `ok`, the empty tree, `first-commit` |
| the repository is not opted in | `remote` |
| the repository is not opted in, `--issue abc` | `remote` |
| no tag; commits `base`, `see o/r#14`, `x#14`, `fix (#14)` | `ok`, the parent of `fix (#14)` |
| tag `idd-14-baseline` on a commit that is not an ancestor of `HEAD`; commits `base`, `a (#14)` | `ok`, the commit `base`, `from: first-commit` |
| `auto_tag.baseline_format` is `start-{N}`, tag `start-14` on an ancestor | `ok`, that tag's commit, `from: baseline-tag` |
| no tag; a commit before `a (#14)` has the byte 0x1e in its message | `ok`, the parent of `a (#14)` |
| `github_repo` is `o/issues`; no tag; commits `base`, `see other/r#14`, `fix (O/ISSUES#14)` | `ok`, the parent of `fix (O/ISSUES#14)` |
| tag `idd-14-baseline` on `HEAD` itself; commits `base`, `a (#14)` | `ok`, the commit `base`, `from: first-commit` |
| `log.showSignature` is on and a commit before `a (#14)` is signed | `ok`, the parent of `a (#14)` |
| a file named `HEAD` at the repository's top level; no tag; commits `base`, `a (#14)` | `ok`, the commit `base` |
| `i18n.logOutputEncoding` is `UTF-16`; no tag; commits `base`, `a (#14)` | `ok`, the commit `base` |

---
### Requirement: spec-change.py reads the repository that holds --cwd

Every subcommand of `scripts/spec-change.py` that takes `--cwd` (`archived`, `links`, `preflight`, `archive-ref`, `link-base`) SHALL read the repository whose top level `git rev-parse --show-toplevel` reports for `--cwd`, and SHALL take that path exactly as git prints it, removing only the one line ending git appends (the name of the directory can itself end in a space or a newline). A top level whose name ends in whitespace is that directory, never a sibling directory whose name lacks the whitespace.

#### Scenario: A top level whose name ends in whitespace

- **GIVEN** two repositories side by side, `odd ` (with a trailing space) and `odd`
- **WHEN** a subcommand runs with `--cwd` inside `odd `
- **THEN** it reads `odd `

##### Example: a top level whose name ends in whitespace

| Repositories | Command | Result |
| --- | --- | --- |
| `odd ` has the change archived, the sibling `odd` does not | `archived --cwd 'odd ' --ref HEAD` | `pass` |
| `odd ` alone, with the change archived | `archived --cwd 'odd ' --ref HEAD` | `pass` |
| `odd ` has a spec added on a branch without an Example, the sibling `odd` has none | `links --base <its base> --cwd 'odd '` | `missing` |
| `pf ` has an `openspec/` directory, the sibling `pf` does not | `preflight --cwd 'pf ' --can-write yes` | `ready` |
| `pf ` alone, with an `openspec/` directory | `preflight --cwd 'pf ' --can-write yes` | `ready` |
| `nl` followed by a newline has the change archived, the sibling `nl` does not | `archived` with `--cwd` that directory, `--ref HEAD` | `pass` |
| `sp ` (its name ends in a space) holds an added requirement with its marker in a tracked test file, and has the declared change archived; `copy` is the same repository under a name that does not end in a space | `links` with `--cwd` at each | `ok` for both, with the same JSON line and exit code |
| the same two repositories | `archived` with `--cwd` at each, `--ref HEAD` | `pass` for both, with the same JSON line and exit code |
| the same two repositories | `preflight` with `--cwd` at each, `--can-write yes` | `ready` for both, with the same exit code |
| the same repository under a name that ends in a line feed, and `copy` | `links` with `--cwd` at each | `ok` for both, with the same JSON line and exit code |
| the same two repositories | `archived` with `--cwd` at each, `--ref HEAD` | `pass` for both, with the same JSON line and exit code |
| the same two repositories | `preflight` with `--cwd` at each, `--can-write yes` | the same `status` and exit code for both |

---
### Requirement: Change metadata carries no author address

`spec-change.py scrub-authors --cwd <dir>` SHALL read every `.openspec.yaml` under `<spec dir>/changes/` (the spec directory resolved as for the other subcommands, from the working tree) that is untracked or differs from HEAD, and in each SHALL rewrite a `created_by:` or `archived_by:` line whose value ends in an angle-bracketed part containing `@` (written by Spectra as `<name> <<address>>`) to the field and whatever precedes that part. Every other line, and every file without such a line, SHALL stay byte-identical, and a `.openspec.yaml` that matches HEAD SHALL not be changed. A file whose staged copy differs from HEAD SHALL be staged again after it is rewritten, so the index keeps no address. It SHALL read and check every file before it rewrites any, so that an error found while reading leaves every file unchanged, and an error while writing or staging SHALL name the files already rewritten. Only the working copy is read; a staged copy whose working copy is deleted or already has no address is not checked, and a working copy whose bytes match HEAD SHALL be left unchanged even when its staged copy differs. The files read are those `git status` reports as untracked or changed. Ignored files and symbolic links are not read, and neither is a file `git status` does not report (marked assume-unchanged, or equal to HEAD after line-ending conversion), since `git add` does not take it either. A missing `<spec dir>/changes/`, or a symbolic link there, has nothing to scan, and SHALL give `ok` with an empty `cleaned` list before `git status` is read; a file under a symbolically linked directory below it is not read. A `.openspec.yaml` with a merge conflict, a directory under `<spec dir>/changes/` that cannot be read, or a HEAD copy that cannot be read SHALL be an error, found before any file is rewritten. After staging a rewritten file again it SHALL read the staged copy back; a copy it cannot read, a copy that is not UTF-8, and an address there SHALL each be an error with its own reason. Lines are split at CR, LF and CRLF only, and a byte-order mark before the first line is kept. A rewrite SHALL replace the file with a new one, so a hard link to the old file keeps its bytes. It SHALL print one JSON line: `{"status": "ok", "cleaned": [<paths relative to the repository top, sorted>]}` with exit 0, or `{"status": "error", "reason": <why>}` with exit 2 when the repository, the spec directory or one of the files cannot be read, or a file is not UTF-8. The spec wrapper SHALL run it at step 3, after the change is created, or when step 3 goes on with an open change, and before anything is committed; at step 4, after any unpark and before `spectra-apply`, because `spectra park` moves a change out of the working tree, where step 3's run does not see it; and at step 5, after `spectra archive` and before the archive commit; it SHALL print the paths it cleaned and SHALL stop on any result other than `ok`. `idd-implement` and `idd-all`, where they restate the close-out order, SHALL list it between the archive check and the archive commit; `idd-all` SHALL run it after its own call to `spectra-propose` and before its call to `spectra-apply`; and `idd-implement`, where it restates step 4, SHALL name it after the unpark and before `spectra-apply`. The subcommand does not look at the repository's visibility.

#### Scenario: An address in new change metadata is removed

- **WHEN** scrub-authors runs on a repository whose untracked change metadata holds an address
- **THEN** the field keeps the name, the address is gone, other lines are unchanged and the report lists the file

##### Example: lines of change metadata before and after

Each row is the only line of interest in an untracked `openspec/changes/c/.openspec.yaml` that also holds `schema: spec-driven` and `created_with: claude`.

| Line before | Line after | File listed in `cleaned` |
| --- | --- | --- |
| `created_by: t <t@example.test>` | `created_by: t` | yes |
| `archived_by: t <t@example.test>` | `archived_by: t` | yes |
| `created_by: t` | `created_by: t` (file byte-identical) | no |
| `created_by: a <b> c <x@example.test>` | `created_by: a <b> c` | yes |
| `created_by: t <no-address>` | `created_by: t <no-address>` (file byte-identical) | no |
| `owner: t <t@example.test>` | `owner: t <t@example.test>` (file byte-identical) | no |
| `created_by: A` U+2028 `B <t@example.test>` | `created_by: A` U+2028 `B` | yes |
| a byte-order mark, then `created_by: t <t@example.test>` as the first line | the byte-order mark, then `created_by: t` | yes |

#### Scenario: Only metadata that differs from HEAD is read

- **WHEN** scrub-authors runs on a repository with committed, modified and untracked change metadata
- **THEN** it rewrites the untracked and modified files and leaves the unchanged committed ones, and a repository it cannot read is an error

##### Example: which files scrub-authors reads

| File | State | Result |
| --- | --- | --- |
| `openspec/changes/new-x/.openspec.yaml` with an address | untracked | rewritten, listed |
| `openspec/changes/archive/2026-01-01-old/.openspec.yaml` with an address | committed and unchanged | unchanged, not listed |
| `openspec/changes/archive/2026-01-02-y/.openspec.yaml` without an address, then an address added in the working tree | committed, modified | rewritten, listed |
| `docs/spectra/changes/z/.openspec.yaml` with an address, in a repository whose `.spectra.yaml` says `spec_dir: docs/spectra` | untracked | rewritten, listed |
| `openspec/changes/s/.openspec.yaml` with an address | staged | rewritten, listed, and its staged copy holds no address |
| `openspec/changes/a/.openspec.yaml` with an address, beside `openspec/changes/b/.openspec.yaml` that is not UTF-8 | both untracked | `{"status": "error", …}` with no `cleaned` list, exit 2, and `a` unchanged |
| `openspec/changes/a/.openspec.yaml` with an address, beside `openspec/changes/b/.openspec.yaml` that cannot be read (mode 000; skipped when the suite runs as root) | both untracked | `{"status": "error", …}` with no `cleaned` list, exit 2, and `a` unchanged |
| `openspec/changes/a/.openspec.yaml` with an address, beside a directory `openspec/changes/d/` that cannot be read (mode 000; skipped as root) | untracked | `{"status": "error", …}`, exit 2, and `a` unchanged |
| `openspec/changes/m/.openspec.yaml` committed with an address, a staged copy without it, and the working copy restored to HEAD's bytes | staged, working copy matches HEAD | unchanged, not listed, and the staged copy unchanged |
| `openspec/changes/c/.openspec.yaml` with a merge conflict between two addresses | unmerged | `{"status": "error", …}`, exit 2, and the file unchanged |
| `openspec/changes/h/.openspec.yaml` with an address, a hard link to the committed `openspec/changes/archive/2026-01-01-old/.openspec.yaml` | untracked | `h` rewritten and listed; the committed file keeps its bytes |
| `openspec/changes/..draft/.openspec.yaml` with an address (a directory whose name starts with two dots) | untracked | rewritten, listed |
| `openspec/changes/n/.openspec.yaml` committed with bytes that are not UTF-8, a staged UTF-8 copy, and the working copy restored to HEAD's bytes | staged, working copy matches HEAD | `ok`, not listed |
| `openspec/changes/f/.openspec.yaml` with an address, staged, in a repository whose clean filter for that file puts `<t@example.test>` back after `created_by: t` | staged | `{"status": "error", …}`, exit 2 |
| a repository whose spec directory has no `changes/` | — | `ok`, `cleaned` empty |
| `openspec/changes/c/.openspec.yaml` staged and marked assume-unchanged, after which `openspec/changes` becomes a symbolic link to a directory outside the repository holding `c/.openspec.yaml` with an address | staged | `ok`, `cleaned` empty, and the file outside unchanged |
| `openspec/changes/d/.openspec.yaml` staged and marked assume-unchanged, after which `openspec/changes/d` becomes a symbolic link to a directory outside holding `.openspec.yaml` with an address | staged | `ok`, and the file outside unchanged |
| `notes/.openspec.yaml` with an address | untracked, outside the spec directory | unchanged, not listed |
| `--cwd` a directory that is not a git repository | — | `{"status": "error", …}`, exit 2 |

#### Scenario: The wrapper runs it before its commits

- **WHEN** the spec wrapper is read
- **THEN** step 3 runs scrub-authors after the change is created, also on the branch that goes on with an open change, and before any commit; step 4 runs it after the unpark and before `spectra-apply`; and step 5 runs it after `spectra archive` and before the archive commit

##### Example: the wrapper's calls to scrub-authors

- **GIVEN** plugins/issue-driven-dev/references/spec-wrapper.md
- **WHEN** the sections "## 3. Propose", "## 4. Apply" and "## 5. Close-out" are read
- **THEN** each contains `spec-change.py" scrub-authors --cwd "$CWD"`, the row for `go on with <名稱>` in section 3 names `scrub-authors`, in section 4 that call comes after the line that runs `spectra unpark` and before the line that calls `spectra-apply`, and in section 5 it comes after the line that runs `spectra archive` and before the line that commits `chore: archive`

#### Scenario: The skills that restate the close-out order include it

- **WHEN** idd-implement and idd-all are read
- **THEN** each line that restates the close-out order lists scrub-authors between the archive and the commit, and idd-all runs it after its own propose

##### Example: the close-out order restated by idd-implement and idd-all

- **GIVEN** plugins/issue-driven-dev/skills/idd-implement/SKILL.md and plugins/issue-driven-dev/skills/idd-all/SKILL.md
- **WHEN** every line that holds both `spectra archive` and `→ commit` is read, and the section "#### Step 3b.3: Propose" of idd-all is read
- **THEN** there are three such lines, each names `scrub-authors` after `spectra archive` and before `→ commit`; the Step 3b.3 section contains `spec-change.py" scrub-authors --cwd "$CWD"`; in the Step 3b.4 section that call comes before `Skill(skill="spectra-apply"`; and the idd-implement line that holds both `spectra unpark` and `spectra-apply` names `scrub-authors` between them

---
### Requirement: A missing Spectra command names its cause

When the session account can write to the repository and the preflight finds neither `spectra` nor `spxa` on PATH, or finds the desktop app installed while `spectra` is not on PATH, it SHALL print `install-spectra` with exit 1 and a message that begins with `install Spectra` and names exactly one of these causes, checked in this order. This is a closed list; no other cause SHALL be added by analogy:

1. On macOS, the desktop app is installed (a `Spectra.app` directory in `/Applications`) and `spectra` is not on PATH: the message SHALL say how to link the app's command `Spectra.app/Contents/MacOS/spectra` into a directory on PATH, and SHALL NOT offer npm. This holds even when `spxa` is on PATH.
2. Windows: the message SHALL say that IDD does not install Spectra on Windows, SHALL NOT announce that it will, and SHALL name the command `npm install -g @kaochenlong/spxa@latest` for the person to run.
3. Any other system than macOS or Linux, or a processor other than x64 or arm64: the message SHALL say that the npm package has no build for this platform.
4. `node` is not on PATH: the message SHALL say that Node.js 22.14 or newer is needed.
5. `node --version` does not print a version, including output that is not UTF-8 text: the message SHALL say so.
6. The version is older than 22.14: the message SHALL name the version found and 22.14.
7. `npm` is not on PATH: the message SHALL say so.
8. Otherwise: the message SHALL name the command `npm install -g @kaochenlong/spxa@latest`, say that installing it accepts Spectra's licence with the licence's address, and say that an unattended run does not install it; the JSON SHALL carry `"install": "npm"`.

Only cause 8 SHALL carry the `install` field with the value `npm`; the others SHALL carry `"install": ""`. None of these messages SHALL name an issue: they are read in other repositories, where the same number is another issue. The same SHALL hold for the warning that `idd-all` Step 0.35 prints when neither command is on PATH. On Linux the message SHALL NOT name `brew`. On macOS the messages of causes 4 to 8 SHALL also name the desktop app and `brew install --cask spectra-app`. Linux with a C library other than glibc is not told apart: npm fails there, and the install step stops on that. The preflight SHALL accept `--platform <system>-<processor>` and `--appdir <directory>` for tests, which replace the detected platform and `/Applications`; a wrapper SHALL NOT pass them.

#### Scenario: A Linux machine with Node.js and npm

- **GIVEN** a repository the account can write to on Linux x64, Node.js 22.14.0 and npm on PATH, and neither `spectra` nor `spxa`
- **WHEN** the preflight runs
- **THEN** it prints `install-spectra` with `"install": "npm"` and a message that names the npm command and does not name `brew`

##### Example: why Spectra cannot be installed here

| `--platform` | `Spectra.app` in `--appdir` | `spxa` | `node --version` prints | `npm` | `install` | The message contains | The message does not contain |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `darwin-arm64` | yes | no | `v22.14.0` | yes | (empty) | `Spectra.app/Contents/MacOS/spectra`, `ln -s` | `npm install` |
| `darwin-arm64` | yes | yes | `v22.14.0` | yes | (empty) | `Spectra.app/Contents/MacOS/spectra` | `npm install` |
| `darwin-arm64` | no | no | `v22.14.0` | yes | `npm` | `npm install -g @kaochenlong/spxa@latest`, `LICENSE`, `brew install --cask spectra-app` | |
| `linux-x64` | yes | no | `v24.1.0` | yes | `npm` | `npm install -g @kaochenlong/spxa@latest` | `brew` |
| `linux-x64` | no | no | (no `node`) | yes | (empty) | `Node.js 22.14` | `brew`, `npm install -g` |
| `linux-arm64` | no | no | `v22.13.9` | yes | (empty) | `22.13.9`, `22.14` | `brew` |
| `linux-x64` | no | no | `abc` | yes | (empty) | `did not print a version` | `brew` |
| `linux-x64` | no | no | the bytes `ff fe` followed by `v22.14.0` | yes | (empty) | `did not print a version` | `brew` |
| `linux-x64` | no | no | `v22.14.0` | no | (empty) | `npm` is not on PATH | `brew` |
| `windows-x64` | no | no | `v22.14.0` | yes | (empty) | `does not install it on Windows`, `npm install -g @kaochenlong/spxa@latest` | `brew`, `yet` |
| `linux-riscv64` | no | no | `v22.14.0` | yes | (empty) | `no build for this platform` | `brew` |

Every row prints `install-spectra`, exits 1, prints one JSON line, and its message begins with `install Spectra` and holds no `#` followed by a digit.

#### Scenario: idd-all warns before the preflight runs

- **GIVEN** a repository the account can write to, and neither `spectra` nor `spxa` on PATH
- **WHEN** Step 0.35 of `idd-all` runs
- **THEN** it warns that the command is missing, names no issue, and the run goes on

##### Example: the early warning names no issue

| `CLAUDE_CODE_REMOTE` | The warning begins with |
| --- | --- |
| (not set) | `⚠ spectra CLI not on PATH` |
| `true` | `⚠ spectra command not found in this cloud session` |

In both rows the step exits 0 and no line it prints holds `#` followed by a digit.

---
### Requirement: An attended run installs spxa after the person agrees once

The preflight block of `references/spec-wrapper.md` step 1, and its copy in `idd-all` Step 3b.0, SHALL check the printed status against the exit code (`ready` and `third-party` with 0, `linked-worktree`, `install-spectra` and `init-openspec` with 1, `error` with 2), and SHALL print a line that begins with `✗ spec preflight:`, and no `→ spec preflight:` line, when they do not belong together or the output is not one line holding one JSON object with a string `status`; a single object spread over two lines does not pass. The wrapper SHALL stop on that line. When the status is `install-spectra` with exit 1 and `install` is `npm`, the block SHALL print `→ spectra install: ask` in an attended run and `→ spectra install: not in an unattended run` in an unattended one (as `is_unattended` decides). When the helper that holds `is_unattended` cannot be loaded, or `is_unattended` reports a stale or unreadable marker, the block SHALL print a line that begins with `✗ spectra install:` instead of asking, and the wrapper SHALL stop. Otherwise it SHALL print no `→ spectra install:` line.

On `→ spectra install: ask` the wrapper SHALL ask the person once whether to install Spectra's command with npm, saying that installing accepts Spectra's licence. On no, it SHALL stop with the preflight's message. When the person cannot be asked (a headless run such as `claude -p`, or no way to ask) or does not answer, that SHALL count as no. On yes, it SHALL run the contract's install block in one Bash call, with the command written in the contract and not one taken from the preflight's output: `npm install -g @kaochenlong/spxa@latest`, followed by a line that begins with `✗ spectra install:` and names npm's exit code when npm fails. On that line the wrapper SHALL stop. When npm succeeds, the wrapper SHALL run the preflight block once more and SHALL go on only on `ready` or the stops of the table; on `install-spectra` it SHALL stop and say that npm finished but `spxa` is not on PATH. It SHALL NOT ask a second time. An unattended run, a run with no `→ spectra install:` line, and a third-party clone SHALL NOT run npm. The install SHALL NOT make a link, write a state file or run the installed command.

#### Scenario: The person agrees and npm puts spxa on PATH

- **GIVEN** an attended run in a repository the account can write to, on Linux with Node.js 22.14 and npm, and no Spectra command
- **WHEN** the preflight block prints `→ spectra install: ask`, the person agrees, and npm installs `spxa` into a directory on PATH
- **THEN** the preflight block run again prints `→ spec preflight: ready`

##### Example: the install step as written

| Run | Preflight before | npm | Printed after the install block | Preflight again |
| --- | --- | --- | --- | --- |
| attended | `install-spectra`, `install` `npm` | exits 0 and puts `spxa` on PATH | nothing that begins with `✗` | `ready` |
| attended | `install-spectra`, `install` `npm` | exits 3 | `✗ spectra install: npm failed (exit 3); stopping` | not run |
| attended | `install-spectra`, `install` `npm` | exits 0, `spxa` not on PATH | nothing that begins with `✗` | `install-spectra` |
| unattended (`IDD_ALL_UNATTENDED=1`) | `install-spectra`, `install` `npm` | not run | `→ spectra install: not in an unattended run` | not run |
| attended | `install-spectra`, no `node` | not run | no `→ spectra install:` line | not run |
| the helper cannot be loaded | `install-spectra`, `install` `npm` | not run | a line that begins with `✗ spectra install:`, no `ask` | not run |
| a stale unattended marker | `install-spectra`, `install` `npm` | not run | a line that begins with `✗ spectra install:`, no `ask` | not run |

The contract SHALL hold `npm install -g @kaochenlong/spxa@latest` in exactly one bash block, and `idd-all` Step 3b.0 and `idd-implement` SHALL send `install-spectra` to that step.

##### Example: status and exit that do not go together

| Preflight prints | Exit | The block prints `✗ spec preflight:` and no `→ spec preflight:` line |
| --- | --- | --- |
| `{"status": "ready", "message": ""}` | 0 | no |
| `{"status": "ready", "message": ""}` | 1 | yes |
| `{"status": "install-spectra", "message": "x"}` | 0 | yes |
| `{"status": "error", "message": "x"}` | 2 | no |
| two JSON lines with `ready` | 0 | yes |
| `not json` | 1 | yes |
| `{"status": "ready",` and `"message": ""}` on two lines | 0 | yes |

Both the contract's block and `idd-all` Step 3b.0's block give these answers.

---
### Requirement: Every Spectra call takes spxa when spectra is absent

Every bash block of the plugin that runs Spectra's command SHALL choose it in the same Bash call before the first call: the executable `spectra` when it is on PATH, otherwise the executable `spxa`, found with `type -P` so that an alias or a function named `spectra` is not taken, and SHALL run that path. These are the contract's steps 3 and 4, the archive of step 5, `idd-plan`'s change lookup, and `idd-all` Step 0.35, Step 3b.0.5 and the tasks lookup of Step 3b. Prose that names a `spectra` subcommand SHALL be read the same way, as the contract states once. When only `spxa` is on PATH, the args of every call to `spectra-discuss`, `spectra-propose`, `spectra-apply` and `spectra-verify` SHALL end with the line the contract gives for it, because the text of those skills names `spectra`.

#### Scenario: Only the npm package is installed

- **GIVEN** `spxa` on PATH and no `spectra`
- **WHEN** the contract's steps 3 and 4 run on an issue whose change `idd-7-x` is parked
- **THEN** step 3 reads the change list through `spxa` and step 4 unparks `idd-7-x` through `spxa`, also when an alias named `spectra` is defined

##### Example: contract steps 3 and 4 with only spxa

| Parked changes | Step 3 reads the list | Step 4 unparks |
| --- | --- | --- |
| `idd-7-x` | yes, through `spxa` | `idd-7-x` |
| `idd-8-y` only | yes, through `spxa` | nothing |

##### Example: the Spectra skills are told to use spxa

| Where | Holds |
| --- | --- |
| `references/spec-wrapper.md` | the line `Spectra's command on this machine is spxa: run every spectra <subcommand> in your instructions as spxa <subcommand>.` |

##### Example: the close-out archive with only spxa

- **GIVEN** `spxa` on PATH, no `spectra` executable, and an alias named `spectra`
- **WHEN** the archive block of the contract's step 5 runs for `idd-7-x`
- **THEN** the only Spectra call is `spxa archive idd-7-x -y`

---
### Requirement: The tasks of a change are read after it is unparked

A wrapper that needs the tasks of a change after `spectra-propose` (to rewrite the list of its own Implementation Plan comment, or to post `## Spec tasks`) SHALL read them with `spec-change.py tasks --cwd <dir> --change <name>`. The helper SHALL ask Spectra for the parked list at the top of the repository, SHALL run `spectra unpark <name>` first when the list names the change, and SHALL then read `tasks.md` of the change in the spec directory of the working tree: every checkbox item, in file order, without its checkbox.

The helper SHALL answer `stop` with exit code 1, and print no tasks, when the parked list cannot be read or is not an object with a `parked` array of named changes, when the unpark fails, when `tasks.md` is absent or is not a regular file, or when it holds no checkbox item. On any answer other than `ok` the wrapper SHALL stop and report, and SHALL NOT rewrite the plan comment or post a task list.

#### Scenario: the change was parked by the propose

- **WHEN** `spectra-propose` has parked `idd-7-x` and `idd-implement` Step 2 reads its tasks
- **THEN** the change is unparked before `tasks.md` is read
- **AND** the plan comment is rewritten with the tasks of `tasks.md`

#### Scenario: the tasks cannot be read

- **WHEN** the change is neither in the working tree nor in the parked list
- **THEN** the helper prints `"status": "stop"` and exits 1
- **AND** the plan comment is left as it is

##### Example: the tasks of a change are read after it is unparked

| the change | parked list | answer | exit | Spectra calls |
| --- | --- | --- | --- | --- |
| in the working tree, three checkbox items | does not name it | `ok`, `unparked` false, the three tasks in file order | 0 | `list --parked --json` |
| not in the working tree | names it | `ok`, `unparked` true, its tasks | 0 | `list --parked --json`, then `unpark` |
| not in the working tree | names it; the unpark fails | `stop` | 1 | both |
| not in the working tree | does not name it | `stop` | 1 | `list --parked --json` |
| `tasks.md` without a checkbox item | does not name it | `stop`, the reason says there is no task | 1 | `list --parked --json` |
| `tasks.md` is a symbolic link | does not name it | `stop` | 1 | `list --parked --json` |
| in the working tree | the command fails, or prints `{"parked": {}}` | `stop` | 1 | `list --parked --json` |

<!-- @trace
source: idd-658-tasks-after-unpark
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh
-->

---
### Requirement: One lookup of the issue's open change

`scripts/spec-change.py open-change --cwd <dir> --issue <N>` SHALL be the only implementation of "does this issue have an open change": the contract's step 3 and `idd-plan` Step 2 SHALL both call it and SHALL NOT call Spectra's list commands themselves. It SHALL run `spectra list --json` and `spectra list --parked --json` in `<dir>` and answer `open` with the name of the change called `idd-<N>-…`, or `none`; two or more such changes, in either list, SHALL be an `error` that names them, because which one a run goes on with is not guessed. It SHALL answer `error` with exit code 2, and never `none`, when `<N>` is not a decimal number without a leading zero (without running either list command), when a list command fails, when its output is not JSON, or when the output is not an object whose `changes` (for the parked list, `parked`) is an array of objects with a string `name`.

#### Scenario: a list of the wrong shape

- **WHEN** `spectra list --json` prints `{"changes": {}}` while a change `idd-7-x` is open
- **THEN** `open-change --issue 7` answers `error` and exits 2
- **AND** the wrapper prints a line that starts with `stop:` and does not propose

##### Example: one lookup of the issue's open change

| issue | active list | parked list | answer | exit |
| --- | --- | --- | --- | --- |
| 7 | `idd-7-x` | empty | `open`, `idd-7-x`, not parked | 0 |
| 7 | empty | `idd-7-x` | `open`, `idd-7-x`, parked | 0 |
| 7 | empty | empty | `none` | 0 |
| 7 | `idd-7-a` | `idd-7-b` | `error`, naming both | 2 |
| 7 | `idd-70-x` | empty | `none` | 0 |
| 70 | `idd-7-x` | empty | `none` | 0 |
| 7 | the command fails, or prints text that is not JSON | empty | `error` | 2 |
| 7 | `[]`, `{"changes": {}}`, `{"items": []}`, `{"changes": ["idd-7-x"]}` or `{"changes": [{"name": 7}]}` | empty | `error` | 2 |
| 7 | `idd-7-x` | the command fails, prints text that is not JSON, or prints `{"parked": null}` | `error` | 2 |
| `abc`, `#7`, `.*`, `07` or `0` | `idd-7-x` | empty | `error`; no list command runs | 2 |
| 7, with no Spectra command on PATH | not asked | not asked | `error` | 2 |

---
### Requirement: idd-implement posts no plan of its own when an approved plan exists

Before it posts a plan or proposes, `idd-implement` SHALL run `scripts/spec-change.py plan` on the issue's comments. The answer SHALL carry `approved_plan`, which is true only when the newest Implementation Plan that counts has a heading line that is exactly `## Implementation Plan (Plan tier)` and its `**Spec plan**:` line has the form `change`, `no-behaviour-change`, `third-party-clone` or `declined`. A plan counts when it is by an `OWNER`, `MEMBER` or `COLLABORATOR`; `idd-implement` calls the command with `--authors writers-or-operator`, so for it a plan by the account running the run counts too (requirement "A plan and an Implementation Complete by the account running the pipeline count when the reader asks"). When it is true, `idd-implement` SHALL NOT post an Implementation Plan of its own and SHALL follow that plan line: propose the named change in the light form, or propose nothing for the other three.

A caller that hands a change name over (`--spec-change <name>` in the args of `idd-implement`) SHALL have it checked by the same command: with `--spec-change <name>`, when the plan line does not say `change <name>`, the answer SHALL be the form `mismatch` with exit code 1, and `idd-implement` SHALL stop without posting or proposing.

#### Scenario: a Plan-tier issue that declares no behaviour change

- **WHEN** `idd-plan` hands over an issue whose approved plan says `**Spec plan**: no behaviour change (a)`, without `--spec-change`
- **THEN** `idd-implement` posts no second Implementation Plan

##### Example: idd-implement detects an approved plan

| heading of the newest plan by a writer | its plan line | `--spec-change` | `approved_plan` | form | exit |
| --- | --- | --- | --- | --- | --- |
| `## Implementation Plan (Plan tier)` | `change idd-7-x` | not given | true | `change` | 0 |
| `## Implementation Plan (Plan tier)` | `no behaviour change (a)` | not given | true | `no-behaviour-change` | 0 |
| `## Implementation Plan (Plan tier)` | `third-party clone` | not given | true | `third-party-clone` | 0 |
| `## Implementation Plan (Plan tier)` | `proposed (change idd-7-x)` | not given | false | `proposed` | 0 |
| `## Implementation Plan` | `change idd-7-x` | not given | false | `change` | 0 |
| `## Implementation Plan (Plan tier) draft` | `change idd-7-x` | not given | false | `change` | 0 |
| `## Implementation Plan (Plan tier)`, by an account without write access | `change idd-7-x` | not given | false | `none` | 0 |
| `## Implementation Plan (Plan tier)`, by the account running the command, which cannot write, with `--authors writers-or-operator` | `change idd-7-x` | not given | true | `change` | 0 |
| `## Implementation Plan (Plan tier)` | `bogus` | not given | false | `invalid` | 1 |
| no plan | — | not given | false | `none` | 0 |
| `## Implementation Plan (Plan tier)` | `change idd-7-x` | `idd-7-x` | true | `change` | 0 |
| `## Implementation Plan (Plan tier)` | `change idd-7-x` | `idd-7-y` | true | `mismatch` | 1 |
| `## Implementation Plan (Plan tier)` | `no behaviour change (a)` | `idd-7-x` | true | `mismatch` | 1 |


<!-- @trace
source: idd-840-fix1
updated: 2026-12-21
tests:
  - plugins/issue-driven-dev/scripts/tests/comment-author-rule/test.sh
-->

---
### Requirement: A stop before propose leaves no branch and no lock, and idd-all reports the two unfinished hand-overs

When `idd-implement` stops at the contract's step 3 (an open change that no approved plan names, or a change list that cannot be read), it SHALL first delete the branch its Step 0.5 created when that branch has no commit, and SHALL release the tree lock its Step 0.4 acquired, with the id of the acquire. A branch that has a commit SHALL be kept and named in the report.

`idd-all` SHALL treat exactly two results as a sub-skill that came back unfinished, and no other result by resemblance: (1) `/idd-plan` reports Aborted: the run ends there, without `idd-implement`, verify or a pull request, and the report says the plan was aborted; (2) `idd-implement` prints `→ spec step 3: stop:`: the run stops without apply or verify, and an unattended run reports the issue as needing a person and repeats that line, since nobody is present to approve a plan; in rest mode the stop is recorded on that issue and the run goes on with the next.

No executable check: both paragraphs are carried out by a model that follows SKILL.md; the suite `spec-change-open` checks that the two skills carry these instructions.

<!-- @trace
source: idd-500-plan-handover
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/skills/idd-plan/SKILL.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh
-->

---
### Requirement: A Blocking fix on input-handling code carries a randomized test

When a verify round's Blocking finding is that some input makes the output malformed, and the fix changes code of one of exactly four kinds — a parser, a generator, a text transform, or a serializer or deserializer; no other kind by resemblance — the fix SHALL carry, besides the test that fails before the fix, a test for which all three hold: (1) its inputs are generated at random from a fixed seed, and a failure prints the seed and the input; (2) the inputs go through the real entry point, not an internal helper; (3) the oracle is a structural property of the output (it parses, paired marks match, counts agree), not a comparison with hand-written expectations. The test SHALL fail on the commit before the fix and pass after it, and the fix round SHALL NOT go back to `idd-verify` before it passes. The new Implementation Complete comment SHALL name the test, the number of cases and the seed. A Blocking finding of another kind is not subject to this requirement, and `idd-verify` runs as before.

No executable check: whether a finding is of this class, and whether the test meets the three conditions, are judged by the model that makes the fix and by the reviewers of the next verify round; the suite `spec-wrapper-contract` checks that the contract's step 7 and `idd-implement` carry the rule.

#### Scenario: a fix to a text transform

- **GIVEN** a Blocking finding that a list label with a nested mark produces unbalanced markup, in a function that inserts markup around labels
- **WHEN** the fix round ends
- **THEN** the branch holds a test that feeds randomly generated lines through the transform's entry point and checks that the marks of the output pair up, and that test fails on the commit before the fix

#### Scenario: a Blocking finding of another kind

- **GIVEN** a Blocking finding that an exit code is wrong
- **WHEN** the fix round ends
- **THEN** the fix carries the test that fails before the fix, and no randomized test is required

<!-- @trace
source: idd-642-randomized-fix-test
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh
-->

---
### Requirement: The link check reads Spectra's own test markers

`spec-change.py links` SHALL accept the marker that Spectra's own `spectra-apply` asks for, next to `spec-example: <capability> / <Example title>`, and SHALL report a check as lacking only when neither is found:

- For an Example, `spectra-scenario: <capability> / <Scenario title> / <Example title>`. The middle part SHALL be the title of the `#### Scenario:` heading that the Example stands under, the nearest one above it in the requirement; an Example with no Scenario above it can only be marked `spec-example:`.
- For a requirement with no Example and no `No executable check:` line with a reason, `spectra-scenario: <capability> / <Scenario title>` for at least one of the requirement's own `#### Scenario:` headings outside code fences. A requirement with an Example SHALL NOT be settled by a marker that names a Scenario only.

What may follow the last part on its line, which files count, and how submodules are searched are the same for both markers. When no marker is found and a submodule could not be searched, the answer is `error`, for a requirement without an Example as for an Example.

#### Scenario: a repository that marks its tests the way Spectra asks

- **WHEN** every added Example has a test marked `spectra-scenario: <capability> / <Scenario> / <Example>` and none is marked `spec-example:`
- **THEN** `links` prints `ok`

##### Example: markers in Spectra's own form

| added requirement | marker in a test file | `status` |
| --- | --- | --- |
| Example `one` under Scenario `first` | `spectra-scenario: cap / first / one` | `ok` |
| the same | `spec-example: cap / one` | `ok` |
| the same | `spectra-scenario: cap / first` | `missing` |
| the same | `spectra-scenario: cap / first / one more` | `missing` |
| the same | `spectra-scenario: other / first / one` | `missing` |
| Example `one` under `first`, and a Scenario `second` | `spectra-scenario: cap / second / one` | `missing` |
| Example `one` under `second`, the second Scenario | `spectra-scenario: cap / second / one` | `ok` |
| the same | `spectra-scenario: cap / first / one` followed by a comment closer | `ok` |
| no Example, Scenarios `first` and `second` | `spectra-scenario: cap / second` | `ok` |
| the same | none | `missing` |
| the same | `spectra-scenario: cap / first thing` | `missing` |
| no Example and no Scenario | `spectra-scenario: cap / first` | `missing` |
| Examples `one` and `two` | one in each form | `ok` |


<!-- @trace
source: idd-754-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/spec-change.py
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: The link check has nothing to link for an exempt issue without specs

`spec-change.py links` SHALL accept `--file <comment>`, the issue's Implementation Complete comment, and read the form it declares the way `declared` does. When the form is `no-behaviour-change`, `third-party-clone`, `declined` or `legacy`, and neither the base nor the head revision holds a tracked file under the spec directory's `specs/`, the command SHALL print `ok` with the form in its reason. These four forms are a closed list. In every other case `--file` SHALL NOT change the answer: a head without any spec stays `error` when the comment declares a change, when its line is invalid, when the base held specs, and when no comment is given; and an exempt issue whose range adds or changes a requirement is checked as any other. A comment that cannot be read is `error`. `idd-verify` SHALL pass the comment it read the declaration from.

#### Scenario: an analysis in a repository that keeps no specs

- **GIVEN** a repository without a spec directory and an issue that declares `**Spec**: no behaviour change`
- **WHEN** `idd-verify` builds its spec context
- **THEN** the link check prints `ok` and Step 3 writes no Blocking row for it

##### Example: the link check of an issue that declares no change

| specs at base | specs at head | `**Spec**:` line of the comment | `status` | Exit |
| --- | --- | --- | --- | --- |
| none | none | `no behaviour change` | `ok`, the reason names `no-behaviour-change` | 0 |
| none | none | `third-party clone` | `ok` | 0 |
| none | none | a comment without the marker and without the line | `ok` | 0 |
| none | none | `change idd-1-x` | `error` | 2 |
| none | none | not one of the forms | `error` | 2 |
| none | none | no `--file` | `error` | 2 |
| none | none | the file cannot be read | `error` | 2 |
| none | a requirement without a check | `no behaviour change` | `missing` | 1 |
| present | none | `no behaviour change` | `error` | 2 |

<!-- @trace
source: idd-660-links-exempt-without-specs
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: The owner of a repository can decline specs once

The IDD configuration SHALL accept the field `spec`, whose only value is `"none"`: the owner of the repository has decided to keep no specs. `spec-change.py preflight` SHALL read it from the first IDD configuration walking up from the repository's main working tree, and SHALL answer `declined` with exit 0 when it is set, after `third-party` and before every other status. An absent field and `null` SHALL leave the answer as it is without the field. Any other value, and the field written twice in the file, SHALL be an `error` whose message names the valid value. A configuration that cannot be read as a JSON object says nothing, so specs are kept. A run SHALL NOT write the field itself.

Under `declined` the wrapper SHALL create no spec directory and no Spectra change, and SHALL declare `**Spec**: declined by the repository owner` (and `**Spec plan**: declined by the repository owner` where it posts a plan). It SHALL NOT write that form under any other status. `declared` and `plan` read it as the form `declined`; `archived` answers `pass` and `links` has nothing to link when the repository holds no spec. `idd-verify` SHALL NOT apply its review rules for specs to that form and SHALL write no Blocking row for it: it does not claim that behaviour is unchanged.

#### Scenario: a feature in a repository whose owner keeps no specs

- **GIVEN** `"spec": "none"` in the configuration and an issue that changes behaviour
- **WHEN** `idd-implement` runs unattended
- **THEN** it does not stop at the preflight, creates no spec directory, and declares `**Spec**: declined by the repository owner`

##### Example: the spec field of the configuration

| configuration above a repository without a spec directory | can write | `status` | Exit |
| --- | --- | --- | --- |
| `{"spec": "none"}` | yes | `declined` | 0 |
| `{"spec": "none"}` | no | `third-party` | 0 |
| no `spec` field | yes | `init-openspec` | 1 |
| `{"spec": null}` | yes | `init-openspec` | 1 |
| `{"spec": "off"}` | yes | `error`, the message names `"none"` | 2 |
| `{"spec": false}` | yes | `error` | 2 |
| `spec` written twice | yes | `error` | 2 |
| not JSON | yes | `init-openspec` | 1 |
| `{"spec": "none"}` in the directory above the repository | yes | `declined` | 0 |
| `{"spec": "none"}` in the main tree, asked from a linked worktree | yes | `declined` | 0 |

##### Example: declaring that the owner keeps no specs

| command on `declined by the repository owner` | answer | Exit |
| --- | --- | --- |
| `declared` | form `declined` | 0 |
| `archived` | `pass` | 0 |
| `links --file`, no specs at either end | `ok` | 0 |
| `plan`, on a plan headed `## Implementation Plan (Plan tier)` | form `declined`, `approved_plan` true | 0 |

<!-- @trace
source: idd-626-owner-declines-specs
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-plan/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: An issue that needs no spec goes on without Spectra

When the preflight answers `init-openspec` or `install-spectra`, the wrapper SHALL answer the question of the contract's step 2 (does the issue change the behaviour of any skill, script, hook or rule) before it acts on the status. When the issue is one of the four closed cases, the wrapper SHALL declare `**Spec**: no behaviour change` and go on, and SHALL NOT create a spec directory, install anything or ask about it. Only these two statuses are handled this way; `linked-worktree` and `error` stop whatever the issue is. The declaration is reviewed by `idd-verify` as any other: a behaviour change under it is a HIGH finding. The Spectra tier always writes a spec, so `idd-all` Phase 3b acts on the status at once.

#### Scenario: a manuscript repository without a spec directory

- **GIVEN** a repository that holds only documents and has no spec directory
- **WHEN** `idd-implement` runs on an issue that corrects a sentence
- **THEN** it declares `**Spec**: no behaviour change` and finishes, and no spec directory is created

##### Example: what a missing spec directory or command holds

| `status` | the issue is one of the four cases | the wrapper |
| --- | --- | --- |
| `init-openspec` | yes | goes on and declares `no behaviour change` |
| `install-spectra` | yes | goes on and declares `no behaviour change`; nothing is installed or asked |
| `init-openspec` | no | acts on the status |
| `install-spectra` | no | acts on the status |
| `linked-worktree` | either | stops |

<!-- @trace
source: idd-544-decide-before-stopping
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: Spectra's skills are followed from their own text when the session lacks them

Where the contract, `idd-implement` or `idd-all` Phase 3b calls a Spectra skill (`spectra-discuss`, `spectra-propose`, `spectra-apply`, `spectra-verify`) and the session does not list it, the wrapper SHALL read the text that Spectra's command prints for it, `<command> instructions --skill <name>` with the name without the prefix `spectra-`, and SHALL follow that text with the same arguments. It SHALL NOT stop for a missing skill, and SHALL NOT replace the text with steps of its own. The Implementation Complete comment SHALL say which skills were followed this way and why. Every such call written in a SKILL.md SHALL name this rule of the contract: on the line of the call, or once at the head of `idd-all` Phase 3b for the calls of that phase.

`spectra-discuss`, which only `idd-all` Phase 3b uses, is the one that can be missing altogether: when the session does not list it and `instructions --skill discuss` prints nothing, `idd-all` SHALL skip the discuss step, SHALL hand the Strategy of the Diagnosis to propose as the conclusion, and SHALL say so in Implementation Complete. The preflight therefore does not ask for it.

The preflight SHALL run `<command> instructions --skill` for `propose`, `apply` and `verify`, in a repository where it has not answered otherwise before the check for the spec directory. When one of them exits with a code other than 0, prints nothing, or cannot be run, it SHALL answer `install-spectra` with an empty `install` and a message that begins with `update Spectra:` and names the command that printed nothing.

#### Scenario: a clone without the generated skill files

- **GIVEN** a repository whose generated Spectra skill files are not tracked, freshly cloned, and `spectra` on PATH
- **WHEN** an unattended run reaches the propose step
- **THEN** it follows the text of `spectra instructions --skill propose`, and the run goes on

##### Example: the preflight asks Spectra for the text of its skills

| `instructions --skill` | `status` | `install` | Exit |
| --- | --- | --- | --- |
| prints text for `propose`, `apply` and `verify` | `ready` | absent | 0 |
| `Unknown skill` and exit 1 | `install-spectra`, the message begins with `update Spectra:` | empty | 1 |
| exit 0 and no output | `install-spectra`, the same message | empty | 1 |
| prints for those three, fails for `discuss` | `ready`; the discuss step is skipped | absent | 0 |
| prints for `propose` and `apply`, fails for `verify` | `install-spectra`, the same message | empty | 1 |

#### Scenario: a skill calls a Spectra skill outside the contract

- **GIVEN** a session that lists no `spectra-*` skill
- **WHEN** `idd-implement` reaches its call of `spectra-propose`
- **THEN** the line of the call sends it to the contract's rule, and it follows the text that Spectra's command prints

##### Example: every call says how it is run

| the call | names the rule |
| --- | --- |
| `spectra-propose` and `spectra-apply` in `idd-implement` | on its line |
| the calls of `idd-all` Phase 3b | once, at the head of the phase |
| a new call in any SKILL.md that names it nowhere | the check fails |


<!-- @trace
source: idd-648-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: The run makes the spec directory itself

When an issue needs a spec and the preflight answers `init-openspec`, the wrapper (and `idd-all` Phase 3b) SHALL run `spec-change.py init --cwd <dir> --issue <N>` on the branch of the issue, SHALL tell the user which files it committed, and SHALL go on when the preflight run again answers `ready`. It SHALL NOT ask, and SHALL stop only when `init` does not print `ok`.

`idd-plan`, which runs before the issue has a branch, SHALL NOT run it: it writes the plan with a new change name, and `idd-implement` makes the directory on the branch of the issue.

`init` SHALL run `<command> init --tools claude` at the top of the repository, without `--tools claude` when `.claude/skills/` already holds an entry whose name starts with `spectra-`, because Spectra overwrites those files. It SHALL put `.claude/settings.json` back byte for byte as it was before, and remove it when there was none. It SHALL make one commit, whose subject ends in `(#<N>)`, of the files that are new or changed by the command and that git reports: the spec directory, `.spectra.yaml`, `.gitignore`, `CLAUDE.md`, and the `spectra` files under `.claude/skills/` and `.claude/commands/`. Nothing else that was staged SHALL go into that commit. A `CLAUDE.md` or `.gitignore` that had uncommitted changes before SHALL be left out of the commit and, when the command changed it, named in `left`. It SHALL print one JSON line: `status` `ok` with `committed` and `left`, exit 0, or `status` `error` with `reason`, exit 2. With a spec directory present it SHALL NOT run Spectra: when HEAD holds the directory it does nothing and prints `ok`; when no commit holds it and git reports files in it (an earlier `init` whose commit failed), it SHALL commit the files Spectra makes, without any change under `changes/`, and with `CLAUDE.md` or `.gitignore` only when it differs from HEAD by nothing but Spectra's own section (else it is named in `left`). The preflight SHALL answer `init-openspec` for such a directory, not `ready`, and `error` when git ignores it. A repository without any commit, and an empty directory, are not judged this way. It is an `error`, with nothing committed, when no Spectra command is found, when the directory is a git linked worktree, when the command fails, and when git reports no new file under the spec directory. An issue number that is not a decimal number is a usage error, exit 64.

#### Scenario: an unattended run in a repository without a spec directory

- **GIVEN** a repository the account can write to, without a spec directory, and an issue that changes behaviour
- **WHEN** `/idd-all` runs unattended
- **THEN** the branch of the issue gains a commit that holds the spec directory, and the run goes on to propose

##### Example: what init makes and commits

| repository before | result | the commit |
| --- | --- | --- |
| no Spectra file | `ok` | the spec directory, `.spectra.yaml`, `.gitignore`, `CLAUDE.md` and the skill files; no `.claude/settings.json` is left |
| the same, run a second time | `ok`, Spectra is not asked to init | none |
| `.claude/skills/spectra-propose/` with the project's own text | `ok`, the text stays; `init` without `--tools` | no skill file |
| `.claude/settings.json` that is not valid JSON, and a `CLAUDE.md` | `ok`; the settings keep their bytes and `CLAUDE.md` keeps its text | `CLAUDE.md` with Spectra's section |
| `CLAUDE.md` with uncommitted changes, and another file staged | `ok`, `left` names `CLAUDE.md`; the other file is still staged | neither of the two |
| Spectra fails | `error`, exit 2 | none |
| a hook refuses the commit | `error`, exit 2; the preflight then answers `init-openspec` | none |
| the same, run again without the hook, with an open change in the directory | `ok`, Spectra is not run; the preflight then answers `ready` | the files Spectra made, `CLAUDE.md` with its section included, the change not |
| the same, with a line of one's own in `CLAUDE.md` | `ok`, `left` names `CLAUDE.md` | without `CLAUDE.md` |
| `.gitignore` covers the new directory | `error`, exit 2, and the preflight answers `error` afterwards | none |
| a linked worktree | `error`, Spectra is not run | none |

##### Example: who makes the spec directory

| step | under `init-openspec`, for an issue that needs a spec |
| --- | --- |
| `idd-plan` | makes nothing, looks nothing up, names a new change |
| `idd-implement` Step 0.6, `idd-all` Phase 3b | runs `init`, then the preflight again |


<!-- @trace
source: idd-503-fix2
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: Spectra's skills read the clone the run works in

The Skill tool runs a skill in the session's directory, and Spectra's command takes no directory. When the directory of the run (`$CWD`) is not in the same working tree as the session's directory, the wrapper SHALL NOT call Spectra's skills with the Skill tool. It SHALL follow their text as requirement "Spectra's skills are followed from their own text when the session lacks them" states, with every Spectra command run after `cd "$CWD"` and every file read and written under it. The contract SHALL give a bash block that decides between the two by comparing the two top-level directories, and a directory that cannot be read SHALL give the answer `instructions`. A `spectra-verify` that reports that it cannot find the change SHALL NOT count as run: the wrapper follows its text in `$CWD` instead.

#### Scenario: the close-out of a run in a standalone clone

- **GIVEN** a run with `--cwd` set to a clone other than the session's directory, and the change only in that clone
- **WHEN** the close-out reaches `spectra-verify`
- **THEN** the change in the clone is checked, and Implementation Complete says that the text of the skill was followed

##### Example: which way Spectra's skills are run

| the session's directory | `$CWD` | the block prints |
| --- | --- | --- |
| the top of repository A | repository A | `→ spectra skills: Skill tool, when the session lists them` |
| a directory below A | repository A | the same |
| repository A | repository B | `→ spectra skills: instructions` |
| not a repository | repository B | `→ spectra skills: instructions` |
| repository A | empty | `→ spectra skills: instructions` |

<!-- @trace
source: idd-513-skills-in-another-clone
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: No section of a spec is lost in the archive

Spectra's archive writes only `## Purpose` and `## Requirements` into a main spec and drops any other `##` section of the delta without saying so. It also keeps the `## Purpose` of a main spec that exists and drops the one in the delta. Two subcommands SHALL guard against that; headings inside code fences are not headings.

`spec-change.py delta-check --cwd <dir> --change <name>` SHALL read the deltas of the open change and report each `##` section whose title is not `Purpose`, `Requirements` or one of the four operations (`ADDED`, `MODIFIED`, `REMOVED`, `RENAMED` followed by `Requirements`), with the file and what to do: for a capability without a main spec, put the text under `## Purpose` as a `###` section or under its requirement; for one that has a main spec, under its requirement. It SHALL report a `## Purpose` whose text is not in the Purpose of the existing main spec. The wrapper corrects the delta at most twice and then stops. It SHALL also run `spectra validate <name>` and report a failure of it. It SHALL print one JSON line with `status` `ok` (exit 0), `fix` with a list (exit 1) or `error` (exit 2: the change is not in the working tree, a delta cannot be read, or no Spectra command), and SHALL change nothing. The contract SHALL run it after the unpark and before `spectra-apply`, and again before `spectra archive`; on `fix` the wrapper corrects its own delta and runs it again, without stopping to ask.

`spec-change.py archive-settle --cwd <dir> --change <name> --issue <N>` SHALL run after the archive is confirmed and before it is committed. For every delta of the archived change it SHALL compare the main spec with the delta and with the main spec at HEAD, and SHALL answer `mismatch` (exit 1, one line for each item) when the text of a `##` section of either (apart from `## Requirements` and the operations) is not in the section of that name, when a requirement under `ADDED` or `MODIFIED` is absent or its text is not the text of the delta, when one under `REMOVED` is still there, when a requirement holds lines of a trace block that cannot be read as one (requirement "What only begins a trace block is text"), or when a code fence in the main spec never closes: a trace block at its end would stand in the fence. Text is compared line by line, without blank lines, separator lines, trailing spaces and the `@trace` comments that Spectra adds. On `mismatch` it SHALL write nothing, and the wrapper SHALL stop without committing. It SHALL answer `error` (exit 2) when the change is not archived in the working tree or a file cannot be read, and `ok` (exit 0) otherwise.

#### Scenario: a fixture shared by every Example

- **GIVEN** a delta for a new capability with `## Purpose`, `## Fixture` and `## ADDED Requirements`
- **WHEN** the wrapper reaches apply
- **THEN** `delta-check` names `## Fixture`, the wrapper moves it under `## Purpose` as `### Fixture`, and the main spec holds it after the archive

##### Example: sections of a delta that an archive drops

| delta | `delta-check` |
| --- | --- |
| `## Purpose` with a `###` section, `## ADDED Requirements` | `ok` |
| the same and `## Fixture` | `fix`, names the file, `Fixture` and `### Fixture` |
| `## Not a heading` inside a code fence | `ok` |
| `## Fixture`, and the main spec already has a section of that name | `fix` |
| `spectra validate` fails | `fix`, with its output |
| no open change of that name | `error` |
| `## Purpose` with other text than the existing main spec's | `fix`, says that the archive keeps the old one |

##### Example: what the main specs hold after the archive

| delta | main spec after the archive | `archive-settle` |
| --- | --- | --- |
| adds `Beta` | has `Beta` | `ok` |
| has `## Fixture` | without it | `mismatch`, names `Fixture` |
| adds `Beta`; the main spec at HEAD has `## Notes` | without `## Notes` | `mismatch`, names `Notes` |
| modifies `Beta` | without `Beta` | `mismatch` |
| modifies `Alpha` | `Alpha` with its old text | `mismatch`, names `Alpha` |
| modifies `Alpha` | `Alpha` with the new text and a `@trace` comment | `ok` |
| has `## Purpose` with `### Shared` | `## Purpose` without it | `mismatch` |
| adds `Beta`; the main spec at HEAD has text under `## Notes` | `## Notes` without the text | `mismatch` |
| removes `Alpha` | still has `Alpha` | `mismatch` |
| adds `Beta` | has `Beta`, and a code fence that never closes | `mismatch`, names the capability |
| the change is not under `changes/archive/` | any | `error` |


<!-- @trace
source: idd-557-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->


<!-- @trace
source: idd-912-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->


<!-- @trace
source: idd-912-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->

---
### Requirement: A rename in a delta is applied or reported

`spec-change.py delta-check` SHALL report every rename of the open change that Spectra does not apply: the only form that counts is an item `- FROM: ### Requirement: <old name>` followed by an indented line `TO: ### Requirement: <new name>`, neither with a backtick. A `TO:` written as an item of its own, a name in backticks, and a `FROM:` without a `TO:` are reported with the two lines to write. It SHALL also report each line in which `spectra validate` says that a delta declares more operations than are applied, also when validate succeeds; that is how a `MODIFIED` entry under the wrong name of a renamed requirement shows (Spectra 3.0.0 applies it under the old name, 3.1.0 under the new one).

`spec-change.py archive-settle` SHALL answer `mismatch`, naming both names, when after the archive the main spec lacks the new name of a rename or still holds the old one. It reads the rename in whatever form it was written.

#### Scenario: a rename in backticks

- **GIVEN** a delta whose rename has both names in backticks, next to an added requirement, so that `spectra validate` succeeds
- **WHEN** the wrapper runs `delta-check` before apply
- **THEN** the rename is reported with the form that is applied, and the wrapper rewrites it

##### Example: renames that an archive does not apply

| `## RENAMED Requirements` holds | `delta-check` |
| --- | --- |
| `FROM` without backticks, `TO` indented below it | `ok` |
| both names in backticks | `fix`, shows the form that is applied |
| `TO` as an item of its own | `fix` |
| `FROM` without `TO` | `fix` |
| one rename in each form | `fix` |
| a delta about which validate prints `declares 1 MODIFIED operation(s) but 0 applied` | `fix`, with that line |

<!-- @trace
source: idd-617-renames-are-applied
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: A capability left without a requirement is removed with the archive

When a change removes requirements from a capability and its main spec holds no requirement after the archive, `spec-change.py archive-settle` SHALL delete that main spec, SHALL delete its directory when nothing else is in it, and SHALL name the file in `removed`. When that leaves the spec directory's `specs/` empty, it SHALL write an empty `.gitkeep` there, as `spectra init` does, so that git keeps the directory and the link check does not read it as missing. The deletion SHALL go into the archive commit; the text stays in the history and in the archived delta. A capability from which the change removed nothing, and one that still holds a requirement, SHALL NOT be touched.

#### Scenario: every requirement of a capability is removed

- **GIVEN** a change whose delta removes the nine requirements that a capability holds
- **WHEN** the close-out runs
- **THEN** the capability's directory under the spec directory's `specs/` is gone in the archive commit

##### Example: a capability without a requirement after the archive

| delta | main spec after the archive | directory holds | after `archive-settle` |
| --- | --- | --- | --- |
| removes the only requirement | Purpose and an empty Requirements section | only `spec.md` | the directory is gone, `removed` names the file |
| the same, and it is the only capability | the same | only `spec.md` | the directory is gone, and after the commit `links` prints `ok` |
| the same | the same | `spec.md` and `notes.txt` | `spec.md` is gone, `notes.txt` stays |
| removes one of two | one requirement | only `spec.md` | the file stays, `removed` is empty |


<!-- @trace
source: idd-664-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/spec-change.py
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: A spec check ends with an answer

`spec-change.py archived` SHALL answer `error` (exit 2), with a reason that says so, when a path below the spec directory's `changes/` is not valid UTF-8; exit 1 is kept for `refuse`. Every git command that `spec-change.py` runs on the repository or on a submodule SHALL have a limit of 600 seconds. A command on the main repository that reaches it SHALL make the subcommand answer `error`, naming the limit; a submodule whose command reaches it SHALL count as one that could not be searched.

#### Scenario: an unattended run meets a tree with millions of paths

- **GIVEN** a head commit whose search takes hours
- **WHEN** the link check runs in an unattended run
- **THEN** it ends with `error` after the limit, and the run reports the reason

##### Example: input that ended a check without an answer

| input | answer |
| --- | --- |
| `archived`, and a directory below `changes/` whose name is not valid UTF-8 | `error`, exit 2, reason `… is not valid UTF-8` |
| a git command on the main repository that does not end | `error`, the reason says `did not end within` |
| a git command in a submodule that does not end | the submodule could not be searched |

---
### Requirement: The link check does not depend on git's colour settings

The search of `spec-change.py links`, in the main repository and in submodules, SHALL give the same answer whatever `color.ui`, `color.grep` and the `color.grep.<slot>` settings of the user, the repository or the submodule say.

#### Scenario: a developer who turned colour on everywhere

- **GIVEN** `color.ui` set to `always`
- **WHEN** the link check runs on a range whose Example has a marked test
- **THEN** it answers `ok`, as without the setting

##### Example: the link check under git's colour settings

| setting | the only marker is in | answer |
| --- | --- | --- |
| `color.ui=always` | a test | `ok` |
| `color.grep=always` | a test | `ok` |
| `color.ui=always`, `color.grep.match=normal` | a `.md` file | `missing` |
| the same | a file below the spec directory | `missing` |
| `color.ui=always` in a submodule | a test in that submodule | `ok` |

---
### Requirement: The reviewed range cannot point the checks at another directory

`spec-change.py links` SHALL answer `error` (exit 2), naming both directories, when `.spectra.yaml` gives one spec directory at `--base` and another at `--head`, the base had specs, and the old directory's `specs/` still holds a tracked file at the head. A range that moves every spec, or that adds the first specs of the repository together with its `spec_dir`, SHALL be checked as any other.

A `spec_dir` value in quotes SHALL be an `error` in every subcommand when it holds a backslash inside double quotes, starts or ends with a space, or is followed by anything but white space or a comment that white space precedes (a doubled single quote is such a case). These forms are not decoded: what Spectra makes of them is not known, and another path would be read without a word.

#### Scenario: a pull request of another agent changes spec_dir

- **GIVEN** a pull request that changes a requirement in `openspec/specs/` and sets `spec_dir: decoy`, with a spec of its own in `decoy/specs/`
- **WHEN** `idd-verify` runs the link check
- **THEN** it answers `error` with `from openspec to decoy`, which the report lists as Blocking

##### Example: the link check when spec_dir changes in the range

| base | head | answer |
| --- | --- | --- |
| specs in `openspec/` | `spec_dir: decoy`, specs in both directories | `error`, exit 2 |
| specs in `openspec/` | `spec_dir: docs/spectra`, the specs moved there unchanged | `ok` |
| no spec, no `.spectra.yaml` | `spec_dir: docs/spectra` and a spec whose Example has a marked test | `ok` |

##### Example: spec_dir values in quotes that are not read

| value | result |
| --- | --- |
| `"docs/specs"`, `'docs/specs'`, `"docs/specs"   # a comment` | `docs/specs` |
| `" docs/specs "` | `error` |
| `"docs/sp\"ecs"` | `error` |
| `'docs/sp''ecs'` | `error` |
| `"docs/specs" junk`, `"docs/specs"#x` | `error` |

---
### Requirement: The link check covers work that starts in the root commit

With git's empty tree as `--base`, `spec-change.py links` SHALL check every requirement at the head as a new one.

#### Scenario: the first issue of a repository is its creation

- **GIVEN** a repository in local mode whose only commit names the issue and adds a spec with an Example
- **WHEN** the close-out runs `link-base` and then `links`
- **THEN** the Example is checked, without a base given by hand

##### Example: a base that covers the whole history

| repository (SHA-1 and SHA-256) | answer |
| --- | --- |
| one commit that names the issue | `link-base`: `ok`, the empty tree, `first-commit` |
| `links` from that base, no test | `missing`, the Example of the root commit |
| `links` from that base, a marked test | `ok` |
| `links --base` with any other tree | `error`, exit 2 |

---
### Requirement: An Example cannot leave a spec while its test stays

For every capability that has a spec at both revisions, `spec-change.py links` SHALL also list, under `missing`, each Example that is in the spec at `--base` and whose title is no Example of that capability at `--head`, when a file that counts still carries its marker, in either form (`spec-example:`, or `spectra-scenario:` with the Scenario it stood under at the base). The entry SHALL name the capability, the requirement it stood under, the Example, and the file. The files that count are those of requirement "Added and modified requirements carry an executable check"; a submodule that could not be searched does not change this answer. A marker whose Example was already gone at `--base` is not reported: it was not lost in the range under review.

#### Scenario: a delta that was cut short

- **GIVEN** a delta that modifies a requirement and leaves out its last Example by mistake, and a test that carries the marker of that Example
- **WHEN** the change is archived and the link check runs
- **THEN** it answers `missing` and names the Example and the test file

##### Example: markers whose Example the range removed

| in the range | the test files at the head | answer |
| --- | --- | --- |
| Example `two` leaves the spec | hold its marker | `missing`, names `two`, its requirement and the file |
| the same | hold its marker in Spectra's form | `missing` |
| the same | do not hold its marker | `ok` |
| the same | hold the marker of `two more` | `ok` |
| Example `two` moves to another requirement of the capability | hold its marker | `ok` |
| the requirement of `two` is removed | hold its marker | `missing` |
| Example `two` leaves the spec | hold its marker only below the spec directory | `ok` |

---
### Requirement: An Example the link check would refuse is reported before the archive

`spec-change.py delta-check` SHALL report, for the requirements under `ADDED` and `MODIFIED`, what `links` refuses whatever tests there are: a `No executable check:` line under an Example, which does not exempt it; an Example without a title; and an Example title used more than once in the capability as the archive will leave it (the titles of the delta, and those of the main spec's requirements whose text the delta does not replace or remove; a requirement that is only renamed keeps its Examples). Lines inside code fences are not read. The same line above the first Example, under the requirement itself, is not reported: it can say which part no test covers. A requirement with neither an Example nor the line is not reported, because a test marked with one of its Scenarios is a check too.

#### Scenario: prose rules written with Examples

- **GIVEN** a delta of five Examples, each with a `No executable check:` line under it
- **WHEN** the wrapper runs `delta-check` before apply
- **THEN** it lists the five, the wrapper corrects its delta, and no fix change is needed after the archive

##### Example: Examples that fail the link check after the archive

| the delta | `delta-check` |
| --- | --- |
| one Example with a title | `ok` |
| no Example and the line | `ok` |
| an Example, and the line under the requirement itself | `ok` |
| the line under the Example | `fix`, names the Example |
| the line under the Example, inside a code fence | `ok` |
| two Examples with one title, in one requirement or in two | `fix` |
| an Example without a title | `fix` |
| an added requirement with a title that a requirement of the main spec has | `fix` |
| the same, and the delta modifies or removes that requirement | `ok` |
| the same, and the delta only renames that requirement | `fix` |
| the same, and the delta renames and modifies it | `ok` |

---
### Requirement: The archive commit holds only the archive

When `spec-change.py archive-settle` answers `ok` it SHALL first put back what `spectra archive` changed without being asked: `.gitignore`, when the copy at HEAD holds a line ending in `.vector-search.db*`, with the star, and without those lines it is what the working tree holds (trailing newlines aside); and the newline at the end of a main spec of the change, when the file had one at HEAD. A `.gitignore` with any other difference SHALL be left alone. Its answer SHALL name under `restored` the `.gitignore` it put back, under `commit` the paths of this archive that git reports as changed (the directory of the open change, its directory under `changes/archive/`, the directories of its capabilities under `specs/`, and `specs/.gitkeep`), and under `outside` every other path git reports.

The contract SHALL commit only the paths under `commit`, adding and committing them with `--literal-pathspecs` so that a character such as `*` matches only itself, SHALL print the paths under `outside`, and SHALL neither commit nor undo them.

#### Scenario: the archive changes .gitignore

- **GIVEN** a repository whose `.gitignore` holds `openspec/.vector-search.db*`, and another session's uncommitted files in the tree
- **WHEN** the close-out archives a change and commits
- **THEN** `.gitignore` is as it was, the commit holds the archived change and the main specs, and the other session's files are printed and still uncommitted

##### Example: what archive-settle does with files outside the change

| in the working tree after the archive | answer |
| --- | --- |
| `.gitignore` without the line of Spectra | put back, `restored` names it |
| `.gitignore` without that line and another one | left alone, `outside` names it |
| `.gitignore` with a new line of one's own | left alone, `outside` names it |
| `.gitignore` that only lost its newline at the end, or a `.vector-search.db` rule without the star | left alone, `outside` names it |
| another file staged before the commit, and a capability named `c*` next to a changed `cz` | the commit holds neither the staged file nor `cz` |
| a main spec without the newline it had at the end | the newline is put back |
| a main spec that had none at HEAD | no newline is added at its end, also behind a trace block |
| a changed script, an untracked file, a file of another change, another capability's spec | `outside` names the four; a commit of the `commit` paths leaves them out |
| a removed spec, the deleted files of the open change, a new `specs/.gitkeep` | `commit` names them |


<!-- @trace
source: idd-912-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->

---
### Requirement: The preflight takes no command from the repository

The preflight block of `references/spec-wrapper.md` step 1, its copy in `idd-all` Step 3b.0, and `scripts/spec-preflight-early.sh` SHALL take from PATH only the entries that start with `/`, before they run any command. An empty entry (also a leading or trailing colon) and a relative one name the current directory or a directory below it, which is the repository. The block SHALL work in bash and zsh, and SHALL NOT stop because such an entry is there. When no entry starts with `/`, the PATH that is left would be empty, which also names the current directory: the block SHALL then print a line that starts with `✗ spec preflight:` and look no command up, and `spec-preflight-early.sh` SHALL exit 3 before it runs any command.

#### Scenario: a PATH with a trailing colon

- **GIVEN** a repository that holds an executable `python3`, and a PATH that ends in a colon
- **WHEN** the preflight block runs in that repository
- **THEN** the repository's `python3` is not run, and the block prints the status

##### Example: PATH entries the preflight block does not use

| PATH, in a repository with its own `gh`, `python3`, `jq`, `swift`, `uname`, `bash` | run from the repository | the block prints |
| --- | --- | --- |
| begins with a colon | nothing | the status |
| holds `::` | nothing | the status |
| begins with `.` | nothing | the status |
| begins with `tools` | nothing | the status |
| ends with a colon | nothing | the status |
| is only `.`, `tools`, `:` or `tools:.` | nothing | `✗ spec preflight: PATH holds no absolute directory` |

---
### Requirement: A new test carries the marker that Spectra reads too

`references/spec-wrapper.md` step 3, the propose arguments of `idd-all` Step 3b.3 and `idd-implement`'s step about writing the tests SHALL ask for the marker `spectra-scenario: <capability> / <Scenario title> / <Example title>` on the test of an Example. `links` and `spectra coverage` both read it. A test marked `spec-example: <capability> / <Example title>` SHALL go on counting for `links`, and no test has to be changed; the contract SHALL say that `spectra coverage` does not read that form, and that the link check decides when the two disagree.

The contract SHALL also say how to read `missing` of `spectra coverage` when every Example has the marker. An entry whose `example` is `null` is the Scenario itself: it is expected, and no marker is added for it. An entry that names an Example is an Example without the `spectra-scenario:` marker. Whether a test or a marker is added SHALL be decided by the link check. The step that runs `spectra-verify` SHALL point there.

#### Scenario: a project whose tests follow the contract

- **GIVEN** a change with one Example and a test marked as the contract asks
- **WHEN** `spectra coverage <change>` runs
- **THEN** it lists the Example as annotated, with the test file

##### Example: where the contract names the marker of a new test

| text | asks for |
| --- | --- |
| contract step 3 | `spectra-scenario:` with the Scenario; says that `spec-example:` still counts |
| `idd-all`'s propose arguments | `spectra-scenario:` |
| `idd-implement`, where the tests are written | `spectra-scenario:` |

#### Scenario: every Example is marked and spectra coverage is not at zero

- **GIVEN** a change with two Scenarios and three Examples, each Example with a test marked as the contract asks
- **WHEN** `spectra coverage` lists two entries under `missing`, and `spec-change.py links` answers `ok`
- **THEN** the run adds no test and no marker, and goes on

##### Example: how the contract reads an entry of spectra coverage

| `example` of the entry | what it is | what is done |
| --- | --- | --- |
| `null` | the Scenario itself | nothing |
| the title of an Example | the Example has no `spectra-scenario:` marker | the link check decides: `ok` with the old marker, `missing` with none |

---
### Requirement: Work after the merge is not a task of the change

The contract SHALL say that work which can only be done after the pull request is merged (the merge itself, an installation or a deployment after it, a closing that waits for somebody's confirmation) is written neither as a task in `tasks.md` nor as a promise in the proposal, because the change is archived before the pull request is opened. The Implementation Complete comment SHALL list it under `### After the merge`, after the checklist, one line for each item, with who does it and without a checkbox, so that the checklist gate of `idd-close` does not hold on it; a Strategy item of this kind is `- [~]` in the checklist. The template of `idd-plan`'s Implementation Plan SHALL have a section of the same name. Without such work the section is left out.

#### Scenario: a plan with steps after the merge

- **GIVEN** an approved plan that ends with updating the installed plugin after the merge
- **WHEN** `idd-implement` proposes, implements and closes out
- **THEN** `tasks.md` has no task for that step, the change is archived with every task ticked, and the Implementation Complete names the step under `### After the merge`

##### Example: where work after the merge is written

| text | says |
| --- | --- |
| contract step 3 | not in `tasks.md` |
| contract step 6 | `### After the merge`, without checkboxes |
| the plan template of `idd-plan` | `### After the merge` |

---
### Requirement: A plan and an Implementation Complete by the account running the pipeline count when the reader asks

`scripts/spec-change.py plan` and `scripts/spec-change.py ic` SHALL accept `--authors`, whose value is `writers` or `writers-or-operator`; any other value SHALL be a usage error (exit 64). Without the flag, and with `writers`, both commands SHALL choose among the comments whose `author_association` is `OWNER`, `MEMBER` or `COLLABORATOR`, as before. With `writers-or-operator` a comment SHALL count in exactly two cases, and no other property of a comment SHALL make it count: (1) its `author_association` is `OWNER`, `MEMBER` or `COLLABORATOR`; (2) its author's login equals, letter case aside, the login of the account running the command. This is the rule the latest Diagnosis is chosen by, and both SHALL take it from one definition, `scripts/lib/commentauthor.py`.

The login SHALL come from `gh api user`. The command SHALL ask `gh` at most once per run, and only when a comment that is a candidate (an Implementation Plan for `plan`, an Implementation Complete for `ic`) is by an author of another association. When the lookup fails or returns nothing, such comments SHALL stay out and the exit code SHALL be what it is without them.

The readers SHALL be divided as follows (a closed list; a reader that is not named reads writers only, and none is added by likeness):

| Reader | `--authors` |
| --- | --- |
| the plan lookup of `idd-implement` Step 2 and of `references/spec-wrapper.md` step 3 | `writers-or-operator` |
| `idd-verify` reading the Implementation Complete for its spec block | `writers-or-operator` |
| `idd-close` Step 1.57, the spec gate of a close | not given (writers) |
| `scripts/meeting-deliverable.py`, the meeting gate of a close | no such flag (writers) |

The two gates of a close read writers only because closing needs write access: the account that closes is a writer, so the second case would add nothing there.

When `idd-implement` Step 2 decides whether a `## Spec tasks` comment is already there, a comment by the account running the run SHALL count as one by an account with write access does.

#### Scenario: the operator cannot write to the repository

- **GIVEN** an issue whose only Implementation Plan and only Implementation Complete are by `me`, with `author_association` `NONE`, and `gh api user` answers `me`
- **WHEN** `spec-change.py plan --authors writers-or-operator` and `spec-change.py ic --authors writers-or-operator` read the comments
- **THEN** `plan` answers the form of that plan and `ic` prints that comment

#### Scenario: the close gate is unchanged

- **GIVEN** the same issue
- **WHEN** `spec-change.py ic` reads the comments without `--authors`
- **THEN** it prints nothing and exits 0

##### Example: whose plan and Implementation Complete count

| candidates, oldest first | `--authors` | `gh api user` | chosen | `gh` asked |
| --- | --- | --- | --- | --- |
| one by `me` (`NONE`) | not given | `me` | none | 0 times |
| one by `me` (`NONE`) | `writers` | `me` | none | 0 times |
| one by `me` (`NONE`) | `writers-or-operator` | `me` | that one | once |
| one by `Me` (`CONTRIBUTOR`) | `writers-or-operator` | `me` | that one | once |
| one by `stranger` (`NONE`) | `writers-or-operator` | `me` | none | once |
| one by `me` (`NONE`) | `writers-or-operator` | the lookup fails | none | once |
| one by `me` (`NONE`) | `writers-or-operator` | empty | none | once |
| one by an `OWNER`, then one by `me` (`NONE`) | `writers-or-operator` | `me` | the second | once |
| one by an `OWNER`, then one by `stranger` (`NONE`) | `writers-or-operator` | `me` | the first | once |
| one by an `OWNER`, then one by a `MEMBER` | `writers-or-operator` | `me` | the second | 0 times |
| three by accounts that cannot write | `writers-or-operator` | `me` | none | once |
| one by an `OWNER` | `everyone` | — | usage error, exit 64 | 0 times |

<!-- @trace
source: idd-840-comment-author-rule
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/meeting-deliverable.py
  - plugins/issue-driven-dev/scripts/latest-diagnosis.py
  - plugins/issue-driven-dev/scripts/lib/diagnosis.py
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/commentauthor.py
tests:
  - plugins/issue-driven-dev/scripts/tests/comment-author-rule/test.sh
-->

---
### Requirement: The plan reader names the heading it chose

`spec-change.py plan` SHALL print, under `heading`, the first line of the Implementation Plan comment it read, without the white space around it, and an empty text when there is none, and under `comment_id` the id of that comment (null when there is none). When `idd-implement` rewrites the list of a plan comment it SHALL edit the comment of that id. `idd-implement` Step 2 SHALL decide from that value, and not from a comment it picks itself, whether the tasks of a change go into the plan comment or into a separate `## Spec tasks` comment; after it posted a plan of its own it SHALL run the command again first.

#### Scenario: an outsider posts a newer plan

- **GIVEN** an approved plan by the owner and a newer `## Implementation Plan` by an account without write access
- **WHEN** `idd-implement` reaches the tasks of the change
- **THEN** `heading` is `## Implementation Plan (Plan tier)`, and the approved comment is not edited

##### Example: the heading the plan reader names

| comments, oldest first | `heading` |
| --- | --- |
| an approved plan by an `OWNER` | `## Implementation Plan (Plan tier)` |
| blank lines, then `## Implementation Plan (fix round 2)` with spaces after it | `## Implementation Plan (fix round 2)` |
| `## Implementation Plan` with an invalid plan line | `## Implementation Plan` |
| an approved plan, a newer plan by an account without write access, a `## Spec tasks` comment | `## Implementation Plan (Plan tier)` |
| no plan | empty, and `comment_id` null |
| two plans by the owner with the same heading, and a newer one by an account without write access | the id of the newer of the owner's two |

---
### Requirement: A trace block names only files the issue changed

Spectra's archive writes into each requirement it touches a `@trace` comment whose `code:` and `tests:` lists can hold any file that is modified or untracked in the working tree. `spec-change.py archive-settle` SHALL rewrite the blocks whose `source:` is the archived change, in the main specs of its capabilities, before the archive is committed: a path stays only when a commit of this work that names the issue changed it. The commits of this work are those of HEAD's history that are not on the remote's default branch as the clone last saw it (`origin/HEAD`, else `origin/main`, else `origin/master`; without any of them, the whole history). A commit names the issue as `link-base` reads it (`#<N>`, or the configuration's `github_repo` as `<owner>/<repo>#<N>`); when one of them uses the second form, a bare `#<N>` does not count, because the code repository can have an issue of its own with that number. When no commit names the issue, a path stays when git tracks it. When none of the listed paths stays, the block SHALL list under `code:` the files that those commits changed and that git still tracks, without those under the spec directory and without a name that cannot stand in the comment: one that is not UTF-8, or that holds a line end, `-->` or `--!>`. A list that becomes empty loses its heading. The paths taken out SHALL be named in `untraced`. A block that cannot be read as one is not rewritten; requirement "What only begins a trace block is text" says that the answer is `mismatch` then. Blocks of other changes SHALL stay byte for byte.

#### Scenario: private files in the working tree

- **GIVEN** a working tree with untracked mail files, and an issue whose commits changed two scripts
- **WHEN** the change is archived and settled
- **THEN** the main spec names the two scripts and none of the mail files

##### Example: the files a trace block keeps

| the block lists | commits naming the issue changed | the block after `archive-settle` |
| --- | --- | --- |
| `a.py`, an untracked file, a tracked file of another commit | `a.py` | `a.py`; `untraced` names the other two |
| only an untracked file | `a.py` | `a.py` |
| only an untracked file | `a.py`, and `gone.py`, which a later one of them deleted | `a.py` |
| `a.py`, `old.txt` | `a.py`; an older commit on the default branch that names the same number changed `old.txt` | `a.py` |
| `a.py`, `old.txt`, in a repository without a remote | `a.py`, in a commit that names `<owner>/<repo>#7`; `old.txt`, in one that names `#7` | `a.py` |
| an untracked and a tracked file | no commit names the issue | the tracked file |
| an untracked file, in the block of another change | `a.py` | unchanged |


<!-- @trace
source: idd-678-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/spec-change.py
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->


<!-- @trace
source: idd-915-write-missing-trace-blocks
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
-->


<!-- @trace
source: idd-912-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->


<!-- @trace
source: idd-912-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->

---
### Requirement: The contract's Implementation Complete carries the checklist

The format that step 6 of `references/spec-wrapper.md` gives for the Implementation Complete comment SHALL contain `### Checklist (synced from tasks.md)`, so that a comment written from the contract alone lets `idd-close` Step 0 read the state of the work from it. The list SHALL copy the checkbox lines of the archived `tasks.md` of each change in order, followed by one line for each item of the Diagnosis's Strategy that no task covers: `- [~]` or `- [-]` with the reason when it was not done. The comment SHALL be posted before `idd-verify` runs. An issue without a change lists the items of its Implementation Plan. The only exception is the Spectra tier of `idd-all`, whose checklist is in the issue body under `### Tasks`.

#### Scenario: an item of the Strategy that was not done

- **GIVEN** a Strategy with five items, of which the tasks of the change cover four
- **WHEN** the Implementation Complete comment is written from the contract
- **THEN** its checklist has the tasks and a fifth line `- [~]` with the reason, and `/idd-close` Step 0 does not stop on the Strategy's open boxes

##### Example: the format in the contract's step 6

| part of step 6 | holds |
| --- | --- |
| the sample comment | `### Checklist (synced from tasks.md)` after the `**Spec**:` line |
| the text below it | the source (`tasks.md`), the Strategy items without a task, `- [~]` and `- [-]` with a reason, and the exception of Phase 3b |

<!-- @trace
source: idd-551-contract-asks-for-the-checklist
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/spec-wrapper.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
-->

---
### Requirement: An open change is shown or discarded before a plan names it

When `idd-plan` finds an open change of the issue, which an interrupted run left behind, it SHALL stop before it posts a plan and ask the person once, with a closed list of two choices. Before it asks, it SHALL have found the direction decided (capability `superpowers-integration`, requirement "The Implementation Plan records where the direction was decided"), and SHALL acquire the shared tree lock with `--session-of`, as `idd-implement` does: another live session that holds it may be implementing this very change, so `idd-plan` SHALL then end as Aborted without asking. `scripts/leftover-change.py` SHALL acquire the same lock before it unparks, shows or discards, and SHALL answer `stop` when another live session holds it; without a lock that can be written both go on, as `idd-implement` does. The lock is kept for `idd-implement`; when `idd-plan` ends as Aborted it SHALL release a lock that it took itself, and only such a one: a lock that belonged to this session before (`scripts/idd-tree-lock.sh mine --session-of`) stays, and one it took over from a session that is gone counts as taken. The choices are:

1. **Discard it.** `scripts/leftover-change.py discard` SHALL take the change out of the working tree and keep it, whole, in the git directory of the repository under `idd-discarded-changes/`; in a linked worktree that is the common git directory, since the one of the worktree is deleted with it. When HEAD holds files of the change, their removal SHALL be one commit on the current branch that holds nothing else and has `(#<N>)` at the end of its subject; the commit SHALL have no time limit of the script, since a git that is killed leaves its `index.lock`, and its hooks SHALL inherit no git setting of the script, `GIT_LITERAL_PATHSPECS` above all. When that commit fails, the change SHALL be back where it was; when its directory is there again meanwhile, or the move back fails, the change SHALL stay in the git directory and the reason SHALL name that place. When a file of the change has a staged version that is neither in HEAD nor in the working tree, nothing SHALL be discarded. Commits with code stay. `idd-plan` then looks the open change up again, goes on only when there is none, and names a new change, which is proposed after the approval. The new name SHALL differ from that of every discarded change of the issue, in this run and in later ones, because the `## Spec tasks` comment is posted once per name; `discard` prints one as `next_name`.
2. **See it first.** `scripts/leftover-change.py show` SHALL write one comment with the text of every `.md` file of the change: the proposal, the spec delta and the tasks. `idd-plan` SHALL post it through `gh-egress.sh`, and only then name the change in its plan as `proposed (change <name>)`; the plan presented in plan mode SHALL hold the same text, so that the approval covers it. A change to the text, or a discard after seeing it, goes through a new run of `idd-plan`.

When nobody can be asked, or neither is chosen, `idd-plan` SHALL end as Aborted, with no plan and the change as it was. Any `stop` of the script, and a comment that was not posted, end it as Aborted too. Wherever `idd-plan` ends as Aborted before it posts a plan, it SHALL post no `## Plan Aborted` comment, and a fixed block SHALL read the newest plan: an earlier approved one stays in force, so when it names the open change the person SHALL be told that `/idd-implement` would still apply that change, and when this cannot be read, that it could not. The script SHALL act only on the one change that `spec-change.py open-change` names, SHALL unpark it first when it is parked and then take the author's address out of its `.openspec.yaml` with `spec-change.py scrub-authors`, SHALL leave that file out of the comment, and SHALL answer `stop` with a reason, and exit 1, when there is no such change or more than one, when its directory is not found exactly once, when it cannot be unparked, and when its text is too long for one comment; it never shows a part.

Nothing compares the text that was shown with the files that are applied later (the decision on #497 leaves such a binding out).

#### Scenario: the open change is shown before the plan is approved

- **GIVEN** an issue with the open change `idd-7-x` of an interrupted run
- **WHEN** `/idd-plan #7` runs and the person chooses to see it first
- **THEN** the proposal, the spec delta and the tasks are posted on the issue before the plan names `idd-7-x`, and plan mode presents them with the plan

##### Example: what is shown of an open change

| the change | `show` |
| --- | --- |
| in the working tree, with a proposal, a delta, tasks and `.openspec.yaml` | the first three, in this order, each in a fence longer than any run of tildes in it; no address |
| parked, with `spec_dir: docs/spectra` | unparked, its `.openspec.yaml` without the address, then shown |
| parked, and the unpark fails | `stop`, no file |
| 60000 characters or more | `stop`, no file |

##### Example: what idd-plan does with the answer

| answer | plan line | the change |
| --- | --- | --- |
| discard it | `proposed (change <a new name>)` | in the git directory |
| see it first | `proposed (change idd-7-x)`, after it was posted | open |
| none | no plan is posted | open, as it was |
| not asked: another live session holds the tree lock | no plan is posted | open, as it was |

#### Scenario: the run ends before it posts a plan

- **GIVEN** the open change `idd-7-x`, and an earlier plan, approved, that names it
- **WHEN** `/idd-plan #7` ends as Aborted because the person chose neither
- **THEN** the person is told that `/idd-implement #7` would still apply `idd-7-x`

##### Example: what the closing block says

| the newest plan | the change it names | said |
| --- | --- | --- |
| `change idd-7-x` | open | `/idd-implement #7` would still apply it |
| `proposed (change idd-7-x)` | open | no earlier plan names an open change |
| `change idd-7-old` | not open | the same |
| `change idd-7-x` | the list of changes cannot be read | whether it is open could not be read |
| cannot be read | | that it could not be read |

##### Example: which lock is given back

| the tree lock before the question | said | after an Aborted |
| --- | --- | --- |
| none | `→ tree lock: taken` | free |
| of a session that is gone | `→ tree lock: taken` | free |
| of this session | `→ tree lock: held (it was there before)` | still this session's |
| of another live session | Aborted, before the question | still the other session's |

#### Scenario: the open change is discarded

- **GIVEN** the open change `idd-7-x`, whose files were committed on the current branch
- **WHEN** the person chooses to discard it
- **THEN** the branch has one more commit that removes `openspec/changes/idd-7-x/` and nothing else, and the files are still in the git directory

##### Example: where a discarded change goes

| the change was | commit | after it |
| --- | --- | --- |
| never committed | none | kept in the git directory; other staged work stays staged |
| staged only | none | the same, and out of the index |
| committed, with an edit since | one, its removal alone | the same; the edit is kept too |
| committed, and a hook refuses the commit | none | back where it was, `stop` |
| committed, and a hook looks for files with a glob pathspec | one, its removal alone | the hook finds them, as in any other commit |
| in a linked worktree that is removed later | none | still in the git directory of the repository |

##### Example: when nothing is discarded

| case | answer |
| --- | --- |
| a hook makes the directory again and refuses the commit | `stop`; nothing is put into that directory, and the reason names the kept copy |
| a file staged and then edited, not in HEAD | `stop`, naming the file; nothing moves |
| a hook that takes longer than the limit of the script's other calls | `ok`: it is waited for, and no `index.lock` is left |
| another live session holds the tree lock | `stop`; a parked change stays parked |

---
### Requirement: An archive undone before the push can be done again

`spectra archive` leaves a snapshot under `.spectra/snapshots/<date>-<change>`, which git ignores, so a `git reset` that undoes the archive commit leaves it there, and the next archive of the change stops with exit 1 and `Archive recovery snapshot already exists`. `references/spec-wrapper.md` step 5 SHALL name this message and give a block that moves the snapshots of this change, and no others, to a directory of its own under `.spectra/snapshots-set-aside/`, and deletes nothing. The block SHALL move them only when the earlier archive is undone as a whole: the change is under `changes/`, no directory of the archive is `<date>-<change>`, and the `specs/` of the spec directory has no difference from HEAD, untracked files counted whatever `status.showUntrackedFiles` says. When one of these does not hold, no snapshot is found or the move fails, it SHALL print one line that begins with `✗ spec re-archive:` and says which, in bash and in zsh, and the run stops. After the move the delta check and the archive are run once more; when the archive stops again, the run stops. An archive commit that was pushed SHALL NOT be undone: another change follows, as after a verify round.

#### Scenario: the earlier archive was undone with git reset

- **GIVEN** an archive commit that was not pushed and was undone with `git reset --hard`, and a snapshot of the change that is still there
- **WHEN** `spectra archive` stops because of the snapshot and the block runs
- **THEN** the snapshot is moved aside, and the archive can be run again

##### Example: when the snapshot is moved aside

| state of the working tree | snapshot of the change | the line begins with |
| --- | --- | --- |
| the change under `changes/`, not in the archive, main specs as in HEAD | moved, whole | `→ spec re-archive: moved the snapshot to` |
| the same, and the delta was changed since | moved, whole | `→ spec re-archive: moved the snapshot to` |
| a main spec changed, or a new one, not committed | stays | `✗ spec re-archive: openspec/specs differs from HEAD` |
| the change is also in the archive | stays | `✗ spec re-archive: idd-1-x is still under openspec/changes/archive` |
| the change is not under `changes/` | stays | `✗ spec re-archive: openspec/changes/idd-1-x is not in the working tree` |
| no snapshot of this change | none | `✗ spec re-archive: no snapshot of idd-1-x` |
| the directory for it cannot be made | stays | `✗ spec re-archive: the snapshot could not be moved` |

In every row the snapshots of changes whose names only begin or end alike stay where they are.

---
### Requirement: The change of an issue whose title has no slug has a fixed name

When the title of an issue has no ASCII letter or digit, the slug of the change name `idd-<N>-<slug>` is empty. `references/spec-wrapper.md` SHALL then name the change `idd-<N>-change`: `idd-<N>-` is no change name, and a change named `idd-<N>` is not found by `spec-change.py open-change`, so that a run that was interrupted after the propose would propose a second time.

#### Scenario: a change of an issue with a title in Chinese is found again

- **GIVEN** an open change `idd-19-change`
- **WHEN** `spec-change.py open-change --issue 19` runs
- **THEN** it answers `open` with that name

---
### Requirement: The link check compares a requirement without its trace blocks

`spec-change.py links` SHALL take a requirement that is at both revisions for a changed one only when its text differs by more than trace blocks, blank lines, separator lines (`---`, `***`, `___`) and spaces at the end of a line. This is what "whose text differs" means in requirement "Added and modified requirements carry an executable check", and it is how `archive-settle` compares a delta with a main spec. A change that corrects only the files listed in a trace block therefore gets no finding about a check that was missing before it. A requirement whose text differs is checked whatever happened to its trace blocks, and so is a new one. A whole trace block shown inside a code fence is left out of the comparison like any other; requirement "What only begins a trace block is text" says what is no block.

#### Scenario: a change that only corrects trace blocks

- **GIVEN** a requirement with a trace block and with neither an Example, a marked test nor a `No executable check:` line
- **WHEN** a commit changes only the files listed in the block, and the link check runs on that commit
- **THEN** it answers `ok`

##### Example: which edits of a requirement the link check reads as a change

| the range changes, in such a requirement | `status` |
| --- | --- |
| only the files its trace block lists | `ok` |
| takes the trace block away, or adds one | `ok` |
| only blank lines, a separator line or spaces at the end of a line | `ok` |
| one word of its text and the trace block | `missing` |
| only a trace block shown inside a code fence | `ok` |


<!-- @trace
source: idd-912-links-ignore-trace
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
-->


<!-- @trace
source: idd-912-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->

---
### Requirement: A trace block that the archive took out is put back

`spectra archive` replaces a modified requirement together with the `@trace` comments behind it, so what earlier changes recorded there is lost without a word. `spec-change.py archive-settle` SHALL compare each requirement that the change modified or renamed with the same requirement at HEAD (a renamed one with the requirement of its old name), and SHALL put back every trace block that it had there and no longer has. This holds whether or not the archive wrote a block of its own. A block is known by its `source:` line, and a comment shown inside a code fence does not count. Where trace blocks are looked for and put in, a requirement goes on to the next `### Requirement:` or `##` heading outside code fences, because Spectra's archive replaces all of that; another heading, such as `### Part`, does not end it.

When a code fence in the main spec at HEAD never closes, a block behind it cannot be told from one that is only shown, and it is not put back. `trace_missing` SHALL then name each trace block of earlier changes in the main spec at HEAD that the main spec no longer holds, by its `source:` line, as `<capability> / source: <change>`.

The blocks that are put back SHALL be as they were at HEAD, byte for byte, in their order; in a spec whose lines end in `\r\n` the lines of such a block end in `\n`. They SHALL stand in front of the block of the archived change, or behind the last line of the requirement when it has none. Two blank lines SHALL follow each block that is put in front of another one, and precede each block that is put behind the last line. Every other byte of the spec SHALL stay, so the block of the archived change keeps the blank lines that the archive left in front of it, and the blocks put back stand behind those. A requirement under `ADDED` is a new one: it gets no block of an earlier change, also when it takes a name that the same change renamed or removed. The answer SHALL name under `trace_written` the requirements that got a block, each as `<capability> / <requirement>`. A second run before the archive is committed SHALL write nothing.

#### Scenario: a later change modifies a requirement that has a block

- **GIVEN** a requirement with the trace block of `idd-1-x` at HEAD, and a change `idd-7-x` that modifies it and whose archive took the block out
- **WHEN** `archive-settle` runs for `idd-7-x`
- **THEN** the block of `idd-1-x` stands behind the new text again, and `trace_written` names the requirement

##### Example: which trace blocks come back after the archive

| at HEAD | the change, and the main spec after the archive | blocks of earlier changes after `archive-settle` |
| --- | --- | --- |
| `Alpha` with the block of `idd-1-x` | modifies `Alpha`; no block | the block of `idd-1-x`, byte for byte |
| the same | modifies `Alpha`; only the block of this change | the block of `idd-1-x`, in front of that one |
| the same | modifies `Alpha`; only the block of this change, with one blank line in front of it | the block of `idd-1-x`, in front of that one, with one blank line in front of it |
| `Alpha` with two blocks | modifies `Alpha`; no block | both, in their order |
| `Alpha` with the block of `idd-1-x` | modifies `Alpha`, and its delta holds a copy of the block | that block, once |
| the same | renames `Alpha` to `Omega`, with or without a new text; no block | the block, under `Omega` |
| the same | renames `Alpha` to `Omega` and adds a new `Alpha` | the block under `Omega`, none under `Alpha` |
| the same | removes `Alpha` and adds a new `Alpha` | none |
| `Alpha` with a `### Part` heading in its text, and the block of `idd-1-x` behind that text | modifies or renames `Alpha`; no block, or only the block of this change behind the text | the block of `idd-1-x`, behind the whole text and in front of the block of this change |
| `Alpha` with a block only inside a code fence | modifies `Alpha`; no block | none |
| `Alpha` with the block of `idd-1-x` behind a code fence that never closes | modifies `Alpha` and closes the fence; no block | none; `trace_missing` has `cap / source: idd-1-x` |
| the first row, with lines that end in `\r\n` | modifies `Alpha`; no block | the block of `idd-1-x`, once |
| any row | `archive-settle` a second time | no byte changes, and `trace_written` is empty |


<!-- @trace
source: idd-913-put-back-trace-blocks
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
-->


<!-- @trace
source: idd-912-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->


<!-- @trace
source: idd-912-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->

---
### Requirement: Every requirement of a change names the files of its issue

IDD commits the work before the archive, and `spectra archive` writes no `@trace` comment when the working tree holds no other change, so a requirement came out of the archive without one and nothing said so. When a requirement that the change added or modified has no `@trace` comment of this change outside code fences, `spec-change.py archive-settle` SHALL write one at its end, behind those of earlier changes: `source:` is the change, `updated:` the date in the name of its directory under `changes/archive/`, and `code:` lists the files of the issue, sorted. These are the files that requirement "A trace block names only files the issue changed" has in an emptied block: changed by the commits that name the issue, tracked by git, not under the spec directory, with a name that can stand in the comment. A requirement that is only renamed, or that does not belong to the change, SHALL get none. `trace_written` SHALL name each requirement that got a block, as `<capability> / <requirement>`.

When there is no such file, `archive-settle` SHALL write no block. That is so when no commit of this work names the issue (one that is on the remote's default branch already is not read), and when those that do changed only files that cannot be listed: specs, files that git no longer tracks, and files whose name cannot stand in the comment. It SHALL name under `trace_missing`, in the same form, each added or modified requirement that has no `@trace` comment of this change outside code fences, or one that lists nothing, and SHALL still answer `ok`. The contract SHALL print `trace_missing` and go on. A run after another commit that names the issue SHALL give these requirements their files.

#### Scenario: the work was committed before the archive

- **GIVEN** a change that adds a requirement, a commit `work (#7)` that changed `a.py`, and a working tree that held nothing else when the change was archived
- **WHEN** `archive-settle` runs with `--issue 7`
- **THEN** the requirement ends with a `@trace` comment of the change that lists `a.py`, and `trace_written` names the requirement

##### Example: which requirements get a trace block of the change

| requirement, after the archive | the commits that name the issue | after `archive-settle` |
| --- | --- | --- |
| added or modified, without a block of this change | changed `a.py` | a block with `a.py`, behind one of an earlier change; `trace_written` names the requirement |
| added, without one, with a `### Part` heading in its text | changed `a.py` | the same, behind the whole text |
| added, with one only inside a code fence | changed `a.py` | that one, and another one with `a.py` behind the text; `trace_written` names the requirement |
| the same | there are none | no other block; `trace_missing` names the requirement |
| renamed and modified, without one | changed `a.py` | a block with `a.py`, under the new name |
| only renamed, or not in the change | changed `a.py` | no block of this change |
| added, without one | there are none | no block; `trace_missing` names the requirement |
| added, without one | changed only files under the spec directory | no block; `trace_missing` names the requirement |
| added, without one | only deleted a file, or changed only `x-->.py` | the same |
| added, without one | are on the remote's default branch already | the same |
| added, with one that lists only a file of another commit | changed only files under the spec directory | the block lists nothing; `trace_missing` names the requirement |
| a requirement that `trace_missing` named, and a second run | another one changed `new.py` | a block with the file; `trace_missing` is empty |
| added, without one | changed `a.py`, deleted `gone.py`, renamed `old.py` to `new.py` | a block with `a.py` and `new.py` |
| added, without one | changed `a.py`, and files whose names are not UTF-8 or hold a line end, `-->` or `--!>` | `ok`, exit 0, a block with `a.py` |


<!-- @trace
source: idd-915-write-missing-trace-blocks
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
-->


<!-- @trace
source: idd-912-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->


<!-- @trace
source: idd-912-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->

---
### Requirement: What only begins a trace block is text

A spec can show how a trace block begins without showing its end, for example in a code fence, and the name of a file in a block can hold what ends one. `spec-change.py` SHALL take lines for a trace block only when the first one is `<!-- @trace` and nothing else, the last one starts with `-->`, and no line between them holds `-->`, is another line `<!-- @trace`, is a heading (one to six `#` and a space, behind at most three spaces), or starts a code fence or ends one (three or more backticks or tildes, behind any white space). Nothing else between them ends a block: a line that holds `--!>`, and `##` alone or with a tab behind it, belong to the block, so `links` reads no change of them. Where a block is rewritten, a carriage return inside a line is a character like any other, because the name of a file can hold one. All other lines are text. This SHALL hold wherever `links` and `archive-settle` leave trace blocks out of a comparison, look for them, rewrite them, or put a block in front of one. A whole block inside a code fence is a block for the comparison and for the rewriting, because Spectra has written one there; it is none where `archive-settle` looks for the blocks that a requirement has.

The name of a file can break the block that the archive wrote, so that it is none by this rule and the other names in it are not checked. In each requirement that the change adds, modifies or renames, as far as requirement "A trace block that the archive took out is put back" reads it, `archive-settle` SHALL count the lines outside trace blocks that are `<!-- @trace` or `source: <the archived change>` or start with `-->`. When there are more of them than in the text that the delta has for the requirement or, when it has none, than there were at HEAD under the old name, the answer SHALL be `mismatch` and name the capability and the requirement, and nothing SHALL be written.

#### Scenario: a spec shows how a trace block begins

- **GIVEN** a requirement whose code fence shows only the line `<!-- @trace`, followed by a list and by a real trace block
- **WHEN** a commit changes one word of the list and the files of the block, and the link check runs on that commit
- **THEN** it answers `missing`, as for any other change of the text

##### Example: what is no trace block

Each of these stands in front of a list with indented items; a real trace block follows, in the first column behind the list, in the second in the next requirement.

| in front of the list | `links`, when one word of the list and the files of the real block change | the list after `archive-settle`, and after a second run |
| --- | --- | --- |
| a code fence that shows only `<!-- @trace` | `missing` | unchanged |
| a code fence that shows the first lines of a block, cut short with `...` | `missing` | unchanged |
| a code fence that shows a block whose `-->` stands behind the name of a file | `missing` | unchanged |
| the first lines of a block, outside a code fence | `missing` | unchanged |
| a code fence that shows a whole block | `missing` | unchanged |

##### Example: specs made at random

The specs are made from fixed seeds, out of whole blocks, texts that only begin one, code fences, headings, lists and comments. In the last two rows each capability has a block of the change that lists files named `secret…`, one of them with an odd name.

| run | result |
| --- | --- |
| `links`, on a commit that changes some of their lines and adds blocks | names exactly the requirements that changed outside trace blocks |
| `archive-settle`, after an archive that modified some requirements | every line outside trace blocks is as the archive left it, and each of these requirements has a block of the change, behind its text |
| `archive-settle` a second time | no byte changes |
| `archive-settle`, with the odd names | `mismatch`, names exactly the capabilities with a block that a name breaks; no byte changes |
| the same without those capabilities | `ok`, and no spec holds `secret` |

#### Scenario: the name of a file breaks the block of the change

- **GIVEN** a change that only renames a requirement, and a working tree with the untracked files `mail/secret.md` and `mail/Anna --> payroll.md`, whose names Spectra wrote into the block of the change
- **WHEN** `archive-settle` runs
- **THEN** it answers `mismatch` and names the capability and the requirement, and nothing is written

##### Example: odd names in the block of the change

Each block lists `a.py` of the issue, the untracked `mail/secret.md` and one more untracked file.

| the change | the name of the other file | `archive-settle` |
| --- | --- | --- |
| adds, modifies or only renames a requirement | `a`, a carriage return and `b.md` | `ok`; the block lists `a.py`, and `untraced` names the other two |
| only renames one | `Anna --> payroll.md` | `mismatch`, names the requirement |
| only renames one | `c`, a line feed, and `# d.md` or `-->d.md` | `mismatch`, names the requirement |
| modifies one with a `### Part` heading in its text | `Anna --> payroll.md` | `mismatch`, names the requirement |
| only renames one whose text shows the first lines of a block of the change | `plain.md` | `ok`; the block lists `a.py`, and `untraced` names the other two |


<!-- @trace
source: idd-912-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->


<!-- @trace
source: idd-912-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->
