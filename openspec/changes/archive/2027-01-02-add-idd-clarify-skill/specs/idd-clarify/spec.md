## ADDED Requirements

### Requirement: /idd-clarify works on an existing issue only

`/idd-clarify` SHALL work on the body of an issue that exists, whether it is open or not, and SHALL make no issue. When the body cannot be read, because the issue does not exist or GitHub does not answer, the skill SHALL stop with a message that names the issue and the repository, and SHALL write nothing. A failed read SHALL NOT be taken for an empty body.

#### Scenario: The issue cannot be read

- **WHEN** `/idd-clarify #6` is invoked and the read of issue 6 fails
- **THEN** the run stops before anything is written

##### Example: an issue number that does not exist

- **GIVEN** the repository `o/r` with an issue 5 and no issue 6, and the block of a scan that is to go behind the body
- **WHEN** Step 3 and Step 6 run as one call, in bash and in `zsh -f`
- **THEN** for issue 5 only the body is asked for, and it is written back with the block behind it; for issue 6 the call exits 1, says `Cannot read issue #6 from o/r`, and writes nothing

---
### Requirement: The terminology library is read again on every run

Scan mode SHALL read `references/terminology-canonical.md` of the plugin from disk in every invocation and SHALL keep no copy for a later one, so that a change of the library counts from the next run on. When the file is missing, the scan SHALL stop and name it; it SHALL NOT scan as if the library were empty.

#### Scenario: The library changes between two runs

- **WHEN** `/idd-clarify #42` runs, an entry is added to the library, and `/idd-clarify #42` runs again
- **THEN** the second run knows the new entry

##### Example: a row added to the library

| The library file, in bash and in `zsh -f` | What the block of Step 5a does |
| --- | --- |
| one entry | reads that entry |
| the same file with a second entry | reads both |
| missing | exits 1 and names the file |

---
### Requirement: A status change keeps the earlier status and its time

When `--status` or an answer of Step 6.5 gives a row that is `resolved` or `dismissed` the other one of the two, the Status cell SHALL keep the earlier status with its time, so that a reader sees that the row was once decided differently. The same status again, and the first decision of a row, SHALL write the time of this change. What the cell says after a second change is not part of this requirement.

#### Scenario: A row is decided again

- **GIVEN** a row whose Status cell is `dismissed @ <time>`
- **WHEN** `/idd-clarify #42 --status resolved=1,<reason>` is invoked
- **THEN** the cell names both the new status and the dismissal with its time

##### Example: what the Status cell says afterwards

The time before is `2026-05-21T22:18:33Z`; `<now>` is the time of the change.

| Status cell before | Action | Status cell afterwards |
| --- | --- | --- |
| `dismissed @ 2026-05-21T22:18:33Z (reason: y)` | `resolved`, reason `z` | `resolved (was: dismissed @ 2026-05-21T22:18:33Z; reason: z)` |
| `resolved @ 2026-05-21T22:18:33Z (reason: y)` | `dismissed`, reason `z` | `dismissed (was: resolved @ 2026-05-21T22:18:33Z; reason: z)` |
| `dismissed @ 2026-05-21T22:18:33Z (reason: y)` | `dismissed` | `dismissed @ <now>` |
| `surfaced` | `resolved` | `resolved @ <now>` |
