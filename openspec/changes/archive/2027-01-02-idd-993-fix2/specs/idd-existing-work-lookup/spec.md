## MODIFIED Requirements

### Requirement: A commit lookup for an issue SHALL use the bounded pattern

A step that looks for the commits that reference issue N SHALL run `git log -E --grep` with the pattern that `scripts/issue-ref.py --repo OWNER/REPO N` prints, where `OWNER/REPO` is the repository the issue lives in. The pattern is the rule of `scripts/lib/issuerefs.py` as a POSIX extended expression. On any line of the message it takes one of these two forms, and no third:

- `#N`, with nothing of A-Z, a-z, 0-9, `_`, `/` or `-` right before `#`;
- `OWNER/REPO#N` of that repository, in any letter case, with nothing of A-Z, a-z, 0-9, `_`, `.`, `/` or `-` right before `OWNER`.

In both no digit follows N. `#N` with any other repository in front is another issue. Without `--repo` the script SHALL print the pattern of `#N` alone. The options of the script SHALL come before N, in any order.

`scripts/issue-ref.py` SHALL refuse anything that is not an issue number (1 to 9 digits, no leading zero) and a value of `--repo` that does not name a repository, the empty one included, with exit 2 and nothing on stdout. Its message SHALL NOT show a refused value of `--repo`, which can be a URL with a credential in it. `HOST/OWNER/REPO` names `OWNER/REPO`. The blocks of `idd-close` Step 1 and Step 1.6, `idd-update` Step 3 and `idd-issue` Step 4.8 take `OWNER/REPO` only: `scripts/block-values.py` checks their values first, and with a host in front they stop and say so. A step SHALL NOT run the lookup when the pattern could not be built, since an empty `--grep` matches every commit, and SHALL NOT go on with the pattern of `#N` alone when it does not know the repository. One call is made without a repository, `scripts/marketplace-members.py` without `--github-repo` (capability `distribution-detection`); no step makes it.

Only the name that is passed counts. `idd-verify` Step 0.5 and `idd-report`, which take the repository's current name for a search (capability `repo-current-name`), SHALL take it before they look up the commits. When that gives them a new name, a commit with the old name in front is not found, whenever it was made: they do not search a second time under another name. Only `idd-reorganize` Step 2 looks under more than one: `scripts/reorganize-downstream.py` SHALL take one pattern for each name it has for the repository, the current one, the one that was given and the one of `origin` (capability `cloud-session-runtime`). `idd-issue` Step 4.8 lists the commits made since the umbrella issue was created: it SHALL read that date from the repository the issue lives in, and SHALL stop when it gets no date.

The steps are this closed list: `idd-update` Step 3, `idd-close` Step 1, Step 1.6 (with `scripts/close-final-state.py`, which reads its pattern as an extended expression), Step 4.5, its summaries of a cluster close and its Step 2 draft of `--retroactive`, `idd-issue` Step 4.8, `idd-verify` Step 0.5, the evidence check of a reply by `idd-comment`, the report of `idd-all-chain`, `idd-report`, `idd-reorganize` Step 2 (by `scripts/reorganize-downstream.py`), and `scripts/marketplace-members.py`, `scripts/ic-stale.py` and `scripts/no-repo-change.py`, which take the same pattern from the module. No step of the list is exempt. Other programs tell the commits of an issue apart by rules of their own, among them evidence E6 of `scripts/check-existing-work.sh`, `scripts/rest-queue.py`, `scripts/release-scope.py`, `scripts/close-stage.py`, `scripts/spec-change.py`, `scripts/run-route.sh` and `scripts/take-branch.sh`; this requirement does not say which commits they count.

The check of `idd-verify` that a PR refs the issue SHALL compare whole lines of the PR's `#N` list. When `idd-verify` is given no input it SHALL NOT turn a count of matches into a range: `scripts/issue-ref.py --range --base <default branch> --repo OWNER/REPO N` SHALL print `HEAD~K..HEAD` only when the commits of that range are exactly the K commits that reference the issue, SHALL print nothing (exit 0) when no commit references it, and SHALL exit 3 with nothing on stdout when they are not the last commits of HEAD; `idd-verify` SHALL then stop and ask for `--commits`, `--since` or `--branch`.

#### Scenario: Another issue's commit came last

- **WHEN** a branch has a commit that references `#10` and, after it, one that references only `#107`, and `idd-verify #10` runs without an input
- **THEN** `issue-ref.py --range` exits 3, no range is reviewed, and the user is asked to name the input

#### Scenario: An earlier commit names the issue with its repository in front

- **WHEN** the last commits of a branch are about issue 10 of `acme/my.repo`, some of them name it `acme/my.repo#10`, and `idd-verify #10` runs without an input
- **THEN** all of them are in the range that is reviewed

##### Example: the range of a branch that uses both forms

| The commits after the default branch, oldest first | Range |
| --- | --- |
| `fix: one (acme/my.repo#10)`, `fix: two (#10)` | `HEAD~2..HEAD` |
| `fix: one (acme/my.repo#10)`, `fix: two (Acme/My.Repo#10)` | `HEAD~2..HEAD` |
| `fix: one (acme/my.repo#10)`, `later (other/my.repo#10)` | none, exit 3 |

#### Scenario: The repository was renamed

- **WHEN** the configured name is the one the repository had before it was renamed, commits name issue 7 with the current name in front, and `idd-verify #7` runs without an input or `idd-report` lists the commits of the issue
- **THEN** those commits are found

##### Example: the commits of an issue after a rename

- **GIVEN** a repository renamed from `o/old` to `n/new`, `o/old` as the configured name, and the commits `fix: one (n/new#7)` and `fix: two (#7)` after the default branch
- **WHEN** the lines of `idd-verify` Step 0.5 and of `idd-report` that look up the commits run as written
- **THEN** the range of `idd-verify` is `HEAD~2..HEAD`, and `idd-report` lists both commits

#### Scenario: A smaller issue number

- **WHEN** a repository has commits that reference `#10`, `#107` and `#10` of another repository, and a step looks up the commits of issue 10
- **THEN** it finds the commit that references `#10` and neither of the others

##### Example: which commits reference issue 10

| Commit message | Found for issue 10 |
| --- | --- |
| `fix: the parser (#10)` | yes |
| `Refs #10 in a subject` | yes |
| `#10 at the start` | yes |
| `ends with #10.` | yes |
| a message with `Refs #10` on a later line | yes |
| `bestASR #107 unrelated` | no |
| `x#100 glued` | no |
| `cross-repo PsychQuant/other#10 mention` | no |
| `another repo#10 mention` | no |
| `a different issue #1000` | no |

#### Scenario: The issue's own repository is written in front

- **WHEN** a repository has commits that name issue 20 as `acme/my.repo#20`, the issue lives in `acme/my.repo`, and a step looks up the commits of issue 20
- **THEN** it finds them and the ones that say `#20`, and none that names another repository or another issue

##### Example: which commits reference issue 20 of acme/my.repo

| Commit message | Found with `--repo acme/my.repo` | Found without `--repo` |
| --- | --- | --- |
| `the full form (acme/my.repo#20)` | yes | no |
| `other letter case (Acme/My.Repo#20)` | yes | no |
| `acme/my.repo#20 at the start` | yes | no |
| a message with `Refs acme/my.repo#20` on a later line | yes | no |
| `the short form (#20)` | yes | yes |
| `another owner (other/my.repo#20)` | no | no |
| `another name (acme/myXrepo#20)` | no | no |
| `a longer owner (x-acme/my.repo#20)` | no | no |
| `a longer path (github.com/acme/my.repo#20)` | no | no |
| `a dot in front (.acme/my.repo#20)` | no | no |
| `a longer number (acme/my.repo#200)` | no | no |
| `the name alone (my.repo#20)` | no | no |

##### Example: what issue-ref.py takes as a repository

| `--repo` | Result |
| --- | --- |
| `acme/my.repo` | the pattern |
| `github.com/acme/my.repo` | the same pattern |
| nothing after it, an empty value, `acme`, `a/b/c/d`, `a b/c`, `acme/..`, or `--repo` twice | exit 2, nothing on stdout |
| a URL with a credential in it | exit 2, nothing on stdout, and the message does not show the value |

#### Scenario: idd-close does not know the repository

- **WHEN** the block of `idd-close` Step 1 or Step 1.6 runs with a repository that was not filled in, or with one that has its host in front
- **THEN** it stops before it searches the history, and says what is wrong with the repository

#### Scenario: The umbrella issue lives in another repository than the code

- **WHEN** the block of `idd-issue` Step 4.8 runs for issue 42 of `o/r` in a clone of another repository
- **THEN** the date is the one of issue 42 of `o/r`
- **AND** when `gh` gives no date, the block stops before it searches the history
