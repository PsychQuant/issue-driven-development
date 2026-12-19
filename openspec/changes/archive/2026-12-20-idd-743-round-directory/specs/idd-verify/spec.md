## ADDED Requirements

### Requirement: A round's files live in a directory of their own until the round ends

Every file of a verify round SHALL live in one directory that `scripts/verify-round.py new` makes for that round, with a name no other round has, below the user's cache directory and outside the repository under review and the system's temporary directory (which is used only when no cache directory can be used). A cache directory inside the checkout under review, or inside another working tree of the same repository, SHALL NOT be used. As its last step, after the report and the follow-up ledger are posted, and also when the round fails or aborts, the skill SHALL delete the directory with `remove`, which SHALL delete only a directory `new` made. A round that was interrupted, or whose result was refused because the reviewed commit changed, keeps its directory; `new` SHALL delete directories of rounds in which nothing changed for 14 days. When the directory is gone, the program's commands SHALL exit 4 and say that this is not the same as no findings.

#### Scenario: The directory is gone at aggregation

- **GIVEN** a round whose directory was deleted while it waited
- **WHEN** the coordinator checks the report
- **THEN** the command exits 4 and says the reviewers' reports are gone, and no report is posted from it

##### Example: what becomes of a round's directory

| Directory | Command | Result |
| --- | --- | --- |
| two rounds of one issue | `new` twice | two directories |
| made by `new` | `remove` | deleted |
| already gone | `remove` | exit 0 |
| another directory in the same place, one elsewhere with a fitting name, a symbolic link, one without the mark, the cache directory, the home directory | `remove` | exit 1, kept |
| nothing in it changed for 15 days | a later `new` | deleted |
| one file of this week | a later `new` | kept |
| gone | `check`, `context`, `sources`, `codex-prompt` | exit 4 |
