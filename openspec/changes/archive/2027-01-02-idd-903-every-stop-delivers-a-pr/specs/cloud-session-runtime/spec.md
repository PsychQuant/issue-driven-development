## MODIFIED Requirements

### Requirement: A cloud run ends at verified

In a cloud session `/idd-all #N` SHALL behave as if `--review` was given: it pushes its branch, opens the pull request, stops at verified and says that it never merges or closes there. `close-stage.py init` SHALL record every cloud run with review on, whatever `--review` says. `close-stage.py run`, `confirm-close`, `delete-branch` and `push` SHALL exit 3 in a cloud session with the reason, before they read GitHub or write anything, and `settle-merge` SHALL do so when a result is there that may record a merge.

A cloud run that ends in any way before Phase 5 pushed SHALL keep its commits with one shared step, `scripts/keep-commits.sh`: it pushes the branch of the issue and opens no pull request itself. `scripts/deliver.py stop` calls it and then opens the draft pull request with the receipt (capability `idd-run-receipt`, #903); when that fails, the commits are on origin all the same. The step SHALL also run once when implement is done and before verify, with `--security unverified`, so that the commits outlive a container that is recycled meanwhile; a refusal there is printed and does not stop verify. It SHALL find that nothing has to be kept only when origin itself says that it has the branch at its present commit, or that the commit is in its default branch; a tracking ref is no proof, and when origin does not answer it pushes. This holds for an abort in Phase 2 or 3, a stop in Phase 4, a CI gate that did not pass in Phase 4.5, the meeting unwind with its manifest commit, and a stop of Phase 5 before its push. A run whose branch setup made no branch, because the issue was a meeting then, has no commits: the step SHALL say so, push nothing and exit 0, whatever branch is checked out or named, because that branch is the user's. When a finding it stops on is a security finding, or the step is not told whether one is, it SHALL NOT push and SHALL say that the commits exist only in the container: they may hold a secret. Before it pushes, it SHALL also pass the checks of requirement "A cloud push sends only the branch, to the repository, after every commit it adds was read"; a doubt there SHALL be withheld as a security finding is. After a security finding or such a doubt it SHALL record in the git configuration of the clone that the branch is withheld, and while that record is there it and Phase 5's own push SHALL refuse every push of the branch, whatever its history is by then. Only two things clear the record: the gate of the close stage answers `settled` for the present commit (clean, not degraded, nothing for a person to settle), or the person says that the commits may be published. Because a cloud verify is degraded, in a cloud session only the person clears it. Outside a cloud session the step does nothing and prints nothing.

In a cloud session the answer 3 of the local CI gate (no command configured) SHALL be treated like 10 (remote), attended or not: the run pushes and opens its pull request, the remote CI decides, and the report says so. A new container never holds the untracked file that names the command.

#### Scenario: the review flag was lost

- **WHEN** `close-stage.py init --review no` runs in a cloud session
- **THEN** the run state has review on, and stderr says so

##### Example: a cloud run is recorded with review and cannot merge

| `close-stage.py` in a cloud session | result |
| --- | --- |
| `init --review no` | exit 0; the run state has `review: true` |
| `run` | exit 3, `stopped`; no result is written |
| `confirm-close` | exit 3, `not_confirmed` |
| `delete-branch` | exit 3, `skipped` |
| `push` | exit 3 |
| `settle-merge`, no result there | exit 0, `none` |
| `settle-merge`, a result that records a merge | exit 3, `unsettled` |

- **GIVEN** a cloud session
- **WHEN** the command of the row runs
- **THEN** it ends as the row says, with the reason when it exits 3, and GitHub was not asked

##### Example: a cloud run ends with an open pull request at verified

- **GIVEN** an attended cloud session, `pr_policy: never`, issue #7 with a Simple diagnosis, and a `gh` that refuses GraphQL
- **WHEN** the bash blocks of `idd-all` run in their order from Step 0.2 to Phase 6, each in a shell of its own, with a commit in Phase 3 and a clean Claude-only report in Phase 4
- **THEN** the branch is on origin, one pull request from it onto the default branch is open and says that the run never merges or closes and that verify was Claude-only, the issue is open, the default branch did not move, and no call was refused

##### Example: a fresh container without a CI command still ends with a pull request

- **GIVEN** an unattended cloud session in a clone without `.claude/.idd/local.json`
- **WHEN** the bash blocks of `idd-all` run in their order, with a commit in Phase 3 and a clean report in Phase 4
- **THEN** Phase 4.5 says that no command is configured and that the remote CI decides, the commit is on origin, and one pull request is open

##### Example: every early stop of a cloud run keeps its commits

| the run ends | branch on origin, cloud | branch on origin, local |
| --- | --- | --- |
| implement is done, verify not started | yes | no |
| Phase 4, the issue became a meeting | yes | no |
| Phase 4.5, the command fails or the gate cannot run | yes | yes: both get a draft pull request |
| Phase 5, the issue became a meeting or its comments cannot be read | yes | no |
| the meeting unwind, with its manifest commit | yes | no |
| a security finding, or the step was not told | no; the line says where the commits are | no |
| the run made no branch, and the user has `idd/7-x` checked out | no; the line says that the run made no branch | no |

- **GIVEN** a branch `idd/7-x` with a commit that was not pushed
- **WHEN** the run ends as the row says
- **THEN** the branch is on origin or not as the row says, and the block opens no pull request except where the row names one

##### Example: a withheld branch stays withheld until a complete clean verify or the person clears it

| after the branch was withheld for a security finding | result |
| --- | --- |
| an early stop that says `no` or `unverified`, also after the commit was amended | not pushed |
| Phase 5 without a new report, with a clean but degraded one, or with a complete one of an older commit | not pushed, no pull request |
| Phase 5 with a complete clean report of the present commit | pushed, one pull request; the record is gone |
| the step, told that the person approved | pushed |

- **GIVEN** the state of the row in a cloud session
- **WHEN** the step or Phase 5 runs
- **THEN** it ends as the row says
