# superpowers-integration Specification

## Purpose

TBD - created by archiving change 'idd-depend-on-superpowers'. Update Purpose after archive.

## Requirements

### Requirement: Superpowers install-time dependency declaration

The IDD plugin manifest SHALL declare `superpowers` as a plugin dependency resolved from the `claude-plugins-official` marketplace (unversioned), and the IDD root marketplace manifest SHALL list `claude-plugins-official` in `allowCrossMarketplaceDependenciesOn`.

#### Scenario: Fresh install auto-installs superpowers

- **WHEN** a user installs `issue-driven-dev` and `superpowers` is not yet installed
- **THEN** Claude Code resolves and installs `superpowers` automatically and lists it as an added dependency in the install output

#### Scenario: Cross-marketplace resolution is allowlisted

- **WHEN** dependency resolution evaluates the `superpowers` entry from the IDD marketplace
- **THEN** resolution proceeds without a `cross-marketplace` error because the root marketplace allowlist contains `claude-plugins-official`

---
### Requirement: Dual pre-flight at delegation sites

Each delegation site SHALL verify, before delegating: (1) the `superpowers` plugin is present — in a directory the caller declared in `IDD_PLUGIN_DIRS`, or else in the local plugin cache — and (2) the target skill exists by name within the copy that was found. On either failure the invoking skill SHALL abort with an error message containing the one-step install command `claude plugin install superpowers@claude-plugins-official`. The invoking skill SHALL NOT fall back to built-in equivalent process descriptions and SHALL NOT silently degrade. The sole documented exception is the audited operator override `IDD_SKIP_PLUGIN_CHECK=1`, which prints a stderr warning and exits 0 — an explicit, logged operator action, not a silent degrade (R2 verify reconciliation).

The check is `scripts/check-plugin-presence.sh`; it serves every plugin it is asked about (`check-ralph-loop.sh` included), and the rules below hold for all of them. `IDD_PLUGIN_DIRS` declares plugins the caller loaded from a path (`claude --plugin-dir`, the Agent SDK's `plugins=[{"type": "local", "path": ...}]`), which are not in the plugin cache:

- The value is entries separated by `:`; empty entries are skipped. Each entry is exactly one of two shapes: a plugin root, which has its own `.claude-plugin/plugin.json` and whose subdirectories are not looked at; or a folder of plugins, which has no `.claude-plugin/plugin.json` of its own and whose immediate subdirectories that have one are plugins, read in name order.
- A plugin counts when its `plugin.json` is a JSON object whose `name` is a string equal to the plugin name asked for. Nothing else is compared; the marketplace argument is not. The first entry, in declared order, that holds the plugin decides.
- An entry does not count for exactly these reasons and no other, and none may be added by analogy: it is not an absolute path; it contains a line break; it does not exist; it is not a directory; it is a folder whose contents cannot be listed; it holds no `plugin.json`, itself or in a subdirectory; its `plugin.json` cannot be read, is not valid JSON, or is not an object with a string `name`; the name is a different one.
- When a declared entry holds the plugin, the check SHALL print one stderr line naming that directory, SHALL NOT consult the plugin cache or the enabled state, and with a skill argument SHALL look for `skills/<skill>/SKILL.md` in that directory only (exit 1 when it is missing there, whatever the cache holds).
- When no declared entry holds the plugin, the plugin cache is checked as before, with one stderr line saying so; when the cache does not hold it either, the not-found message SHALL list every declared location checked, each with its reason.
- Parsing the declaration is done by `scripts/plugin-dirs.py`. When `python3` is not on PATH, or the helper fails, no declared entry counts (fail closed); a stderr line says so and the plugin cache is still checked.
- When `IDD_PLUGIN_DIRS` is unset or empty, the check's stdout, stderr and exit status SHALL be byte-identical to the check before this variable existed. The exit statuses stay 0 (present), 1 (missing), 2 (usage error), 3 (installed but disabled).

A declared directory is trusted as the filesystem cache is: it counts whether or not the session really loaded it. This grants nothing beyond `IDD_SKIP_PLUGIN_CHECK=1`, and the stderr line leaves an audit trail.

#### Scenario: Plugin absent triggers fail-fast

- **WHEN** `idd-implement` reaches the TDD delegation site and the `superpowers` plugin is neither in a declared directory nor in the plugin cache
- **THEN** the skill aborts and the error message contains the literal install command

#### Scenario: Plugin present but target skill renamed upstream

- **WHEN** the `superpowers` plugin is present but a target skill name is not found in the copy that was found
- **THEN** the skill aborts and the error message names the missing skill; no built-in fallback executes

#### Scenario: Plugin loaded from a path

- **WHEN** the session loaded `superpowers` with `claude --plugin-dir` and the caller declared that directory in `IDD_PLUGIN_DIRS`, while the plugin cache holds no copy, or a disabled or older one
- **THEN** the pre-flight passes on the declared copy, stderr names the directory, and the skill check looks in that directory

##### Example: a plugin loaded from a declared directory

| `IDD_PLUGIN_DIRS` | plugin cache | arguments | exit | stderr contains |
| --- | --- | --- | --- | --- |
| `<D>/sp` (`name` is `superpowers`) | empty | `claude-plugins-official superpowers` | 0 | `IDD_PLUGIN_DIRS` and `<D>/sp` |
| `<D>/plugins` (subdirectory `superpowers/` holds the plugin) | empty | `claude-plugins-official superpowers` | 0 | `<D>/plugins/superpowers` |
| `<D>/one:<D>/two` (only `two` is `superpowers`) | empty | `claude-plugins-official superpowers` | 0 | |
| `<D>/sp` | empty | `some-other-marketplace superpowers` | 0 | |
| `<D>/sp` | a copy, disabled in `claude plugin list` | `claude-plugins-official superpowers` | 0 | no `DISABLED` |
| `<D>/with space/sp` (has the skill) | empty | `claude-plugins-official superpowers systematic-debugging` | 0 | |
| `<D>` (subdirectory `ralph-loop/`), through `check-ralph-loop.sh` | empty | (none) | 0 | |

##### Example: the declared copy decides the skill check

| declared copy has the skill | cache copy has the skill | exit | stderr contains |
| --- | --- | --- | --- |
| yes | no copy | 0 | |
| no | yes | 1 | `<D>/sp/skills/systematic-debugging/SKILL.md` and the install command |
| yes | no | 0 | |

##### Example: a declared entry that does not count

`IDD_PLUGIN_DIRS` is `rel/sp:<D>/missing:<D>/wrong:<D>/empty:<D>/broken:<D>/noname`, the plugin cache is empty, the arguments are `claude-plugins-official superpowers`: exit 1, the install command, the searched cache path, and one line per entry:

| entry | line |
| --- | --- |
| `rel/sp` | `rel/sp: not an absolute path` |
| `<D>/missing` | `<D>/missing: does not exist` |
| `<D>/wrong` (`name` is `not-superpowers`) | `<D>/wrong: plugin.json names 'not-superpowers'` |
| `<D>/empty` (no `plugin.json` anywhere) | `<D>/empty: no plugin.json here or in its subdirectories` |
| `<D>/broken` (truncated JSON) | `<D>/broken: plugin.json is not valid JSON` |
| `<D>/noname` (`"name": 7`) | `<D>/noname: plugin.json has no string "name"` |

`IDD_PLUGIN_DIRS=":"` exits 1 and reports that there is no entry. `<D>/wrong` with a copy in the plugin cache exits 0 through the cache and says `using the plugin cache`.

#### Scenario: No declaration leaves the check unchanged

- **WHEN** `IDD_PLUGIN_DIRS` is unset or empty
- **THEN** every output and exit status is the one the check gave before the variable existed

##### Example: no declaration leaves the check unchanged

| `IDD_PLUGIN_DIRS` | plugin cache | exit | stderr |
| --- | --- | --- | --- |
| empty | empty | 1 | exactly the earlier not-found message, starting `✗ superpowers plugin not found.` |
| unset | empty | 1 | the same bytes as with the empty value |
| empty | an enabled copy | 0 | nothing |

#### Scenario: python3 is missing

- **WHEN** `IDD_PLUGIN_DIRS` is set and `python3` is not on PATH
- **THEN** no declared entry counts, stderr says the declaration was not read, and the plugin cache is still checked

##### Example: python3 is missing

| declared copy | cache copy | exit | stderr contains |
| --- | --- | --- | --- |
| yes | none | 1 | `python3 is not on PATH` |
| yes | yes | 0 | |


<!-- @trace
source: idd-403-plugin-dirs
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/plugin-dirs.py
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/scripts/check-plugin-presence.sh
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh
-->

---
### Requirement: Process-discipline delegation

`idd-implement` SHALL delegate its TDD execution loop to `superpowers:test-driven-development` and its pre-completion check to `superpowers:verification-before-completion`. `idd-diagnose` SHALL delegate the bug-type root-cause-analysis execution framework to `superpowers:systematic-debugging`. IDD-specific wrapper discipline — issue-anchored commits referencing `#N`, scope control, and report/comment formats — SHALL remain owned by IDD and SHALL NOT be delegated.

#### Scenario: TDD loop delegates while commit discipline stays

- **WHEN** `idd-implement` executes implementation for an issue
- **THEN** the RED-GREEN-REFACTOR execution follows `superpowers:test-driven-development`, and each commit still references the issue number per IDD discipline

#### Scenario: Bug RCA delegates while report format stays

- **WHEN** `idd-diagnose` runs the diagnosis step for a bug-type issue
- **THEN** the investigation framework follows `superpowers:systematic-debugging`, and the Diagnosis Report structure posted to the issue remains the IDD template

---
### Requirement: Kept disciplines are excluded from delegation

`idd-verify` ensemble backend resolution, worktree isolation, and planning disciplines (idd-plan / Spectra — explicitly including the `brainstorming` and `writing-plans` counterparts) SHALL NOT delegate to `superpowers`. A non-binding hand-off pointer surfaced by `idd-issue` or `idd-diagnose` that names `superpowers:brainstorming` as an optional pre-implementation staging destination for the user is NOT delegation — IDD's own planning flow does not invoke it, and the user chooses whether to follow the pointer — and it is permitted; that pointer is governed by the "Pre-implementation staging hand-off to superpowers" requirement.

#### Scenario: Verify backend unaffected

- **WHEN** `idd-verify` resolves its ensemble backend
- **THEN** resolution follows the existing `idd-verify` spec chain (pai canonical → vendored fallback → manual fan-out) with no `superpowers` involvement

#### Scenario: Planning disciplines remain superpowers-free

- **WHEN** `idd-plan` or the Spectra planning skills execute
- **THEN** their skill definitions contain no `superpowers:` invocation (mechanical check: `grep -rn 'superpowers:' plugins/issue-driven-dev/skills/idd-plan/` returns zero hits)


<!-- @trace
source: reshape-plan-preimpl-tier
updated: 2026-07-08
code:
  - plugins/issue-driven-dev/skills/.impeccable/hook.cache.json
-->

---
### Requirement: Pre-implementation staging hand-off to superpowers

The IDD plugin README SHALL contain an IDD-to-superpowers stage-mapping table that maps each IDD pipeline stage to its superpowers counterpart and marks the `idd-verify` ensemble and the `idd-close` audit trail as IDD-unique (no superpowers counterpart). For a design-heavy issue, `idd-issue` (at its issue-creation summary step) and `idd-diagnose` SHALL surface a non-binding hand-off pointer naming `superpowers:brainstorming` as the pre-implementation staging destination. IDD SHALL NOT add a self-built brainstorming or plan-writing skill; no skill named `idd-brainstorm` or `idd-write-plan` SHALL exist.

#### Scenario: README documents the stage mapping

- **WHEN** a reader opens the IDD plugin README
- **THEN** a stage-mapping table maps IDD pipeline stages to superpowers counterparts and explicitly marks the verify ensemble and close audit trail as having no superpowers counterpart

#### Scenario: Design-heavy issue surfaces the brainstorming pointer

- **WHEN** `idd-diagnose` classifies an issue as design-heavy (Plan tier or Spectra tier)
- **THEN** the emitted output contains a non-binding pointer naming `superpowers:brainstorming` as the pre-implementation staging destination, and the pointer does not cause IDD to invoke that skill itself

#### Scenario: No self-built staging skill is added

- **WHEN** the IDD plugin skill set is enumerated
- **THEN** no skill named `idd-brainstorm` or `idd-write-plan` exists (mechanical check: the `plugins/issue-driven-dev/skills/` directory contains neither)

<!-- @trace
source: reshape-plan-preimpl-tier
updated: 2026-07-08
code:
  - plugins/issue-driven-dev/skills/.impeccable/hook.cache.json
-->

---
### Requirement: A plugin's own files are found where it was loaded from

A skill that needs a directory or the version of another plugin SHALL ask `scripts/plugin-dirs.py locate --plugin <name> --marketplace <marketplace> --min <version>` and SHALL NOT list the plugin cache itself. The command answers with the first directory declared in `IDD_PLUGIN_DIRS` that holds the plugin, and only when none does with the highest `x.y.z` folder of the plugin cache. The version is the folder's name in the cache and `version` of `plugin.json` in a declared directory. The status is one of four, and no other: `ok`; `absent`; `too-old`; `version-unknown`, a declared directory whose `plugin.json` gives no version that is exactly `x.y.z` (`0.7.0-rc.1` and `0.7.0dev` are not), which is not taken for new enough. The cache never stands in for a declared plugin that is too old or has no version: the session runs the declared one.

#### Scenario: perspective-writer loaded from a path without a version

- **GIVEN** `IDD_PLUGIN_DIRS` names a perspective-writer whose `plugin.json` has no `version`
- **WHEN** `idd-comment` writes a reply
- **THEN** the reply is posted without calibration and the reason given is that the version is unknown, not that it is too old

##### Example: what locate answers

| Declared | Plugin cache | Status and source |
| --- | --- | --- |
| nothing | nothing | absent |
| nothing | 0.9.0 and 0.11.0, a folder `latest` | ok, 0.11.0 from the cache |
| at the floor | 0.11.0 | ok, declared |
| below the floor | 0.11.0 | too-old, declared |
| no version, or one that is not exactly `x.y.z` (`main`, `0.7.0-rc.1`, `0.7.0dev`) | 0.11.0 | version-unknown, declared |
| entries without this plugin | 0.11.0 | ok, from the cache |

##### Example: where a plugin's files and version are read

| perspective-writer | Reply |
| --- | --- |
| cache holds 4.9.0, 4.13.1 and 4.2.0 | calibrated |
| cache holds 4.9.0 only | not calibrated, too-old |
| declared at 4.13.0, not in the cache | calibrated |
| declared at 4.12.9, 4.13.1 in the cache | not calibrated, too-old |
| declared without a version | not calibrated, version-unknown |

<!-- @trace
source: idd-824-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/lib/verifyhistory.py
  - plugins/issue-driven-dev/scripts/verify-round.py
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/reviewrules.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
  - plugins/issue-driven-dev/scripts/plugin-dirs.py
  - plugins/issue-driven-dev/scripts/close-stage.py
tests:
  - plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh
  - plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh
  - plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh
-->

---
### Requirement: The Implementation Plan records where the direction was decided

superpowers asks for a brainstorm before plan mode unless there has been one. The Implementation Plan comment that `idd-plan` posts for a code issue SHALL hold exactly one line that begins with `Brainstorm:`, posted before `EnterPlanMode`, in one of two forms: `Brainstorm: 方向已在 Diagnosis 定案（<link>）`, with the address of the newest trusted Diagnosis comment, or `Brainstorm: 不需要（<reason>）` when there is no direction to choose. This line meets the condition; `idd-plan` SHALL NOT invoke a brainstorming skill, and without the line it SHALL NOT enter plan mode. The address SHALL come from the choice of `scripts/latest-diagnosis.py`; when it cannot be read, `idd-plan` ends as Aborted.

`idd-plan` SHALL judge this before it asks about an open change of the issue, so that a run that ends here has discarded and posted nothing. When an open question remains whose answer changes what is made (the scope, the behaviour a user sees), `idd-plan` SHALL post no plan, SHALL NOT enter plan mode, and SHALL end as Aborted, with the line `→ idd-plan: Aborted: the direction is not decided in the Diagnosis; run /idd-diagnose #<N>` and the questions; it posts no `## Plan Aborted` comment, since it posted no plan. An earlier approved plan stays in force, so it ends as capability `spec-on-every-issue`, requirement "An open change is shown or discarded before a plan names it", says for a run that posted no plan; `idd-diagnose` settles them in its own way and writes them into a new Diagnosis. A choice between ways to build the same thing is no open direction: the plan makes it under `### Decision Points`. A run of `idd-all` ends there, as at every Aborted of `/idd-plan`.

A Meeting Plan has no such line.

#### Scenario: A plan of a code issue goes to plan mode

- **GIVEN** a code issue whose newest trusted Diagnosis chose one of three designs
- **WHEN** `/idd-plan` posts the Implementation Plan and enters plan mode
- **THEN** the comment holds `Brainstorm: 方向已在 Diagnosis 定案（<the address of that Diagnosis>）`, and no brainstorming skill was invoked

##### Example: the Brainstorm line of a plan

| comments of the issue | the block that reads the address prints |
| --- | --- |
| Diagnosis by the owner, a newer one by a member, a newest one by an account that cannot write | `→ Diagnosis:` and the address of the member's |
| a Diagnosis only by an account that cannot write | `✗ idd-plan: the address of the Diagnosis could not be read; stopping` |
| the comments cannot be read | the same |

The plan template holds the line once, before `### Files & Changes`.

#### Scenario: The direction is still open

- **GIVEN** a Diagnosis that lists two scopes and chooses neither
- **WHEN** `/idd-all` in attended mode reaches `/idd-plan`
- **THEN** no plan is posted, plan mode is not entered, and the run ends with the line that names `/idd-diagnose`