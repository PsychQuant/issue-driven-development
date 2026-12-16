## MODIFIED Requirements

### Requirement: Evidence kinds SHALL be a closed list and SHALL NOT include content similarity

The helper SHALL report only these kinds of evidence, and no other. A PR or branch SHALL NOT be reported because its content resembles the issue; it SHALL be reported only when it references the issue in one of the ways below.

- **E1**: an open PR whose body has a line, outside a fenced code block, that starts with `Refs`, `Closes`, `Fixes` or `Resolves` (any letter case, optionally followed by a colon) and contains `#N`, where the PR was created no earlier than the issue.
- **E2**: an open PR whose body contains `#N`, which is not E1, and which was created no earlier than the issue.
- **E3**: a merged PR that satisfies E1 for an issue that is still OPEN.
- **E4**: a remote branch named `idd/N` or `idd/N-*` that is not a stale merged leftover; or a branch of that name that exists only in the clone, is no stale merged leftover and has a commit that is not on the default branch. The second form carries `"local": true` and is what a run leaves that stopped before its push.
- **E6**: a commit that is not on the default branch and whose message contains `Refs #N`, on a branch that is not a stale merged leftover.

`#N` SHALL match only when the character before `#` is not one of `A-Za-z0-9_/-` and the character after the digits is not a digit, so that `codex-pro#7`, `owner/repo#7` and `#70` do not match `#7`.

#### Scenario: A PR that only mentions the issue

- **GIVEN** an open PR whose body lists `#265` under "Recorded, not changed" and has no line starting with `Refs`, `Closes`, `Fixes` or `Resolves` that contains `#265`
- **WHEN** the helper is called for 265
- **THEN** the PR SHALL be reported as E2
- **AND** the verdict SHALL NOT be `blocked` because of it

#### Scenario: A PR that declares the issue

- **GIVEN** an open PR created after issue 258 whose body has the line `Refs #258`
- **WHEN** the helper is called for 258
- **THEN** the PR SHALL be reported as E1

#### Scenario: A declaration inside a fenced code block

- **GIVEN** an open PR whose only `Closes #42` appears inside a fenced code block
- **WHEN** the helper is called for 42
- **THEN** it SHALL NOT be reported as E1

#### Scenario: A cross-repository reference

- **GIVEN** an open PR whose body has the line `Refs codex-pro#7`
- **WHEN** the helper is called for 7
- **THEN** the PR SHALL NOT be reported

#### Scenario: A PR older than the issue

- **GIVEN** a PR whose body has `Refs #50` but whose creation time is earlier than issue 50's
- **WHEN** the helper is called for 50
- **THEN** the PR SHALL NOT be reported as E1 or as E2

#### Scenario: A branch with another prefix

- **GIVEN** a remote branch `codex/119-124-install-contract` whose commits carry no `Refs #124`
- **WHEN** the helper is called for 124
- **THEN** the branch SHALL NOT be reported

##### Example: a branch that was never pushed is resumed

| branch in the clone, not on origin | verdict for its issue |
| --- | --- |
| `idd/701-stopped`, with a commit | `resume`, one E4 with `"local": true` |
| `idd/702-empty`, at the tip of the default branch | `clear` |
| `idd/703-done`, at the head commit of a merged PR | `clear` |

- **GIVEN** the branch of the row
- **WHEN** the helper is called for its issue
- **THEN** it answers as the row says; after the first is pushed it is reported once, as the remote branch

---
### Requirement: The helper can skip the branch lookup

`check-existing-work.sh` SHALL accept `--skip-branches` before the repository argument. With it, the helper SHALL NOT run `git fetch` or list remote-tracking or local branches in `--cwd`, SHALL treat the clone as having no branches, SHALL NOT look up the default branch (it asks neither GitHub nor `refs/remotes/origin/HEAD`, a remote-tracking ref; with no branches to compare it is not needed, so no default-branch error is added), SHALL NOT add a `git fetch failed` error, and SHALL add a top-level `notes` list that says the branch lookup was skipped. The PR lookups on the repository argument SHALL run as without the flag, and their failures and limits SHALL be reported as before. Without the flag the helper's output SHALL be as before, without a `notes` field.

`idd-close` Step 1.5 SHALL pass `--skip-branches` only when `spec-change.py archive-ref` prints `local` for its working directory (requirement "A repository without a remote can opt into its local default branch" of `spec-on-every-issue`), and SHALL then print that the branch lookup was skipped and that the open PRs were checked on the issue's repository. The open-PR gate itself is unchanged.

#### Scenario: idd-close in a repository opted into its local branch

- **GIVEN** the working directory of `/idd-close` is a repository without a remote, opted into its local branch
- **WHEN** Step 1.5 runs
- **THEN** it calls the helper with `--skip-branches`, prints that the branch lookup was skipped, and still refuses to close while an open PR on the issue's repository references the issue

##### Example: the branch lookup can be skipped

| Clone | Flag | `git fetch` run | `errors` | `notes` | An open PR declaring the issue |
| --- | --- | --- | --- | --- | --- |
| has an `origin` that cannot be fetched | none | yes | has `git fetch failed` | absent | reported as E1 |
| has no remote | `--skip-branches` | no | no `git fetch failed` | says the branch lookup was skipped | reported as E1 |
| has no remote, the open PR list fails | `--skip-branches` | no | has the PR list failure | says the branch lookup was skipped | verdict `unknown` |
| has an `origin` and its `origin/HEAD`; `gh repo view` fails | `--skip-branches` | no | no default-branch error | says the branch lookup was skipped | none open; `origin/HEAD` is not read |
