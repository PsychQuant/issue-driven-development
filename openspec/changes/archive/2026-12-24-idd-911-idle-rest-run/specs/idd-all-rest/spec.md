## MODIFIED Requirements

### Requirement: A rest run keeps its review flag

A rest run started with `--review` stops every issue at verified; a run that loses the flag merges and closes instead. The flag SHALL therefore live in the run state and reach the close stage without passing through anything a context compaction can lose.

`start` SHALL store the review flag of a new run. When it resumes a run, review is on when the stored run has it or this `start` gives it: the flag can be added to a run and cannot be dropped from it, and `start` SHALL say so when the two differ. Ending the run with `report` is the way to drop it. When `start` adds the flag to a run that has an issue in flight, it SHALL say that a close stage already running for that issue is not stopped by it: the close stage reads the flag once, when it starts. A state file that cannot be used does not lose the flag by being replaced: `start` does not replace such a file within 24 hours of its last write (requirement "Start prints the list and resumes an unfinished run").

`next` SHALL print the review flag of the run (`"review": "yes"` or `"no"`) with every issue it hands out, in flight or not. `idd-all` SHALL take the review flag of each issue from there.

The state of a rest run is below the directory the run was started in; the close stage of an issue runs in the directory of that issue. `close-stage.py init` SHALL take `--rest-root R` and `--rest-token K`, the directory the rest run was started in and the token of that run, for an issue of a rest run, and `--rest-root none --rest-token none` for any other run; both options are required, so that a value lost on the way is a usage error and not a run without its rest. With `R`, `init` SHALL refuse with a usage error, and write no run state, unless all of these hold (closed list): `--cwd`, as given and as its real path, is the place `R/.claude/worktrees/rest-<N>` of the issue `N`; the run at `R` can be read and has `N` in flight, recorded as made in that directory; and the directory is bound to the issue: its mark and its `origin` are those recorded with the issue (requirement "Each issue of a rest run runs in a directory of its own"). When all of them hold and `K` is not the token of the run, `init` SHALL exit with code 4 and write no run state; it SHALL compare the token before it refuses for the review flag, so that a session that was taken over gets code 4 whatever the review flag of the run has become. With `R`, `init` SHALL also refuse with a usage error when the path or the requested path it is given is not the path of the run at `R`, or the interaction is not the one that goes with it (`PR` unattended, `direct-commit` attended): an issue of a rest run runs on the path of its run. Before it checks any other option, `init` SHALL look at the place of `--cwd`: when `--cwd` is the directory that a rest run made for `N`, it SHALL hold the lock of that run and check the token it was given (`--rest-token`; none when that is `none` or missing) as every write of the close stage does, and SHALL exit with code 4 and write no run state when the token does not hold, with `--rest-root none` as with `R`. A usage error of its other options comes after that, so that a value lost on the way gets code 4 at that place. With `none`, `init` SHALL decide by the place of `--cwd` alone and SHALL NOT read the run of the issue that an earlier `init` recorded at `--cwd`, which it is about to replace: it SHALL refuse with a usage error, and write no run state, when `--cwd` is in the working tree of a rest run that has `N` in flight in a directory of its own, or in the directory of an issue of such a run other than the one it made for `N` (that one is refused with code 4, above). `--cwd` is in the working tree of the run at `R` when it is `R` or the top of the repository that holds it, as git names it, is `R`; and in the directory of an issue of that run when that top is `R/.claude/worktrees/rest-<M>`, whatever `M` is: a folder below either is in it too, and so is a path written with other letter case on a file system that does not tell letter case apart. `init` SHALL record `R` in the run of the issue, and no token. `run` SHALL stop without merging when that record names `R` and the run at `R` cannot be read, has ended, or does not have the issue in flight in that directory, bound to it: the review flag of the issue's rest run can no longer be read.

`run` SHALL take `--rest-token K`. When the record names `R`, `run` SHALL stop without merging when `--rest-token` is not given or `K` is not the token of the run at `R`: another session has taken the run over, and the issue is that session's. Right before it asks GitHub to merge, or pushes on the direct-commit path, `run` SHALL take the lock of the run at `R` (requirement "The commands of one rest run do not overlap") and read the run again, and SHALL stop without merging or pushing when it cannot get the lock within the wait, when `K` is no longer the token of the run, or when the run no longer has the issue in flight in that directory, bound to it. It SHALL hold the lock until the merge call or the push has returned: a `start --take-over` that comes meanwhile waits for it. `run` SHALL also stop without merging when the run at `R` was stopped (`stop`), both when it starts and when it reads the run again before the merge or the push: a stopped run hands out nothing, merges nothing more and pushes nothing more.

Every write the close stage makes to its own files at `--cwd` for an issue of a rest run SHALL be made while it holds the lock of that run, after it checked the token under that lock, so that a take-over cannot come between the check and the write. These writes are a closed list: `init` writing the run of the issue and removing the gate's answer file of an earlier one (#639); `gate` writing the round it judged into that run, removing its previous answer file and writing its answer file for the next block (`--write-answer`, #623), and `next` writing its fix answer there (the verify stop modes, #595); `run` removing the result of an earlier close stage and writing its own result; `reset` removing both, and the gate's answer file (#639). `gate` and `next` SHALL take `--rest-token K` for that: without the token of the run, `gate` records no round, leaves the previous answer file as it is, writes no answer file and is unparseable, and `next` records no fix answer and answers stop, so that the close stage merges no round a session that was taken over judged. (The fetches the close stage makes in the clone are git's writes to the clone, not to these files.) The token is checked for every issue the run made a directory for, whether it is in flight or recorded since: a session that was taken over writes nothing for its issue also after the session that holds the run recorded it, and `init` with `--rest-root none` writes nothing there either. The directory of an issue is that directory however its path is spelt: `--cwd`, or a folder above it, is compared with the place `R/.claude/worktrees/rest-<N>`, where `R` is the folder three levels above that folder, and that folder with the directory the run recorded for `N`, as folders (device and inode), so that a folder below the directory of an issue is in it, so that another letter case on a file system that does not tell letter case apart, or another path to the same folder, is the same directory and is refused the same way. For these checks a run is there as long as its state is there and can be used, however long ago it last wrote: it ends with its report, or when a new `start` replaces it (requirement "Start prints the list and resumes an unfinished run"). Its token SHALL hold for it, as it holds for the commands of `rest-queue.py` (one function of `reststate` decides that for both helpers), and a command without a token SHALL be refused in a directory it made, so that a run that has been idle for 24 hours does not have two writers. A token given for the directory of an issue whose run cannot be found there any more (it ended with its report, a new run replaced it, or its state cannot be read) is not the token of a run: the command SHALL refuse as for a token that is not the run's. Without a token the command is that of a run that names the issue (`/idd-all #N` in a directory a rest run left), and goes on.

`reset` SHALL also remove the gate's answer file of the issue, through the function the gate uses to remove it (#623, #639), and `reset --finish yes` SHALL clear as well the unattended marker of the directory, through the plugin's one implementation of the marker, while it holds both locks; with a token that is not the run's either removes and clears nothing.

`run` SHALL find a merge this run already made: when the result at `--cwd` was written by the same run (its `run_id`) and says `merged`, `run` SHALL keep it and answer merged without asking GitHub to merge again; when it says that a merge may have happened (`merge_attempted` true), `run` SHALL read that pull request, and answer merged when it is merged at the verified commit, or stop and keep the result when that cannot be read. When GitHub has the pull request merged at the verified commit but gives no merge commit yet, `run` SHALL read it again, as often and as long as it does after a merge it made, and only then stop, keep the result and say so. The result that `run` writes before it asks GitHub to merge SHALL hold what the result of a merge holds apart from the merge itself (the verify report, the base that was reviewed, CI, the in-scope LOW findings, the default branch and the proposed corrections), so that a merge found from it reports what a merge made without the interruption reports. A merge found this way whose result cannot be written is still answered merged, as a merge made in this call is. The close stage SHALL write each result in one step (a new file moved into place), so that no result is left half written. Only a result of another run, or one of this run that no merge was made for, is removed: a result that cannot be read is kept, and `run` stops without merging, since it may be the record of a merge. A command that cannot get the lock within the wait SHALL write nothing: `init` and `reset` exit with code 4, and `run` exits with code 3 without merging. The one exception is the result of a `run` that merged: it is written whatever the token is by then, because it records a merge made with the token of the run under its lock, and the confirmation of the close (`confirm-close`) reads it.

A session that was taken over writes nothing for the issue. `run` SHALL write nothing and remove nothing at `--cwd`, and exit with code 3 and say why, when it was given no token or a token that is not the token of the rest run that the record names or that has the issue in flight at `--cwd`. `close-stage.py reset --cwd D --issue N` SHALL take `--rest-token K`, and SHALL exit with code 4 and remove nothing when `D` is the directory of issue `N` that a rest run has in flight there and `K` is not the token of that run.

`close-stage.py init` records the run of one issue, and `close-stage.py run` merges when that record says review is off. `init` SHALL refuse to record review as off for an issue that a rest run with review on has in flight: it SHALL exit with a usage error and write no run state, so that `run` finds none and stops at verified. Its message SHALL name both ways out: give `--review yes`, or, when the issue was named by a person while that rest run is unfinished, end the rest run first. `run` SHALL stop without merging for an issue that such a run with review on has in flight, whatever the record of that issue says: the flag can be added to the run after `init` recorded the issue. `run` reads that state once, when it starts.

`close-stage.py rest-review --cwd C --repo O/R --issue N` SHALL print the reading as one word. This list is closed.

- `on`: the run of the issue at `C` names a rest root `R`, `C` is the place of `N` below `R`, and the run at `R` has review on and `N` in flight in `C`, bound to it.
- `off`: the run of the issue at `C` names a rest root whose run has review off and `N` in flight in `C`, bound to it; or it names none, or there is no run of the issue at `C`, and no rest run has `N` in flight in `C` or at `C`.
- `elsewhere`: the run of the issue at `C` names no rest root, or there is none, and a rest run has `N` in flight in a directory of its own, and `C` is in the working tree of that run or in the directory of one of its issues (as for `init` above). The pipeline of the issue then runs in the wrong place, or without its rest root.
- `unreadable`: the run of the issue names a rest root whose run cannot be read, has ended, or does not have `N` in flight in `C`, bound to it, or `C` is not the place of `N` below it; or the run of the issue names none, or there is none, and a state file of a rest run that was changed in the last 24 hours is not a usable state.

`rest-review` reads and takes no token. `init` with `--rest-root none` SHALL refuse as said above whatever the review value, and its message SHALL name the directory the issue runs in. `unreadable` does not change what `init` does. `run` SHALL stop without merging for `elsewhere` and for `unreadable`, and its reason SHALL say which. Phase 5 of `idd-all` SHALL take the review of a rest run from that command and from nowhere else, and SHALL treat every word other than `off` as review: the close stage stops at verified for it, so the body of the pull request does not promise a merge.

How long ago the rest run last wrote its state SHALL NOT matter when the run of the issue names its rest root (#911): the run writes its state at a start, a hand-out, a record and a stop, so nothing writes it while one issue is in flight, and the run is there until its report ends it or a new `start` replaces it, as it is for the token. The 24 hours count only where no run of the issue names a rest root: there a run that has written nothing for that long is over as far as this check goes, as it is for `start`, so that a run nobody ended does not keep an issue a person names from running. Whether a file at the place of a state can be read is decided in one place, for `rest-queue.py` and `close-stage.py` alike (`scripts/lib/reststate.py`): both open a state file through one function that does not follow a symbolic link, does not wait on a file that is not a regular file (a FIFO), accepts only a regular file and takes the age from the file itself; neither reads a state file or a state folder that is a symbolic link; and a file that `start` stops on is a file whose review flag the close stage does not take either, however its `review` entry reads. A state file that is a symbolic link counts as a file that cannot be used: one changed in the last 24 hours makes `start` stop and the close stage stay at verified, and an older one is replaced by a new run.

The result file of the close stage SHALL be in one of five states (closed list): none; unreadable (it may be the record of a merge); pending (a merge may have happened and is not confirmed: `merge_attempted` is true and the status is not `merged`; `run` prints and writes such a result with the status `merge-unconfirmed`); merged; other. One rule SHALL decide whether a result may be removed or replaced, for `init`, `reset` and `run` alike: a pending or unreadable result is kept. `run` SHALL settle a pending result of any run of the issue by reading its pull request: merged at the commit it names, with a merge commit, makes it merged (and this call answers it); not merged makes it removable; merged at another commit, unreadable, or merged without a merge commit after the reads a merge of its own makes, keeps it pending and stops with the status `merge-unconfirmed`. `run` SHALL read a result only when the run of the issue at `--cwd` is one of the repository and the issue it is given. A merge is closed by the session it was answered to first: `run` SHALL write, with a merged result, to whom it answered (the token, or none), and SHALL answer a later call from that result with `closes` true only for the same token (or no token, for a run that names the issue); a call with another token gets `closes` false, and `idd-all` then neither closes the issue nor deletes the branch with it. In rest mode it then runs `settle-merge` with the token of the run, which takes the close over when the earlier session has stopped and the issue is open; a run that names the issue says that the session the merge was answered to closes it. In a rest run, `reset` SHALL remove nothing when it cannot hold the lock of the issue as well as the lock of the run.

The right to close a merge SHALL be claimed once, under the lock of the run: `run` writes a merged result, and the session it answers, only when no merged result answered to another session is there; otherwise its answer has `closes` false. A merged result answered to another session is not removable: `reset` keeps it, and the run of the issue with it, for the session that closes the issue. When `reset` keeps a result that may record a merge, it SHALL keep the run of the issue too: settling the result needs both. The result written before the merge call SHALL name its repository and issue, and `run` SHALL settle a pending result only for those; one of another repository or issue is kept. A pending result is removable only when GitHub reads the pull request as `OPEN` or `CLOSED`; any other state, or none, keeps it pending. A `run` given a repository or an issue that the run of the issue at `--cwd` is not of SHALL write no result.

An answer of `run` SHALL have `closes` true only when the claim is on disk: when the merged result cannot be written, or the lock of the run cannot be taken to write it, the answer is still merged and has `closes` false. `init` SHALL write no run state, exit with code 3 and change nothing when the result at `--cwd` is a merged one answered to another session: that session closes the issue with both. A result that may record a merge (pending, or one that cannot be read) is kept by `init` together with the run it goes with: `init` writes no run state, exits with code 3 and names `close-stage.py settle-merge`, which settles it by its pull request. After the rest run ended (its report deleted its state), `run` without a token at the directory of the issue SHALL settle a pending result that the clean-up kept, by its pull request, as for any run; with the token of the ended run it is refused.

`close-stage.py settle-merge --cwd C --repo O/R --issue N [--rest-token K] [--merged-branch delete|keep]` SHALL settle what an earlier close stage left at `C`, under the lock of the run when the folder belongs to one, and SHALL NOT merge anything (#668). Its answers are a closed list of four: `none` (no result that may record a merge; nothing changes), `not-merged` (the pull request of a pending result is open or closed: the result and the run it goes with are removed, under the lock of the issue), `merged` (with `closes` and `claim` as `run` gives them), each with code 0; and `unsettled` with code 3 (what `run` cannot settle either, or a result of another repository or issue: everything is kept). It SHALL write or remove nothing, and answer `unsettled`, when the result or the run of the issue is no longer the one it read before it asked GitHub: it looks again under the lock under which it writes. It SHALL refuse a token as `init` does, with code 4, also when the lock of the run cannot be opened. `run` SHALL likewise keep a result that changed since it read it, and stop: also when it found the merge and would write it over that result. A merged result answered to another session SHALL be handed to the caller, which then holds the close, only when the caller gives the token of the run and GitHub reads the issue as open: a claim says that a session once had the close, and an open issue that this session did not make it. Otherwise the answer is `claim` `other` and the result is as it was. That the earlier session has stopped is what a person makes sure of before a take-over ("What a rest run does not guard against", 6): `settle-merge` cannot tell. With `--merged-branch keep`, a merge this call closes keeps its branch whatever the record of the earlier run says, also when the merge was answered to this caller before; with `delete` the record decides.

A merged answer of `run` SHALL say whose its close is, in `claim`: `mine` (this call holds it, `closes` true), `other` (it was answered to another session: in rest mode `settle-merge` can take it over, see requirement "idd-all runs rest mode as a loop over the single-issue pipeline"), or `unwritten` (the claim could not be written: nobody holds it, and `run` again claims it). `idd-all` SHALL hand over each as what it is: the hand-over to another session only for `other` in a run that names the issue.

#### Scenario: the flag is printed for an issue in flight

- **WHEN** a run started with `--review yes` handed out #5 and `next` is called again before an outcome is recorded
- **THEN** `next` prints #5 with `in_flight` true and `"review": "yes"`

##### Example: the review flag across a resumed run

| the unfinished run was started with | this start gives | review of the run afterwards | start says the flag differs |
| --- | --- | --- | --- |
| `--review yes` | `--review yes` | yes | no |
| `--review yes` | `--review no` | yes | yes |
| `--review no` | `--review yes` | yes | yes |
| `--review no` | `--review no` | no | no |

- **GIVEN** a run state less than 24 hours old that was started as the first column says, and candidate #5
- **WHEN** `start --path PR` runs with the flag of the second column, and then `next`
- **THEN** `next` prints the review of the third column, and `start` printed a line about the flag exactly when the fourth column says yes

##### Example: the close stage cannot be told that review is off

| the rest run at `T` | `init --issue 5` runs in | `--rest-root` | `--review` | exit | a run state for #5 exists there |
| --- | --- | --- | --- | --- | --- |
| review on, #5 in flight | the directory of #5 | `T` | `no` | 64 | no |
| review on, #5 in flight | the directory of #5 | `T` | `yes` | 0 | yes |
| review off, #5 in flight | the directory of #5 | `T` | `no` | 0 | yes |
| review off, #5 in flight | the directory of #5 | `none` | `no` | 4 | no |
| review off, #5 in flight | `T` | `none` | `no` | 64 | no |
| review on, #5 in flight | `T` | `none` | `yes` | 64 | no |
| review on, #9 in flight | `T` | `none` | `no` | 0 | yes |
| none | `T` | `none` | `no` | 0 | yes |
| none | `T` | `T` | `no` | 64 | no |

- **GIVEN** a repository at `T` with the rest run of the first column
- **WHEN** `close-stage.py init` runs for issue 5 with `--cwd` as the second column says and the `--rest-root` and the review value of the next two columns, `--rest-token` the token of the run where `--rest-root` is `T` and `none` where it is `none`, and otherwise valid arguments
- **THEN** the exit code and the run state of #5 are those of the row; in the rows that give `none` with #5 in flight and run in `T` the message names the directory of #5

##### Example: init binds the issue to its directory

| after `next` handed out #5 at `T` | `init --issue 5` in the directory of #5 with | exit | the run of #5 there afterwards |
| --- | --- | --- | --- |
| nothing | `--rest-root T` and the token of the run | 0 | names `T` |
| nothing | `--rest-root T` and another token | 4 | none |
| the directory of #5 was moved away and another clone of the same `origin` was put at its place | `--rest-root T` and the token of the run | 4 | none |
| `origin` of the directory of #5 was set to another URL | `--rest-root T` and the token of the run | 4 | none |
| a folder `U` outside `T` is given as `--rest-root` | `--rest-root U` and the token of the run | 64 | none |
| an `init --rest-root T` succeeded | `--rest-root none` | 4 | names `T` |

- **GIVEN** a run at `T` with candidate #5, and what the first column says
- **WHEN** `close-stage.py init` runs for issue 5 in the directory of #5 with the options of the second column and `--review no`
- **THEN** the exit code and the run of #5 in that directory are those of the row

##### Example: the close stage sees a rest run from anywhere in its working tree

| `--cwd` of `init --issue 5 --rest-root none` and of `rest-review --issue 5` |
| --- |
| `T/sub`, a folder below the top `T` |
| `T/.claude/worktrees/rest-5/sub`, a folder below the directory of #5 |
| `T/.claude/worktrees/rest-9`, the directory of #9, which the run recorded before it handed out #5 |
| `T` written with other letter case, on a file system that does not tell letter case apart |

- **GIVEN** a rest run at `T` with review on in which #5 is in flight, and the folder of the row
- **WHEN** `close-stage.py init` with `--rest-root none --rest-token none --review no` and `close-stage.py rest-review` run for issue 5 with that folder as `--cwd`
- **THEN** `init` exits 64 (4 in the rows of the directory of an issue the run made or a folder below it, where the one decision comes first) and writes no run state there, and `rest-review` prints `elsewhere`

##### Example: a session that was taken over writes nothing for its issue

- **GIVEN** a rest run at `T` in which #5 is in flight, an `init --rest-root T` for #5 that succeeded in its directory, a result file of an earlier close stage of #5 there, and then a `start --take-over`
- **WHEN** `close-stage.py reset` and `close-stage.py run` for #5 run in the directory of #5 with the token of the start before the take-over, and `reset` once without a token
- **THEN** `reset` exits 4 both times; `run` exits 3 and says that another session has taken the rest run over; and the run state and the result file of #5 there are as they were

##### Example: an issue of a rest run runs on the path of its run

| the run at `T` is on | `--path` | `--requested-path` | `--interaction` | exit |
| --- | --- | --- | --- | --- |
| `PR` | `direct-commit` | `direct-commit` | `attended` | 64 |
| `PR` | `PR` | `direct-commit` | `unattended` | 64 |
| `PR` | `PR` | `PR` | `unattended` | 0 |
| `direct-commit` | `PR` | `PR` | `unattended` | 64 |
| `direct-commit` | `direct-commit` | `PR` | `attended` | 64 |
| `direct-commit` | `direct-commit` | `direct-commit` | `unattended` | 64 |
| `direct-commit` | `direct-commit` | `direct-commit` | `attended` | 0 |

- **GIVEN** a rest run at `T` on the path of the row in which #5 is in flight
- **WHEN** `close-stage.py init --rest-root T` with the token of the run runs for #5 in its directory with the options of the row
- **THEN** the exit code is that of the row, and it writes a run state only when it exits 0

##### Example: the close stage of a session that was taken over

| `close-stage.py run --issue 5` in the directory of #5 | it |
| --- | --- |
| with the token of the run | does not give the reason of the other rows |
| without `--rest-token` | exits 3, and its reason says that no token of the rest run was given |
| with the token of a `start` before a `start --take-over` | exits 3, and its reason says that another session has taken the rest run over |
| with the token of the run, while a `start --take-over` runs as the close stage waits for CI | exits 3 without asking GitHub to merge, and its reason says that another session has taken the rest run over |
| with the token of the run, while another command holds the lock of the run for longer than the wait | exits 3 without asking GitHub to merge, and its reason says that the lock of the rest run is held |
| with the token of the run, after the session that holds it called `stop` | exits 3, and its reason says that the rest run was stopped |
| with the token of the run, while `stop` runs as the close stage waits for CI | exits 3 without asking GitHub to merge, and its reason says that the rest run was stopped |

- **GIVEN** a rest run at `T` with review off in which #5 is in flight, an `init --rest-root T` for #5 that succeeded in its directory, and a pull request of #5 with a clean verify report and checks that pass
- **WHEN** `close-stage.py run` runs as the row says
- **THEN** it does what the row says

##### Example: review added while an issue is in flight

| the run is resumed with | `close-stage.py run` for #5 in its directory |
| --- | --- |
| `--review yes` | exits 3, and its reason says that the rest run has `--review` |
| `--review no` | does not give that reason |

- **GIVEN** a rest run started with `--review no` in which #5 is in flight, and a `close-stage.py init --rest-root T` for #5 with `--review no` that succeeded in the directory of #5
- **WHEN** `start --take-over` runs with the flag of the first column, and then `close-stage.py run` for #5 with the token that `start` printed
- **THEN** the close stage does what the row says

##### Example: gate records a round of a rest issue only with the token of the run

- **GIVEN** a rest run at `T` with review off in which #7 is in flight, an `init --rest-root T` for #7 that succeeded in its directory, and a pull request of #7 with a clean verify report and checks that pass
- **WHEN** `close-stage.py gate` runs for #7 in its directory with a token that is not the run's, and then `gate` and `run` with the token of the run
- **THEN** the first `gate` exits 2, says that the round record could not be written, and the run of #7 holds no round; with the token, the round is recorded and `run` merges

##### Example: the close stage writes under the lock of the run

| while another command holds the lock of the run at `T` | the command | afterwards |
| --- | --- | --- |
| for longer than the wait | `init --rest-root T` for #5 in its directory | it exits 4, and no run of #5 is there |
| for longer than the wait | `reset` for #5 in its directory, with the token of the run | it exits 4, and the run and the result of #5 there are as they were |
| for longer than the wait | `run` for #5 in its directory, with the token of the run | it exits 3, and the result of an earlier close stage of #5 there is as it was |
| no command; `init --rest-root T` for #5 is made to wait after it checked the token, holding the lock, and a `start --take-over` starts meanwhile | `init` | `init` exits 0 and writes the run of #5, and the take-over ends after it |

- **GIVEN** a rest run at `T` in which #5 is in flight, run with a wait of a few seconds for the lock (test hook `IDD_REST_LOCK_WAIT`), and for the `reset` and `run` rows an `init --rest-root T` for #5 that succeeded and a result file of an earlier close stage of #5
- **WHEN** the command of the row runs as the row says (test hook `IDD_REST_SLEEP_LOCKED`)
- **THEN** the outcome is that of the row

##### Example: the close stage finds the merge it already made

| the result of the earlier `run` of this run | the second `run` |
| --- | --- |
| `merged` | answers merged, asks GitHub to merge nothing, and the result is as it was |
| `stopped` with `merge_attempted` true, and the pull request merged at the verified commit | answers merged and asks GitHub to merge nothing |
| `stopped` with `merge_attempted` true, and the pull request open | goes through its checks and merges |
| `merged`, written by another run (another `run_id`) | does not answer merged from it |
| `stopped` with `merge_attempted` true, and the pull request cannot be read | stops (exit 3), asks GitHub to merge nothing, and the result is as it was |
| `stopped` with `merge_attempted` true, written before the merge call of a `run` with a verify report and a proposed correction, and the pull request merged at the verified commit | answers merged with that verify report and that proposed correction |
| `stopped` with `merge_attempted` true, and the pull request merged at the verified commit, its merge commit given only at the second read | answers merged with that merge commit and asks GitHub to merge nothing |
| `stopped` with `merge_attempted` true, and the pull request merged at the verified commit without a merge commit yet, read after read | stops (exit 3), says that GitHub gives no merge commit yet, asks GitHub to merge nothing, and the result is as it was |
| a file that is not JSON | stops (exit 3), asks GitHub to merge nothing, and the result is as it was |
| `merge-unconfirmed`, written by another run, and the pull request merged at its commit | answers merged, with `closes` true, and asks GitHub to merge nothing |
| `merge-unconfirmed`, written by another run, and the pull request open | goes through its checks and merges |
| `merged`, written by this run, answered to no token | answers merged with `closes` true |
| `merged`, written by this run, and `run` is given another `--repo` | does not answer merged from it, and the result is as it was |
| `stopped` with `merge_attempted` true, for another repository | stops (exit 3), asks GitHub to merge nothing, and the result is as it was |
| `stopped` with `merge_attempted` true, and the pull request read without a state | stops (exit 3), asks GitHub to merge nothing, and the result is as it was |

- **GIVEN** a run of issue #7 whose pull request has a clean verify report and checks that pass, and the result of the row at its `--cwd`
- **WHEN** `close-stage.py run` runs
- **THEN** it does what the row says

##### Example: init refuses an earlier token before it looks at the review flag

- **GIVEN** a rest run at `T` with review off, in which #5 is in flight, and then a `start --take-over --review yes`
- **WHEN** `close-stage.py init --rest-root T --review no` runs for #5 in its directory with the token of the start before the take-over
- **THEN** it exits 4 and writes no run state

#### Scenario: a rest run state that cannot be read stops the close stage

- **WHEN** #5 is in flight in a rest run, `close-stage.py init --rest-root T` for #5 succeeded in its directory, the rest run state is then overwritten with text that is not JSON, and `close-stage.py run` for #5 runs with the token of that run, and again without a token
- **THEN** both exit 3, merge nothing and write nothing, and the reason of each says that the state of the rest run is there but cannot be used (whose directory this is cannot be read)

##### Example: the review flag of a rest run has one reader

| the state file of the rest run at `T` | the run of #5 in its directory | `close-stage.py rest-review --issue 5` there |
| --- | --- | --- |
| none | none | `off` |
| written by `start --review yes` and `next`, #5 in flight | recorded with `--rest-root T` | `on` |
| written by `start --review no` and `next`, #5 in flight | recorded with `--rest-root T` | `off` |
| written by `start --review no` and `next`, #5 in flight | none | `elsewhere` |
| a usable state with review on and #5 in flight, last written 25 hours ago | recorded with `--rest-root T` | `on` |
| a usable state with review off and #5 in flight, last written 25 hours ago | recorded with `--rest-root T` | `off` |
| the same two states | none; asked at `T` | `off` |
| written an hour ago, review `false`, #5 in flight, without its `version` | recorded with `--rest-root T` | `unreadable` |
| the same without its `path` | recorded with `--rest-root T` | `unreadable` |
| the same without its `default` | recorded with `--rest-root T` | `unreadable` |
| written just now, not JSON | recorded with `--rest-root T` | `unreadable` |
| a symbolic link to a usable state with review off and #5 in flight | recorded with `--rest-root T` | `unreadable` |
| deleted by `report` after the run of #5 was recorded | recorded with `--rest-root T` | `unreadable` |
| written by `start --review no` and `next`, #5 in flight; the directory of #5 then moved to `U` with a symbolic link to `U` at its place | recorded with `--rest-root T`, asked in `U` | `unreadable` |
| a FIFO | none | returns `unreadable` without waiting |

- **GIVEN** the state file and the run of #5 of the row, the run of #5 written by `close-stage.py init --review no` before the state file was brought into the state of the row
- **WHEN** `rest-review` runs in the directory of #5 (or where the row says); and, for the rows with `version`, `path` and `default` missing, `rest-queue.py start` at `T` and `close-stage.py run --issue 5` in the directory
- **THEN** `rest-review` prints the word of the row; for those three rows `start` exits 3 and `run` stays at verified and says that the state of the rest run is there but cannot be used; `rest-review` at `T` prints `elsewhere` in the second and the third row; the line of `skills/idd-all/SKILL.md` that sets `REST_REVIEW` calls `close-stage.py rest-review`, and no line of the skill reads the state file of the rest run with `jq`; and that line together with the one after it, run as they are written with the review of the issue set to no, leave it at no for `off` and for no file, and make it yes for `on`, for `elsewhere` and for `unreadable`

##### Example: a run that is gone stops the close stage of a rest issue

| after `init --rest-root T` for #5 succeeded in its directory | `close-stage.py run` for #5 |
| --- | --- |
| nothing happens | does not give the reason of the other rows |
| the run is resumed with `--review yes` and ended with `report` | exits 3, and its reason says that the rest run of the issue cannot be found |
| the run is ended with `report`, and a new run hands out #9 | exits 3, and its reason says that the rest run of the issue cannot be found |

- **GIVEN** a rest run at `T` started with `--review no` in which #5 is in flight, and a `close-stage.py init --rest-root T` for #5 with `--review no` that succeeded in the directory of #5
- **WHEN** what the row says happens (a resumed run is taken over with `start --take-over`), and then `close-stage.py run` for #5 runs there with the token of the last `start`
- **THEN** the close stage does what the row says


##### Example: a result that may record a merge is kept

| the result of issue #7 | the command | the result afterwards |
| --- | --- | --- |
| `merge-unconfirmed` | `reset` | as it was, and so is the run of the issue |
| `merge-unconfirmed` | `init` | as it was, and so is the run of the issue: `init` exits 3 |
| `merge-unconfirmed` | `init` | as it was |
| a file that is not JSON | `reset` | as it was |
| `merged` | `reset` | removed |

- **GIVEN** a run of issue #7 and the result of the row at its `--cwd`
- **WHEN** the command of the row runs
- **THEN** the result is as the row says

##### Example: the session a merge was answered to closes it

- **GIVEN** a rest run at `T` in which #5 is in flight, `init` for #5 done in its directory with the token `K`, and a merged result of that run answered to `K`
- **WHEN** `close-stage.py run` runs with `K`, and, after a `start --take-over` that printed `L`, with `L`
- **THEN** both answer merged; with `K` `closes` is true, with `L` it is false

##### Example: a clean-up that cannot hold the lock of the issue removes nothing

- **GIVEN** a rest run at `T` in which #5 is in flight, `init` for #5 done in its directory, and the lock file of the issue made a folder, so that it cannot be opened
- **WHEN** `reset --finish yes` runs there with the token of the run
- **THEN** it exits 3 and the run state of #5 is still there

##### Example: the close of a merge is claimed once

| at the place of the result of #5 | the final write of `run`, answering the merge to `K` | afterwards |
| --- | --- | --- |
| a merged result answered to `L` | writes nothing, and answers `closes` false | the result answered to `L` is as it was |
| a pending result | writes the merged result answered to `K`, and answers `closes` true | the result says merged, answered to `K` |

- **GIVEN** a rest run at `T` in which #5 is in flight with `init` done in its directory, and the result of the row
- **WHEN** the final write of `close-stage.py run` (the one function every call of `run` ends with) runs for a merge answered to `K`
- **THEN** it does what the row says

##### Example: the clean-up keeps the merge another session closes

- **GIVEN** a rest run at `T` in which #5 is in flight, `init` for #5 done in its directory, a merged result there answered to `K`, and then a `start --take-over` that printed `L`
- **WHEN** `reset --finish yes` runs there with `L`
- **THEN** the result and the run of #5 are still there

##### Example: the close of a merge that could not be written

- **GIVEN** a rest run at `T` in which #5 is in flight with `init` done in its directory, and a pending result there
- **WHEN** the final write of `close-stage.py run` answers a merge to `K` and the merged result cannot be written
- **THEN** its answer is merged with `closes` false, and the pending result is as it was

##### Example: init keeps the merge another session closes

- **GIVEN** a rest run at `T` in which #5 is in flight, `init` for #5 done in its directory, a merged result there answered to `K`, and then a `start --take-over` that printed `L`
- **WHEN** `init` runs there with `L`
- **THEN** it exits 3, and the run of #5 and the result are as they were

##### Example: a merge left unconfirmed is settled after the run ended

- **GIVEN** a rest run at `T` in which #5 is in flight with `init` done in its directory, a pending result there for this repository and #5, then the clean-up `reset --finish yes` with `K`, `record` and `report`; and a pull request of #5 that GitHub reads as merged at the verified commit
- **WHEN** `close-stage.py run` runs in the directory of #5 without a token, and then again with `K`
- **THEN** the result and the run of #5 are still there before; without a token it exits 0 and answers merged with `closes` true; with `K` it exits 3

##### Example: the session that took the run over takes the close of one that stopped

| `settle-merge` with | issue #5 on GitHub | answer | the result |
| --- | --- | --- | --- |
| `L` | closed | merged, `closes` false, `claim` `other` | as it was |
| `K` | open | code 4 | as it was |
| no token | open | code 4 | as it was |
| `L` | open | merged, `closes` true, `claim` `mine` | answered to `L`; a later `run` with `L` answers `closes` true |

- **GIVEN** a rest run at `T` in which #5 is in flight with `init` done in its directory, a merged result there answered to `K`, and then a `start --take-over` that printed `L`
- **WHEN** `close-stage.py settle-merge` runs in the directory of #5 as the row says
- **THEN** it answers and leaves the result as the row says

##### Example: an earlier close stage is settled without a merge

| the result at `C` | its pull request on GitHub | answer of `settle-merge` | afterwards |
| --- | --- | --- | --- |
| none | (not read) | `none` | the run is as it was |
| pending | open | `not-merged` | the result and the run are gone, and `init` records a new run |
| pending | merged at the verified commit | `merged`, `closes` true | the result says merged |
| pending | merged at the verified commit, `--merged-branch keep` | `merged`, `closes` true | the run says to keep the branch |
| pending | cannot be read | `unsettled`, code 3 | the result and the run are as they were |
| pending, and another command writes a merged result while the pull request is read | open | `unsettled`, code 3 | that merged result and the run are there |
| pending, and another command writes another run there while the pull request is read; `--merged-branch keep` | merged at the verified commit | `unsettled`, code 3 | the pending result and that new run are as they were |

- **GIVEN** a run of an issue at `C` that no rest run made, whose record says to delete the branch, and the result of the row
- **WHEN** `close-stage.py settle-merge` runs there without a token
- **THEN** it answers as the row says, and no pull request is merged

#### Scenario: an issue in flight for more than a day is still the run's

- **WHEN** #7 is in flight in a rest run, `close-stage.py init --rest-root T` for #7 succeeded in its directory, and nothing has written the state of the rest run for more than 24 hours
- **THEN** the close stage goes on as it does within the 24 hours: it reads the review flag of the run, and it merges only with the token of the run

##### Example: the close stage of an issue in flight for 25 hours

| the rest run, last written 25 hours ago | the token given to `run` | `close-stage.py run` for #7 |
| --- | --- | --- |
| review off | the run's | merges |
| review on | the run's | exits 3, and its reason says that the rest run has `--review` |
| review off | the token of a `start` before a `start --take-over` | exits 3, and its reason says that another session has taken the rest run over |

- **GIVEN** a rest run at `T` in which #7 is in flight, an `init --rest-root T` for #7 that succeeded in its directory, and a pull request of #7 with a clean verify report and checks that pass; then the state of the rest run and the time of its file set to 25 hours ago, with what the row says
- **WHEN** `close-stage.py run` runs for #7 in its directory
- **THEN** it does what the row says

### Requirement: The commands of one rest run do not overlap

`rest-queue.py` `start`, `next`, `record`, `stop` and `report` SHALL each hold an exclusive lock on the file `idd-all-rest.lock` in the state folder of the run, from before they read the run state until after their last write. Without it, two sessions that call the helper for the same run at the same time each act on a state the other is about to replace: a `next` can hand out an issue whose directory the other `next` is making, and a `record` that read the state before a `start --review yes` can write review off again. The lock file SHALL be opened without following a symbolic link. A command that finds the lock held SHALL wait for it, at most 30 seconds, and SHALL then exit with code 4 and a reason line that says another rest command for this run is going on and that two sessions are not to run the same rest run. Code 4 means that another session has this run, or may have it: the lock is held, a token is not the run's, or `start` without `--take-over` found an unfinished run. It is not a failure of the run: `idd-all` SHALL end the invocation and SHALL NOT call `stop` or `report`, which would end the run of the other session, and SHALL NOT call `next` again. `here`, `where`, `list` and `close-stage.py rest-review` read and do not take the lock; the close stage takes it for each write it makes for an issue of a rest run and right before the merge or the push (requirement "A rest run keeps its review flag"). Both helpers take the lock through one function.

A run is run by one session: the one that holds its token (requirement "Start prints the list and resumes an unfinished run"). Every command of `rest-queue.py` other than `args`, `list`, `start` and `dirs` — `next`, `where`, `here`, `recheck`, `record`, `stop` and `report` — SHALL be given the token as `--token`, and SHALL exit with code 4 and change nothing when it is not the token of the run. `dirs` takes no token because it reads no run state and changes nothing (requirement "The directories of issues can be listed for a person"). So SHALL `close-stage.py init` with a rest root, and `close-stage.py reset` in the directory of an issue that a rest run made; `close-stage.py run` for such an issue, or for an issue whose record names a rest root, SHALL stop without merging or pushing and write nothing; and `close-stage.py gate` and `close-stage.py next` SHALL write nothing into the run of such an issue, and `close-stage.py settle-merge` SHALL settle nothing there and exit with code 4 (requirement "A rest run keeps its review flag"). These are the commands that change a rest run or what the close stage holds or does for an issue of one. `close-stage.py rest-review` only reads the state of a rest run and prints a word, and `init` and `run` read it to refuse: they take no token for that. `close-stage.py place --cwd C [--issue N] [--rest-token K]` only checks: it SHALL exit 4, and say why, where `init`, `reset`, `gate` and `run` would refuse at `C` (requirement "One decision says who may write in the directory of an issue"; without `--issue` the issue is not known), and 0 otherwise; it writes nothing. `close-stage.py confirm-close` and `close-stage.py delete-branch` (#644) act on a merge that `run` made with the token of the run, holding its lock: they take no token, and the session that made the merge finishes it, as it runs `/idd-close` (requirement "idd-all runs rest mode as a loop over the single-issue pipeline"). A command that only refuses or reports does not need the token; every command of either helper is in one of these lists, which are closed, and a check of this capability SHALL find a command that is in none. Both helpers SHALL compare a token in one function. `start --take-over` is the only way to take a run over; the session that had it ends its invocation at its next command.

#### Scenario: a second command waits for the first

- **WHEN** a `next` holds the lock and another `next` for the same run starts
- **THEN** the second waits, and when the first has handed out #5 the second prints #5 with `in_flight` true and removes nothing

##### Example: two sessions at the same run

| while the first command holds the lock | the second command | afterwards |
| --- | --- | --- |
| `next`, which hands out #5 and, still holding the lock, waits while `notes.txt` is written into its directory (test hook `IDD_REST_SLEEP_AFTER_MAKE`) | `next`, started before `notes.txt` is written | the second prints #5 with `in_flight` true; `notes.txt` is still there |
| `record --issue 5`, held for a second after it read the run state | `start --review yes` | the run state has review on |
| a lock held for longer than the wait | `next` | the second exits 4; its reason line says another rest command for this run is going on; the run state is unchanged |

- **GIVEN** a run at `T` with candidates #5 and #9, run with a wait of a few seconds for the lock (test hook `IDD_REST_LOCK_WAIT`)
- **WHEN** the two commands of the row run at the same time
- **THEN** the outcome is that of the row

##### Example: a session that was taken over writes nothing, whatever became of the run

| what became of the run at `T` after #5 was handed out to the session that holds `K` | each command, given `K` |
| --- | --- |
| nothing: that session holds the run | goes on |
| taken over (`start --take-over`) | refused |
| taken over, and #5 recorded since | refused |
| taken over and stopped (`stop`) | refused |
| taken over and ended with `report` | refused |
| ended with `report`, and a new run that has not handed out #5 | refused |
| its state overwritten with text that is not JSON | refused |
| nothing, but the run has written nothing for 25 hours | goes on |

- **GIVEN** a rest run at `T` that `start` began, printing `K`, in which `next` handed out #5, `close-stage.py init --rest-root T` for #5 with `K` succeeded in its directory, that directory's state folder holds a result, a gate answer and the unattended marker, and #5 has a clean verify report of the commit `gate` is given, by the account of the session, posted after that `init` (`gate` reads the reports since the run of the issue began); then what the first column says
- **WHEN** each command runs with `K`, each from that same state, except that for `run` the result records a merge of pull request 9 that was not confirmed and GitHub reports that pull request merged: `next`, `where`, `record --issue 5`, `stop` and `report` of `rest-queue.py` at `T`, `here` in the directory of #5, and `init --rest-root T`, `reset --finish yes`, `gate --write-answer yes`, `run` and `place` of `close-stage.py` in the directory of #5
- **THEN** a refused command exits with a code other than 0 and changes nothing: the bytes of the run state at `T` and of every file in the state folder of the directory of #5 are those before it; a command that goes on is not refused for its token (it does not say that the token is not the run's, that no token was given, or that the run of the directory cannot be found) and does its work (#670): `next`, `where`, `stop`, `here`, `place` and `reset` exit 0, `reset` removing the result of #5; `init` exits 0; `record` exits 0 and records #5 as stopped; `report` exits 0 and removes the run state at `T`; `gate` exits 0, judges the report clean and records one round in the run of #5, of the commit it was given and of that report; and `run` exits 0, asks GitHub for pull request 9 and records the merge as `merged`, of pull request 9 at the verified commit, with the merge commit GitHub reports

##### Example: a run that names the issue goes on in a directory a run left

| what became of the run at `T` | `init --rest-root none`, `reset --finish yes`, `gate --write-answer yes`, `run` and `place` of `close-stage.py`, without a token, in the directory of #5 |
| --- | --- |
| nothing: a session holds the run and has #5 in flight | refused |
| a session holds the run, and #5 was recorded since | refused |
| a session holds the run, and #5 was recorded since; the command runs in a folder below the directory of #5 | refused |
| nothing, but the run has written nothing for 25 hours | refused |
| ended with `report` | goes on |
| ended with `report`, and a new run that has not handed out #5 | goes on |

- **GIVEN** the rest run of the example above, then what the first column says
- **WHEN** each command of the second column runs without a token (as `/idd-all #5` runs them in that directory), each from that same state
- **THEN** a refused command exits with a code other than 0 and changes nothing in the state folder of the directory of #5; a command that goes on is not refused for a token; `init`, `reset`, `gate` (a clean report is there) and `place` exit 0, and `run` after that `init` gets to its own guardrails

##### Example: the lock of the run that made the directory cannot be opened

| `close-stage.py init` in the directory of #5 | exit |
| --- | --- |
| `--rest-root none`, without a token | 4, and it says to end the invocation |
| `--rest-root T`, with the token of the run | 3 |
| `--rest-root none`, without a token, after the run was reported and a new run began that did not hand out #5 | 3 |

- **GIVEN** a rest run at `T` with #5 in flight, and the lock file of the run made a folder, so that it cannot be opened
- **WHEN** `init` runs as the row says
- **THEN** it exits with the code of the row, and nothing in the state folder of the directory of #5 changes

##### Example: another spelling of the directory of an issue is the same directory

| the directory of #5 given as | each command |
| --- | --- |
| its path with `.claude` in other letter case, on a file system that does not tell letter case apart | refused |
| its path with `T` in other letter case, on a file system that does not tell letter case apart | refused |
| its path through `/System/Volumes/Data`, on macOS | refused |

- **GIVEN** the rest run of the example above, taken over (`start --take-over`) after #5 was handed out to the session that holds `K`; and the same run not taken over, with #5 in flight
- **WHEN** `init --rest-root T`, `reset --finish yes`, `gate --write-answer yes` and `run` of `close-stage.py` run with `K` in the run that was taken over, and `init --rest-root none` and `reset --finish yes` run without a token in the run that was not, each from that same state, in the directory of #5 given as the row says (a row that the system cannot spell is skipped, and says so)
- **THEN** each command exits with a code other than 0 and changes nothing in the state folder of the directory of #5

##### Example: every command of a run takes its token

- **GIVEN** a run at `T` in which #5 is in flight, and the commands that `rest-queue.py` and `close-stage.py` dispatch, read from the helpers themselves
- **WHEN** every command of `rest-queue.py` other than `args`, `list`, `start` and `dirs` runs with a token that is not the run's, and once without a token; and `close-stage.py init --rest-root T` for #5 in its directory runs with a token that is not the run's
- **THEN** each exits 4 with a token that is not the run's, and with a usage error without one; the bytes of the run state are those before; every command of `rest-queue.py` is `args`, `list`, `start`, `dirs` or one of the commands that take a token; and every command of `close-stage.py` is `init`, `run`, `reset`, `gate`, `next`, `settle-merge`, `push`, one of the commands that do not change what the close stage holds for an issue of a rest run (`rest-review`, `pr-check`, `place`), or one of the commands that act on a merge the close stage already made (`confirm-close`, `delete-branch`)
