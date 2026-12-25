## MODIFIED Requirements

### Requirement: Restore SHALL return a target to its archived version without displaying the content

`idd-edit-helper.py restore <backup-id> --repo <owner/repo>` SHALL validate the backup id against the pattern `^(comment-[0-9]+|issue-[0-9]+-body)-[0-9]{8}T[0-9]{6}Z(-[0-9]+)?$`, refuse any other value with exit 2, derive the target from the id, and PATCH the target with the archived text passed on stdin. On success it SHALL print only the target URL and the number of bytes restored. The restore SHALL replace the whole target, and the skill SHALL ask for confirmation stating that changes made after the correction will be lost. `restore --target comment:<id>|issue:<N> --repo <owner/repo>` SHALL only look up: it SHALL list the archive entries this clone holds for that target whose sidecar names that repository, oldest first, in the order they were written (time, then the `-N` a same-second write got), print each id as a `BACKUP_ID=` line, say on stderr whether the target still carries that correction's marker, and write nothing; it SHALL refuse with exit 2, as `restore <backup-id>` does, when the archive path has a symlinked component or the repository tracks archive entries, and SHALL skip an entry whose file or sidecar is not a regular file; the archive is the source, because a `--replace` or a restore removes a marker from GitHub while the archived text stays restorable (exit 0; exit 2 when none remains, 1 when the target cannot be read, 7 outside the git work tree). The skill SHALL show those ids to the user and pass the one the user confirms to `restore <backup-id>`, even when only one remains, because which markers remain is GitHub text others can edit. The skill SHALL never copy a value from a marker into a command; it passes only the target, the repository and an id the helper printed after checking it.

In a Claude Code cloud session nobody attends, `restore <backup-id>` SHALL send nothing and exit 4, with or without a hold: no person agreed to the loss of what was written since. In one that is attended it SHALL ask the hold of the session and the privacy line before it sends (requirement "A comment or an edit of a cloud session leaves as the person saw it" of `cloud-session-runtime`, #958). When they hold the text back it SHALL send nothing and exit 4, print `SHOWN=<digest>` when a person can release it with `--shown <digest>` after they read that version on GitHub, and print no line of the archived text. A lookup that finds no entry there SHALL say that an archive made in another container is gone with it. Outside a cloud session nothing of this SHALL be asked.

#### Scenario: Path traversal refused

- **WHEN** the helper is called as `restore ../../etc/passwd --repo owner/repo`
- **THEN** it SHALL exit 2 without reading any file

#### Scenario: Successful restore output

- **WHEN** a valid backup id is restored
- **THEN** stdout SHALL contain the target URL and a byte count, and SHALL NOT contain any line of the archived text

#### Scenario: Restore by target looks up only

- **WHEN** a comment corrected once is given as `restore --target comment:5 --repo owner/repo`
- **THEN** the helper SHALL print that correction's id as a `BACKUP_ID=` line, exit 0 and leave the comment unchanged, and the comment SHALL be restored only by a later `restore <that id> --repo owner/repo`

#### Scenario: Restore in a cloud session that holds its posts

- **WHEN** a valid backup id is restored in a cloud session with a `security` hold
- **THEN** the helper SHALL exit 4, send nothing, and print no line of the archived text

#### Scenario: Restore in a cloud session nobody attends

- **WHEN** a valid backup id is restored in a cloud session nobody attends and without a hold
- **THEN** the helper SHALL exit 4 and send nothing, and the target SHALL keep the text it has
