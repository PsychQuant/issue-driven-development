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

In a Claude Code cloud session, as `scripts/lib/cloudsession.py` decides, the message of cause 8 SHALL also say that an install made there is gone with the session, and that a person who accepts the licence for their own cloud sessions puts the command into the setup script of their cloud environment, and SHALL name the section of `references/claude-code-remote-tools.md` that says how. The messages of the other causes SHALL be the same there as elsewhere. IDD SHALL NOT put the command into the setup script for anybody: installing it accepts a licence, and that is for each person to decide.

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

#### Scenario: A cloud session in which npm can install it

- **GIVEN** a cloud session in a repository the account can write to, with Node.js 22.14.0 and npm on PATH, and neither `spectra` nor `spxa`
- **WHEN** the preflight runs
- **THEN** its message says what it says elsewhere, and how the command gets into every cloud session of the person who accepts the licence

##### Example: what the message adds in a cloud session

| `CLAUDE_CODE_REMOTE` | `node --version` prints | `npm` | `install` | The message |
| --- | --- | --- | --- | --- |
| not set, `1` or `TRUE` | `v22.14.0` | yes | `npm` | says nothing of a cloud session |
| `true` | `v22.14.0` | yes | `npm` | the one above, and before its last clause that an install made there does not last, that who accepts the licence puts the command into the setup script, and the name of a section of `references/claude-code-remote-tools.md` |
| `true` | (no `node`) | yes | (empty) | the one of cause 4, nothing added |
| `true` | `v22.13.9` | yes | (empty) | the one of cause 6, nothing added |
| `true` | `v22.14.0` | no | (empty) | the one of cause 7, nothing added |

The section the message names holds the command in its one bash block, the licence's address, the words "that you own or control", the version of Node.js, that IDD never adds the line, and `IDD_SKIP_SPECTRA_UPDATE=1`. All rows are on Linux x64.

### Requirement: An attended run installs spxa after the person agrees once

The preflight block of `references/spec-wrapper.md` step 1, and its copy in `idd-all` Step 3b.0, SHALL check the printed status against the exit code (`ready` and `third-party` with 0, `linked-worktree`, `install-spectra` and `init-openspec` with 1, `error` with 2), and SHALL print a line that begins with `✗ spec preflight:`, and no `→ spec preflight:` line, when they do not belong together or the output is not one line holding one JSON object with a string `status`; a single object spread over two lines does not pass. The wrapper SHALL stop on that line. When the status is `install-spectra` with exit 1 and `install` is `npm`, the block SHALL print `→ spectra install: ask` in an attended run and `→ spectra install: not in an unattended run` in an unattended one (as `is_unattended` decides). When the helper that holds `is_unattended` cannot be loaded, or `is_unattended` reports a stale or unreadable marker, the block SHALL print a line that begins with `✗ spectra install:` instead of asking, and the wrapper SHALL stop. Otherwise it SHALL print no `→ spectra install:` line.

On `→ spectra install: ask` the wrapper SHALL ask the person once whether to install Spectra's command with npm, saying that installing accepts Spectra's licence, that IDD then looks for a newer version at most once a day and installs it, in an unattended run too, and that `IDD_SKIP_SPECTRA_UPDATE=1` turns that off. On no, it SHALL stop with the preflight's message. When the person cannot be asked (a headless run such as `claude -p`, or no way to ask) or does not answer, that SHALL count as no. On yes, it SHALL run the contract's install block in one Bash call, with the command written in the contract and not one taken from the preflight's output: `npm install -g @kaochenlong/spxa@latest`, followed by a line that begins with `✗ spectra install:` and names npm's exit code when npm fails. On that line the wrapper SHALL stop. When npm succeeds, the wrapper SHALL run the preflight block once more and SHALL go on only on `ready` or the stops of the table; on `install-spectra` it SHALL stop and say that npm finished but `spxa` is not on PATH. It SHALL NOT ask a second time. An unattended run and a run with no `→ spectra install:` line SHALL NOT install Spectra's command where there is none; a copy that is installed already is brought up to date as requirement "Spectra is kept up to date at most once a day and never stops a run" states, in an unattended run too. A third-party clone SHALL NOT run npm at all. The install SHALL NOT make a link, write a state file or run the installed command.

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

### Requirement: Spectra is kept up to date at most once a day and never stops a run

When the contract's step 2 decides that an issue leaves a spec, the wrapper SHALL run `scripts/spectra-current.sh` once, before it proposes and before it makes a spec directory, in an attended and in an unattended run: the question before the first install says so, and the README says it for a command that was installed by hand. It SHALL relay the lines the script prints and SHALL go on without a question. When the line begins with `→ spectra update: failed:`, or the call ends without a line that begins with `→ spectra update:` (the time limit of the Bash tool), it SHALL first run the preflight block again and go by its answer, which is the one it gave before as long as the copy in use works. It SHALL NOT run the script for an issue declared `no behaviour change`, under `third-party` or `declined`, or under a status that stops the run, with one exception: when the preflight answers `install-spectra` with a message that begins with `update Spectra:`, the wrapper SHALL run the script once and the preflight block once more, and SHALL go by that answer. The call is written in the contract alone; `idd-implement`, `idd-plan` and `idd-all` Step 3b.0 point to it. The early preflight of Phase 0 updates nothing and goes on for that message (requirement "The spec preflight is asked before anything is made" of capability `idd-pr-hitl-modes`).

The copy in use is the first `spectra` on the absolute entries of PATH, or `spxa` when there is none. The script SHALL update that copy only, and only when it is one of two kinds: the npm package `@kaochenlong/spxa` in the folder that `npm prefix -g` names, or the command inside a `Spectra.app`. Any other copy SHALL be left alone. When PATH as it is leads to another file than its absolute entries alone, the rest of the run calls another copy than the script would update: it SHALL print `skipped:` and do nothing else. The script SHALL exit 0 in every case, except 64 for an argument it does not know, and SHALL print exactly one line that begins with `→ spectra update:` and then one of these, which are a closed list: `off`; `skipped:` with the reason; `checked today already`; the version and `is up to date`; `updated from` the old `to` the new version; the new version `is out`, the one that `stays`, and the reason; `failed:` with what stays and what a person can run. Text that npm, Homebrew or GitHub printed SHALL NOT be passed on. `IDD_SKIP_SPECTRA_UPDATE=1` SHALL turn off everything in this requirement. `--platform` and `--appdir` replace the detected platform and `/Applications` in the tests; the wrapper SHALL NOT pass them.

At most one check SHALL be made a day, in UTC: the run that can make the empty folder named after the date, in `idd/spectra-check/` below `XDG_CACHE_HOME` or `~/.cache`, makes it, also when the check then fails. Empty folders of earlier days SHALL be removed. The script itself SHALL write nothing on disk (npm keeps a log of its own calls in its cache folder) before it is known that the copy in use is one the script updates and that its version can be read.

A version SHALL be put in use only when it is three numbers and nothing else, higher than the installed one compared as numbers, and has the same first number. The npm package has a number of its own beside the version of Spectra in it: `spxa --version` prints `spxa 0.2.1 (core 3.1.0)`. When the installed one names a core version, the first number of the core version SHALL be the same too. There is no other check of a new version before it runs: as soon as one is out, the next check installs it and starts it with the rights of the session, in an unattended run too. The npm package has no provenance record, so a harmful version published in its name would be taken like any other until somebody notices.

For npm, the script SHALL install the version that `npm view` named and not a tag, SHALL give npm `-g` in every call so that the `.npmrc` of the repository is not read, and SHALL install without the install scripts of the package and with a limit on how long npm waits for an answer. `npm install -g` takes the installed package away before it downloads the next one. So the script SHALL install the new version into a folder of its own beside the installed package, SHALL check there that the command prints the text of `propose`, `apply` and `verify` and ends with exit code 0, and only then SHALL let the two change places by renaming them. While npm works, and when the run is stopped or cut off meanwhile, the installed version stays in its place and works. Only between the two renames is there no command: a run that looks for it at that moment does not find it, and a run that is killed at that moment leaves none. A new version that does not work in its place SHALL be taken out again and the one before put back.

For the desktop app, the script SHALL ask GitHub for the newest release first, and SHALL call Homebrew to install only when Homebrew's folder links to the very bundle in use, Homebrew's version is higher than the one the app itself names, and no process runs from a `Spectra.app`; when that cannot be told, the app counts as open. In every other case it SHALL only report the newer version.

On macOS, when the command in use is `spxa`, whoever installed it, or a `spectra` that leads into the npm package, and a `Spectra.app` is in `/Applications` or in `~/Applications`, the script SHALL print one line before the other that begins with `→ spectra desktop app:`, names the folder and gives the command that makes the app the one in use. It SHALL do so on every run and SHALL make or change no link itself. An app in `/Applications` with only `spxa` on PATH does not reach this line: the preflight stops for it (requirement "A missing Spectra command names its cause").

#### Scenario: npm installed an older version

- **GIVEN** `spxa` 0.2.1 in npm's global folder, 0.3.0 as the newest version, and no check yet today
- **WHEN** an unattended run has decided that its issue leaves a spec
- **THEN** 0.3.0 is installed, the line names both versions and how to go back, and the run goes on to propose

##### Example: what happens to a copy that npm installed

| Installed | npm | The line after `→ spectra update:` | Installed afterwards |
| --- | --- | --- | --- |
| 0.2.1 | names 0.3.0 | `updated from 0.2.1 to 0.3.0`, and how to go back | 0.3.0 |
| 0.3.0, checked earlier that day | names 0.4.0 | `checked today already` | 0.3.0 |
| 0.3.0 | names 0.3.0 | `0.3.0 is up to date` | 0.3.0 |
| 0.9.9 | names 0.10.0 | `updated from 0.9.9 to 0.10.0`, and how to go back | 0.10.0 |
| 0.2.1 | names 1.0.0 | `1.0.0 is out, 0.2.1 stays: it is another major version`, and how to take it | 0.2.1 |
| 0.2.1 | names 0.3.0-beta.1, or does not answer | `failed: npm did not name a released version; 0.2.1 stays` | 0.2.1 |
| 0.2.1 | cannot install 0.3.0 | `failed: 0.3.0 could not be installed; 0.2.1 stays`, and how to see why | 0.2.1 |
| 0.2.1 | installs 0.3.0, which does not print the text of a skill, or prints it and ends with exit code 1 | `failed: 0.3.0 does not run here; 0.2.1 stays`, and how to see why | 0.2.1 |
| 0.2.1 with core 3.1.0 | installs 0.3.0, which has core 4.0.0 | `0.3.0 is out, 0.2.1 stays: it carries another major version of Spectra`, and how to take it | 0.2.1 |
| 0.2.1 | installs 0.3.0, which runs in the folder beside it and not in its place | `failed: 0.3.0 does not run in the place of 0.2.1; 0.2.1 stays`, and how to take it | 0.2.1 |
| 0.2.1 | the same, and the last rename fails | `failed:`, `0.2.1 could not be put back`, and the command that installs it | none; 0.2.1 is kept in the folder beside it |
| 0.3.0-beta.1 | names 0.3.0 | `skipped:`; nothing is written on disk | 0.3.0-beta.1 |
| 0.2.1, and `npm prefix -g` names another folder | names 0.3.0 | `skipped:`; nothing is written on disk | 0.2.1 |
| 0.2.1, and two runs at once | names 0.3.0 | one run updates, the other prints `checked today already` | 0.3.0 |

#### Scenario: An update is cut short

- **GIVEN** `spxa` 0.2.1 in npm's global folder, and a run that is downloading 0.3.0
- **WHEN** that run is stopped, or reaches the time limit of the Bash tool
- **THEN** 0.2.1 is still the command in use, and the preflight asked again answers `ready`

##### Example: what an update that is cut short leaves

| While npm downloads 0.3.0 | The command in use | The preflight | Beside the package |
| --- | --- | --- | --- |
| the run gets SIGTERM | 0.2.1 | `ready` | nothing |
| the run gets SIGKILL | 0.2.1 | `ready` | its folder, which an update two days later or more removes |
| another run of the same machine starts; it prints `checked today already` | 0.2.1 | `ready` | nothing, once 0.3.0 is in place |

#### Scenario: PATH holds a folder of the repository

- **GIVEN** PATH begins with `./node_modules/.bin`, the repository has an `spxa` of its own there, and the one in npm's global folder is out of date
- **WHEN** a run is about to write a spec
- **THEN** nothing is updated, because the run calls the one of the repository

##### Example: which command the entries of PATH lead to

| The first entry of PATH | Leads to | The line after `→ spectra update:` |
| --- | --- | --- |
| `./node_modules/.bin` | the `spxa` of the project | `skipped:`; nothing is installed or written |
| `.`, or an empty one | a file `spectra` of the repository | `skipped:`; that file does not run |
| `./node_modules/.bin`, which is not there | the same file as without it | `updated from` |
| `../prefix/bin`, npm's own folder by a relative path | the same file as without it | `updated from` |

#### Scenario: The desktop app is in use

- **GIVEN** `spectra` on PATH is a link into `Spectra.app`, which Homebrew installed
- **WHEN** a newer release with the same first number is out, Homebrew has it, and the app is closed
- **THEN** Homebrew installs it without a second refresh of its data and without a clean-up of other packages

##### Example: what happens to the desktop app

| The app | Newest release | Homebrew offers | The line after `→ spectra update:` |
| --- | --- | --- | --- |
| 3.0.0 from Homebrew, closed | 3.1.1 | 3.1.1 | `updated from 3.0.0 to 3.1.1 with Homebrew` |
| 3.0.0 from Homebrew, open, or `pgrep` fails | 3.1.1 | 3.1.1 | `3.1.1 is out, 3.0.0 stays: Spectra is open, or it cannot be told` |
| 3.1.1, which it installed itself | 3.1.1 | 3.1.1 | `3.1.1 is up to date`; Homebrew is not called |
| 3.1.0 from Homebrew | 3.1.1 | 3.0.9, nothing, or 4.0.0 | `3.1.1 is out, 3.1.0 stays: Homebrew does not offer a newer one yet` |
| 3.0.0, and Homebrew installed none or another copy | 3.1.1 | 3.1.1 | `3.1.1 is out, 3.0.0 stays: Homebrew did not install this app`, and where to get it |
| 3.0.0 from Homebrew | 4.0.0 | 4.0.0 | `4.0.0 is out, 3.0.0 stays: it is another major version`, and where to get it |
| 3.0.0 from Homebrew | GitHub does not answer | 3.1.1 | `failed: GitHub did not name a released version; 3.0.0 stays`; Homebrew is not called |
| 3.0.0 from Homebrew | 3.1.1 | 3.1.1, and the upgrade fails | `failed: Homebrew did not install 3.1.1; 3.0.0 stays`, and how to see why |
| 3.0.0 from Homebrew | 3.1.1 | 3.1.1, which does not print the text of a skill | `failed: Spectra does not run after the update to 3.1.1`, and the command that repairs it |

#### Scenario: The desktop app is installed and the npm command is used

- **GIVEN** a Mac with `Spectra.app` in `~/Applications` and only `spxa` on PATH
- **WHEN** a run is about to write a spec
- **THEN** it says that the app is installed and not used, gives the command that changes that, and goes on with `spxa`

##### Example: when the hidden desktop app is named

| System | `Spectra.app` in | The command in use | The line |
| --- | --- | --- | --- |
| macOS | `~/Applications` | `spxa` | gives `ln -s` with a directory on PATH to fill in |
| macOS | `~/Applications` | `spxa` of another package manager, or the shim of a version manager | the same, and the other line says `skipped:` |
| macOS | `/Applications` | a link `spectra` of the user's own to `spxa` | gives `ln -sfn` with that link; run as printed, it makes the app the one in use |
| macOS | `/Applications` | a `spectra` of the user's own that is not the npm package | none |
| macOS | nowhere | `spxa` | none |
| macOS | `/Applications` | `spectra` inside the app | none |
| Linux | `/Applications` | `spxa` | none |
| macOS, `IDD_SKIP_SPECTRA_UPDATE=1` | `/Applications` | `spxa` | none |

#### Scenario: The command in use is too old for the wrapper

- **GIVEN** an `spxa` that does not print the text of `propose`, and a newer version that does
- **WHEN** the preflight answers `install-spectra` with a message that begins with `update Spectra:`, and the issue needs a spec
- **THEN** the wrapper updates it, and the preflight run again answers `ready`

##### Example: the preflight after the update

| The newest version | The script prints | The preflight again |
| --- | --- | --- |
| newer, and prints the text of the skills | `updated from` | `ready` |
| the installed one | `is up to date` | `install-spectra`, the message begins with `update Spectra:`; the wrapper stops |
| newer, and does not print it either | `failed:`, the installed version stays | `install-spectra`, as before; the wrapper stops |

#### Scenario: An issue that needs no spec

- **GIVEN** an issue that is declared `no behaviour change`
- **WHEN** `idd-implement` runs on it
- **THEN** Spectra's version is not looked at

##### Example: where the update is called

| Text | Holds |
| --- | --- |
| `references/spec-wrapper.md` step 1 | the call, in one bash block, which works as written in bash and zsh; when it is run and when it is not; that the run goes on without a question; that the preflight is asked again after `failed:` or without a line |
| the same step, the question before the first install | that updates follow, in an unattended run too, and how to turn them off |
| `idd-implement` Step 0.6, `idd-plan` Step 2, `idd-all` Step 3b.0 | one sentence that points to that section, in that step, and no copy of the call; `idd-all` also says to look its table up with the new status |
