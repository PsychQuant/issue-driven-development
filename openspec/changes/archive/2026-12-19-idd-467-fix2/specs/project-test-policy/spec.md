## MODIFIED Requirements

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
