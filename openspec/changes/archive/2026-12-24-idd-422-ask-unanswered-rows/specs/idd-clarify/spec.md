## MODIFIED Requirements

### Requirement: /idd-clarify SHALL operate in two dispatch modes (scan / update)

The `/idd-clarify` skill SHALL dispatch on presence of `--status` flag at invocation time. Without `--status` → scan mode: parse issue body for terminology / ambiguity / missing-context candidates against the terminology library; emit `### Clarity Surface` annotation block at issue body tail, and then, with a person present, ask the unanswered rows (requirement "The unanswered rows are asked where a person can answer"). With `--status action=row[,reason]` → update mode: locate the named row and mutate only its status enum field, preserving all other row content. `--status` MAY be given several times; every one SHALL be kept, and they SHALL be written in one write or not at all. A `--status` without a value SHALL be refused, not read as scan mode. Update mode SHALL ask nothing: it is the interface for scripts and other non-interactive use, a thin wrapper of `scripts/clarity-rows.py apply`.

#### Scenario: Scan mode without status flag

- **WHEN** `/idd-clarify #42` is invoked with no `--status` flag
- **THEN** the skill SHALL execute scan mode and emit a `### Clarity Surface` block to the issue body

#### Scenario: Update mode with status flag

- **WHEN** `/idd-clarify #42 --status resolved=2,user-confirmed-canonical-term` is invoked
- **THEN** the skill SHALL execute update mode, locate row 2 in the existing `### Clarity Surface` block, and change its status from previous value to `resolved` with the reason field set

#### Scenario: Several rows in one call

- **WHEN** `/idd-clarify #42 --status resolved=1,a --status dismissed=3` is invoked
- **THEN** both rows change in one write, and when one of the two cannot be applied neither is written

##### Example: every --status reaches the helper

| Arguments | `STATUS_ARGS` after Step 1 |
| --- | --- |
| `#8 --status 'resolved=1,a b' --status dismissed=3` | `--status`, `resolved=1,a b`, `--status`, `dismissed=3` |
| `#8 --status` | `--status` and an empty value: update mode, and the helper refuses it |
| `#8` | empty: scan mode |

### Requirement: Update mode SHALL preserve IC_R007 verbatim discipline

Update mode SHALL modify only the status enum field of the named rows. The skill SHALL NOT alter the Source quoted excerpt (IC_R007 verbatim preservation), Type field, Question for you field, or any other row content. Update mode SHALL NOT alter any other row beyond the named ones, nor any issue body content outside the `### Clarity Surface` blocks. The same holds for the answers written after the rows were asked.

The rows are written by `scripts/clarity-rows.py` (requirement "One helper lists the unanswered rows and writes several back at once"). This requirement names the third column by the name the skill writes since #294 (`Question for you`), and the suite `clarify-question-column` checks that column in the examples of the skill.

#### Scenario: Update mode preserves Source field

- **WHEN** `/idd-clarify #42 --status resolved=2,reason text` is invoked and row 2 has Source `"particularly important variables in MLM"`
- **THEN** after invocation, row 2 Source SHALL still be `"particularly important variables in MLM"` verbatim — only the Status field SHALL change to `resolved`

#### Scenario: Update mode does not affect other rows

- **WHEN** update mode targets row 2, and rows 1 and 3 exist in the block
- **THEN** rows 1 and 3 SHALL remain unchanged in all fields after the update completes

### Requirement: Step 4.6 mandatory auto-delegation from /idd-issue

`/idd-issue` Step 4.6 SHALL auto-delegate to `/idd-clarify $NEW_ISSUE_NUMBER --repo $GITHUB_REPO` after the issue is created and before Step 4.7 Sister Sweep, unless `--multi-finding` mode is active. This delegation SHALL be mandatory (not advisory) per #135 v4 design D2. Failure of `/idd-clarify` SHALL NOT silently bypass — when the user can write to the repository of the issue, `/idd-issue` SHALL emit a deferred placeholder row into the issue body so downstream `/idd-diagnose` Step 0.5 gate catches the gap. When the user cannot write to that repository, neither the `### Clarity Surface` block nor the placeholder is written into the body (capability `third-party-target`, requirement "The Clarity Surface stays out of an issue the user cannot write to"); `/idd-issue` then says in its output that the Clarity step did not complete.

With a person present the delegated `/idd-clarify` SHALL ask the unanswered rows at once, as a standalone scan does, and Step 4.7 SHALL start after that. The issue exists by then, so this is no confirmation of its creation. A row left for later, a question nobody answered and answers that could not be written are no failure of `/idd-clarify`: no placeholder row is added for them, and the report of `/idd-issue` lists the rows that are still unanswered.

#### Scenario: Auto-delegation succeeds

- **WHEN** `/idd-issue` creates issue #50 with a text-based source in a repository the user can write to
- **THEN** `/idd-issue` Step 4.6 SHALL invoke `/idd-clarify #50 --repo <that repository>` automatically, and the resulting `### Clarity Surface` block SHALL appear in the issue body

#### Scenario: The rows of a new issue are asked

- **WHEN** `/idd-issue` creates an issue with a person present and the delegated scan writes two `surfaced` rows
- **THEN** both are asked before Step 4.7, and a row left for later stays `surfaced` without a deferred placeholder

#### Scenario: Auto-delegation skipped in multi-finding mode

- **WHEN** `/idd-issue source.docx` triggers multi-finding mode (≥2 findings detected)
- **THEN** Step 4.6 SHALL NOT auto-delegate (per #135 v4 design D3 — cost prevention to avoid N × prompt multiplication)

##### Example: the delegation passes the repository of the issue

- **GIVEN** the Step 4.6 block of `idd-issue`
- **WHEN** its Skill call is read
- **THEN** the arguments are the new issue number followed by `--repo $GITHUB_REPO`

## ADDED Requirements

### Requirement: One helper lists the unanswered rows and writes several back at once

`scripts/clarity-rows.py` SHALL be the one program that lists the unanswered rows of an issue body and the one that writes their Status cells. The body comes on standard input; it reads and writes nothing on GitHub.

Rows SHALL be numbered from 1 over the whole body: the data rows of the first table of the first `### Clarity Surface` block, then those of every further table with a Status column, in that block and in later ones. A second scan adds a second block and the gate reads both, so a row of either has a number.

`list --issue N` SHALL take the verdict from `scripts/clarity-gate.py`. When the gate proceeds, or refuses and no row can be asked, it SHALL print what the gate printed and exit as the gate did (0 or 1). Otherwise it SHALL exit 10 and print `clarity #N: ASK=a OTHER=b` and one JSON object for each row the gate counts as unresolved and that has a Status cell: its round (at most four rows each), number, identifier, type, source, question and status. In a block whose header has no `Question for you` column (written before #294) the question is the cell of the `Suggested canonical` column. A row deferred with the registered reason does not stop the gate and SHALL NOT be listed. Exit 10 is not a pass. Text of the issue SHALL be printed without control characters.

`apply` SHALL take either `--status action=row[,reason]`, once or several times, or `--answers FILE`, a JSON list of entries with row, identifier, action (`resolved`, `dismissed` or `later`) and, except for `later`, a reason. It SHALL print the new body, in which only the Status cells of the rows that were answered differ; `later` SHALL leave its row as it is. It SHALL be all or nothing: when one entry is refused, no body is printed. It SHALL exit 2 on usage or a file of another form, 3 without a block, 4 for a row that does not exist, and 5 when the identifier is not that of the row as it now stands, so that an answer lands neither on another row nor on one that was answered in the meantime.

#### Scenario: Rows of two blocks are answered in one write

- **GIVEN** a body with two `### Clarity Surface` blocks and five unanswered rows
- **WHEN** the rows are listed and an answers file with some of them is applied
- **THEN** the rows are numbered on over both blocks, the fifth is in the second round, and one new body holds every answer

##### Example: what the helper lists

| body | exit | listed |
| --- | --- | --- |
| rows 1 to 4: `surfaced`, `resolved …`, `surfaced`, `open`; in a second block rows 5 and 6: `surfaced`, `deferred` | 10 | 1, 3, 4, 5 in round 1, and 6 in round 2 |
| all rows resolved, or no block | 0 | the output of the gate |
| only a row deferred with the registered reason | 0 | the output of the gate |
| a table without a Status column | 1 | the refusal of the gate |
| a row without a Status cell and a `surfaced` one | 10 | the second, with `OTHER=1` |
| a `surfaced` row under the older header `Type \| Source \| Suggested canonical \| Status` | 10 | the row, with the suggested word as its question |

##### Example: what the helper writes

The first body of the example above.

| entries | exit | result |
| --- | --- | --- |
| row 1 `resolved`, row 3 `later`, row 5 `dismissed`, with their identifiers | 0 | the Status cells of rows 1 and 5 change, nothing else |
| rows 1 and 3, and the question of row 3 has changed since | 5 | no body |
| rows 1 and 3, and row 1 was answered by somebody else since | 5 | no body |
| `later` for each row | 0 | the body as it was, byte for byte |
| `--status resolved=1,x --status resolved=9,x` | 4 | no body |
| an entry without an identifier, without a reason, or with the action `surfaced` | 2 | no body |

### Requirement: The unanswered rows are asked where a person can answer

After scan mode wrote its block, `/idd-clarify` SHALL run Step 6.5, whether it was invoked by the user or delegated by `/idd-issue`. When `is_unattended_for` of `scripts/lib/unattended-state.sh` holds for the folder the run works in (the `--cwd` of the call, else the current folder), when that function cannot be loaded, or when the caller passed the `UNATTENDED MODE` directive, it SHALL ask nothing and read nothing. It SHALL ask nothing either when the user cannot write to the repository, because an answer would have no place; the block of the step checks that before it reads the body. An unattended `/idd-all` SHALL pass the directive to `/idd-issue` and `/idd-diagnose`, and `/idd-issue` SHALL hand it on to the `/idd-clarify` it delegates to, which is not told the folder of the run.

Otherwise it SHALL ask every row that `scripts/clarity-rows.py list` prints, with `AskUserQuestion`: one question for each row, at most four a round, each with a choice `later`. The choices for each type are in `references/clarity-questions.md`, the one text on how the rows are asked; when no plausible answer can be named, the question SHALL say why, and the answer is typed. A question that was dismissed, that nobody answered, or that could not be asked counts as `later`. The answers of all rounds SHALL be written in one write, through `scripts/gh-egress.sh`, which is told the logins the body mentioned when it was read, and no other.

`later` SHALL leave the row unanswered: it is no new status, and the gate of `/idd-diagnose` keeps refusing. Rows left for later SHALL NOT make `/idd-clarify` fail. When the write is refused or fails, the step SHALL say so and name the file that still holds the answers.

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
