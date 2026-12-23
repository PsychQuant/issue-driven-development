# port-parity Specification

## Purpose

A program that moves from Python or bash to Swift has to behave as before. This capability says how the Swift programs read text the way the Python ones do, and what is compared before an old program is deleted.

## Requirements

### Requirement: Text is read the way the Python programs read it

The package SHALL have one text layer that splits lines, compares strings and matches patterns with the results of Python. Lines SHALL be split at U+000A only. Two strings SHALL be equal only when their Unicode scalars are the same. The other targets of the package SHALL use this layer for text that comes from outside the program and SHALL NOT use the `Regex` of Swift; a test SHALL search the sources for it, and for the ways of Swift to split lines.

#### Scenario: Text with carriage returns and combining marks

- **WHEN** the text layer reads text from GitHub that was edited in a browser
- **THEN** it finds the same lines and the same equalities as Python

##### Example: lines and equality

| Input | Result |
| --- | --- |
| split `a\r\nb` | `a\r` and `b` |
| split `a\n` | `a` and an empty string |
| `é` (U+00E9) equals `e` with U+0301 | no |

---
### Requirement: A pattern gives the matches Python gives

A pattern SHALL give the same matches as `re` of Python 3.12, in the same places, for every row of the table `Tests/fixtures/python-text.json`. The table SHALL be made by a program that runs each row through `re`, and CI SHALL make it again and fail when it differs from the tracked one. When a helper moves to Swift, each pattern it uses SHALL be a row of the table. A pattern in a form the text layer does not have, or for which the engine is known to give other matches than Python, SHALL be an error, not a pattern with another meaning. The one known difference is characters that Unicode got after version 15.0, which Python 3.12 does not have: for the text layer they can be letters and digits.

#### Scenario: Patterns where other engines differ

- **WHEN** a pattern uses an end anchor, a word class, a lookbehind or ignores letter case
- **THEN** its matches are those of `re`

##### Example: patterns and their matches

| Pattern | Text | Matches |
| --- | --- | --- |
| `c$` | `abc\n` | 1 |
| `c$` | `abc\n\n` | 0 |
| `(?m)^b` | `a\r\nb` | 1 |
| `(?m)^b` | `a\rb` | 0 |
| `a.` | `a`, U+2028, `a`, U+000D | 2 |
| `(?i)s` | U+017F, `s`, `S` | 3 |
| `\w` | `中é_`, U+0663, `ª²①`, U+0301 | 7 |
| `(?<!x)y` | `xy y` | 1 |

##### Example: patterns that are an error

| Pattern | Why |
| --- | --- |
| `(?<=a\|ab)c` | a look-behind of more than one length; an error in Python as well |
| `(a)(?<=\1)` | a reference in a look-behind |
| `(?:()\|b\1)+` | an item that can match nothing, repeated more than once |
| `(?:a+){2}+` | a `+` behind the quantifier of more than one character or class |
| `(a){0}` | an item repeated zero times |
| `(?i)(s)\1` | a reference where letter case is ignored |

---
### Requirement: A pattern that cannot be decided is an error

When the engine reports an error or reaches its limit, the text layer SHALL throw an error. It SHALL NOT answer that there is no match.

#### Scenario: A pattern that backtracks without end

- **WHEN** a match passes the limit of the engine
- **THEN** the caller receives an error

##### Example: the limit

- **GIVEN** the pattern `(a+)+$` and a text of 40 times `a` and one `b`, with a match limit of 1000
- **WHEN** the text layer matches it
- **THEN** it throws an error that names the limit

---
### Requirement: The old and the new program are compared on the same cases

`scripts/port-parity.sh` SHALL run two commands on every case of a folder, each in a fresh copy of the files of the case, with the same arguments and the same stdin. It SHALL compare stdout, stderr, the exit code, and the files that are left with their content and mode. A file or folder that is left without the permission to read SHALL be made readable in the temporary copy, after its mode was noted. It SHALL exit 0 when every case is the same, 1 when a case differs, naming the case and what differs, and 2 when it could not compare, which includes a folder without a case and a file that stays unreadable. A helper SHALL be deleted only after this comparison and the suites of the helper passed.

#### Scenario: Two programs that differ in one thing

- **WHEN** the two commands differ on a case
- **THEN** the exit code is 1 and the output names the case and the kind of difference

##### Example: what the comparison finds

| The new command | Exit code | Named |
| --- | --- | --- |
| does the same | 0 | nothing |
| prints another line | 1 | stdout |
| prints another warning | 1 | stderr |
| ends with another code | 1 | exit code |
| leaves a file with another mode | 1 | files |
| leaves other bytes in a folder of mode 0000 | 1 | files |
| leaves the same file of mode 0000 | 0 | nothing |
| leaves a file that cannot be made readable | 2 | the file |
| no case in the folder | 2 | no cases |

---
### Requirement: The suites of a moved program run for both versions

Until the old version of a program is deleted, the suites that run it SHALL be able to run the new one with the same assertions. The environment variable `IDD_TEST_BIN` SHALL name the executable `idd` by its absolute path; without it a suite SHALL run the old version. A value that is no such executable SHALL stop the suite. With the variable, `scripts/run-all-tests.sh` SHALL run only the suites that can run the new version, and CI SHALL run them so on every pull request. A check that has to load the old program as a module SHALL be a test of the Swift package instead, and the suite SHALL print a `SKIP` line that names its file.

#### Scenario: A suite is run with an executable

- **WHEN** `IDD_TEST_BIN` names an executable `idd`
- **THEN** the suite runs its subcommand wherever it would run the old program, in the blocks of a skill as well

##### Example: the version a suite runs

| `IDD_TEST_BIN` | What the suite runs as `scripts/spec-change.py declared` |
| --- | --- |
| not set | `scripts/spec-change.py` of the plugin |
| the absolute path of an `idd` | `idd spec-change declared` |
| `idd`, a relative path | nothing; the suite stops |
| a file that does not exist | nothing; the suite stops |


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
### Requirement: Every subcommand of a moved program is compared

A program that moved SHALL have a suite that runs `scripts/port-parity.sh` on cases for each of its subcommands, for calls with wrong options, and for input that is not UTF-8. The cases SHALL be made by a program with fixed names and dates, so that two runs on one version are the same.

#### Scenario: The cases are run

- **WHEN** the suite runs with `IDD_TEST_BIN`
- **THEN** it compares the old version with the new one; without the variable it compares the old one with itself

##### Example: spec-change in both versions

- **GIVEN** cases for the 14 subcommands of `spec-change`
- **WHEN** both versions run them
- **THEN** `port-parity.sh` exits 0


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
### Requirement: Every pattern of a moved program is in the table

A test SHALL read the patterns out of the source of a moved program and fail when one of them is not a row of `Tests/fixtures/python-text.json`.

#### Scenario: A pattern is added to a program

- **WHEN** a pattern stands in `Sources/IDDSpecChange/Patterns.swift`
- **THEN** the table holds it, and its matches are those of Python

##### Example: a pattern that is in no row

- **GIVEN** a pattern in `Patterns.swift` that no row of the table has
- **WHEN** the tests of the package run
- **THEN** a test fails and names the pattern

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