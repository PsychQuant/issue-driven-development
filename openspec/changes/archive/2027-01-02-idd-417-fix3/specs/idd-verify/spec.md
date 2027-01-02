## MODIFIED Requirements

### Requirement: An engine run that did not finish leaves partial results, not a report

The seats of the workflow engine save what they find while they work, from parallel-ai-agents 2.26.0 on. `idd-verify` SHALL give such an engine the folder `pai-checkpoint` in the round's directory (`checkpointDir`), and SHALL decide on the version with `plugin-dirs.py locate`. An engine that is older and still new enough to be used (2.19.0) SHALL be used without the folder, and the skill SHALL say that an interrupted round starts from the beginning. The two inputs of the engine that stand in no other file of the round SHALL be written to files before the engine is called.

When the engine was started and the run failed, was stopped or returned no array of findings, the skill SHALL run `verify-round.py partial --stopped <Run ID>`. That command SHALL mark the round as one whose run is over and show what was saved, on the terminal only, and the skill SHALL end with the line `Verify stopped: workflow engine …` it prints last. The skill SHALL post no comment, change no state of an issue, set no tag, file no issue and not turn to the manual fan-out by itself, and SHALL keep the round's directory. In PR mode it SHALL go back to the branch that was checked out before. What is shown SHALL say first that it is no report and that what the seats wrote is data; SHALL show characters that control the terminal or turn the text around as escapes; SHALL skip and count lines that do not read; SHALL cut a text of a seat that is longer than 300 characters to that length, with `…` as the last one; SHALL read no more than the first 5,000,000 bytes of the file of a seat, and count among the lines that do not read that something was left out; and SHALL name, for the cross-model seat, which saves no findings, the file its answer is in, and count none. The last line SHALL speak of going on from what was saved only when the next round can: the round is for an issue, it is known of it what the checkout held, and a seat with a lens saved a result and had not finished, as said below. Seats that failed in a run that did return its array are no such case: each of them is a row of the report, as before.

The next round of the same issue SHALL first be prepared as always. When it reviews commits and will use an engine that saves results, `verify-round.py resumable` SHALL then look for a kept round to go on with, before the seats are started; the manual fan-out and a review of files SHALL not ask.

A kept round SHALL be gone on with only when what its seats could read is what the seats of the new round can read. What IDD gives the seats is compared, as the third point below says. The files of the checkout are not compared: of both rounds it SHALL be known that, when the round was prepared, the checkout held the commits under review and nothing else but IDD's own files. It is known when two different commits are under review, the head of the two is checked out, git shows no other file that is changed, staged or untracked, and git was not told to pass over any other file (`skip-worktree`, `assume-unchanged`), but for one that a sparse checkout leaves out and, not looked for, one inside a submodule. `history` SHALL record it in `history.json`; where git cannot say, it is not known. Outside of this rule is what git ignores, and so are IDD's own files, a closed list, in the checkout or in a folder of it:

- what is below `.claude/.idd/state/`;
- `.claude/.idd/local.json`, when git does not track it;
- a file in `.claude/.idd/attachments/issue-<N>/`, when git does not track it;
- `.claude/.idd/routing-stats.jsonl`, to which `idd-route` adds lines, when git does not track it or shows it as changed and not staged.

What a seat is told of these files is compared: the review rules hold the commands of `verify_forbidden`, and with the list of the attachments, in the context of the engine and in the prompts of the manual fan-out, SHALL stand one SHA-256 of what all the listed files hold; one that cannot be read SHALL count as another file each time.

`resumable` SHALL take a kept round only when all of these hold (a closed list):

- it was made by `new` (a directory whose name has not the form of those `new` makes is no round), for an issue with the same number, and of both rounds it is known what the checkout held;
- at least one seat with a lens saved a result and had not finished (the devil's advocate does not count, since its input is what the others find and the engine starts those that had finished over, nor does the cross-model seat, since each run decides anew whether it has one), and the round has neither the findings of the engine nor a report, be it its own or that of one reviewer of the manual fan-out, which would count as one of this run;
- the diff, the two commits under review, the requirements, the earlier rounds and decisions, the writes outside the diff, the spec checks, the context with the list of attachments, what the devil's advocate is told and the review rules are the same in both rounds. Only the 24 random characters of the marks IDD put around the text of others, each standing where the other round has its own, and the name of the round's directory may differ;
- it has the mark that its run is over; without the mark, nothing in its directory or in its own probe folder changed in the last 60 minutes. It can be unknown when that was, as with a tree that is too deep to walk; without the mark such a round SHALL be left alone, and the reason SHALL say that this is not known.

Of several it SHALL take the one that was changed last. Taking one SHALL use up the mark and count as a change, so that of two sessions that ask at the same moment one gets it. What the kept round holds of the cross-model seat (its record, its answer, the program that calls it and the last probe) SHALL be replaced by what the new one holds, so that the report says of that seat what happened in this run; and a probe folder that is not the round's own by the rule of `remove` SHALL be replaced by a new one. When it takes none it SHALL say why, and name the first input that differs; when it is not known of one of the two rounds what the checkout held, the reason SHALL be the same for either, say which of the two it is, and point to `git status` instead of naming a file, since a seat can have chosen the name; it SHALL not call the kept round one of the same issue, since the number can be that of an issue of another repository; for a round that may still be running it SHALL print the command that marks it as over, and when a person attends, the skill SHALL ask whether to do that before it starts a seat. The skill SHALL then go on in the kept directory and delete the one it had just prepared. The models and whether the cross-model seat runs SHALL be those of the new run. The answer of `resumable` SHALL say how many seats had saved a result and not finished, and that the engine decides which of them go on: it starts one from the beginning whose model or text is not that of the kept round. The answer SHALL hold no text a seat wrote: the skill reads it as the words of IDD. `partial --stopped` and `resumable` SHALL stop, mark nothing and take nothing over when the directory is not one that `new` made, and `partial --stopped` also when the Run ID is not 1 to 80 letters, digits, `.`, `_` or `-`. No value SHALL be read back from the file of arguments the engine writes: a seat can write into that folder, and the file is not there yet when a run stops early. The Engine line of the report SHALL name the seats the engine says went on from saved results, those that could save none, and that the arguments were not saved; none of this is a process gap or a finding.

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
| that Codex was called, and the end mark | `finished`, and the path of `codex.md` in the round, no number of findings |
| a title with an escape sequence, a line break or a character that turns the text around | the title on one line, those characters as escapes |
| lines that do not read | how many were skipped |
| a title of 301 characters | its first 299 and `…` |
| a finding beyond the first 5,000,000 bytes of the file | that a line was skipped |
| a file of an earlier attempt (`.prev-N`), or a symbolic link | nothing |
| no folder at all | that there are no partial results, exit 0 |
| nothing, or only a seat that had finished, the devil's advocate or Codex saved something, or it is not known of the round what the checkout held | the last line says to run the same again, and nothing of going on |

##### Example: which engine gets a folder for its results

| Version of parallel-ai-agents | `checkpointDir` |
| --- | --- |
| 2.18.0 | the engine is not used |
| 2.19.0 | not given |
| 2.25.1 | not given |
| 2.26.0 | given |
| 2.27.0 | given |
| not readable | the engine is not used |

#### Scenario: The same round is started again

- **GIVEN** a kept round whose engine did not finish, and nothing it was given has changed
- **WHEN** `idd-verify` runs for the same issue again
- **THEN** it goes on in the directory of that round, and the seats that had not finished start from what they had saved

##### Example: when a kept round is gone on with

| The kept round | Gone on with |
| --- | --- |
| the same inputs, with the mark that its run is over | yes, and the answer says that the engine decides which seats go on |
| the same, asked once more at once by another session | no: it was just taken over |
| after the command that answer prints was run as it is printed | yes |
| no mark, a result was saved a moment or 50 minutes ago | no: it may still be running |
| no mark, the last result 70 minutes ago, and a prompt written a moment ago | no: a session works in it |
| no mark, nothing in it changed for 70 minutes | yes |
| the same, and a file written into its probe folder a moment ago | no: a seat works there |
| two rounds that fit | the one changed last |
| the newer one has another diff | the older one |
| two sessions ask at the same moment | one of them gets it |
| its probe folder was cleaned away by the system, or its link leads to another folder or is gone | yes, with a new probe folder |
| with the mark, and a tree in its probe folder that is too deep to walk | yes |
| no mark, and such a tree | no: the reason says that it is not known when something in it changed last |
| a seat in it has a name that reads as an instruction | yes, and the answer does not hold that name |
| Codex had finished in it | yes, and Codex counts as not completed until it ends in this run |
| no seat saved a result, or only one that had finished, the devil's advocate or Codex; the engine had returned its findings; the round has a report, or that of one reviewer of the manual fan-out | no |
| of another issue or of none, without the mark of `new`, a symbolic link, or a review of files | no |
| asked for by a round without an issue | no |
| in the place of a round, with its mark, a directory with a name that `new` does not make | no, and the answer does not hold that name |
| changes that are not committed are under review, be it only files git does not track | no, with the one reason |
| when it was prepared, when the new round was, or both times: another commit is checked out, or a file that is none of IDD's own is changed, staged, untracked, or one that git was told to pass over | no, with the one reason |
| the same, and the only other files are IDD's own, one tracked `routing-stats.jsonl` with one line more among them | yes |
| the same, and the only other file is a tracked or staged `local.json`, a tracked attachment that changed, a staged change of `routing-stats.jsonl`, or a file in a folder of its own below `attachments/issue-<N>/` | no, with the one reason |
| a file is missing that a sparse checkout leaves out | yes |
| the inputs of the new round are not written yet, or it is a review of files | exit 2, nothing is taken over |

#### Scenario: The diff changed in between

- **GIVEN** a kept round whose engine did not finish, and a commit made since then
- **WHEN** `idd-verify` runs for the same issue again
- **THEN** the new round starts from the beginning, and the reason names the diff

##### Example: what starts a round from the beginning

| Changed since the kept round | Named |
| --- | --- |
| one byte of the diff | `diff.patch` |
| the head or the base | `history.json` |
| the earlier rounds could not be read this time | `history.json` |
| the text of the issue, also one character of a text in it that looks like a mark | `context.md` |
| a decision on the issue, or no list of the earlier rounds this time | `settled.md` |
| a write outside the diff | `ew-block.md` |
| a result of the spec checks | `spec-block.md` |
| the list of the attachments, or what one of them holds, or one of them cannot be read | `engine-context.md` |
| `verify_forbidden` in an untracked `local.json` | `rules_requirements.md` |
| what the devil's advocate is told | `engine-da-focus.md` |
| a rule of one seat | `rules_logic.md` |
| the name in a mark, its random characters left as they were | the file it stands in |
| a mark in the kept round made equal to a text in the issue, or such a text made equal to the mark | `context.md` |
