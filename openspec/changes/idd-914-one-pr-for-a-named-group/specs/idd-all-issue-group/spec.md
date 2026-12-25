## Purpose

`/idd-all #N #M … --one-pr` puts several named issues in one pull request. This capability defines which calls make such a group, what is checked for every issue of it before the branch, before the implementation and before the merge, and when all of them count as closed.

## ADDED Requirements

### Requirement: Several named issues share one pull request only when a person says so

`/idd-all #N #M … --one-pr` SHALL run the issues it names as one group: one branch, one pull request and one verify report. The first issue named is the main issue; the branch name, the run state, the verify report and the title of the pull request carry its number. Step 0.2 of `idd-all` SHALL take the main issue and the other issues, each once and in the order given, from the arguments, and SHALL treat the call as one with `--pr`. A call without the flag is not a group: several issues are then the batch of the capability `parallel-orchestration`, each with its own pull request, and `idd-all` SHALL NOT put issues together by itself.

A group SHALL be refused before anything is made when it names fewer than two different issues, together with `--no-pr` or `--in-chain`, and in a Claude Code cloud session, whose checks before a post and a push read one issue. It is not part of a rest run.

#### Scenario: Which calls start a group

- **WHEN** `/idd-all` is called with two or more issues
- **THEN** they are one group with `--one-pr`, and a batch without it

##### Example: what Step 0.2 makes of a call

| Arguments | Path flag | Main issue | Other issues |
| --- | --- | --- | --- |
| `#80 #82 #8 --one-pr` | `--pr` | 80 | 82 8 |
| `--one-pr #80 #82 #80 #82 --pr` | `--pr` | 80 | 82 |
| `#80 #82` | (none) | 80 | none |
| `#5` | (none) | 5 | none |
| `#80 #80 --one-pr` | the block stops: two different issues are needed | | |
| `#80 #82 --one-pr --no-pr`, `#80 #82 --in-chain --one-pr` | the block stops: the flags contradict each other | | |
| `#80 #82 --one-prs` | the block stops and names `--one-pr` | | |

### Requirement: Every issue of a group is checked before work starts

`scripts/issue-group.py` SHALL ask every issue of the group what the steps that start work ask of one issue, print one line for each, and exit 0 only when every one of them can go. One issue that is held back SHALL hold the whole group back, and `idd-all` SHALL NOT leave it out and go on with the others. What cannot be read holds the issue back.

- `start`, before the branch is made: the issue is open and is no pull request; it is not a tracker; and the existing-work lookup lets it go. For the main issue `clear` and `resume` go. For another issue `clear` goes, `resume` holds back, and `blocked` holds back unless the main issue is `resume` and all that blocks the other issue is an open pull request of the same repository from the main issue's own branch, which is this group's own. `unknown` goes and is said, as for one issue (capability `idd-existing-work-lookup`); a lookup that gives no answer holds every issue back.
- `diagnosed`, after every issue has a Diagnosis and before the implementation: the issue is still open; the actionability gate lets it go; its Diagnosis does not say `meeting`; and its tier is Simple or Plan. An issue of tier Spectra or SDD-warranted is run by itself.

When the gate withholds an issue, the text it was withheld for SHALL follow between `raw<<<` and `>>>raw`, every line indented, so that no line of it reads as an answer.

#### Scenario: One issue of the group cannot go

- **WHEN** one issue of the group is held back
- **THEN** every issue still gets its line, the last line names the issues that hold the group back, the exit code is 3, and nothing is started for any issue

##### Example: what is asked of each issue of a group

The main issue is #80. A row describes one issue; the others can go.

| Stage | What is true of the issue | Answer |
| --- | --- | --- |
| `start` | nothing in the way | goes |
| `start` | closed; a pull request; a tracker; not readable | held back |
| `start` | #82 has a branch or a pull request of its own | held back |
| `start` | #80 has its branch from an earlier run | goes |
| `start` | #82 is declared by the open pull request from the branch of #80, and #80 is resumed | goes |
| `start` | the same, and another pull request declares #82, or #82 has a branch as well, or the pull request is merged, is another repository's or comes from a branch of #801 | held back |
| `start` | the lookup says `unknown` | goes, and the line says that it is not known |
| `start` | the lookup gives no answer | every issue held back |
| `diagnosed` | tier Simple or Plan | goes |
| `diagnosed` | parked; blocked; a deferred tier; no Diagnosis; a meeting; tier Spectra or SDD-warranted; closed meanwhile; comments not readable | held back |

### Requirement: The later steps read the issues of a group from the run state

`close-stage.py init` SHALL record the other issues of the group, given with `--group`, in the run state of the main issue, and SHALL refuse (exit 64, nothing recorded) a value that is empty, names an issue twice, names the main issue or is no list of issue numbers, and a group on another path than PR, also when the run was downgraded, with `--in-chain`, in a rest run or in a cloud session. `idd-all` SHALL always pass `--group` (`none` without a group) and SHALL stop a run of a group whose record could not be made. A run without a group SHALL have no such field.

The steps after Step 0.7 SHALL take the other issues from that record: the implementation, each verify round and the closing are given every issue, the main one first, and the first line of the pull request's body declares every one (`Refs #N, #M`). Every issue SHALL keep a Diagnosis, an Implementation Plan, an Implementation Complete comment, a spec change or declared exemption, and a closing summary of its own.

#### Scenario: The later steps know every issue

- **GIVEN** a run state of #80 whose group is #82 and #8
- **WHEN** a later step of `idd-all` prepares what it hands on
- **THEN** it names all three without being told again

##### Example: what each step is given

| Step | With the group | Without a group (#5) |
| --- | --- | --- |
| implementation | `#80 #82 #8` | `#5` |
| verify | `#80 #82 #8` | `#5` |
| body of the pull request | `Refs #80, #82, #8` | `Refs #5` |
| closing | `#80 #82 #8` | `#5` |
| Step 0.7 when `init` refuses | stops, exit 3 | goes on without a run state, and nothing is merged |

### Requirement: The close stage merges a group only when every issue allows it

For a run whose state names a group, `close-stage.py run` SHALL ask of every other issue what it asks of the main issue before a merge: its Diagnosis is no meeting; its author and last editor can write; nobody else became involved since the run began; it is open; and its intent was confirmed. The question whether somebody else became involved SHALL be asked again right before the merge, after the wait for CI. It SHALL also stop when the verify report has no section for one of the issues, the main one included (a heading that begins with `#N`), which `gate` already answers as `unparseable`, and when no commit of the branch references one of the other issues. A reason about another issue SHALL name it. A group field that cannot be read stops the run.

This adds stops only: no check of the main issue, of the pull request or of its commits changes for a group, and there is no other way to merge. The `Refs` line of the squash message SHALL name every issue, and the result SHALL carry the other issues. `confirm-close` SHALL confirm every issue and, when some are not closed with a summary, name each of them.

A run without a group SHALL read, answer and write what it did before.

#### Scenario: One issue of the group does not allow the merge

- **GIVEN** a pull request for #7, #8 and #80 whose verify round is clean
- **WHEN** one of the other issues does not pass a check
- **THEN** nothing is merged, and the reason names that issue

##### Example: what the close stage answers for a group

| What is true | Answer |
| --- | --- |
| every issue passes | merged; the squash message says `Refs #7, #8, #80` |
| somebody commented on #80 after the run began | stopped, names #80 |
| somebody commented on #8 during the wait for CI | stopped, names #8 |
| #8 is closed, has an open question, or cannot be read | stopped, names #8 |
| #80 was opened by an account without write access, or has no trusted Diagnosis | stopped, names #80 |
| the report has sections for #7, #88 and #80 only | `gate` answers `unparseable`; stopped, names #8 |
| no commit references #81, which the group names | stopped, names #81 |
| the group in the run state is text | stopped |
| merged, #80 has no closing summary by this account since the merge | `confirm-close` exits 3 and names #80 |
| merged, #8 is still open | `confirm-close` exits 3 and names #8 |
| merged, all three closed with a summary | `confirm-close` exits 0 with the link of each summary |
