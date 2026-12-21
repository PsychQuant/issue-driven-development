## MODIFIED Requirements

### Requirement: Stage 3 Batch preview SHALL display full plan before any dispatch

After all per-finding decisions are made in Stage 2, the skill SHALL invoke a single AskUserQuestion presenting:

1. A table listing all N findings with their resolved actions (NEW / COMMENT / EDIT / UPDATE / SKIP / MERGED)
2. For dispatched actions, the target issue number and a short summary
3. A `[third party]` mark on every row whose quote is not the invoking user's own words (another person in a chat, a transcript or a letter), judged by the model row by row
4. Three primary options: `[Execute all]` / `[Edit row N]` / `[Cancel]`

When user selects `[Edit row N]`, the skill SHALL re-invoke Stage 2 picker for that specific finding only, and the user MAY change that row's `[third party]` mark. After re-pick, return to Stage 3 preview.

When user selects `[Cancel]`, the skill SHALL exit without dispatching any action and SHALL NOT write the JSONL log.

When user selects `[Execute all]`, the skill SHALL proceed to Stage 4. The number of rows marked `[third party]` at that moment SHALL be the `THIRD_PARTY_FINDINGS` that Stage 4.5 reads.

#### Scenario: Preview table shows all decisions

- **WHEN** Stage 3 is invoked for a 10-finding plan
- **THEN** the preview displays a numbered table with action types, targets, and summaries for all 10 rows

#### Scenario: Edit row re-invokes picker for that finding only

- **WHEN** user picks `[Edit row 4]` in preview
- **THEN** Stage 2 picker is re-invoked for finding #4 only
- **AND** other findings retain their existing routing decisions
- **AND** after re-pick, Stage 3 preview is shown again

#### Scenario: A row that quotes a third party is marked

- **WHEN** Stage 3 shows a plan whose second finding is what another person wrote in a chat
- **THEN** row 2 carries `[third party]`, and after `[Execute all]` the count Stage 4.5 reads is 1

#### Scenario: Cancel produces no side effects

- **WHEN** user picks `[Cancel]` in preview
- **THEN** the skill exits
- **AND** no GitHub API calls are made
- **AND** no JSONL file is written

### Requirement: JSONL run log SHALL be committed to git by default

The `.claude/.idd/issue-runs/<run_id>.jsonl` files SHALL be tracked in git by default. The change SHALL update repo `.gitignore` patterns to ensure these files are not silently excluded.

This decision is intentional for cross-machine continuity: a user moving between machines (e.g., laptop ↔ remote workstation) SHALL be able to replay or audit a multi-finding run from git history alone.

There is one exception, and no other SHALL be inferred from it: when `THIRD_PARTY_FINDINGS` is anything other than exactly `0` — a positive count, or a value that is not set or not a whole number — the run log SHALL stay on this machine. Stage 4.5 SHALL then decide `third-party-local` before any other decision and over every one of them (the `IDD_JSONL_GITIGNORE_GATE=false` bypass and the unattended `skip-commit` included): the run log is written locally, SHALL NOT be added to git, and inside a git work tree its path SHALL be written to `<git dir>/info/exclude`, one block per run id, with `.gitignore` left as it is. The run log's format SHALL NOT change for this, and run logs committed earlier SHALL NOT be touched.

#### Scenario: New jsonl file is staged in git

- **WHEN** Stage 4 completes, `THIRD_PARTY_FINDINGS` is `0`, and the skill writes `.claude/.idd/issue-runs/2026-05-10T17:00:00.jsonl`
- **THEN** `git status` shows the new file as untracked or staged (not gitignored)

#### Scenario: A finding quotes a third party

- **WHEN** Stage 4.5 runs with `THIRD_PARTY_FINDINGS=2` in a git work tree
- **THEN** the decision is `third-party-local`, git ignores the run log through `.git/info/exclude`, and `.gitignore` is unchanged

##### Example: the commit decision by count

| `THIRD_PARTY_FINDINGS` | Decision set before Stage 4.5's own checks | Decision | Run log |
| --- | --- | --- | --- |
| `0` | none | left to the gitignore gate | committable |
| `2` | none | `third-party-local` | ignored through `.git/info/exclude` |
| not set | none | `third-party-local` | ignored |
| `two` | none | `third-party-local` | ignored |
| `3` | `bypass-env-var` | `third-party-local` | ignored |
| `3` | `skip-commit` (unattended) | `third-party-local` | ignored |
| `1`, outside a git work tree | none | `third-party-local` | written locally, nothing else |
