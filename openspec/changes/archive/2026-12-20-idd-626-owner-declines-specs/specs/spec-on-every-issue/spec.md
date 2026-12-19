## ADDED Requirements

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

## MODIFIED Requirements

### Requirement: Every implemented issue leaves a spec change or a declared exemption

When an issue is implemented, the step that finishes the implementation SHALL post a `## Implementation Complete` comment that carries the marker `<!-- idd:comment type=implementation-complete -->` and exactly one line that starts with `**Spec**:`. The line SHALL take one of four forms: `**Spec**: change <name>` followed by further names separated by commas when the issue has more than one change (each name is a Spectra change the branch archives); `**Spec**: no behaviour change`; `**Spec**: third-party clone`; or `**Spec**: declined by the repository owner`, only as requirement "The owner of a repository can decline specs once" states. The tier of the Diagnosis (Simple, Plan, Spectra or SDD-warranted) SHALL NOT decide which form is used; it decides only which steps come before the implementation. An issue whose trusted Diagnosis records the type meeting is not implemented and has no such comment.

`no behaviour change` SHALL be declared only in one of four cases, and no other case SHALL be treated as one of them because it resembles it: (a) the change touches only documentation or narrative text that nothing executes; (b) the deliverable is a one-off analysis, a script with no caller together with its report; (c) the change touches only tests or CI configuration; (d) a refactor after which, for every skill, script, hook and rule in the repository, none of these differ: the text it prints or posts, its exit code, the files it writes or deletes, the remote calls it makes, the questions it asks, and the steps it runs. A skill file, a rule file and a reference that a skill executes are not documentation: rewording one is case (d) only when every step, question, command and output of the skill stays the same. `third-party clone` SHALL be declared when the session account cannot write to the repository.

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

---

### Requirement: Spec changes go through Spectra behind IDD wrappers

`idd-implement` SHALL be the wrapper for the Simple tier, and for a Plan-tier issue in an unattended run; `idd-plan` SHALL be the wrapper for the Plan tier in an attended run. Both SHALL follow one shared contract kept in `references/spec-wrapper.md`. Which phase of `idd-all` invokes which skill stays stated once, in the dispatch table of `skills/idd-all/SKILL.md`; this requirement constrains what the invoked skills do. A wrapper SHALL create one Spectra change per issue, named `idd-<N>-<slug>`, SHALL produce the proposal, the spec delta and the tasks through Spectra's propose workflow, and SHALL implement the tasks through Spectra's apply workflow, with the test of each Example written before the code it checks. The Implementation Plan comment (the Plan tier, or `idd-implement` Step 2) SHALL carry exactly one line that starts with `**Spec plan**:`, in one of five forms: `proposed (change <name>)`, which `idd-plan` writes before plan mode and replaces with `change <name>` once the maintainer approves; `change <name>`; `no behaviour change (<a|b|c|d>)`; `third-party clone`; or `declined by the repository owner`. Later steps read the decision from that line. `idd-implement` posts its own plan line before it proposes, and a fix round posts a plan line naming `change idd-<N>-fix<k>` before it proposes the fix change, so a run that is cut off finds a plan that names its change; in an attended Plan-tier run through `idd-plan`, the change is proposed only after `idd-plan` has written `change <name>` on approval. `scripts/spec-change.py plan --comments <file>` SHALL read it: from the comments as the REST API returns them, it takes the newest comment by an `OWNER`, `MEMBER` or `COLLABORATOR` whose body starts, after leading whitespace, with the heading `## Implementation Plan` (followed by the end of the line, a space or `(`), reads its `**Spec plan**:` line outside code fences, and prints one JSON line with `form` (`proposed`, `change`, `no-behaviour-change`, `third-party-clone`, `declined`, `none` when there is no such comment or line, or `invalid`) and `change`, exiting 0, 1 for `invalid`, or 2 when the file cannot be read. Before it proposes or posts anything, `idd-implement`, finding an open change of the issue, SHALL run that command and SHALL go on with the change only when the form is `change` with the same name; under any other form it SHALL stop and say how to go on: run `/idd-plan`, which presents the Implementation Plan for approval again and, on approval, writes `change <name>` for the open change. `idd-plan` does not run this check: a fixed bash block in its Step 2 SHALL look up the issue's open `idd-<N>-` change through `scripts/spec-change.py open-change`, the same command the contract's step 3 calls (it runs `spectra list --json` and `spectra list --parked --json`), and SHALL print one line that starts with `→ idd-plan change lookup: ` and ends with the name of the first such change (active before parked), with `new` when there is none, or with `stop: ` and a reason when either list cannot be read or is not JSON. When the issue number in the shell of that block (`NUMBER`) is unset, empty, starts with `0` or is not a decimal number, the block SHALL print the `stop: ` line without running either list command: the name filter would otherwise match nothing, or another issue's change, and the issue would be reported as having no open change. `idd-plan` names an open change in its plan instead of choosing a new name, and stops when the line says `stop:`. When the list of changes cannot be read, or is not JSON, the wrapper SHALL stop rather than treat the issue as having none. Invoked directly on a Plan-tier issue that has no open change, in an attended run, `idd-implement` SHALL offer `/idd-plan` before it proposes; in an unattended run, or when `idd-all` or `idd-plan` calls it, it does not ask. Having a change skips only the TaskList it would otherwise build. When Spectra's propose workflow leaves the change parked, the wrapper SHALL take it out of the parked state itself before apply, and only that change. In a run that `references/unattended-contract.md` marks as unattended, the wrapper SHALL tell Spectra's propose and apply skills not to ask questions and to record each choice they would have asked about as a line starting with `ASSUMPTION:` in the artifact. For the Simple tier the wrapper SHALL use the light form: no discuss step and no design artifact. For the Plan tier in an attended run, `idd-plan` SHALL present the Implementation Plan for approval in plan mode and SHALL NOT propose; on approval it SHALL hand the issue and the change name to `idd-implement`, which proposes in the light form and applies, as in the Simple tier. After it proposes, `idd-implement` SHALL NOT edit a plan comment whose heading is `## Implementation Plan (Plan tier)`, which is the plan the maintainer approved: it SHALL post the tasks of the change in a separate comment that starts with `## Spec tasks (change <name>)`, one task per line and without checkboxes, unless an `OWNER`, `MEMBER` or `COLLABORATOR` has already posted such a comment for that change. The newest plan, whose heading decides this, is the comment that `scripts/spec-change.py plan` reads: a plan or a `## Spec tasks` comment posted by an account without write access counts as neither. Where the newest plan is the one `idd-implement` posted itself, it replaces the list of that comment with the tasks and leaves its single `**Spec plan**:` line as it is. Approving the proposal itself in plan mode is not part of this requirement (#497). A Plan-tier issue in an unattended run goes to `idd-implement` as it does today and takes the light form. For the Spectra tier the existing chain of discuss, propose and apply stays as it is, preceded by the same preflight as the other tiers; that preflight SHALL run before any check that Spectra is installed, so that a third-party clone proceeds without Spectra, and Spectra's propose skill SHALL receive the same instructions on Examples, unique titles and test markers as in the other tiers. When a Spectra-tier issue is run by hand from the hand-off that `idd-diagnose` prints, the same preflight SHALL run before `/spectra-discuss`, and the issue SHALL be closed out as the contract's steps 5 and 6 say. When the issue has a change, the checklist of its Implementation Complete comment, headed `### Checklist (synced from tasks.md)`, SHALL copy the checkbox lines of the archived `tasks.md` of each change in order; the Spectra tier posts no `### Checklist` and its checklist lives in the issue body under `## Current Status` > `### Tasks`. The preflight call SHALL turn the account's permission into `--can-write` the same way in the shared contract and in `idd-all` Phase 3b, and SHALL stop on any outcome other than `ready`, `third-party` or `declined`. Outside the wrappers and the shared contract, no IDD skill SHALL depend on the arguments or the output of Spectra's propose or apply skills for the Simple and Plan tiers.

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
| 7 | `idd-7-a` | `idd-7-b` | `→ idd-plan change lookup: idd-7-a` |
| 7 | `idd-70-x` | none | `→ idd-plan change lookup: new` |
| 70 | `idd-7-x` | none | `→ idd-plan change lookup: new` |
| 7 | the list command fails | none | a line that starts with `→ idd-plan change lookup: stop:` |
| 7 | none | the list command fails | a line that starts with `→ idd-plan change lookup: stop:` |
| 7 | text that is not JSON | none | a line that starts with `→ idd-plan change lookup: stop:` |
| 7 | none | text that is not JSON | a line that starts with `→ idd-plan change lookup: stop:` |
| not set | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| empty | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| `abc` | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| `#7` | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| `.*` | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |
| `07` | `idd-7-x` | none | a line that starts with `→ idd-plan change lookup: stop:` |

In every row the block prints exactly one line and does not read the issue's comments. In the first ten rows it runs only the two list commands; in the last six, where the shell holds no usable issue number, it runs neither.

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

---

### Requirement: idd-implement posts no plan of its own when an approved plan exists

Before it posts a plan or proposes, `idd-implement` SHALL run `scripts/spec-change.py plan` on the issue's comments. The answer SHALL carry `approved_plan`, which is true only when the newest Implementation Plan by an `OWNER`, `MEMBER` or `COLLABORATOR` has a heading line that is exactly `## Implementation Plan (Plan tier)` and its `**Spec plan**:` line has the form `change`, `no-behaviour-change`, `third-party-clone` or `declined`. When it is true, `idd-implement` SHALL NOT post an Implementation Plan of its own and SHALL follow that plan line: propose the named change in the light form, or propose nothing for the other three.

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
| `## Implementation Plan (Plan tier)` | `bogus` | not given | false | `invalid` | 1 |
| no plan | — | not given | false | `none` | 0 |
| `## Implementation Plan (Plan tier)` | `change idd-7-x` | `idd-7-x` | true | `change` | 0 |
| `## Implementation Plan (Plan tier)` | `change idd-7-x` | `idd-7-y` | true | `mismatch` | 1 |
| `## Implementation Plan (Plan tier)` | `no behaviour change (a)` | `idd-7-x` | true | `mismatch` | 1 |

---

### Requirement: A repository without Spectra stops and a third-party clone proceeds

Before a wrapper creates any artifact or commit for an implementation, it SHALL run `scripts/spec-change.py preflight --cwd <dir> --can-write <yes|no>`, which prints one JSON line with `status`. Spectra's command is `spectra` (the desktop app) or `spxa` (the npm package `@kaochenlong/spxa`); the preflight SHALL count either one on PATH as Spectra, except as requirement "A missing Spectra command names its cause" states for an installed desktop app. `third-party` (the session account cannot write to the repository): the wrapper SHALL NOT create `openspec/`, SHALL NOT install anything, SHALL implement the issue as it was implemented before this capability, and SHALL declare `**Spec**: third-party clone`. `declined` (requirement "The owner of a repository can decline specs once"): the wrapper SHALL proceed as for `third-party`, with that requirement's declaration. `linked-worktree` (the working tree is a git linked worktree, where Spectra writes into the main working tree), `install-spectra` (neither command on PATH) and `init-openspec` (no `openspec/` directory): the wrapper SHALL stop before it creates anything, and SHALL print the reason and, for the last two, how to install Spectra or the `init` command of the command found; `install-spectra` stops unless the install step of requirement "An attended run installs spxa after the person agrees once" installs `spxa` and the preflight run again prints `ready`. `error` (the directory is not a git repository, `.spectra.yaml` cannot be read, or it names a spec directory that is absolute, empty, starts with `-` or leaves the repository): the wrapper SHALL stop and report it. The wrapper SHALL also stop when the command prints nothing, prints something that is not one JSON line, prints a status not named here, or prints a status with an exit code that does not belong to it. `ready`: the wrapper proceeds. The command SHALL exit 0 for `ready`, `third-party` and `declined`, 1 for the three stops and 2 for `error`. The wrapper SHALL pass `--can-write yes` only when the account's permission on the repository reads as write, maintain or admin, and `--can-write no` only when it reads as read, triage or none; when the permission cannot be read, the wrapper SHALL stop before it runs the preflight.

#### Scenario: The maintainer's own repository has no Spectra

- **GIVEN** a repository the session account can write to and neither `spectra` nor `spxa` on PATH
- **WHEN** `idd-implement` starts on a Simple-tier issue in an unattended run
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
| `yes` | no | `spxa` only | no | `init-openspec`, the message names `spxa init` | 1 |
| `yes` | `--cwd` is not a git repository | any | any | `error` | 2 |
| `yes` | no | `spectra` | yes, but `.spectra.yaml` cannot be read | `error` | 2 |
| a value other than `yes` or `no` | any | any | any | usage error | 64 |
