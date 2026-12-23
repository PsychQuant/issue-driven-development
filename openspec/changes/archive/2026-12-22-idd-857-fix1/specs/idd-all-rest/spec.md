## MODIFIED Requirements

### Requirement: A local branch with the work of several issues keeps each of them out of the run

A rest run SHALL NOT start over an issue whose commits are on a local `idd/` branch that is named after another issue. `next` SHALL record it as existing work, with the branch and the commit in the reason, and `start` SHALL list it apart from the run order. The subject of a commit is git's own (`%s`): the first paragraph of the message, folded to one line.

#### Scenario: a cluster branch of another session

- **GIVEN** a local branch `idd/4-5-many` with a commit whose subject ends in `(#7)` and which is not on the default branch
- **WHEN** a rest run reaches issue #7
- **THEN** #7 is not handed out and is recorded as existing work on `idd/4-5-many`

##### Example: a branch that holds the work of several issues

- **GIVEN** the candidates #5 to #11 and #14, a local branch `idd/4-5-many`, and a commit `feat: on main (#11)` on the default branch

| commit on `idd/4-5-many` | what it holds back |
| --- | --- |
| `feat: one (#5)` | #5 |
| `feat: two`, with the line `Refs #6` | #6 |
| `feat: three (#7) (#12)` | #7 (and #12) |
| `feat: four (#8, #13)` | #8 (and #13) |
| `feat: a subject` and, on the second line, `of two lines (#14)` | #14 |
| `mentions #9 only` | nothing |
| `Refs other/repo#10` | nothing |

- **WHEN** `start` and then `next` run
- **THEN** the run order is #9, #10, #11; the line of existing work names #5, #6, #7, #8 and #14 with `idd/4-5-many`; `next` hands out #9; and the reason recorded for each one `next` came past names the branch
