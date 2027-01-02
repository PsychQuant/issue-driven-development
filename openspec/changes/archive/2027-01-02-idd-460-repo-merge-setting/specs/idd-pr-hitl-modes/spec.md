## ADDED Requirements

### Requirement: A repository can leave every merge to a person

A repository SHALL be able to say that no run of IDD merges into its default branch or pushes to it, for instance because a merge there is a release (#460). It says so in `.claude/.idd/repo.json`, a file git tracks, with `{"auto_merge": false}`. `scripts/lib/reposettings.py` SHALL be the one reader of that file. It SHALL read the file from the default branch of `origin`, fetched at that moment, and SHALL NOT read it from the working tree, from the branch of the run, or from what an earlier fetch brought when the fetch fails. An ignore rule for the path SHALL NOT matter for reading it. A repository without the file, and a file without the field, SHALL be handled as before this requirement. A file that is not one valid JSON object, gives a field twice, holds a field this version does not know or a value that is not `true` or `false`, or is no regular file, a `.claude` or `.claude/.idd` that is there and is no folder (a symbolic link, a submodule), and an `origin` that cannot be read, SHALL count as unreadable. A run SHALL merge and push only when the answer is that it may. A further setting is a further field of the same file, with its own check and its own answer.

`close-stage.py init` SHALL print one line with the answer after it recorded the run, which is before the work starts; the answer SHALL change neither the record nor its exit code. The run then goes on as any other: it fixes what any run that can merge fixes, pushes its branch and opens its pull request, which is not a draft. `close-stage.py run` SHALL read the setting after the verify gate accepted the round and before CI runs, and once more right before the merge or the push to the default branch, and SHALL stop with the reason at either time. In a rest run the second reading SHALL come after the wait for the lock of that run. A round the verify gate does not accept, and a branch that is behind the default branch, SHALL be the reason the run gives, not the setting: a person who reads that a person merges would otherwise merge them. On the direct-commit path the commits stay in the clone. No flag SHALL set the setting aside, `--accept-report` included; `--review` stops a run whatever the setting says. The text of the pull request SHALL say that the repository leaves the merge to a person, or that its setting cannot be read, in words by which a later rest run leaves it alone. Before it writes that the setting cannot be read, the run SHALL read it once more, because those words stay when the cause is gone. A cloud session reads the setting with git alone, so it holds there too. `/idd-all-chain` merges nothing; a later version of it that merges SHALL ask the same reader.

`scripts/repo-settings.py show` SHALL print the same line for a person, and `set` SHALL write the field into the working tree, keep the other fields, refuse a file it cannot read and a path behind a symbolic link, in a submodule or in another repository, commit nothing, and say that the file counts only on the default branch of `origin` and that `git add` needs `-f` when git ignores the path.

#### Scenario: the repository says who merges

- **GIVEN** a clean run on the pull request path
- **WHEN** the default branch of `origin` has the file of the row
- **THEN** the run merges only when the row says so

##### Example: what the file on the default branch means for a merge

| `.claude/.idd/repo.json` on `origin/<default>` | Answer | The run |
| --- | --- | --- |
| not there | `merge` | merges |
| `{}` | `merge` | merges |
| `{"auto_merge": true}` | `merge` | merges |
| `{"auto_merge": false}` | `hold` | stops at verified |
| `{"auto_merge": "false"}`, `0` or `null` | `unreadable` | stops at verified |
| `{"auto-merge": false}` | `unreadable` | stops at verified |
| `{"auto_merge": false, "auto_merge": true}` | `unreadable` | stops at verified |
| a list, broken JSON or an empty file | `unreadable` | stops at verified |
| a symbolic link | `unreadable` | stops at verified |
| below a `.claude` or `.claude/.idd` that is a symbolic link or a submodule | `unreadable` | stops at verified |
| `origin` cannot be fetched | `unreadable` | stops at verified |

#### Scenario: the setting is read again

- **GIVEN** a run that could merge otherwise
- **WHEN** the setting is where the row says
- **THEN** the close stage does what the row says

##### Example: when the close stage meets the repository setting

| Where and when | Path | Result |
| --- | --- | --- |
| on the default branch before the stage begins | PR | stops before CI runs |
| on the default branch before the stage begins | direct-commit | pushes nothing |
| on the default branch, and the verify report says FAIL | PR or direct-commit | stops with the reason of the verify gate |
| put on the default branch while CI runs | PR or direct-commit | stops |
| put on the default branch after the last check of the branch | PR | stops right before the merge |
| put on the default branch while the stage waits for the lock of the rest run | PR | stops right before the merge |
| only on the branch of the run | PR | merges |

## MODIFIED Requirements

### Requirement: Clean verify leads to merge and close

After verify, `idd-all` SHALL ask the verify gate whether the latest verify round is clean. When the gate reports `clean` (for a run with a stop mode: when requirement "A configured stop mode decides when the fix loop stops and whether the run merges" allows the merge), the path is `PR`, and every merge guardrail passes, `idd-all` SHALL squash-merge the PR, fetch the remote default branch, and invoke `/idd-close #<N>` with the orchestrated directive, without asking the user first. When the path is `direct-commit`, the push-then-close behaviour of the requirement "Direct-commit path stays on current branch and skips PR" applies. `idd-all` SHALL NOT merge or close when the run carries `--review`, when it runs with `--in-chain`, when the issue type is `meeting`, or when the repository leaves merges to a person (requirement "A repository can leave every merge to a person"). Every check that guards the merge or the push SHALL run in the same process as the merge or the push, and the run's flags SHALL be read from a run-state record written when the mode is resolved, not from shell state or the model's memory. Every value in that record SHALL be given explicitly when it is written (a lost value is an error, never a default that allows merging); a missing or foreign record, or one more than 24 hours old, SHALL stop the close stage. The age is measured from the last verify round the record holds, or from the record's creation when it holds none, so that a long run is not stopped by its own length. A run without a stop mode, which has two rounds at most, SHALL also stop when its record was created more than 7 days ago. The age SHALL be checked when the close stage starts and again right before the merge or the push. What happened after the run began is read from the record's creation, whatever its age. The close stage SHALL also stop when the run was downgraded from the PR path (a missing ralph-loop), when the issue's author or the last editor of its body lacks write access to the repository, when the fetch or push URL of the clone's `origin` is not `github.com/<repo>`, and when a workflow publishes on a push to the default branch. Publishing detection is a named limit (maintainer decision after verify round 7): it reads the workflow files for a list of known publishing steps and treats a trigger it cannot read as publishing, so a release path that is not on the list (a `make` target, `rsync`, a remote action, a script at the repository root) is not detected and the merge publishes. A repository whose merges publish in such a way SHALL leave them to a person by its setting, or be run with `--review`.

#### Scenario: Clean verify on the PR path

- **GIVEN** resolved path is `PR`
- **AND** the verify gate reports `clean` and all merge guardrails pass
- **WHEN** the close stage runs
- **THEN** `idd-all` runs `gh pr merge <P> --squash` with a subject and body it composed, runs `git fetch`, invokes `/idd-close #<N>` with the orchestrated directive, and the run report starts with `Done:`

#### Scenario: Only follow-up findings remain

- **GIVEN** the latest verify round says PASS and has 0 Blocking, 0 In-scope fix, and 2 Follow-up findings
- **WHEN** the verify gate runs
- **THEN** it reports `clean`, the two follow-up issues are filed as before, and the run proceeds to merge and close

#### Scenario: Review flag keeps the run at verified

- **GIVEN** the run carries `--review`
- **AND** the verify gate reports `clean`
- **WHEN** Phase 6 runs
- **THEN** `idd-all` neither merges nor closes, and the report uses the "awaiting human acceptance" wording

#### Scenario: Chain context never merges or closes

- **GIVEN** the run carries `--in-chain`
- **WHEN** verify completes clean
- **THEN** `idd-all` neither merges nor closes, leaving the cluster PR to `/idd-all-chain`

#### Scenario: A run without a stop mode that waited for a person

- **GIVEN** a run without a stop mode whose second verify round was recorded 30 hours after the run began
- **WHEN** the close stage runs 2 hours after that round
- **THEN** it does not stop for age

##### Example: the age of a run

| Stop mode | Created | Last verify round | Result |
| --- | --- | --- | --- |
| none | 30 hours ago | 2 hours ago | not stopped for age |
| none | 30 hours ago | 26 hours ago | stopped: older than 24 hours |
| none | 30 hours ago | none recorded | stopped: older than 24 hours |
| none | 170 hours ago | 2 hours ago | stopped: older than 7 days |
| none | 2 hours ago | reaches 24 hours during the CI wait | stopped: older than 24 hours |
| `exhaustive-all` | 30 hours ago | 2 hours ago | not stopped for age |
| `exhaustive-all` | 30 hours ago | 26 hours ago | stopped: older than 24 hours |

#### Scenario: A stop-mode run is not stopped by its own length

- **GIVEN** a run with stop mode `exhaustive-all` whose run-state record was created 30 hours ago
- **AND** the record's last verify round was written 2 hours ago and the gate reports `clean`
- **WHEN** the close stage reads the record
- **THEN** the record's age is 2 hours and the close stage does not stop for age
