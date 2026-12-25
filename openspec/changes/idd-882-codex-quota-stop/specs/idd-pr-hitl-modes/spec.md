## MODIFIED Requirements

### Requirement: A run whose Codex quota is used up says so at the start and reaches the pull request

`idd-all` SHALL probe the cross-model seat once before it diagnoses or implements anything, outside a cloud session and outside a sub-run of a chain: `close-stage.py init --codex-call <codex-call>` runs the probe and writes into the run state whether the quota was used up. It SHALL tell the person when it was. A run whose run state says so SHALL NOT be merged by the close stage, and `next` SHALL answer no merge for it, also when a later verify round has the cross-model seat again; only a person's recorded decision (`--accept-report`) merges it. An unattended run SHALL then go on, unless it is set to stop before verify (requirement "A run can stop before verify when the Codex quota is used up"): it passes `--accept-no-cross-model` to `idd-verify`, so that the round runs with the other reviewers, the report says which seat is missing, and the pull request is opened; the close stage does not merge such a run. An attended run SHALL ask unless the person gave the flag. Any other answer of the probe changes nothing.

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

## ADDED Requirements

### Requirement: A run can stop before verify when the Codex quota is used up

The IDD config field `cross_model_quota` SHALL choose what an unattended `idd-all` run does when the probe at its start says that the quota of the cross-model seat is used up: `continue`, the same as no such field, or `stop-before-verify`. Any other value, and a config file that is not one JSON object, SHALL count as `stop-before-verify`, with a warning. `--accept-no-cross-model` SHALL win over the field for one run.

`close-stage.py init` SHALL take the decision once, from `--on-quota` and the probe, and SHALL write it into the run state as `stop_before_verify`: the reason, with the reset time when the answer gave one. Every later step SHALL read it there. These runs SHALL NOT get it (closed list): an attended run, a sub-run of a chain, a run whose probe was not made (a Claude Code cloud session), and one whose probe says available or cannot tell. A run with `--review` and an issue of a rest run get it as any other.

A run with `stop_before_verify` SHALL NOT call `idd-verify`, the gate or `next`. It SHALL run the local CI gate and, when that lets it go on, push the branch and open the pull request. The text of the pull request SHALL say that its commits are not verified and why, that this run will not merge it and a person decides, and how to go on from verify, and SHALL NOT tick the box of verify, whatever the gate reads. The close stage SHALL stop with the same reason before it reads anything from GitHub, unless a person's recorded decision is given (`--accept-report`). The report SHALL have the reason and the reset time under `Stopped:`, with `--review` too, and under `Next:` that `/idd-verify #N --pr P` verifies the pull request without a new diagnosis or implementation.

#### Scenario: An overnight run waits for the complete verify

- **GIVEN** an unattended run in a repository whose config has `"cross_model_quota": "stop-before-verify"`, and a quota that is used up until the next morning
- **WHEN** the implementation is done
- **THEN** no reviewer is dispatched, the pull request is open and says that nothing was verified, nothing is merged, and the report names the time of the reset and the command that verifies

##### Example: what the field and the flag give

| `cross_model_quota` | `--accept-no-cross-model` | What a used-up quota does |
| --- | --- | --- |
| no config, or no such field | no | continue |
| `"continue"` | no | continue |
| `"stop-before-verify"` | no | stop-before-verify |
| `"stop-before-verify"` | yes | continue |
| `"stop"`, `null`, or a file that is not JSON | no | stop-before-verify, with a warning |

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

##### Example: what the pull request says

| Run state | Gate | Text |
| --- | --- | --- |
| `stop_before_verify` | no report | not verified, the reason with the reset time, a person decides, how to go on; the box is not ticked |
| `stop_before_verify` | a clean report turned up | the same |
| quota used up, set to continue | no report | what the gate says, as before |
| a new run after the reset | clean | what the gate says, as before |

##### Example: what the close stage does

| Run state | Newest report | `close-stage.py run` |
| --- | --- | --- |
| `stop_before_verify` | clean, with the cross-model seat | stops before it reads GitHub, with the reason and the reset time |
| the same, and a person's decision about a report made since | one MEDIUM finding | merges only with `--accept-report` |
| recorded again after the reset, by a new `/idd-all #N` | clean, with the cross-model seat | merges |
