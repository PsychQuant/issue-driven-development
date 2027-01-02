## MODIFIED Requirements

### Requirement: A configured stop mode decides when the fix loop stops and whether the run merges

A run has a stop mode when the `--stop <mode>` flag of `idd-all`, or else the `verify_stop.mode` field of the resolved IDD config, names one of `early`, `exhaustive-blocking` or `exhaustive-all`. The flag takes precedence over the config. A flag with any other value SHALL stop `idd-all` before Phase 1 with a message naming the three values; so SHALL a `--stop` given more than once, and a bare `--stop` followed by another flag, which is never taken as its value. A config value outside the three SHALL be treated as no stop mode, and `idd-all` SHALL print one line saying so. The resolved mode, or its absence, SHALL be written into the run-state record when the mode is resolved and SHALL be read from there afterwards.

Each time `close-stage.py gate` reads a verify report that has not been read in this run, it SHALL append one round to the round record of the run-state record: the round number, the reviewed commit, the counts `blocking`, `in_scope` and `low_in_scope`, and whether the report's coverage line and reviewers line are complete; the latest gate result SHALL carry the two as well. Reading the same report again SHALL NOT add a round. The to-fix count of a round is `blocking + in_scope - low_in_scope`; for a run that carries `--in-chain`, and for a run that carries `--review` and has no stop mode, it is `blocking`.

After each round of a run with a stop mode, `idd-all` SHALL ask `close-stage.py next` whether to fix and verify again, and SHALL follow its answer; the model SHALL NOT decide this itself. `next` SHALL answer from the run-state record only (the mode, the round record and the latest gate result among it, and the other parts of it the rules below name, such as earlier `fix` answers and `--review` or `--in-chain`):

| Mode | Stops when | Merges on that stop |
|---|---|---|
| `early` | the to-fix count is 0, or, from round 2 on, it is not lower than the previous round's | when `blocking` is 0 |
| `exhaustive-blocking` | `blocking` is 0, or `blocking` was not lower than the previous round's in each of the last two rounds | when `blocking` is 0 |
| `exhaustive-all` | `blocking` is 0 and `in_scope` is 0, LOW findings included; for a run that carries `--in-chain`, `blocking` is 0 | always |

`--review` and the stop mode are two settings. A run that carries `--review` and has a stop mode, from the flag or from the config, SHALL stop where the table says and SHALL fix the same findings as a run without `--review`: Blocking and In-scope fix. It SHALL NOT merge on any stop and SHALL NOT close the issue. When its gate is clean, its pull request SHALL carry the same text as that of a `--review` run without a stop mode, and in a cloud session as that of any cloud run. When the mode stops while a Blocking or In-scope fix finding that is a security vulnerability is left, the run SHALL end without a push, as SHALL a run that would merge; other In-scope fix findings left SHALL be counted in the run report, which SHALL name the verify report that lists them. A run that carries `--in-chain`, with or without `--review`, SHALL fix Blocking findings only in every mode. The loop of `idd-all` and `next` SHALL follow the same rule for which findings are fixed.

An incomplete coverage line (`X / Y requirements addressed` with X lower than Y, or a round that records no such line) SHALL count as one Blocking finding in every rule of this table, the to-fix count included, so that the loop fixes it under the same stop rules and a stop merges only when the line is complete, as the close stage requires. When the round's reviewers line is incomplete (`R / T reviewers completed` with R lower than T), a stop that the table lets merge SHALL be answered without a merge, with that reason: a fix does not complete a degraded verify. A line SHALL count as complete only when the newest round and the latest gate read of the same report both record it complete, since reading a report again adds no round; a latest read that records nothing about the line (written by a gate from before this rule) does not confirm it. When the gate reads a recorded round's report again and finds a line incomplete, that round's record SHALL keep the line incomplete from then on, also after later rounds are recorded, while a read of it that is `unparseable` finds nothing about either line and SHALL leave the round's record as it was; and before the gate replaces the latest gate result, a line that result leaves incomplete (a value it does not carry included) SHALL be kept incomplete in the round of its report the same way, unless that result was `unparseable`, so that later rounds compare against it; the round's counts are not changed. A run without a stop mode SHALL keep its counts: the round summaries `next` gives for it do not add the coverage gap.

In every mode `next` SHALL answer stop without merging when the latest gate result is `unparseable` or holds a Rejected finding (a Rejected finding that a read of the newest round's report again finds counts, so the latest gate result keeps the read's Rejected count), and `exhaustive-all` has no round limit. A gate result read for a run whose run-state record was replaced while the gate was reading SHALL NOT be recorded: `init` writes a random `run_id`, every write and the deletion of the run state (by `init`, by the gate, by `next`'s fix answer and by `reset`) holds one per-issue lock, and the gate compares the `created_at` and `run_id` it read at its start with the record inside that lock. A gate result refused because the run state was replaced SHALL carry `replaced: true`, and so SHALL a `next` answer whose fix answer was refused for that reason; A gate that finds the record it read for deleted, and a `next` that finds it deleted before its locked re-read, SHALL answer the same way. Phase 4 SHALL stop the run on either, with or without a stop mode, SHALL NOT count, fix or push another round, and SHALL NOT run the abort cleanup (`reset`, `clear_unattended`), which belongs to the run that replaced it. Every merge and push SHALL also check the round record against the verify reports of the run: when a `## Verify: #N` report this account posted since the run began is not a round of the record, a round was not recorded and the close stage SHALL NOT merge, with or without a stop mode. `reset` with nothing to delete SHALL create nothing; when its lock cannot be taken it SHALL delete without it and warn. An `init` whose lock cannot be taken SHALL fail with a message and exit 3. A run-state record without a `verify_stop` field, or with a value that is not `null` or one of the three modes, SHALL be refused by `next` and by the close stage, never read as no stop mode. Reading the gate and `next` to write the PR body or the run report SHALL use their read-only form, which SHALL NOT change the round record or the fix answers: a report that appears after Phase 4 stopped is not a round, and the close stage does not merge on it. A gate result that `next` has already answered with fix (the same report on the same commit, or no report on the same commit) SHALL be answered stop without merging, in every run with or without a stop mode: a new round brings a new commit or a new report, and a round whose result was not recorded does not reuse the previous answer. When a finding to be fixed is a security vulnerability, `idd-all` SHALL stop without merging instead of fixing it, as for a run without a stop mode. When the run stops with a merge and findings remain, `idd-all` SHALL NOT change the branch for them: the commit that merges is the commit the last round reviewed, and the remaining findings SHALL be filed together as one follow-up issue. A merge allowed by this table SHALL require the Blocking, In-scope fix and LOW counts of the report the close stage re-reads to equal those of the last recorded round, and passes the same guardrails as a clean merge, including a complete coverage line and a complete reviewers line, which the verify gate SHALL read for every verdict, and it SHALL NOT leave an In-scope fix finding of severity CRITICAL, HIGH, P0 or P1 unfixed: the verify gate SHALL report their number, and the close stage itself SHALL refuse such a merge; a run with `--review` or `--in-chain`, or of type `meeting`, never merges.

With a stop mode, an attended run SHALL fix findings and verify again as an unattended run does, and SHALL ask the user only where a sub-skill asks in attended interaction; without a stop mode it hands the findings back as before. The run report SHALL state the stop mode, the number of rounds, the to-fix count of each round, and the reason `next` gave for stopping.

#### Scenario: early stops when the count stops falling and merges with no Blocking

- **GIVEN** a run with stop mode `early`
- **AND** rounds 1, 2 and 3 have to-fix counts 6, 4 and 4, and round 3 has 0 Blocking
- **WHEN** `close-stage.py next` runs after round 3
- **THEN** it answers stop with merge, giving the reason that the to-fix count did not fall (4 → 4)
- **AND** `idd-all` merges the commit round 3 reviewed and files one follow-up issue listing the 4 findings

#### Scenario: early stops with Blocking and does not merge

- **GIVEN** a run with stop mode `early`
- **AND** rounds 1 and 2 have to-fix counts 3 and 3, and round 2 has 1 Blocking
- **WHEN** `close-stage.py next` runs after round 2
- **THEN** it answers stop without merge, and the run stops at verified

#### Scenario: exhaustive-blocking reaches zero Blocking

- **GIVEN** a run with stop mode `exhaustive-blocking`
- **AND** rounds 1, 2 and 3 have `blocking` 2, 1 and 0, and round 3 has 3 In-scope fix findings
- **WHEN** `close-stage.py next` runs after round 3
- **THEN** it answers stop with merge, and the 3 findings are filed as one follow-up issue

#### Scenario: exhaustive-blocking stops when Blocking does not fall twice

- **GIVEN** a run with stop mode `exhaustive-blocking`
- **AND** rounds 1, 2 and 3 have `blocking` 2, 2 and 2
- **WHEN** `close-stage.py next` runs after round 3
- **THEN** it answers stop without merge; after round 2 it had answered fix

#### Scenario: exhaustive-all keeps going until nothing is left

- **GIVEN** a run with stop mode `exhaustive-all`
- **AND** round 6 has 0 Blocking and 1 In-scope fix finding that is LOW
- **WHEN** `close-stage.py next` runs after round 6
- **THEN** it answers fix
- **AND** when round 7 has 0 Blocking and 0 In-scope fix, it answers stop with merge

#### Scenario: A stop-mode merge needs a complete coverage line

- **GIVEN** a run with stop mode `early` whose rounds 1 and 2 each report 0 Blocking and 2 MEDIUM In-scope fix findings
- **AND** round 2's report says `3 / 5 requirements addressed`
- **WHEN** the close stage runs
- **THEN** it stops without merging, and the reason names the coverage line

#### Scenario: next fixes an incomplete coverage line before it merges

- **GIVEN** a run with stop mode `exhaustive-blocking` whose round 1 report has 0 Blocking findings, one LOW In-scope fix finding and `1 / 2 requirements addressed`
- **WHEN** `close-stage.py gate` reads it and `close-stage.py next` runs
- **THEN** `next` answers fix, and the reason names the coverage line
- **AND** when the round 2 report has 0 Blocking findings and a complete coverage line, `next` answers stop with merge

##### Example: an incomplete coverage line counts as one Blocking finding

| Mode | Rounds (`blocking,in_scope,low`); coverage of the last round | Answer |
| --- | --- | --- |
| `exhaustive-blocking` | `0,2,0`; incomplete | fix, to-fix count 3 |
| `early` | `0,1,1`; incomplete | fix, to-fix count 1 |
| `exhaustive-all` | `0,0,0`; incomplete | fix |
| `exhaustive-blocking` | `0,2,0` then `0,2,0`; complete | stop, merge |
| `exhaustive-blocking` | `1,0,0`, `1,0,0`, `0,0,0`; incomplete | stop, no merge, reason `(1 → 1 → 1)`, to-fix counts `1 1 1` |
| `early` | `0,1,0` then `0,0,0`; incomplete | stop, no merge, reason `(1 → 1)`, to-fix counts `1 1` |
| `exhaustive-blocking` | `0,0,0`; not recorded | fix |
| `exhaustive-blocking` | `0,0,0`; not recorded, while the latest read records it complete | fix |
| no stop mode | `0,2,0`; incomplete | the round's to-fix count stays 2 |
| `exhaustive-blocking` | `0,0,0`; complete, and the latest read records nothing about it | fix |

##### Example: the gate carries the coverage and reviewers lines to next

| Mode | Report the gate reads | Answer of `next` |
| --- | --- | --- |
| `exhaustive-blocking` | 0 Blocking, one LOW In-scope fix, `1 / 2 requirements addressed` | fix, naming the coverage line |
| `exhaustive-blocking` | then a second report, 0 Blocking, complete | stop, merge |
| `exhaustive-blocking` | 0 Blocking, one LOW In-scope fix, `4 / 5 reviewers completed` | stop, no merge, naming the degraded verify |
| `exhaustive-blocking` | a complete report, then the same report edited to `1 / 2 requirements addressed` and read again | one round; fix |
| `exhaustive-blocking` | a report with `1 / 2 requirements addressed`, then the same report edited to `1 / 1` and read again | one round; fix |
| `exhaustive-blocking` | a report with `4 / 5 reviewers completed`, then the same report edited to `6 / 6` and read again | stop, no merge |
| `exhaustive-blocking` | a report with `6 / 6 reviewers completed`, then the same report edited to `4 / 5` and read again, then a round 2 report | one round; stop, no merge, naming the degraded verify; round 1 keeps the reviewers line incomplete, also after round 2 is read (round 2 is recorded, and the latest gate result is its report) |
| `early` | round 1 with one MEDIUM In-scope fix finding and a complete coverage line, then the same report edited to `1 / 2` and read again; then a round 2 report with the same finding and a complete line | after round 1: fix, to-fix count 2, and round 1 keeps the line incomplete; after round 2: fix, to-fix counts `2 1` |
| `early` | round 1 with one MEDIUM In-scope fix finding whose latest read was written by a gate from before these lines (it carries neither line); then a round 2 report with the same finding and a complete line | after round 1: fix; after round 2: fix, to-fix counts `2 1`, and round 1 keeps both lines incomplete |
| `exhaustive-blocking` | a complete PASS report; then the same report edited to `1 / 2 requirements addressed` (unparseable for a PASS) and read again; then edited back and read again | stop with a merge; then one round, no merge, and round 1 keeps both lines complete; then stop with a merge |
| `exhaustive-blocking` | a report with 0 Blocking, one LOW In-scope fix finding and complete lines; then the same report edited to `1 / 2 requirements addressed` with a Rejected finding added, and read again | stop with a merge; then the latest gate result keeps a Rejected count of 1, and `next` stops without a merge, the reason naming the Rejected finding |
| `exhaustive-blocking` | three reports in a row, each with 0 Blocking, one LOW In-scope fix finding and `1 / 2 requirements addressed` | fix, fix, then stop without a merge, the reason naming `(1 → 1 → 1)` |
| `exhaustive-blocking` | a report read once, its latest gate result then rewritten as a gate from before these lines writes it (neither line), then the same report read again | one round; round 1 keeps both lines incomplete, and `next` does not merge |
| `exhaustive-blocking` | a report with a complete coverage line and `4 / 5 reviewers completed` | the latest gate result and round 1 each record the coverage line complete and the reviewers line incomplete |
| `exhaustive-blocking` | a report with `1 / 2 requirements addressed` and `4 / 5 reviewers completed`; then the same report edited to `1 / 1` and `6 / 6` and read again | the latest gate result and round 1 record both lines incomplete; then the latest gate result records both complete, while round 1 keeps both incomplete |
| `exhaustive-blocking` | a report with one LOW In-scope fix finding; then the same report edited so that the finding is Blocking and read again | one round; the gate reads 1 Blocking and no LOW In-scope fix, while round 1 keeps 0 Blocking, 1 In-scope fix and 1 LOW In-scope fix |

#### Scenario: A degraded verify does not merge

- **GIVEN** a run with stop mode `exhaustive-blocking` whose round reports 0 Blocking and `4 / 5 reviewers completed`
- **WHEN** `close-stage.py next` runs
- **THEN** it answers stop without merge, and the reason names the reviewers line

##### Example: an incomplete reviewers line stops without a merge

| Mode | Round | Reviewers line | Answer |
| --- | --- | --- | --- |
| `exhaustive-blocking` | `0,0,0` | incomplete | stop, no merge |
| `exhaustive-blocking` | `2,0,0` | incomplete | fix |
| `exhaustive-blocking` | `0,0,0` | recorded complete, incomplete when the same report is read again | stop, no merge |
| `exhaustive-blocking` | `0,0,0` | recorded complete, and the latest read records nothing about it | stop, no merge |
| `exhaustive-blocking` | `0,0,0` | not recorded, while the latest read records it complete | stop, no merge |

#### Scenario: The same report read twice is one round

- **GIVEN** a run whose round record holds 2 rounds
- **WHEN** `close-stage.py gate` reads round 2's report again
- **THEN** the round record still holds 2 rounds

#### Scenario: Flag over config, and values outside the three

- **GIVEN** the config sets `verify_stop.mode` to `early`
- **WHEN** `idd-all` runs with `--stop exhaustive-all`, with `--stop fast`, and, in another repository whose config sets the mode to `fast`, with no flag
- **THEN** the first run has stop mode `exhaustive-all`; the second stops before Phase 1 and names `early`, `exhaustive-blocking` and `exhaustive-all`; the third prints one line and runs without a stop mode

#### Scenario: An attended run with a stop mode fixes on its own

- **GIVEN** resolved interaction is `attended` and stop mode `early`
- **AND** verify round 1 reports 1 Blocking finding that is not a security vulnerability
- **WHEN** Phase 4 evaluates the result
- **THEN** `idd-all` fixes the finding, runs verify round 2, and asks `close-stage.py next` again

<!-- @trace
source: verify-stop-modes
updated: 2026-11-21
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

#### Scenario: A result already answered with fix stops the loop

- **GIVEN** a run with stop mode `early` whose round 1 has to-fix count 3, and `next` answered fix for it
- **WHEN** the next verify round posts no report and makes no commit, and the gate reads round 1's report again
- **THEN** `next` answers stop without merging, and the reason says that no new report or commit followed the fix answer

#### Scenario: A serious In-scope finding left unfixed is not merged

- **GIVEN** a run with stop mode `early` whose rounds 1 and 2 each report 0 Blocking and 2 In-scope fix findings, one of them HIGH
- **WHEN** the close stage runs after round 2
- **THEN** it stops without merging, and the reason names the HIGH In-scope fix finding

#### Scenario: exhaustive-all in a chain counts Blocking only

- **GIVEN** a run with stop mode `exhaustive-all` that carries `--in-chain`
- **AND** its round 1 has 0 Blocking and 2 In-scope fix findings
- **WHEN** `close-stage.py next` runs
- **THEN** it answers stop without merging, and the reason says the round has no Blocking finding

<!-- @trace
source: idd-595-fix1
updated: 2026-11-22
code:
  - plugins/issue-driven-dev/scripts/lib/stopmode.py
  - plugins/issue-driven-dev/scripts/verify-gate.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/close-stage.py
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

#### Scenario: The PR body reads the gate without recording a round

- **GIVEN** a run with stop mode `early` that stopped without a merge after round 2
- **AND** a new verify report appears on the same commit before Phase 5
- **WHEN** Phase 5 reads the gate and `next` in their read-only form to write the PR body
- **THEN** the round record still holds 2 rounds and `next` still answers stop
- **AND** the close stage stops without merging, because the newest report is not the round the stop mode judged

<!-- @trace
source: idd-595-fix4
updated: 2026-11-22
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

#### Scenario: A replaced run is not recorded, even within the same second

- **GIVEN** a gate that started reading for a run, and another `init` that replaced the run state with the same `created_at` before the gate recorded its round
- **WHEN** the gate records its result
- **THEN** nothing is written, and the gate answers `unparseable`

##### Example: the run state is identified and locked

| Situation | Result |
| --- | --- |
| the record has the gate's `created_at` and `run_id` | the round is recorded |
| same `created_at`, another `run_id` | refused: the run state was replaced |
| another process holds the run-state lock | the writer waits for it; a second exclusive lock cannot be taken |
| the record has no `verify_stop` field | `next` answers stop, undecided; the close stage stops |

#### Scenario: A replaced run stops

- **GIVEN** a run whose state another `/idd-all` replaced while its gate or its `next` was running
- **WHEN** Phase 4 reads the answers
- **THEN** the gate's or next's answer carries `replaced: true`, and Phase 4 stops without fixing

##### Example: replaced is marked and stops the run

| Situation | Answer | Phase 4 |
| --- | --- | --- |
| the gate read for a run whose `run_id` is no longer on disk | gate unparseable, `replaced: true` | stops |
| `next` re-reads a record with another `run_id` before writing its fix answer | stop, undecided, `replaced: true` | stops |
| `reset` while another process holds the run-state lock | waits for the lock, then deletes | — |
| the record the gate read for was deleted before it wrote | gate unparseable, `replaced: true` | stops, no cleanup |

#### Scenario: An unrecorded round blocks the merge

- **GIVEN** a run whose round record lacks one of the verify reports this account posted for the issue since the run began
- **WHEN** the close stage checks the merge
- **THEN** it does not merge, and says a round was not recorded

##### Example: an unrecorded round blocks the merge

| Reports of the run | Round record | Close stage |
| --- | --- | --- |
| report A | round with report A | the ledger does not refuse |
| reports A and B | round with report B only | refused: a round was not recorded |

#### Scenario: A stop mode decides how deep a --review run fixes

- **GIVEN** a run with stop mode `exhaustive-all` that carries `--review`
- **AND** its round 1 has 0 Blocking and 2 In-scope fix findings
- **WHEN** `close-stage.py next` runs, `idd-all` fixes both findings, and round 2 leaves no finding
- **THEN** `next` answers fix after round 1 and stop without merging after round 2, and the close stage merges nothing

##### Example: what a run that never merges fixes

| Flags | Mode | Rounds (`blocking,in_scope,low`) | Answer | To-fix counts |
| --- | --- | --- | --- | --- |
| `--review` | `exhaustive-all` | `0,2,0` | fix | `2` |
| `--review` | `exhaustive-all` | `0,1,1` | fix | `0` |
| `--review` | `exhaustive-all` | `0,2,0` then `0,0,0` | stop, no merge | `2 0` |
| `--review` | `early` | `0,3,1` | fix | `2` |
| `--review` | `early` | `0,3,0` then `0,3,0` | stop, no merge | `3 3` |
| `--review` | `exhaustive-blocking` | `1,3,0` | fix | `4` |
| `--review` | `exhaustive-blocking` | `0,3,0` | stop, no merge | `3` |
| `--review` | no stop mode | `0,3,0` | stop, no merge | `0` |
| `--review` | no stop mode, unattended | `1,3,0` then `1,3,0` | stop, no merge | `1 1` |
| `--in-chain`, with or without `--review` | none, or any of the three | `0,3,0` | stop, no merge | `0` |

##### Example: the pull request text of a clean run that does not merge

| Run | Mode | Verify box | Text |
| --- | --- | --- | --- |
| `--review` | none, or any of the three | ticked | ready to merge; this run carries `--review`: no automatic merge |
| cloud session | none, or `exhaustive-all` | ticked | ready to merge; it never merges or closes, and its verify is Claude-only |
| neither | `early`, and `next` answered stop without a merge | not ticked | the stop mode stops without a merge, with the reason; a person decides |

##### Example: a security finding left when the mode stops

| Flags | `next` answers | The security finding is | The run |
| --- | --- | --- | --- |
| `--review` | stop, no merge | In-scope fix | ends without a push |
| `--review` | stop, no merge | Blocking | ends without a push |
| none | stop, merge | In-scope fix | ends without a push |
| `--review` | stop, no merge | Follow-up | goes on |
| `--in-chain`, with or without `--review` | stop, no merge | In-scope fix | goes on |
