# local-ci-gate Specification

## Purpose

Defines how IDD decides whether a commit passes CI using a command configured on the local machine, and how that result relates to remote CI and releases.

## Requirements

### Requirement: Local mode is the default

The gate SHALL treat a missing `ci` object or missing `ci.mode` as `local` in every repository. A `ci.mode` of `remote` SHALL exit 10 without running any command, unless the call asks for local mode (requirement "The gate can be asked for local mode"). Any other mode value SHALL exit 4.

#### Scenario: No ci configuration and no command

- **WHEN** the gate runs in a clone whose config has no `ci` object
- **THEN** it exits 3 with `RESULT=not-configured` and runs nothing

#### Scenario: Remote mode selected

- **WHEN** `ci.mode` is `remote`
- **THEN** it exits 10 with `RESULT=remote` and runs nothing


<!-- @trace
source: idd-local-ci-gate
updated: 2026-11-02
code:
  - CLAUDE.md
-->

---
### Requirement: The command comes only from untracked local configuration

The gate SHALL read the command only from `ci.command` in `.claude/.idd/local.json` at one root, and SHALL NOT search parent directories or a superproject. The root is one of these three (a closed list): the repository root of an ordinary clone; the main worktree root for a linked worktree; the submodule's own work tree for a submodule checkout. A submodule checkout is recognised only when all three hold: `<root>/.git` is a regular file that is not a symbolic link, the git directory git reports is also its common directory and is the directory that file names, and `git rev-parse --show-superproject-working-tree` prints a path. Its config passes the same checks as any other. It SHALL NOT execute or infer a command from any other repository file. The gate SHALL exit 4 without running anything when that file is tracked by git under any case variant of its name, when asking git fails, when the file or a directory on its path is a symbolic link, belongs to another user, or is writable by group or others. The tracked check SHALL run from the root, not from the config's directory. The gate SHALL also exit 4 when `.claude` or `.claude/.idd` is a submodule or holds a `.git` entry, when the root is not an ordinary work tree whose `.git` is what git reports, and when the config changes during the run. A linked worktree SHALL read only the main worktree's config. The gate SHALL exit 4 when the clone's own git config defines a filter or an include. It SHALL ignore relative `PATH` entries and `BASH_ENV`. Its Python SHALL NOT import from the current directory, and it SHALL NOT prune other worktrees' records. A symlinked `.git`, `--separate-git-dir`, a linked worktree of a submodule and worktrees of a bare repository SHALL exit 4 with a message that says this kind of working copy is not supported and that a separate clone is to be used, and git older than 2.31 SHALL exit 4. Its checkout SHALL skip LFS downloads. The gate's git calls SHALL ignore repository hooks, bare-repository discovery and repository-local `GIT_*` variables.

#### Scenario: Repository ships a CI script but no config

- **WHEN** the repository contains `scripts/ci.sh` and `ci.command` is unset
- **THEN** the gate exits 3 and `scripts/ci.sh` is not executed

#### Scenario: A bare repository beside a tracked config

- **WHEN** a tracked config's directory also holds `HEAD`, `objects` and `refs`
- **THEN** the gate exits 4 and the command is not executed

#### Scenario: Submodule at .claude

- **WHEN** `.claude` is a populated submodule holding the config
- **THEN** the gate exits 4 and the command is not executed

#### Scenario: Planted git directory in a subdirectory

- **WHEN** the gate runs from a tracked subdirectory holding `HEAD`, `objects`, `refs`, `config` and a config file
- **THEN** the gate does not exit 0 and the command is not executed

#### Scenario: Config above the repository

- **WHEN** only a parent directory of the repository has the config
- **THEN** the gate exits 3 and the command is not executed

#### Scenario: Config file is tracked

- **WHEN** `.claude/.idd/local.json` is tracked by git and sets `ci.command`
- **THEN** the gate exits 4 and the command is not executed

#### Scenario: A submodule checkout uses its own config

- **WHEN** the gate runs in a repository checked out as a submodule, whose own untracked `.claude/.idd/local.json` sets `ci.command`
- **THEN** the command runs in a detached worktree of the submodule's commit, which holds the submodule's files and none of the superproject's

#### Scenario: The superproject's config is not the submodule's

- **WHEN** only the superproject has `.claude/.idd/local.json` with a command
- **THEN** the gate run in the submodule exits 3 and the command is not executed

##### Example: which root the config is read from

| Working copy | Root | Exit when that root's config sets `true` |
| ------------ | ---- | ---------------------------------------- |
| ordinary clone (`.git` is a directory) | the clone's root | 0 |
| linked worktree of an ordinary clone | the main worktree's root | 0 |
| submodule checkout (`.git` is a file, a superproject is reported) | the submodule's work tree | 0 |
| `--separate-git-dir` (no superproject) | none | 4 |
| linked worktree of a submodule | none | 4 |


<!-- @trace
source: idd-535-ci-gate-submodule-checkout
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/references/config-protocol.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: The command runs from a clean checkout of the named commit

The gate SHALL run the command in a detached worktree of the given commit and SHALL remove that worktree on every exit path. A commit that does not exist locally SHALL exit 4. When the checkout of the commit has a `.gitmodules`, the gate SHALL run `git submodule update --init --recursive` in that worktree before the command, in its own process group, without a terminal prompt and within `ci.timeout_seconds`; when that step fails or times out the gate SHALL exit 4 without running the command, print `LOG=<file>` for the step's output, and SHALL NOT report `fail`. When the checkout has no `.gitmodules` the gate SHALL NOT run `git submodule` at all. The submodule content is what the commit records, not what the clone's own submodule directories hold.

#### Scenario: Uncommitted files stay out

- **WHEN** the clone has an uncommitted file and the gate runs on HEAD
- **THEN** that file is absent from the directory the command runs in

#### Scenario: Worktree is removed after failure

- **WHEN** the command exits non-zero
- **THEN** the gate exits 1 and `git worktree list` no longer shows the temporary worktree

#### Scenario: The commit builds against a submodule

- **WHEN** the commit has a submodule at `deps/lib` and the command tests for a file inside it
- **THEN** the gate exits 0, and the temporary worktree and its record are gone afterwards

#### Scenario: A submodule cannot be fetched

- **WHEN** the commit has a submodule whose URL does not answer
- **THEN** the gate exits 4 with `RESULT=error`, the command is not executed, and the message says the submodules could not be initialized

##### Example: submodules in the checkout

| Commit | Submodule fetch | Exit | RESULT | Command ran |
| ------ | --------------- | ---- | ------ | ----------- |
| no `.gitmodules` | (not attempted) | 0 | pass | yes |
| a submodule, the command reads a file in it | succeeds | 0 | pass | yes |
| a submodule that holds a submodule | succeeds | 0 | pass | yes |
| a submodule | fails | 4 | error | no |


<!-- @trace
source: idd-655-ci-gate-init-submodules
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: Exit codes report the result

The gate SHALL exit 0 only when the command exits 0. It SHALL exit 1 when the command exits non-zero, and 2 when the command exceeds `ci.timeout_seconds` (default 3600), after terminating its process group. The gate SHALL NOT wait without a limit for a command it cannot stop (the system refuses the signal, or the signal has no effect): the gate waits at most ten more seconds for it in all, exits 2 as for any other timeout, and says on stderr which process group was not stopped and may still be running. The same limit and message hold for its submodule step, which stays exit 4, and for a command that is running when the gate itself is stopped. A command that was stopped, or that ended by itself, SHALL NOT get that message. The message is about the process the gate started: once that one has ended, the gate does not look for another process of its group that the signals did not end, and `idd-all` Phase 4.5 SHALL name this among the cases in which something of a check is left. Invalid configuration SHALL exit 4 and SHALL NOT count as passing.

##### Example: results

| Command | timeout_seconds | Exit | RESULT |
| ------- | --------------- | ---- | ------- |
| `true` | unset | 0 | pass |
| `false` | unset | 1 | fail |
| `sleep 5` | 1 | 2 | timeout |
| `true` | `abc` | 4 | error |

#### Scenario: Timed-out command leaves no children

- **WHEN** the command starts a background child and exceeds the timeout
- **THEN** the gate exits 2 and the child is no longer running

#### Scenario: The check cannot be stopped when its time is up

- **GIVEN** a command that exceeds `ci.timeout_seconds`
- **WHEN** the signal that ends its process group fails or has no effect
- **THEN** the gate exits 2 within that time and the ten seconds, although the command goes on, and stderr names the process group

##### Example: a check that cannot be stopped

| When the time is up | Exit | stderr has `process group <id> was not stopped` |
| ------------------- | ---- | ----------------------------------------------- |
| the system answers that the signal is not permitted, and the command goes on | 2 | yes, with the id of the `PGID=` line |
| the system answers that the signal was sent, and the command goes on | 2 | yes, with the id of the `PGID=` line |
| the command ends on the signal | 2 | no |
| (not reached: the command exits 0 in time, and signals are not permitted) | 0 | no |


<!-- @trace
source: idd-local-ci-gate
updated: 2026-11-02
code:
  - CLAUDE.md
-->

---
### Requirement: Each run produces a record

The gate SHALL write a record containing the commit, the platform it ran on (`linux`, `macos`, `windows`, or the name Python gives any other one), a hash of the command, start and end times with offset, and exit code. The record SHALL NOT contain the command or its output, except that with `ci.post_output_tail: true` a fail or timeout record SHALL contain the last 40 output lines with the home directory replaced by `~`, the checkout path replaced by `<checkout>`, control characters removed, and a code fence longer than any backtick run in them. A non-boolean value SHALL exit 4. The full output SHALL stay in a local log. When the command was ended by a signal (its exit code is negative), the record SHALL say, on the exit-code line, that the check was ended by that signal, named, and did not end by itself; the result stays `fail`. A command that ended by itself SHALL NOT get that sentence.

#### Scenario: Output stays out by default

- **WHEN** the command prints a token and exits 1, without `ci.post_output_tail`
- **THEN** the record does not contain the token or the command, and the local log contains the token

#### Scenario: Failure output is normalized

- **WHEN** `ci.post_output_tail` is true and the command prints a path under the home directory and exits 1
- **THEN** the record shows that path starting with `~` and does not contain the home directory

#### Scenario: Another process ends the check

- **WHEN** the check's process group is sent SIGTERM from outside the gate
- **THEN** the gate exits 1 and the record's exit-code line says the check was ended by signal SIGTERM and did not end by itself

##### Example: the exit-code line

| How the command ended | Exit | Exit-code line |
| --------------------- | ---- | -------------- |
| `false` | 1 | `1`, no sentence about a signal |
| killed by SIGKILL | 1 | `-9`, and "ended by signal SIGKILL" |
| killed by SIGTERM from outside | 1 | `-15`, and "ended by signal SIGTERM" |


<!-- @trace
source: idd-541-ci-gate-pgid-and-signal-record
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/ci-gate-stopped/test.sh
-->

---
### Requirement: idd-all stops at the gate unless it passes

`idd-all` SHALL run the gate after verify and before opening a PR or finishing, and SHALL post the record to the PR or issue through `gh-egress.sh`. It SHALL continue only on exit 0, or on exit 10 by following remote CI. On exit 3, a run SHALL ask for the command (capability `run-questions`), may list candidates found in the repository without running them, and SHALL write the config only after the person gave the command; without an answer it SHALL stop and report. On exit 1, 2 or 4 it SHALL stop and report.

#### Scenario: A run without a command

- **WHEN** `idd-all` receives exit 3, asks, and nobody answers
- **THEN** it stops, reports how to set `ci.command`, and writes no config


<!-- @trace
source: idd-local-ci-gate
updated: 2026-11-02
code:
  - CLAUDE.md
-->

---
### Requirement: Remote CI reports but does not block merging in local mode

In local mode a failing remote check SHALL be reported to the user and SHALL NOT block the merge decision.

#### Scenario: Local pass with remote failure

- **WHEN** the gate exits 0 and a remote check on the same commit failed
- **THEN** the report names the failing check and the merge decision is not blocked by it


<!-- @trace
source: idd-local-ci-gate
updated: 2026-11-02
code:
  - CLAUDE.md
-->

---
### Requirement: Releases still require green remote CI

The `idd-close` distribution sync SHALL NOT proceed to a release while the check runs or commit statuses of the default branch's commit are failing, pending or unreadable, regardless of `ci.mode`. With no checks at all it SHALL proceed only after the user confirms the repository has no remote CI.

#### Scenario: Release with pending remote check

- **WHEN** distribution sync reaches a release and a remote check is still running
- **THEN** it stops and reports that check

<!-- @trace
source: idd-local-ci-gate
updated: 2026-11-02
code:
  - CLAUDE.md
-->

---
### Requirement: The not-configured message names the template

When the gate exits 3 and `.claude/.idd/local.json.example` at the root the config is read from is a regular file that is not a symbolic link, the message on stderr SHALL also say that this file can be copied to `.claude/.idd/local.json`. In every other case (the file is absent, is a symbolic link, or is not a regular file) the message SHALL be the one without that sentence. This is a closed list; no other file name is looked for and no configuration field names a template. The gate SHALL NOT read the template's content and SHALL NOT take a command from it.

#### Scenario: A new clone with a template and no config

- **WHEN** the repository has `.claude/.idd/local.json.example` and no `.claude/.idd/local.json`
- **THEN** the gate exits 3, runs nothing, and its message names `.claude/.idd/local.json.example` as the file to copy

#### Scenario: No template

- **WHEN** the repository has neither file
- **THEN** the gate exits 3 and its message does not mention a template

##### Example: what the message says

| `.claude/.idd/local.json.example` | Exit | Message names the template |
| --------------------------------- | ---- | -------------------------- |
| a regular file | 3 | yes |
| a regular file holding `ci.command`, and no config | 3 | yes, and the command is not run |
| absent | 3 | no |
| a symbolic link | 3 | no |
| a directory | 3 | no |

<!-- @trace
source: idd-570-ci-gate-template-hint
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: The not-configured message names an old config file that holds a command

The gate SHALL NOT run a command from `.claude/issue-driven-dev.local.json` (the old config path). When the gate exits 3 and that path, at the root the config is read from, is a regular file reached through no symbolic link whose JSON holds a non-empty string at `ci.command`, the message on stderr SHALL name that file and say that the gate does not read it, and SHALL continue with one of these two sentences (a closed list):

| `.claude/.idd/local.json` | What the message says to do |
| ------------------------- | --------------------------- |
| absent | move the file with `migrate-idd-config.sh --apply <repository root>`, printed as a command with the root filled in |
| present (without `ci.command`) | copy the `ci` object into `.claude/.idd/local.json` by hand; the move tool is not offered, because it leaves both files alone |

The message SHALL NOT contain the old file's command. When the old path is absent, is a symbolic link, is not a regular file, does not parse, or holds no non-empty string at `ci.command`, the message SHALL NOT mention it. A config at the new path that sets `ci.command` SHALL be used as before, whatever the old path holds.

#### Scenario: Only the old path holds a command

- **WHEN** `.claude/issue-driven-dev.local.json` sets `ci.command` and `.claude/.idd/local.json` does not exist
- **THEN** the gate exits 3, the command is not executed, and the message names the old file and prints the `migrate-idd-config.sh --apply` command for this repository

#### Scenario: The printed command moves the file

- **WHEN** that printed tool is run for the repository and the gate runs again
- **THEN** the gate runs the command from `.claude/.idd/local.json`

##### Example: old config path

| Old path | New path | Exit | Message names the old file | Offers |
| -------- | -------- | ---- | -------------------------- | ------ |
| `ci.command` set | absent | 3 | yes | the move command |
| `ci.command` set | present, no `ci.command` | 3 | yes | copying by hand |
| `ci.command` set | `ci.command` set | (the new command's result) | no | nothing |
| no `ci` object | absent | 3 | no | nothing |
| `ci.mode` only | absent | 3 | no | nothing |
| `ci.command` is `""` | absent | 3 | no | nothing |
| not JSON | absent | 3 | no | nothing |
| a symbolic link | absent | 3 | no | nothing |

<!-- @trace
source: idd-635-ci-gate-legacy-config-hint
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/references/config-protocol.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: The check starts with default SIGINT and SIGQUIT

The gate SHALL start the command, and the submodule step before it, with the default action for SIGINT and SIGQUIT, whatever their disposition was when the gate itself started. The verdict for a commit and a command SHALL NOT depend on whether the gate was started in the foreground, as a background job of a shell without job control, or under a parent that ignores these signals. When either signal was ignored at the gate's start, the record SHALL have one line that names the signals that were ignored and says the check ran with the default action; when neither was ignored the record SHALL NOT have that line. These two signals are a closed list.

#### Scenario: The gate is a background job

- **WHEN** a script without job control starts the gate with `&` and the command traps SIGINT, sends it to itself and exits 0 from the trap
- **THEN** the gate exits 0 with `RESULT=pass`, as it does in the foreground

#### Scenario: The record says what was ignored

- **WHEN** the gate starts with SIGINT ignored and the command fails
- **THEN** the gate exits 1 and the record names SIGINT as ignored at the start and does not name SIGQUIT

##### Example: disposition at the gate's start

| SIGINT at start | SIGQUIT at start | Command | Exit | Record line on signals |
| --------------- | ---------------- | ------- | ---- | ---------------------- |
| default | default | traps each, sends each to itself | 0 | none |
| ignored | ignored | traps each, sends each to itself | 0 | names SIGINT, SIGQUIT |
| ignored (background job) | ignored (background job) | traps each, sends each to itself | 0 | names SIGINT, SIGQUIT |
| ignored | default | `false` | 1 | names SIGINT only |

<!-- @trace
source: idd-545-ci-gate-default-signals
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: The gate names its check's process group

When the command starts, and not only when it has ended, the gate SHALL print one line `PGID=<id>` on stdout, where `<id>` is the process group id the command runs in, and SHALL write the same id to a file named `pgid` in the directory that holds the local log. A run in which no command starts (exit 3, 4 before the command, 10) SHALL NOT print `PGID=`. `idd-all` Phase 4.5 SHALL say that this id is the way to tell a session's own check from another session's.

#### Scenario: The id is available while the check runs

- **WHEN** the gate's command is still running
- **THEN** stdout already has `PGID=<id>`, `<id>` is the process group of the command's shell, and a `pgid` file in the gate's directory holds the same id

#### Scenario: Nothing ran

- **WHEN** no `ci.command` is configured
- **THEN** stdout has `RESULT=not-configured` and no `PGID=` line

##### Example: where the process group id is printed

| Run | `PGID=` on stdout | `pgid` file beside the log |
| --- | ----------------- | -------------------------- |
| the command is still running | yes, the process group of the command's shell | holds the same id |
| the command ended with exit 1 | yes, once | holds the same id |
| no `ci.command` (exit 3) | no | none |


<!-- @trace
source: idd-541-fix1
updated: 2026-12-19
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/ci-gate-stopped/test.sh
-->

---
### Requirement: status answers without running anything

`idd-ci-gate.sh status [--cwd <clone>] [--mode local]` SHALL read the configuration with the same checks as `run` and SHALL NOT run the command, make a worktree, write a record or a log, or print `PGID=`, `RECORD=` or `LOG=`. It takes no `--commit`. Its results are a closed list (with `--mode local` the row of `remote` does not apply):

| Configuration | Exit | Stdout |
| ------------- | ---- | ------ |
| `ci.command` is set and `run` would start it | 0 | `COMMAND_SHA256=<sha256 of the command, in hex>` then `RESULT=configured` |
| `ci.mode` is `remote` | 10 | `RESULT=remote` |
| no `ci.command` | 3 | `RESULT=not-configured`, with the same message on stderr as `run` |
| anything `run` answers with exit 4 before it would start the command (an invalid field, a config that fails a check, a working copy that is not supported), or a wrong argument | 4 | `RESULT=error` |

#### Scenario: A configured command is not run

- **WHEN** `status` runs in a clone whose config sets a command that would create a file
- **THEN** it exits 0 with `RESULT=configured` and the hash of that command, and the file is not created

#### Scenario: Nothing configured

- **WHEN** `status` runs in a clone without `ci.command`
- **THEN** it exits 3 with `RESULT=not-configured` and prints no hash

##### Example: results of status

| Configuration | Exit | RESULT | `COMMAND_SHA256=` |
| ------------- | ---- | ------ | ----------------- |
| `ci.command` is set | 0 | configured | the sha256 of the command |
| nothing is set | 3 | not-configured | not printed |
| `ci.mode` is `remote` | 10 | remote | not printed |
| `ci.timeout_seconds` is `abc` | 4 | error | not printed |
| the config file is tracked | 4 | error | not printed |
| `--commit` is given | 4 | error | not printed |
| a submodule checkout whose own config sets a command | 0 | configured | the sha256 of the command |


<!-- @trace
source: idd-588-fix1
updated: 2026-12-19
tests:
  - plugins/issue-driven-dev/scripts/tests/ci-preflight/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: idd-all checks the gate's configuration before it implements

`idd-all` SHALL ask the gate's `status`, through `scripts/ci-preflight.sh`, at two places, and SHALL NOT run the command at either.

At Step 0.65 (after the mode is resolved, once per run; in rest mode once for the whole run) the answer is a notice and SHALL NOT stop the run: with no command on a local machine the run SHALL print the question for the command at once, without waiting, and SHALL say that code work will stop before Phase 3 without one; with a gate error it SHALL tell the user at once. `idd-all` calls the script with `--interaction unattended` on both paths (#918); a caller that holds a person's answer open may still pass `attended`.

At Phase 2.9 (code work only, after the diagnosis has routed the issue to Phase 3a, 3p (`/idd-plan`, which goes on to the implementation by itself) or 3b and before anything is implemented; an issue of type meeting does not pass it) the rows are a closed list, the ones Phase 4.5 applies to the same exit codes:

| Gate status | Session | Interaction | `ci-preflight.sh --stage implement` exits | idd-all |
| ----------- | ------- | ----------- | ----------------------------------------- | ------- |
| configured (0) or remote (10) | any | any | 0 | goes on to Phase 3 |
| not configured (3) | cloud | any | 0 | goes on to Phase 3; remote CI decides |
| not configured (3) | local | attended | 3 | asks for the command, writes the config only after confirmation, asks the gate again; without a command it stops and reports |
| not configured (3) | local | unattended | 3 | waits for the question of Step 0.65; with the command it writes the config and asks the gate again; without an answer it stops, writes no config, implements nothing, runs no verify round, and reports how to set `ci.command` or `ci.mode` |
| error (4, or a code outside the list) | any | any | 4 | stops and reports the gate's message |

A missing or unknown `--stage`, `--interaction` or `--cwd` SHALL exit 2 without a routing line and SHALL NOT be read as "go on".

A run state that is too old (requirement "Clean verify leads to merge and close" of `idd-pr-hitl-modes`) still requires a new verify report even when the head and the merge base are unchanged; `references/close-stage-rerun.md` documents why.

#### Scenario: Unattended run on a repository without a command

- **WHEN** `idd-all` on a local machine reaches Phase 2.9 for a code issue, no `ci.command` is set, and nobody answers the question
- **THEN** it stops before Phase 3, nothing is implemented, no verify round runs, no config is written, and the report says how to set `ci.command` or `ci.mode`

#### Scenario: A meeting issue is not stopped

- **WHEN** the issue's diagnosis says type meeting and no `ci.command` is set
- **THEN** Phase 2.9 is not run and the run proceeds as a meeting run does

##### Example: what ci-preflight.sh prints and exits with

| Stage | Gate status | Session | Interaction | Exit | The routing line says |
| ----- | ----------- | ------- | ----------- | ---- | --------------------- |
| start | configured | local | unattended | 0 | go on |
| start | remote | local | unattended | 0 | go on; remote CI decides |
| start | not configured | local | unattended | 0 | tell the user now; code work will stop before Phase 3 |
| start | not configured | local | attended | 0 | ask for the command now |
| start | not configured | cloud | unattended | 0 | go on; remote CI decides |
| start | error | local | unattended | 0 | the gate cannot run here; tell the user now |
| implement | configured | local | unattended | 0 | go on to Phase 3 |
| implement | not configured | local | unattended | 3 | stop, go to Phase 6; nothing was implemented or verified |
| implement | not configured | local | attended | 3 | ask for the command, then run the block again |
| implement | not configured | cloud | unattended | 0 | go on to Phase 3; remote CI decides |
| implement | error | local | attended | 4 | stop, go to Phase 6 |
| implement | configured | local | (empty) | 2 | no routing line |


<!-- @trace
source: idd-576-run-age
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/MANIFESTO.md
  - plugins/issue-driven-dev/references/close-stage-rerun.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: The gate stores its result beside the run state

When a run of the gate has ended with pass, fail or timeout and its verdict stands (the config did not change during the run), the gate SHALL write that result to `<work tree of --cwd>/.claude/.idd/state/idd-ci-gate-<full commit sha>.json`: the commit, the platform, the sha256 of the command in hex, the result, the start and end times in UTC, and `run_ids`: the `run_id` of every run state (`idd-all-run-<N>.json`) that was in that directory when the command started, read then and not when it ended (an empty list when there was none). The file SHALL NOT hold the command or its output. The gate SHALL write it only when `.claude`, `.claude/.idd` and `.claude/.idd/state` already exist there as real directories of the current user, none of them a symbolic link, and only when `git check-ignore` reports that git ignores the file there (an untracked result would show in `git status` and stop a later run that needs a clean working tree); it SHALL NOT create any of them, and SHALL NOT take the location from an argument. A later run for the same commit SHALL replace the file. A failure to write SHALL NOT change the gate's result or exit code. `status` SHALL NOT write it.

#### Scenario: A pass is stored where the run state lives

- **WHEN** the clone has `.claude/.idd/state` and the gate passes for a commit
- **THEN** `idd-ci-gate-<sha>.json` there names that commit, the result `pass` and the hash that `status` prints for the configured command

#### Scenario: No state directory

- **WHEN** the clone has no `.claude/.idd/state`
- **THEN** the gate's result is unchanged and no such directory or file is made

##### Example: what is stored

| `.claude/.idd/state` | Run ends with | Stored |
| -------------------- | ------------- | ------ |
| a directory | pass | a file with result `pass` |
| a directory whose run state is replaced by another run's while the command runs | pass | a file whose `run_ids` holds the id from before the command started, not the new one |
| a directory | fail | a file with result `fail` |
| a directory, an earlier file for the commit | pass | the file is replaced |
| absent | pass | nothing, and the directory is not made |
| a directory that git does not ignore | pass | nothing |
| a symbolic link to a directory | pass | nothing, in the link's target too |
| a directory | error because the config changed during the run | nothing |


<!-- @trace
source: idd-659-fix3
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/lib/ghread.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: The submodule step leaves the clone's git config as it found it

The temporary worktree shares the clone's git config, and `git submodule update --init` writes `submodule.<name>.url`, `submodule.<name>.active` and `submodule.<name>.update` into it and sets an existing `submodule.<name>.active` to `true`. Before the submodule step the gate SHALL read the `submodule.*` entries of the clone's own git config, and read them again right after the step. At the end of the run it SHALL put back every key whose values the step changed: a key the step added SHALL be removed, and a key the step changed SHALL get its earlier values. It SHALL put a key back only while the key still has the values the step gave it, and SHALL NOT write back a key that is gone after the step (the step adds and sets, it removes nothing): a key that another run of the gate on the same clone, or the user, changed since is left as it is. Two runs at the same time on one clone thus leave no entry that neither had before, also when one run's snapshot already holds the other's entries. When the gate is stopped during the step, what is in the config at the end counts as what the step wrote. It SHALL do so on every exit path of a run that started the step. The paths are a closed list of six: the command passed, the command failed, the command timed out, the step failed, the step timed out, and the gate was stopped by SIGTERM or SIGHUP during the step or during the command. When the entries cannot be read before the step, the gate SHALL exit 4 without starting the step. When a key cannot be put back, the gate SHALL name it on stderr; the result of the run stands. A gate ended by SIGKILL puts nothing back.

#### Scenario: A submodule the clone never initialized

- **GIVEN** a clone whose git config has no `submodule.*` entry, and a commit with a submodule at `deps/lib`
- **WHEN** the gate runs on that commit and the command reads a file in `deps/lib`
- **THEN** the gate exits 0 and `git config --local --get-regexp '^submodule\.'` in the clone prints what it printed before the run

##### Example: the clone's submodule configuration after a run

| Clone before the run | Run | `submodule.*` in the clone's config afterwards |
| -------------------- | --- | ---------------------------------------------- |
| no entry | passes | no entry, and the config file is byte for byte what it was |
| no entry | the command fails | no entry |
| `submodule.deps/lib.active=false`, `.branch=mine` and a URL | passes | the same three values |
| no entry | the submodule cannot be fetched (exit 4) | no entry |
| no entry | the step times out after it wrote the entries (exit 4) | no entry |
| no entry | SIGTERM or SIGHUP while the command runs | no entry |
| no entry | SIGTERM or SIGHUP while the step runs | no entry |
| no entry | two runs at the same time; the second one starts after the first one's step wrote its entries and ends last | no entry |


<!-- @trace
source: idd-827-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/scripts/lib/workdirs.py
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/scripts/lib/issueprs.py
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/scripts/ic-stale.py
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/ic-stale/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-prs/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
  - plugins/issue-driven-dev/scripts/tests/ci-gate-stopped/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-clone-cleanup/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-workdirs/test.sh
-->

---
### Requirement: Every submodule of the checked commit is checked out before the command runs

`git submodule update` exits 0 and leaves a submodule out when its update mode is `none` or when it is not active. After the submodule step, and also when the commit has no `.gitmodules`, the gate SHALL confirm for every gitlink the checked commit records, and for every gitlink of each submodule it finds checked out, at any depth, that the directory holds a `.git` entry of its own and that its `HEAD` is the commit recorded for it. When one is not, the gate SHALL exit 4 with `RESULT=error` without running the command, and SHALL NOT report `fail`. The message SHALL name each such submodule by its path from the root of the checkout, with a reason. The reasons are a closed list of six, and no other is inferred: `update=none` (the update mode in the git config, else in `.gitmodules`); `not active` (`submodule.<name>.active` is false, or it is unset and either `submodule.active` is set or the submodule has no URL in the git config); `it has no entry in .gitmodules`; that it is at another commit than the one recorded; that git could not list what the commit records; and `git submodule update left it out` when none of the others can be read.

A repository says that a submodule is left out on purpose with `ci.optional_submodules` in `.claude/.idd/local.json`: a list of paths from the root of the checked commit (`deps/big`, and `deps/outer/in` for a submodule of the submodule at `deps/outer`). A gitlink whose path equals an entry, compared as written, SHALL NOT count as missing, and nothing below it is looked at. No pattern is expanded and no path is matched by prefix. The list does not change what git checks out. A value that is not a list of non-empty strings SHALL exit 4, in `run` and in `status`, whatever the mode.

#### Scenario: The commit turns a submodule off and the build needs it

- **GIVEN** a commit whose `.gitmodules` sets `update = none` for the submodule at `deps/none`, and a command that reads a file in it
- **WHEN** the gate runs on that commit
- **THEN** the gate exits 4, the command is not executed, and the message names `deps/none` and `update=none`

#### Scenario: The repository lists the submodule as optional

- **GIVEN** the same commit, and `ci.optional_submodules` holds `deps/none`
- **WHEN** the gate runs with a command that does not need `deps/none`
- **THEN** the gate exits 0

##### Example: submodules that are not checked out

| Commit and clone | `ci.optional_submodules` | Exit | RESULT | Command ran | Message names |
| ---------------- | ------------------------ | ---- | ------ | ----------- | ------------- |
| `.gitmodules` sets `update = none` for `deps/none`; `deps/lib` is ordinary | not set | 4 | error | no | `deps/none`, `update=none`, `optional_submodules`; not `deps/lib` |
| the same | `["deps/none"]` | 0 | pass | yes | |
| the same | `["deps", "deps/non", "deps/none/"]` | 4 | error | no | |
| the clone's git config sets `submodule.deps/lib.update` to `none` | not set | 4 | error | no | `update=none` |
| the clone's `submodule.active` does not match `deps/lib` | not set | 4 | error | no | `deps/lib`, `not active` |
| the submodule at `deps/outer` turns off its own submodule `in` | not set | 4 | error | no | `deps/outer/in`, `update=none` |
| the same | `["deps/outer/in"]` | 0 | pass | yes | |
| a gitlink at `vendor/x` and no `.gitmodules` | not set | 4 | error | no | `vendor/x`, `.gitmodules` |
| the same | `["vendor/x"]` | 0 | pass | yes | |
| any | `"deps/none"`, `[""]`, `[1]`, `{}`, `true` | 4 | error | no | |
| any | `[]` | 0 | pass | yes | |

<!-- @trace
source: idd-826-gate-confirms-submodules
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: The submodule step borrows objects the clone already holds

A linked worktree keeps its submodule repositories apart from the clone's. Before `git submodule update --init --recursive`, the gate SHALL look at each submodule that the `.gitmodules` at the top of the checkout names and that the checked commit records as a gitlink. When the clone holds a repository for it at `<git common directory of the clone>/modules/<name>` (a directory that has an `objects` directory), the gate SHALL run `git submodule init` once and then `git submodule update --reference <that directory> -- <path>` for it, so that objects already on disk are not fetched. The update is run without `--init`, so a submodule that git leaves out (not active, update mode `none`) is left out here too. A name with an empty, `.` or `..` component, or one that resolves outside that `modules` directory, SHALL NOT be borrowed.

The gate SHALL give a borrowed checkout up, by removing that submodule's repository and directory from the temporary worktree, in two cases and no other: the command did not exit 0 within the time left, or the recorded commit is not reachable from the remote-tracking branches and tags the new clone got from the URL (with the clone's objects at hand git would check out a commit the URL never offered, which without them fails). The plain step then runs for every submodule as before, so a submodule given up, one the clone does not hold, and every submodule of a submodule are cloned from their URLs. Borrowing SHALL NOT change the exit code, the result or the content the command sees. The whole submodule step, borrowing included, SHALL share one time limit of `ci.timeout_seconds`.

#### Scenario: The clone has the submodule initialized

- **GIVEN** a clone that has the submodule at `deps/lib` checked out, and a commit that records it
- **WHEN** the gate runs on that commit
- **THEN** the submodule's repository in the temporary worktree names the clone's copy as an alternate, and `deps/lib` holds the content the commit records

##### Example: where the objects of a submodule come from

| Clone | The submodule in the gate's checkout | Exit |
| ----- | ------------------------------------ | ---- |
| has `deps/lib` initialized | borrows the clone's objects (an alternate is set) | 0 |
| never initialized `deps/lib` | cloned from the URL, no alternate | 0 |
| its copy of `deps/lib` has no objects | the content is the commit's | 0 |
| its copy of `deps/lib` lacks one file's object | the content is the commit's | 0 |
| records a submodule commit that the URL offers on no branch or tag but hands out by id | given up and cloned as before, no alternate | 0 |
| records a submodule commit that only the clone has | the step fails, as without a reference | 4 |
| has `deps/lib` initialized and not `deps/two` | `deps/lib` borrows, `deps/two` is cloned from the URL | 0 |

<!-- @trace
source: idd-820-gate-borrows-submodule-objects
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/config-protocol.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: The gate removes result files older than a day when it stores a new one

After the gate has written the result file of a run into `.claude/.idd/state`, it SHALL remove from that directory every other result file that was last written more than 24 hours ago. A file is removed only when all of these hold (a closed list; nothing else in the directory is removed by similarity): its name is `idd-ci-gate-<commit id>.json` with a full commit id of 40 or 64 lowercase hexadecimal digits; it is a regular file and not a symbolic link; it belongs to the current user; its modification time is more than 24 hours in the past. The file the run has just written is kept. A run that stores no result, and `status`, SHALL remove nothing. A failure to list the directory or to remove a file SHALL NOT change the gate's result or exit code.

#### Scenario: Yesterday's result is removed

- **GIVEN** a state directory that holds a result file written 25 hours ago for another commit
- **WHEN** the gate passes for a commit and stores its result
- **THEN** the old file is gone and the new result is there

##### Example: old result files are removed

| In `.claude/.idd/state`, last written 25 hours ago unless said | After a run that stores a result |
| -------------------------------------------------------------- | -------------------------------- |
| `idd-ci-gate-<40 hex>.json` of another commit | removed |
| `idd-ci-gate-<64 hex>.json` of another commit | removed |
| `idd-ci-gate-<40 hex>.json` of another commit, written 23 hours ago | kept |
| the result file of the commit being checked | replaced by the new result |
| `idd-ci-gate-notes.json`, `idd-ci-gate-<40 hex>.json.bak` | kept |
| `idd-all-run-7.json`, `idd-all-result-7.json` | kept |
| a directory named `idd-ci-gate-<40 hex>.json` | kept |
| a symbolic link named `idd-ci-gate-<40 hex>.json` to a file elsewhere | kept, and so is the file it names |
| any of the above, and the run is `status` or ends as `remote` | everything kept |

<!-- @trace
source: idd-821-gate-drops-old-results
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: One check decides whether the config file may supply a command

Whether `.claude/.idd/local.json` at a root is the user's own untracked file SHALL be decided by one implementation, `scripts/lib/configsource.py`, and by no other code. Its readers are a closed list of four: `idd-ci-gate.sh` (for `ci.command`), `project-test.py` (for `project_tests.test_command`), `verify-round.py` (for `verify_forbidden`, capability `idd-verify`) and `scripts/lib/configcopy.py` (before `idd-clone.py` or `rest-queue.py` copies the file's content into a clone it makes). Each reader SHALL pass its own way of running git, and SHALL keep its own answer to a refusal: the gate exits 4, `project-test.py` exits 6, `verify-round.py rules` exits 2 when the refused file holds `verify_forbidden` and passes over one that does not, `idd-clone.py` copies nothing, `rest-queue.py` hands out no issue. The gate SHALL load the module by its file name beside the script, and SHALL exit 4 without running anything when it cannot.

The check refuses in these cases, a closed list of eleven; a reader adds no condition of its own to this question:

| code | what was found |
| --- | --- |
| `missing` | `.claude`, `.claude/.idd` or the file is not there |
| `unreadable` | one of the three cannot be examined |
| `symlink` | one of the three is a symbolic link |
| `other-user` | one of the three belongs to another user |
| `writable` | one of the three is writable by group or others |
| `not-directory` | `.claude` or `.claude/.idd` is not a directory |
| `not-regular` | the file is not a regular file |
| `nested-git` | `.claude` or `.claude/.idd` holds a `.git` entry |
| `git-failed` | git could not list what is tracked |
| `tracked` | the file is tracked by git, under any letter case of its name |
| `submodule` | `.claude` or `.claude/.idd` is a gitlink |

The tracked check SHALL be asked from the root. Which root is asked stays with the reader. The gate's two further rules are its own and are not part of this check: which root a kind of working copy reads (requirement "The command comes only from untracked local configuration"), and the refusal of a clone whose own git config sets a filter or an include, which guards the gate's checkout.

#### Scenario: A reader is given a check that refuses

- **GIVEN** a copy of the plugin whose `lib/configsource.py` refuses every file, and a repository whose config is acceptable
- **WHEN** each of the readers runs from that copy
- **THEN** the gate exits 4, `project-test.py plan` exits 6, `verify-round.py rules` exits 2 when the config holds `verify_forbidden`, and `idd-clone.py create` copies nothing

##### Example: what each reader does with a refusal

| Reader | The refused file | What it does |
| --- | --- | --- |
| `idd-ci-gate.sh status` | with `ci.command` | exit 4 |
| `project-test.py plan` | with `project_tests.test_command` | exit 6 |
| `verify-round.py rules` | with `verify_forbidden` | exit 2, no rules file |
| `verify-round.py rules` | without it | passes over it and names it |
| `idd-clone.py create` | any | makes the clone and copies nothing |

##### Example: what the shared check answers

| `.claude/.idd/local.json` at the root | Answer |
| ------------------------------------- | ------ |
| the user's own file, untracked, mode 644 | `ok` |
| no `.claude`; no `.claude/.idd`; no file | `missing` |
| `.claude`, `.claude/.idd` or the file is a symbolic link | `symlink` |
| the owner is another user | `other-user` |
| the file has mode 664 or 602; `.claude/.idd` has 775; `.claude` has 757 | `writable` |
| `.claude` is a file | `not-directory` |
| a directory or a FIFO in the file's place | `not-regular` |
| `.claude/.git` or `.claude/.idd/.git` exists | `nested-git` |
| the file is tracked; `.claude/.idd/LOCAL.JSON` is tracked | `tracked` |
| `.claude/.idd` is a gitlink | `submodule` |
| the root is in no git repository | `git-failed` |

---
### Requirement: The close stage accepts the gate's stored pass for the same commit and command

Before it would run the gate for the CI guardrail, the close stage (`close-stage.py run`, on the PR path and on the direct-commit path) SHALL look for the stored result of the commit it is about to merge or push in its own run-state directory, and SHALL treat it as the gate exiting 0, without running the gate, only when every one of these holds (a closed list; nothing else counts):

1. the file is a regular file, not a symbolic link, under the name `idd-ci-gate-<sha>.json` in the directory that this run's state recorded as `ci_results` when `close-stage.py init` wrote it, and that directory is the run-state directory of the clone the close stage runs in, and `.claude`, `.claude/.idd` and `.claude/.idd/state` there are each a real directory of the current user and not a symbolic link (the check the gate makes before it writes) — no path is given to the close stage, and a run state without `ci_results` accepts nothing;
2. its `commit` equals the sha about to be merged or pushed;
3. its `result` is `pass`, and its `run_ids` holds the `run_id` of this run's state (a check that an earlier run started and that ends after this run began is not this run's; a result without `run_ids`, or a run state without `run_id`, accepts nothing);
4. its end time is not before this run began and not ahead of the clock;
5. its `command_sha256` equals the `COMMAND_SHA256` that `idd-ci-gate.sh status` prints now with exit 0; when the gate is about to stand in for remote checks that never started (capability `idd-pr-hitl-modes`), that is `status --mode local`, as the gate would run with `--mode local`. In remote mode a stored pass is looked at only then: it does not take the place of remote checks that ran.

In every other case, including a file that cannot be read or parsed and a `status` that does not exit 0, the close stage SHALL run the gate as it does without a stored result, and the gate's exit code decides. A stored result that is not `pass` SHALL NOT stop the close stage by itself. For the merge guardrails of `idd-pr-hitl-modes`, an accepted stored pass counts as the local CI gate exiting 0 for the verified head: the remote checks are read once and reported, as after a local pass; after a pass that stands in for checks that never started they can stop the merge, as that capability says.

#### Scenario: Phase 4.5 already passed on this commit

- **WHEN** the gate stored a pass for the PR head after this run began, and `status` reports the same command hash
- **THEN** the close stage does not run the gate again and goes on to merge

#### Scenario: The command changed after Phase 4.5

- **WHEN** the stored pass carries another command hash than `status` reports now
- **THEN** the close stage runs the gate, and its exit code decides

##### Example: stored result and what the close stage does

| Stored file for the sha | `status` now | Close stage |
| ----------------------- | ------------ | ----------- |
| pass, this commit, same hash, ended after the run began | exit 0, same hash | accepts it; the gate is not run |
| pass, another commit | exit 0 | runs the gate |
| pass, another command hash | exit 0 | runs the gate |
| fail | exit 0 | runs the gate |
| pass, ended before the run began | exit 0 | runs the gate |
| pass, end time in the future | exit 0 | runs the gate |
| not JSON, or not an object | exit 0 | runs the gate |
| a symbolic link to a matching file | exit 0 | runs the gate |
| pass, matching, in a state directory that is a symbolic link, or under a `.claude/.idd` that is one | (not asked) | runs the gate |
| pass, matching, but `run_ids` names another run only, or is empty or absent | (not asked) | runs the gate |
| pass, matching | exit 3 or 10 | runs the gate |
| pass, matching, remote mode, the checks that did not pass never started | `status --mode local`: exit 0, same hash | accepts it; the gate is not run with `--mode local` |
| pass, matching | exit 0 without a hash | runs the gate |
| absent | (not asked) | runs the gate |
| pass, matching, but the run state records no `ci_results`, or another directory | (not asked) | runs the gate |

<!-- @trace
source: idd-659-fix3
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/lib/ghread.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
-->

---
### Requirement: The gate says how to repair a tracked configuration

When `.claude/.idd/local.json` is tracked by git, the gate SHALL exit 4 as before, and its message SHALL say how to repair it and in which order: stop tracking the file, ignore it, bring that commit to the default branch, and only then set `ci.command`.

#### Scenario: a configuration an earlier version left tracked

- **WHEN** `idd-ci-gate.sh status` runs in a repository that tracks `.claude/.idd/local.json`
- **THEN** it exits 4 and the message names `git rm --cached .claude/.idd/local.json` and says that `ci.command` is set after the commit is on the default branch

##### Example: the message for a tracked configuration

- **GIVEN** a repository that tracks `.claude/.idd/local.json`, which sets `ci.command`
- **WHEN** `idd-ci-gate.sh status` runs
- **THEN** it exits 4, and stderr holds `git rm --cached .claude/.idd/local.json` and `Set ci.command only after that`

<!-- @trace
source: idd-646-spec-preflight-early
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/scripts/spec-preflight-early.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/references/config-protocol.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-preflight-early/test.sh
  - plugins/issue-driven-dev/scripts/tests/claim-tree/test.sh
-->

---
### Requirement: status names the wait for remote checks

`ci.remote_wait_seconds` SHALL be a whole number from 1 to 86400; any other value SHALL make the gate exit 4, in either mode. In `remote` mode `status` SHALL print `REMOTE_WAIT_SECONDS=<value>`, 3600 when the field is not set, so that the close stage reads the `ci` field through the gate and not by itself.

#### Scenario: The close stage asks how long to wait

- **WHEN** `status` runs in a repository whose `ci.mode` is `remote`
- **THEN** it exits 10 and prints the wait

##### Example: the wait for remote checks in status

| `ci` | Exit | Printed |
| --- | --- | --- |
| `{"mode":"remote"}` | 10 | `REMOTE_WAIT_SECONDS=3600` |
| `{"mode":"remote","remote_wait_seconds":5400}` | 10 | `REMOTE_WAIT_SECONDS=5400` |
| `remote_wait_seconds` is 0, -1, a string, true or 86401 | 4 | — |

<!-- @trace
source: idd-811-remote-wait
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/MANIFESTO.md
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/close-stage-rerun.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/scripts/close-stage.py
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: The gate can be asked for local mode

`run` and `status` SHALL accept `--mode local`. With it a `ci.mode` of `remote` SHALL be treated as `local` for that call: `run` runs `ci.command` and `status` answers for it, with every check of the configuration as before and the same exit codes, and 10 is not among them. The message of exit 3 SHALL then not name `ci.mode` `remote` as a way out, because the caller asks for local mode when remote CI did not run. `--mode` with any other value SHALL exit 4. Without `--mode` nothing changes. The close stage uses it when GitHub never started the remote checks of a commit (capability `idd-pr-hitl-modes`); Phase 4.5 of `idd-all` SHALL NOT.

#### Scenario: The remote checks of a commit never started

- **WHEN** `ci.mode` is `remote`, `ci.command` is set, and the gate runs with `--mode local`
- **THEN** the command runs on the commit and its exit code gives the result

##### Example: the gate asked for local mode

| `ci` | Call | Exit | RESULT |
| ---- | ---- | ---- | ------ |
| remote, a command that passes | `run --mode local` | 0 | pass |
| remote, a command that fails | `run --mode local` | 1 | fail |
| remote, a command | `status --mode local` | 0 | configured, nothing is run |
| remote, no command | `run` or `status` with `--mode local` | 3 | not-configured |
| remote, a command, the file is tracked | `run --mode local` | 4 | error, nothing is run |
| remote, a command | `run` | 10 | remote, nothing is run |
| a command | `run --mode remote` | 4 | error, nothing is run |

---
### Requirement: A repository can ask for a pass on several platforms

A repository SHALL be able to name the platforms a commit has to pass on before a run merges it (#919), in the field `platforms` of `.claude/.idd/repo.json`, read as requirement "A repository can leave every merge to a person" of `idd-pr-hitl-modes` says: from the default branch of `origin`, so a pull request cannot change the list for itself. The names are `linux`, `macos` and `windows` (closed list), each at most once. An entry SHALL be a name, or an object with `name` and `check`, the name of a GitHub check that runs on that platform. Any other value makes the file unreadable. The field SHALL hold no command. In a repository without the field nothing waits and `init` prints nothing more.

A commit has passed on a platform in exactly two cases, both about that commit alone:

1. The newest record of the CI gate on the issue that names the commit and the platform, by an account that can write to the repository, says `pass`.
2. There is no such record (of any result), the entry names a check, and every newest run of that name on the commit ended in `success`. A check that was skipped, was cancelled or never started is no pass.

A newest record that says anything but `pass` SHALL hold the merge whatever the check says. A named check SHALL be read also when there is a record, and a newest run of it that ended in `failure` or `timed_out` SHALL hold the merge whatever the record says; a job GitHub never started (#888) did not fail. A record that names no platform, and the text of a pull request, SHALL count for nothing here.

`close-stage.py run` SHALL stop after CI, and before any merge or push, when the commit has not passed on every platform named, with a reason that names the missing ones, `platforms_waiting` in the result and `rerun` `anytime`. On the direct-commit path no other machine can see the commit before the push: when another platform than the one of this machine is missing there, the reason SHALL say that the path cannot finish and that a pull request is needed, and the result SHALL have no `rerun`; `init` on that path SHALL say the same before the work when the list names another platform. A pass of the CI gate in the close stage itself is no evidence: when the record of this machine is missing although its gate passed, the reason SHALL say so and that the record has to be posted. On the PR path the stage SHALL first wait, no longer than for remote checks, while nothing is missing but a named check that is still running or has not appeared yet; one that has not appeared is waited for while other checks of the commit still run, and for the grace time after that. A read that fails ends the wait, and the check after it decides. Right before the merge or the push it SHALL stop when the list is another one than it checked. Evidence that cannot be read SHALL stop it, with `rerun` `anytime`. `close-stage.py init` and `repo-settings.py show` SHALL print one more line that names the platforms. The pull request `idd-all` opens SHALL have a section with one line for each platform: passed, did not pass, or no pass yet and what to run there; `scripts/platform-evidence.py` writes it, also in a cloud session.

The pull request SHALL also say where the local CI gate ran on the commit: in a repository without the field in one line, and with the field in one more line when no local CI ran in this clone. The platform comes from the records on the issue, or from the result the gate stored in the clone when there is none. When `ci.command` is not set (the usual case in a cloud session) or `ci.mode` is `remote`, the line SHALL say that no local CI ran and why.

Of records that name their platform, the newest of each platform SHALL count where a failed commit is not run again (`lib/openpr.py`): a pass on one platform does not clear a failure on another.

The evidence says that the command of that machine passed, not what the command tests. The commit a squash merge makes is run on no platform.

#### Scenario: the field is checked

- **WHEN** the default branch of `origin` has a file with the `platforms` of the row
- **THEN** it is read or not, as the row says

##### Example: what the field platforms may hold

| `platforms` | The file |
| --- | --- |
| `["linux", "macos"]` | read |
| `["linux", {"name": "macos", "check": "swift-macos"}]` | read |
| `[]`, `"macos"`, `["mac"]` or `[["macos"]]` | unreadable |
| `["macos", {"name": "macos", "check": "x"}]` | unreadable |
| `[{"name": "macos"}]` | unreadable |

#### Scenario: a platform is missing

- **GIVEN** a clean run on Linux whose commit has a passing record for `linux`, in a repository that asks for `linux` and `macos`
- **WHEN** the close stage runs with the evidence of the row for `macos`
- **THEN** it does what the row says

##### Example: when a commit has passed on a platform

| Evidence for `macos` | Result |
| --- | --- |
| none | stops: waiting for macos |
| a record that says `pass` | merges |
| a record that says `pass` for another commit | stops: waiting for macos |
| a record that says `pass` and names no platform | stops: waiting for macos |
| a record that says `pass` by an account that cannot write | stops |
| a record that says `pass`, and after it one that says `fail` | stops: macos did not pass |
| a record that says `pass`, and the named check ended in `failure` | stops: macos did not pass |
| a record that says `pass`, and the named check never started | merges |
| the named check ended in `success` | merges |
| the named check is running and ends in `success` while the stage waits | merges |
| the named check is not there while another check runs, and ends in `success` after that one | merges |
| the checks of the commit cannot be read | stops; the stage can run again |
| the named check never started, was skipped, or is not there | stops: waiting for macos |
| none, and the branch of the pull request takes `macos` off the list | stops: waiting for macos |
| none, on the direct-commit path | pushes nothing: a pull request is needed |

#### Scenario: the pull request says where the commit was tested

- **GIVEN** a repository without the field `platforms`
- **WHEN** `platform-evidence.py` writes its part of the pull request
- **THEN** it is the one line of the row

##### Example: the line about the local CI gate

| What is there | The line |
| --- | --- |
| a record for `macos` that says `pass` | passed on macos, with a link to the record |
| no record, and the gate stored a pass for `linux` in the clone | passed on linux, and no record of it on the issue was found |
| neither, in a cloud session without `ci.command` | not run in this cloud session, where `ci.command` is not set |
| neither, and `ci.mode` is `remote` | not run here, because `ci.mode` is `remote` |
| neither, and a command is set | no result was found |
