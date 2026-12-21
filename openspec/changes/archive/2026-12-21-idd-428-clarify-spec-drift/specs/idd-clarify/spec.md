## MODIFIED Requirements

### Requirement: Step 4.8.A SHALL detect unattended mode and write deferred rows with registry-cited reason

In scan mode, Step 4.8.A SHALL execute before Step 5a and decide whether the invocation is unattended with `is_unattended` of `scripts/lib/unattended-state.sh`, the one detector of `references/unattended-contract.md`: the `IDD_ALL_UNATTENDED` environment variable first, then the state file an unattended `/idd-all` run writes, with the freshness check that function carries. Standard input that is not a terminal SHALL NOT count as unattended: the Bash tool of the harness never has one (#222), so a run decided by it would always be unattended. When detected as unattended, Step 5a SHALL write each detected row with `status=deferred` and `reason` field set to the literal `unattended-auto-Step-4.6-deferred` cited from `plugins/issue-driven-dev/rules/append-vs-modify.md` § Reason pattern registry, instead of writing `surfaced`. The unattended variant SHALL use the 5-column table schema (Type / Source / Question for you / Status / Reason).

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

### Requirement: Update mode SHALL preserve IC_R007 verbatim discipline

Update mode SHALL modify only the status enum field of the named row. The skill SHALL NOT alter the Source quoted excerpt (IC_R007 verbatim preservation), Type field, Question for you field, or any other row content. Update mode SHALL NOT alter any other row in the `### Clarity Surface` block beyond the named row. Update mode SHALL NOT alter any issue body content outside the `### Clarity Surface` block.

No executable check: update mode is carried out by the model that follows SKILL.md; this requirement names the third column by the name the skill writes since #294 (`Question for you`), and the suite `clarify-question-column` checks that column in the examples of the skill.

#### Scenario: Update mode preserves Source field

- **WHEN** `/idd-clarify #42 --status resolved=2,reason text` is invoked and row 2 has Source `"particularly important variables in MLM"`
- **THEN** after invocation, row 2 Source SHALL still be `"particularly important variables in MLM"` verbatim — only the Status field SHALL change to `resolved`

#### Scenario: Update mode does not affect other rows

- **WHEN** update mode targets row 2, and rows 1 and 3 exist in the block
- **THEN** rows 1 and 3 SHALL remain unchanged in all fields after the update completes
