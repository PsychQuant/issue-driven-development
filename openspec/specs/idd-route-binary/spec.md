# idd-route-binary Specification

## Purpose

`plugins/idd-route` runs a program that is not in this repository: its wrapper downloads the executable from a release of `PsychQuant/idd-route-swift`. This capability says which file the wrapper installs and what it checks first.

## Requirements

### Requirement: The wrapper installs only the recorded executable

`plugins/idd-route/bin/idd-route-wrapper.sh` SHALL download the version that `binaries.idd-route.version` of the plugin's `plugin.json` names (without that object, the top-level `version`), from the address of that release's asset, over HTTPS, and no other release. An HTTP error SHALL count as a failed download, and so SHALL an empty file.

Before the file is made executable, its SHA-256 SHALL be compared with `binaries.idd-route.sha256` of `plugin.json`. When they differ, or the SHA-256 cannot be taken, the wrapper SHALL install nothing, SHALL run nothing, an older executable included, and SHALL exit 1 with the reason. When a SHA-256 is recorded, the installed executable SHALL be compared with it on every run of the wrapper: a file that differs SHALL be treated as one that is missing, so the named version is downloaded again. While `plugin.json` records no SHA-256, the installed executable SHALL NOT be compared, a downloaded file SHALL be installed, and one line on stderr SHALL say that the download was not checked. A value, when there is one, SHALL be 64 lower-case hexadecimal digits.

The version SHALL be recorded in `~/bin/.idd-route.version` only after the file of that version is installed. When the named version cannot be had (no version can be read, the download fails, the file cannot be put in place), an executable that is already installed SHALL be run after a warning, unless a SHA-256 is recorded and it is not that file: then it SHALL NOT be run and the wrapper SHALL exit 1 with the reason. Without an executable, the wrapper SHALL exit 1 and say where to get it by hand.

A wrapper that INT or TERM ends while it downloads SHALL stop the download, SHALL remove its temporary file, and SHALL exit 130 or 143.

#### Scenario: the named version is not installed yet

- **GIVEN** a `plugin.json` that names v0.3.0 and its SHA-256, and no executable in `~/bin`
- **WHEN** the wrapper is run
- **THEN** it downloads the asset of v0.3.0, compares it, installs it, records `0.3.0` and runs it with the given arguments

##### Example: what a download leads to

| `plugin.json` names | the release | in `~/bin` before | result |
| --- | --- | --- | --- |
| v0.3.0 and its SHA-256 | has that file | nothing, or v0.2.0 | installed, `0.3.0` recorded, run |
| v0.3.0 and another SHA-256 | has the file | nothing | exit 1, nothing installed |
| the same | the same | v0.2.0 | exit 1, v0.2.0 stays and is not run |
| v0.3.0 and its SHA-256, and no program that takes one | has that file | nothing | exit 1, nothing installed |
| v0.3.0 without a SHA-256 | has the file | nothing | installed, `0.3.0` recorded, run, and one line that it was not checked |
| v0.3.0 and its SHA-256 | has that file | another file, recorded as `0.3.0` | downloaded again, installed, run |
| v0.4.0 and its SHA-256 | is missing | another file, whatever version is recorded | exit 1, the file stays and is not run |
| the same | the same | the file with that SHA-256 | a warning, that file is run |
| v0.4.0 without a SHA-256 | is missing; a later release exists | nothing | exit 1, nothing installed, no version recorded |
| the same | the same | v0.2.0 | a warning, v0.2.0 is run, `0.2.0` stays recorded |
| a version whose file is empty | has the empty file | nothing | exit 1 |
| no version, or a value that is no version | not asked | nothing | exit 1, nothing downloaded |
