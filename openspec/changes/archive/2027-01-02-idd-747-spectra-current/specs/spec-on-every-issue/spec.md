## ADDED Requirements

### Requirement: Spectra is kept up to date at most once a day and never stops a run

When the contract's step 2 decides that an issue leaves a spec, the wrapper SHALL run `scripts/spectra-current.sh` once, before it proposes and before it makes a spec directory, in an attended and in an unattended run: the person agreed when the command was installed. It SHALL relay the lines the script prints and SHALL go on whatever they say, without a question. It SHALL NOT run the script for an issue declared `no behaviour change`, under `third-party` or `declined`, or under a status that stops the run, with one exception: when the preflight answers `install-spectra` with a message that begins with `update Spectra:`, the wrapper SHALL run the script once and the preflight block once more, and SHALL go by that answer. When the call ends without a line that begins with `→ spectra update:` (the time limit of the Bash tool), the wrapper SHALL run the preflight block again and go by its answer. The call is written in the contract alone; `idd-implement`, `idd-plan` and `idd-all` Step 3b.0 point to it. The early preflight of Phase 0 (capability `idd-pr-hitl-modes`) does not update anything.

The copy in use is the first `spectra` on the absolute entries of PATH, or `spxa` when there is none. The script SHALL update that copy only, and only when it is one of two kinds: the npm package `@kaochenlong/spxa` in the folder that `npm prefix -g` names, or the command inside a `Spectra.app`. Any other copy SHALL be left alone. The script SHALL exit 0 in every case, except 64 for an argument it does not know, and SHALL print exactly one line that begins with `→ spectra update:` and then one of these, which are a closed list: `off`; `skipped:` with the reason; `checked today already`; the version and `is up to date`; `updated from` the old `to` the new version; the new version `is out`, the one that `stays`, and the reason; `failed:` with what stays and what a person can run. Text that npm, Homebrew or GitHub printed SHALL NOT be passed on. `IDD_SKIP_SPECTRA_UPDATE=1` SHALL turn off everything in this requirement.

At most one check SHALL be made a day, in UTC: the run that can make the empty folder named after the date, in `idd/spectra-check/` below `XDG_CACHE_HOME` or `~/.cache`, makes it, also when the check then fails. Empty folders of other days SHALL be removed. Nothing SHALL be written on disk before it is known that the copy in use is one the script updates and that its version can be read.

A version SHALL be installed only when it is three numbers and nothing else, higher than the installed one compared as numbers, and has the same first number. For npm, the script SHALL install the version that `npm view` named and not a tag, SHALL give npm `-g` in every call so that the `.npmrc` of the repository is not read, and SHALL afterwards check that the package has that version and that the command prints the text of `propose`, `apply` and `verify`; when it does not, the version before SHALL be installed again. For the desktop app, the script SHALL ask GitHub for the newest release first, and SHALL call Homebrew to install only when Homebrew's folder links to the very bundle in use, Homebrew's version is higher than the one the app itself names, and no process runs from a `Spectra.app`; when that cannot be told, the app counts as open. In every other case it SHALL only report the newer version.

On macOS, when the npm command is the one in use and a `Spectra.app` is in `/Applications` or in `~/Applications`, the script SHALL print one line before the other that begins with `→ spectra desktop app:`, names the folder and gives the command that makes the app the one in use. It SHALL do so on every run and SHALL make or change no link itself. An app in `/Applications` with only `spxa` on PATH does not reach this line: the preflight stops for it (requirement "A missing Spectra command names its cause").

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
| 0.2.1 | installs 0.3.0, which does not print the text of a skill | `failed: 0.3.0 was installed and does not run; 0.2.1 is back` | 0.2.1 |
| 0.2.1 | the same, and 0.2.1 cannot be installed again | `failed:`, `0.2.1 could not be put back`, and the command that does it | 0.3.0 |
| 0.3.0-beta.1 | names 0.3.0 | `skipped:`; nothing is written on disk | 0.3.0-beta.1 |
| 0.2.1, and `npm prefix -g` names another folder | names 0.3.0 | `skipped:`; nothing is written on disk | 0.2.1 |
| 0.2.1, and two runs at once | names 0.3.0 | one run updates, the other prints `checked today already` | 0.3.0 |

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
| macOS | `/Applications` | a link `spectra` of the user's own to `spxa` | gives `ln -sfn` with that link; run as printed, it makes the app the one in use |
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
| newer, and does not print it either | `failed:`, the installed version is back | `install-spectra`, as before; the wrapper stops |

#### Scenario: An issue that needs no spec

- **GIVEN** an issue that is declared `no behaviour change`
- **WHEN** `idd-implement` runs on it
- **THEN** Spectra's version is not looked at

##### Example: where the update is called

| Text | Holds |
| --- | --- |
| `references/spec-wrapper.md` step 1 | the call, in one bash block, which works as written in bash and zsh; when it is run; that the run goes on |
| `idd-implement` Step 0.6, `idd-plan` Step 2, `idd-all` Step 3b.0 | one sentence that points to that section, and no copy of the call |

## MODIFIED Requirements

### Requirement: A repository without Spectra stops and a third-party clone proceeds

Before a wrapper creates any artifact or commit for an implementation, it SHALL run `scripts/spec-change.py preflight --cwd <dir> --can-write <yes|no>`, which prints one JSON line with `status`. Spectra's command is `spectra` (the desktop app) or `spxa` (the npm package `@kaochenlong/spxa`); the preflight SHALL count either one on PATH as Spectra, except as requirement "A missing Spectra command names its cause" states for an installed desktop app. `third-party` (the session account cannot write to the repository): the wrapper SHALL NOT create `openspec/`, SHALL NOT install anything, SHALL implement the issue as it was implemented before this capability, and SHALL declare `**Spec**: third-party clone`. `declined` (requirement "The owner of a repository can decline specs once"): the wrapper SHALL proceed as for `third-party`, with that requirement's declaration. `linked-worktree` (the working tree is a git linked worktree, where Spectra writes into the main working tree): the wrapper SHALL stop before it creates anything, and SHALL print the reason. `install-spectra` (neither command on PATH, or the command found cannot print the text of the skills the wrapper follows, as requirement "Spectra's skills are followed from their own text when the session lacks them" states) and `init-openspec` (no `openspec/` directory): the wrapper SHALL first decide whether the issue needs a spec, as requirement "An issue that needs no spec goes on without Spectra" states; when it does, the wrapper SHALL, under `init-openspec`, make the directory itself as requirement "The run makes the spec directory itself" states, and SHALL, under `install-spectra`, stop before it creates anything and print the reason and how to install Spectra; `install-spectra` stops unless the install step of requirement "An attended run installs spxa after the person agrees once" installs `spxa` and the preflight run again prints `ready`, or, when its message begins with `update Spectra:`, the update of requirement "Spectra is kept up to date at most once a day and never stops a run" ran once and the preflight run again answers otherwise. `error` (the directory is not a git repository, `.spectra.yaml` cannot be read, or it names a spec directory that is absolute, empty, starts with `-` or leaves the repository): the wrapper SHALL stop and report it. The wrapper SHALL also stop when the command prints nothing, prints something that is not one JSON line, prints a status not named here, or prints a status with an exit code that does not belong to it. `ready`: the wrapper proceeds. The command SHALL exit 0 for `ready`, `third-party` and `declined`, 1 for `linked-worktree`, `install-spectra` and `init-openspec`, and 2 for `error`. The wrapper SHALL pass `--can-write yes` only when the account's permission on the repository reads as write, maintain or admin, and `--can-write no` only when it reads as read, triage or none; when the permission cannot be read, the wrapper SHALL stop before it runs the preflight.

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

### Requirement: An attended run installs spxa after the person agrees once

The preflight block of `references/spec-wrapper.md` step 1, and its copy in `idd-all` Step 3b.0, SHALL check the printed status against the exit code (`ready` and `third-party` with 0, `linked-worktree`, `install-spectra` and `init-openspec` with 1, `error` with 2), and SHALL print a line that begins with `✗ spec preflight:`, and no `→ spec preflight:` line, when they do not belong together or the output is not one line holding one JSON object with a string `status`; a single object spread over two lines does not pass. The wrapper SHALL stop on that line. When the status is `install-spectra` with exit 1 and `install` is `npm`, the block SHALL print `→ spectra install: ask` in an attended run and `→ spectra install: not in an unattended run` in an unattended one (as `is_unattended` decides). When the helper that holds `is_unattended` cannot be loaded, or `is_unattended` reports a stale or unreadable marker, the block SHALL print a line that begins with `✗ spectra install:` instead of asking, and the wrapper SHALL stop. Otherwise it SHALL print no `→ spectra install:` line.

On `→ spectra install: ask` the wrapper SHALL ask the person once whether to install Spectra's command with npm, saying that installing accepts Spectra's licence. On no, it SHALL stop with the preflight's message. When the person cannot be asked (a headless run such as `claude -p`, or no way to ask) or does not answer, that SHALL count as no. On yes, it SHALL run the contract's install block in one Bash call, with the command written in the contract and not one taken from the preflight's output: `npm install -g @kaochenlong/spxa@latest`, followed by a line that begins with `✗ spectra install:` and names npm's exit code when npm fails. On that line the wrapper SHALL stop. When npm succeeds, the wrapper SHALL run the preflight block once more and SHALL go on only on `ready` or the stops of the table; on `install-spectra` it SHALL stop and say that npm finished but `spxa` is not on PATH. It SHALL NOT ask a second time. An unattended run and a run with no `→ spectra install:` line SHALL NOT install Spectra's command where there is none; a copy that is installed already is brought up to date as requirement "Spectra is kept up to date at most once a day and never stops a run" states, in an unattended run too. A third-party clone SHALL NOT run npm at all. The install SHALL NOT make a link, write a state file or run the installed command.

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
