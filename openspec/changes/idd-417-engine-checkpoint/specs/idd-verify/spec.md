## MODIFIED Requirements

### Requirement: A round's files live in a directory of their own until the round ends

Every file of a verify round SHALL live in one directory that `scripts/verify-round.py new` makes for that round, with a name no other round has, below the user's cache directory and outside the repository under review and the system's temporary directory (which is used only when no cache directory can be used). A cache directory inside the checkout under review, or inside another working tree of the same repository, SHALL NOT be used. As its last step, after the report and the follow-up ledger are posted, and also when the round fails or aborts, the skill SHALL delete the directory with `remove`, which SHALL delete only a directory `new` made. A round that was interrupted, whose workflow engine started and did not finish, or whose result was refused because the reviewed commit changed, keeps its directory; `new` SHALL delete directories of rounds in which nothing changed for 14 days. When the directory is gone, the program's commands SHALL exit 4 and say that this is not the same as no findings. What the workflow engine saves while it works SHALL be in this directory too, so that it is deleted with the round: an engine that saves results without being given a folder keeps them, with the text of the issue, in a place no round deletes.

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
| holds what the workflow engine saved of a run that did not finish | `partial --stopped`, and later `remove` | kept with what was saved, and deleted with all of it by `remove` |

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

## ADDED Requirements

### Requirement: An engine run that did not finish leaves partial results, not a report

The seats of the workflow engine save what they find while they work, from parallel-ai-agents 2.26.0 on. `idd-verify` SHALL give such an engine the folder `pai-checkpoint` in the round's directory (`checkpointDir`), and SHALL decide on the version with `plugin-dirs.py locate`. An older engine, or one without a readable version, SHALL be used without the folder, and the skill SHALL say that an interrupted round starts from the beginning. The two inputs of the engine that stand in no other file of the round SHALL be written to files before the engine is called.

When the engine was started and the run failed, was stopped or returned no findings, the skill SHALL show what was saved with `verify-round.py partial --stopped <Run ID>`, on the terminal only, and SHALL end with the line `Verify stopped: workflow engine …` that command prints last. It SHALL post no comment, change no state of an issue, set no tag, file no issue and not turn to the manual fan-out by itself, and SHALL keep the round's directory. In PR mode it SHALL go back to the branch that was checked out before. What is shown SHALL say first that it is not a report; SHALL show characters that control the terminal or turn the text around as escapes; and SHALL skip and count lines that do not read. Seats that failed in a run that did return its findings are no such case: each of them is a row of the report, as before.

The next round of the same issue SHALL first be prepared as always. Before the seats are started, `verify-round.py resumable` SHALL look for a kept round to go on with. It SHALL take one only when all of these hold (a closed list):

- it was made by `new`, for the same issue;
- at least one seat saved a result, and the round has neither the findings of the engine nor a report;
- the diff, the two commits under review, the requirements, the earlier rounds and decisions, the writes outside the diff, the spec checks, the context with the list of attachments, what the devil's advocate is told and the review rules are the same in both rounds. Only the random marks, each standing where the other round has its own, and the paths of the directories may differ;
- it has the mark that its run is over; without the mark, nothing was saved in it and no session took it over in the last 60 minutes.

Of several it SHALL take the one that was changed last. Taking one SHALL use up the mark, so that of two sessions that ask at the same moment one gets it. When it takes none it SHALL say why, and name the first input that differs. The skill SHALL then go on in the kept directory and delete the one it had just prepared. The models and whether the cross-model seat runs SHALL be those of the new run. No value SHALL be read back from the file of arguments the engine writes: a seat can write into that folder, and the file is not there yet when a run stops early. The Engine line of the report SHALL name the seats the engine says went on from saved results, those that could save none, and that the arguments were not saved; none of this is a process gap or a finding.

#### Scenario: The engine stops halfway

- **GIVEN** a run of the workflow engine in which one seat has finished and another has saved a finding
- **WHEN** the run is stopped
- **THEN** both are listed on the terminal, no report is posted and no tag is set, the round is kept, and the last line starts with `Verify stopped: workflow engine`

##### Example: what is shown of a run that did not finish

| What the seat saved | Shown |
| --- | --- |
| a finding, two points checked, no end mark | `not finished`, the severity and the title, two points checked |
| a finding and the end mark | `finished`, the severity and the title |
| nothing but the first line of its file | `started, nothing saved yet` |
| a title with an escape sequence, a line break or a character that turns the text around | the title on one line, those characters as escapes |
| lines that do not read | how many were skipped |
| a file of an earlier attempt (`.prev-N`), or a symbolic link | nothing |
| no folder at all | that there are no partial results, exit 0 |

##### Example: which engine gets a folder for its results

| Version of parallel-ai-agents | `checkpointDir` |
| --- | --- |
| 2.25.1 | not given |
| 2.26.0 | given |
| 2.27.0 | given |
| not readable | not given |

#### Scenario: The same round is started again

- **GIVEN** a kept round whose engine did not finish, and nothing it was given has changed
- **WHEN** `idd-verify` runs for the same issue again
- **THEN** it goes on in the directory of that round, and the seats that had not finished start from what they had saved

##### Example: when a kept round is gone on with

| The kept round | Gone on with |
| --- | --- |
| the same inputs, with the mark that its run is over | yes |
| the same, asked once more at once by another session | no: it was just taken over |
| its run has stopped again since then | yes |
| no mark, last result a moment or 50 minutes ago | no: it may still be running; how to mark it is said |
| no mark, last result 70 minutes ago | yes |
| two rounds that fit | the one changed last |
| the newer one has another diff | the older one |
| two sessions ask at the same moment | one of them gets it |
| its probe folder was cleaned away by the system | yes, with a new probe folder |
| no seat saved a result; the engine had returned its findings; the round has a report | no |
| of another issue or of none, without the mark of `new`, or a symbolic link | no |
| asked for by a round without an issue | no |
| the inputs of the new round are not written yet | exit 2, nothing is taken over |

#### Scenario: The diff changed in between

- **GIVEN** a kept round whose engine did not finish, and a commit made since then
- **WHEN** `idd-verify` runs for the same issue again
- **THEN** the new round starts from the beginning, and the reason names the diff

##### Example: what starts a round from the beginning

| Changed since the kept round | Named |
| --- | --- |
| one byte of the diff | `diff.patch` |
| the head or the base | `history.json` |
| the text of the issue | `context.md` |
| a decision on the issue, or no list of the earlier rounds this time | `settled.md` |
| a write outside the diff | `ew-block.md` |
| a result of the spec checks | `spec-block.md` |
| an attachment | `engine-context.md` |
| what the devil's advocate is told | `engine-da-focus.md` |
| a rule of one seat | `rules_logic.md` |
| a mark in the kept round made equal to a text in the issue | `context.md` |
