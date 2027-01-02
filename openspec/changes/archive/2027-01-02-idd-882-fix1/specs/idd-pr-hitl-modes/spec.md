## MODIFIED Requirements

### Requirement: A run can stop before verify when the Codex quota is used up

The IDD config field `cross_model_quota` SHALL choose what an unattended `idd-all` run does when the probe at its start says that the quota of the cross-model seat is used up: `continue`, the same as no such field, or `stop-before-verify`. Any other value SHALL count as `stop-before-verify`, with a warning. `--accept-no-cross-model` SHALL win over the field for one run. A config file that cannot be read, or is not exactly one JSON object, SHALL end the run in Step 0.2, before anything is recorded, whatever the flag says.

`close-stage.py init` SHALL take the decision once, from `--on-quota` and the probe, and SHALL write it into the run state as `stop_before_verify`: the reason, with the reset time when the answer gave one. Every later step SHALL read it there. `idd-all` SHALL stop with a line that names the lost value, before it records the run, when it has neither of the two values to give. These runs SHALL NOT get it (closed list): an attended run, a sub-run of a chain, a run whose probe was not made (a Claude Code cloud session), and one whose probe says available or cannot tell. A run with `--review` and an issue of a rest run get it as any other.

Before its first verify `idd-all` SHALL read `stop_before_verify` together with the `run_id` of the record. When its own `init` wrote a record and the one there now is another run's, or there is none, it SHALL stop as a replaced run does (scenario "A replaced run stops"): no verify, no push, no pull request, and nothing removed. A value this step needs and no longer has (the issue number, the clone or, when the record says stop, the `run_id` of this run) SHALL end the step with a line that names the value, before any verify or push; it goes on when the value is filled in, and a run that cannot find its `run_id` again SHALL stop as a replaced run does.

A run with `stop_before_verify` SHALL NOT call `idd-verify`, and its Phase 4 SHALL call neither the gate nor `next`; Phase 5 calls both with `--read-only yes`, which records nothing. It SHALL run the local CI gate and, when that and the newest verify report on the issue let it go on (requirement "A run that stopped before verify goes by the newest verify report"), push the branch and open the pull request. The text of the pull request SHALL say that its commits are not verified and why, and SHALL NOT tick the box of verify, whatever the gate reads. Without `--review` and without a stop mode, and when that report and the earlier text of the pull request leave nothing to a person, it SHALL also say that a later rest run may verify them on this branch and merge it, in the words by which a rest run knows such a pull request (requirement "Open pull requests are handled before the issues" of `idd-all-rest`), and that `/idd-all #N` goes on at once after the reset. In every other case, also when whether the run has a stop mode or `--review` cannot be read, it SHALL say instead that the run will not merge it and a person decides, and that `/idd-all #N` with the same flags goes on. It SHALL NOT name `/idd-verify #N --pr P`: after the report of that command no run merges the pull request. The close stage SHALL stop with the same reason before it reads anything from GitHub, unless a person's recorded decision is given (`--accept-report`), which merges only after `close-stage.py gate` recorded the round of the report it is about. The report SHALL have the reason and the reset time under `Stopped:`, with `--review` too, and under `Next:` the ways to go on, in this order: `/idd-all #N` with the same flags, which takes a Diagnosis that still holds as it is and does only what is left of the implementation; `/idd-all rest`, once a person removed the directory an earlier rest run left for the issue and while no working tree of the repository has its branch checked out and the issue has no clone of its own; and, for a person who merges, `/idd-verify #N --pr P`, which makes no new diagnosis or implementation. With the last one it SHALL say that its report is a comment on the pull request, after which neither `/idd-all` nor a rest run merges it, and that a fix made after it is pushed before the pull request is verified again. In a rest run the reason recorded for the issue SHALL also name the pull request and `/idd-all #N`, with `--review` when the run has it. The line that Phase 6 prints when it keeps the record of such a run SHALL NOT say that the close stage can run again for the same commit; it SHALL name the gate and the recorded decision, in this order.

#### Scenario: An overnight run waits for the complete verify

- **GIVEN** an unattended run in a repository whose config has `"cross_model_quota": "stop-before-verify"`, and a quota that is used up until the next morning
- **WHEN** the implementation is done
- **THEN** no reviewer is dispatched, the pull request is open and says that nothing was verified, nothing is merged, and the report names the time of the reset and the command that goes on

##### Example: what the field and the flag give

| `cross_model_quota` | `--accept-no-cross-model` | What a used-up quota does |
| --- | --- | --- |
| no config, or no such field | no | continue |
| `"continue"` | no | continue |
| `"stop-before-verify"` | no | stop-before-verify |
| `"stop-before-verify"` | yes | continue |
| `"stop"` or `null` | no | stop-before-verify, with a warning |
| a config file that is empty, is not JSON, or holds more than one object or a list | no, or yes | nothing: the run ended in Step 0.2 |

##### Example: which run stops before verify

| Run | Probe at the start | Phase 4 |
| --- | --- | --- |
| unattended, set to stop | quota used up | stops, with the reset time when there is one |
| the same with `--review` | quota used up | stops |
| unattended, set to continue, or `init` without `--on-quota` | quota used up | verify runs |
| attended, set to stop | quota used up | verify runs, after the question |
| a sub-run of a chain, set to stop | quota used up | verify runs |
| a cloud session, set to stop | not made | verify runs |
| unattended, set to stop | available, or cannot tell | verify runs |
| unattended, and the record is another run's by now, or gone | any | stops as a replaced run |
| the record says stop, and the `run_id` of this run was lost | quota used up | ends with a line that names `RUN_ID`, without a verify or a push |
| the clone was lost, whatever the record says | any | ends with a line that names `CWD`, without a verify or a push |

##### Example: what the pull request says

| Run state | Gate | Text |
| --- | --- | --- |
| `stop_before_verify` | no report | not verified, the reason with the reset time, a later rest run may verify and merge it, `/idd-all #7` goes on at once; the box is not ticked |
| the same, of a run with `--review` or with a stop mode, or whose stop mode cannot be read | no report | not verified, the reason with the reset time, a person decides, `/idd-all #7` with the same flags goes on; the box is not ticked |
| `stop_before_verify` | a clean report turned up | the same as without a report |
| quota used up, set to continue | no report | what the gate says, as before |
| a new run after the reset | clean | what the gate says, as before |

##### Example: what the close stage does

| Run state | Newest report | `close-stage.py run` |
| --- | --- | --- |
| `stop_before_verify` | clean, with the cross-model seat | stops before it reads GitHub, with the reason and the reset time |
| the same, and a person's decision about a report made since | one MEDIUM finding | stops, with `--accept-report` too: no round is recorded |
| the same, after `close-stage.py gate` for the commit of that report | one MEDIUM finding | merges only with `--accept-report` |
| recorded again after the reset, by a new `/idd-all #N` | clean, with the cross-model seat | merges |

##### Example: the ways to go on

| Where | What it names, in this order |
| --- | --- |
| `Next:` of the report, and the field in `references/config-protocol.md` | `/idd-all #N`, `/idd-all rest`, `/idd-verify #N --pr P` |
| the reason of the issue in the total report of a rest run | the pull request and `/idd-all #N` |

## ADDED Requirements

### Requirement: A run that stopped before verify goes by the newest verify report

No verify of a run with `stop_before_verify` looks at its commits, so what an earlier verify found SHALL still hold. Before Phase 5 of such a run pushes anything, in a rest run too, it SHALL read the newest verify report on the issue: of whatever run and commit, by the account of the session or by another account that may write to the repository, and read as the close stage reads the report of a round.

It SHALL push nothing, and open or change no pull request, in these cases (closed list): a Blocking, In-scope fix or Needs decision row of that report is a security vulnerability, as Phase 4 judges it; the report has such rows, and whether one of them is a security vulnerability was not answered; the comments, the report, or the open pull requests of the branch cannot be read. It SHALL stop with a line that says which of these it is and, when there is a report, where it is. The commits stay in the clone. An issue without a verify report holds nothing back.

When it pushes, the text of the pull request SHALL leave it to a person, in the words used for a run with `--review`, when that report has a Needs decision or a Rejected row, and when the text of an open pull request of the branch left it to a person before.

#### Scenario: An earlier verify found a security vulnerability

- **GIVEN** a local run of #7 that ended because its verify found a security vulnerability: the report is on the issue, and the commits are only on the branch in the clone
- **WHEN** an unattended `/idd-all #7` takes that branch up again and stops before verify, because the quota is used up
- **THEN** nothing is pushed and no pull request is opened, and the line it stops with names that report

##### Example: what Phase 5 pushes

| Newest verify comment on the issue | Is one of its open rows a security vulnerability? | Phase 5 |
| --- | --- | --- |
| none, or one by an account that may not write to the repository | not asked | pushes |
| a clean report, or one with Follow-up rows only | not asked | pushes |
| a clean report, after an older one with such a row | not asked | pushes |
| a report with a Blocking, an In-scope fix or a Needs decision row | yes | pushes nothing |
| the same | no | pushes |
| the same | no answer, or another word | pushes nothing, and asks |
| a report that was edited, is hidden, has text in front of its heading or has no verdict, or the pointer to a report on a pull request | any | pushes nothing |
| a clean report, and the open pull requests of the branch, or the rights of its author, cannot be read | not asked | pushes nothing |

##### Example: who merges the pull request

| Newest verify report | Text of the open pull request | The new text says |
| --- | --- | --- |
| none, or clean | none, or that a later rest run may go on, or nothing about it | a later rest run may verify and merge it |
| a Needs decision row that is no security vulnerability | any | a person decides |
| a Rejected row | any | a person decides |
| clean | that a person decides | a person decides |
