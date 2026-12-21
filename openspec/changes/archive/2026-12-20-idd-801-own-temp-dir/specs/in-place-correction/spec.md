## ADDED Requirements

### Requirement: A body file in the user's own temporary directory is read whatever TMPDIR is

The `--body-file` path check of `/idd-edit` SHALL accept a file below one of two directories even where they lie under `/var`: the temporary directory of the helper's own process, and, on macOS, the one the system gives the account (`getconf DARWIN_USER_TEMP_DIR`). This is a closed list. The directory itself, and a directory that is `/` or one of the refused system prefixes, SHALL NOT count. Every other path under `/var`, `/etc` and the credential directories SHALL be refused as before, with exit 5. A refusal as a system path SHALL name the temporary directories that are accepted.

#### Scenario: The file was written in another environment

- **GIVEN** a body file in the macOS temporary directory of the account
- **WHEN** the helper runs with `TMPDIR=/tmp`
- **THEN** the file is read

##### Example: where a body file may be

| Path, with `TMPDIR=/tmp` | Exit |
| --- | --- |
| a file in `DARWIN_USER_TEMP_DIR` (macOS only) | 0 |
| the cache directory beside it (`…/C/…`, macOS only) | 5 |
| `/etc/hosts` | 5 |
| `/var/log/…` | 5, and the message names the directories that are accepted |
