## ADDED Requirements

### Requirement: Backups of an edit are kept for seven days

Every run of `/idd-edit`, whatever its mode, SHALL delete at its start the backups in its backup directory whose names carry a time more than 7 days ago. It SHALL delete only regular files of this user whose name is one the helper writes (`comment-<id>-<unix time>.md` or `issue-<N>-body-<unix time>.md`, with an optional counter), and SHALL leave everything else, the correction archive included. A file it cannot delete does not stop the edit. The number of days is fixed and is not a setting.

#### Scenario: An old backup

- **GIVEN** a backup made 8 days ago and one made 6 days ago
- **WHEN** another comment is edited
- **THEN** the first is deleted, the second is kept, and the edit goes on

##### Example: which backups the next edit deletes

| File in the backup directory | Afterwards |
| --- | --- |
| `comment-9-<8 days ago>.md` | deleted |
| `issue-9-body-<8 days ago>.md` | deleted |
| `comment-9-<8 days ago>-2.md` | deleted |
| `comment-9-<6 days ago>.md` | kept |
| `notes-<8 days ago>.md`, `comment-9-<8 days ago>.txt` | kept |
| a symbolic link named `comment-10-<8 days ago>.md` | kept |
