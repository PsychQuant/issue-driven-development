## MODIFIED Requirements

### Requirement: JSONL run log SHALL be committed to git by default

The `.claude/.idd/issue-runs/<run_id>.jsonl` files SHALL be tracked in git by default. The change SHALL update repo `.gitignore` patterns to ensure these files are not silently excluded.

This decision is intentional for cross-machine continuity: a user moving between machines (e.g., laptop ↔ remote workstation) SHALL be able to replay or audit a multi-finding run from git history alone.

There is one exception, and no other SHALL be inferred from it: when `THIRD_PARTY_FINDINGS` is anything other than exactly `0` — a positive count, or a value that is not set or not a whole number — the run log SHALL stay on this machine. Stage 4.5 SHALL then decide `third-party-local` before any other decision and over every one of them (the `IDD_JSONL_GITIGNORE_GATE=false` bypass and the unattended `skip-commit` included): the run log is written locally, SHALL NOT be added to git, and inside a git work tree its path SHALL be written to the `info/exclude` file git reads (`git rev-parse --git-path info/exclude`: in a linked worktree the common git dir's, not the worktree's own), one block per run id, with `.gitignore` left as it is. After that `git check-ignore` SHALL report the path as ignored; when it does not (a `.gitignore` rule re-includes the file, or the exclude file could not be written), Stage 4.5 SHALL stop before the run log is written. The run log's format SHALL NOT change for this, and run logs committed earlier SHALL NOT be touched.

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
| `1`, in a linked worktree | none | `third-party-local` | ignored through the common git dir's `info/exclude`; `git add -A` does not stage it |
| `1`, `.gitignore` holds `!*.jsonl` | none | none: Stage 4.5 stops | not written |
| `1`, `.gitignore` holds the #55 carve-out (`!.claude/.idd/issue-runs`) | none | `third-party-local` | ignored (the carve-out re-includes the directory, not the file) |
