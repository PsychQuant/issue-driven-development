# project-test-policy Specification

## Purpose

Defines how IDD runs the tests of the project it works on when IDD composes the command itself: the parallel default for pytest and `swift test` (`scripts/project-test.py`), the fallback when pytest-xdist is not installed, the serial rerun and classification of failures seen in a parallel run, the `project_tests` config field, and the line that reports say about the mode of the run. It does not cover IDD's own test suites or the project's own test and CI commands, which IDD runs as written.

## Requirements

### Requirement: IDD composes a parallel test command for pytest and for swift test

When an IDD skill runs the tests of the project it works on and the project has not named its own test command, the command SHALL come from `scripts/project-test.py plan --cwd <dir> --interaction attended|unattended [--runner pytest|swift] [--python <program>] [--without-xdist]`. The helper SHALL print one JSON line and SHALL NOT run the tests, install anything, or write a file. The only program it MAY start is the project's python, once, to ask whether `xdist` can be imported.

The runners are a closed list of two; no other runner is inferred by similarity:

| runner | recognised, without `--runner`, when the directory holds | composed command |
| --- | --- | --- |
| pytest | one of `pytest.ini`, `pyproject.toml`, `setup.cfg`, `tox.ini`, `setup.py`, `conftest.py` | `<python> -m pytest -n auto`, and `--dist loadfile` when a `.py` file of the project declares a fixture with `scope="module"` |
| swift | `Package.swift` | `swift test --parallel` |

The scan for a module-scoped fixture SHALL skip directories whose name starts with a dot and the directories `node_modules`, `venv`, `env`, `build`, `dist`, `site-packages` and `__pycache__`; a scan that cannot finish SHALL add `--dist loadfile`.

Exit status: 0 with `"status": "ok"`, the `runner`, the `mode` (`parallel`, `serial` or `project`), `workers`, the argv in `command`, the same command quoted in `shell`, a `reason` and a `report` line; 3 with `"status": "none"` when neither runner is recognised and with `"status": "ambiguous"` when both are; 64 on a usage error, which includes a missing `--interaction`, a `--runner` outside the two and a `--cwd` that is not a directory.

#### Scenario: A Swift package

- **GIVEN** a directory that holds `Package.swift` and no IDD config
- **WHEN** `plan` runs
- **THEN** it prints `["swift", "test", "--parallel"]` as the command, the mode `parallel`, and exits 0

#### Scenario: A directory with markers of both runners

- **GIVEN** a directory that holds `Package.swift` and `pyproject.toml`
- **WHEN** `plan` runs without `--runner`
- **THEN** it prints the status `ambiguous`, composes no command, and exits 3

##### Example: the command plan composes

| directory | arguments | command | mode |
| --- | --- | --- | --- |
| `pyproject.toml`, xdist importable | | `<python> -m pytest -n auto` | parallel |
| the same, a `tests/conftest.py` with `scope="module"` | | `<python> -m pytest -n auto --dist loadfile` | parallel |
| the same fixture only under `.venv/` | | `<python> -m pytest -n auto` | parallel |
| `Package.swift` | | `swift test --parallel` | parallel |
| both markers | | none, status `ambiguous`, exit 3 | |
| both markers | `--runner swift` | `swift test --parallel` | parallel |
| no marker | | none, status `none`, exit 3 | |
| any | `--runner cargo` | none, exit 64 | |


<!-- @trace
source: idd-467-parallel-project-tests
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/project-tests.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/scripts/project-test.py
tests:
  - plugins/issue-driven-dev/scripts/tests/project-test/test.sh
-->

---
### Requirement: IDD never installs pytest-xdist

When the pytest command would be parallel and the project's python cannot import `xdist`, `plan` SHALL NOT install it and SHALL NOT print a command that installs it. In an unattended run it SHALL print the serial command `<python> -m pytest` with the mode `serial` and a `reason` and `report` that say pytest-xdist is not installed, and exit 0. In an attended run it SHALL print `"status": "ask"` with a question that says IDD does not install it, and exit 5; the skill SHALL ask the person once per session. With `--without-xdist`, the person's choice of a serial run, an attended `plan` SHALL answer as the unattended one does. `--without-xdist` SHALL NOT make a run serial when `xdist` can be imported.

#### Scenario: An unattended run without pytest-xdist

- **GIVEN** a pytest project whose python cannot import `xdist`
- **WHEN** `plan --interaction unattended` runs
- **THEN** it prints the serial command, a report line that says pytest-xdist is not installed, and exits 0

##### Example: pytest-xdist missing

| interaction | `--without-xdist` | xdist importable | status | mode | exit |
| --- | --- | --- | --- | --- | --- |
| unattended | no | no | ok | serial | 0 |
| attended | no | no | ask | | 5 |
| attended | yes | no | ok | serial | 0 |
| attended | yes | yes | ok | parallel | 0 |


<!-- @trace
source: idd-467-parallel-project-tests
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/project-tests.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/scripts/project-test.py
tests:
  - plugins/issue-driven-dev/scripts/tests/project-test/test.sh
-->

---
### Requirement: A failure in a parallel run is rerun serially before it is judged

`project-test.py rerun --cwd <dir> --runner pytest|swift [--python <program>] -- <test>…` SHALL print the serial command that runs only the named tests: for pytest `<python> -m pytest -n 0 <test>…` (without `-n 0` when `xdist` cannot be imported), for swift `swift test --no-parallel` with one `--filter <test>` per test. A call without a test, or with a test id that is empty, starts with a dash or spans lines, SHALL exit 64.

`project-test.py classify --parallel-failed <file> --serial-failed <file>` SHALL read one test id per line from each file and print the tests that failed in both runs as `real_failures` and the tests that failed only in the parallel run as `parallel_only`. The verdicts are a closed list of three:

| verdict | when | exit |
| --- | --- | --- |
| `fail` | at least one test failed serially too | 1 |
| `warning` | every test that failed in parallel passed serially, and there is at least one | 2 |
| `pass` | no test failed in the parallel run | 0 |

A `warning` SHALL NOT be reported as a pass: its `report` SHALL say that the tests failed in parallel and passed when rerun serially, and the skill SHALL put that sentence in its report for a person to read. A serial failure that is not in the parallel list, or a file that cannot be read, SHALL exit 64.

#### Scenario: A test that fails only in parallel

- **GIVEN** three tests failed in the parallel run and none of them failed in the serial rerun
- **WHEN** `classify` runs
- **THEN** it prints the verdict `warning`, lists the three under `parallel_only`, and exits 2

##### Example: classify verdicts

| failed in parallel | failed in the serial rerun | verdict | exit |
| --- | --- | --- | --- |
| a, b, c | b | fail (real: b; parallel only: a, c) | 1 |
| a, b, c | none | warning | 2 |
| none | none | pass | 0 |
| none | z | usage error | 64 |


<!-- @trace
source: idd-467-parallel-project-tests
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/project-tests.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/scripts/project-test.py
tests:
  - plugins/issue-driven-dev/scripts/tests/project-test/test.sh
-->

---
### Requirement: The project_tests config turns parallel runs off and names the project's own command

`plan` SHALL read `parallel` and `workers` from the `project_tests` object of the first IDD config file (`.claude/.idd/local.json`, else `.claude/issue-driven-dev.local.json`) found walking up from `--cwd`, not above the home directory. The keys of `project_tests` are a closed list of three:

| key | value | effect |
| --- | --- | --- |
| `parallel` | `true` (default) or `false` | `false`: the composed command is serial (`<python> -m pytest -n 0`, or without `-n 0` when `xdist` cannot be imported; `swift test`), with the reason `project_tests.parallel is false` |
| `workers` | a positive integer | pytest `-n <N>`, swift `--num-workers <N>` |
| `test_command` | a non-empty string | `plan` prints it unchanged in `shell`, with the runner `project`, the mode `project` and no `command`; no flag is added and `parallel` and `workers` do not apply |

The `-n 0` is there because the project's own pytest options may hold `-n auto`: without it the run is parallel while the report says serial.

A config file that is not a regular file SHALL be refused without being read, so that a FIFO does not make `plan` wait. A config file that is not a regular file or not one JSON object, a `project_tests` that is not an object, a key outside the three, or a value outside the table SHALL make `plan` exit 4 with nothing on stdout: a mistyped switch is not read as the default. A config without `project_tests` SHALL leave the defaults.

`test_command` is text a shell runs, so `plan` SHALL accept it from one file only, under the conditions `idd-ci-gate.sh` sets for `ci.command`. The conditions are a closed list; no other source is accepted by similarity:

1. The file is `.claude/.idd/local.json` at the top of the git work tree that holds `--cwd`. No directory above the top and no subdirectory is searched for a `test_command`, and the legacy file name does not count.
2. `.claude`, `.claude/.idd` and the file are not symbolic links, belong to the current user, and are not writable by group or others; the file is a regular file.
3. The file is not tracked by git, `.claude` and `.claude/.idd` hold no `.git` entry, and neither is a submodule. A git failure counts as tracked.

When the config found walking up sets `test_command` and is not that file (which includes a `--cwd` that is in no git work tree), or when that file sets `test_command` and a condition does not hold, `plan` SHALL exit 6 with nothing on stdout and one sentence on stderr that names the reason. It SHALL NOT print the command and SHALL NOT compose another command in its place. `--owner-uid <N>` replaces the current user's id, for tests only.

#### Scenario: The project names its own test command

- **GIVEN** a repository whose own untracked `.claude/.idd/local.json` has `"project_tests": {"test_command": "make test"}`
- **WHEN** `plan` runs in a subdirectory of the repository
- **THEN** it prints `make test` in `shell`, the runner `project`, and adds no parallel flag

##### Example: project_tests values

| `project_tests` | runner | result |
| --- | --- | --- |
| `{"parallel": false}` | swift | `swift test`, serial |
| `{"parallel": false}` | pytest, `xdist` importable | `<python> -m pytest -n 0`, serial |
| `{"parallel": false}` | pytest, no `xdist` | `<python> -m pytest`, serial, nothing is asked |
| `{"workers": 4}` | swift | `swift test --parallel --num-workers 4` |
| `{"workers": 3}` | pytest | `<python> -m pytest -n 3` |
| `{"test_command": "make test ARGS=\"-k fast\""}` | any | that text, unchanged |
| absent | pytest | the default, parallel |
| `{"parallel": "no"}`, `{"workers": 0}`, `{"workers": true}`, `{"test_command": ""}`, `{"test_command": ["make"]}`, `[]`, `{"paralel": false}`, text that is not JSON, a file that holds `[]`, a FIFO, a link to a FIFO | any | exit 4, nothing printed |

#### Scenario: A test_command in a parent directory's config

- **GIVEN** a repository without a config of its own, inside a directory whose `.claude/.idd/local.json` sets `test_command`
- **WHEN** `plan` runs in the repository
- **THEN** it exits 6, prints nothing on stdout, and says on stderr that the test_command is not accepted

##### Example: where a test_command is accepted from

| the `test_command` is in | exit |
| --- | --- |
| the repository's own `.claude/.idd/local.json`, ignored by git, mode 644, the user's own | 0, the text unchanged; the same from a subdirectory |
| a config in a directory above the repository | 6 |
| a config in a subdirectory of the repository | 6 |
| a config of a directory that is in no git work tree | 6 |
| the repository's own config, tracked by git | 6 |
| the same file with mode 664 | 6 |
| the same file under a `.claude` with mode 757 | 6 |
| the same file, owned by another user | 6 |
| a symbolic link at `.claude/.idd/local.json`, or a `.claude` that is a symbolic link | 6 |
| `.claude/issue-driven-dev.local.json` at the top | 6 |
| the repository's own config, with a `.git` entry inside `.claude` | 6 |

`{"parallel": false}` in a directory above the repository, and `{"workers": 2}` in a tracked config, still apply.


<!-- @trace
source: idd-467-fix2
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/project-tests.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/scripts/project-test.py
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh
  - plugins/issue-driven-dev/scripts/tests/project-test/test.sh
-->

---
### Requirement: Reports say whether the tests ran in parallel or serially

`idd-implement` SHALL take the command for a full run of the project's tests from `plan` when the project has no command of its own, and its Implementation Complete comment SHALL carry one `**Tests**:` line holding the `report` of `plan` (parallel with the worker count, or serial with the reason), the `report` of `classify` when a test failed only in parallel, or the statement that the project's own command ran or that no test ran. `idd-verify` SHALL, when its coordinator or a reviewer ran the project's tests in a round, add one `Tests:` line with the same content under `### Scope Check` of the report. Both skills SHALL point to `references/project-tests.md`, which SHALL describe isolating shared external resources per worker through `PYTEST_XDIST_WORKER`.

#### Scenario: The Implementation Complete comment of a parallel run

- **GIVEN** `plan` answered with the mode `parallel`
- **WHEN** `idd-implement` posts Implementation Complete
- **THEN** the comment has a `**Tests**:` line that says the run was parallel and how many workers it used

##### Example: where the skills point

| file | holds |
| --- | --- |
| `skills/idd-implement/SKILL.md` | `scripts/project-test.py`, `references/project-tests.md`, the `**Tests**:` line of the template |
| `skills/idd-verify/SKILL.md` | `scripts/project-test.py`, `references/project-tests.md` |
| `references/project-tests.md` | the closed list of two runners, `PYTEST_XDIST_WORKER`, that nothing is installed |
| `references/config-protocol.md` | the `project_tests` field |

<!-- @trace
source: idd-467-parallel-project-tests
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/project-tests.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/scripts/project-test.py
tests:
  - plugins/issue-driven-dev/scripts/tests/project-test/test.sh
-->

---
### Requirement: test_command takes the shared source check and not the gate's three further conditions

`plan` SHALL decide whether the work tree's own `.claude/.idd/local.json` may supply `test_command` by calling `scripts/lib/configsource.py`, the check `idd-ci-gate.sh` calls for `ci.command`, and SHALL NOT carry a copy of it. The CI gate applies three further conditions. `plan` SHALL NOT apply them; the three, and why each is the gate's alone, are a closed list:

1. **A filter or an include in the clone's own git config.** The gate refuses it because the gate checks a commit out, and a filter would run during that checkout. `plan` checks nothing out and runs nothing.
2. **The ordinary `<root>/.git` shape.** The gate refuses a symlinked `.git`, `--separate-git-dir` and worktrees of a bare repository because it adds a worktree to that repository and its verdict lets a merge go on. `plan` prints a command for the session to run in the directory it is already in.
3. **A linked worktree reads the main work tree's config.** The gate does so because it runs the command in a checkout of its own, so one config speaks for every worktree. `plan` composes for the work tree that holds `--cwd`; the config at the top of that work tree is the one that applies to it, and a `test_command` in any other file is refused (exit 6) as before.

#### Scenario: A filter in the clone's git config

- **GIVEN** a repository whose own untracked config sets `ci.command` and `project_tests.test_command`, and whose git config sets `filter.x.smudge`
- **WHEN** the gate's `status` and `plan` run there
- **THEN** the gate exits 4 and `plan` exits 0 with the configured command

##### Example: the gate's further conditions and test_command

| Working copy | `idd-ci-gate.sh status` | `project-test.py plan` |
| ------------ | ----------------------- | ---------------------- |
| the clone's git config sets `filter.x.smudge` | exit 4 | exit 0, the configured `test_command` |
| made with `--separate-git-dir` | exit 4 | exit 0, the configured `test_command` |
| a linked worktree with a config of its own; the main work tree has another | exit 0, from the main work tree's config | exit 0, the `test_command` of the linked worktree's own config |
| a linked worktree without a config of its own | exit 0, from the main work tree's config | the main work tree's `test_command` is not taken |

<!-- @trace
source: idd-841-shared-config-source-check
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/references/project-tests.md
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/scripts/project-test.py
  - plugins/issue-driven-dev/scripts/lib/configsource.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/config-source/test.sh
-->