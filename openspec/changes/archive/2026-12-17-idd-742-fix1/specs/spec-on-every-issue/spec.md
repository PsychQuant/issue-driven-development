## MODIFIED Requirements

### Requirement: A missing Spectra command names its cause

When the session account can write to the repository and the preflight finds neither `spectra` nor `spxa` on PATH, or finds the desktop app installed while `spectra` is not on PATH, it SHALL print `install-spectra` with exit 1 and a message that begins with `install Spectra` and names exactly one of these causes, checked in this order. This is a closed list; no other cause SHALL be added by analogy:

1. On macOS, the desktop app is installed (a `Spectra.app` directory in `/Applications`) and `spectra` is not on PATH: the message SHALL say how to link the app's command `Spectra.app/Contents/MacOS/spectra` into a directory on PATH, and SHALL NOT offer npm. This holds even when `spxa` is on PATH.
2. Windows: the message SHALL say that IDD does not install Spectra on Windows and name #745.
3. Any other system than macOS or Linux, or a processor other than x64 or arm64: the message SHALL say that the npm package has no build for this platform.
4. `node` is not on PATH: the message SHALL say that Node.js 22.14 or newer is needed.
5. `node --version` does not print a version, including output that is not UTF-8 text: the message SHALL say so.
6. The version is older than 22.14: the message SHALL name the version found and 22.14.
7. `npm` is not on PATH: the message SHALL say so.
8. Otherwise: the message SHALL name the command `npm install -g @kaochenlong/spxa@latest`, say that installing it accepts Spectra's licence with the licence's address, and say that an unattended run does not install it; the JSON SHALL carry `"install": "npm"`.

Only cause 8 SHALL carry the `install` field with the value `npm`; the others SHALL carry `"install": ""`. On Linux the message SHALL NOT name `brew`. On macOS the messages of causes 4 to 8 SHALL also name the desktop app and `brew install --cask spectra-app`. Linux with a C library other than glibc is not told apart: npm fails there, and the install step stops on that. The preflight SHALL accept `--platform <system>-<processor>` and `--appdir <directory>` for tests, which replace the detected platform and `/Applications`; a wrapper SHALL NOT pass them.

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
| `windows-x64` | no | no | `v22.14.0` | yes | (empty) | `#745` | `brew` |
| `linux-riscv64` | no | no | `v22.14.0` | yes | (empty) | `no build for this platform` | `brew` |

Every row prints `install-spectra`, exits 1, prints one JSON line, and its message begins with `install Spectra`.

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
