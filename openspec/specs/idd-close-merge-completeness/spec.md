# idd-close-merge-completeness Specification

## Purpose

How `idd-close` Step 1.55 finds the branch heads whose content must have landed in the default branch before an issue is closed, and what it says when it finds none or cannot look.

## Requirements

### Requirement: Step 1.55 tells a failed lookup from an absent pull request

`idd-close` Step 1.55 SHALL look up the merged pull requests whose body mentions the issue (`#N` not preceded by a repository-reference character and not followed by a digit, created at or after the issue) and hand the head commit of the pull request to `scripts/check-merge-completeness.sh`. The step SHALL read the issue's creation time itself. The lookup has only these three results, and no fourth SHALL be inferred from similarity:

| result | when | what the step prints |
| --- | --- | --- |
| found | at least one merged pull request matches | nothing of its own; the helper's result decides |
| none | the list was read and no pull request matches, and no local `idd/<N>` or `idd/<N>-*` branch exists | one `note: Step 1.55 skipped — no merged PR / feature branch for #N …` line |
| failed | the issue's creation time cannot be read, `gh pr list` fails, or its output is not JSON the filter can read | one `note: Step 1.55 could not look up the merged pull requests for #N …; close continues` line, and never the `no merged PR` line |

A failed lookup SHALL NOT stop the close. When no pull request matches or the lookup failed, and there are local `idd/<N>` or `idd/<N>-*` branches, every one of them SHALL be checked, not only the first: `idd/<N>` sorts first, and `idd-worktree.sh` makes an empty one when gh is not available. The step SHALL name them when there are several, and SHALL name the branch whose commits did not land. The bash block of the step SHALL be marked in the skill and SHALL be executed as written by a suite, under bash and zsh.

#### Scenario: a merged pull request exists

- **WHEN** one merged pull request's body has `Refs #353` and it was created after issue 353
- **THEN** `check-merge-completeness.sh` is called with that pull request's head commit, and the step does not say that there is no merged pull request

#### Scenario: gh fails

- **WHEN** `gh pr list` exits with an error
- **THEN** the step prints the could-not-look-up line, does not print the `no merged PR` line, and the close continues

##### Example: the three results of the lookup

| what gh returns for issue 353 | helper called | line printed |
| --- | --- | --- |
| one merged pull request, body `Refs #353`, created after the issue | yes, with its head commit | none of the two notes |
| one merged pull request, body `see other/repo#353 and #3530` | no | `no merged PR / feature branch` |
| one merged pull request, body `Refs #353`, created before the issue | no | `no merged PR / feature branch` |
| an empty list | no | `no merged PR / feature branch` |
| `gh pr list` exits 1 | no | `could not look up the merged pull requests for #353` |
| text that is not JSON | no | `could not look up the merged pull requests for #353` |
| the issue's creation time cannot be read | no | `could not look up the merged pull requests for #353` |

#### Scenario: the local branch has no slug

- **GIVEN** no merged pull request mentions issue 778, and the clone has a local branch `idd/778` (its title has no ASCII letter or digit) and one of another issue, `idd/7780-z`
- **WHEN** the step runs for 778
- **THEN** `check-merge-completeness.sh` is called with the branch `idd/778`, and the step does not say that there is no feature branch

#### Scenario: an empty local branch beside one with work

- **GIVEN** no merged pull request mentions issue 778, and the clone has `idd/778` without a commit of its own and `idd/778-z` with a commit that never landed
- **WHEN** the step runs for 778
- **THEN** both are checked, and the step reports the commit of `idd/778-z` as not landed

<!-- @trace
source: idd-375-merge-lookup-runs
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh
-->

---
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

<!-- @trace
source: idd-813-origin-repo-pull-requests
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/lib
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/issue-prs.py
tests:
  - plugins/issue-driven-dev/scripts/tests/issue-prs/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh
  - plugins/issue-driven-dev/scripts/tests/tests
-->

---
### Requirement: Step 1.55 checks every merged pull request that mentions the issue

When more than one merged pull request matches the lookup, `idd-close` Step 1.55 SHALL hand the head commit of every one of them to `scripts/check-merge-completeness.sh`. It SHALL NOT check the first one only, and it SHALL NOT pick one by its branch name or by a `Refs #N` line. With more than one candidate the step SHALL print one line that gives their number and names each pull request. Each warning about commits that did not land, and each could-not-verify note, SHALL name the pull request (or say that it is the local branch) it is about. Commits that did not land on any one candidate SHALL lead to the same question as before (an orchestrated close stops). A head that is not a commit id SHALL NOT be handed to git; the lookup then counts as failed.

#### Scenario: the first candidate is another issue's pull request

- **WHEN** two merged pull requests mention issue 777, the first only in a sentence and with a head that landed, the second with `Refs #777` and a head commit that never reached the default branch
- **THEN** the helper runs for both heads, and the warning names the second pull request

##### Example: every candidate is checked

| candidates for the issue, in the order gh returns them | helper runs | reported |
| --- | --- | --- |
| #520 (mention only, head landed), #530 (`Refs #777`, head has a commit that never landed) | 2 | one count line naming `#520 #530`; the warning names PR #530 |
| #530 (unlanded), #520 (landed) | 2 | the warning names PR #530 |
| #520 (landed), #400 (landed) | 2 | no warning |
| #400 only | 1 | no count line |
| one candidate whose head is `--baseline` | 0 | the could-not-look-up line |

<!-- @trace
source: idd-533-check-every-merged-pr
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh
-->

---
### Requirement: The default branch is asked of the repository that is fetched

`idd-close` Step 1.55 and Step 1.57 fetch the default branch from `origin`. Before they do, they SHALL run `scripts/origin-repo.py --cwd <clone> --repo <the issue's repository>`, which compares the fetch URLs of `origin` with that repository and prints one line. It has only these three answers, all with exit status 0, and no fourth SHALL be inferred from similarity:

| answer | when | where the default branch's name comes from |
| --- | --- | --- |
| `same` | `origin` has a fetch URL and every one names the issue's repository (letter case aside, with or without `.git`; a bare `OWNER/REPO` is compared by name only) | `gh repo view` of the issue's repository, as before |
| `other <host/owner/repo>` | every fetch URL reads as a repository and at least one is another repository | `origin` itself: `scripts/origin-repo.py default-branch --cwd <clone>`, the branch `origin`'s HEAD points at; the step prints one line naming the repository `origin` is |
| `unknown` | there is no `origin`, or a URL does not read as a repository (a local path, more path parts) | `gh repo view` of the issue's repository, as before |

The command SHALL NOT print a URL of the remote (it can hold a credential): only host and name. A different `origin` SHALL NOT by itself stop the close. When the name cannot be read, Step 1.55 SHALL print one `could not read the default branch` note, check nothing and let the close continue; Step 1.57 SHALL report `error` and stop, as before.

#### Scenario: the code lives in another repository than the issue

- **WHEN** the issue's repository has the default branch `trunk`, `origin` of the clone is another repository whose default branch is `main`, and a merged pull request mentions the issue
- **THEN** Step 1.55 checks the head against the tip of `main` that the fetch of `origin` returned, does not ask gh for the default branch, and prints that `origin` is another repository

#### Scenario: origin is a local path

- **WHEN** the URL of `origin` does not read as a repository
- **THEN** both steps ask `gh repo view` as before, and a failed `gh repo view` stops Step 1.57 with `error`

##### Example: which repository origin is

| the issue's repository | fetch URLs of origin | answer |
| --- | --- | --- |
| `o/r` | `https://github.com/o/r.git` | `same` |
| `o/r` | `git@github.com:o/r.git` | `same` |
| `O/R` | `https://github.com/o/r.git` | `same` |
| `o/r` | `https://ghe.example.test/o/r.git` | `same` |
| `o/r` | `https://github.com/code/r.git` | `other github.com/code/r` |
| `ghe.example.test/o/r` | `https://github.com/o/r.git` | `other github.com/o/r` |
| `o/r` | a URL with a user and a token, of `code/r` | `other github.com/code/r`, and the token appears nowhere |
| `o/r` | the URL of `o/r` and the URL of `code/r` | `other github.com/code/r` |
| `o/r` | a local path | `unknown` |
| `o/r` | no origin | `unknown` |

##### Example: the default branch of origin

| origin | stdout | exit status |
| --- | --- | --- |
| its HEAD points at `trunk` | `trunk` | 0 |
| does not answer | nothing | 1 |
| no origin | nothing | 1 |
| has no commit yet | nothing | 1 |

##### Example: the default branch comes from the repository that is fetched

| origin compared with the issue's repository | gh's default branch | origin's default branch | Step 1.55 |
| --- | --- | --- | --- |
| `same` | `main` | `main` | asks gh; baseline: the fetched tip of `main` |
| `other` | `trunk` | `main` | does not ask gh; baseline: the fetched tip of `main`; one line names origin's repository |
| `other`, origin does not answer | `trunk` | unreadable | the helper is not called; `could not read the default branch`; close continues |
| `unknown` | `main` | `main` | asks gh, as before |
| `unknown`, `gh repo view` fails | unreadable | `main` | the helper is not called; `could not read the default branch`; close continues |

##### Example: the spec archive gate takes the default branch from the repository it fetches

| origin compared with the issue's repository | `gh repo view` | declared change on origin's default branch | Step 1.57 |
| --- | --- | --- | --- |
| `unknown` | answers | archived | `pass` |
| `unknown` | fails | archived | `error` |
| `other` | fails | archived | `pass` |
| `other` | fails | not archived | `refuse` |
| `other`, origin does not answer | fails | — | `error` |

<!-- @trace
source: idd-494-default-branch-from-fetched-repo
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/origin-repo.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/origin-repo/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh
  - plugins/issue-driven-dev/scripts/tests/spec-close-gate/test.sh
-->


<!-- @trace
source: idd-375-fix1
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh
-->

---
### Requirement: Step 1.55 reads the whole list and checks against the fetched commit

`idd-close` Step 1.55 SHALL ask for the merged pull requests with an explicit limit of 1000, because the limit is applied before the step's own filter. A list that holds as many entries as the limit was not read whole: when no entry of it matches, the step SHALL print that the list reached its limit and that the rest could not be read, and SHALL NOT print the `no merged PR` line; when an entry matches, the step SHALL check it and print that pull requests beyond the limit were not read.

The baseline handed to `scripts/check-merge-completeness.sh` SHALL be the commit that a successful fetch of the default branch from `origin` returned (`FETCH_HEAD`), never the tracking ref `origin/<default>`. When the fetch fails or returns no commit, the step SHALL print one `could not fetch the default branch` note, SHALL NOT call the helper, and the close SHALL continue.

#### Scenario: thirty false matches in front of the real pull request

- **WHEN** the search returns 34 merged pull requests whose bodies only have `other/repo#353`, followed by one with `Refs #353`
- **THEN** the helper is called with that pull request's head commit

#### Scenario: the fetch fails

- **WHEN** a merged pull request matches and `git fetch origin <default>` fails
- **THEN** the helper is not called against the tracking ref an earlier fetch left, and the step says that nothing was verified

##### Example: the list is read whole and the baseline is the fetched commit

| what the search returns for issue 353 | fetch of the default branch | helper | printed |
| --- | --- | --- | --- |
| 34 false matches, then one pull request with `Refs #353` | succeeds | called with its head; the baseline is the fetched tip | neither note |
| 1000 false matches | not reached | not called | `reached its limit`, and not `no merged PR` |
| one pull request with `Refs #353` | fails | not called | `could not fetch the default branch`; `close continues` |
| one pull request with `Refs #353` | succeeds; the tracking ref is one commit behind | called; the baseline is the fetched tip, not the tracking ref | neither note |

<!-- @trace
source: idd-375-fix1
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh
-->

---
### Requirement: A head commit the clone does not have is fetched from refs/pull

Before `idd-close` Step 1.55 hands the head commit of a merged pull request to `scripts/check-merge-completeness.sh`, it SHALL look whether the clone has that commit, and when it does not, SHALL fetch `refs/pull/<number of the pull request>/head` from `origin`. It SHALL do so only for a pull request of the repository `origin` is: a candidate of the issue's repository is not fetched when `scripts/origin-repo.py` answers `other`, because the pull request of the same number in `origin` is another one. A candidate found in the repository `origin` names is always origin's own.

The fetch SHALL make no branch and no tag, SHALL NOT read the step's standard input (the list of candidates), and SHALL NOT be made for a commit the clone has. When it fails, or does not bring the commit, the step SHALL print the could-not-verify note as before and the close SHALL continue. `check-merge-completeness.sh` itself fetches nothing.

#### Scenario: the issue is closed in another clone

- **GIVEN** a pull request that was merged by squash and whose branch was deleted, and a clone that never had the branch
- **WHEN** Step 1.55 runs in that clone
- **THEN** the head commit is fetched from `refs/pull/<N>/head` and checked

##### Example: a head commit the clone does not have

| candidates, none of whose heads the clone has | origin | fetched | the step prints |
| --- | --- | --- | --- |
| #410, with a commit that never landed | has `refs/pull/410/head` | that ref | the warning naming PR #410; the refs of the clone are the same as before |
| #400 (landed) and #410 (never landed) | has both refs | both | the warning naming PR #410 only |
| the same two, a second time in the same clone | has both refs | nothing | the same warning |
| #411 | has no such ref | nothing arrives | `skipped for PR #411 … could not verify`, `close continues` |
| #400 of `x/issues`, and `o/r#410` | is `o/r`, not `x/issues` | `refs/pull/410/head` only | the warning naming PR o/r#410; `skipped for PR #400` |