## MODIFIED Requirements

### Requirement: A round's files live in a directory of their own until the round ends

Every file of a verify round SHALL live in one directory that `scripts/verify-round.py new` makes for that round, with a name no other round has, below the user's cache directory and outside the repository under review and the system's temporary directory (which is used only when no cache directory can be used). A cache directory inside the checkout under review, or inside another working tree of the same repository, SHALL NOT be used. As its last step, after the report and the follow-up ledger are posted, and also when the round fails or aborts, the skill SHALL delete the directory with `remove`, which SHALL delete only a directory `new` made. A round that was interrupted, or whose result was refused because the reviewed commit changed, keeps its directory; `new` SHALL delete directories of rounds in which nothing changed for 14 days. When the directory is gone, the program's commands SHALL exit 4 and say that this is not the same as no findings.

`new` SHALL also make, in the round's directory, a symbolic link `probe` to a new folder in the system's temporary directory that belongs to that round alone: its name starts with the name of the round, a mark file in it names the round, and the round's directory records its device, its inode and its path; when no folder can be made there, `probe` SHALL be a folder in the round's directory. Every reviewer with file or command tools SHALL be told that `$VERIFY_DIR/probe` is the only place for the test data and probes it makes (#590), in a part of its prompt that is an instruction: each prompt of the manual fan-out, and the focus of every lens and of the Devil's Advocate that the skill gives the workflow engine (not the engine's context block, which it wraps as untrusted data): the system's temporary directory is not backed up by Time Machine, and a probe of deep paths or long names left in the cache made a backup fail. `remove` SHALL delete the folder the link leads to before the round's directory, but only the very folder `new` made for that round: the link is absolute and names the path the round recorded, the folder there is the one the round recorded, is in the system's temporary directory, carries the round's name in its own, belongs to the user and holds the mark that names the round. The folder is the one the round recorded when it has the inode the round recorded and either the device number the round recorded or that of the temporary directory it is in: a volume can get another device number when it is mounted again, as after a restart (#933), and the folder keeps its inode. A folder that is already gone is no failure. When the link leads to any other folder (a relative link, a copy, a folder moved elsewhere, a folder the link was pointed at), `remove` SHALL remove the link only, with the round's directory, keep that folder, name its path and exit 2. When `new` deletes a round in which nothing changed for 14 days, it SHALL delete that round's probe folder as well.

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
| the link made relative, leading to the same folder from the round's directory | `remove` from another directory | kept, exit 2, the round deleted |
| the link pointed at a copy of it, with the round's name and mark | `remove` | the copy kept and named, exit 2 |
| the folder moved out of the temporary directory and the link pointed at it | `remove` | kept, exit 2 |
| already gone | `remove` | exit 0, the round deleted |
| the link leads to a folder `new` did not make | `remove` | the folder kept and named, the round deleted |
| its mark names another round | `remove` | kept |
| its round has had nothing changed for 15 days | a later `new` | deleted, with the round |

#### Scenario: The computer is restarted during a round

- **WHEN** the volume of the temporary directory has another device number than when `new` made the round, and `remove` runs for that round
- **THEN** the probe folder is deleted with the round, and the command exits 0

##### Example: the volume has another device number

| At the path of the probe folder | `remove` |
| --- | --- |
| the folder `new` made | deletes it with the round, exit 0 |
| a copy of it | keeps the copy and names it, exit 2 |
| a folder of another volume that has the recorded inode | keeps it, since it is not the folder |

- **GIVEN** a round `new` made, then a device number in its record that is not the one of the volume, and what the first column says
- **WHEN** `remove` runs for the round
- **THEN** it does what the row says
