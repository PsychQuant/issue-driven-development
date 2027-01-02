## MODIFIED Requirements

### Requirement: Codex channel is fully dependency-resolved

`idd-verify`'s codex channel SHALL contain no vendored executable and no model pin: the `codex-call` executable SHALL resolve from the `parallel-ai-agents` plugin that `plugin-dirs.py locate` finds (a declared directory first, then the plugin cache; gated `MIN_PAI` ≥ 2.19.0 — the `codexModel`/`codexEffort` contract floor), and model / effort / max-time governance SHALL resolve per `codex-pro`'s profile contract (gated `MIN_CODEX_PRO` ≥ 0.7.0): `references/defaults.json` as the base layer overlaid, field by field, by the global then project `profile.yaml`. The project layer is `.codex-pro/profile.yaml` exactly in the directory given with `--cwd`; no folder above it is looked at, so a subfolder, a linked worktree without the file and the clone of a rest run have no such layer. One function (`scripts/lib/codexprofile.py`) SHALL do that resolution for the seat and for every probe of it: `idd-verify` SHALL take the three values from `scripts/verify-round.py codex-profile --cwd <project>` and SHALL NOT parse the files itself. A field that a layer leaves empty or null, in any spelling of YAML, is not set there. A value that is not one plain word (one that begins with `-`, or holds a blank), a `max_time` above 3600 seconds (nothing else ends the call of the seat), a file that is there and cannot be read, and a `profile.yaml` that holds a form the function does not read (a flow map, a quoted name, a value on the next line, another spelling of a name, a line at the left edge that is no `name: value`, text without any known name at the start of a line) SHALL be refused with the reason, and the layer below SHALL NOT stand in for it.

The file of the project can come with the commit under review and so choose the seat that reviews it. `codex-profile` SHALL therefore say for each value which layer set it, and the backend description in the Engine line of the report SHALL name the model and the effort of the seat and, when the file of the project set one of them, which one and whether git tracks that file. Resolved values SHALL be passed explicitly — as `codexModel` / `codexEffort` Workflow args on the canonical tier and as explicit `--model` / `--effort` flags on manual-fan-out invocations. A `codex-pro` that is missing, too old or of unknown version, or a `defaults.json` that is missing, unreadable, lacks a value that no profile sets or holds one that is refused, SHALL fail fast with a one-step install instruction and SHALL NOT silently fall back to any hardcoded model.

#### Scenario: no vendored executable in the tree

- **WHEN** the plugin tree is inspected
- **THEN** `plugins/issue-driven-dev/bin/codex-call` does not exist, and the SKILL resolves the executable from the pai plugin cache

#### Scenario: governance flows from codex-pro to the canonical tier

- **GIVEN** codex-pro 0.7.0+ installed with `defaults.json` model `gpt-5.6-sol` and no profile.yaml overrides
- **WHEN** the pai-ensemble canonical tier dispatches
- **THEN** the Workflow args include `codexModel: "gpt-5.6-sol"` and the codex leg runs that model

#### Scenario: project profile overrides the default

- **GIVEN** `./.codex-pro/profile.yaml` sets `effort: high`
- **WHEN** governance resolves
- **THEN** effort is `high` (project layer) while model still comes from `defaults.json`

##### Example: which layer gives a value

| `defaults.json` | `~/.codex-pro/profile.yaml` | `.codex-pro/profile.yaml` of the project | model, effort, max_time |
| --- | --- | --- | --- |
| base-1, xhigh, 600 | none | none | base-1, xhigh, 600 |
| the same | `model: user-2` | none | user-2, xhigh, 600 |
| the same | `model: user-2`, `effort: low` | `effort: high` | user-2, high, 600 |
| the same | `model: "user-2" # mine`, `max_time: 90`, CRLF, a byte order mark | `effort: 'high'` | user-2, high, 90 |
| the same | `model:`, `effort: null`, `max_time: ~` | `model: # none` | base-1, xhigh, 600 |
| the same | `model: Null`, `effort: NULL` | none | base-1, xhigh, 600 |
| the same | `model: x` inside a block, and `effort: low` | none | base-1, low, 600 |
| base-1, xhigh, 600.0 | none | none | base-1, xhigh, 600 |
| base-1, xhigh, 600 | none | `max_time: 3600` | base-1, xhigh, 3600 |

#### Scenario: The report says who chose the cross-model seat

- **GIVEN** a `.codex-pro/profile.yaml` in the project that sets the model or the effort
- **WHEN** the report is written
- **THEN** its Engine line names the model and the effort, says which of them that file set, and whether git tracks the file

##### Example: what the Engine line says of the seat

| `.codex-pro/profile.yaml` of the project | The words for the seat |
| --- | --- |
| none; `~/.codex-pro/profile.yaml` says `model: user-2` | `user-2`, effort `xhigh` |
| `effort: low`, tracked by git | `base-1`, effort `low`; effort set by `.codex-pro/profile.yaml` of the project (tracked by git: a commit can change it) |
| the same, not tracked | the same with (not tracked by git) |
| `model: mine`, `effort: low`, the project is no repository | `mine`, effort `low`; model and effort set by that file (git cannot say whether it is tracked) |
| `max_time: 60` alone, tracked | `base-1`, effort `xhigh` |

#### Scenario: absent codex-pro fails fast

- **WHEN** codex-pro is not installed (or < 0.7.0)
- **THEN** idd-verify aborts before dispatch with the instruction `claude plugin install codex-pro@codex-pro`, and no ensemble runs on a guessed model

##### Example: where the plugins of the codex channel are looked up

| Plugin | Asked of | Lists the plugin cache itself |
| --- | --- | --- |
| `parallel-ai-agents` (the `codex-call` executable) | `plugin-dirs.py locate`, floor 2.19.0 | no |
| `codex-pro` (model, effort, time limit) | `plugin-dirs.py locate`, floor 0.7.0 | no |

### Requirement: The cross-model seat is probed before a round is spent

In a round with a cross-model seat, `idd-verify` SHALL run `scripts/verify-round.py probe` before it dispatches any reviewer: one request of fixed text, without anything of the repository, limited to 30 seconds and ended by the program five seconds later when it has not ended itself, never repeated. It has three answers and no other: exit 0, available; exit 10, the quota is used up (the answer holds both `HTTP 429` and `usage_limit_reached`), with the reset time and its offset when the answer gives a number that reads; exit 11, cannot tell, for everything else. On 0 and on 11 the seats are dispatched as usual, without a question.

A call that is out of time and cannot be ended gets the same answer, cannot tell: the system refuses the signal, or the process group is gone. The signal is also refused when the call has just ended by itself: macOS then answers `EPERM`. The program SHALL wait at most five more seconds for it in all and SHALL NOT fail because of it, neither in `verify-round.py probe` nor in `close-stage.py init`, which makes the same probe. When the call still runs after that wait, the line that both print SHALL say that it could not be ended and name its pid (`the call (pid N) could not be ended`); a call that has ended SHALL NOT get these words. A folder of the probe that cannot be removed is no error either, however the call ended: the answer stays the same and the folder is left.

The request SHALL name the model of the seat: the one given with `--model`, or else the one that the function of requirement "Codex channel is fully dependency-resolved" resolves for the project. When none can be resolved the request SHALL still be made once, without `--model`, because a `codex-call` with a model of its own still tells whether the quota is used up; the line SHALL then say first that no model could be resolved and why, before the answer. The exit code means the same in both cases. When a model was named and the answer is cannot tell, the line SHALL say before the answer which model was asked for and which layer it is from, as far as the probe resolved it itself: Codex refuses a model that it does not know, and that hides a used-up quota. No words are added after the answer.

On 10 the round SHALL NOT start unnoticed. With `--accept-no-cross-model` the seat is left out and recorded as `quota`: it counts in T and not in R of the reviewers line, the report has a `Process Gaps` line, and no close stage merges on it by itself; only a person's decision that names the missing seat merges it (`idd-pr-hitl-modes`, requirement "A decision can merge a round without the cross-model seat"). Without the flag an attended run SHALL ask (wait for the reset, go on without the seat, cancel), and an unattended call of `idd-verify` SHALL end before any reviewer is dispatched and post nothing. A round that ends here prints `Verify stopped: cross-model probe — <the line of the probe>` last.

#### Scenario: The quota is used up and nobody can be asked

- **GIVEN** an unattended call of `idd-verify` without `--accept-no-cross-model`
- **WHEN** the probe answers that the quota is used up
- **THEN** no reviewer is dispatched, no report is posted, and the last line names the reset time

##### Example: the three answers of the probe

| What `codex-call` does | Answer |
| --- | --- |
| writes an answer, exit 0 | available |
| the same, and the folder of the probe cannot be removed | available |
| `HTTP 429` with `usage_limit_reached` and a number of seconds | quota used up, with the reset time |
| the same without the number, with a number that is cut off, has an exponent or leading zeros | quota used up, no reset time |
| the same with bytes that are not UTF-8 | quota used up |
| a plain 429, a 5xx, exit 0 without an answer | cannot tell |
| does not start, does not end in time | cannot tell; what was started is ended when the system permits it |

#### Scenario: The call cannot be ended when its time is up

- **GIVEN** a `codex-call` that has not ended in time
- **WHEN** the signal that ends it fails
- **THEN** the answer is cannot tell, and the run goes on
- **AND** when the call still runs, the line names its pid

##### Example: a call that cannot be ended

| When the signal is sent | `verify-round.py probe` | `close-stage.py init` | The line says `the call (pid N) could not be ended` |
| --- | --- | --- | --- |
| the call has just ended and nobody has collected it yet | exit 11 | exit 0, the run state is written | no |
| the system answers that it is not permitted, and the call has ended | exit 11 | exit 0, the run state is written | no |
| the system answers that there is no such process group | exit 11 | exit 0, the run state is written | no |
| the system does not permit it and the call goes on, also when it still writes into the folder of the probe | exit 11, after waiting five seconds in all at most | exit 0, the run state is written, after waiting five seconds in all at most | yes |

#### Scenario: No model can be resolved for a probe

- **GIVEN** a `codex-call` that refuses a call without `--model`, and a codex-pro that gives no model
- **WHEN** the probe runs
- **THEN** it exits 11, and its line says why there was no model, apart from what the call answered

##### Example: when there is no model

| What is wrong | The line says `no model could be resolved (…)` with |
| --- | --- |
| codex-pro is not installed, or is too old | the reason of `plugin-dirs.py locate` |
| `defaults.json` is missing, or is not a JSON object | that file |
| no layer has a model | that there is none |
| the profile of the project says `--output`, or two words | that the model in that file cannot be passed on |
| a profile is not UTF-8, longer than 65536 bytes, a folder or a pipe | that file; a pipe is not waited for |
| a profile has `{model: mine}`, `"model": mine`, or `model:` with the value on the next line | that line of that file |
| a profile has `model = mine`, `model` with a full-width colon, or a list that belongs to no name | that line of that file |
| a profile has `max-time:` or `Model:` | that line, and how the name is written |
| a profile has every name indented, or only names that are not known | that file, and the names that are |
