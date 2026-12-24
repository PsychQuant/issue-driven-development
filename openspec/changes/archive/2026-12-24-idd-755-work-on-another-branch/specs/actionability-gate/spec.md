## MODIFIED Requirements

### Requirement: The findings of a failed verify are not written as blockers

`idd-update` SHALL write into `### Blocking` only what keeps the next step from starting and lies outside the code, and only these two kinds: a question the maintainer has to answer, and a dependency on another issue, an upstream fix or an outside condition. When the `### Existing work` of the latest Diagnosis says that the work of the issue is on the branch of issue #M, that dependency SHALL be written as a bullet that begins `工作在 #M 的分支上`, until #M is closed. The findings of a verify round that failed SHALL go into a section of their own, `### Open verify findings`, which stays until a later verify round passed (a fix in progress keeps it); a condition that has to hold before the issue is closed, and not before it is fixed, is noted there. A finding whose Action is `Needs decision` is written into both. How the gate reads `### Blocking` does not change.

#### Scenario: The fix round after a failed verify

- **GIVEN** verify round 1 failed with two Blocking findings and nothing else is in the way
- **WHEN** `idd-update` has written the status and `idd-implement` asks the gate
- **THEN** the issue is actionable

##### Example: what idd-update writes after a verify that failed

| `### Blocking` | `### Open verify findings` | The gate reads a blocker |
| --- | --- | --- |
| `- (none)` | `- row 1, HIGH: …` | no |
| `- waits for #12` | `- row 1, HIGH: …` | yes, `- waits for #12` |

## ADDED Requirements

### Requirement: A stop on work that is on another issue's branch names that issue

When the solution of an issue is to finish and merge the branch that another open issue #M has, `idd-diagnose` SHALL write one line that begins `工作在 #M 的分支上` into the `### Existing work` of the Diagnosis, and `idd-update` SHALL carry it into the `### Blocking` of the issue body.

When `/idd-all #N` stops because `### Blocking` is not empty and one of its bullets begins `工作在 #M 的分支上`, with `-`, `*` or `+` as the bullet, also after a checkbox, and with the `**` or `__` of bold around all or part of these words, with a number other than N, it SHALL print one more line that says to run `/idd-all #M` first and to look at #N again afterwards, and its report SHALL hold that line under `Stopped:`. For any other blocker it SHALL print no such line. The verdict of the gate SHALL NOT change, `/idd-all` SHALL NOT start the run of #M by itself, and nothing but the number SHALL be taken from the bullet. When the body cannot be read at that point the line is left out; the run has stopped already.

The check before a merge that every commit names the issue of the run SHALL stay as it is: a branch whose commits name several issues still stops at verified.

#### Scenario: the work of an issue is on the branch of another one

- **GIVEN** the `### Blocking` of #7 holds `- 工作在 #12 的分支上（idd/12-x，還沒合併）`
- **WHEN** `/idd-all #7` runs
- **THEN** it stops as for any other blocker, and says to run `/idd-all #12` first

##### Example: what the stop of /idd-all says

| `### Blocking` of #7 | The line names |
| --- | --- |
| `- 工作在 #12 的分支上` | `/idd-all #12` |
| `- 工作在 #12 的分支上（idd/12-x，還沒合併）` | `/idd-all #12` |
| `- 等維護者回答 Q1`, then `- 工作在 #12 的分支上` | `/idd-all #12` |
| `- **工作在 #12 的分支上**` | `/idd-all #12` |
| `- [ ] 工作在 #12 的分支上` | `/idd-all #12` |
| `- [x] **工作在 #12 的分支上**（idd/12-x）` | `/idd-all #12` |
| `- 工作在 **#12** 的分支上` | `/idd-all #12` |
| `- **工作在 #12** 的分支上` | `/idd-all #12` |
| `- __工作在 #12 的分支上__` | `/idd-all #12` |
| `+ 工作在 #12 的分支上（idd/12-x）` | `/idd-all #12` |
| `- 工作在 #1**2** 的分支上` | no line |
| `工作在 **#12** 的分支上`, no bullet | no line |
| `- 等 #12 合併` | no line |
| `- 等 #3；工作在 #12 的分支上` | no line |
| `- 工作在 #7 的分支上` | no line |
| `- 工作在 #N 的分支上` | no line |
| `- 工作在 x/y#12 的分支上` | no line |
| `- (none)` | no line, and nothing stops here |
| the body cannot be read | no line |
