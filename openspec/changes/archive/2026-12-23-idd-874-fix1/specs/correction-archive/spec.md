## MODIFIED Requirements

### Requirement: Archive entries SHALL be written once under a fixed local path

The `idd-edit-helper.py archive <comment|issue> <id> --from-file <path>` subcommand SHALL write the full prior text of the target (the whole comment, or the whole issue body for a section correction) — for `--correct`, the copy `correct-prepare` fetched and `correct-apply` confirmed unchanged by fetching it again, written by `correct-apply` in-process — byte-for-byte to `<main-worktree>/.claude/.idd/archive/edits/<backup-id>.md`, where the main worktree is the answer of `scripts/lib/mainworktree.py` (requirement "The main working tree of a repository is found or the helper stops", capability `idd-worktree-isolation`), so that an archive written from a linked worktree survives `git worktree remove`, in a submodule too, together with a sidecar `<backup-id>.repo` holding the `owner/repo` the target belongs to. `--from-file` SHALL pass the same sensitive-path gate as `--body-file`. When the main worktree cannot be told, `archive` SHALL exit 7 with the reason and SHALL write nothing, and `--correct` SHALL change nothing (`REASON=archive`); it SHALL NOT keep the entry in the linked worktree, because the entry is the only copy of the replaced text and `git worktree remove` would delete it. Known limit: a submodule that is checked out inside a linked worktree of its superproject has a git directory of its own there, so that checkout is its main worktree and the entry is written in it. `git worktree remove` refuses to remove such a superproject worktree, and with `--force` it deletes the entries with it, without a word; the helper does not detect this. The backup id SHALL be `comment-<comment-id>-<UTC timestamp>` or `issue-<N>-body-<UTC timestamp>`, with the timestamp in `YYYYMMDDTHHMMSSZ` form. The file SHALL be created exclusively; when the name already exists the helper SHALL append `-2`, `-3`, and so on, and SHALL NOT overwrite or modify any existing archive file. The subcommand SHALL print only the backup id on stdout and SHALL NOT print archived content on stdout or stderr.

#### Scenario: Comment archived with a unique id

- **WHEN** the helper archives comment 5805214375 at 2026-10-09T10:00:00Z
- **THEN** it SHALL create `.claude/.idd/archive/edits/comment-5805214375-20261009T100000Z.md` and print `comment-5805214375-20261009T100000Z`

#### Scenario: Same-second collision

- **WHEN** an archive file with that id already exists and the helper archives the same comment within the same second
- **THEN** the helper SHALL create `comment-5805214375-20261009T100000Z-2.md` and the existing file SHALL be byte-identical to before

#### Scenario: A correction made in a linked worktree of a submodule

- **GIVEN** a repository with a submodule `sub`, whose git directory is `.git/modules/sub`, and a linked worktree of `sub`
- **WHEN** `archive` runs in the linked worktree, which is then removed with `git worktree remove`
- **THEN** the entry is in `sub/.claude/.idd/archive/edits/` and is still there

##### Example: where an entry is written

| `archive` runs in | Exit | The entry is in |
| --- | --- | --- |
| a submodule checkout `sub` | 0 | `sub` |
| a linked worktree of `sub` | 0 | `sub` |
| the main working tree of a repository with a separate git directory | 0 | that working tree |
| a linked worktree of that repository | 7 | nowhere |
| a linked worktree of a bare repository | 7 | nowhere |
| a submodule checkout inside a linked worktree of the superproject | 0 | that submodule checkout (the known limit) |

### Requirement: Restore SHALL find entries an earlier version kept in a linked worktree

Before #875 the helper kept entries in the linked worktree itself when the common git directory was not named `.git`. `restore <backup-id>` and `restore --target` SHALL therefore look in the main worktree and in every linked worktree that `git worktree list` names and that has an archive directory of its own, from whichever of them they are called, and SHALL work when the main worktree cannot be told. They SHALL write no entry there and move none.

Every entry SHALL pass the checks of the requirement "Restore SHALL refuse entries it did not write", wherever it is, and one judgement SHALL serve both commands: `restore --target` offers an id only when `restore <backup-id>` finds an entry of it that passes. A linked worktree whose archive directory fails the checks (a symbolic link, a tracked archive path), and an entry in a linked worktree that fails them (not a regular file, a sidecar that names another repository), SHALL be left out and SHALL NOT keep the entries of the other places from being restored. When the entry in the main worktree fails them, or no entry passes, the restore SHALL exit 2 and name the folder; an entry of a linked worktree SHALL NOT stand in for a bad one of the main worktree. When one backup id is in more than one place with the same text it is one version; with different texts `restore <backup-id>` SHALL exit 2, name the places and send nothing. When nothing is found and the main worktree cannot be told, the message SHALL say that only the linked worktrees were searched.

#### Scenario: Entries an earlier version wrote in a linked worktree

- **GIVEN** an entry in the archive directory of a linked worktree of a submodule
- **WHEN** `restore --target` and then `restore <backup-id>` run in the submodule's own working tree
- **THEN** the id is printed once and the archived text is sent

##### Example: where restore looks

| The entry is in | `restore <backup-id>` | `restore --target` |
| --- | --- | --- |
| a linked worktree, asked from there or from the main worktree | restored | offered |
| a linked worktree of a bare repository, asked from there | restored | offered |
| the main worktree and a linked worktree, the same text | restored | offered once |
| the main worktree and a linked worktree, different texts | exit 2, nothing sent | offered once |
| a linked worktree whose archive directory is a symbolic link | exit 2, nothing read | exit 2 |
| the main worktree, and a linked worktree whose branch tracks a file of that name | the main one is restored | offered once |
| the main worktree, and a linked worktree whose entry names another repository or is a symbolic link | the main one is restored, the other one is named | offered once |
| the main worktree with a sidecar of another repository, and a good one in a linked worktree | exit 2, the folder is named | not offered |
| two linked worktrees, one of them bad | the good one is restored | offered once |
