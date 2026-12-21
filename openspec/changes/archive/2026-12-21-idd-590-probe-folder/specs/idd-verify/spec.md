## MODIFIED Requirements

### Requirement: A round's files live in a directory of their own until the round ends

Every file of a verify round SHALL live in one directory that `scripts/verify-round.py new` makes for that round, with a name no other round has, below the user's cache directory and outside the repository under review and the system's temporary directory (which is used only when no cache directory can be used). A cache directory inside the checkout under review, or inside another working tree of the same repository, SHALL NOT be used. As its last step, after the report and the follow-up ledger are posted, and also when the round fails or aborts, the skill SHALL delete the directory with `remove`, which SHALL delete only a directory `new` made. A round that was interrupted, or whose result was refused because the reviewed commit changed, keeps its directory; `new` SHALL delete directories of rounds in which nothing changed for 14 days. When the directory is gone, the program's commands SHALL exit 4 and say that this is not the same as no findings.

`new` SHALL also make, in the round's directory, a symbolic link `probe` to a new folder in the system's temporary directory that belongs to that round alone (a mark file in it names the round); when no folder can be made there, `probe` SHALL be a folder in the round's directory. Every reviewer with file or command tools SHALL be told that `$VERIFY_DIR/probe` is the only place for the test data and probes it makes (#590), in a part of its prompt that is an instruction: each prompt of the manual fan-out, and the focus of every lens and of the Devil's Advocate that the skill gives the workflow engine (not the engine's context block, which it wraps as untrusted data): the system's temporary directory is not backed up by Time Machine, and a probe of deep paths or long names left in the cache made a backup fail. `remove` SHALL delete the folder the link leads to before the round's directory, but only a folder `new` made for that round (its name, its owner and its mark say so); a folder that is already gone is no failure. When the link leads to any other folder, `remove` SHALL keep that folder, name its path, delete the round's directory and exit 2. When `new` deletes a round in which nothing changed for 14 days, it SHALL delete that round's probe folder as well.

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

##### Example: what becomes of a round's probe directory

| Probe folder | Command | Result |
| --- | --- | --- |
| a round `new` made | — | `probe` leads to a folder in the system's temporary directory |
| holds a tree 120 folders deep, longer than one path may be, and a file with a 255-character name | `remove` | deleted, with the round |
| already gone | `remove` | exit 0, the round deleted |
| the link leads to a folder `new` did not make | `remove` | the folder kept and named, the round deleted |
| its mark names another round | `remove` | kept |
| its round has had nothing changed for 15 days | a later `new` | deleted, with the round |

