## MODIFIED Requirements

### Requirement: A run with a stop mode leaves a record of how its verify loop ended

When `/idd-all` runs with a stop mode, the Phase 4 block that runs `close-stage.py next` SHALL give its answer to `scripts/stop-mode-log.py append`, which appends at most one JSON line to the stop-mode record. Requirement "The stop-mode record counts every run that started" says which line an answer gets, what every line carries, and that the block gives `append` the run's own id. A `fix` and an `end` line SHALL also carry the decision, whether `next` answered merge (`next_merge`; not whether the run merged, because the close stage can still stop it), `decided`, the reason, and every recorded round with its status, Blocking count, In-scope count and report id; a `replaced` line SHALL carry none of these. The record file SHALL be `~/.claude/.idd/stop-mode-runs.jsonl` unless `IDD_STOP_LOG` names another path, outside every repository. A run without a stop mode SHALL write nothing. Called without the run's own id (`--run-id`), `append` cannot tell whose line it would write, and it SHALL write nothing for a `fix` answer, a run with no readable run state, or a run another `/idd-all` replaced (`replaced` in `next`'s answer or in the gate's answer, which the Phase 4 gate block has `close-stage.py gate --write-answer yes` write to `.claude/.idd/state/idd-all-gate-<N>.json` and the `next` block passes to `append` with `--gate-file`, because the two blocks are separate Bash calls), because a replaced run no longer owns the run state on disk. `gate --write-answer yes` SHALL write that file inside the state directory opened one component of its path at a time without following a symbolic link (with search permission only where the platform can open a directory for that, `O_PATH` on Linux or `O_SEARCH` on macOS; elsewhere every directory on the path has to be readable), doing every step through that directory's descriptor, by a name without a directory, and never changing its working directory: it SHALL refuse a symbolic link at the name when it checks it, and in the state directory's path, instead of following it, and SHALL treat the write as failed, moving nothing, when that check cannot look at the name for another reason than that nothing is there (#639) (the final move replaces the entry at the name by then where the system lets a file replace it: a regular file, or a link put there after the check, which is replaced and never written through; a directory at the name is not replaced: the write fails with its warning and the directory stays, which `append` does not read), SHALL write a temporary file created exclusively by a relative name in that directory, set to mode 0600 whatever the umask, and move it into place, after which it SHALL check that the entry now at the name is the file it wrote (the same device and inode) and otherwise, also when it cannot look at the name at that point (#639; it looks once more to see what it removes), remove that entry by name (a link is removed, not followed; a directory only when it is empty; an entry the system refuses to remove, such as a directory that holds something or a link the state directory's permissions keep, stays, and the warning names it, gives the reason and says that the previous answer may still be there; a regular file that cannot be removed is emptied as an earlier answer is, without a second removal by name, checked against the file the gate found at the name after the move, so that a file put there since is left alone), and treat the write as failed (the move goes by name, so another entry put at the temporary name before it would be published; a process that can write the state directory can still change the answer after that check, as it could write the answer file itself), and when the write fails it SHALL remove the previous answer if that is a regular file (removal goes by name: whatever is at the name at that moment is removed, which is an entry of the state directory and never another path's content), or else empty it, but only after checking that the file it opened is a regular file with one link and is the file it found at that name (the same device and inode), because emptying changes the file itself, which every link to it shares, and only warn, saying that the previous answer may still be there when it could be neither removed nor emptied, its state could not be read, the state directory could not be opened, or the platform cannot do these steps relative to an open directory or has no `O_NOFOLLOW`, `O_DIRECTORY` or `O_NONBLOCK` (then the state directory counts as one that cannot be opened: the gate writes and removes nothing, and `append` writes no record); a failure to close the state directory's descriptor only warns as well; the gate's answer on stdout and its exit code SHALL NOT change, and without `--write-answer` no file SHALL be written. When the gate refuses its arguments but was given `--write-answer yes` with a working directory and an issue number it can use, read as flag and value pairs (a value is never taken for a flag, and a flag given twice with the same value counts once), it SHALL write no answer and SHALL remove or empty the previous one the same way, so that the next block does not take it for this round's. When it accepts its arguments and was given `--write-answer yes`, it SHALL remove or empty the previous answer the same way before it reads the report, so that a gate that ends before its write (interrupted or killed) leaves no answer for the next block to take as this round's; a gate whose process never gets that far (it cannot start, or ends while reading its arguments) is not covered by this. Because no step in the state directory changes the gate's working directory, a relative `--cwd` resolves as without the flag whatever happens to the directory the gate was started in meanwhile, a rename included, and on every platform. The gate block SHALL NOT write the file itself. Only for an answer that would otherwise be written, and only when it is called without the run's own id, `append` SHALL read the gate's answer; a `--gate-file` that is not this issue's gate file in its state directory (its directory part, resolved once by the system with every symbolic link in it followed, has to be the state directory itself, compared by device and inode with the directory opened as below, so that a `..` after a link counts where it leads, also when the state directory holds a valid answer; a directory part the system cannot resolve, such as one through a missing directory, is unreadable), that is a symbolic link, or that is not a regular file SHALL be treated as unreadable, and it SHALL be opened by its name inside the state directory, opened the same way, not through the path as given, without following a symbolic link and without blocking, so that a FIFO there is refused, not waited on; when that answer was asked for (`--gate` or `--gate-file`) and is missing, empty, not JSON, not a JSON object, or carries a `round` other than `next`'s, a `next` answer without a `round` included, `append` SHALL write nothing and say why on stderr; a value it prints from an answer SHALL be escaped so that it cannot reach the terminal as a control character or start a line of its own (#639). A failure to close the state directory's descriptor SHALL only warn there too: the answer that was opened is read and its descriptor closed. Without the run's own id a fix answer, a replaced `next` answer, a run with no readable run state and a run without a stop mode SHALL write nothing without reading the gate's answer and without a message. The `next` block SHALL say, in its comment and in the warning it prints for a failed `append`, not to run it again for a record that was not written, whatever the reason: `next`, asked again about a gate result that it answered with fix, answers stop. The gate file SHALL go with the run it belongs to (#639): `close-stage.py reset` SHALL remove it, through the function the gate uses, under the same checks of the token and of `--run-id` as the run state, also when it keeps the run state and the result (`--keep-stopped`, or a result that may record a merge), and `close-stage.py init` SHALL remove it when it writes a run over an earlier one. Phase 6 deletes it with the run state by that `reset`. A record whose last line has no newline SHALL get one before the next line is appended. A run replaced earlier, before its gate read the run state, is told apart only by the run's own id (#618). The record file SHALL be created with mode 0600, and a symbolic link at its path SHALL NOT be followed (the append fails and only warns). A failed append SHALL print a warning and SHALL NOT change the run. `stop-mode-log.py summary` SHALL group the records by mode, each run once, by the last `fix` or `end` line written for it (a run is told by its `run_id`, or by repository, issue and `created_at` in a line from before #622), and SHALL count merge answers as such, not as merged runs. A line that parses as JSON but is not shaped like a line `init` or `append` writes (no string `mode`, `rounds` not a list of objects, a `reason` or a `run_id` that is not text, an `event` of another name, a `start` without a readable time, or a key that cannot be compared), and a line that is not UTF-8, SHALL be counted as unreadable, not stop `summary`; the text output SHALL print the mode, each to-fix sequence and each reason with their control characters (C0 and C1) escaped, and `summary --json` SHALL escape every character that is not printable (C0, C1, DEL and bidi controls included) as JSON does, so that it reads back as the stored text (#639).

#### Scenario: A stop answer of a run with a stop mode is recorded once per run

- **GIVEN** a run with stop mode `exhaustive-blocking` and one recorded round
- **WHEN** `next` answers stop, and is asked again with the same answer
- **THEN** the record has two lines for the end of the run and `summary` counts the run once

##### Example: what append writes

| Run, `append` called without `--run-id` | `next` answer | Lines appended |
| --- | --- | --- |
| stop mode `early`, one round | stop, merge true | 1 |
| stop mode `exhaustive-blocking`, two rounds | stop, merge false | 1 |
| stop mode `exhaustive-blocking` | fix | 0 |
| no stop mode | stop | 0 |
| no run state | stop, undecided | 0 |
| stop mode `early`, `next` answered `replaced` | stop, undecided | 0 |
| stop mode `early`, the gate answered `replaced`, `next` answered without the flag | stop, undecided | 0 |
| stop mode `early`, the gate's answer empty, not JSON or not an object | stop, undecided | 0 |
| stop mode `early`, the gate's answer from another round | stop, merge true | 0 |
| stop mode `early`, the gate's answer with a round | stop, undecided, without a round | 0 |
| stop mode `exhaustive-blocking`, the gate's answer empty | fix | 0, and no message |

#### Scenario: A failed append does not change the run

- **GIVEN** a record path that cannot be written
- **WHEN** the Phase 4 `next` block runs
- **THEN** it prints a warning that says not to run the block again, `NEXT_JSON` and `NEXT_RC` are the answer of `next`, and the block's own result is unchanged

##### Example: a fix answer whose record cannot be written

- **GIVEN** a run with a stop mode, the block with `RUN_ID` filled in, a fix answer from `next`, and a symbolic link at the path of the record
- **WHEN** the block runs
- **THEN** its warning says that the run goes on as `next` answered and that the block is not to be run again, `NEXT_JSON` and `NEXT_RC` are the answer of `next`, and the block ends with 0

#### Scenario: The summary does not claim a merge

- **GIVEN** a record whose `next` answered stop with merge true
- **WHEN** `summary` is run
- **THEN** it counts one merge answer for the mode, says `next answered merge`, and has no `merged` count

#### Scenario: The gate's answer file is written and read through the state guards

- **WHEN** the Phase 4 gate block runs and the `next` block reads the gate's answer
- **THEN** the file is written only by `close-stage.py gate --write-answer yes` through the run state's guards, and `append` reads only this issue's regular gate file, never through a symbolic link

##### Example: the gate writes its answer without following a symbolic link

- **GIVEN** a run state for issue 7
- **WHEN** `gate` runs without `--write-answer`, then with `--write-answer yes`, then with a symbolic link at `idd-all-gate-7.json` to another file, then with the move into place failing over an earlier answer put back at the name just before the move, then with that move failing and that earlier answer not removable, then with the state directory itself a symbolic link, then with that move failing over an earlier answer put back there that can be neither removed nor emptied, then over one that is hard-linked to another path and cannot be removed, then with another file put at the name before the earlier answer could be removed, then with another file, linked to a path outside the state directory, put at the name just before a removal that succeeds, then with a symbolic link to a file outside the state directory put at the name right after the check found none there, then with another file put at the temporary name just before the move, then with a symbolic link to a file outside the state directory put there instead, then with an empty directory, then with a directory holding a file, then with a regular file at a name that cannot be removed afterwards, then with a link at a name that cannot be removed afterwards, then with a regular file at a name that cannot be removed that another file replaces before the emptying, then with the same but a name that could be removed a second time, then with every step of a write recorded, then with the steps recorded of a failed move that removes the earlier answer and of one that cannot remove it, then with the move failing and the earlier answer's state unreadable, then on a platform that cannot do these steps relative to an open directory, then on one without `O_NOFOLLOW`, one without `O_NONBLOCK` and one without `O_DIRECTORY`, then with arguments it refuses (an empty `--base`) over an earlier answer, then with `--repo --write-answer yes` (a value that reads like the flag), then with `--write-answer yes` given twice and an empty `--base`, then under an ancestor directory that can be searched but not listed, then under umask 477, then interrupted before its write over an earlier answer, then with `--cwd` relative to the directory the gate was started in, which is renamed while the previous answer is cleared, then with a directory at the name, then with the state directory's descriptor reporting an error when it is closed
- **THEN** the first leaves no gate file; the second writes the gate's answer as printed, mode 600; the third leaves the other file unchanged, warns, and prints the same answer with the same exit code as the first; the fourth warns, prints the same answer with the same exit code, removes the earlier answer and leaves no temporary file; the fifth prints the same answer with the same exit code, leaves the earlier answer empty and does not say it may still be there; the sixth prints the same answer with the same exit code as without the flag in that directory, writes nothing through the link and warns that the previous answer may still be there; the case where the earlier answer can be neither removed nor emptied (the warning about the failed write itself says so) and the case where it is hard-linked to another path and cannot be removed print the same answer with the same exit code and warn that the previous answer may still be there, the hard-linked one leaving the other path's content unchanged; with another file put at the name it prints the same answer with the same exit code, leaves that file as it is and warns that the previous answer may still be there; with the removal that succeeds, the name is gone and the path outside keeps its content; with the link put at the name after the check, it prints the same answer with the same exit code and does not warn, the name is a regular file holding that answer, mode 600, the file the link led to keeps its content and no temporary file is left; with another file put at the temporary name it prints the same answer with the same exit code, warns that the answer was not written and leaves no file at the name, and with the link the same, leaving no link at the name and the file it led to unchanged, with the empty directory the same, leaving nothing at the name, and with the directory holding a file the same but leaving it as it is and warning that the previous answer may still be there, and with the file that cannot be removed the same, leaving it empty, and with the link that cannot be removed the same but leaving the link, naming it and the reason, the file it leads to unchanged, and with the file replaced before the emptying the same, whether or not the name could be removed a second time, leaving that file as it is and warning that the previous answer may still be there and why the removal failed; every recorded step of a write names each of its files, both ends of the move included, without a directory, and is given the state directory's descriptor for it (for each end of the move), the gate not being in the state directory, the temporary file being opened with `O_CREAT` and `O_EXCL`, and so does every recorded step that removes the earlier answer, or empties it when it cannot be removed, each after the failed move, and the step that removes an empty directory the move put at the name; with the earlier answer's state unreadable, and on the platform without steps relative to an open directory and on each of the three without a flag (where it also makes no temporary file), it prints the same answer with the same exit code, warns that the previous answer may still be there and leaves the earlier answer as it was; the refused arguments print what they print without the flag, with the same exit code, and leave no earlier answer; the value that reads like the flag leaves the earlier answer as it was, the flag given twice clears the earlier answer, under the search-only ancestor the gate file is written where the platform can open a directory for search only, and otherwise no gate file is written and the gate warns (an account that can list the directory anyway does not test it), and under umask 477 it is mode 600; the interrupted gate ends by the interrupt the case raises while the report is read (status 130), its working directory unchanged, and leaves no earlier answer; with the renamed directory it prints the same answer with the same exit code as without the flag and writes that answer to the gate file; with the link put at the name after the check, the name is that link at the moment the move runs; with the directory at the name it prints the same answer with the same exit code, warns that the answer was not written and leaves the directory and no temporary file; with the descriptor that does not close it prints the same answer with the same exit code, writes that answer to the gate file and warns each time; in none of these cases does the gate change its working directory, a case in which it tries being counted as failed, also when the gate ends by an exception: every gate run here, those run as a command included, is watched for it and counted

##### Example: append reads only this issue's gate file and never through a symbolic link

- **GIVEN** a run state for issue 41 with a stop mode, a `stop` answer from `next`, and `append` called without `--run-id`
- **WHEN** `--gate-file` is a symbolic link to a readable answer, a file named `idd-all-gate-41.json` in a directory outside the state directory, a path in the state directory whose `..` after a symbolic link leads outside it, while the state directory holds a valid answer, issue 42's gate file, a directory, a FIFO with no writer, a path through a missing directory (`missing/..`) while the state directory holds a valid answer, a file of that name in a directory elsewhere that a second path lookup would report as the state directory, and then issue 41's regular gate file, also when a later lookup of its directory part would answer another directory
- **THEN** the first eight write no record and say why (the seventh that it cannot be read, the eighth that it is not this issue's gate file) (the first that it cannot be read, the second, the third and the fourth that it is not this issue's gate file, the fifth and the sixth that it is not a regular file, without waiting on the FIFO), and the last writes one, looking its directory part up once, opening the gate file by its fixed name relative to the descriptor `open_state_dir` returned, which opened the state directory one component at a time, each relative to the one before and without following a link, also under an ancestor of the state directory that can be searched but not listed where the platform can open a directory for search only (`O_PATH`, `O_SEARCH`); without such an open no record is written there, and an account that can list the directory anyway does not test it

##### Example: a gate file whose type cannot be read is not kept open

- **GIVEN** a run state for issue 41 with a stop mode, a `stop` answer from `next` and issue 41's regular gate file
- **WHEN** `append` runs with `--gate-file` and without `--run-id`, and reading the opened file's type fails
- **THEN** it says the file cannot be read, closes the descriptor it opened, ends with status 0 and writes no record

##### Example: a state directory that changes after the check is not used

- **GIVEN** a run state for issue 41 with a stop mode, a `stop` answer from `next`, issue 41's regular gate file, and `append` called without `--run-id`
- **WHEN** a component of the state directory's path is swapped for a symbolic link after the check, then the check inside `open_state_dir` raises its `Stop`, then the platform has no `O_NOFOLLOW`, then no `O_NONBLOCK`, then no `O_DIRECTORY`, and then cannot do the steps relative to an open directory
- **THEN** `open_state_dir` does not follow the link, and each time `append` says the state directory cannot be used, ends with status 0 and writes no record

##### Example: the gate block has the gate write its answer

- **GIVEN** the Phase 4 gate block of `idd-all`
- **WHEN** its text is read
- **THEN** the command that sets `GATE_JSON`, its continued lines joined and without what follows a ` #`, read as shell words with their quotes kept, is `python3`, the plugin's `scripts/close-stage.py`, `gate` and exactly the arguments `--cwd "$CWD" --repo "$GITHUB_REPO" --issue "$N" --sha "$HEAD_SHA" "${GATE_BASE[@]}" ${RUN_ID:+--run-id} ${RUN_ID:+"$RUN_ID"} --write-answer yes "${REST_TOKEN_ARG[@]}"`; no command in it names the gate file, and nothing in it writes to a file (a redirect goes only to a descriptor number, `-` or `/dev/null`, so `>&word` with another word counts as a file, and there is no `tee`, by its name or a path, quoted or not); run with stand-ins for `gh`, `git`, `jq` and `python3` as the only commands on its path, the block ends with 0, calls no other command, by name or by path (every command bash runs, recorded through its `DEBUG` trap with command substitutions included, is one of these or `case`, `[`, `echo` or `exit`; only `gh api repos/<owner>/<repo>`, `git fetch`, `git rev-parse` and `git merge-base`, `jq`, and `python3` once, for the gate) and leaves no entry of any kind in its directory or home that was not there before

#### Scenario: one look at the answer file fails

- **WHEN** the gate writes its answer, or `append` reads it, and a single look at the name or a single close reports an error
- **THEN** the gate's answer on stdout and its exit code do not change, nothing that was there before the check is replaced, and what is left at the name is removed or named

##### Example: a look at the name that fails

| the look that fails | what is at the name | the gate | afterwards |
| --- | --- | --- | --- |
| the one before the move | a symbolic link to a file outside | warns that the answer was not written | the link and the file outside are as they were, and no temporary file is left |
| the first one after the move | the file the gate wrote | warns that the name could not be looked at after the move | nothing is at the name |
| the first one after the move | a symbolic link to a file outside | warns the same way | the link is gone, and the file outside is as it was |
| the first one after the move | a symbolic link that cannot be removed | warns, names the link and says why it stays | the link is there |
| every one after the move, that for the temporary file included | the file the gate wrote | warns that the previous answer may still be there, and gives the error of the look as the cause | not said |

- **GIVEN** a run state for issue 7 and a gate run with `--write-answer yes`
- **WHEN** the look of the first column reports an error other than that nothing is there
- **THEN** the gate prints the same answer with the same exit code as without the flag, and the outcome is that of the row

##### Example: a descriptor that does not close

- **GIVEN** a run state for issue 41 with a stop mode, a `stop` answer from `next` and issue 41's regular gate file
- **WHEN** `append` runs with `--gate-file` and without `--run-id`, and closing the state directory's descriptor reports an error after the gate file was opened
- **THEN** it warns, writes the record, ends with status 0 and leaves no descriptor of the gate file open

#### Scenario: the answer file goes with the run

- **WHEN** `close-stage.py reset` or `init` removes or replaces the run of an issue whose gate left its answer file
- **THEN** the answer file is gone as well

##### Example: reset and init remove the answer file

| the command, with a run and a gate's answer of issue 7 there | the run | the gate's answer |
| --- | --- | --- |
| `reset` | removed | removed |
| `reset`, and the gate writes its answer after the first look and before `reset` has the lock | removed | removed |
| `reset --keep-stopped yes`, the run stopped without a merge | kept | removed |
| `reset --run-id` of another run | kept, exit 4 | kept |
| `init` | replaced | removed |

- **GIVEN** the run state and `idd-all-gate-7.json` in the state folder
- **WHEN** the command runs
- **THEN** the outcome is that of the row; and a `reset` where nothing is there makes no state folder

#### Scenario: what a gate answer holds does not reach the terminal as it is

- **WHEN** `append` refuses a gate answer because of its `round`, or `summary --json` prints a stored reason, and the value holds control characters
- **THEN** the output holds them escaped only

##### Example: a round that does not match, and a stored reason

- **GIVEN** a gate answer whose `round` is a text with an escape sequence, a C1 control, a bidi control and a line feed, and a record whose reason holds the same kinds of characters and two Chinese ones
- **WHEN** `append` runs without `--run-id`, with that answer and `next`'s round 2, and `summary --json` reads that record
- **THEN** `append` writes no record and prints one line of printable ASCII; `summary --json` prints no character that is not printable, prints the Chinese ones as they are, and its output reads back as the stored text

### Requirement: The stop-mode record counts every run that started

For every run with a stop mode, `close-stage.py init` SHALL append a line to the stop-mode record after it wrote the run state (#622). When that line cannot be written, `init` SHALL say so in one line on stderr, and its output and its exit code SHALL NOT change. Every line SHALL say in `event` what it is, `start`, `fix`, `end` or `replaced`, and SHALL carry what belongs to the run: its `run_id`, the repository, the issue, `created_at`, the mode, the interaction, `review` and `in_chain`.

The Phase 4 block that runs `next` SHALL give `append` the `run_id` that `init` printed (`--run-id`), as it gives it to `next`. With it, `append` SHALL write about that run and no other: `replaced` when `next`'s answer says so (another `/idd-all` took over the run state, or it is gone), `fix` for a fix answer, and `end` for any other. When the run state on disk is not that run's, or cannot be read, `append` SHALL take nothing from it: it SHALL make the line from `next`'s answer and the run's own `start` line, and when the record has no such line it SHALL write nothing and say nothing, because a run without a stop mode has none either. When that `start` line is of another repository or issue than the call names, `append` SHALL write nothing and say so. It SHALL NOT read the gate's answer, which the `init` of the run that took over has removed (#639). When the record cannot be read for this, `append` SHALL say so and end with status 1, which the block answers with a warning only; `summary` SHALL say so and end with status 1 as well. Both SHALL read only a regular file, without following a symbolic link at the path of the record and without waiting: anything else there is a record that cannot be read. A line nested too deeply to be read is an unreadable line.

A `fix` and an `end` line SHALL say whether the run is `clean` there: the to-fix count in `next`'s answer is 0 and the newest round's gate result is `clean`. It takes both: `next` also stops when the gate result after a clean round cannot be read, when a LOW finding is left and no new report followed, and on a Rejected row, and it counts no In-scope fix finding to fix in a sub-run of a chain. Nothing else goes into it: a run of the mode `early` or `exhaustive-blocking` can end clean with a LOW In-scope fix finding left, which their to-fix count leaves out, and a run can end clean after a verify for which not every reviewer reported, although such a run does not merge.

`summary` SHALL give for each mode how many runs started, and of these how many ended clean, ended otherwise, and have no recorded ending, with how many of the last were replaced or found their run state gone. Of a run's `fix` and `end` lines the last one written counts, and only an `end` line is an ending. It SHALL give the clean endings of all runs that started, with the number they can be at most (the clean ones and those without an ending that have no `replaced` line: a run that was broken off, or that never came to a verify, stays in that number, also when the issue was run again), SHALL NOT give them as a share of the endings alone, and SHALL NOT count a run without a recorded ending as a failure. It SHALL show the to-fix counts of the runs without an ending so far. What it gives of the merge answers, the rounds, the to-fix sequences and the reasons is about the endings. A line without `event` and `run_id`, from before this requirement, is an ending without a start. A run without a start, such a line or a run whose `start` line could not be written, SHALL be listed apart and SHALL NOT be counted among the runs that started; its to-fix counts so far are shown as well when it has no ending.

With `--hours <n>`, `summary` SHALL count only runs that started at least n hours ago, and of each only the lines written within n hours of its start, SHALL say how many more recent starts it left out, and SHALL leave out the runs without a start. The record SHALL only measure: no gate, stop, fix or merge goes by it.

#### Scenario: a run is recorded from its start, under its own id

- **GIVEN** an empty stop-mode record and a run of an issue
- **WHEN** what the row says happens, `append` being called as the Phase 4 block calls it, with the path of the gate's answer
- **THEN** the record gets the line of the row

##### Example: what init and append write under a run's id

| What happens | The line |
| --- | --- |
| `init --stop early` | `start`, under the `run_id` that `init` printed |
| `init --stop none` | none |
| `init --stop early`, with a symbolic link at the path of the record | none: `init` ends with 0, prints the same two lines and one line on stderr, and the file the link leads to is unchanged |
| `next` answers fix | `fix`, with the rounds so far |
| `next` answers stop | `end` |
| the run's last round is clean, `next` answers stop, and before `append` another run's `init` takes the issue | `end` under the first run's id, start time, mode and rounds, without a message; the other run has its `start` and nothing else |
| another run's `init` came first, and `next` answers `replaced` | `replaced`, under the first run's id |
| the same, and `append` is called without `--run-id` | none |
| the run state is gone, and `next` answers `replaced` | `replaced`, under the run's id |
| `--run-id` is that of a run of another issue, and `next` answers `replaced` | none, and a message that names that issue |
| the run state cannot be read, and `next` answers stop without having decided | `end`, with `decided` false and no round |
| neither the run state on disk nor a `start` line is the run's | none, and no message |
| `--run-id` is not 16 hex digits | none: usage error |
| the record is a folder, a FIFO or a symbolic link, and another run took the issue | none: `append` ends with 1 and says that it could not read it, without waiting on the FIFO; so does `summary` |
| the record has a line nested too deeply to be read, and another run took the issue | `replaced`, under the first run's id; `summary` counts the other line as unreadable |
| the Phase 4 `next` block runs with `RUN_ID` filled in, another run's state on disk and no gate's answer | `end` under that id |

#### Scenario: the share of clean endings is given of all runs that started

- **GIVEN** a stop-mode record
- **WHEN** `summary` reads it
- **THEN** it counts every run that started, and says how many of them have no recorded ending

##### Example: when an ending is clean

Each run has the stop mode `exhaustive-all`, unless the row names another.

| The newest round's gate result | What `next` stops on | The ending |
| --- | --- | --- |
| clean | nothing is left to fix | clean |
| clean, and one reviewer did not report | nothing is left to fix, without a merge | clean |
| clean | nothing is left to fix in the mode `early`, a LOW In-scope fix finding is left | clean |
| clean | no Blocking finding is left in the mode `exhaustive-blocking`, a LOW In-scope fix finding is | clean |
| clean | a LOW In-scope fix finding is left, and the next gate result cannot be read | otherwise |
| clean | a LOW In-scope fix finding is left, and `next` is asked again with no new report | otherwise |
| clean | a Rejected row | otherwise |
| not clean | no Blocking finding is left in a sub-run of a chain, and an In-scope fix finding is | otherwise |

##### Example: ten starts of each mode

| Runs | starts | clean | other | no ending | replaced | The text says |
| --- | --- | --- | --- | --- | --- | --- |
| A, `exhaustive-all`: 10 runs, 5 with an ending, 3 of them clean | 10 | 3 | 2 | 5 | 0 | 3 of 10 known, at most 8 of 10 |
| B, `exhaustive-blocking`: 10 runs, all with an ending, 5 of them clean | 10 | 5 | 5 | 0 | 0 | 5 of 10 |
| A, one of the five without an ending was replaced | 10 | 3 | 2 | 5 | 1 | 3 of 10 known, at most 7 of 10 |

- **GIVEN** the runs of the row
- **WHEN** `summary` reads the record
- **THEN** it gives the numbers of the row, and no percentage

##### Example: runs compared over the same time

Runs of the mode `early`.

| Start | Lines after it | `summary` | `summary --hours 24` |
| --- | --- | --- | --- |
| 1 hour ago | a clean ending half an hour later | clean | left out, and said so |
| 50 hours ago | a clean ending 10 hours later | clean | clean |
| 50 hours ago | a clean ending 30 hours later | clean | no ending |
| 50 hours ago | a fix answer 2 hours later, replaced 30 hours later | no ending, replaced | no ending, not replaced |
| 50 hours ago | a clean ending 10 hours later, a fix answer 2 hours after that | no ending | no ending |
| 50 hours ago | a clean ending 10 hours later, replaced 2 hours after that | clean, not replaced | clean, not replaced |
| none | a clean ending 40 hours ago | listed apart | left out |

##### Example: a line from before and two starts in one second

- **GIVEN** a record with two `start` lines of one issue with the same `created_at` and different `run_id`s, one line without `event` and `run_id`, and one `fix` line of a run without a start, with 4 to fix
- **WHEN** `summary` reads it
- **THEN** it counts two starts, two runs without a recorded start and one ending, and shows the 4 to fix; a line with an unknown `event`, one with a `run_id` that is not text and a `start` without a readable time are counted as unreadable
