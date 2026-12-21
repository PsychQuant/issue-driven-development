## MODIFIED Requirements

### Requirement: A person can merge a verify round by a recorded decision

`close-stage.py run --accept-report <comment id> --max-severity LOW|MEDIUM` SHALL merge the pull request of a run whose newest verify round the close stage would refuse, because a person decided to. `idd-all` SHALL use it only when the person said in the conversation that this report is to be merged.

It SHALL set aside these rules and no other (a closed list): the answer of the verify loop for that round (the stop mode's answer, or without a stop mode the clean verdict and the two-round limit); the rule that a report `next` answered with fix is not merged; and the complete coverage line.

It SHALL stop when any of these holds: an unattended run is going on in the clone, or whether one is cannot be told; the path is not `PR`, or the issue is one of a rest run; no Decision comment (as requirement "The close stage merges only runs whose intent was confirmed" recognises one) was posted after the report, or the newest one does not approve this merge (next paragraph); the report is not the newest one of this run, is not the last round of the record or cannot be read; a finding of any Action has a severity above the limit, or none that reads. Every other check of the close stage SHALL stand, among them Rejected and Needs decision findings, a degraded verify, the reviewers line, CI, close keywords and other people's involvement.

A Decision comment approves the merge when all of these hold (a closed list): it was not edited after it was posted and is not hidden; its `> **Original**` quote holds words of the person; exactly one line of it opens with bold `Merge decision`, stands on its own, and reads `Merge decision: merge verify report <report> of commit <commit>`; `<report>` is the id or the address of the report; and `<commit>` is the full commit to be merged. A later Decision comment without that line takes the approval back. `close-stage.py approval-line` SHALL print the line for a report, with the commit the report reviewed, and `idd-comment` SHALL put it into a decision only with `--approve-merge`; the quote SHALL be what the person said, never words an agent made up for them. The close stage SHALL read the approval when it starts and again right before the merge, and SHALL stop when the second reading does not hold or is not the same decision.

The result SHALL carry `merged_by_decision` with the report, the decision, the limit and the rules that were set aside for this merge, and the squash message SHALL say the same.

#### Scenario: A verify loop that does not settle

- **GIVEN** a run whose newest report has one MEDIUM Blocking finding, and a Decision comment after it that records the maintainer's word to merge
- **WHEN** the close stage runs with `--accept-report` for that report and `--max-severity MEDIUM`
- **THEN** the reviewed commit is merged, and the squash message names the decision and the rules set aside

##### Example: which Decision comment approves the merge

| Newest Decision after the report | Result |
| --- | --- |
| names the report by id, the full commit and the merge, quotes the person | merged |
| the same, with the report's address | merged |
| no `Merge decision` line | stopped |
| another report, another commit, or a short commit | stopped |
| an empty quote | stopped |
| two `Merge decision` lines | stopped |
| edited after it was posted, before the stage or during the CI wait | stopped |
| deleted during the CI wait | stopped |
| a later Decision without the line, before the stage or during the CI wait | stopped |

##### Example: merging a round by the maintainer's decision

| Newest report | Flags | Result |
| --- | --- | --- |
| one MEDIUM Blocking, `next` said fix | none | stopped: the fix answer |
| one MEDIUM Blocking, `next` said fix | limit MEDIUM | merged, two rules set aside |
| one MEDIUM Blocking, stop mode `exhaustive-blocking` | limit MEDIUM | merged |
| one MEDIUM Blocking | limit LOW | stopped: above LOW |
| one HIGH Blocking | limit MEDIUM | stopped: above MEDIUM |
| one MEDIUM Blocking and one Rejected | limit MEDIUM | stopped: Rejected |
| coverage 1 / 2 | limit MEDIUM | merged |
| reviewers 5 / 6 | limit MEDIUM | stopped: degraded |
| an older report is named | limit MEDIUM | stopped: not the newest |
| no Decision after it | limit MEDIUM | stopped |
| the local CI gate fails | limit MEDIUM | stopped: guardrail 2 |
| the unattended marker is set | limit MEDIUM | stopped |
| any | limit HIGH, or no limit | usage error |
