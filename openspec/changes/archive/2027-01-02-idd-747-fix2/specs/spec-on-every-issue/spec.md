## MODIFIED Requirements

### Requirement: Spectra is kept up to date at most once a day and never stops a run

When the contract's step 2 decides that an issue leaves a spec, the wrapper SHALL run `scripts/spectra-current.sh` once, before it proposes and before it makes a spec directory, in an attended and in an unattended run: the question before the first install says so, and the README says it for a command that was installed by hand. Whoever agreed to the install before the question said it learns it from the CHANGELOG and from the line the script prints when it updates. The script SHALL be run in the folder of the run, where the run calls Spectra's command too: from another folder a relative entry of PATH leads elsewhere. The wrapper SHALL relay the lines the script prints and SHALL go on without a question. When the line begins with `→ spectra update: failed:`, or the call ends without a line that begins with `→ spectra update:` (the time limit of the Bash tool), it SHALL first run the preflight block again and go by its answer, which is the one it gave before as long as the copy in use works. It SHALL NOT run the script for an issue declared `no behaviour change`, under `third-party` or `declined`, or under a status that stops the run, with one exception: when the preflight answers `install-spectra` with a message that begins with `update Spectra:`, the wrapper SHALL run the script once and the preflight block once more, and SHALL go by that answer. The call is written in the contract alone; `idd-implement`, `idd-plan` and `idd-all` Step 3b.0 point to it. The early preflight of Phase 0 updates nothing and goes on for that message, also when no update will help (requirement "The spec preflight is asked before anything is made" of capability `idd-pr-hitl-modes`).

The copy in use is the first `spectra` on the absolute entries of PATH, or `spxa` when there is none. The script SHALL update that copy only, and only when it is one of two kinds: the npm package `@kaochenlong/spxa` in the folder that `npm prefix -g` names, or the command inside a `Spectra.app`. Any other copy SHALL be left alone. When PATH as it is leads to another file than its absolute entries alone, the rest of the run calls another copy than the script would update: it SHALL print `skipped:` and do nothing else. The script SHALL exit 0 in every case, except 64 for an argument it does not know, and SHALL print exactly one line that begins with `→ spectra update:` and then one of these, which are a closed list: `off`; `skipped:` with the reason; `checked today already`; the version and `is up to date`; `updated from` the old `to` the new version; the new version `is out`, the one that `stays`, and the reason; `failed:` with the version that is in use afterwards, or that it could not be put back, and, when there is one that helps, a command for the person. Text that npm, Homebrew or GitHub printed SHALL NOT be passed on. `IDD_SKIP_SPECTRA_UPDATE=1` SHALL turn off everything in this requirement. `--platform` and `--appdir` replace the detected platform and `/Applications` in the tests; the wrapper SHALL NOT pass them.

At most one check SHALL be made a day, in UTC: the run that can make the empty folder named after the date, in `idd/spectra-check/` below `XDG_CACHE_HOME` or `~/.cache`, makes it, also when the check then fails. Empty folders of earlier days SHALL be removed. Two runs can look at different folders, because midnight passed between them or one has an `XDG_CACHE_HOME` of its own. So an update SHALL work in a folder of its own beside the installed version, and a run that finds one of another run there SHALL print `skipped:` and change nothing; when two start at the same moment, it can be that neither updates. A folder of that kind that is older than two days is of a run that was killed, or that could not put a version back; the next update SHALL remove it. The script itself SHALL write nothing on disk (npm keeps a log of its own calls in its cache folder) before it is known that the copy in use is one the script updates and that its version can be read.

A version SHALL be put in use only when it is three numbers and nothing else, higher than the installed one compared as numbers, and has the same first number. The npm package has a number of its own beside the version of Spectra in it: `spxa --version` prints `spxa 0.2.1 (core 3.1.0)`. When the installed one names a core version, the first number of the core version SHALL be the same too. Apart from its licence, there is no other check of a new version before it runs: as soon as one is out, the next check installs it and starts it with the rights of the session, in an unattended run too. The npm package has no provenance record, so a harmful version published in its name would be taken like any other until somebody notices.

For npm, the script SHALL install the version that `npm view` named and not a tag, SHALL give npm `-g` in every call so that the `.npmrc` of the repository is not read, and SHALL install without the install scripts of the package and with a limit on how long npm waits for an answer. `npm install -g` takes the installed package away before it downloads the next one. So the script SHALL install the new version into the folder beside the installed package, SHALL check there that the command prints the text of `propose`, `apply` and `verify` and ends with exit code 0, and only then SHALL let the two change places by renaming them. Right before that it SHALL read the installed version again, and SHALL change nothing when it is another one by then. While npm works, and when the run is stopped or cut off meanwhile, the installed version stays in its place and works. A new version that does not work in its place SHALL be taken out again and the one before put back, also when the run gets SIGTERM while it is tried there. When a new version cannot be installed or does not run, the command that shows a person why SHALL install it into a new folder and without install scripts, so that it does not replace the version that works.

Installing and using `spxa` accepts its licence, and a new version can come with other terms. Before the new version is run, the script SHALL compare the `LICENSE` files of the new package and of its package for this processor with those of the installed version. When they differ, or only one of the two versions has one, it SHALL delete the new version, keep the installed one, and print that the terms are not the same, where to read them, and the command with which the person takes the new version: IDD accepts no terms for anybody. The terms of the desktop app are not compared.

For the desktop app, the script SHALL ask GitHub for the newest release first, and SHALL call Homebrew to install only when Homebrew's folder links to the very bundle in use, Homebrew's version is higher than the one the app itself names, and no process runs from a `Spectra.app`; when that cannot be told, the app counts as open. In every other case it SHALL only report the newer version. Homebrew replaces the app in its place, so there is no trying the new one beside it: the script SHALL make a copy of the app beside it first, SHALL report the newer version and install nothing when that fails, and SHALL put the copy back when the app is gone afterwards or its command does not print the texts named above, also when the run gets SIGTERM while Homebrew works.

So an update that fails leaves the version before in use, and the preflight that is asked again answers as it did before. These cases are left, in which it can stop the run:

- Between the two renames of an update of `spxa` there is no command: a run that looks for it at that moment does not find it.
- A run that is killed (SIGKILL) at that moment, or while the new version is tried in its place, or while Homebrew works, puts nothing back. The version before is then in the folder beside the installed one. A Homebrew that goes on alone after the run was stopped can replace the app once more.
- The rename that puts the version before back fails. The line says so.

After the copy of the app was put back, Homebrew can count the newer version as installed. It then offers nothing until the version after that, and the line of the following days is `Homebrew does not offer a newer one yet`.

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
| 0.2.1 | cannot install 0.3.0 | `failed: 0.3.0 could not be installed; 0.2.1 stays`, and a command that shows why | 0.2.1, also after that command |
| 0.2.1 | installs 0.3.0, which does not print the text of a skill, or prints it and ends with exit code 1 | `failed: 0.3.0 does not run here; 0.2.1 stays`, and a command that shows why | 0.2.1, also after that command |
| 0.2.1 | installs 0.3.0, whose `LICENSE` is another one or is missing | `0.3.0 is out, 0.2.1 stays: its licence terms are not the same`, where to read them and how to take it; 0.3.0 was not run | 0.2.1 |
| 0.2.1, in a folder that cannot be written to | names 0.3.0 | `0.3.0 is out, 0.2.1 stays: nothing can be written beside it`, and how to take it | 0.2.1 |
| 0.2.1 with core 3.1.0 | installs 0.3.0, which has core 4.0.0 | `0.3.0 is out, 0.2.1 stays: it carries another major version of Spectra`, and how to take it | 0.2.1 |
| 0.2.1 | installs 0.3.0, which runs in the folder beside it and not in its place | `failed: 0.3.0 does not run in the place of 0.2.1; 0.2.1 stays` | 0.2.1 |
| 0.2.1 | the same, and the last rename fails | `failed:`, `0.2.1 could not be put back`, and the command that installs it | none; 0.2.1 is kept in the folder beside it |
| 0.3.0-beta.1 | names 0.3.0 | `skipped:`; nothing is written on disk | 0.3.0-beta.1 |
| 0.2.1, and `npm prefix -g` names another folder | names 0.3.0 | `skipped:`; nothing is written on disk | 0.2.1 |
| 0.2.1, and two runs at once | names 0.3.0 | one run updates, the other prints `checked today already` | 0.3.0 |
| 0.2.1, and a run with another folder for the day starts during the download | names 0.3.0 | the first run updates, the other prints `skipped: another run is updating it` | 0.3.0 |
| 0.2.1, and somebody installs 0.2.5 during the download | names 0.3.0 | `skipped: the installed version is no longer 0.2.1` | 0.2.5 |

#### Scenario: An update is cut short

- **GIVEN** `spxa` 0.2.1 in npm's global folder, and a run that is downloading 0.3.0
- **WHEN** that run is stopped, or reaches the time limit of the Bash tool
- **THEN** 0.2.1 is still the command in use, and the preflight asked again answers `ready`

##### Example: what an update that is cut short leaves

| What happens | The command in use | The preflight | Beside the package |
| --- | --- | --- | --- |
| while npm downloads 0.3.0, the run and npm get SIGTERM | 0.2.1 | `ready` | nothing |
| the same, but npm does not get it and goes on | 0.2.1 | `ready` | nothing, or the folder when npm writes it again; it is then like the next one |
| the same, but the run gets SIGKILL | 0.2.1 | `ready` | its folder: for two days an update prints `skipped:`, and the first one after that removes it |
| while 0.3.0 is tried in the place of 0.2.1, the run gets SIGTERM | 0.2.1 | `ready` | nothing |
| during the download another run of the same machine starts; it prints `checked today already` | 0.2.1 | `ready` | nothing, once 0.3.0 is in place |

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

#### Scenario: The desktop app does not run after its update

- **GIVEN** `Spectra.app` 3.0.0 from Homebrew, closed, and a preflight that answers `ready`
- **WHEN** Homebrew installs 3.1.1, and it does not print the text of the skills
- **THEN** 3.0.0 is back in its place, the preflight asked again answers `ready`, and the run goes on

##### Example: what an update of the desktop app that goes wrong leaves

| What happens | The line after `→ spectra update:` | The app | The preflight | Beside the app |
| --- | --- | --- | --- | --- |
| Homebrew installs 3.1.1, which does not print the text of a skill | `failed: Spectra does not run after the update to 3.1.1; 3.0.0 is back, from a copy` | 3.0.0 | `ready` | nothing |
| Homebrew takes the app away and then fails | the same | 3.0.0 | `ready` | nothing |
| while Homebrew works, the run and Homebrew get SIGTERM | none | 3.0.0 | `ready` | nothing |
| the same with SIGKILL | none | as Homebrew left it | goes by that | the copy of 3.0.0 |
| no copy can be made before | `3.1.1 is out, 3.0.0 stays: no copy of it can be made`, and how to take it; Homebrew installs nothing | 3.0.0 | `ready` | nothing |
| the folder of another run is beside the app | `skipped: another run is updating it`; Homebrew installs nothing | 3.0.0 | `ready` | that folder |
| 3.1.1 does not run, and the copy cannot be put back | `failed: Spectra does not run after the update to 3.1.1, and 3.0.0 could not be put back`, and where the copy is | none | `install-spectra` | the copy of 3.0.0 |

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
| `references/spec-wrapper.md` step 1 | the call, in one bash block, which works as written in bash and zsh, and from another folder than that of the run; when it is run and when it is not, in whole sentences; what is updated and what is only named; that the run goes on without a question; that the preflight is asked again after `failed:` or without a line |
| the same step, the question before the first install | that updates follow, in an unattended run too, and how to turn them off |
| `idd-implement` Step 0.6, `idd-plan` Step 2, `idd-all` Step 3b.0 | one sentence that points to that section, in that step, and no copy of the call; `idd-all` also says to look its table up with the new status |
