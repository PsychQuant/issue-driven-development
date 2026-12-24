## ADDED Requirements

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
