## MODIFIED Requirements

### Requirement: Step 4.6 mandatory auto-delegation from /idd-issue

`/idd-issue` Step 4.6 SHALL auto-delegate to `/idd-clarify $NEW_ISSUE_NUMBER --repo $GITHUB_REPO` after the issue is created and before Step 4.7 Sister Sweep, unless `--multi-finding` mode is active. This delegation SHALL be mandatory (not advisory) per #135 v4 design D2. Failure of `/idd-clarify` SHALL NOT silently bypass — when the user can write to the repository of the issue, `/idd-issue` SHALL emit a deferred placeholder row into the issue body so downstream `/idd-diagnose` Step 0.5 gate catches the gap. When the user cannot write to that repository, neither the `### Clarity Surface` block nor the placeholder is written into the body (capability `third-party-target`, requirement "The Clarity Surface stays out of an issue the user cannot write to"); `/idd-issue` then says in its output that the Clarity step did not complete.

#### Scenario: Auto-delegation succeeds

- **WHEN** `/idd-issue` creates issue #50 with a text-based source in a repository the user can write to
- **THEN** `/idd-issue` Step 4.6 SHALL invoke `/idd-clarify #50 --repo <that repository>` automatically, and the resulting `### Clarity Surface` block SHALL appear in the issue body

#### Scenario: Auto-delegation skipped in multi-finding mode

- **WHEN** `/idd-issue source.docx` triggers multi-finding mode (≥2 findings detected)
- **THEN** Step 4.6 SHALL NOT auto-delegate (per #135 v4 design D3 — cost prevention to avoid N × prompt multiplication)

##### Example: the delegation passes the repository of the issue

- **GIVEN** the Step 4.6 block of `idd-issue`
- **WHEN** its Skill call is read
- **THEN** the arguments are the new issue number followed by `--repo $GITHUB_REPO`

## ADDED Requirements

### Requirement: idd-clarify takes the repository of the issue from --repo

`/idd-clarify` Step 1 SHALL read `--repo VALUE` and `--repo=VALUE` under bash and zsh, and SHALL stop with exit code 64 when the flag has no value. When `--repo` was given, Step 2 SHALL take the repository from it through `scripts/target-place.py name`, SHALL NOT read the configuration or the `origin` of the current directory, and SHALL NOT require the current directory to be a git repository; a value that is not a repository SHALL stop the skill. Without `--repo`, Step 2 resolves the repository from the current directory as before, and a directory that is not a git repository still stops it.

#### Scenario: an issue of another repository, from a clone of an unrelated one

- **WHEN** `/idd-clarify #422 --repo o/r` runs in a clone of `x/y`
- **THEN** issue 422 of `o/r` is read, and issue 422 of `x/y` is neither read nor written

##### Example: --repo names the repository of the issue

| arguments, current directory | result |
| --- | --- |
| `#8 --repo o/r` | Step 1: `NUMBER=8`, `REPO_FLAG=o/r` |
| `--repo=o/r #8` | Step 1: the same |
| `#8 --status resolved=1,ok --repo o/r` | Step 1: `REPO_FLAG=o/r`, `STATUS_ACTION=resolved` |
| `#8 --cwd /x` | Step 1: `REPO_FLAG` empty, `CWD_FLAG=/x` |
| `#8 --repo`, or `--repo= #8` | Step 1 stops with 64 and an `ABORT` line |
| `--repo them/up`, a folder that is not a git repository | Step 2: the repository is `them/up` |
| `--repo them/up`, a clone of `mine/other` | Step 2: the repository is `them/up` |
| `--repo 'not a repo'` | Step 2 stops |
| no `--repo`, a folder that is not a git repository | Step 2 stops with "not a git repo", as before |
| no `--repo`, a clone of `mine/other` | Step 2: the repository is `mine/other`, as before |

- **GIVEN** the row
- **WHEN** the block of the step runs, in bash, in `/bin/bash` 3.2 and in zsh
- **THEN** the result is the one of the row
