## ADDED Requirements

### Requirement: The Diagnosis says whether the premise of the issue still holds

An old issue may be solved by another change, name a file or a behaviour that is gone, or be replaced by a later decision; no label and no Complexity says so. `idd-diagnose` SHALL judge, before it writes its report, whether the premise of the issue still holds, from what it looks up (what the body names is still there, the behaviour it describes is still that of the code, no later comment, issue or merged pull request replaced it), and SHALL write it into the Diagnosis as a section `### Premise` whose first line is `- **Premise**: <score> — <reason>`. The score is an integer from 1 (it certainly holds) to 6 (it certainly does not), without a midpoint, with an example for each score in the skill: 1 to 3 say that the premise holds, 4 that it cannot be confirmed, 5 and 6 that it probably or certainly no longer holds. The reason names the evidence. The age of an issue alone is not evidence. An issue of type `meeting` gets no such section. The judgment is the model's; `idd-diagnose` neither stops nor closes an issue because of it.

One function of `scripts/lib/intent.py` SHALL read the score, from the newest trusted Diagnosis only. A Diagnosis without exactly one such section outside a code fence, or whose first line is not of that form, gives no score, and no score is not read as "it holds". A rest run does not implement an issue without a score of 1 to 3 (requirement "An issue is looked at again between its diagnosis and its implementation"). A run that names its issue goes on whatever the score is: a person named the issue.

#### Scenario: the premise of an old issue is gone

- **WHEN** the Diagnosis of the issue in flight gives its premise the score 5
- **THEN** the issue is recorded as stopped with the score and the reason, it is not implemented, and the report of the run lists it

##### Example: the diagnosis says whether the premise of the issue still holds

| the Diagnosis of #5 | `recheck` |
| --- | --- |
| score 1 | exits 0 |
| score 2 | exits 0 |
| score 3 | exits 0 |
| score 4 | exits 1, and its line gives the score and the reason |
| score 5 | exits 1, and its line gives the score and the reason |
| score 6 | exits 1, and its line gives the score and the reason |
| there is none | exits 1, and its line says that the Diagnosis does not say |
| it has no `### Premise` | exits 1, and its line says that the Diagnosis does not say |

- **GIVEN** a rest run at `T` with #5 in flight, whose body shows no open clarity row, and the Diagnosis of the row by an account with write access
- **WHEN** `recheck` runs for #5
- **THEN** it does what the row says

## MODIFIED Requirements

### Requirement: An issue is looked at again between its diagnosis and its implementation

The class of an issue is decided before it is handed out, so a question that its diagnosis writes into its body is not in it. `rest-queue.py recheck --cwd C --repo O/R --issue N --token K` SHALL read the issue in flight again and SHALL exit with code 0 only when its body, as GitHub renders it, shows no open clarity row (`open_clarity_rows` of `scripts/lib/intent.py`, the one implementation) and its newest trusted Diagnosis gives its premise a score of 1 to 3 (requirement "The Diagnosis says whether the premise of the issue still holds"). It SHALL exit with code 1 and one reason line when the body shows an open row (the line holds the questions), when the body cannot be read as GitHub renders it, when the score is 4 to 6 (the line gives the score and its reason), when the Diagnosis gives no score, and when `N` is not the issue in flight; with code 3 when GitHub cannot be read; and with code 4 when the token is not the one of the run. It writes nothing.

In rest mode `idd-all` SHALL run `recheck` after Phase 2 and before Phase 3 of every issue, and SHALL go on to Phase 3 only when it exits with code 0. On 1 and on 3 it SHALL NOT implement the issue, push a branch or open a pull request: it records the issue as stopped with the line `recheck` printed and goes on with the next one; the question, or whether the issue is still worth doing, is for a person; `idd-all` SHALL NOT guess it and SHALL NOT change the score and try again. On 4 it ends the invocation. A run that was interrupted before Phase 3 runs it too.

Nothing but the body and the Diagnosis is read again after the hand-out: a comment by an account without write access, and a question that comes up after Phase 3 began, do not stop the issue; the close stage stops the merge for them, as it does for a run that names the issue. A run that names its issue does not run `recheck`.

#### Scenario: the diagnosis of an issue asks a person something

- **WHEN** the body of the issue in flight shows an open clarity row after Phase 2
- **THEN** the issue is recorded as stopped with the question, no branch of it is pushed, and the run goes on with the next issue

##### Example: a question that came up in the diagnosis stops the issue before it is implemented

| `recheck` for | its state | exit |
| --- | --- | --- |
| #5, in flight | its body shows no open row | 0 |
| #5, in flight | its body shows two open rows | 1, and one line names #5 and holds both questions |
| #5, after its `record` | #9 is in flight | 1 |
| #9, in flight | GitHub cannot be read | 3 |
| #9, in flight | GitHub renders its body as nothing | 1, and the line says so |

- **GIVEN** a rest run at `T` with candidates #5 and #9, in which `next` handed out #5, whose Diagnosis gives its premise the score 1
- **WHEN** `recheck` runs as each row says, in this order, and `record` takes the line of the second row as the reason of #5 before the third
- **THEN** it exits as the row says, and `next` hands out #9 after the `record`
