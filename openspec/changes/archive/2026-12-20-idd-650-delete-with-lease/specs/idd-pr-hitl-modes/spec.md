## MODIFIED Requirements

### Requirement: The close stage deletes the run's merged branch

After `close-stage.py run` merged the pull request of a run, and after the `/idd-close` call that follows it has returned (whether or not it closed the issue), `idd-all` SHALL run `close-stage.py delete-branch --cwd <clone> --repo <owner/repo> --issue <N>` without asking the user first. `idd-all` SHALL NOT run it for a run whose close stage did not merge a pull request: a run that carries `--review` or `--in-chain`, a `direct-commit` run, a `meeting` issue, or a run whose close stage stopped.

A run deletes its merged branch unless it was told to keep it. `idd-all` SHALL take `keep` from the flag `--keep-branch`, or else from the field `merged_branch` of the resolved IDD config (the first IDD config file found walking up from the clone; a config file further up, the user's own included, is not read), whose values are `delete` and `keep`: an absent field is `delete`, and any other value is `keep` with a warning that names the value. A config file that is not exactly one JSON object (an empty file, a file with only whitespace, several JSON values, a value that is not an object, text that is not JSON) is `keep` with a warning too: only no config file, or one object without the field, is `delete`. The flag takes precedence over the config. An argument that begins with `--keep` and is not exactly `--keep-branch` SHALL stop `idd-all` before Phase 1 with a message that names `--keep-branch`, so that a mistyped flag does not end in a deletion. The parsing block SHALL stop by itself, with exit status 64: it SHALL NOT rely on a function defined outside the block. `close-stage.py init` SHALL require `--merged-branch delete|keep` and SHALL write the value to the run-state record as `merged_branch`; without it, or with another value, `init` SHALL fail with a usage error and write no record.

`delete-branch` SHALL print one JSON line and SHALL act only on the result record that `close-stage.py run` wrote. It SHALL exit 3 with `"status": "skipped"` and a reason, and delete nothing, when: there is no result record; its status is not `merged`; the run-state record cannot be read, names another repository or issue, has no `merged_branch` field, or has one whose value is neither `delete` nor `keep` (the reason names that value); the result record does not carry the `run_id` of the run-state record (a record of another run, or one written by an older close stage); the path in the run-state record is not `PR`; the branch the run-state record names is the default branch, is not a plain branch name, or is a name `git check-ref-format --branch` rejects; the default branch it names is not a plain branch name or is a name `git check-ref-format --branch` rejects; or the result record does not name the pull request and the verified commit. An error `delete-branch` did not expect, raised before either branch was touched, ends the same way, with the error in the reason. When the run-state record holds `keep`, it SHALL exit 0 with `"status": "kept"` and delete nothing.

Otherwise it SHALL read again the pull request the result record names, and SHALL keep both branches, giving the reason, unless the pull request is `MERGED`, is not from a fork, its head branch is the branch of the run-state record, and its head commit is the verified commit of the result record. A pull request that cannot be read counts as not passing. It SHALL keep both branches as well, and fetch nothing, when a fetch URL or a push URL of the clone's `origin` is not `github.com/<repo>`; the reason it gives SHALL NOT carry the user and password part of a URL, nor the user part of an SCP-like address (`user@host:path`). The same holds for the reason `close-stage.py run` gives when it stops on `origin`. Every check that guards a deletion SHALL run in the same process as that deletion.

The remote branch: when the remote cannot be read, the branch is kept (a branch an earlier call recorded as `deleting` or `unknown` is recorded as `unknown`, see below); when `origin` has no branch of that name, it is recorded as `absent`, and no pull request is listed. Otherwise `delete-branch` SHALL first list the open pull requests of the repository that use the branch as their head branch, and then those that use it as their base branch (a pull request from a fork whose head branch has the same name is not one of the first kind; one from a fork based on the branch is one of the second), and SHALL keep the branch, naming the pull request, when there is one, when a list cannot be read, or when a list holds as many entries as were asked for before pull requests from forks are left out (the reason says that the list stopped at that number): GitHub closes an open pull request whose head branch is deleted and changes the base of a pull request that was based on it, and restoring the branch undoes neither. When the first list names a pull request, the second is not needed. After the lists it SHALL read the remote branch again: with a tip other than the pull request's head commit it is kept, naming the two commits. Otherwise it SHALL run `git push --force-with-lease=refs/heads/<branch>:<head commit> origin --delete refs/heads/<branch>`, which deletes only while the tip is still that commit, and record `deleted`. When the push exits non-zero, it SHALL read the remote again and record `kept` when the branch is still there (with git's message, or with the commit the tip moved to), `deleted` when it is gone, and `unknown` with git's message when the remote cannot be read. `delete-branch` SHALL pass no other `--force` option to git. Named limit: there is no lock between listing the open pull requests and the deletion either, so a pull request opened in that interval with the branch as its head branch or its base branch is closed or moved to another base. Named limit: a workflow of the repository that runs when a branch is deleted runs, as it does when a person deletes the branch.

The local branch: when the clone has no branch of that name, it is recorded as `absent`; it is kept when the name is a symbolic ref (deleting through it would delete the branch it points to), when its tip is not the pull request's head commit, and when a worktree other than the one `--cwd` names has it checked out. When the clone is on that branch, `delete-branch` SHALL first check out the default branch, and SHALL keep the branch when the checkout exits non-zero; `now_on` then records where the clone is (a checkout that exits non-zero after it switched, as when a `post-checkout` hook fails, leaves the clone on the default branch). After the checkout it SHALL fast-forward the default branch to `origin/<default>` and record in `default_updated` whether the default branch afterwards holds `origin/<default>` as just fetched: `true` when it was fast-forwarded or already held it (a local default branch ahead of `origin` holds it), `false` when the fetch or the fast-forward failed or `delete-branch` did not check out the default branch. A fast-forward that fails does not keep the branch. The checkout and the fast-forward SHALL NOT overwrite a file of the working tree that git does not track, ignored files included: git is run with `--no-overwrite-ignore`, so a checkout or a fast-forward that would overwrite such a file fails instead. It SHALL delete the branch with `git update-ref --no-deref -d refs/heads/<branch> <head commit>`, which deletes only while the tip is still that commit (and, when the name has become a symbolic ref after the checks, deletes that ref and not the branch it points to), and SHALL remove the branch's section from the clone's git config.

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
| the same | at the head commit, and the clone's `origin` is `https://user:SECRET@example.test/o/r.git` or `ftp://user:SECRET@example.test/o/r.git`, or `https://user:p@SECRET@example.test/o/r.git` (a password that holds an `@`), or `SECRET@example.test:o/r.git` | at the head commit | `kept`, and the reason does not hold `SECRET` | `kept` |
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

### Requirement: idd-all states which outward actions it runs without asking

`skills/idd-all/SKILL.md` SHALL carry a section headed `## 權限` that lists, as two closed tables, the outward actions `idd-all` itself starts: the actions it runs and then reports with an `Undo:` line, and the actions it asks a person about first. The basis SHALL be Foresay's `reversible` property: the state can be restored, no cost is unrecoverable, and nothing has been observed by another party. An outward action of `idd-all` that is on neither table SHALL be asked about first; no action SHALL be added to the first table because it resembles one that is there. An action a sub-skill starts follows that sub-skill. Where the rules of the person running `idd-all` are stricter than the section, those rules apply.

`idd-all` SHALL open the pull request of its run, and SHALL refresh the body of a pull request the same run opened earlier, without asking only when `close-stage.py pr-check` prints `"status": "open"`. The check reads the title and the body the run is about to send and the default branch as the local clone has it, and SHALL answer `ask` with a reason when any of these holds: the title is empty; the title or the body mentions an account (an `@` followed by a letter or digit and not preceded by a letter or digit, or an `@` written as a character reference; this is wider than what GitHub notifies on, and the extra cases only ask); the title or the body has a close keyword next to an issue reference; a `CODEOWNERS` file exists on the default branch at `.github/CODEOWNERS`, `CODEOWNERS` or `docs/CODEOWNERS` (opening the pull request would request a review from a person); or the default branch cannot be fetched or read. The check fetches the default branch before it looks for `CODEOWNERS`, so a file added during the run counts. The pull request is opened in the repository the run pushed its branch to, from the run's branch to the default branch, with no reviewer and no assignee. The privacy self-review of the title and the body stays with the model and is not part of this check. When the check answers `ask`, an attended run SHALL ask the person and an unattended run SHALL NOT open the pull request and SHALL NOT change one that is already open: the branch stays pushed and the run report names the reason. A push of the run's branch that fails SHALL stop the phase before any pull request is opened.

#### Scenario: A repository with a CODEOWNERS file

- **GIVEN** an unattended PR-mode run whose verify is clean
- **AND** the default branch has `.github/CODEOWNERS`
- **WHEN** the run reaches the step that opens the pull request
- **THEN** `pr-check` prints `"status": "ask"` naming the file, no pull request is opened, the branch stays pushed, and the run report names the reason

##### Example: pr-check by title, body and default branch

| Title and body | Default branch | `status` | Exit |
| --- | --- | --- | --- |
| `Refs #7`, no mention | no `CODEOWNERS` at any of the three paths | `open` | 0 |
| `Refs #7`, no mention | `.github/CODEOWNERS` exists | `ask` | 3 |
| `Refs #7`, no mention | `docs/CODEOWNERS` exists | `ask` | 3 |
| body has `thanks @someone` | no `CODEOWNERS` | `ask` | 3 |
| body has `mail t@example.test` and `` `pkg@1.2` `` | no `CODEOWNERS` | `open` | 0 |
| title has `fix #7` | no `CODEOWNERS` | `ask` | 3 |
| `Refs #7`, no mention | the default branch cannot be fetched | `ask` | 3 |
| `Refs #7`, no mention | `.github/CODEOWNERS` was pushed to the remote after the clone last fetched | `ask` | 3 |
| body has `_@someone_`, `-@someone`, `.@someone` or `(@someone)` | no `CODEOWNERS` | `ask` | 3 |
| body has `&#64;someone`, `&#x40;someone` or `&commat;someone` | no `CODEOWNERS` | `ask` | 3 |
| an empty title | no `CODEOWNERS` | `ask` | 3 |
| a title file that does not exist | any | usage error | 64 |

##### Example: which actions idd-all runs and reports, and which it asks about

| Action started by `idd-all` | Table | Undo, or why it cannot be undone |
| --- | --- | --- |
| create an issue, comment, edit its own issue body, set a label, push the baseline tag | runs and reports | edit or delete the record |
| push the run's branch (not the default branch, no `--force`) | runs and reports | delete the remote branch |
| open the run's pull request, or refresh the body of the one it opened, when `pr-check` prints `open` | runs and reports | `gh pr close <N>`; GitHub keeps the earlier body in the edit history |
| squash-merge, push on the default branch, `/idd-close`, when `close-stage.py run` passes every guardrail | runs and reports | `git revert`, `gh issue reopen` |
| delete the run's branch, remote and local, after the close stage merged its pull request, when `close-stage.py delete-branch` finds the pull request merged and the tip of each branch it deletes equal to the pull request's head commit, and, for the remote branch, no other open pull request that uses it | runs and reports | `git fetch origin refs/pull/<P>/head:refs/heads/<branch>`, then `git push origin <head commit>:refs/heads/<branch>` |
| open or change a pull request for which `pr-check` prints `ask` | asks first | a notification cannot be recalled |
| open a pull request in a repository other than the one `origin` names | asks first; `idd-all` has no step that does it | the other party has already seen it |
| any egress whose text did not pass the privacy self-review | asks first | published text cannot be recalled |
| delete any other branch (its pull request is open or was closed without a merge, its tip is not the pull request's head commit, another open pull request uses it, or it is not the run's branch), or push with `--force` (one use of `--force-with-lease` is not on this row: its value is the verified head commit and the action is the deletion of the run's merged branch, which the lease makes stricter) | asks first | the commits on it can be nowhere else, and a pull request that GitHub closed or moved to another base stays that way |
| publish: `gh release`, a marketplace sync, a tag other than the baseline tag | asks first | it has reached users |
| merge and close in a run that carries `--review` | a person does it | the flag means a person looks first |
