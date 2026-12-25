## MODIFIED Requirements

### Requirement: Each issue is attempted at most once per run

While the open pull requests of the repository were not all looked at, `rest-queue.py next` SHALL hand out the issue of a pull request this run takes over, and no other issue (requirement "Open pull requests are handled before the issues"). After that it SHALL re-read the open issues and hand out the first issue of the run order that this run has not handed out before, recording it in the run state as in flight at that moment. When no such issue exists it SHALL print `done`. While an issue is in flight and has no recorded outcome, `next` SHALL hand out that same issue again with `in_flight` true and SHALL NOT hand out another one. With it, `next` SHALL print the directory of that issue as `dir`, and as `branch` the branch that is checked out in that directory when it is a branch of that issue (`idd/<N>` or `idd/<N>-…`), or `null` otherwise. With every issue it hands out, in flight or not, `next` SHALL print the path of the run as `path`; for an issue in flight on the direct-commit path it SHALL also print `ahead` and `resume` (requirement "A rest run takes one path for all its issues").

An issue opened after the run started SHALL be handed out by a later `next` when it is a candidate.

`next` does not look at what the working tree at `--cwd` holds: the issue runs in a directory of its own (requirement "Each issue of a rest run runs in a directory of its own").

Apart from the issues it hands out for their pull requests, rest mode does not take over work that exists. Before it hands out any other candidate, `next` SHALL ask four things, in this order, and SHALL hand the issue out only when none of them finds work. This list is closed.

1. A local branch of that issue in the repository at `--cwd` (`idd/<N>` or `idd/<N>-…`): the reason is `existing work: local branch <name>`.
2. A commit of that issue on another local branch below `idd/` in that repository, which the default branch does not have: the reason is `existing work: local branch <name> has a commit of it (<abbreviated commit>)` and names the default branch. A commit is the work of issue `N` in these two cases only: its subject ends in `(#N)` (one or more such groups at the end count, each with one number or several), or a line of its message outside a code fence starts with `Refs` and holds `#N` by the rule of `scripts/lib/issuerefs.py`. The default branch is `origin`'s as of the last fetch in that repository, or the local one when there is none; with neither, no commit is compared, and `start` says so.
3. A directory at the place of that issue's directory that this run did not record for it: the reason is `existing work: directory <path>`, followed by the statement that rest mode removes no directory and that a person is to look at it and delete it.
4. The existing-work check of the single-issue pipeline (`scripts/check-existing-work.sh`), the only implementation of that question. `next` SHALL hand the issue out only when the verdict is `clear`. For `resume` and `blocked` the reason is `existing work: ` followed by the reason the check gave. For every other answer (the verdict `unknown`, a check that failed, an answer that cannot be read) the reason is `existing work: could not be determined` followed by what the check said: a lookup that was not completed does not show that there is no work.

The check of the fourth question answers for many issues in one call (#954). `next` SHALL ask it about the first candidate that reaches the question by itself, and hand that one out when the verdict is `clear`. Otherwise it SHALL ask about the candidates that were not tried yet, and for which the first three questions find nothing, in one call, with at most 100 issues; for a candidate beyond those 100 it makes the next such call when its turn comes. What that call says SHALL decide in these cases only: the verdict is `resume` or `blocked` and no read of the call failed (`errors` names nothing that `limits` does not); a read failed and the verdict is `blocked` by an open pull request (E1 or E7) or by a merged one (E3) for whose issue the reopenings were read; or the verdict is `unknown` and nothing but limits of the check (`limits`) explains it, which no further read would change. A `resume` SHALL NOT decide when a read of the call failed: the branch may be what a merge left behind, which the check could not tell. Every other candidate SHALL be asked about once more by itself when its turn comes, and that answer decides. So a candidate is handed out only on an answer that was read right before, for it alone, and a read that failed in the call for many is made again for each candidate it left without an answer.

In each of these cases `next` SHALL record the issue as stopped with that reason and go on to the following candidate. It SHALL write each one into the run state before it asks about the following one by itself, so that a `next` that is ended keeps what it had decided. When git cannot be asked, `next` SHALL exit with code 3.

#### Scenario: an issue that stopped is not handed out again

- **WHEN** an issue was handed out and recorded as stopped, and it is still an open candidate
- **THEN** no later `next` of the same run hands it out

##### Example: a spawned issue is picked up

- **GIVEN** a run whose candidates are #5 and #9
- **WHEN** #5 is handed out and recorded as stopped, then #9 is handed out and recorded as closed, and a new candidate #12 exists by then
- **THEN** the three `next` results after the first are 9, 12 and `done`

##### Example: the in-flight issue is repeated

- **GIVEN** a run at `T` in which `next` handed out #5 and no outcome was recorded
- **WHEN** `next` is called again
- **THEN** it prints #5 with `in_flight` true, `dir` as `T/.claude/worktrees/rest-5`, `branch` as `null`, `path` as `PR`, `review` as `no` and no `token`, and the run state still holds exactly one attempt

##### Example: an issue with a local branch is recorded, not handed out

- **GIVEN** a run whose candidates are #5 and #9, in a repository that has the local branch `idd/5-old`
- **WHEN** `next` is called
- **THEN** it hands out #9, the run state holds #5 as stopped with the reason `existing work: local branch idd/5-old`, and no directory was made for #5

##### Example: the in-flight issue names its branch

- **GIVEN** a run in which `next` handed out #5, no outcome was recorded, and the directory of #5 is on the branch `idd/5-x`
- **WHEN** `next` is called again
- **THEN** it prints #5 with `in_flight` true and `branch` as `idd/5-x`

##### Example: existing work on GitHub is found by next

| GitHub and `origin` hold for #5 | `next` | the reason recorded for #5 |
| --- | --- | --- |
| nothing | hands out #5 | — |
| an open pull request #12 whose body has the line `Refs #5` | hands out #9 | begins with `existing work: ` and names pull request #12 |
| a branch `idd/5-x` on `origin` with one commit of its own | hands out #9 | begins with `existing work: ` and names `idd/5-x` |
| nothing, and the existing-work check cannot read the list of open pull requests | hands out neither #5 nor #9 | begins with `existing work: could not be determined`, for #9 as well |

- **GIVEN** a run whose candidates are #5 and #9, that takes no pull request over, and GitHub and `origin` as the row says
- **WHEN** `next` is called
- **THEN** it does what the row says; when #5 is not handed out, no directory was made for it and the run state holds it as stopped with the reason of the row

#### Scenario: candidates with work before the first free one

- **WHEN** several candidates have existing work and stand before the first one that has none
- **THEN** the number of calls of the existing-work check does not grow with the number of candidates that have work, up to 100 of them

##### Example: the calls of the existing-work check

| the candidates | what the check says | the issues of each call | `next` hands out |
| --- | --- | --- | --- |
| #5 #6 #7 | nothing about any of them | 5 | #5 |
| #5 to #11, and a local branch `idd/7-here` | #5, #6 and #8 are `blocked` | 5; 6 8 9 10 11; 9 | #9 |
| #5 #6 #7 | #5 is `blocked`; #6 is `clear`, and `blocked` when it is asked about again | 5; 6 7; 6; 7 | #7; #6 is recorded with the reason of the last answer |
| #5 to #8 | #5 and #7 are `blocked`; #6 cannot be read twice; #8 cannot be read once | 5; 6 7 8; 6; 8 | #8; #6 is recorded as not determined |
| #5 to #9 | #5 is `blocked`; in the call for many the merged pull requests cannot be read, #6 is `resume`, and #7 and #8 are `blocked` by a merged pull request and by one the issue names; #6 is `clear` when it is asked about again | 5; 6 7 8 9; 6 | #6 |
| #5 to #10 | the same with #6, #7 and #8 `blocked`, and #9 is `resume` both times | 5; 6 7 8 9 10; 9; 10 | #10; #9 is recorded with the reason of the last answer |
| #5 #6 #7 | #5 is `blocked`; #6 is `blocked` by a merged pull request while its reopenings cannot be read, and `clear` when it is asked about again | 5; 6 7; 6 | #6 |
| #5 #6 #7 | #5 is `blocked` and #6 is `resume`, and every read was made | 5; 6 7; 7 | #7 |
| #5 #6 #7 | a list is cut for each of them; #7 cannot be read the first time | 5; 6 7; 7 | none |
| #5 to #154 | all are `blocked` | 1, 100 and 49 issues | none |
| #5 to #8 | #5, #6 and #7 are `blocked`, and `next` is ended while it asks about #8 again | 5; 6 7 8; 8; then, in the following `next`, 8 | none; #5, #6 and #7 are recorded; the following `next` hands out #8 |

- **GIVEN** a run with the candidates of the row, none of them tried yet
- **WHEN** `next` is called
- **THEN** it makes the calls of the row, in that order
