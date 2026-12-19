## ADDED Requirements

### Requirement: An issue without attachments leaves no manifest

`process-attachments.sh download` SHALL write no file and no folder for an issue that has no attachment and no manifest, SHALL say that the issue has no attachments, and SHALL exit 0. When a manifest of the issue is there, it SHALL be brought up to date with an empty `files` list. `check` and `verify` SHALL go on exiting 0 for such an issue without a manifest.

#### Scenario: no attachment

- **WHEN** `idd-diagnose` runs for an issue without attachments in a clean repository
- **THEN** `git status` shows nothing that `download` wrote

##### Example: download for an issue without attachments

| manifest of the issue | exit | afterwards |
| --- | --- | --- |
| none | 0 | no file and no folder |
| lists one file | 0 | its `files` list is empty |
