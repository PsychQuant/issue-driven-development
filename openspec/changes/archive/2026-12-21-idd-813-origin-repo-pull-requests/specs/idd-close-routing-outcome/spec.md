## ADDED Requirements

### Requirement: Step 4.5 takes a merged pull request of origin's repository as the issue's pull request

When the issue has no pull request in its own repository and `origin` of the clone is another repository on github.com, the block of Step 4.5 SHALL ask `scripts/issue-prs.py --state merged` for the merged pull requests of that repository. A pull request there that declares the issue by the full form `OWNER/REPO#N` (a line outside a code fence that begins with `Refs`, `Closes`, `Fixes` or `Resolves`) SHALL give the outcome `merged`. One that only mentions the issue SHALL NOT.

When that lookup did not read the list whole or did not look at all (status `unread`, `cut` or `not-github`), "no pull request" is not known: the outcome `abandoned` SHALL NOT be written on it, as when the lookup in the issue's own repository fails. A commit that names the issue and is seen SHALL still give `merged`. The block SHALL print the helper's sentence on stderr after `routing outcome: `.

#### Scenario: the pull request was merged in the code repository

- **WHEN** the issue is closed from a clone of the code repository, whose merged pull request says `Refs <issue repository>#N`
- **THEN** the outcome recorded is `merged`

##### Example: a merged pull request of origin's repository

| origin's merged pull requests | a commit on origin's default branch names the issue | outcome |
| --- | --- | --- |
| one that says `Refs owner/repo#99` | no | `merged` |
| one that says `see owner/repo#99` | no | `abandoned` |
| one that says `Refs #99` | no | `abandoned` |
| the list cannot be read | no | none; `routing outcome not recorded: the merged pull requests of #99 could not be looked up …` |
| the list cannot be read | yes | `merged` |

- **GIVEN** the block of Step 4.5 as written, no pull request number from the caller, the issue in `owner/repo`, and an `origin` that stands for another repository on github.com
- **WHEN** the block runs under bash and zsh
- **THEN** the outcome is the one of the row
- **AND** with an `origin` that does not read as a repository the outcome is `abandoned`, as before
- **AND** with an `origin` on another host and no commit that names the issue no outcome is written, the line `routing outcome: the pull requests of origin (gitlab.example.test/code/r) were not looked at: it is not a repository on github.com` is printed, and a commit that names the issue still gives `merged`
