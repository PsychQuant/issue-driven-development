## MODIFIED Requirements

### Requirement: Step 4.8.A SHALL detect unattended mode and write deferred rows with registry-cited reason

In scan mode, Step 4.8.A SHALL execute before Step 5a and decide whether the invocation is unattended with `is_unattended` of `scripts/lib/unattended-state.sh`, the one detector of `references/unattended-contract.md`: the `IDD_ALL_UNATTENDED` environment variable first, then the state file an unattended `/idd-all` run writes, with the freshness check that function carries. Standard input that is not a terminal SHALL NOT count as unattended: the Bash tool of the harness never has one (#222), so a run decided by it would always be unattended. When detected as unattended, Step 5a SHALL write each detected row with `status=deferred` and `reason` field set to the literal `unattended-auto-Step-4.6-deferred` cited from `plugins/issue-driven-dev/rules/append-vs-modify.md` § Reason pattern registry, instead of writing `surfaced`. When a run of `idd-all` that has a question list called the skill (its arguments hold the `UNATTENDED MODE` directive and `run-questions.py active` exits 0) the marker SHALL NOT count as unattended here: the rows are written `surfaced` and asked as questions of the run (requirement "The unanswered rows are asked where a person can answer", #918). The unattended variant SHALL use the 5-column table schema (Type / Source / Question for you / Status / Reason).

#### Scenario: Unattended detection via env var

- **WHEN** `IDD_ALL_UNATTENDED=1 /idd-clarify #42` is invoked
- **THEN** Step 4.8.A SHALL set `IS_UNATTENDED=true` and Step 5a SHALL emit detected rows with `status=deferred` + `reason=unattended-auto-Step-4.6-deferred`

#### Scenario: Unattended detection via the state file of an unattended run

- **WHEN** `/idd-clarify #42` is invoked without `IDD_ALL_UNATTENDED`, in a repository where an unattended `/idd-all` run wrote its state file
- **THEN** Step 4.8.A SHALL set `IS_UNATTENDED=true` and behave the same as the env var case

#### Scenario: Standard input without a terminal is attended

- **WHEN** `/idd-clarify #42 < /dev/null` is invoked with `IDD_ALL_UNATTENDED` unset and no state file of an unattended run
- **THEN** Step 4.8.A SHALL set `IS_UNATTENDED=false` and Step 5a SHALL emit rows with `status=surfaced` using the 4-column schema (no Reason column)

##### Example: how Step 4.8.A decides

| `IDD_ALL_UNATTENDED` | state file of an unattended run | standard input | `IS_UNATTENDED` |
| --- | --- | --- | --- |
| `1` | none | not a terminal | `true` |
| unset | none | not a terminal | `false` |
| unset | written by `mark_unattended` | not a terminal | `true` |
| unset | cleared again by `clear_unattended` | not a terminal | `false` |

### Requirement: The unanswered rows are asked where a person can answer

After scan mode wrote its block, `/idd-clarify` SHALL run Step 6.5, whether it was invoked by the user or delegated by `/idd-issue`. When a run of `idd-all` with a question list called the skill (the directive is there and the list is open), the rows SHALL be asked as the last paragraph of this requirement says, whatever the marker says. Otherwise, when `is_unattended_for` of `scripts/lib/unattended-state.sh` holds for the folder the run works in (the `--cwd` of the call, else the current folder), when that function cannot be loaded, or when the caller passed the `UNATTENDED MODE` directive, it SHALL ask nothing and read nothing. It SHALL ask nothing either when the user cannot write to the repository, because an answer would have no place; the block of the step checks that before it reads the body. `/idd-all` SHALL pass the directive to `/idd-issue` and `/idd-diagnose`, and `/idd-issue` SHALL hand it on to the `/idd-clarify` it delegates to, which is not told the folder of the run.

Otherwise it SHALL ask every row that `scripts/clarity-rows.py list` prints, with `AskUserQuestion`: one question for each row, at most four a round, each with a choice `later`. The choices for each type are in `references/clarity-questions.md`, the one text on how the rows are asked; when no plausible answer can be named, the question SHALL say why, and the answer is typed. A question that was dismissed, that nobody answered, or that could not be asked counts as `later`. The answers of all rounds SHALL be written in one write, through `scripts/gh-egress.sh`, which is told the logins the body mentioned when it was read, and no other.

`later` SHALL leave the row unanswered: it is no new status, and the gate of `/idd-diagnose` keeps refusing. Rows left for later SHALL NOT make `/idd-clarify` fail. When the write is refused or fails, the step SHALL say so and name the file that still holds the answers.

In a run of `idd-all` each row SHALL be printed as a question of the run (capability `run-questions`, `--site clarity-row`), with what the run assumes when nobody answers. An answer SHALL be written as above. A row that nobody answered in time SHALL be written through `scripts/clarity-rows.py` with the action `defer`: its Status becomes `deferred` and its Reason the registered literal `unattended-auto-Step-4.6-deferred`, and the table gets a Reason column when it has none. The gate of `/idd-diagnose` then lets the run go on with a warning, and the close stage does not merge while the row stands. Only a run writes `defer`; a person's choice never does.

#### Scenario: A row nobody answered in a run

- **GIVEN** a run of `/idd-all` and an issue with a `surfaced` row in a table without a Reason column
- **WHEN** the run printed the question and nobody answered in time
- **THEN** the row reads `deferred` with the registered reason, the table has the Reason column, the run goes on, and the issue is not merged by itself

##### Example: what is written

| The row and its table | After `defer` |
| --- | --- |
| a table without a Reason column | the column is added, and only this row has a value in it |
| several rows of two tables | each table gets the column once |
| a table with the column, a row with too few cells | the cell is added and filled |
| an answer `defer` with a reason of its own | refused (2), nothing written |

#### Scenario: The rows of a scan are asked

- **GIVEN** a scan that wrote two `surfaced` rows, with a person present
- **WHEN** Step 6.5 runs
- **THEN** both are asked in one round, and the answers are written to the issue at once

##### Example: after a scan

Both blocks of Step 6.5 run as written, with stand-ins for `gh` and `gh-egress.sh`.

| situation | exit | written |
| --- | --- | --- |
| a person is present, two unanswered rows | 10, both listed | not yet |
| `IDD_ALL_UNATTENDED=1` | 0, nothing read or listed | no |
| the marker of an unattended run is in the clone, the session elsewhere | 0, nothing read or listed | no |
| no write access | 0, the body is not read, nothing listed | no |
| the detector cannot be loaded | 0, nothing listed | no |
| the first `later`, the second `resolved` | 0 | the second |
| both `later` | 0 | no |
| both answered, the write is refused | 1, names the answers file | no |
| both answered, the body has an `@login` of its own | 0 | both |

#### Scenario: An unattended run hands its signal on

- **WHEN** an unattended `/idd-all` calls `/idd-issue` or `/idd-diagnose`, or an `/idd-issue` that got the directive delegates to `/idd-clarify`
- **THEN** the arguments of the call end with the `UNATTENDED MODE` line

##### Example: the calls that carry the directive

| text | says that the line is added |
| --- | --- |
| `idd-all` Phase 1 | yes, when unattended |
| `idd-all` Phase 2 | yes, when unattended |
| `idd-issue` Step 4.6 | yes, when its caller passed it |
