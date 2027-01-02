# idd-all-issue-group Specification

## Purpose

`/idd-all #N #M … --one-pr` puts several named issues in one pull request. This capability defines which calls make such a group, what is checked for every issue of it before the branch, before the implementation and before the merge, and when all of them count as closed.

## Requirements

### Requirement: Several named issues share one pull request only when a person says so

`/idd-all #N #M … --one-pr` SHALL run the issues it names as one group: one branch, one pull request and one verify report. The first issue named is the main issue; the branch name, the run state, the verify report and the title of the pull request carry its number. Step 0.2 of `idd-all` SHALL take the main issue and the other issues, each once and in the order given, from the arguments, and SHALL treat the call as one with `--pr`. A call without the flag is not a group: several issues are then the batch of the capability `parallel-orchestration`, each with its own pull request, and `idd-all` SHALL NOT put issues together by itself. Where a batch lists, at its end, its issues that name the same files with the cluster command of `idd-implement` (capability `parallel-orchestration`), it SHALL name `/idd-all #A #B --one-pr` beside it and SHALL start neither.

A group SHALL be refused before anything is made when it names fewer than two different issues, together with `--no-pr` or `--in-chain`, and in a Claude Code cloud session, whose checks before a post and a push read one issue. It is not part of a rest run. A group has no direct-commit path: when the ralph-loop plugin is missing, Step 0.6 SHALL stop it before anything is diagnosed instead of degrading.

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

#### Scenario: A batch whose issues name the same files

- **WHEN** a batch ends whose Diagnoses name the same files for some of its issues
- **THEN** both commands that put them into one pull request are listed, and none is run

##### Example: the list at the end of the batch

- **GIVEN** the step of the batch that lists each group at the end, on the PR path of an account that can push
- **WHEN** #A and #B are a group
- **THEN** it lists `idd-implement #A #B --pr`, which stops at the open pull request, and `/idd-all #A #B --one-pr`, which goes on to the merge and closes each issue

---
### Requirement: Every issue of a group is checked before work starts

`scripts/issue-group.py` SHALL ask every issue of the group what the steps that start work ask of one issue, print one line for each, and exit 0 only when every one of them can go. One issue that is held back SHALL hold the whole group back, and `idd-all` SHALL NOT leave it out and go on with the others. What cannot be read holds the issue back.

- `start`, before the branch is made: the issue is open and is no pull request; it is not a tracker; and the existing-work lookup lets it go. For the main issue `clear` and `resume` go. For another issue `clear` goes, `resume` holds back, and `blocked` holds back unless the main issue is `resume` and all the work the lookup found on the other issue is this group's own. Work on an issue is its evidence E1, E3 unless the issue was reopened after the merge, E4, and E7 when the author of the issue can write. This group's own is one thing only, whether the pull request declares the issue (E1) or the Current Status of the issue names it (E7): an open pull request of the same repository from the main issue's own branch, for which the lookup says that it does not come from a fork (`fork`, which `check-existing-work.sh` SHALL give with each E1 and E7 of the issue's repository). `unknown` goes and is said, as for one issue (capability `idd-existing-work-lookup`), but holds another issue back when the lookup found work on it that is not this group's own. A lookup that gives no answer holds every issue back. The line of an issue that is held back SHALL name the work.
- `diagnosed`, after every issue has a Diagnosis and before the implementation: the issue is still open; the actionability gate lets it go; its Diagnosis does not say `meeting`; and its tier is Simple or Plan. An issue of tier Spectra or SDD-warranted is run by itself. The gate SHALL be asked through `scripts/actionability-gate.sh` (capability `actionability-gate`), and `scripts/issue-group.py` SHALL NOT put its verdict together itself. An answer without exactly one verdict of this issue, or with an exit code that does not go with it, is none: the issue is held back.

When the gate withholds an issue, the text it was withheld for SHALL follow between `raw<<<` and `>>>raw` as the gate printed it, every line indented, so that no line of it reads as an answer.

Before `diagnosed`, `idd-all` SHALL take each other issue, one after the other, through the steps Phase 2 takes the main issue through: the check whether its Diagnosis still holds, `idd-diagnose` only when it does not, and after `idd-diagnose` the check whether it posted a new one (capability `idd-pr-hitl-modes`). When one of them has no new Diagnosis, or whether it has one cannot be told, the whole group SHALL stop, no further issue is diagnosed, and the report names that issue.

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
| `start` | #82 is declared by the open pull request from the branch of #80, or its Current Status names it, and #80 is resumed | goes |
| `start` | the same, and another pull request declares #82 or is named by its Current Status, or #82 has a branch as well | held back; the line names that pull request or branch |
| `start` | the same pull request, but it is merged, is another repository's, comes from a fork, or may (`fork` was not read), or from a branch of #801 | held back |
| `start` | the lookup says `unknown` | goes, and the line says that it is not known |
| `start` | … and it found a branch of #82's own | held back |
| `start` | the lookup gives no answer | every issue held back |
| `diagnosed` | tier Simple or Plan | goes |
| `diagnosed` | parked; blocked; a deferred tier; no Diagnosis; a meeting; tier Spectra or SDD-warranted; closed meanwhile; comments not readable | held back |
| `diagnosed` | the gate prints no verdict, two, one of another issue, one in another form, or exits with a code that does not go with its verdict | held back: the gate could not be evaluated |
| `diagnosed` | the script of the gate, or the library it reads, is missing | every issue held back |

#### Scenario: The Diagnosis of each issue of a group

- **GIVEN** a group of #7 and #8 that both have a Diagnosis
- **WHEN** `idd-all` reaches Phase 2
- **THEN** each of them is diagnosed again only when its own Diagnosis does not hold any more

##### Example: the same two checks, one issue at a time

| What is true | Result |
| --- | --- |
| the text of #7 was changed after its Diagnosis, that of #8 was not | #7 is diagnosed again; #8 goes on from its Diagnosis, and the files of #8 are the ones looked up |
| the text of #8 was changed after its Diagnosis | the newest Diagnosis of #8 is named, and `idd-diagnose` is run for #8 |
| after that a new Diagnosis stands on #7 only | #8 has no new one: the group stops |
| a new Diagnosis stands on #8 | goes on |

---
### Requirement: The later steps read the issues of a group from the run state

`close-stage.py init` SHALL record the other issues of the group, given with `--group`, in the run state of the main issue, and SHALL refuse (exit 64, nothing recorded) a value that is empty, names an issue twice, names the main issue or is no list of issue numbers, and a group on another path than PR, also when the run was downgraded, with `--in-chain`, in a rest run or in a cloud session. `idd-all` SHALL always pass `--group` (`none` without a group) and SHALL stop a run of a group whose record could not be made. A run without a group SHALL have no such field.

A list of the other issues that is lost (empty or unset) SHALL stop Step 0.6, when it has to decide whether to degrade, and Step 0.7; neither SHALL read it as a run of one issue. When a group stops at Step 0.6 or Step 0.7 its unattended marker SHALL be cleared. A group that stops before it has commits SHALL leave a branch it went on with, and may remove only a branch this run made that has no commit.

The steps after Step 0.7 SHALL take the other issues from that record, and SHALL stop when it names a group that is no list of issue numbers (an empty value, `null`, `false`, `0` or `{}` included) or cannot be read: the implementation, each verify round and the closing are given every issue, the main one first, and the first line of the pull request's body declares every one (`Refs #N, #M`). Where a person merges the pull request, its text and the `Next:` line of the report SHALL ask them to close every issue of it, not the main one alone; the text of the pull request SHALL do so without a number next to `/idd-close`, which GitHub reads as a close keyword. A rest run takes over a pull request for one issue only (capability `idd-all-rest`): where the verify left findings and the run does not merge, the text of a group's pull request SHALL leave it to a person, SHALL NOT say that a later rest run may fix them, and SHALL say that the same `--one-pr` command goes on with it. Every issue SHALL keep a Diagnosis, an Implementation Plan, an Implementation Complete comment, a spec change or declared exemption, and a closing summary of its own.

The subject of a commit made for another issue of the group SHALL end with a parenthesis that holds issue numbers only, the main one first, and nothing after it: the close stage knows by that alone for which issue a commit was made (the requirement "The close stage merges a group only when every issue allows it"). `idd-all` SHALL say so to `idd-implement` and where it commits the repairs of Phase 4 itself. No program checks it before the pull request is opened.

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
| the end of the subject of a commit for #82 | `(#80, #82)`, in the implementation and in the repairs | |
| Step 0.7 when `init` refuses | stops, exit 3, no unattended marker is left | goes on without a run state, and nothing is merged |
| Step 0.7 when the list of the other issues is lost | stops before `init`, exit 1 | the same: the value is `none`, never empty |
| Step 0.6 without ralph-loop | stops, no unattended marker is left; a branch with commits stays | degrades to direct-commit |
| the group in the record is `null` | implementation, verify, pull request and closing all stop | |
| pull request that a person merges | "run /idd-close to finalize every issue of the first line"; `Next: … /idd-close #80 #82 #8` | "… this issue"; `Next: … /idd-close #5` |
| pull request with findings left to fix, and nothing a person has to settle | "/idd-all will not merge this PR; a person decides. To go on with it, run the same /idd-all --one-pr command again." | "a later /idd-all rest run may fix them on this branch and merge it" |

---
### Requirement: The close stage merges a group only when every issue allows it

For a run whose state names a group, `close-stage.py run` SHALL ask of every other issue what it asks of the main issue before a merge: its Diagnosis is no meeting; its author and last editor can write; nobody else became involved since the run began; it is open; and its intent was confirmed. The question whether somebody else became involved SHALL be asked again right before the merge, after the wait for CI. It SHALL also stop when the verify report has no section for one of the issues, the main one included (a heading that begins with `#N`), or when a section does not hold exactly one line `Requirements coverage: X/Y`, or a clean report has one where X is not Y or Y is 0; `gate` already answers `unparseable` for these. Only the headings and the text lines of the report itself count: what stands in a quote, a list, a table or a folded part, and what is struck out, is no section and no coverage line. A report that is not clean may state X below Y: it is judged as any other, and no stop mode merges it. `run` SHALL stop as well when no commit of the branch references one of the other issues. A reason about another issue SHALL name it. A group field that cannot be read stops the run, and `gate` SHALL give that as the reason, not that the record is gone.

This adds stops only: no check of the main issue, of the pull request or of its commits changes for a group, and there is no other way to merge. The `Refs` line of the squash message SHALL name every issue, and the result SHALL carry the other issues. `confirm-close` SHALL confirm every issue and, when some are not closed with a summary, name each of them.

For a run that merges a pull request, with or without a group, `run` SHALL stop when a commit of the branch was made for a group that had an issue which this run does not name, and name that issue: its work would be merged without a look at it. The reason SHALL also say what to do when the number is only that of a related issue or a pull request: reword the subject. A commit was made for a group when the parenthesis that ends its subject holds issue numbers only, two or more, the issue of the run among them. A commit that refers to another issue in any other way does not count, nor does one that adds nothing to the merge (capability `idd-pr-hitl-modes`: its changes are on the default branch already, or were taken back so that none of its files differ). `init` SHALL ask the same before the work starts, for a run that names its issue and can merge its pull request, and exit 5 with nothing recorded; Step 0.7 then stops, exit 3, and clears the unattended marker. When git cannot answer there, `init` goes on: `run` asks again. In a rest run `init` does not ask: such a run asks before it goes on with an open pull request (capability `idd-all-rest`), and for a branch without one `run` is the first to ask.

Apart from that, a run without a group SHALL read, answer and write what it did before.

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
| the section of #80 has no coverage line, or says 1/3 or 0/0, in a report that says PASS | `gate` answers `unparseable`; stopped, names #80 |
| the section of #80 says 1/3 in a report that says FAIL | `gate` answers `not_clean`, coverage not complete |
| the section of #80 has no coverage line in a report that says FAIL | `gate` answers `unparseable` |
| the section of #80, or its coverage line, stands only in a quote, a list, a table or a folded part of the report, or is struck out | `gate` answers `unparseable`, names #80 |
| the report quotes an earlier section of #80, with 1/3, beside its own with 1/1 | its own counts: `gate` answers `clean` |
| no commit references #81, which the group names | stopped, names #81 |
| the group in the run state is `"8 80"`, `""`, `{}`, `0`, `false`, `null`, `[]` or `[8, true]` | stopped; `gate` says that the group is not readable, without `replaced` |
| a later run of #7 alone, or of #7 and #8, on the branch with the commit `docs: third (#7, #80)` | `init` exits 5; `run` stops; both name #80, and say how to reword a subject that only refers to another number |
| that commit was taken back, and none of its files differ from the default branch | it does not count |
| … and a file it changed differs still, by another commit | stopped, names #80 |
| a run of #7 alone whose commits say `(#7, see #80)`, `as #80 has it (#7)` or, in the body, `Refs #7, #80` | merged |
| merged, #80 has no closing summary by this account since the merge | `confirm-close` exits 3 and names #80 |
| merged, #8 is still open | `confirm-close` exits 3 and names #8 |
| merged, all three closed with a summary | `confirm-close` exits 0 with the link of each summary |
