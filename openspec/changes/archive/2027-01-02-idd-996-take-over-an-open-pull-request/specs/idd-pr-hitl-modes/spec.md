## MODIFIED Requirements

### Requirement: Mode resolution from pr_policy and flags

`idd-all` SHALL resolve a `(path, interaction)` tuple at Phase 0.5 from the existing `pr_policy` config field, `--pr` / `--no-pr` per-invocation flags, and the new `--in-chain` per-invocation flag introduced in v2.55.0+. The two axes MUST derive from a single source of truth — either `pr_policy` or `--in-chain` — to prevent duplicate config surfaces.

Resolution precedence (first match wins):

1. `--in-chain` flag → `(direct-commit, unattended)` — chain context tuple introduced for `/idd-all-chain` recursive invocations
2. `--pr` flag → `(PR, unattended)`; so does a number of the call that is an open pull request the run takes over (capability `idd-all-pr-takeover`), with or without the flag
3. `--no-pr` flag → `(direct-commit, attended)`; in a Claude Code cloud session (capability `cloud-session-runtime`) it does not count, the cloud rule below applies, and the notice says that it was overridden
4. Fork detected (`gh repo view --json isFork` returns true) → `(PR, unattended)` regardless of config
5. `pr_policy: always` → `(PR, unattended)`
6. `pr_policy: never` → `(direct-commit, attended)`
7. `pr_policy: ask` (explicitly set) → `AskUserQuestion`; first answer locks the tuple for the invocation. In rest mode (capability `idd-all-rest`) the question is asked once, before the run starts, and is which path the whole run takes
8. `pr_policy` absent (no config file, or field missing) → `(PR, unattended)` — v2.40.0 backward-compat default; protects existing `/loop` automation callers from interactive hang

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

- **GIVEN** no `pr_policy` config exists and the repo is not a fork
- **AND** user invokes `idd-all #42` with no `--pr` / `--no-pr` flag (the typical `/loop` automation shape)
- **WHEN** Phase 0.5 mode resolution runs
- **THEN** `idd-all` resolves `(path, interaction) = (PR, unattended)` and prints `→ Path: PR (unattended) — pr_policy absent (v2.40.0 default)` before Phase 1
- **AND** does NOT invoke `AskUserQuestion`; absent-config callers never hang waiting for interactive input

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

---
### Requirement: PR mode SHALL check for existing work before it creates a feature branch

In PR mode, `idd-all` SHALL run the existing-work check for each issue before Phase 0.5 creates the `idd/<N>-<slug>` feature branch. A blocked verdict SHALL leave the working tree and the branch list unchanged. Direct-commit mode SHALL run the same check at the same point in its flow, before it changes anything.

For a pull request that a person named (capability `idd-all-pr-takeover`) the check is made earlier, in Step 0.4: `scripts/pr-takeover.py` runs it without that pull request and its branch, and refuses the takeover when anything else is found. Phase 0.5 SHALL NOT run it again for such a run: the pull request itself would be its answer. The `blocked` answer of every other run SHALL say that `/idd-all --pr <P>` can take the pull request over.

#### Scenario: Blocked issue in PR mode

- **GIVEN** `idd-all` runs in PR mode on an issue whose verdict is `blocked`
- **WHEN** the check completes
- **THEN** no feature branch SHALL have been created
- **AND** the working tree SHALL be as it was before the run

#### Scenario: Clear issue in PR mode

- **GIVEN** an issue whose verdict is `clear`
- **WHEN** the check completes
- **THEN** Phase 0.5 SHALL proceed as before

#### Scenario: a named pull request is not other work on its issue

- **WHEN** a run takes over the pull request that a person named
- **THEN** the check has been made in Step 0.4 without that pull request, and Step 0.5.1 does not ask again

##### Example: for the pull request, and for its issue

- **GIVEN** the open pull request 34 from `batch/x`, which declares #7
- **WHEN** the blocks of `idd-all` up to Step 0.5.1 run once for `--pr 34` and once for `#7`
- **THEN** for `--pr 34` Step 0.5.1 says nothing and the run goes on, and for `#7` it prints `verdict=blocked`, as before

---
### Requirement: The close stage deletes the run's merged branch

After `close-stage.py run` merged the pull request of a run, and after the `/idd-close` call that follows it has returned (whether or not it closed the issue), `idd-all` SHALL run `close-stage.py delete-branch --cwd <clone> --repo <owner/repo> --issue <N>` without asking the user first. `idd-all` SHALL NOT run it for a run whose close stage did not merge a pull request: a run that carries `--review` or `--in-chain`, a `direct-commit` run, a `meeting` issue, or a run whose close stage stopped.

A run deletes its merged branch unless it was told to keep it. `idd-all` SHALL take `keep` from the flag `--keep-branch`, or else from the field `merged_branch` of the resolved IDD config (the first IDD config file found walking up from the clone; a config file further up, the user's own included, is not read), whose values are `delete` and `keep`: an absent field is `delete`, and any other value is `keep` with a warning that names the value. A config file that is not exactly one JSON object (an empty file, a file with only whitespace, several JSON values, a value that is not an object, text that is not JSON) is `keep` with a warning too: only no config file, or one object without the field, is `delete`. The flag takes precedence over the config. An argument that begins with `--keep` and is not exactly `--keep-branch` SHALL stop `idd-all` before Phase 1 with a message that names `--keep-branch`, so that a mistyped flag does not end in a deletion. The parsing block SHALL stop by itself, with exit status 64: it SHALL NOT rely on a function defined outside the block. `close-stage.py init` SHALL require `--merged-branch delete|keep` and SHALL write the value to the run-state record as `merged_branch`; without it, or with another value, `init` SHALL fail with a usage error and write no record.

`delete-branch` SHALL print one JSON line and SHALL act only on the result record that `close-stage.py run` wrote. It SHALL exit 3 with `"status": "skipped"` and a reason, and delete nothing, when: there is no result record; its status is not `merged`; the run-state record cannot be read, names another repository or issue, has no `merged_branch` field, or has one whose value is neither `delete` nor `keep` (the reason names that value); the result record does not carry the `run_id` of the run-state record (a record of another run, or one written by an older close stage); the path in the run-state record is not `PR`; the branch the run-state record names is the default branch, is not a plain branch name, or is a name `git check-ref-format --branch` rejects; the default branch it names is not a plain branch name or is a name `git check-ref-format --branch` rejects; or the result record does not name the pull request and the verified commit. An error `delete-branch` did not expect, raised before either branch was touched, ends the same way, with the error in the reason. When the run-state record holds `keep`, it SHALL exit 0 with `"status": "kept"` and delete nothing. It SHALL do the same, with the reason, when the run took a pull request over (capability `idd-all-pr-takeover`) and its branch is not named after the issue: other work may go on there.

Otherwise it SHALL read again the pull request the result record names, and SHALL keep both branches, giving the reason, unless the pull request is `MERGED`, is not from a fork, its head branch is the branch of the run-state record, and its head commit is the verified commit of the result record. A pull request that cannot be read counts as not passing. It SHALL keep both branches as well, and fetch nothing, when a fetch URL or a push URL of the clone's `origin` is not `github.com/<repo>`; the reason it gives SHALL NOT carry the user and password part of a URL, nor the user part of an SCP-like address (`user@host:path`). The same holds for the reason `close-stage.py run` gives when it stops on `origin`. Every check that guards a deletion SHALL run in the same process as that deletion.

The remote branch: when the remote cannot be read, the branch is kept (a branch an earlier call recorded as `deleting` or `unknown` is recorded as `unknown`, see below); when `origin` has no branch of that name, it is recorded as `absent`, and no pull request is listed. Otherwise `delete-branch` SHALL first list the open pull requests of the repository that use the branch as their head branch, and then those that use it as their base branch (a pull request from a fork whose head branch has the same name is not one of the first kind; one from a fork based on the branch is one of the second), and SHALL keep the branch, naming the pull request, when there is one, when a list cannot be read, or when a list holds as many entries as were asked for before pull requests from forks are left out (the reason says that the list stopped at that number): GitHub closes an open pull request whose head branch is deleted and changes the base of a pull request that was based on it, and restoring the branch undoes neither. When the first list names a pull request, the second is not needed. After the lists it SHALL fetch the default branch and read the workflows on it (GitHub starts a workflow for the `delete` event only from a file on the default branch), and SHALL keep the remote branch, with the reason, when one of them is declared for `delete`, when the events of one cannot be read, or when the workflows cannot be read; which of them publish is not judged. Then it SHALL read the remote branch again: with a tip other than the pull request's head commit it is kept, naming the two commits. Otherwise it SHALL run `git push --force-with-lease=refs/heads/<branch>:<head commit> origin --delete refs/heads/<branch>`, which deletes only while the tip is still that commit, and record `deleted`. When the push exits non-zero, it SHALL read the remote again and record `kept` when the branch is still there (with git's message, or with the commit the tip moved to), `deleted` when it is gone, and `unknown` with git's message when the remote cannot be read. `delete-branch` SHALL pass no other `--force` option to git. Named limit: there is no lock between listing the open pull requests and the deletion either, so a pull request opened in that interval with the branch as its head branch or its base branch is closed or moved to another base.

The local branch: when the clone has no branch of that name, it is recorded as `absent`; it is kept when the name is a symbolic ref (deleting through it would delete the branch it points to), when its tip is not the pull request's head commit, when a worktree other than the one `--cwd` names has it checked out, when a worktree of the repository is in the middle of a rebase of it (such a worktree is on no branch; git keeps the name in `rebase-merge/head-name` or `rebase-apply/head-name`; anything but a file that is known not to be there, when one of them cannot be read, counts as such a rebase), and when git cannot say whether the branch exists or what its tip is: that is not `absent`. When the clone is on that branch, `delete-branch` SHALL first check out the default branch, and SHALL keep the branch when the checkout exits non-zero; `now_on` then records where the clone is (a checkout that exits non-zero after it switched, as when a `post-checkout` hook fails, leaves the clone on the default branch). After the checkout it SHALL fetch the default branch with a refspec that names it, so that `origin/<default>` moves whatever the clone's own refspec says, SHALL fast-forward the default branch to `origin/<default>` and record in `default_updated` whether the default branch afterwards holds `origin/<default>` as just fetched: `true` when it was fast-forwarded or already held it (a local default branch ahead of `origin` holds it), `false` when the fetch or the fast-forward failed or `delete-branch` did not check out the default branch. A fast-forward that fails does not keep the branch. The checkout and the fast-forward SHALL NOT overwrite a file of the working tree that git does not track, ignored files included: git is run with `--no-overwrite-ignore`, so a checkout or a fast-forward that would overwrite such a file fails instead. It SHALL delete the branch with `git update-ref --no-deref -d refs/heads/<branch> <head commit>`, which deletes only while the tip is still that commit (and, when the name has become a symbolic ref after the checks, deletes that ref and not the branch it points to), and SHALL remove the branch's section from the clone's git config; a section that is still there afterwards is reported in `branch_cleanup` as `config_section`, with git's message. Named limit: a commit that only the reflog of the local branch holds goes with the branch. Named limit, for the merge as well as for the deletion: the check of `origin` compares the text of its URLs, so an SSH configuration that sends `github.com` to another host is not seen.

Before it deletes either branch, `delete-branch` SHALL write to the result record that it is about to delete that branch: `branch_cleanup` with that branch recorded as `deleting` and with its command in `restore`. The write passes the same checks as the final one (the record still has status `merged`, the same pull request, verified commit and `run_id`). When it cannot be written, that branch SHALL be kept with the reason.

`delete-branch` SHALL write its outcome to the result record under `branch_cleanup`: the branch, the commit, the pull request, `remote` (`deleted`, `absent`, `kept` or `unknown`) and `local` (`deleted`, `absent` or `kept`), a reason for each `kept` and `unknown`, the branch the clone is on afterwards (`now_on`: the branch name, `HEAD` when the clone is on no branch, `unknown` when that cannot be read), `default_updated`, and `restore`, the commands that bring back what was deleted, and a remote branch recorded as `unknown`. A branch that an earlier `delete-branch` call of the same run deleted (the result record already holds a `branch_cleanup` for the same branch, commit and pull request that records `deleted` for it) SHALL NOT be handled again and SHALL stay recorded as `deleted`, so that `restore` keeps the command that brings it back; a branch of that name that exists again is left as it is. A branch the record holds as `deleting` (an earlier call ended between recording it and writing its outcome), and a remote branch it holds as `unknown`, SHALL be recorded as `deleted`, with its command kept in `restore`, when it is gone; when it still exists it is handled again. Such a remote branch SHALL be recorded as `unknown`, not `kept`, when the remote cannot be read, and when the pull request or `origin` does not pass the checks above (nothing is asked of `origin` then); such a local branch is recorded as `deleted` when it is gone and `kept` otherwise. It SHALL leave every other field of the result record as it was, the `status` included, and SHALL exit 0 whenever it reached the checks of the two branches, also when a deletion failed or a branch was kept. `restore` holds, in this order, `git fetch origin refs/pull/<P>/head:refs/heads/<branch>` when the local branch was deleted, or was absent while the remote branch was deleted or is `unknown`, and `git push origin <head commit>:refs/heads/<branch>` when the remote branch was deleted or is `unknown`: the push names the commit that `branch_cleanup` records, never the local branch, which can hold commits that were never pushed. `restore` is empty when nothing was deleted. Its commands are meant for the clone `--cwd` names, which holds the head commit. When the outcome cannot be written to the result record after the branches were handled (the record changed in the meantime, or the file cannot be read back or written), the printed line SHALL carry `result_file` with the reason, and the exit code stays 0. Named limit: when the process ends after it recorded `deleting` and before it wrote the outcome, the record says `deleting` for that branch until another call; whether the branch was deleted is then not known from the record, and `restore` has its command. Named limit: restoring depends on GitHub keeping `refs/pull/<P>/head` for a merged pull request, which is observed behaviour and not a guarantee of this specification.

When `delete-branch` ran, the Phase 6 report SHALL state under `Done:` what happened to the remote branch and to the local branch, with the reason for each one that was kept, and its `Undo:` section SHALL list the `restore` commands. The report of a run that keeps its branch SHALL say so under `Done:`. When the printed line of `delete-branch` carries `result_file`, the report SHALL take the branch line and the `restore` commands from that line. When `delete-branch` ended with a usage error, or Phase 5c.4 could not read the result record, the report SHALL say that the branch was not handled, and why. A remote branch recorded as `unknown` SHALL be reported as one whose deletion could not be confirmed, with the reason. When the pull request merged, `/idd-close` stopped and `delete-branch` deleted the local branch, the `Next:` line SHALL follow `now_on` and `default_updated`: when the clone is on the default branch and `default_updated` is `true`, it says so and that `/idd-close` reads the squash commit there; otherwise it first gives the commands that check out the default branch and bring it up to `origin/<default>`, and says that a local default branch that has diverged from `origin` needs a person first. In both cases it says that the run's commits are at the pull request's head commit.

#### Scenario: Both branches are deleted after a merge

- **GIVEN** a run whose close stage merged pull request 9 from the branch `idd/7-x`
- **AND** the remote branch and the local branch are both at the pull request's head commit, and the clone is on `idd/7-x`
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** the remote branch and the local branch are gone, the clone is on the default branch, the result record still has status `merged`, and `branch_cleanup` records `deleted` for both

#### Scenario: A branch that moved is kept

- **GIVEN** a merged run whose remote branch received one more commit after the merge
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** the remote branch is kept with a reason that names the two commits, the local branch is deleted, and the exit code is 0

#### Scenario: A commit pushed right before the deletion

- **GIVEN** a merged run whose remote branch receives a commit after `delete-branch` read its tip
- **WHEN** the deletion is sent
- **THEN** GitHub refuses it, the remote branch is kept with the late commit, and the reason names the commit the tip moved to

#### Scenario: A deletion that fails leaves the merge result as it was

- **GIVEN** a merged run on a remote that refuses to delete branches
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** `branch_cleanup.remote` is `kept` with git's message, the result record still has status `merged` with its merge commit, and the exit code is 0

#### Scenario: A repository with a workflow for deleted branches

- **GIVEN** a merged run in a repository whose default branch has a workflow with `on: delete`
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** the remote branch is kept with a reason that names the workflow, and the local branch is deleted

#### Scenario: A run that keeps its branch

- **GIVEN** a run started with `--keep-branch`
- **WHEN** its close stage merged the pull request and `close-stage.py delete-branch` runs
- **THEN** it prints `"status": "kept"`, exits 0, and both branches still exist

##### Example: delete-branch by the pull request and the two tips

The run's branch is `idd/7-x`, its pull request is 9, and the result record has status `merged`. In every row the exit code is 0 and the result record keeps status `merged`.

| Pull request as GitHub reports it | Remote branch | Local branch | `remote` | `local` |
| --- | --- | --- | --- | --- |
| `MERGED`, head branch `idd/7-x`, head commit the verified commit | at the head commit | at the head commit, checked out in the clone | `deleted` | `deleted`, the clone is on the default branch |
| the same | does not exist | at the head commit | `absent` | `deleted` |
| the same | at the head commit | does not exist | `deleted` | `absent` |
| the same | one commit after the head commit | at the head commit | `kept` | `deleted` |
| the same | at the head commit | one commit after the head commit | `deleted` | `kept` |
| the same | at the head commit | checked out in a second worktree | `deleted` | `kept` |
| the same | at the head commit, and the remote refuses the deletion | at the head commit | `kept` | `deleted` |
| the same | at the head commit; `git push origin --delete` deletes it and then exits non-zero | at the head commit | `deleted`, and `restore` has the push | `deleted` |
| the same | at the head commit; `git push origin --delete` exits non-zero and the remote cannot be read afterwards | at the head commit | `unknown`, and `restore` has the push | `deleted` |
| the same | at the head commit, and a commit is pushed to it while the open pull requests are listed | at the head commit | `kept`, and the reason names the new commit | `deleted` |
| the same | at the head commit, and the clone's `origin` names another repository | at the head commit, checked out in the clone | `kept` | `kept`, the clone stays on `idd/7-x`, and git is not asked to fetch |
| the same | at the head commit, and the clone's `origin` is `https://<who>@example.test/o/r.git` or `ftp://<who>@example.test/o/r.git` with `user:SECRET` for `<who>`, or the first with `user:p@SECRET` (a password that holds an `@`), or `<who>@example.test:o/r.git` with `SECRET` for `<who>` | at the head commit | `kept`, and the reason does not hold `SECRET` | `kept` |
| the same | cannot be read | at the head commit | `kept` | `deleted` |
| the same | at the head commit | at the head commit, checked out in the clone, and the local default branch has a commit `origin` lacks while `origin`'s default branch has the squash commit (the two have diverged) | `deleted` | `deleted`, and `default_updated` is `false` |
| the same | at the head commit | at the head commit, checked out in the clone, and the local default branch holds `origin/<default>` and one commit more | `deleted` | `deleted`, and `default_updated` is `true` |
| the same | at the head commit | checked out in the clone, and a `post-checkout` hook exits 1 | `deleted` | `kept`, and `now_on` is the default branch |
| the same | at the head commit | at the head commit, checked out in the clone; after the checks and before the deletion it becomes a symbolic ref to a branch `keep` at the head commit | `deleted` | `deleted`, and `keep` still exists |
| the same | at the head commit | checked out in the clone, with a local change the checkout of the default branch would overwrite | `deleted` | `kept`, the clone stays on `idd/7-x` |
| the same | at the head commit | checked out in the clone, and the working tree has an ignored file `local.cfg` at a path the local default branch tracks | `deleted` | `kept`, the clone stays on `idd/7-x`, and `local.cfg` is unchanged |
| the same | at the head commit | checked out in the clone, and the default branch on `origin` tracks `gen/out.txt` where the working tree has an ignored file | `deleted` | `deleted`, `default_updated` is `false`, and `gen/out.txt` is unchanged |
| the same | at the head commit | a symbolic ref `idd/7-x` that points to a branch `keep` at the head commit | `deleted` | `kept`, and `keep` still exists |
| the same | at the head commit | at the head commit, and the clone is on no branch (a detached HEAD) | `deleted` | `deleted`, and `now_on` is `HEAD` |
| the same | at the head commit | at the head commit, checked out in the clone, and git cannot say which branch the clone is on after the deletion | `deleted` | `deleted`, and `now_on` is `unknown` |
| the same | at the head commit, and pull request 10 is open with `idd/7-x` as its head branch | at the head commit | `kept`, and the reason names pull request 10 | `deleted` |
| the same | at the head commit, and pull request 11 is open with `idd/7-x` as its base branch | at the head commit | `kept`, and the reason names pull request 11 | `deleted` |
| the same | at the head commit, and pull request 12, from a fork, is open with `idd/7-x` as its base branch | at the head commit | `kept`, and the reason names pull request 12 | `deleted` |
| the same | at the head commit, and pull request 10 is open with `idd/7-x` as its head branch while the pull requests based on it cannot be listed | at the head commit | `kept`, and the reason names pull request 10 | `deleted` |
| the same | at the head commit, and the list of open pull requests with `idd/7-x` as their head branch holds as many entries from forks as were asked for | at the head commit | `kept`, and the reason says that the list stopped at that number | `deleted` |
| the same | at the head commit, and the open pull requests cannot be listed | at the head commit | `kept` | `deleted` |
| the same | at the head commit, and a pull request from a fork is open whose head branch is also named `idd/7-x` | at the head commit | `deleted` | `deleted` |
| `OPEN` | at the head commit | at the head commit | `kept` | `kept` |
| `CLOSED` | at the head commit | at the head commit | `kept` | `kept` |
| `MERGED`, head branch `other` | at the head commit | at the head commit | `kept` | `kept` |
| `MERGED`, head commit another commit | at the head commit | at the head commit | `kept` | `kept` |
| `MERGED`, from a fork | at the head commit | at the head commit | `kept` | `kept` |
| cannot be read | at the head commit | at the head commit | `kept` | `kept` |

##### Example: delete-branch when something else is going on

Every row is a merged run that keeps nothing by configuration; the two columns are what `branch_cleanup` records.

| What is going on | `remote` | `local` |
| --- | --- | --- |
| a commit is pushed between the last look and the deletion | `kept` | `deleted` |
| the default branch has a workflow with `delete:` below `on:` | `kept` | `deleted` |
| … with `on: [push, delete]` | `kept` | `deleted` |
| … whose events cannot be read (`on: {delete: {}}`) | `kept` | `deleted` |
| … with `on: push` | `deleted` | `deleted` |
| another worktree is in the middle of a rebase of the branch | `deleted` | `kept` |
| the rebase folder of a worktree cannot be looked into | `deleted` | `kept` |
| git cannot read the local branch | `deleted` | `kept` |
| the branch's section of the git config cannot be removed | `deleted` | `deleted`, with `config_section` |
| the clone's refspec leaves the default branch out | `deleted` | `deleted`, `default_updated` is true |

##### Example: delete-branch with nothing to act on

In every row no branch is deleted, git is not asked to push or to check out a branch, and the clone stays on `idd/7-x`.

| State before `delete-branch` runs | `status` printed | Exit |
| --- | --- | --- |
| no result record | `skipped` | 3 |
| a result record with status `stopped` | `skipped` | 3 |
| a result record with status `pushed` | `skipped` | 3 |
| status `merged`, and the run-state record is gone | `skipped` | 3 |
| status `merged`, and the run-state record has no `merged_branch` field | `skipped` | 3 |
| status `merged`, and the run-state record holds `merged_branch` `later` | `skipped`, and the reason names `later` | 3 |
| status `merged`, and the result record has no `run_id` | `skipped` | 3 |
| status `merged`, and the result record's `run_id` is not the run-state record's | `skipped` | 3 |
| status `merged`, and the run-state record names the default branch as the run's branch | `skipped` | 3 |
| status `merged`, and the run-state record names `--upload-pack=x` as the run's branch | `skipped` | 3 |
| status `merged`, and the run-state record names `--x` as the default branch | `skipped` | 3 |
| status `merged`, and the run-state record names `main.lock` as the default branch | `skipped` | 3 |
| status `merged`, and the run-state record names `idd/7-x.lock` as the run's branch | `skipped` | 3 |
| a result record of brackets nested 100000 deep, whose loading raises an error `delete-branch` has no case for | `skipped`, and the reason names the error | 3 |
| status `merged`, and the result record has no pull request number | `skipped` | 3 |
| status `merged`, and the result record has no verified commit | `skipped` | 3 |
| status `merged`, and the run-state record names issue 8 | `skipped` | 3 |
| status `merged`, and the path in the run-state record is `direct-commit` | `skipped` | 3 |
| status `merged`, and the run-state record holds `merged_branch` `keep` | `kept` | 0 |

##### Example: init records whether the run keeps its branch

| `init` is given | Result |
| --- | --- |
| every value, with `--merged-branch delete` | exit 0, the run-state record has `merged_branch` `delete` |
| every value, with `--merged-branch keep` | exit 0, the run-state record has `merged_branch` `keep` |
| every other value, without `--merged-branch` | usage error, exit 64, no run-state record |
| every value, with `--merged-branch later` | usage error, exit 64, no run-state record |

##### Example: keep or delete by flag and config

Under bash and under zsh, Step 0.2 of `/idd-all` resolves the value it passes to `init`:

| Arguments | `merged_branch` in the config | Value |
| --- | --- | --- |
| `#5` | no config, or no such field | `delete` |
| `#5` | `"delete"` | `delete` |
| `#5` | `"keep"` | `keep` |
| `#5` | `"Keep"`, `"no"`, `false`, `0` or an object | `keep`, with a warning that names the value |
| `#5` | the config file is empty, holds only whitespace, holds two JSON objects of which the first has `"delete"`, or is not JSON | `keep`, with a warning |
| `#5 --keep-branch` | no such field | `keep` |
| `#5 --keep-branch` | `"delete"` | `keep` |
| `--keep-branch #5 --review` | no such field | `keep`, and the run carries `--review` |
| `#5 --keep-branches`, `#5 --keep-branch=yes` or `#5 --keep` | any | the block, run with no `abort` function defined before it, stops with exit status 64 and a message that names `--keep-branch` |

##### Example: restoring a deleted branch

- **GIVEN** the first row of the Example "delete-branch by the pull request and the two tips", on a remote that has `refs/pull/9/head` at the head commit
- **WHEN** the commands of `branch_cleanup.restore` are run in the clone, in order
- **THEN** the local branch `idd/7-x` and the remote branch `idd/7-x` exist again at the head commit

##### Example: restoring the remote branch after the local branch moved

- **GIVEN** the row of the Example "delete-branch by the pull request and the two tips" in which the local branch is one commit after the head commit, so that the remote branch was deleted and the local branch was kept
- **WHEN** the commands of `branch_cleanup.restore` are run in the clone, in order
- **THEN** `restore` is the one command `git push origin <head commit>:refs/heads/idd/7-x`, the remote branch `idd/7-x` exists again at the head commit, and the local branch is still at its later commit

##### Example: a second delete-branch call

`delete-branch` runs twice for the same merged run. In every row both calls exit 0.

| After the first call | Changed before the second call | The second call records |
| --- | --- | --- |
| `remote` `deleted`, `local` `deleted` | nothing | `deleted` and `deleted`, the same `restore` as the first call, and git is not asked to push |
| `remote` `kept` (the remote refused the deletion), `local` `deleted` | the remote accepts deletions | `deleted` and `deleted`, and `restore` has the fetch and the push |
| `remote` `kept` (the remote refused the deletion), `local` `deleted` | the pull request cannot be read | `kept` with the reason and `deleted`, and `restore` has the fetch |
| `remote` `deleted`, `local` `deleted` | a local branch `idd/7-x` is created again at the head commit | `deleted` and `deleted`, and the new local branch still exists |
| `remote` `deleted`, `local` `deleted` | the recorded `branch_cleanup` is changed to name another commit | `absent` and `absent` |
| `remote` `deleted`, `local` `absent` (the clone had no such branch) | a local branch `idd/7-x` is created at the head commit | `deleted` and `deleted`, and the new local branch is gone: the first call had deleted no local branch |
| `remote` `deleting` (the first call ended after recording it), and the remote branch is gone | nothing | `remote` `deleted`, and `restore` has the push |
| `local` `deleting` (the first call ended after recording it), and the local branch is still at the head commit | nothing | `local` `deleted`, and the local branch is gone |
| `remote` `unknown` (the first call's push exited non-zero and the remote could not be read), and the remote branch is gone | nothing | `remote` `deleted`, and `restore` has the push |
| `remote` `deleting` (the first call ended after recording it) | the remote cannot be read | `remote` `unknown` with the reason, and `restore` has the push |
| `remote` `deleting` (the first call ended after recording it), and the remote branch is gone | the pull request cannot be read | `remote` `unknown` with the reason, `local` `kept`, and `restore` has the push |

##### Example: the result record changes while the branches are handled

- **GIVEN** the first row of the Example "delete-branch by the pull request and the two tips"
- **AND** the result record is replaced by one with status `stopped` after the local branch was deleted and before `delete-branch` writes its outcome
- **WHEN** `close-stage.py delete-branch` runs
- **THEN** it exits 0; the printed line has status `done`, `deleted` for both branches, the two `restore` commands, and `result_file`; and the result record is the replaced one, without `branch_cleanup`
- **AND** the same holds when the record is replaced by one nested so deep that it cannot be read back

##### Example: Phase 5c.4 calls delete-branch only for a merged result

The block of Phase 5c.4 in `skills/idd-all/SKILL.md` (between the lines `# >>> delete-branch` and `# <<< delete-branch`), run under bash and under zsh with a `close-stage.py` that only records how it was called:

| Result record | Issue number | `delete-branch` is called | The block prints |
| --- | --- | --- | --- |
| status `merged` | `7` | once, with `--cwd`, `--repo` and `--issue 7` | the exit code of `delete-branch` |
| status `pushed` | `7` | not called | that the run merged no pull request, with the status |
| status `stopped` | `7` | not called | that the run merged no pull request, with the status |
| an object without `status` | `7` | not called | that the run merged no pull request |
| no file | `7` | not called | that no result record could be read |
| a file that is not JSON | `7` | not called | that no result record could be read |
| an empty file | `7` | not called | that no result record could be read |
| `{"status": "merged"}` followed by text that is not JSON | `7` | not called | that no result record could be read |
| status `merged` | `7x` | not called | that the issue number is not numeric |

##### Example: Phase 5c runs delete-branch after the close attempt

- **GIVEN** `skills/idd-all/SKILL.md`
- **WHEN** its Phase 5c and Phase 6 are read
- **THEN** the block that runs `close-stage.py" delete-branch` comes after the block that runs `close-stage.py" confirm-close`; the text states that it runs when the result status is `merged`, whether or not the close finished; Step 0.7 passes `--merged-branch` to `init`; and the Phase 6 report template has a `Done:` line and an `Undo:` line for the branch

---
### Requirement: The branch holds the default branch before a verify round

Before each verify round of a PR-path run, `idd-all` SHALL run `scripts/catch-up.sh`. When the branch of the issue is behind origin's default branch, the helper SHALL merge the commit it just fetched for that branch (not the remote-tracking branch, which a narrower refspec leaves old) with a merge commit whose subject ends with `(#N)`; it SHALL NOT rewrite a commit. After a merge `idd-all` SHALL run the CI gate on the new head before the round, and SHALL repair a failure first. A `--in-chain` run and a direct-commit run SHALL NOT do this.

The helper SHALL leave the branch as it was, say why in one line, and exit 0 when the merge conflicts, when tracked files have uncommitted changes, when a file that is not tracked stands where the default branch tracks one or needs a folder for one, when the branch is not one of the run (requirement "The branch name of an issue is made and judged in one place"), or when git could not fetch or merge. The round SHALL go on then. Only a failed merge that could not be taken back SHALL stop the run (exit 4).

With `--keep-conflict yes`, which `idd-all` gives only for a pull request it took over (capability `idd-all-pr-takeover`), a merge that conflicts SHALL stay half made instead: the helper says `conflict-kept`, names the files and exits 0, and the conflict is resolved or taken back before the round.

#### Scenario: another pull request landed during the run

- **WHEN** a pull request is merged on GitHub between the implementation of #7 and its verify round
- **THEN** the round reviews a tree that holds both, and the close stage does not stop because the branch is behind

##### Example: the branch before a verify round

| origin's default branch | the working tree | word | the branch |
| --- | --- | --- | --- |
| nothing new | clean | `current` | as it was |
| a new file | clean | `merged` | holds both |
| a new file | an untracked file elsewhere | `merged` | holds both |
| changes the file the issue changed | clean | `conflict` | as it was |
| a new file | a tracked file is changed | `skipped` | as it was |
| a new file | an ignored file at that path | `skipped` | as it was, and so is the file |
| a new file `conf/y` | an ignored file `conf` | `skipped` | as it was, and so is the file |
| a new file, and the refspec of the clone leaves the branch out | clean | `merged` | holds both |
| cannot be fetched | clean | `skipped` | as it was |

---
### Requirement: The branch setup starts over from the branch of the same issue

When the folder of a PR-path run is clean and on `idd/<N>` or `idd/<N>-…` of the issue the run is for, the branch setup SHALL return to the default branch by itself, without writing over a file git ignores, and go on; the branch SHALL keep its commits. So it SHALL on the branch of a pull request the run takes over (capability `idd-all-pr-takeover`), whatever that is called. On any other branch than the default one it SHALL stop, as before.

#### Scenario: the same issue is run again in its clone

- **WHEN** an earlier run of #19 stopped and left the folder on `idd/19-weekly-sync` with a commit, and `/idd-all #19` runs there again
- **THEN** the run goes on with that branch and its commit, and does not stop

##### Example: the folder is on a branch already

| the folder is on | after the branch setup |
| --- | --- |
| `idd/19-weekly-sync`, with a commit, for `/idd-all #19` | on `idd/19-weekly-sync`, with the commit |
| `idd/190-other`, for `/idd-all #19` | stopped, on `idd/190-other` |

---
### Requirement: The branch name of an issue is made and judged in one place

The branch name of an issue SHALL be made by `scripts/lib/branchname.py` from the number and the title, and by nothing else: `idd/<N>-<slug>`, where the slug is the title in lower case with every run of characters other than ASCII letters and digits turned into one `-`, at most 40 characters, without a `-` at either end; and `idd/<N>`, without a `-`, when nothing of the title is left. The branch setup of `idd-all`, `idd-implement`, the branch naming of `references/pr-flow.md`, and the slugs of `idd-all-chain` and `idd-worktree.sh` SHALL use it. A blank title is one that was lost on the way, since GitHub has no issue without a title: no name SHALL be made from it, and the caller SHALL stop before a branch is made. `idd-worktree.sh` works without a title too (gh is not available, for example) and then uses the bare form; a blank title is no title there, and a blank `--slug` stops it (capability `idd-worktree-isolation`).

The same module SHALL say whether a name is a branch of issue `N` that may be pushed: `idd/<N>`, or `idd/<N>-` followed by ASCII letters, digits, `.`, `_` and `-`, without `..` and not ending in `.` or `.lock`. `close-stage.py` asks it (capability `idd-all-rest`). Every step that looks for the branch of an issue by its name SHALL read `idd/<N>` as well as `idd/<N>-…`.

A run can have a branch without such a name: that of a pull request it took over (capability `idd-all-pr-takeover`). Only the run state says so, and `close-stage.py own-branch --cwd <clone> --issue <N> --branch <B>` SHALL be the one that answers: yes (exit 0) for a name of the issue, and for the branch the run state of the issue records as taken over, whose pull request it then prints; no (exit 1) for every other branch, and for the default branch the run state names, whatever else holds. Without a run state, or with one that cannot be read, the names alone decide. `keep-commits.sh`, `publish-gate.sh`, `catch-up.sh` and Phase 5 of `idd-all` SHALL ask it about a branch that has no name of the issue, and SHALL go on refusing one that is not the run's, in the words they had.

Before this requirement a title without a slug gave the branch `idd/<N>-`. The program SHALL NOT make that name any more, and the name SHALL still count as a branch of the issue, so that a run that is on it reaches its push without a branch or a run state being renamed.

`idd-all`, when the existing-work check named no branch, and `idd-implement` run directly SHALL ask `branchname.py pick` which branch the run works on, so that both judge alike. For a title with a slug it is the name made from it, and git is not asked. For a title without one, `pick` SHALL first ask origin for its default branch, `idd/<N>` and `idd/<N>-` and fetch those that are there; a branch has commits of its own when it, in the clone or on origin, has a commit that origin's default branch does not have; and the answer has only these three forms:

- `idd/<N>-` has none: `idd/<N>`.
- `idd/<N>-` has some, and `idd/<N>` does not exist or has none: `idd/<N>-`.
- Both have some: none. `pick` SHALL exit 3, name both, and change no branch; which one is gone on with is for a person to say. The same exit is given when git or origin does not answer.

`idd-all` SHALL then go on as for any name that is taken (`scripts/take-branch.sh`). `idd-implement` SHALL make no branch of a name that is taken, in the clone or, for a title without a slug, on origin: it stops there and asks. It SHALL read the default branch itself, in the block that makes the branch, and stop when it cannot. When a new branch is made beside a taken `idd/<N>-`, its name SHALL be `idd/<N>-2`, `idd/<N>-3`, ….

#### Scenario: a title in Chinese gives a branch that can be pushed

- **WHEN** an unattended PR-mode `/idd-all #19` starts on an issue whose title has no ASCII letter or digit
- **THEN** the run works on the branch `idd/19`, and no branch `idd/19-` is made

##### Example: the branch name of a title

| title of #19 | branch |
| --- | --- |
| `修正匯出時的錯誤` | `idd/19` |
| `修正 PDF 匯出` | `idd/19-pdf` |
| `--- !! ---` | `idd/19` |
| `ＡＢＣ１２３` (full-width) | `idd/19` |
| `Café 錯誤` | `idd/19-caf` |
| `bug: type meeting issue idd-all idd-plan never runs` (the 40th character is a separator) | `idd/19-bug-type-meeting-issue-idd-all-idd-plan` |
| blank: it was not read | none; the step stops and makes no branch |

#### Scenario: a run that began under the old name goes on

- **GIVEN** a clone with a local branch `idd/19-` that an earlier version made, with a commit that was not pushed
- **WHEN** `/idd-all #19` runs there again
- **THEN** the run goes on with that branch and its commit

##### Example: the branch of an earlier version

The title of #19 is `修正匯出時的錯誤`.

| in the clone | the run works on |
| --- | --- |
| `idd/19-` with a commit, named by the existing-work check | `idd/19-`, with the commit |
| the same, and the answer of the check was lost | `idd/19-`, with the commit |
| the same, and the folder is on that branch | `idd/19-`, with the commit |
| `idd/19-` without a commit of its own | `idd/19`, from origin's default branch |
| nothing; `idd/19-` with a commit of #19 that never landed is on origin | `idd/19-`, with the commit |
| `idd/19-` with a commit, here or only on origin, and an `idd/19` without one (`idd-worktree.sh` made it) | `idd/19-`, with the commit |
| `idd/19-`, whose commit landed on origin's default branch after the clone last fetched | `idd/19`, from origin's default branch as it is now |
| nothing; `idd/19-` was deleted on origin, and the clone still has its tracking ref | `idd/19`, from origin's default branch |
| `idd/19-` and `idd/19`, each with a commit of its own | none: the run stops, names both, and both stay as they are |
| the same, and the existing-work check named `idd/19` | `idd/19`, with the commit |

#### Scenario: which branch is a run's

- **WHEN** a script that pushes or merges on the branch of a run is given a branch that has no name of the issue
- **THEN** it goes on only when the run state of that issue records the branch as the one of a pull request it took over

##### Example: with and without the record of a takeover

| the run state of #7 | `idd/7`, `idd/7-x` | `batch/x` | `batch/y`, `idd/70-x`, `main` |
| --- | --- | --- | --- |
| none, or one that cannot be read | yes | no | no |
| a run on `batch/x` that took nothing over | yes | no | no |
| a run that took pull request 34 over from `batch/x` | yes | yes, and 34 is printed | no |
| the same, asked for #8 | no | no | no |
| `batch/x` is the default branch in it | yes | no | no |

- **GIVEN** the run state of the row
- **WHEN** `keep-commits.sh --check yes`, `publish-gate.sh`, `catch-up.sh` and Phase 5 are given `batch/x`
- **THEN** they go on where the table says yes, and otherwise refuse it with the message they had
