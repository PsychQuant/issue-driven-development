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

`close-stage.py settle-merge --cwd C --repo O/R --issue N [--rest-token K] [--merged-branch delete|keep]` SHALL settle what an earlier close stage left at `C`, under the lock of the run when the folder belongs to one, and SHALL NOT merge anything (#668). Its answers are a closed list of four: `none` (no result that may record a merge; nothing changes), `not-merged` (the pull request of a pending result is open or closed: the result and the run it goes with are removed, under the lock of the issue), `merged` (with `closes` and `claim` as `run` gives them), each with code 0; and `unsettled` with code 3 (what `run` cannot settle either, a result of another repository or issue, or a result that may record a merge in the directory of a rest run that has recorded the issue or was stopped: everything is kept). In that last case `push` refuses too, and the reason SHALL name `/idd-close` for a pull request that is merged; the run of a directory that is over, or that no rest run made, does not stop it (#761). It SHALL write or remove nothing, and answer `unsettled`, when the result or the run of the issue is no longer the one it read before it asked GitHub: it looks again under the lock under which it writes. It SHALL refuse a token as `init` does, with code 4, also when the lock of the run cannot be opened. `run` SHALL likewise keep a result that changed since it read it, and stop: also when it found the merge and would write it over that result. A merged result answered to another session SHALL be handed to the caller, which then holds the close, only when the caller gives the token of the run and GitHub reads the issue as open: a claim says that a session once had the close, and an open issue that this session did not make it. Otherwise the answer is `claim` `other` and the result is as it was. That the earlier session has stopped is what a person makes sure of before a take-over ("What a rest run does not guard against", 6): `settle-merge` cannot tell. With `--merged-branch keep`, a merge this call closes keeps its branch whatever the record of the earlier run says, also when the merge was answered to this caller before; with `delete` the record decides.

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
| `L`, and the run was stopped | open | `unsettled`, code 3 | as it was |
| `L`, and the run recorded #5 | open | `unsettled`, code 3 | as it was |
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


<!-- @trace
source: idd-583-rest-direct-commit
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/rest-queue.py
  - plugins/issue-driven-dev/references/parallel-orchestration.md
  - plugins/issue-driven-dev/CLAUDE.md
  - plugins/issue-driven-dev/README.md
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/references/batch-and-cluster.md
  - plugins/issue-driven-dev/references/pr-flow.md
  - docs/commands.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/scripts/lib/reststate.py
  - docs/workflows.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh
  - plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

### Requirement: Open pull requests are handled before the issues

A rest run SHALL handle the open pull requests of the repository before it begins an issue that has none (#940). It SHALL NOT have a merge of its own: `next` hands a pull request it may take over out as the one issue that pull request declares, in a directory of its own like every other issue, with `pr` (its number) and `resume_branch` (its branch) beside `next`, also when that issue is in flight. `idd-all` then runs the pipeline of that issue on that branch from the verify step: it brings the branch up to the default branch, verifies, fixes findings on the branch and verifies again within the limits of any run, pushes the branch and refreshes the text of the pull request, and the close stage merges it, with every guardrail it has for any other issue and the ones below, or stops. `idd-all` SHALL NOT diagnose or implement such an issue; before the verify step it SHALL run `rest-queue.py recheck` for it, as before the implementation of any other issue.

Which pull requests a run takes over SHALL be decided by `rest-queue.py`, in ascending order of their numbers. It takes one over only when all of these hold; the list is closed:

1. The run is on the PR path. The branch of the pull request is in this repository, its base is the default branch, and no other open pull request from this repository has that branch as its base.
2. It is not a draft, and the account that runs the session opened it. A pull request of any other account is for a person, also when that account can write: the close stage does not merge it. No account and no team is asked for a review, nobody but this account is assigned, and it has no label, whoever set it.
3. Neither its title nor its text leaves the merge to a person (the next two paragraphs).
4. Its text declares exactly one issue (the declared layer of `scripts/lib/issuerefs.py`), no line of it declares one with a closing keyword, and its branch is that issue's own by the rule the push goes by (`is_own` of `scripts/lib/branchname.py`): `idd/<N>`, or `idd/<N>-` with nothing or with letters, digits, `.`, `_` and `-` after it. `idd/<N>-` alone is the name an earlier version gave to an issue whose title has no English letter or digit (#935).
5. That issue is open and its class is `candidate` or `verified`: an issue with a pull request that was not merged stands at verified for that reason.
6. The checks of the close stage of who touched the pull request, of the authors of the issue, of the confirmed intent and of the premise (`scripts/lib/intent.py`) pass now, in the same functions: no person reviewed the pull request, commented on it or changed it. A review by a bot that asks for changes, and was not dismissed, holds it back too; every other review or comment of a bot does not.
7. Nobody said or changed anything about the issue that the pull request may not know: since the pull request was opened, or since the newest trusted Diagnosis when that is older, no other account but a bot commented on it, edited a comment or the text, or changed its title, its labels or its state; no comment of another account was deleted since then, or since the earliest trusted Diagnosis still on the issue, as in the close stage; and this account posted or edited no comment on it other than those the pipeline posts by itself (a Diagnosis, an Implementation Plan or Implementation Complete, the tasks of its change, a verify report or the pointer to one, a CI gate record, the dashboard, the follow-up table). A comment of `idd-comment`, one that opens with a heading that begins with `## Diagnosis`, the note that a plan was aborted (`## Plan Aborted`) and the change an earlier run left open (`## Open change`) hold what a person decided, so each counts only from the opening of the pull request on. A person may use the same account; a comment of theirs in the form of one of the pipeline's, and their edit of the text of the issue or of the pull request, cannot be told from the skills' own.
8. GitHub says of every commit it would bring in that this account is its author, and its committer or GitHub itself (`web-flow`). A commit GitHub names no account for is another person's.
9. Nothing that can be seen now would stop the close stage later: every commit names the issue or brings nothing of its own, none has a close keyword next to an issue reference, `.github/workflows` and `.github/actions` are not changed, no workflow publishes on a push to the default branch, that branch has no merge queue, and `pr-check` does not ask a person (a CODEOWNERS file, an account mentioned in the title or the text, a close keyword there). The functions are those of `close-stage.py`.
10. GitHub says that it can be merged without a conflict, asked again a few times while GitHub has not worked it out.
11. The existing-work check answers `resume` for the issue and finds no other pull request and no other branch. A pull request that the Current Status of the issue names (E7) is another one, unless the author of the issue cannot write to the repository. The check is asked to read up to 1000 pull requests of each of its two lists; when a list is longer and the rest of it could hold work on the issue, the pull request is left for a person with that reason.
12. Its branch on `origin` is at the commit the list named.
13. In the repository at `--cwd` nothing says that someone works on the issue: no working tree has a branch of the issue checked out; no local branch of the issue, and no commit of it on another local `idd/` branch, holds a commit that the pull request does not have; nothing is at the place of the directory of the issue, or of a clone `idd-implement` made for it, in the main working tree or where `idd-clone.py create --dir` recorded it (`idd-clone-places`); no clone of the issue is recorded that is not at its place now, because it may have been moved with commits that are nowhere else; and no record of an `/idd-all` run of the issue is there that is less than 24 hours old and has no result. When the record of those clones cannot be read, the pull request is left for a person. A run on another machine is not seen; there the merge at the verified commit only, and a push that never overwrites a commit, protect its work.
14. No record says that its head commit failed its CI: such a commit is run again only when a person asks for it (#517), and nobody asked here. The records are: in the state folder of each working tree of the repository at `--cwd`, the failures in the run state of the issue, its result when it names this commit as one that failed (`ci_failed_commit`) or names none and says that a person has to ask (`rerun` is `person`), and what the CI gate stored for this commit; and the newest trusted comment on the issue that opens with `## Local CI:` and names this commit, when it says anything but `pass`. A record that is there and cannot be read holds the pull request back.

The title of a pull request leaves the merge to a person when it holds `WIP`, `DNM`, `do not merge` or `don't merge` as words of their own, or `Draft` or `Hold` as a tag: in brackets, or at the beginning with a colon after it (or alone). Letter case, full-width punctuation and the form of the apostrophe do not count. The list is closed (`scripts/lib/openpr.py`).

The text of a pull request leaves the merge to a person when it holds one of these, without regard to letter case and line breaks: `this run carries --review`, `a Claude Code cloud session: it never merges`, `will not merge this PR`, `a person decides`, `ready to merge`; or a line that begins with `Verify gate` and says neither that `/idd-all` merges the pull request next nor that a later rest run may fix the findings on this branch and merge it. The list is closed (`scripts/lib/openpr.py`). It covers what `idd-all` writes now, what its earlier versions wrote, and what `idd-implement` and `idd-all-chain` write; a text of an earlier version that a run with `--review` could have written is left for a person as well. `idd-all` SHALL write the sentence about a later rest run only when the gate says `not_clean`, the run has no stop mode and no `--review` and is not in a cloud session, and the report has no finding that waits for a decision, no Rejected finding, no serious Follow-up and no process gap. It SHALL write the words about `--review` or the cloud session into every pull request of such a run, whatever the verify gate said. A person who asks for a wait in other words is not understood: a draft, a label or a comment on the pull request holds it back.

Rule 1 as to the branch and the base, rules 2, 3, 7, 8 and 14, rule 6 as to who touched the pull request, and the answer of `pr-check` SHALL hold again when the close stage begins and right before the merge, with the same functions and counted from the same time, which the run state keeps with the issue; a pull request that `pr-check` asked about is not merged. For rule 14 the close stage reads the state folder of its own directory and that of the working tree the run was started in, and the result an earlier close stage of the run left: a failure of this very run counts, and the result keeps naming the commit whatever a later call stops on. The run SHALL go on only with the pull request that was handed out. `close-stage.py push` SHALL push only while that pull request is open, rule 1 as to the branch and the base, rules 2, 3 and 7 and rule 6 as to who touched the pull request hold, and its branch is on `origin` at a commit that is part of what is pushed, and SHALL have git hold the push to that commit (a lease; since the commit is part of what is pushed, nothing is overwritten); `close-stage.py run` SHALL merge only when it is the one open pull request from its branch. Neither SHALL open a pull request for such an issue or make its branch again: the issue stops with the reason.

`next` SHALL write every other open pull request into the run state with the reason a person is needed as soon as it is known, print it on standard error, and go on: it does not stop the run, and its issue is recorded as existing work when its turn comes. A later `next` of the run SHALL NOT judge such a pull request again and SHALL make no read for it, unless the list of the open pull requests says that it has another head commit or was updated since; `start` names it with that reason. A pull request that this run took over is not taken over again. When none is left to take over, this part of the run is over for good: a pull request opened later is not looked at, and the first other issue is handed out in a clone of the default branch as `origin` has it then, with every pull request merged before.

The list of the open pull requests SHALL be read page by page to its end. When it, or an answer that decides about one of them, cannot be read, `start` SHALL begin no run and `next` SHALL hand out nothing and record nothing but the pull requests it had left for a person before that read, each with code 3: what could not be read is never taken for no pull request, nor for a reason to leave one. A read that failed inside the existing-work check, which is every entry of its `errors` that is not in its `limits`, is such an answer; the limits are not.

`start` SHALL print, before any issue is handed out, how many pull requests are open that this run has not had yet, which of them it takes over unless a check at its turn finds a reason not to, and each other one with its reason.

A run whose state does not say anything about the open pull requests was begun by an earlier version of this helper. It SHALL go on with the issues as it began, and `start` SHALL say so when it resumes it; the version of the state is the same.

In rest mode the text of a pull request that is open already SHALL be kept when `idd-all` refreshes it: only the section `idd-all` writes itself, between the lines `<!-- idd-all:rest-verify -->` and `<!-- /idd-all:rest-verify -->`, is replaced, in its place. When there is no such pair of lines, the whole text SHALL be kept and the section added after it.

#### Scenario: the pull requests come before the issues

- **WHEN** a repository has a pull request the run may take over and an issue without one
- **THEN** the issue of the pull request is handed out first, and the other issue only after it was recorded

##### Example: two pull requests and one issue

- **GIVEN** #5 with the pull request #77 from `idd/5-x`, #7 with the draft #80 from `idd/7-y`, and #9 without a pull request
- **WHEN** `start` and `next` are called, #5 is recorded after its pull request was merged, and `next` is called again
- **THEN** `start` names #77 as one it takes over and #80 as a draft left for a person; the first `next` prints #5 with `pr` 77 and `resume_branch` `idd/5-x`; the second prints #9 without `pr`, in a directory whose default branch holds what #77 changed; and #7 is recorded as existing work

#### Scenario: a pull request a person has to look at

- **WHEN** something of the closed list does not hold for a pull request
- **THEN** it is not taken over, its reason is kept for the report, and the run goes on

##### Example: what holds a pull request back

| The pull request #77 of #5 | `next` | The reason |
| --- | --- | --- |
| nothing against it; or #5 is `verified` | takes it over | |
| its branch is in a fork | goes on with the issues | a fork |
| its base is `idd/3-y`, or #78 has `idd/5-x` as its base | goes on with the issues | stacked |
| a draft; opened by `alice`; by an account GitHub does not name | goes on with the issues | a draft; who opened it |
| a review is asked of `alice` or of a team; `alice` is assigned; it has a label | goes on with the issues | whose review; who is assigned; the label |
| only this account is assigned | takes it over | |
| its text holds the words of a run with `--review`, or of a cloud session | goes on with the issues | a person looks first |
| its text says that a person decides, also over two lines; that it is ready to merge; something new about the verify gate | goes on with the issues | what the text says |
| its text says that `/idd-all` merges it next, or that a later rest run may go on with it | takes it over | |
| its text has `Refs #5, #9`; no `Refs` line; `Closes #5` | goes on with the issues | how many issues it declares; the closing keyword |
| its branch is `batch/x` | goes on with the issues | not a branch of #5 |
| #5 is closed, has an open question, is a meeting, a tracker, or holds a comment by an outsider | goes on with the issues | the class of #5 |
| it conflicts; GitHub does not say whether it does | goes on with the issues | the conflict; that GitHub did not say |
| it has a review or an edit by `alice`; a review by a bot that asks for changes | goes on with the issues | who touched it |
| a bot commented on it, or reviewed it and asks for no changes, or for changes in a review that was dismissed | takes it over | |
| its title says `WIP: …`, `[WIP] …`, `… (wip)`, `Draft: …`, `do not merge`, `Don’t merge: …`, `DNM …`, `hold: …` or `… [hold] …` | goes on with the issues | what the title says |
| its title is `Hold the lock while a draft is swiped` | takes it over | |
| the newest CI record on #5 for its head commit says `fail`, `timeout` or `error` | goes on with the issues | that this commit failed CI before |
| that record says `pass`, also after one that says `fail`; or it is about another commit | takes it over | |
| a run state, a result or a record of the CI gate in a working tree here says that its head commit failed; the record of the gate cannot be read | goes on with the issues | the same; that it cannot be read |
| such a record is about another commit, or the result only says that checks were still running | takes it over | |
| `bob` commented on #5 after the pull request was opened, or between the Diagnosis and that; edited an older comment or the Diagnosis; `alice` edited the text of #5 or set a label | goes on with the issues | who did what |
| `bob` commented on #5 before the Diagnosis; a bot commented | takes it over | |
| this account posted or edited a remark on #5, or a Decision after the pull request was opened | goes on with the issues | that a person may have written it |
| this account posted a verify report, a pointer to one, a plan, an Implementation Complete, a CI record, the dashboard or the follow-up table; or a Decision before the pull request was opened | takes it over | |
| a commit whose author or committer is `alice`, or for which GitHub names no account, or which it does not list | goes on with the issues | the commit and the account |
| a commit made on the web site | takes it over | |
| a commit that does not name #5; one with a close keyword; a changed workflow | goes on with the issues | the commit; the file |
| a merge of the default branch among its commits | takes it over | |
| the default branch has a workflow that publishes on push, a CODEOWNERS file or a merge queue; the text mentions `@alice` or closes #9 | goes on with the issues | each of these |
| its branch got a commit or was deleted after the list was read; it was closed | goes on with the issues | that it moved; that it is not open |
| 150 merged pull requests newer than #5 | takes it over | |
| 1000 merged pull requests newer than #5 | goes on with the issues | the limit |
| #5 has no Diagnosis, one without a premise, or one whose premise is gone | goes on with the issues | the intent; the premise |
| #78 declares #5 too, or `idd/5-second` is on `origin` | goes on with the issues | the other work |
| the Current Status of #5 names #78, which is from `idd/5-z` of a fork, and the author of #5 can write to the repository | goes on with the issues | the other work |
| the same, and the author of #5 cannot write; or the Current Status of #5 names #77 itself | takes it over | |
| its branch is `idd/5-` | takes it over | |
| a working tree has `idd/5-x` checked out; a local branch has a commit it does not have; a directory, a clone or a recent record of #5 is there | goes on with the issues | the sign |
| a clone of #5 is recorded in `idd-clone-places`, also when the run was started in a linked worktree, or when the clone is not there now | goes on with the issues | the clone |
| `idd-clone-places` cannot be read | goes on with the issues | that it is not known whether another session works on #5 |
| a clone of #9 is recorded there | takes it over | |
| a local `idd/5-x` at the same commit; a record of a run that has a result | takes it over | |

- **GIVEN** a run on the PR path with #5, #9 and the pull request #77 from `idd/5-x` for #5, as the row says
- **WHEN** `next` is called
- **THEN** it does what the row says, and when it goes on, no directory was made for #5

#### Scenario: a pull request that was left is not judged again

- **WHEN** `next` left a pull request for a person and is called again
- **THEN** it reads nothing about that pull request, unless the list says that it changed

##### Example: three calls of next

- **GIVEN** #71 for #7 with a label, and #77 for #5
- **WHEN** `next` is called while the people of #77 cannot be read; the label is taken away, which the list does not show here; and `next` is called again
- **THEN** the first call exits with code 3 and the state holds #71 with its reason; the second takes #77 over and makes no read for #71; `start --take-over` and `report` name #71 as left for a person; and after #5 was recorded, `next` goes on with #9, or takes #71 over when the list says that it was updated or has another head commit

#### Scenario: a list that cannot be read is not an empty one

- **WHEN** the open pull requests, or an answer about one of them, cannot be read
- **THEN** no issue is handed out

##### Example: the read that fails

- **GIVEN** a pull request the run would take over
- **WHEN** the list fails at `start`; or, at `next`, the list fails, its third page fails, it lacks a field or announces a page without a cursor, or the people of the pull request, the pull request itself, its commits, its issue or the events of that cannot be read, or the existing-work check cannot read the open or the merged pull requests, the branches of `origin`, or the author of the issue whose Current Status names another open pull request
- **THEN** `start` begins no run, and `next` exits with code 3, prints no issue and records none; once everything can be read, the same `next` takes the pull request over

#### Scenario: a run that began before is finished as it began

- **WHEN** a run state written by the version before this requirement is there
- **THEN** its run goes on with the issues

##### Example: a state without the pull requests

- **GIVEN** such a state, #5 with a pull request the run could take over, and #9
- **WHEN** `next`, `start --take-over` and `report` are called
- **THEN** `next` hands out #9 and records #5 as existing work, `start` says that the run goes on with the issues, and the report has no part about pull requests

#### Scenario: the report names pull requests and issues apart

- **WHEN** a run that took a pull request over ends
- **THEN** its report has the pull requests in a part of their own

##### Example: a merged pull request, one left and one issue

- **GIVEN** the run of the example "two pull requests and one issue", with #9 stopped
- **WHEN** `report` is called
- **THEN** it says that one open pull request was taken over and two issues were attempted, names #77 with its issue, closed, and its directory, names #80 with its reason, and lists #7 and #9 as stopped and no issue as closed

#### Scenario: the text of a pull request says when it waits for a person

- **WHEN** a run with `--review`, or in a cloud session, opens or refreshes a pull request
- **THEN** a later rest run leaves it for a person

##### Example: every text Phase 5 can write

- **GIVEN** the step of Phase 5 that writes the line about the verify gate, and the lines of its earlier versions, of `idd-implement` and of `idd-all-chain`
- **WHEN** the step runs for each state of the gate, the stop mode, the review flag and the cloud session, and the rule reads each line in a pull request
- **THEN** only the lines that say the pull request is merged next, and the one for findings that are left to fix, are read as not waiting; every line of a run with `--review`, with a review flag that cannot be read or in a cloud session, and every line that says a person decides or that it is ready to merge, is read as waiting

#### Scenario: a pull request is never made again

- **WHEN** a person closed the pull request, deleted its branch, or did something else that rule 2, 3, 6, 7 or 8 names, after the issue was handed out
- **THEN** nothing is pushed or merged, no pull request is opened and no branch is made, and the issue stops with the reason

##### Example: what a person did before the push

- **GIVEN** #5 handed out for #77 from `idd/5-x`, with a fix in its directory
- **WHEN** #77 is closed, another one from its branch has another number, its branch is deleted before or during the push or got a commit, it got a label, became a draft, changed its base or got a title with `[WIP]`, `alice` or a bot asked for changes, somebody commented on it or on #5, this account wrote a remark on #5, it or the people who touched it cannot be read, or another branch of #5 is given; and `close-stage.py push` runs
- **THEN** it exits with 3 and the reason, `origin` has no new or changed branch, and no pull request is opened or edited; with none of these, or with another review by a bot or a verify report, the fix is pushed to `idd/5-x` and #77 gets the new text

##### Example: what a person did before the merge

- **GIVEN** #7 handed out for the pull request #9 that was opened two days ago, with a clean verify report
- **WHEN** a teammate commented an hour before the run began, this account wrote a remark, #9 was closed or replaced, has a label (set before the stage, or during the CI wait), a requested review, a review by a bot that asks for changes, a title or a text that leaves it to a person or a commit by `alice` or by nobody GitHub knows, the default branch has a CODEOWNERS file, `pr-check` asked a person, or a record says that its head commit failed CI (on the issue, also during the CI wait; in the working tree of the run; by an earlier close stage of this run, also when a call in between stopped on something else); and `close-stage.py run` runs
- **THEN** it stops with that reason, merges nothing and does not run a failed check again; with none of these, with any other review by a bot, or with a comment from before the Diagnosis, it merges #9; and an issue the run did itself is merged although a teammate commented on it before the run

#### Scenario: the text of an open pull request is kept

- **WHEN** a rest run refreshes a pull request that is open already
- **THEN** only the section it writes itself changes, and what a person wrote before or after it stays

##### Example: a second round over the same text

- **GIVEN** a pull request with a text of its own, with shell characters and carriage returns
- **WHEN** the step that writes the text runs twice with two results
- **THEN** the text is followed by one section with the second result; a note a person added below it stays below it; and when the end line of the section is gone, everything stays and the new section comes after it

#### Scenario: the skill goes on at the verify step

- **WHEN** `next` prints `pr` and `resume_branch`
- **THEN** `idd-all` goes on on that branch from the verify step

##### Example: the text of the skill

- **WHEN** the rest section of the skill is read
- **THEN** it sets `RESUME_BRANCH` from `resume_branch`, runs `recheck`, leaves out the diagnosis and the implementation, fixes findings on that branch, and names the close stage as the one that merges
