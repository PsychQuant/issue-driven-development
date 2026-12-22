## ADDED Requirements

### Requirement: idd-close runs in a cloud session a person attends

`/idd-close #N` SHALL run in a Claude Code cloud session that a person attends, typed as in a local session and without any preparation by that person (#779). Its gates SHALL be the same text in both places. `/idd-all` SHALL still end at verified there: closing is a call of its own.

Before Step 0 the skill SHALL run `scripts/cloud-close-prep.sh`. Outside a cloud session it SHALL do nothing. In a cloud session it SHALL stop the close, with a last line `Close stopped: Step 0 — <reason>` and before anything is posted, when nobody attends the session, when the session has a `security` hold (#778), when the repository is not known or cannot be read, or when no `python3` on `PATH` loads the parser of the comment check and the versions pinned in `scripts/requirements-egress.txt` cannot be installed. It SHALL install those versions itself, and it SHALL NOT start `pip` from the working directory or with the caller's `PYTHONPATH`. The checks of `gh-egress.sh` SHALL stay as they are. With a `show-first` hold it SHALL say that the summary is shown first, and Step 4 SHALL send a text the person agreed to with `--shown`. It SHALL fetch the rest of the history of a shallow clone, also when the branch the clone was made of is gone.

Every bash block of `idd-close` that calls `gh issue`, `gh pr` or `gh repo` SHALL source `scripts/lib/cloud-gh.sh`. In a cloud session that file SHALL answer these forms over REST, and the list is closed: `issue view`, `pr view`, `pr list` and `repo view` with `--json`, `issue close` and `issue reopen`. Any other form, a flag outside its form and a search other than `in:body "#N"` included, SHALL go to `gh` as it is. `issue close` and `issue reopen` SHALL exit 1 unless GitHub answers with the new state. Outside a cloud session the file SHALL leave `gh` as it is, an alias included.

What was not seen SHALL NOT be reported as absent: when the history cannot be made whole, Steps 1, 1.55 and 1.6 SHALL say that they did not check. Step 1.55 SHALL fetch the head commit of a merged pull request that the clone does not have and, when no merged pull request names the issue, SHALL ask origin for branches `idd/N-*` and check them; when origin does not answer it SHALL say so. Step 3.6 SHALL NOT take comments it could not read for an issue without a Diagnosis. Step 6.3 SHALL report a stale document and commit nothing. In a cloud session Step 6.5 SHALL NOT start a release skill: it writes the commands for a local session into the closing summary.

#### Scenario: a person closes an issue in a new cloud session

- **WHEN** a person runs `/idd-close #7` in a new cloud session after the pull request was merged
- **THEN** the gates run, one closing summary is posted, the issue is closed, and no call was refused for GraphQL

##### Example: idd-close from its first step to the closed issue in a cloud session

- **GIVEN** a clone of depth 1, issue #7 fixed by a squash-merged pull request whose head is on no branch, another merged pull request that names `x/y#7`, a newer Diagnosis by a stranger, and a `gh` that answers REST and refuses porcelain, GraphQL and search
- **WHEN** the bash blocks of `idd-close` run in their order
- **THEN** the commit and its test file are found, the head is fetched and checked, only the pull request of #7 is a candidate, the stranger's Diagnosis is passed over, one summary is posted, the issue is closed, and no call was refused

##### Example: a cloud session is made ready for idd-close

| session | state | `cloud-close-prep.sh` |
| --- | --- | --- |
| cloud, attended | parser missing, shallow clone | installs the pinned versions, fetches the history, exit 0 |
| cloud, attended | parser there, whole history | silent, exit 0 |
| cloud, attended | the install fails | exit 1, `Close stopped: Step 0 — …` |
| cloud, attended | a `security` hold | exit 1, `Close stopped: Step 0 — …` |
| cloud, attended | a single-branch clone whose branch was deleted on origin | fetches the history, exit 0 |
| cloud, attended | the repository is not attached | exit 1, with the hint to attach it |
| cloud, attended | the history cannot be fetched | warns, exit 0; `history` exits 3 |
| cloud, `CLAUDE_CODE_SESSION_ATTENDED` unset, `0` or `true` | any | exit 1; nothing installed or fetched |
| local | any | silent, exit 0; nothing changed |

- **GIVEN** the state of the row
- **WHEN** the script runs
- **THEN** it ends as the row says

##### Example: the porcelain of idd-close over REST

| call in a cloud session | result |
| --- | --- |
| `gh issue view 7 --repo o/r --json title --jq .title` | the title |
| `gh pr list --repo o/r --state merged --limit 1000 --search 'in:body "#7"' --json number` | every merged pull request up to the limit; the caller's exact filter chooses |
| `gh issue list --repo o/r`, `gh issue close 7 --repo o/r --comment done`, a search with another text | goes to `gh`, which answers 403 |

- **GIVEN** a `gh` that answers REST only
- **WHEN** the call of the row is made after the file was sourced
- **THEN** it ends as the row says

##### Example: close and reopen say what GitHub answered

- **GIVEN** a write that GitHub answers with the issue unchanged, as it does for a renamed repository
- **WHEN** `gh issue close 7 --repo o/r` runs
- **THEN** it exits 1 and says that #7 is not closed, and Step 4 says that the summary is posted already

##### Example: outside a cloud session gh is gh

- **GIVEN** `CLAUDE_CODE_REMOTE` unset, `1` or `TRUE`
- **WHEN** the file is sourced and `gh issue view 7 --repo o/r --json title` runs
- **THEN** the real `gh` gets those arguments

##### Example: a branch that is on origin only is checked

- **GIVEN** a new cloud clone, no merged pull request for #7, and a branch `idd/7-more` on origin with a commit that did not land
- **WHEN** Step 1.55 runs
- **THEN** it reports the commit, and does not say that no orphan is possible; when origin does not answer it says that the branches could not be read

##### Example: history that cannot be read is not "no commit"

- **GIVEN** a shallow clone whose origin does not answer
- **WHEN** the blocks of Steps 1 and 1.6 run
- **THEN** Step 1 says that the commits were not checked, and Step 1.6 that it was not run, not that no commit was found
