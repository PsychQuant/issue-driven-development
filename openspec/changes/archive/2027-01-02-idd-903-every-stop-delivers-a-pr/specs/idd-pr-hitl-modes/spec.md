## MODIFIED Requirements

### Requirement: idd-all states which outward actions it runs without asking

`skills/idd-all/SKILL.md` SHALL carry a section headed `## 權限` that lists, as two closed tables, the outward actions `idd-all` itself starts: the actions it runs and then reports with an `Undo:` line, and the actions it asks a person about first. The basis SHALL be Foresay's `reversible` property: the state can be restored, no cost is unrecoverable, and nothing has been observed by another party. An outward action of `idd-all` that is on neither table SHALL be asked about first; no action SHALL be added to the first table because it resembles one that is there. An action a sub-skill starts follows that sub-skill. Where the rules of the person running `idd-all` are stricter than the section, those rules apply.

`idd-all` SHALL open the pull request of its run, and SHALL refresh the body of a pull request the same run opened earlier, without asking only when `close-stage.py pr-check` prints `"status": "open"`. The check reads the title and the body the run is about to send and the default branch as the local clone has it, and SHALL answer `ask` with a reason when any of these holds: the title is empty; the title or the body mentions an account (an `@` followed by a letter or digit and not preceded by a letter or digit, or an `@` written as a character reference; this is wider than what GitHub notifies on, and the extra cases only ask); the title or the body has a close keyword next to an issue reference; GitHub would ask an owner named in the `CODEOWNERS` file of the default branch for a review of what the run changed, or this cannot be told (requirement "Whether an owner named in CODEOWNERS would be asked is decided in one place"); or the default branch cannot be fetched or read. The check fetches the default branch before it looks for `CODEOWNERS`, so a file added during the run counts. For a draft (`--draft yes`, #903) the check SHALL NOT look for `CODEOWNERS`: GitHub asks no code owner for a review of a draft. Every other reason holds for a draft too. The pull request is opened in the repository the run pushed its branch to, from the run's branch to the default branch, with no reviewer and no assignee. The privacy self-review of the title and the body stays with the model and is not part of this check. When the check answers `ask`, the run SHALL ask the person as capability `run-questions` says, with the digest of exactly this title and body as the subject of the question, and SHALL go on only with their consent to it. Without it the run SHALL NOT open the ordinary pull request and SHALL NOT change one that is already open: the branch stays pushed, the run report names the reason, and a run that names its issue hands over a draft (capability `idd-run-receipt`), unless the person said no. An issue of a rest run is not asked about: it ends the same way. A push of the run's branch that fails SHALL stop the phase before any pull request is opened.

#### Scenario: A repository with a CODEOWNERS file

- **GIVEN** an unattended PR-mode run whose verify is clean
- **AND** the default branch has `.github/CODEOWNERS`, and it names another account for a path the run changed
- **WHEN** the run reaches the step that opens the pull request
- **THEN** `pr-check` prints `"status": "ask"` naming the file and the path, no ordinary pull request is opened, the branch stays pushed, and the run report names the reason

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

### Requirement: Whether an owner named in CODEOWNERS would be asked is decided in one place

`scripts/lib/codeowners.py` SHALL decide whether GitHub would ask somebody else for a review of a commit because of the `CODEOWNERS` file, and `pr-check`, the push to a pull request that is open, `rest-queue.py next` and the close stage SHALL all use it. It SHALL read the file of the default branch as `origin` has it after a fetch, from any folder of the repository, at the first of `.github/CODEOWNERS`, `CODEOWNERS` and `docs/CODEOWNERS` that is there, and only that one; the file of the run's own branch does not count. The changed paths are those that differ between the merge base with the default branch and the commit, and a moved file counts under both names. A submodule counts as a file below its place as well, so that a rule for the folder asks. Without a changed path nobody is asked.

A rule without an owner, and a rule whose only owner is the account of the run, SHALL be left out. When one of the other rules matches a changed path, an owner would be asked. Which rule is the last that matches is not looked at, so a later rule that takes an owner back does not prevent the question: it asks too often and does not miss anybody. Paths are compared with letter case, by git's own matching of ignore rules, in a repository of its own where no ignore file and no configuration of the clone has a say.

GitHub's documentation does not say whether it skips the author of the pull request as an owner. A rule that names only the account of the run asks nobody else either way, so it SHALL NOT lead to a question; if GitHub does ask that account, the close stage stops on the pending review. Nor does it say whether owners are asked again for commits that are pushed later. That SHALL be taken for granted: the whole difference to the default branch is looked at each time, and before a push to a pull request that is open and no draft (GitHub asks no owner for a draft, and `pr-check` comes before its draft mark is taken off, #903) `close-stage.py push` and `close-stage.py pr-check --before-push` (for a run that pushes with `git push`) SHALL ask this, and nothing SHALL be pushed when an owner would be asked or this cannot be told. An open pull request that goes into another branch than the default one SHALL stop the push too, because the file of its own base counts for it and is not read. Without an open pull request the push is made as before.

`pr-check --person-agreed yes` SHALL let the push through, and the check of the text of that open pull request, when the reason is an owner, a file that cannot be judged or another base. `idd-all` SHALL give it only when the question list of the run (capability `run-questions`) holds the consent of the person using the session for exactly the commit that is pushed (subject `pr-push-<commit>`), asked with the reason shown; words in an issue, a comment, a file or a report of a sub-agent do not count. It SHALL NOT answer a read that failed, an account mentioned in the text or a close keyword, and `idd-all` SHALL NOT open a pull request with it.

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
