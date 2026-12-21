## ADDED Requirements

### Requirement: idd-close also looks for the issue's pull requests in the repository origin names

When `origin` of the clone is another repository than the one the issue lives in, `idd-close` Step 1.5, Step 1.55 and Step 4.5 SHALL also look for the issue's pull requests in that repository, by running `scripts/issue-prs.py --cwd <clone> --repo <issue repository> --issue <N> --state open|merged`. The lookup itself is `scripts/lib/issueprs.py`, and no step SHALL carry a pattern of its own for it.

Where the helper looks is decided by `origin` as `scripts/origin-repo.py` reads it. The first row it prints is `status` with one of these six values, and a case SHALL NOT be given one of them by its likeness to another:

| status | when | what is printed besides |
| --- | --- | --- |
| `same` | `origin` is the issue's repository | nothing |
| `unknown` | there is no `origin`, or its URL does not read as a repository | nothing |
| `checked` | `origin` is another repository on github.com and its list was read whole | a `pr` row for each pull request that cites the issue, and a `say` row |
| `cut` | the same, and the list was still running after ten pages of 100 | the `pr` rows found, and a `say` row that says the list was not read whole |
| `unread` | `origin` is another repository on github.com and the issue's creation time or the list could not be read | a `say` row: its pull requests were not looked at |
| `not-github` | `origin` is another repository on another host | a `say` row: its pull requests were not looked at |

In the repository `origin` names, a pull request cites the issue only by the full form `OWNER/REPO#N` of the issue's repository, in any letter case, not preceded by one of `[A-Za-z0-9_./-]` and not followed by a digit. A bare `#N` there SHALL NOT count. A pull request created before the issue SHALL NOT count. The list SHALL be read through REST, newest-created first, and reading stops at the first pull request created before the issue. The URL of the remote SHALL NOT be printed.

Each step SHALL print the `say` row under its own name, and:

- **Step 1.5** SHALL add every open pull request of a `pr` row to the open pull requests of the issue's repository; the gate then applies to all of them. When the status is `unread`, `cut` with no `pr` row, or `not-github`, or the helper did not run, the step SHALL NOT refuse the close for that reason.
- **Step 1.55** SHALL add every merged pull request of a `pr` row to the candidates it checks, and SHALL name such a candidate with its repository. When the status is `unread`, `cut` or `not-github`, or the helper did not run, and there is no candidate, the step SHALL NOT print the sentence that there is no merged pull request.

#### Scenario: the pull request is still open in the code repository

- **WHEN** the issue lives in one repository, the clone's `origin` is the code repository on github.com, and an open pull request there says `Refs <issue repository>#N`
- **THEN** Step 1.5 lists that pull request and refuses the close, as for an open pull request of the issue's repository

#### Scenario: the code repository cannot be asked

- **WHEN** `origin` is another repository and GitHub does not answer for it, or it is on another host
- **THEN** each of the three steps prints that the pull requests of origin were not looked at, and the close goes on

##### Example: the pull requests of origin's repository

| `origin` | pull requests there | status and rows |
| --- | --- | --- |
| `x/issues` (the issue's repository) | — | `same`; GitHub is not asked |
| none | — | `unknown`; GitHub is not asked |
| `code/r` | open: `Refs x/issues#7` (#31, not mergeable), `see X/Issues#7` (#30, mergeable), `Refs #7`, `Refs x/issues#70 and other/x/issues#7 and x/issues-old#7`, and `Refs x/issues#7` created before the issue | `checked`; `pr` rows `code/r#30 … mentions MERGEABLE` and `code/r#31 … declared CONFLICTING`; `say` `origin of this clone is code/r, not x/issues — 2 open pull requests there cite x/issues#7: code/r#30, code/r#31` |
| `code/r`, `--state merged` | one merged `Closes x/issues#7` (#41) and one closed without a merge | `checked`; one `pr` row for #41, last column `-` |
| `code/r`, `--state merged` | none | `checked`, no `pr` row; `say` `… — 0 merged pull requests there cite x/issues#7` |
| `someone/issues` (a fork) | `Refs #7`, `Fixes #7` | `checked`, no `pr` row |
| `else/tool` (an unrelated clone used with `--repo`) | `Closes #7` | `checked`, no `pr` row |
| `gitlab.example.test/code/r` | — | `not-github`; `say` `the pull requests of origin (gitlab.example.test/code/r) were not looked at: it is not a repository on github.com` |
| `gone/r`, GitHub answers 404, or a list that is not a list | — | `unread`; the `say` row begins `the pull requests of origin (gone/r) were not looked at: `, and a credential in the remote's URL is not printed |
| `big/r` | page 1 holds 100 newer ones, page 2 begins with a match and then one created before the issue | `checked`, the match; no third page is asked for |
| `endless/r` | every page is full and newer than the issue | `cut` after ten pages, with the match found and `its pull requests were not read whole` in the `say` row |

- **GIVEN** issue 7 of `x/issues`, created 2026-01-10, a clone whose `origin` is the one of the row, and a stand-in for `gh`
- **WHEN** `issue-prs.py --state open` runs (or `--state merged` where the row says so)
- **THEN** the status and the rows are those of the row
- **AND** a missing or repeated argument, a state other than `open` and `merged`, issue `0`, a directory that does not exist and a repository that is not one give exit status 2 and nothing on stdout

##### Example: Step 1.5 counts the open pull requests of origin's repository

- **GIVEN** the lines of Step 1.5 between `# >>> origin-open-prs` and `# <<< origin-open-prs` as written, run under bash and zsh, with `OPEN_PRS` holding one pull request of the issue's repository
- **WHEN** `origin` is `code/r` and PR #31 there says `Refs x/issues#7`
- **THEN** the block prints `Step 1.5: origin of this clone is code/r, not x/issues — 1 open pull request there cites x/issues#7: code/r#31`, and `OPEN_PRS` holds both pull requests, each with its URL and `mergeable`
- **AND** when the issue cannot be read for that lookup it prints `Step 1.5: the pull requests of origin (code/r) were not looked at: …` and `OPEN_PRS` still holds the pull request it held
- **AND** when the helper does not run it prints `Step 1.5: the pull requests of origin were not looked at (the helper did not run)`, and `OPEN_PRS` still holds the pull request it held
- **AND** when `origin` is the issue's repository it prints no `Step 1.5:` line

##### Example: the merged pull requests of origin's repository are candidates

- **GIVEN** the block of Step 1.55 as written, the issue in `x/issues`, `origin` standing for `o/r`, and no merged pull request in `x/issues`
- **WHEN** merged PR #55 of `o/r` says `Refs x/issues#777` and its head holds a commit that never landed
- **THEN** the helper is given that head commit, the step prints `Step 1.55: origin of this clone is o/r, not x/issues — 1 merged pull request there cites x/issues#777: o/r#55`, and the warning names `PR o/r#55`
- **AND** when that pull request says `Refs #777` it is not a candidate, and the step prints the sentence that there is no merged pull request
- **AND** when the list of `o/r` cannot be read, or `issue-prs.py` does not run, the step says that the pull requests of origin were not looked at and does not print that sentence
