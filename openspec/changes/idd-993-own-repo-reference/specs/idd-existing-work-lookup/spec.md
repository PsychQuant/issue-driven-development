## MODIFIED Requirements

### Requirement: A commit lookup for an issue SHALL use the bounded pattern

A step that looks for the commits that reference issue N SHALL run `git log -E --grep` with the pattern that `scripts/issue-ref.py --repo OWNER/REPO N` prints, where `OWNER/REPO` is the repository the issue lives in. The pattern is the rule of `scripts/lib/issuerefs.py` as a POSIX extended expression. On any line of the message it takes one of these two forms, and no third:

- `#N`, with nothing of A-Z, a-z, 0-9, `_`, `/` or `-` right before `#`;
- `OWNER/REPO#N` of that repository, in any letter case, with nothing of A-Z, a-z, 0-9, `_`, `.`, `/` or `-` right before `OWNER`.

In both no digit follows N. `#N` with any other repository in front is another issue. Without `--repo` the script SHALL print the pattern of `#N` alone.

`scripts/issue-ref.py` SHALL refuse anything that is not an issue number (1 to 9 digits, no leading zero) and a value of `--repo` that does not name a repository, the empty one included, with exit 2 and nothing on stdout. `HOST/OWNER/REPO` names `OWNER/REPO`. A step SHALL NOT run the lookup when the pattern could not be built, since an empty `--grep` matches every commit, and SHALL NOT go on with the pattern of `#N` alone when it does not know the repository. One call is made without a repository, `scripts/marketplace-members.py` without `--github-repo` (capability `distribution-detection`); no step makes it.

The steps are this closed list: `idd-update` Step 3, `idd-close` Step 1, Step 1.6 (with `scripts/close-final-state.py`, which reads its pattern as an extended expression) and Step 4.5, `idd-issue` Step 4.8, `idd-verify` Step 0.5, the evidence check of a reply by `idd-comment`, the report of `idd-all-chain`, `idd-report`, `idd-reorganize`, and `scripts/marketplace-members.py`, `scripts/ic-stale.py` and `scripts/no-repo-change.py`, which take the same pattern from the module. No step of the list is exempt. Commits are also told apart by evidence E6 of `scripts/check-existing-work.sh`, by `scripts/rest-queue.py`, `scripts/close-stage.py` and `scripts/spec-change.py`; those are not on the list, and this requirement does not say which commits they count.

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
| a message whose third line is `Refs #10` | yes |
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
| a message whose third line is `Refs acme/my.repo#20` | yes | no |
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

#### Scenario: idd-close does not know the repository

- **WHEN** the block of `idd-close` Step 1 or Step 1.6 runs with a repository that was not filled in
- **THEN** it stops before it searches the history, and says which value is missing
