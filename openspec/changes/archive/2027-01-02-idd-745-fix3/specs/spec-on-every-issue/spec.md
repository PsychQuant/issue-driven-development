## MODIFIED Requirements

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
