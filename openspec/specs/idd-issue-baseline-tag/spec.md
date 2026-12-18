# idd-issue-baseline-tag Specification

## Purpose

TBD - created by archiving change 'idd-645-baseline-tag-in-issue-repo'. Update Purpose after archive.

## Requirements

### Requirement: The baseline tag is made in the repository of the issue

Step 3.6 of `idd-issue` SHALL make the baseline tag in the repository the issue was created in (`$GITHUB_REPO`; in group mode the repository of the primary issue, which Step 3.G assigns to `$GITHUB_REPO` together with the primary's number). `scripts/baseline-tag.py place` decides how, and there are only these two cases; no third case is derived from them:

| answer | condition | what Step 3.6 does |
| --- | --- | --- |
| `cwd` | the current directory is inside a git work tree, and every destination of the remote Step 3.6 fetches from and pushes to names the repository of the issue (letter case aside, with or without `.git`). That remote is `auto_tag.push_remote`, `origin` when it is not set; Step 3.6 passes it as `place --remote`. Its destinations are the URL written for it (`remote.<name>.url`) and every push URL written for it (`remote.<name>.pushurl`) | the git path, unchanged: fetch the default branch from `push_remote`, tag the fetched commit, push the tag to `push_remote` |
| `api` | every other case: the directory is not inside a git work tree; there is no remote of that name, or it has no URL or more than one; a destination is not the URL of a repository on a GitHub host; a destination names another repository or another host; the remote's name is empty, begins with `-` or holds whitespace | no tag is made in the current directory, nothing is pushed, and the tags of the current directory are not read; `scripts/baseline-tag.py remote` creates the tag through the REST API in the repository of the issue, on the commit its default branch points to |

When `place` gives no answer, Step 3.6 SHALL make no tag anywhere. In the `api` case a tag that already exists in the repository of the issue SHALL be left as it is and reported as a skip. A failure in the `api` case (the repository or its default branch cannot be read, the create is refused, the tag name is not one the script sends) SHALL NOT stop `idd-issue`: Step 3.6 prints a line that begins with `⚠ auto_tag baseline:` and goes on, and the Step 5 report SHALL say that no baseline tag was made, with the reason. A name read from GitHub SHALL enter a request path encoded. Tracking issues of a group get no tag.

#### Scenario: an issue filed in another repository with --target

- **WHEN** `idd-issue --target o/r` runs in a clone of `x/y` and creates issue 42
- **THEN** `idd-42-baseline` exists in `o/r` on the commit its default branch points to, the clone of `x/y` has no new tag, and nothing was pushed to `x/y`

#### Scenario: an issue filed in the repository of the current clone

- **WHEN** `idd-issue` runs in a clone whose `origin` is `o/r` and creates issue 50 in `o/r`
- **THEN** the tag is made with git on the commit fetched from `push_remote` and pushed there, as before

##### Example: the issue is in another repository than the clone

- **GIVEN** a clone whose `origin` is written as `https://github.com/x/y.git`, and an issue 42 of `o/r`
- **WHEN** the Step 3.6 block runs in that clone, in bash, in `/bin/bash` 3.2 and in zsh
- **THEN** the clone has no tag, its remote has no tag, one `POST repos/o/r/git/refs` was sent with `ref=refs/tags/idd-42-baseline` and the commit of `o/r`'s default branch, and no `gh repo view` was called
- **AND** when the clone already has its own `idd-42-baseline`, the tag is still created in `o/r` and the local tag does not move

##### Example: a directory that is no clone of the issue's repository

| current directory | result |
| --- | --- |
| not a git repository | the tag is created through the API; no repository appears in the directory |
| a clone without a remote `origin` | the tag is created through the API; the clone has no tag |
| a clone whose `origin` is on another host | the tag is created through the API; the clone has no tag |

- **GIVEN** the directory of the row and an issue of `o/r`
- **WHEN** the Step 3.6 block runs there
- **THEN** the result is the one of the row

##### Example: the tag is already in the issue's repository

- **GIVEN** `o/r` already has `refs/tags/idd-46-baseline`
- **WHEN** the Step 3.6 block runs for issue 46 from a clone of another repository
- **THEN** no create is sent, and the output says the tag already exists and is skipped
- **AND** when the lookup found no tag but the create answers HTTP 422 "Reference already exists", the output is the same skip and no warning

##### Example: the API fails

| what fails | result |
| --- | --- |
| reading the repository | exit status 0, the `⚠ auto_tag baseline:` line, no tag in the clone, nothing pushed |
| reading the default branch | the same |
| the create (HTTP 403) | the same, and gh's reason is shown |
| the lookup of the tag (HTTP 502) | the same, and no create is sent |
| the tag name has a space | the same, and no request is sent |

- **GIVEN** an issue of `o/r`, a clone of another repository, and the failure of the row
- **WHEN** the Step 3.6 block runs
- **THEN** the result is the one of the row

##### Example: the clone is of the issue's repository

- **GIVEN** a clone whose `origin` is written as `https://github.com/o/r.git`, with a local commit that is not pushed, and an issue 50 of `o/r`
- **WHEN** the Step 3.6 block runs
- **THEN** the clone and its remote have `idd-50-baseline` on the remote's commit, the unpushed commit is not part of it, and no REST request was sent
- **AND** when `baseline-tag.py` cannot be run, there is no tag in the clone, nothing is pushed, and the output has the `⚠ auto_tag baseline:` line

##### Example: which origin counts as the issue's repository

| URL written for `origin` | issue's repository | answer |
| --- | --- | --- |
| `https://github.com/o/r.git`, `https://github.com/o/r`, `https://github.com/O/R.git`, `git@github.com:o/r.git`, `ssh://git@github.com/o/r.git`, `https://user@github.com/o/r.git`, `https://www.github.com/o/r` | `o/r` | `cwd` |
| `https://github.com/o/other.git`, `https://github.com/x/r.git`, `https://ghe.example.invalid/o/r.git`, `https://github.com/o/r/extra.git`, a local path, text that is no URL | `o/r` | `api` |
| `https://github.com/o/r.git` | `github.com/o/r` | `cwd` |
| `https://github.com/o/r.git` | `ghe.example.invalid/o/r` | `api` |
| `https://ghe.example.invalid/o/r.git`, with `GH_HOST=ghe.example.invalid` | `o/r` | `cwd` |

- **GIVEN** a clone whose `origin` is written as in the row
- **WHEN** `baseline-tag.py place --repo <issue's repository>` runs in it
- **THEN** it prints the answer of the row and exits 0

##### Example: the fetch and push destinations decide

A clone whose `origin` is written `https://github.com/o/r.git`; the issue's repository is `o/r`.

| Remotes of the clone | `place` is asked about | answer |
| --- | --- | --- |
| `origin` only | nothing (`origin`) | `cwd` |
| `origin` only | `--remote origin` | `cwd` |
| a second remote `up` written `https://github.com/o/other.git` | `--remote up` | `api` |
| the same | `--remote nosuch` | `api` |
| the same | `--remote=-x` | `api` |
| `up` written `https://github.com/o/r.git` | `--remote up` | `cwd` |
| `origin` with `pushurl` `https://github.com/o/other.git` | nothing | `api` |
| `origin` with `pushurl` `https://github.com/o/r.git` | nothing | `cwd` |
| `origin` with two `pushurl` values, `o/r` and `o/mirror` | nothing | `api` |

The block of Step 3.6 SHALL call `place --repo "$GITHUB_REPO" --remote "$PUSH_REMOTE"`.

<!-- @trace
source: idd-645-fix2
updated: 2026-12-18
code:
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/baseline-tag.py
tests:
  - plugins/issue-driven-dev/scripts/tests/edit-run/test.sh
  - plugins/issue-driven-dev/scripts/tests/baseline-tag-target/test.sh
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
-->