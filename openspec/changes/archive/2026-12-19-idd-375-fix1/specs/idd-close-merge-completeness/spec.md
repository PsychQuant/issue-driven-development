## ADDED Requirements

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

## MODIFIED Requirements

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
