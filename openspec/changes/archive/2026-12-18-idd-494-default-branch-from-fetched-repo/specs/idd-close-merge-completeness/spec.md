## ADDED Requirements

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
- **THEN** Step 1.55 checks the head against `origin/main`, does not ask gh for the default branch, and prints that `origin` is another repository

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
| `same` | `main` | `main` | asks gh; baseline `origin/main` |
| `other` | `trunk` | `main` | does not ask gh; baseline `origin/main`; one line names origin's repository |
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
