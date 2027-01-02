## ADDED Requirements

### Requirement: A repository can ask for a pass on several platforms

A repository SHALL be able to name the platforms a commit has to pass on before a run merges it (#919), in the field `platforms` of `.claude/.idd/repo.json`, read as requirement "A repository can leave every merge to a person" of `idd-pr-hitl-modes` says: from the default branch of `origin`, so a pull request cannot change the list for itself. The names are `linux`, `macos` and `windows` (closed list), each at most once. An entry SHALL be a name, or an object with `name` and `check`, the name of a GitHub check that runs on that platform. Any other value makes the file unreadable. The field SHALL hold no command. In a repository without the field nothing waits and `init` prints nothing more.

A commit has passed on a platform in exactly two cases, both about that commit alone:

1. The newest record of the CI gate on the issue that names the commit and the platform, by an account that can write to the repository, says `pass`.
2. There is no such record (of any result), the entry names a check, and every newest run of that name on the commit ended in `success`. A check that was skipped, was cancelled or never started is no pass.

A newest record that says anything but `pass` SHALL hold the merge whatever the check says. A named check SHALL be read also when there is a record, and a newest run of it that ended in `failure` or `timed_out` SHALL hold the merge whatever the record says; a job GitHub never started (#888) did not fail. A record that names no platform, and the text of a pull request, SHALL count for nothing here.

`close-stage.py run` SHALL stop after CI, and before any merge or push, when the commit has not passed on every platform named, with a reason that names the missing ones, `platforms_waiting` in the result and `rerun` `anytime`. On the direct-commit path no other machine can see the commit before the push: when another platform than the one of this machine is missing there, the reason SHALL say that the path cannot finish and that a pull request is needed, and the result SHALL have no `rerun`; `init` on that path SHALL say the same before the work when the list names another platform. A pass of the CI gate in the close stage itself is no evidence: when the record of this machine is missing although its gate passed, the reason SHALL say so and that the record has to be posted. On the PR path the stage SHALL first wait, no longer than for remote checks, while nothing is missing but a named check that is still running or has not appeared yet; one that has not appeared is waited for while other checks of the commit still run, and for the grace time after that. A read that fails ends the wait, and the check after it decides. Right before the merge or the push it SHALL stop when the list is another one than it checked. Evidence that cannot be read SHALL stop it, with `rerun` `anytime`. `close-stage.py init` and `repo-settings.py show` SHALL print one more line that names the platforms. The pull request `idd-all` opens SHALL have a section with one line for each platform: passed, did not pass, or no pass yet and what to run there; `scripts/platform-evidence.py` writes it, also in a cloud session.

The pull request SHALL also say where the local CI gate ran on the commit: in a repository without the field in one line, and with the field in one more line when no local CI ran in this clone. The platform comes from the records on the issue, or from the result the gate stored in the clone when there is none. When `ci.command` is not set (the usual case in a cloud session) or `ci.mode` is `remote`, the line SHALL say that no local CI ran and why.

Of records that name their platform, the newest of each platform SHALL count where a failed commit is not run again (`lib/openpr.py`): a pass on one platform does not clear a failure on another.

The evidence says that the command of that machine passed, not what the command tests. The commit a squash merge makes is run on no platform.

#### Scenario: the field is checked

- **WHEN** the default branch of `origin` has a file with the `platforms` of the row
- **THEN** it is read or not, as the row says

##### Example: what the field platforms may hold

| `platforms` | The file |
| --- | --- |
| `["linux", "macos"]` | read |
| `["linux", {"name": "macos", "check": "swift-macos"}]` | read |
| `[]`, `"macos"`, `["mac"]` or `[["macos"]]` | unreadable |
| `["macos", {"name": "macos", "check": "x"}]` | unreadable |
| `[{"name": "macos"}]` | unreadable |

#### Scenario: a platform is missing

- **GIVEN** a clean run on Linux whose commit has a passing record for `linux`, in a repository that asks for `linux` and `macos`
- **WHEN** the close stage runs with the evidence of the row for `macos`
- **THEN** it does what the row says

##### Example: when a commit has passed on a platform

| Evidence for `macos` | Result |
| --- | --- |
| none | stops: waiting for macos |
| a record that says `pass` | merges |
| a record that says `pass` for another commit | stops: waiting for macos |
| a record that says `pass` and names no platform | stops: waiting for macos |
| a record that says `pass` by an account that cannot write | stops |
| a record that says `pass`, and after it one that says `fail` | stops: macos did not pass |
| a record that says `pass`, and the named check ended in `failure` | stops: macos did not pass |
| a record that says `pass`, and the named check never started | merges |
| the named check ended in `success` | merges |
| the named check is running and ends in `success` while the stage waits | merges |
| the named check is not there while another check runs, and ends in `success` after that one | merges |
| the checks of the commit cannot be read | stops; the stage can run again |
| the named check never started, was skipped, or is not there | stops: waiting for macos |
| none, and the branch of the pull request takes `macos` off the list | stops: waiting for macos |
| none, on the direct-commit path | pushes nothing: a pull request is needed |

#### Scenario: the pull request says where the commit was tested

- **GIVEN** a repository without the field `platforms`
- **WHEN** `platform-evidence.py` writes its part of the pull request
- **THEN** it is the one line of the row

##### Example: the line about the local CI gate

| What is there | The line |
| --- | --- |
| a record for `macos` that says `pass` | passed on macos, with a link to the record |
| no record, and the gate stored a pass for `linux` in the clone | passed on linux, and no record of it on the issue was found |
| neither, in a cloud session without `ci.command` | not run in this cloud session, where `ci.command` is not set |
| neither, and `ci.mode` is `remote` | not run here, because `ci.mode` is `remote` |
| neither, and a command is set | no result was found |

## MODIFIED Requirements

### Requirement: Each run produces a record

The gate SHALL write a record containing the commit, the platform it ran on (`linux`, `macos`, `windows`, or the name Python gives any other one), a hash of the command, start and end times with offset, and exit code. The record SHALL NOT contain the command or its output, except that with `ci.post_output_tail: true` a fail or timeout record SHALL contain the last 40 output lines with the home directory replaced by `~`, the checkout path replaced by `<checkout>`, control characters removed, and a code fence longer than any backtick run in them. A non-boolean value SHALL exit 4. The full output SHALL stay in a local log. When the command was ended by a signal (its exit code is negative), the record SHALL say, on the exit-code line, that the check was ended by that signal, named, and did not end by itself; the result stays `fail`. A command that ended by itself SHALL NOT get that sentence.

#### Scenario: Output stays out by default

- **WHEN** the command prints a token and exits 1, without `ci.post_output_tail`
- **THEN** the record does not contain the token or the command, and the local log contains the token

#### Scenario: Failure output is normalized

- **WHEN** `ci.post_output_tail` is true and the command prints a path under the home directory and exits 1
- **THEN** the record shows that path starting with `~` and does not contain the home directory

#### Scenario: Another process ends the check

- **WHEN** the check's process group is sent SIGTERM from outside the gate
- **THEN** the gate exits 1 and the record's exit-code line says the check was ended by signal SIGTERM and did not end by itself

##### Example: the exit-code line

| How the command ended | Exit | Exit-code line |
| --------------------- | ---- | -------------- |
| `false` | 1 | `1`, no sentence about a signal |
| killed by SIGKILL | 1 | `-9`, and "ended by signal SIGKILL" |
| killed by SIGTERM from outside | 1 | `-15`, and "ended by signal SIGTERM" |

### Requirement: The gate stores its result beside the run state

When a run of the gate has ended with pass, fail or timeout and its verdict stands (the config did not change during the run), the gate SHALL write that result to `<work tree of --cwd>/.claude/.idd/state/idd-ci-gate-<full commit sha>.json`: the commit, the platform, the sha256 of the command in hex, the result, the start and end times in UTC, and `run_ids`: the `run_id` of every run state (`idd-all-run-<N>.json`) that was in that directory when the command started, read then and not when it ended (an empty list when there was none). The file SHALL NOT hold the command or its output. The gate SHALL write it only when `.claude`, `.claude/.idd` and `.claude/.idd/state` already exist there as real directories of the current user, none of them a symbolic link, and only when `git check-ignore` reports that git ignores the file there (an untracked result would show in `git status` and stop a later run that needs a clean working tree); it SHALL NOT create any of them, and SHALL NOT take the location from an argument. A later run for the same commit SHALL replace the file. A failure to write SHALL NOT change the gate's result or exit code. `status` SHALL NOT write it.

#### Scenario: A pass is stored where the run state lives

- **WHEN** the clone has `.claude/.idd/state` and the gate passes for a commit
- **THEN** `idd-ci-gate-<sha>.json` there names that commit, the result `pass` and the hash that `status` prints for the configured command

#### Scenario: No state directory

- **WHEN** the clone has no `.claude/.idd/state`
- **THEN** the gate's result is unchanged and no such directory or file is made

##### Example: what is stored

| `.claude/.idd/state` | Run ends with | Stored |
| -------------------- | ------------- | ------ |
| a directory | pass | a file with result `pass` |
| a directory whose run state is replaced by another run's while the command runs | pass | a file whose `run_ids` holds the id from before the command started, not the new one |
| a directory | fail | a file with result `fail` |
| a directory, an earlier file for the commit | pass | the file is replaced |
| absent | pass | nothing, and the directory is not made |
| a directory that git does not ignore | pass | nothing |
| a symbolic link to a directory | pass | nothing, in the link's target too |
| a directory | error because the config changed during the run | nothing |
