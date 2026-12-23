# swift-executable Specification

## Purpose

One compiled executable, `idd`, carries the plugin's programs that are written in Swift. This capability says how a user's machine gets the executable the installed plugin names, how it is checked, and how it is released.

## Requirements

### Requirement: One record names the executable of a plugin

`plugins/issue-driven-dev/swift/release.txt` SHALL be the only place that says which executable the plugin uses. Each line SHALL hold one name and one value, separated by one space: `version`, `source`, and one line per platform with the SHA-256 of its executable. Before the first executable is released the record SHALL hold only `version` and `source`. After that only the release program SHALL change the record, so a version that is raised in the sources does not reach the record before its files are public. The platforms are a closed list: `macos-universal`, `linux-x86_64`, `linux-arm64`. The version of the executable SHALL be independent of the version of the plugin, and `idd version` SHALL print it.

#### Scenario: The executable says which version it is

- **WHEN** `scripts/idd version` runs with the executable of the record
- **THEN** it prints the version of the record and exits 0

##### Example: the version of the record

- **GIVEN** a record with `version 0.1.0`
- **WHEN** `scripts/idd version` runs
- **THEN** stdout is `0.1.0` and one line feed, and the exit code is 0

---
### Requirement: The launcher runs exactly the named version

`scripts/idd` SHALL look for the executable in this order and run the first one it finds: the absolute path in `IDD_BIN`; when the record holds a SHA-256 for the platform, the released file, in the cache at `idd/bin/<version>/<platform>/idd` or by a download; when the record holds none, or the server cannot be reached, a local build, in the cache at `idd/bin/<version>/<platform>-<source>/idd` or made then. The cache is below `XDG_CACHE_HOME`, or below `~/.cache` when that is not set. A build and a released file SHALL NOT share a path. An executable that was built SHALL be used only when `idd version` of it gives the version of the record. It SHALL NOT run an executable of another version, and SHALL NOT start one it finds on `PATH`. The arguments, stdin, stdout, stderr and the exit code SHALL pass unchanged.

#### Scenario: Two plugins of different versions on one machine

- **GIVEN** two installed plugins whose records name different versions
- **WHEN** each launcher runs
- **THEN** each runs its own version, and neither replaces the file of the other

##### Example: where the launcher finds the executable

| Situation | What runs | Network |
| --- | --- | --- |
| `IDD_BIN` is an absolute path of an executable file | that file | not used |
| `IDD_BIN` is a relative path, or no executable file | nothing, exit 69 | not used |
| the named version is in the cache | the cached file | not used |
| only another version is in the cache | the named version, after a download | used |
| a local build is in the cache, and the record has a SHA-256 for the platform | the released file, after a download | used |
| the same, and the server cannot be reached | the local build in the cache | tried |
| the record has no line for the platform, Swift 6.1 or later is there | a local build of the package | not used |

---
### Requirement: A local build is made only from the sources of the named version

The sources reach the users with `main`, before the executable built from them is released, so an installed plugin can hold sources that are newer than its record. Before a local build the launcher SHALL take the SHA-256 over the package, without git and with the function the release program uses, and compare it with `source` in the record. When the two differ it SHALL NOT build, and SHALL exit 69 with a message that says so, names the network or `curl` when a released file could be had with it, and says that a later update of the plugin corrects it. It SHALL NOT tell the user to install the plugin again. It SHALL NOT take the SHA-256 when the executable is in the cache.

#### Scenario: The version was raised in the sources and is not released yet

- **GIVEN** a plugin whose Swift sources changed after its record was written
- **WHEN** the launcher runs
- **THEN** it uses the released file of the record, and never a build of the newer sources

##### Example: the sources and the record

| Sources | Released file for the platform | Server | Result |
| --- | --- | --- | --- |
| those of the record | none | not used | local build |
| newer | recorded | reached | the released file |
| newer | recorded | not reached | exit 69, the message names the network first |
| newer | none | not used | exit 69 |

---
### Requirement: A download is used only when its SHA-256 is the recorded one

The launcher SHALL write a download to a temporary file in the folder where the executable belongs, compare its SHA-256 with the record, and move it into place in one step. When the two differ it SHALL delete the file, keep nothing in the cache, and exit 69; it SHALL NOT build locally instead and SHALL NOT use another version. When the server cannot be reached and Swift 6.1 or later is there, it SHALL build locally and say so on stderr.

#### Scenario: What arrives is not what was released

- **WHEN** the downloaded bytes do not have the recorded SHA-256
- **THEN** nothing runs, nothing stays in the cache, and the message names both values

##### Example: downloads that fail

| The download | Swift on the machine | Result |
| --- | --- | --- |
| other bytes with HTTP 200 | yes | exit 69, cache empty |
| HTTP 404 | yes | exit 69, cache empty |
| no connection | yes | local build, a note on stderr |
| no connection | no | exit 69, cache empty |

#### Scenario: Two sessions fetch at the same time

- **GIVEN** an empty cache
- **WHEN** two launchers start at the same moment
- **THEN** both run the named version, and the cache holds one whole file

---
### Requirement: Without an executable the launcher stops and says what to do

When no executable can be had, the launcher SHALL exit 69 with nothing on stdout, and say on stderr what it tried, why that did not work, and what the user can do. When a released file could be had with a network or with `curl`, the message SHALL name that before Swift and `IDD_BIN`. Every failure of the launcher itself SHALL end this way, a record it cannot read and a file the system cannot start included, and no program in the executable SHALL exit 69, so that a caller can tell the two apart. It SHALL NOT fall back to a Python program. On macOS it SHALL NOT start `swift` when `xcode-select -p` fails, because that opens an installation dialog. After a signal the launcher SHALL stop what it started, delete its temporary files and exit with 128 and the number of the signal.

#### Scenario: A Mac without the developer tools and without a network

- **WHEN** the launcher runs with an empty cache
- **THEN** it exits 69, starts no `swift`, and names the reason and the next step

##### Example: a platform without an executable and without Swift

- **GIVEN** a machine whose `uname -sm` is `FreeBSD amd64`, without `swift`
- **WHEN** `scripts/idd version` runs
- **THEN** the exit code is 69, stdout is empty, and stderr names the platform and that Swift 6.1 or later is needed

##### Example: files that cannot be started

| The file, with the permission to execute | In `IDD_BIN` | In the cache |
| --- | --- | --- |
| 0 bytes | exit 69, names the file and `IDD_BIN` | exit 69, names the file and says to delete it |
| damaged, or for another platform | the same | the same |
| a script whose interpreter is not there | the same | the same |

---
### Requirement: The package builds without a network and stays small

The package SHALL name every dependency by an exact version or revision. The executables for Linux SHALL be static and SHALL be 20 MB at most. CI SHALL build the package and run its tests on Linux and on macOS, and SHALL start the launcher there with a record made for the sources as they are, so that it passes while the sources are newer than the released executable.

#### Scenario: A dependency without an exact version

- **WHEN** the package description names a dependency by a branch or by a range
- **THEN** the test suite fails and names it

##### Example: how a dependency is named

| Package description | Test |
| --- | --- |
| no dependency | passes |
| `exact: "1.0.3"` | passes |
| `revision: "437611671145d47e6d9679761b8a5987766f4ae5"` | passes |
| `from: "1.0.3"` | fails |
| `branch: "main"` | fails |

---
### Requirement: A release is made from main, tried, and never replaced

The release program SHALL start only from a clean checkout whose commit is the tip of `origin/main` and only when the tag of the version does not exist. It SHALL build the three executables, sign and notarize the one for macOS, and run `idd version` with each of them before anything is uploaded. It SHALL stop before the upload until it is called again with the version the maintainer approved. After the upload it SHALL download each file from its public address, compare the SHA-256, and only then write the record. It SHALL NOT replace a file of an existing release.

#### Scenario: The tag of the version is there already

- **WHEN** the release program is called for a version whose tag exists
- **THEN** it exits 1 before it builds anything

##### Example: what stops a release

| State | Stops before |
| --- | --- |
| a changed file in the checkout | the build |
| the commit is not the tip of `origin/main` | the build |
| the tag exists | the build |
| one executable prints another version | the upload |
| no approval | the upload |
| a file downloaded from its public address differs | the record is written |

---
### Requirement: A changed package without a new executable is noticed

The `source` line of the record SHALL be the SHA-256 over the tracked files of the package, the record itself left out. One function SHALL take it for the release program and for the launcher; it finds the files without git, so no tracked file of the package has a name that begins with a dot. The release check of the plugin SHALL compare it with the files and SHALL fail when they differ, and when the record names no executable for a platform of the list.

#### Scenario: The package changed after the last executable

- **GIVEN** a Swift file that changed after the record was written
- **WHEN** the release check runs
- **THEN** it exits 1 and says that a new executable has to be released first

##### Example: what the check says

| Since the record was written | Exit code |
| --- | --- |
| nothing changed | 0 |
| a file of the package changed | 1 |
| only files outside the package changed | 0 |
| no executable was released yet | 1 |
