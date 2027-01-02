## MODIFIED Requirements

### Requirement: Mode resolution from pr_policy and flags

`idd-all` SHALL resolve a `(path, interaction)` tuple at Phase 0.5 from the existing `pr_policy` config field, `--pr` / `--no-pr` per-invocation flags, and the new `--in-chain` per-invocation flag introduced in v2.55.0+. The two axes MUST derive from a single source of truth — either `pr_policy` or `--in-chain` — to prevent duplicate config surfaces.

Resolution precedence (first match wins):

1. `--in-chain` flag → `(direct-commit, unattended)` — chain context tuple introduced for `/idd-all-chain` recursive invocations
2. `--pr` flag → `(PR, unattended)`
3. `--no-pr` flag → `(direct-commit, attended)`; in a Claude Code cloud session (capability `cloud-session-runtime`) it does not count, the cloud rule below applies, and the notice says that it was overridden
4. Fork detected (`gh repo view --json isFork` returns true) → `(PR, unattended)` regardless of config
5. `pr_policy: always` → `(PR, unattended)`
6. `pr_policy: never` → `(direct-commit, attended)`
7. `pr_policy: ask` (explicitly set) → `AskUserQuestion`; first answer locks the tuple for the invocation. In rest mode (capability `idd-all-rest`) the question is asked once, before the run starts, and is which path the whole run takes
8. `pr_policy` absent, and GitHub does not show that the user may write to the repository (someone else's clone, #192) → `(direct-commit, attended)`, because nothing shows that a branch could be pushed. This is so when the login of the user is known and is not the owner, and the permission of the user is none of `WRITE`, `MAINTAIN` and `ADMIN`. A permission that cannot be read counts as none, a known limit: why it could not be read is not known, and the user may be able to write, yet the notice says `no push access` as for `READ`. An HTTP error of `gh api user` counts as a login that is not the owner (capability `third-party-target`). Only this default gives way: every step above comes first
9. `pr_policy` absent otherwise (no config file, or field missing) → `(PR, unattended)` — v2.40.0 backward-compat default; protects existing `/loop` automation callers from interactive hang

When GitHub does not say whether the repository is a fork, step 4 applies, with a warning.

A Claude Code cloud session is looked at between steps 3 and 4: it resolves to `(PR, attended)` when a person attends it and to `(PR, unattended)` otherwise, whatever the repository and `pr_policy` say, because a commit that was not pushed is lost with the container. The run then stops at verified as with `--review`.

The resolved tuple MUST be printed as a one-line notice before any state-mutating action, e.g. `→ Path: direct-commit (attended) — pr_policy=never` or `→ Path: direct-commit (unattended) — flag=--in-chain`.

In a Claude Code cloud session `--in-chain` MUST be refused, because its commits are not pushed.

The `--in-chain` flag MUST NOT be combined with `--pr` or `--no-pr` in the same invocation. Combining them MUST cause `idd-all` to abort with a conflict error before Phase 0.3 universal pre-flight gates run.

When tuple is `(direct-commit, unattended)` resolved from `--in-chain`, `idd-all` Phase 0.5 MUST skip PR-mode branch creation (no `git checkout -b idd/<N>-<slug>`) and remain on the current branch (assumed to be a cluster branch managed by the calling `/idd-all-chain` shell). Phase 5.5 PR creation MUST be skipped entirely (the cluster PR is opened by `/idd-all-chain` Phase 3 after the chain queue completes).

#### Scenario: explicit --no-pr flag

- **WHEN** user invokes `idd-all #42 --no-pr`
- **THEN** `idd-all` resolves `(path, interaction) = (direct-commit, attended)`
- **AND** prints `→ Path: direct-commit (attended) — flag=--no-pr` before Phase 1

#### Scenario: pr_policy=never config

- **GIVEN** `.claude/issue-driven-dev.local.json` contains `"pr_policy": "never"`
- **WHEN** user invokes `idd-all #42` with no `--pr` / `--no-pr` flag
- **THEN** `idd-all` resolves `(path, interaction) = (direct-commit, attended)`

#### Scenario: fork forces PR path

- **GIVEN** the target repo is a fork (`gh repo view --json isFork` returns true)
- **AND** config sets `pr_policy: never`
- **WHEN** user invokes `idd-all #42`
- **THEN** `idd-all` resolves `(path, interaction) = (PR, unattended)` and prints a one-line override notice citing fork detection

#### Scenario: backward-compatible default (explicit --pr)

- **GIVEN** no `pr_policy` config exists and the repo is not a fork
- **WHEN** user invokes `idd-all #42 --pr`
- **THEN** `idd-all` resolves `(path, interaction) = (PR, unattended)` — identical to v2.40.0 behavior

#### Scenario: backward-compatible default (no flag, no config)

- **GIVEN** no `pr_policy` config exists, and GitHub says that the repo is not a fork and that the user may write to it
- **AND** user invokes `idd-all #42` with no `--pr` / `--no-pr` flag (the typical `/loop` automation shape)
- **WHEN** Phase 0.5 mode resolution runs
- **THEN** `idd-all` resolves `(path, interaction) = (PR, unattended)` and prints `→ Path: PR (unattended) — pr_policy absent (v2.40.0 default)` before Phase 1
- **AND** does NOT invoke `AskUserQuestion`; absent-config callers never hang waiting for interactive input

#### Scenario: someone else's clone and no pr_policy

- **GIVEN** no `pr_policy` config exists, the login of the user is known, and GitHub says that the repo is not a fork and that the user can only read it
- **WHEN** user invokes `idd-all #42` with no `--pr` / `--no-pr` flag
- **THEN** `idd-all` resolves `(path, interaction) = (direct-commit, attended)` and prints `→ Path: direct-commit (attended) — third-party clone, no push access (#192)` before Phase 1

##### Example: only an absent pr_policy gives way

The login is `me`, outside a Claude Code cloud session.

| repository | permission | flag | `pr_policy` | result |
| --- | --- | --- | --- | --- |
| `them/up` | `READ` | none | absent | `(direct-commit, attended)`, third-party clone |
| `org/x` | cannot be read | none | absent | `(direct-commit, attended)`, third-party clone |
| `them/up` | empty | none | absent | `(direct-commit, attended)`, third-party clone |
| `me/own` | `ADMIN` | none | absent | `(PR, unattended)`, the default |
| `org/x` | `WRITE` or `MAINTAIN` | none | absent | `(PR, unattended)`, the default |
| `them/up`, no connection for the login | `READ` | none | absent | `(PR, unattended)`, the default |
| `them/up`, an HTTP error for the login | `READ` | none | absent | `(direct-commit, attended)`, third-party clone |
| `me/own`, an HTTP error for the login | `ADMIN` | none | absent | `(PR, unattended)`, the default |
| `them/up` | `READ` | none | `always` | `(PR, unattended)` |
| `them/up` | `READ` | none | `never` | `(direct-commit, attended)` |
| `them/up` | `READ` | `--pr` | absent | `(PR, unattended)` |
| `them/up` | `READ` | `--no-pr` | absent | `(direct-commit, attended)` |
| a fork of `them/up` | `READ` | none | absent | `(PR, unattended)`, fork detected |
| `them/up`, `gh repo view` fails | cannot be read | none | absent | `(PR, unattended)`, taken for a fork, with the warning |

- **GIVEN** the repository, permission, flag and config of the row
- **WHEN** the resolution block of Step 0.5 runs, in bash and in `zsh -f`
- **THEN** it ends with the result of the row

#### Scenario: explicit ask requires user choice

- **GIVEN** `.claude/issue-driven-dev.local.json` contains `"pr_policy": "ask"` (explicitly set, not omitted)
- **AND** user invokes `idd-all #42` with no `--pr` / `--no-pr` flag
- **AND** the repo is not a fork
- **WHEN** Phase 0.5 mode resolution runs
- **THEN** `idd-all` invokes the `AskUserQuestion` Claude tool with two options (PR vs direct-commit)
- **AND** the first answer locks the tuple for the invocation

#### Scenario: in-chain flag resolves to chain-context tuple

- **GIVEN** user has a cluster branch `idd/chain-28-foo` checked out (e.g. from `/idd-all-chain` Phase 0)
- **WHEN** the chain shell invokes `idd-all #34 --in-chain`
- **THEN** `idd-all` resolves `(path, interaction) = (direct-commit, unattended)`
- **AND** prints `→ Path: direct-commit (unattended) — flag=--in-chain` before Phase 1
- **AND** Phase 0.5 PR-mode branch creation is skipped; the invocation remains on `idd/chain-28-foo`
- **AND** sub-skills receive an `UNATTENDED MODE` directive suppressing `AskUserQuestion`
- **AND** Phase 5.5 PR creation is skipped (the cluster PR is opened later by `/idd-all-chain`)

#### Scenario: in-chain flag conflicts with --pr or --no-pr

- **GIVEN** any combination such as `idd-all #34 --in-chain --pr` or `idd-all #34 --in-chain --no-pr`
- **WHEN** Phase 0.2 argument parsing runs
- **THEN** `idd-all` aborts with a conflict error message naming both flags and instructing the user to pick exactly one
- **AND** does NOT proceed to Phase 0.3 universal pre-flight gates

##### Example: the skill asks once in rest mode for the whole run

- **GIVEN** `skills/idd-all/SKILL.md`
- **WHEN** the preflight step of its rest section and its Step 0.5 are read
- **THEN** the preflight step says that `pr_policy: ask` is asked once there, that the question is whether the whole run takes the PR path or direct-commit; and Step 0.5 says that in rest mode the path is not resolved again for each issue

##### Example: how a cloud session resolves the mode

| `CLAUDE_CODE_REMOTE` | attended signal | flag | `pr_policy` | result |
| --- | --- | --- | --- | --- |
| `true` | `1` | none | `never` | `(PR, attended)` |
| `true` | unset | none | `never` | `(PR, unattended)` |
| `true` | `1` | none | `always` | `(PR, attended)` |
| `true` | `1` | `--no-pr` | `always` | `(PR, attended)`, and the notice says that `--no-pr` was overridden |
| `true` | `1` | `--pr` | `never` | `(PR, unattended)` |
| `true` | `1` | `--in-chain` | `never` | stops |
| unset | unset | `--no-pr` | `always` | `(direct-commit, attended)` |
| unset | unset | `--in-chain` | `always` | `(direct-commit, unattended)` |

- **GIVEN** the environment, flag and config of the row
- **WHEN** the resolution block of Step 0.5 runs
- **THEN** it ends with the result of the row
