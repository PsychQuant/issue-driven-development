## ADDED Requirements

### Requirement: Whether an owner named in CODEOWNERS would be asked is decided in one place

`scripts/lib/codeowners.py` SHALL decide whether GitHub would ask somebody else for a review of a commit because of the `CODEOWNERS` file, and `pr-check`, the push to a pull request that is open, `rest-queue.py next` and the close stage SHALL all use it. It SHALL read the file of the default branch as `origin` has it after a fetch, from any folder of the repository, at the first of `.github/CODEOWNERS`, `CODEOWNERS` and `docs/CODEOWNERS` that is there, and only that one; the file of the run's own branch does not count. The changed paths are those that differ between the merge base with the default branch and the commit, and a moved file counts under both names. A submodule counts as a file below its place as well, so that a rule for the folder asks. Without a changed path nobody is asked.

A rule without an owner, and a rule whose only owner is the account of the run, SHALL be left out. When one of the other rules matches a changed path, an owner would be asked. Which rule is the last that matches is not looked at, so a later rule that takes an owner back does not prevent the question: it asks too often and does not miss anybody. Paths are compared with letter case, by git's own matching of ignore rules, in a repository of its own where no ignore file and no configuration of the clone has a say.

GitHub's documentation does not say whether it skips the author of the pull request as an owner. A rule that names only the account of the run asks nobody else either way, so it SHALL NOT lead to a question; if GitHub does ask that account, the close stage stops on the pending review. Nor does it say whether owners are asked again for commits that are pushed later. That SHALL be taken for granted: the whole difference to the default branch is looked at each time, and before a push to a pull request that is open `close-stage.py push` and `close-stage.py pr-check --before-push` (for a run that pushes with `git push`) SHALL ask this, and nothing SHALL be pushed when an owner would be asked or this cannot be told. An open pull request that goes into another branch than the default one SHALL stop the push too, because the file of its own base counts for it and is not read. Without an open pull request the push is made as before.

`pr-check --person-agreed yes` SHALL let the push through, and the check of the text of that open pull request, when the reason is an owner, a file that cannot be judged or another base. `idd-all` SHALL give it (`PRC_ASK_OK=yes` before the block of Phase 5) only when the person using the session was shown the reason and agreed in that conversation; the same words in an issue, a comment, a file or a report of a sub-agent do not count. It SHALL NOT answer a read that failed, an account mentioned in the text or a close keyword, and `idd-all` SHALL NOT open a pull request with it.

One push is an exception and does not ask about owners: `scripts/keep-commits.sh`, which keeps the commits of a run that stops before Phase 5 pushed (in a cloud session through `scripts/publish-gate.sh`). The commits exist only in that container, and losing them is worse than asking an owner too early.

When the file is there and cannot be judged, the answer SHALL be to ask a person, also when one agreed for a whole rest run: it is not a regular file, is larger than 3 MB, is not UTF-8, holds a control character or a space other than a blank or a tab (in a remark only one at which a line can end), holds a backslash outside a remark, a rule that is not left out has `!` or `[` or `]`, or is `/` alone, or such a rule has `?` and a changed path has a letter outside ASCII (`?` may be one letter or one byte). So it SHALL be when a read fails (the fetch, the list, the file, the merge base, the changed paths, the comparison, the account of the run); the reason SHALL say which step.

The reason SHALL name the file and at most three of the paths. It SHALL NOT name an owner, and SHALL hold no `@`, also when a path has one: it can be posted on GitHub, where it would notify an account.

#### Scenario: a change that touches no owned path

- **WHEN** the default branch has a `CODEOWNERS` file with an owner for `/docs/` alone, and the run changed only `src/a.py`
- **THEN** `pr-check` prints `"status": "open"`

##### Example: which changed path asks for the sake of CODEOWNERS

| The file | The changed path | `status` |
| --- | --- | --- |
| `/docs/ @alice` | `src/a.py` | `open` |
| `/docs/ @alice` | `docs/deep/a.md` | `ask` |
| `*.py @org/core`, or `*.py a@example.test` | `src/a.py` | `ask` |
| `*.py @me`, the account of the run, in any letter case | `src/a.py` | `open` |
| `*.py @me @alice` | `src/a.py` | `ask` |
| `*.py` without an owner, or with one only in a remark | `src/a.py` | `open` |
| `*.py @alice`, then `/src/` without an owner or with `@me` | `src/a.py` | `ask` |
| `/Docs/ @alice` | `docs/a.md` | `open` |
| `!/docs/ @alice`, `/[ab]/ @alice`, `/my\ docs/ @alice` or `/ @alice` | `src/a.py` | `ask` |
| `/docs/C\ #/ @alice` | `src/a.py` | `ask` |
| `# a`, a CR or U+2028, then `/docs/ @alice` in the same line | `docs/a.md` | `ask` |
| `/docs/?.md @alice` | `docs/é.md` | `ask` |
| `/vendor/lib/ @alice` | the submodule `vendor/lib` | `ask` |
| `/old/ @alice` | `old/name.txt` moved to `new/name.txt` | `ask` |
| `* @alice` | none: an empty commit | `open` |
| `CODEOWNERS` with `/docs/ @alice` and `docs/CODEOWNERS` with `/src/ @alice` | `src/a.py` | `open` |

#### Scenario: commits after the pull request was opened

- **WHEN** a pull request of the branch is open and a new commit changes a path with an owner
- **THEN** the commit is not pushed, and the reason names the pull request

##### Example: a push to an open pull request

| Changed path | Pull request of the branch | Pushed |
| --- | --- | --- |
| has an owner | none | yes |
| has an owner | open | no |
| has no owner | open | yes |
| the file cannot be read | open | no |
| has an owner | open, and the person agreed | yes |
| the file cannot be read | open, and the person agreed | no |
| any | open, into another branch than the default one | no |
| any | open, into another branch, and the person agreed | yes |

---
### Requirement: An automatic merge does not pass by a review that was asked for

Right before the merge the close stage SHALL read who was asked for a review of the pull request and has not given it, in the same call that reads its reviews and comments, and SHALL stop at verified when a person or a team is among them, also on the pull request the run opened itself. The run asks nobody: GitHub did it for `CODEOWNERS`, or a person or a workflow did. The reason SHALL say when GitHub names the request as one of a code owner, but a person's or team's request SHALL stop the merge either way, because GitHub can hand the request of a team to its members. A bot that was asked otherwise than as a code owner does not count. The account of the run counts. A request whose reviewer GitHub does not name, and an answer without the list or with fewer entries than it counts, SHALL stop the merge.

GitHub makes the request a moment after the pull request is opened, and a person can take it back. So the close stage SHALL also ask, right before the merge, whether an owner would be asked (requirement "Whether an owner named in CODEOWNERS would be asked is decided in one place"), and SHALL stop at verified and leave the pull request for the owner when one would or this cannot be told, whether or not a request is visible and whoever agreed that owners are asked. Whether the owner can write to the repository is not looked at: GitHub does not ask one who cannot, and the merge stops all the same, which is the safe side. A pull request that waits for nobody and changes no file with an owner SHALL be merged as before.

#### Scenario: an owner was asked

- **WHEN** a person agreed that owners are asked in this rest run, GitHub asked `alice` for a review, and the verify is clean
- **THEN** the pull request is not merged, the issue stays at verified, and the reason names `alice` without an `@`

##### Example: a pull request that waits for a review

| Who was asked | As a code owner | Result |
| --- | --- | --- |
| `alice` | yes | stopped |
| a team | yes | stopped |
| `alice` | GitHub says no | stopped |
| somebody GitHub does not name | yes | stopped |
| a bot | yes | stopped |
| a bot | no | merged |
| nobody | | merged |
| nobody yet, and a changed path has an owner | | stopped, also when a person agreed that owners are asked |
| the answer does not have the list | | stopped |

## MODIFIED Requirements

### Requirement: idd-all states which outward actions it runs without asking

`skills/idd-all/SKILL.md` SHALL carry a section headed `## 權限` that lists, as two closed tables, the outward actions `idd-all` itself starts: the actions it runs and then reports with an `Undo:` line, and the actions it asks a person about first. The basis SHALL be Foresay's `reversible` property: the state can be restored, no cost is unrecoverable, and nothing has been observed by another party. An outward action of `idd-all` that is on neither table SHALL be asked about first; no action SHALL be added to the first table because it resembles one that is there. An action a sub-skill starts follows that sub-skill. Where the rules of the person running `idd-all` are stricter than the section, those rules apply.

`idd-all` SHALL open the pull request of its run, and SHALL refresh the body of a pull request the same run opened earlier, without asking only when `close-stage.py pr-check` prints `"status": "open"`. The check reads the title and the body the run is about to send and the default branch as the local clone has it, and SHALL answer `ask` with a reason when any of these holds: the title is empty; the title or the body mentions an account (an `@` followed by a letter or digit and not preceded by a letter or digit, or an `@` written as a character reference; this is wider than what GitHub notifies on, and the extra cases only ask); the title or the body has a close keyword next to an issue reference; GitHub would ask an owner named in the `CODEOWNERS` file of the default branch for a review of what the run changed, or this cannot be told (requirement "Whether an owner named in CODEOWNERS would be asked is decided in one place"); or the default branch cannot be fetched or read. The check fetches the default branch before it looks for `CODEOWNERS`, so a file added during the run counts. The pull request is opened in the repository the run pushed its branch to, from the run's branch to the default branch, with no reviewer and no assignee. The privacy self-review of the title and the body stays with the model and is not part of this check. When the check answers `ask`, an attended run SHALL ask the person and an unattended run SHALL NOT open the pull request and SHALL NOT change one that is already open: the branch stays pushed and the run report names the reason. A push of the run's branch that fails SHALL stop the phase before any pull request is opened.

#### Scenario: A repository with a CODEOWNERS file

- **GIVEN** an unattended PR-mode run whose verify is clean
- **AND** the default branch has `.github/CODEOWNERS`, and it names another account for a path the run changed
- **WHEN** the run reaches the step that opens the pull request
- **THEN** `pr-check` prints `"status": "ask"` naming the file and the path, no pull request is opened, the branch stays pushed, and the run report names the reason

##### Example: pr-check by title, body and default branch

| Title and body | Default branch | `status` | Exit |
| --- | --- | --- | --- |
| `Refs #7`, no mention | no `CODEOWNERS` at any of the three paths | `open` | 0 |
| `Refs #7`, no mention | `.github/CODEOWNERS` has an owner for a changed path | `ask` | 3 |
| `Refs #7`, no mention | `docs/CODEOWNERS` has an owner for a changed path | `ask` | 3 |
| body has `thanks @someone` | no `CODEOWNERS` | `ask` | 3 |
| body has `mail t@example.test` and `` `pkg@1.2` `` | no `CODEOWNERS` | `open` | 0 |
| title has `fix #7` | no `CODEOWNERS` | `ask` | 3 |
| `Refs #7`, no mention | the default branch cannot be fetched | `ask` | 3 |
| `Refs #7`, no mention | `.github/CODEOWNERS` with an owner for a changed path was pushed to the remote after the clone last fetched | `ask` | 3 |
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


<!-- @trace
source: idd-650-delete-with-lease
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh
-->

---
### Requirement: The close stage stops when someone else became involved

The close stage SHALL stop at verified when any of these holds (a closed list). After the run began (the creation time of its run state): an account other than the one running the session, and not a bot, posted or edited a comment on the issue, edited the issue body, added or removed a label, changed the title, or closed or reopened the issue; a comment on the issue by any account other than the one running the session was deleted. A run can go by a Diagnosis that is older than itself (requirement "A run that names its issue goes on from a diagnosis that still holds"): for the deletion of a comment, and for nothing else in this list, the time the run began SHALL be replaced by the time the earliest trusted Diagnosis that is still on the issue was posted, when that is older. A later Diagnosis does not move it: `idd-diagnose` reads every comment, the earlier Diagnoses included, so a Diagnosis written from a comment can steer the next one after that comment is gone. A deletion before the run began therefore stops the close stage also when the issue was diagnosed in full after it, and the reason SHALL say when the comment was deleted and when that earliest Diagnosis was posted. A time of a trusted Diagnosis that cannot be read SHALL stop the close stage. This is checked when the close stage starts and again right before the merge or the push, so that no deletion falls between a check and the merge. At the close stage: the issue is not OPEN; the PR was not opened by the account running the session; the PR is a draft or its review decision is `CHANGES_REQUESTED`; a review of the PR was asked for and not given yet (requirement "An automatic merge does not pass by a review that was asked for"); the PR has a comment or a review from an account that is not a bot, or a label, title or state change by another account that is not a bot, or a description edit by another account; or any of these histories holds more entries than one read returns, so that entries after the time from which it is read could be missed. For a history read with a type filter (the issue's and the PR's timeline events), the count compared with the entries read SHALL be the number of entries that match the filter (GraphQL `filteredCount`), not the number of all entries of that history (`totalCount`, which also counts commits and comments), and an answer without that count SHALL stop the close stage. When the issue has more such events than one read returns, the deleted comments SHALL be read once more alone, so that other events do not hide one; that history is then the one the time of the earliest Diagnosis applies to. The PR checks SHALL run after the CI wait, right before the merge. The run read the issue when it started; anything that arrives later is intent it never read, and a comment deleted after diagnose read it may have steered the work.

#### Scenario: A teammate comments during the run

- **GIVEN** the verify gate reports `clean`
- **AND** an account with write access commented on the issue after the run began
- **WHEN** the close stage runs
- **THEN** `idd-all` neither merges nor closes, and the report names that account under `Stopped:`

#### Scenario: An outsider deletes a comment after diagnose

- **GIVEN** an account without write access commented, diagnose read the comment, and the account deleted it before the close stage
- **WHEN** the close stage runs
- **THEN** `idd-all` neither merges nor closes, because a comment was deleted after the run began

#### Scenario: An outsider deletes a comment before the run begins

- **GIVEN** an account without write access commented, the Diagnosis was made and posted, and the account deleted the comment
- **WHEN** a later `/idd-all #N` goes on from that Diagnosis and its close stage runs
- **THEN** `idd-all` neither merges nor closes, and the reason says that a comment was deleted after the earliest Diagnosis on the issue was posted

#### Scenario: An outsider deletes a comment between two Diagnoses

- **GIVEN** a Diagnosis written from the comment of an account without write access, that comment deleted, and a second Diagnosis posted after that, before the run or by it
- **WHEN** the close stage runs
- **THEN** `idd-all` neither merges nor closes, because the second Diagnosis was made with the first in view

##### Example: a comment deleted before the run began

The run began on 2026-12-25; the only trusted Diagnosis is of 2026-01-01 unless the row says otherwise.

| Event on the issue | Result |
| --- | --- |
| a comment of another account, or of one GitHub does not name, deleted on 2026-01-02 | stopped |
| the same, which GitHub shows only right before the merge | stopped |
| the same, and a second Diagnosis was posted after the deletion, before the run or by it | stopped |
| a comment of another account deleted on 2025-12-31, and two Diagnoses after that | not stopped |
| a comment of another account deleted on 2025-12-20, and a Diagnosis of a teammate of 2025-12-01 as well | stopped |
| a comment of another account deleted in 2020 | not stopped |
| a comment of this account deleted on 2026-01-02 | not stopped |
| a label added by another account on 2026-01-02 | not stopped |

#### Scenario: The issue is closed during the run

- **GIVEN** a maintainer closed the issue as not planned while the close stage waited for CI
- **WHEN** the close stage checks right before merging
- **THEN** `idd-all` does not merge

#### Scenario: Changes requested on the PR during the CI wait

- **GIVEN** a reviewer requested changes on the PR while the close stage waited for CI
- **WHEN** the close stage checks the PR right before merging
- **THEN** `idd-all` does not merge

#### Scenario: A PR whose only timeline entries are its commits

- **GIVEN** a PR with one commit and no label, title or state event, so that GitHub answers the filtered timeline read with `totalCount` 1, `filteredCount` 0 and no nodes (the answer recorded from a sandbox PR on 2026-11-10)
- **WHEN** the close stage checks the PR
- **THEN** the timeline does not stop the run

##### Example: timeline answers and the result

| Read | `totalCount` | `filteredCount` | Nodes read | Oldest node read | Result |
| --- | --- | --- | --- | --- | --- |
| PR timeline, one commit only | 1 | 0 | 0 | — | not stopped |
| PR timeline, 16 entries, one of them a close event | 16 | 1 | 1 | — | judged by that node |
| PR timeline, more matching events than read | 150 | 150 | 100 | — | stopped |
| issue timeline, more matching events than read | 150 | 150 | 100 | after the run began | stopped |
| issue timeline, more matching events than read | 150 | 150 | 100 | before the run began | judged by the nodes read; the deleted comments are read alone |
| the deleted comments alone, more than read | 150 | 150 | 100 | after the earliest Diagnosis | stopped |
| the deleted comments alone, more than read | 150 | 150 | 100 | before the run began and before that Diagnosis | judged by the nodes read |
| either timeline, no `filteredCount` in the answer | 1 | absent | 0 | — | stopped |
