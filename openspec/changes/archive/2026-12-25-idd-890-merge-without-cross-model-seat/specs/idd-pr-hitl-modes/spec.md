## ADDED Requirements

### Requirement: A decision can merge a round without the cross-model seat

A person's decision SHALL be able to merge a verify round whose only gap is the cross-model seat, left out because its quota was used up. The decision SHALL name that gap: its `Merge decision` line ends in ` without the cross-model seat (its quota was used up)`. `run --accept-report` SHALL then set aside this gap and nothing else of a degraded verify when all of these hold (a closed list):

- the state folder of the clone holds the record that `verify-round.py check` left (`idd-verify`, requirement "A round that lacks only the cross-model seat leaves a record"), and it names the commit and the digest of the text of this report. What the report says about its seats SHALL NOT stand for the record;
- the verify gate, which reads the report again, says `only_quota_gap`.

Without either, and for a decision that does not name the gap, the close stage SHALL stop. The record is read with the approval: when the stage starts and again right before the merge. All other rules of "A person can merge a verify round by a recorded decision" SHALL hold, among them the limit of the severity, the compared severities, Rejected, Needs decision and serious Follow-up findings, the newest report, the commit, CI and other people's involvement; the rules that requirement sets aside MAY be set aside for the same merge, the limit of two rounds among them.

The verify gate SHALL report `only_quota_gap`: true only when the `Round check:` line says `cross-model not run (its quota is used up)`; one line and no other counts reviewers, it reads `R / T reviewers completed` with nothing after it, and R is one less than T; nothing a person sees in the report, code blocks too, says or may say that someone stood in for a reviewer (the words are in `scripts/lib/quotaseat.py`, among them coordinator, self-review, stand-in and Agent failed; a report that uses one of them for something else SHALL be refused as well); and `Process Gaps` stands once in the visible text, as a heading of its own whose section is a list with one item, `codex: cross-model pass incomplete — its quota is used up`, with at most the reset time of the probe after it. It SHALL change neither the status nor `process_gaps`.

An unattended run SHALL NOT be able to decide this: `approval-line --without-cross-model yes --cwd <clone>`, which prints the line, SHALL print nothing while an unattended run is going on in the clone or when that cannot be told, nor in a Claude Code cloud session, and `run --accept-report` stops in each of these as before. It SHALL print nothing without the record either. `idd-comment` SHALL ask for that line only when the person's own words say that the round is merged without the seat.

`merged_by_decision` SHALL carry `without_cross_model`, what the probe said, and name the gap among the rules set aside. The squash message SHALL say that no cross-model reviewer took part, and `idd-all` SHALL ask `idd-close` to say so in the closing summary.

#### Scenario: The cross-model seat is missing because its quota was used up

- **GIVEN** an unattended run that ended at verified with a clean report, `5 / 6 reviewers completed`, whose cross-model seat was left out for its quota
- **WHEN** the maintainer says to merge it without that seat, the decision is recorded with the line for it, and the close stage runs with `--accept-report`
- **THEN** the reviewed commit is merged, and the result, the squash message and the closing summary say that no cross-model reviewer took part

##### Example: a decision that goes without the cross-model seat

| The round | The decision's line | Result |
| --- | --- | --- |
| clean, that seat missing, with the record | names the seat | merged, one rule set aside |
| the same, no decision | none | stopped: degraded |
| the same | does not name the seat | stopped |
| the same, the third round of an unattended run | names the seat | merged, two rules set aside |
| the same, and the quota was used up when the run started | names the seat | merged |
| the same, no record; or one of another report, another commit or another reason | names the seat | stopped |
| the record goes during the CI wait | names the seat | stopped |
| `declined by the user` in the place of the quota | names the seat | stopped |
| a Claude seat missing as well: `4 / 6`, or an item of its own, or named in the same item, or after the count in the reviewers line, or in a line below Engine | names the seat | stopped |
| a Rejected finding, a finding above the limit, severities not compared, a newer report, a comment of another person, or a failure of CI | names the seat | stopped, for that reason |
| any, while the unattended marker is set | none can be printed | stopped |
| any, in a cloud session | none can be printed | stopped |

##### Example: which report lacks only that seat

| `Round check:` | Reviewers | Below `### Process Gaps` | `only_quota_gap` |
| --- | --- | --- | --- |
| `cross-model not run (its quota is used up); …` | 5 / 6 | the one item | true |
| the same | 5 / 6 | the one item with `; it resets at 2026-12-26 09:00+0800` | true |
| the same | 5 / 6 | two items, more in the item, or anything after the list | false |
| the same | 5 / 6 | the one item, and `Process Gaps` once more elsewhere | false |
| the same | 4 / 6 or 6 / 6 | the one item | false |
| the same | 5 / 6, and more words in that line | the one item | false |
| the same | 5 / 6, and another count of reviewers | the one item | false |
| the same | 5 / 6, and a line `logic: Agent failed, coordinator fallback` anywhere | the one item | false |
| `cross-model not run (declined by the user); …` | 5 / 6 | the one item | false |
| `cross-model not completed (exit 1); …` | 5 / 6 | the one item | false |

## MODIFIED Requirements

### Requirement: An automatic merge needs the Round check line

The verify gate SHALL report what the report's `Round check:` line says: `cross_model` (`completed`, `not completed` or `not run`) and `severity_checked` (true only for `N / N covered` with equal numbers). Both SHALL be null when the report has no such line, more than one, or one that does not read; the status does not change. A `cross_model` other than `completed` SHALL set `process_gaps`. Every merge and push of the close stage, with a stop mode or without, SHALL stop at verified unless `cross_model` is `completed` and `severity_checked` is true, and SHALL say which is missing. The one exception is a merge that a person decided on and whose decision names the missing seat (requirement "A decision can merge a round without the cross-model seat"); `severity_checked` is needed there too.

#### Scenario: A complete-looking round without the cross-model seat

- **GIVEN** a clean report that says `5 / 5 reviewers completed`, has no process-gap section, and whose `Round check:` line says `cross-model not run (declined by the user)`
- **WHEN** the close stage reads it
- **THEN** the run stops at verified

##### Example: what the gate reads from the Round check line

| The line | status | `cross_model` | `severity_checked` | `process_gaps` |
| --- | --- | --- | --- | --- |
| `cross-model completed; severity 3 / 3 covered` | clean | completed | true | false |
| `cross-model not run (declined by the user); severity 0 / 0 covered` | clean | not run | true | true |
| `cross-model not completed (exit 1); severity 2 / 2 covered` | clean | not completed | true | true |
| `cross-model completed; severity not checked (…)` | clean | completed | false | false |
| `cross-model completed; severity 2 / 3 covered` | clean | completed | false | false |
| none, or two, or one in other words | clean | null | null | false |

##### Example: what the close stage does with the Round check line

| The line | Merge |
| --- | --- |
| `cross-model completed; severity 1 / 1 covered` | yes |
| `cross-model not completed (exit 1); severity 1 / 1 covered` | no |
| `cross-model completed; severity not checked (…)` | no |
| none | no |

### Requirement: A run whose Codex quota is used up says so at the start and reaches the pull request

`idd-all` SHALL probe the cross-model seat once before it diagnoses or implements anything, outside a cloud session and outside a sub-run of a chain: `close-stage.py init --codex-call <codex-call>` runs the probe and writes into the run state whether the quota was used up. It SHALL tell the person when it was. A run whose run state says so SHALL NOT be merged by the close stage, and `next` SHALL answer no merge for it, also when a later verify round has the cross-model seat again; only a person's recorded decision (`--accept-report`) merges it, and where the round to be merged lacks the seat, only a decision that names the missing seat (requirement "A decision can merge a round without the cross-model seat"). An unattended run SHALL then go on: it passes `--accept-no-cross-model` to `idd-verify`, so that the round runs with the other reviewers, the report says which seat is missing, and the pull request is opened; the close stage does not merge such a run by itself. An attended run SHALL ask unless the person gave the flag. Any other answer of the probe changes nothing.

When `idd-verify` ends with `Verify stopped:`, nothing was verified: `idd-all` SHALL run neither the gate nor `next`, SHALL make no fix, and SHALL push nothing.

#### Scenario: A run overnight on an account without quota

- **GIVEN** an unattended run and a quota that is used up until the next morning
- **WHEN** the run starts
- **THEN** it says so first, the pull request is open at the end with a report that lacks the cross-model seat, and nothing was merged

##### Example: a run whose Codex quota is used up

| Interaction | The person gave `--accept-no-cross-model` | Passed to `idd-verify` |
| --- | --- | --- |
| unattended | no | yes |
| attended | no | no: the person is asked |
| attended | yes | yes |

##### Example: a run that started with the Codex quota used up

| Start-up probe | Later round | Close stage | `next` |
| --- | --- | --- | --- |
| quota used up | clean, with the cross-model seat | does not merge | merge false |
| available | clean | merges | merge true |

### Requirement: A person can merge a verify round by a recorded decision

`close-stage.py run --accept-report <comment id> --max-severity LOW|MEDIUM` SHALL merge the pull request of a run whose newest verify round the close stage would refuse, because a person decided to. `idd-all` SHALL use it only when the person said in the conversation that this report is to be merged.

It SHALL set aside these rules and no other (a closed list): the answer of the verify loop for that round (the stop mode's answer, or without a stop mode the clean verdict and the two-round limit); the rule that a report `next` answered with fix is not merged; the complete coverage line; and, only when the decision names it, the gap of the cross-model seat whose quota was used up (requirement "A decision can merge a round without the cross-model seat").

It SHALL stop when any of these holds: an unattended run is going on in the clone, or whether one is cannot be told; the path is not `PR`, or the issue is one of a rest run; no Decision comment (as requirement "The close stage merges only runs whose intent was confirmed" recognises one) was posted after the report, or the newest one does not approve this merge (next paragraph) or is by an account that cannot decide; the report is not the newest one of this run, is not the last round of the record or cannot be read; a finding of any Action has a severity above the limit, or none that reads. Every other check of the close stage SHALL stand, among them Rejected and Needs decision findings, a verify that is degraded in any other way, the reviewers line, CI, close keywords and other people's involvement.

A Decision comment approves the merge when all of these hold (a closed list): it was not edited after it was posted and is not hidden; its `> **Original**` quote holds words of the person; exactly one line of it opens with bold `Merge decision`, stands on its own, and reads `Merge decision: merge verify report <report> of commit <commit>`, with nothing after it but, for a round without the cross-model seat, ` without the cross-model seat (its quota was used up)`; `<report>` is the id or the address of the report; and `<commit>` is the full commit to be merged. A later Decision comment without that line takes the approval back. The newest Decision comment SHALL be by an account that can decide: the account of a person (type `User`, never a GitHub App), which either may write to the repository (`author_association` `OWNER`, `MEMBER` or `COLLABORATOR`) or is the account the run uses. When it is by any other account the close stage SHALL stop, and an approval before it SHALL NOT stand. `close-stage.py approval-line` SHALL print the line for a report, with the commit the report reviewed, and `idd-comment` SHALL put it into a decision only with `--approve-merge`; the quote SHALL be what the person said, never words an agent made up for them. The close stage SHALL read the approval when it starts and again right before the merge, and SHALL stop when the second reading does not hold or is not the same decision.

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

##### Example: whose Decision approves the merge

| Account of the newest Decision | Type | Association | Result |
| --- | --- | --- | --- |
| another one | User | MEMBER or COLLABORATOR | can decide |
| the account of the run | User | any | can decide |
| another one | User | CONTRIBUTOR, NONE or not readable | stopped |
| any, also the account of the run | Bot, or not readable | any | stopped |
| a GitHub App, after an approval by a person | Bot | NONE | stopped |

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
| reviewers 5 / 6, and the decision does not name the cross-model seat | limit MEDIUM | stopped: degraded |
| an older report is named | limit MEDIUM | stopped: not the newest |
| no Decision after it | limit MEDIUM | stopped |
| the local CI gate fails | limit MEDIUM | stopped: guardrail 2 |
| the unattended marker is set | limit MEDIUM | stopped |
| any | limit HIGH, or no limit | usage error |
