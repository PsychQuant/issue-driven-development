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

A plugin that was installed from a checkout has the sources of `main`, before the executable built from them is released, so an installed plugin can hold sources that are newer than its record. Before a local build the launcher SHALL take the SHA-256 over the package, without git and with the function the release program uses, and compare it with `source` in the record. When the two differ it SHALL NOT build, and SHALL exit 69 with a message that says so, names the network or `curl` when a released file could be had with it, and says that a later update of the plugin corrects it. It SHALL NOT tell the user to install the plugin again. It SHALL NOT take the SHA-256 when the executable is in the cache.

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

---
### Requirement: idd spec-change does what spec-change.py does

`idd spec-change` SHALL have every subcommand of `scripts/spec-change.py` and SHALL give the same stdout, stderr and exit code and leave the same files for the same input, as the Python program does under Python 3.12. This includes input that is not UTF-8 and the text of the messages. The differences SHALL be only these:

- An error that the Python program does not catch ends it with a traceback. The Swift program SHALL print one line, `spec-change <subcommand>: <the last line of that traceback>`, and SHALL exit 1 as well.
- git, gh and Spectra read an empty stdin; the Python program hands over its own.
- JSON may be nested 4,998 deep, where the limit of Python depends on its version. JSON that is nested deeper gives the same error.
- At the limit of a command, what that command started is ended with it; Python ends only the command itself.
- When stdout is closed or nobody reads it, the exit code is 120 and stderr is empty. Python exits 0 when it is closed, and 120 with a message on stderr when nobody reads it.
- The output is always UTF-8. Python writes in the encoding of the locale and fails for a character that it does not have; for half of a surrogate pair the two can also differ when the locale does not exist or `PYTHONUTF8` is set.
- A SIGINT ends both programs by that signal, after what was to be put back is put back. Python prints a traceback on stderr then, the Swift program nothing.
- A pattern that needs more than 10,000,000 steps ends the Swift program with exit code 1 and a line on stderr that names the limit; Python goes on. In what the program reads that takes about ten million blanks at the end of one line, or about five million characters behind one `<!-- @trace` without an end.

#### Scenario: A subcommand is called with the same input

- **WHEN** a caller runs `idd spec-change` and `spec-change.py` with the same arguments in the same folder
- **THEN** both give the same stdout, stderr, exit code and files

##### Example: an error that no part of the program expects

- **GIVEN** a `gh` that prints the byte 0xFF as the name of the account
- **WHEN** `ic --comments c.json --authors writers-or-operator` asks for it
- **THEN** the exit code is 1, stdout is empty, and stderr of the Swift program is the line `spec-change ic: UnicodeDecodeError: 'utf-8' codec can't decode byte 0xff in position 0: invalid start byte`

##### Example: a line with thousands of blanks

- **GIVEN** a tasks.md with the item `- [ ] a`, 6,000 blanks and `x`
- **WHEN** `tasks` reads it
- **THEN** both programs answer ok with that item

##### Example: files that the caller closed

- **GIVEN** a change whose `.openspec.yaml` holds an address
- **WHEN** `scrub-authors` is started with stdin and stdout closed
- **THEN** the address is removed, as with the Python program

##### Example: nobody can read the answer

- **WHEN** `scrub-authors` is started with stdout closed, or with a stdout whose reader has ended
- **THEN** the Swift program exits 120 with an empty stderr

##### Example: a locale that is not UTF-8

- **GIVEN** the locale `en_US.ISO8859-1`
- **WHEN** `ic` prints a comment that holds U+4E2D
- **THEN** the Swift program prints it in UTF-8 and exits 0

##### Example: a folder that can be listed and not entered

- **GIVEN** a folder of mode 0644 under `openspec/changes/` that holds another folder
- **WHEN** `scrub-authors` runs
- **THEN** it exits 2, names the inner folder and changes no file

#### Scenario: The user stops it

- **WHEN** a SIGINT comes while it runs another program
- **THEN** that program is ended, what was to be put back is put back, and `idd` ends by the signal

##### Example: Ctrl-C while spectra init runs

- **GIVEN** a `.claude/settings.json` that `spectra init` has changed, and `spectra init` still running
- **WHEN** `init` gets a SIGINT, alone or with its process group
- **THEN** the file has its old content, nothing is committed, Spectra has ended, and `init` has ended by SIGINT


<!-- @trace
source: idd-744-spec-change-swift
updated: 2026-12-24
code:
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/DeltaCheck.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONValue.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Git.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Pipes.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-library.json
  - plugins/issue-driven-dev/scripts/lib/version-under-test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONReader.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/PythonLibraryTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ScrubAuthors.swift
  - plugins/issue-driven-dev/swift/Package.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrMethods.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpectraCommand.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/GitTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Bootstrap.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/MarkerSearchTests.swift
  - plugins/issue-driven-dev/CHANGELOG.md
  - .github/workflows/tests.yml
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Changes.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Paths.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Configuration.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Processes.swift
  - plugins/issue-driven-dev/swift/Sources/idd/Version.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Comments.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markers.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrCoding.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/ShellQuote.swift
  - plugins/issue-driven-dev/swift/Sources/idd/main.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrPattern.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONWriter.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_library.py
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/CommentAuthor.swift
  - plugins/issue-driven-dev/scripts/run-all-tests.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpecDirectory.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Declared.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Failures.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Subprocess.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrRepr.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpecChange.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Bytes.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/PatternTests.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/CommandTests.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/FilesTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveRef.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Submodules.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Program.swift
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Files.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/Str.swift
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-binary-release/test.sh
  - plugins/issue-driven-dev/scripts/tests/linked-worktree-guidance/test.sh
  - plugins/issue-driven-dev/scripts/tests/version-under-test/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/timeout
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh
  - plugins/issue-driven-dev/scripts/tests/comment-author-rule/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-answers/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-close-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-archive-local/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-grep-records/test.sh
  - plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-all-tests-self/test.sh
-->


<!-- @trace
source: idd-912-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/spec-wrapper.md
  - plugins/issue-driven-dev/scripts/spec-change.py
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/random_specs.py
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
-->

---
### Requirement: What the programs need from Python's library gives the same results

The target `IDDSystem` and the type `Str` SHALL give the results of Python's `str`, `json`, `shlex.quote` and `posixpath` for every row of the table `Tests/fixtures/python-library.json`. A program that runs each row through Python SHALL make the table, and the suite `idd-binary-release` SHALL make it again and fail when it differs from the tracked one.

#### Scenario: Text that Swift and Python treat in other ways

- **WHEN** a program splits, compares, quotes or writes a text
- **THEN** the result is the one of Python

##### Example: text, JSON and paths as in Python

| Call | Input | Result |
| --- | --- | --- |
| `splitlines()` | `a`, U+001C, `b`, U+000D, U+000A, `c` | `a`, `b`, `c` |
| `json.dumps` | U+1F600 | `"\ud83d\ude00"` |
| `json.loads` | `{"a"` | the error `Expecting ':' delimiter: line 1 column 5 (char 4)` |
| `posixpath.normpath` | `//a/..` | `//` |


<!-- @trace
source: idd-744-spec-change-swift
updated: 2026-12-24
code:
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/DeltaCheck.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONValue.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Git.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Pipes.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-library.json
  - plugins/issue-driven-dev/scripts/lib/version-under-test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONReader.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/PythonLibraryTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ScrubAuthors.swift
  - plugins/issue-driven-dev/swift/Package.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrMethods.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpectraCommand.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/GitTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Bootstrap.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/MarkerSearchTests.swift
  - plugins/issue-driven-dev/CHANGELOG.md
  - .github/workflows/tests.yml
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Changes.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Paths.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Configuration.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Processes.swift
  - plugins/issue-driven-dev/swift/Sources/idd/Version.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Comments.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markers.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrCoding.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/ShellQuote.swift
  - plugins/issue-driven-dev/swift/Sources/idd/main.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrPattern.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONWriter.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_library.py
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/CommentAuthor.swift
  - plugins/issue-driven-dev/scripts/run-all-tests.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpecDirectory.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Declared.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Failures.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Subprocess.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrRepr.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpecChange.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Bytes.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/PatternTests.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/CommandTests.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/FilesTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveRef.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Submodules.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Program.swift
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Files.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/Str.swift
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-binary-release/test.sh
  - plugins/issue-driven-dev/scripts/tests/linked-worktree-guidance/test.sh
  - plugins/issue-driven-dev/scripts/tests/version-under-test/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/timeout
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh
  - plugins/issue-driven-dev/scripts/tests/comment-author-rule/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-answers/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-close-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-archive-local/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-grep-records/test.sh
  - plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-all-tests-self/test.sh
-->

---
### Requirement: Another program is run to its end or to its limit

When the package runs another program, it SHALL read stdout and stderr while it writes the input, so that no amount of output or input can stop both. A program that gets no input SHALL read an empty stdin. At the limit the package SHALL end the program and the programs it started that can still be found through their parents, and SHALL report the limit as an error.

#### Scenario: A program that is run by a helper

- **WHEN** a helper runs git, gh or Spectra
- **THEN** it gets the whole output, or an error at the limit

##### Example: more output than a pipe holds

- **GIVEN** a program that copies 1 MiB of stdin to stdout, then writes 1 MiB to stderr and 1 MiB to stdout
- **WHEN** it is run with 1 MiB of input
- **THEN** it ends with exit code 0, with 2 MiB of stdout and 1 MiB of stderr

##### Example: the stdin of a program that is started

- **GIVEN** the program `cat`, and no input for it
- **WHEN** it is run
- **THEN** it ends at once with an empty stdout, whatever the stdin of `idd` is

##### Example: the end at the limit

- **GIVEN** a program that starts two others and waits, each of which sleeps for 300 seconds
- **WHEN** it is run with a limit of 2 seconds
- **THEN** the caller receives an error that says `timed out after 2 seconds`, and the other programs have ended


<!-- @trace
source: idd-744-spec-change-swift
updated: 2026-12-24
code:
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/DeltaCheck.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONValue.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Git.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Pipes.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-library.json
  - plugins/issue-driven-dev/scripts/lib/version-under-test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONReader.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/PythonLibraryTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ScrubAuthors.swift
  - plugins/issue-driven-dev/swift/Package.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrMethods.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpectraCommand.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/GitTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Bootstrap.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/MarkerSearchTests.swift
  - plugins/issue-driven-dev/CHANGELOG.md
  - .github/workflows/tests.yml
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Changes.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Paths.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Configuration.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Processes.swift
  - plugins/issue-driven-dev/swift/Sources/idd/Version.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Comments.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markers.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrCoding.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/ShellQuote.swift
  - plugins/issue-driven-dev/swift/Sources/idd/main.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrPattern.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONWriter.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_library.py
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/CommentAuthor.swift
  - plugins/issue-driven-dev/scripts/run-all-tests.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpecDirectory.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Declared.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Failures.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Subprocess.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrRepr.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpecChange.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Bytes.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/PatternTests.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/CommandTests.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/FilesTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveRef.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Submodules.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Program.swift
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Files.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/Str.swift
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-binary-release/test.sh
  - plugins/issue-driven-dev/scripts/tests/linked-worktree-guidance/test.sh
  - plugins/issue-driven-dev/scripts/tests/version-under-test/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/timeout
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh
  - plugins/issue-driven-dev/scripts/tests/comment-author-rule/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-answers/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-close-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-archive-local/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-grep-records/test.sh
  - plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-all-tests-self/test.sh
-->

---
### Requirement: A file is replaced in one step

When the package replaces a file, it SHALL write the new content to a temporary file in the same folder and rename it, so that a reader sees the old content or the new one. The file SHALL have the permissions the caller names. When it cannot be replaced, the temporary file SHALL be removed.

#### Scenario: A file is written again

- **WHEN** a helper replaces a file
- **THEN** no other file is left in its folder

##### Example: a file is replaced in one step

- **GIVEN** the file `a b.yaml` with the content `old`
- **WHEN** it is replaced with the bytes 0xFF and 0x0A and the permissions 0640
- **THEN** it holds those two bytes, has the permissions 0640, and is the only file in the folder

<!-- @trace
source: idd-744-spec-change-swift
updated: 2026-12-24
code:
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/DeltaCheck.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONValue.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Delta.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Git.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Pipes.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/python-library.json
  - plugins/issue-driven-dev/scripts/lib/version-under-test.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONReader.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/PythonLibraryTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ScrubAuthors.swift
  - plugins/issue-driven-dev/swift/Package.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrMethods.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Requirements.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpectraCommand.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/GitTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Bootstrap.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/MarkerSearchTests.swift
  - plugins/issue-driven-dev/CHANGELOG.md
  - .github/workflows/tests.yml
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Changes.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Paths.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Configuration.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Processes.swift
  - plugins/issue-driven-dev/swift/Sources/idd/Version.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Comments.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markers.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrCoding.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/ShellQuote.swift
  - plugins/issue-driven-dev/swift/Sources/idd/main.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrPattern.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONWriter.swift
  - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_library.py
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/CommentAuthor.swift
  - plugins/issue-driven-dev/scripts/run-all-tests.sh
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpecDirectory.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Declared.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Markdown.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Failures.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Subprocess.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/StrRepr.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Links.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpecChange.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Bytes.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/PatternTests.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/CommandTests.swift
  - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/FilesTests.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveRef.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Submodules.swift
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Program.swift
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/swift/Sources/IDDSystem/Files.swift
  - plugins/issue-driven-dev/swift/Sources/IDDText/Str.swift
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-binary-release/test.sh
  - plugins/issue-driven-dev/scripts/tests/linked-worktree-guidance/test.sh
  - plugins/issue-driven-dev/scripts/tests/version-under-test/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/timeout
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh
  - plugins/issue-driven-dev/scripts/tests/comment-author-rule/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-answers/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-close-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-archive-local/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-grep-records/test.sh
  - plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-change-parity/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-all-tests-self/test.sh
-->