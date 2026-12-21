# repo-current-name Specification

## Purpose

TBD - created by archiving change 'idd-683-search-under-current-repo-name'. Update Purpose after archive.

## Requirements

### Requirement: A search by repository name uses the repository's current name

A step that searches issues, pull requests or Discussions of a repository by its name (`gh issue list --search`, `gh pr list --search`, `gh search issues`, and a GraphQL `search` whose query holds `repo:<name>`) SHALL first run `scripts/repo-current.py --repo <name>`, in the same Bash call, and search under the name that command prints. The command reads `full_name` of `GET repos/<name>` over REST and has only these three outcomes, all with exit status 0:

| outcome | stdout | stderr |
| --- | --- | --- |
| the name is current (letter case is not a difference) | the name as it was given | nothing |
| the name changed (the repository was renamed or transferred) | the current name, with the host in front when the given name had one | one line that begins with `ℹ` and gives both names |
| the name cannot be read (the request fails, or the answer has no usable `full_name`) | the name as it was given | one line that begins with `⚠`, saying that the name was not checked and that a search under it may find nothing |

The command SHALL NOT be silent when it could not read the name. A usage error (no name, an empty or malformed one) is exit status 2 with nothing on stdout. A caller SHALL keep the name it has when the command prints nothing. The line on stderr SHALL be passed on to the person. The config file SHALL NOT be rewritten with the new name.

The steps that search are a closed list, kept in `references/config-protocol.md`; a new search by repository name SHALL be added to that list and wired in the same change: `idd-issue` multi-finding Step 2a, `idd-find` Step 2 (which `idd-ask` uses), `idd-list` Step 2 and Step 2.7, `idd-reorganize` Step 2, `idd-close` Step 1.55, `idd-report` (the pull-request search, and Step 6, which looks for a Discussion that already holds the report), `idd-ask` Step 2 (the Discussion reader's `search`), `idd-verify` Step 0.5 (the input auto-detect) and Step 5b (`scripts/followup-ledger.py pending`, which does not search when the name cannot be read and answers `unknown`), and the references `pr-flow.md`, `pr-issue-matching.md`, `discussions-intake.md`, `ic-r011-checkpoint.md` and `discussion-capture.md`. Two references that show the pull-request search of that auto-detect without a repository name, `usecase-routing.md` and `external-agent-delegation.md`, are not wired, and `references/config-protocol.md` SHALL say so as open work, not as an exemption.

#### Scenario: a duplicate check after the repository was transferred

- **WHEN** `idd-issue` looks for an existing issue of a finding, and the configured name is the one the repository had before it was transferred
- **THEN** the search runs under the current name and finds the existing issue, and the person is told that the name changed

#### Scenario: the current name cannot be read

- **WHEN** the request for the repository fails
- **THEN** the search runs under the name in hand, and a warning says that the name was not checked

##### Example: the three outcomes of repo-current.py

| given name | GitHub's answer | stdout | stderr |
| --- | --- | --- | --- |
| `n/new` | `full_name` is `n/new` | `n/new` | nothing |
| `o/same` | `full_name` is `O/Same` | `o/same` | nothing |
| `o/old` | `full_name` is `n/new` | `n/new` | one `ℹ` line with `o/old` and `n/new` |
| `github.com/o/old` | `full_name` is `n/new` | `github.com/n/new` | one `ℹ` line |
| `o/gone` | HTTP 404 | `o/gone` | one `⚠` line |
| `o/down` | HTTP 502 | `o/down` | one `⚠` line with gh's reason |
| `o/odd` | `full_name` is not a repository name | `o/odd` | one `⚠` line |
| `o/list`, `o/text` | a JSON list; text that is not JSON | the given name | one `⚠` line |
| empty, missing, `no slash` | no request | nothing | a usage message; exit status 2 |

- **GIVEN** a `gh` that answers as the row says
- **WHEN** `repo-current.py --repo <given name>` runs
- **THEN** stdout and stderr are those of the row, and the exit status is 0 unless the row says otherwise

##### Example: a duplicate search after a transfer

- **GIVEN** a repository transferred from `o/old` to `n/new`, a `gh` whose search answers an empty list under `o/old` and one issue under `n/new`, and `GITHUB_REPO=o/old`
- **WHEN** the Step 2a block of `idd-issue` and the Step 2 block of `idd-find` run as written, in bash and in `/bin/bash` 3.2
- **THEN** each search goes to `n/new` and returns the issue, and stderr has the `ℹ` line
- **AND** the same blocks without the `repo-current.py` line get the empty list, with exit status 0
- **AND** when `repo-current.py` cannot be run, the Step 2a block still searches, under `o/old`

##### Example: the files that search

- **GIVEN** the files under the plugin's `skills`, `references`, `rules`, `scripts` (tests aside) and `hooks` that contain a search by flag (`--search`, `gh search issues`) or a search that holds the name in its query (GraphQL `search(query:`, a `repo:` qualifier built from a variable, the REST path `search/issues`, the Discussion reader's `search` command)
- **WHEN** the `repo-current-name` suite runs
- **THEN** each of them is on the list of wired files and contains `scripts/repo-current.py`, or is on the list of files that are not wired, which gives the reason for each
- **AND** a file on neither list fails the suite, and so does a list entry that no longer names a search

##### Example: a report that is already a Discussion

- **GIVEN** Step 6 of `idd-report`, whose search string is `repo:<name> <report title>`
- **WHEN** the block is read
- **THEN** the line that runs `repo-current.py` stands before the search, in the same block, and outside the marked snippet that holds only the `gh api graphql` call


<!-- @trace
source: idd-803-input-detection-current-name
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/plugin-dirs.py
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/repo-current-name/test.sh
  - plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh
  - plugins/issue-driven-dev/scripts/tests/reply-calibrate-header/test.sh
-->

---
### Requirement: idd-verify finds the pull request of an issue after a rename

When `idd-verify` looks for an open pull request of the issue because no input source was given, it SHALL take the repository's current name first and SHALL name the repository in the search, so that a git remote with the old name does not turn "found nothing" into "there is none".

#### Scenario: The remote still has the old name

- **GIVEN** a repository that was transferred, and a clone whose remote URL has the old name
- **WHEN** `idd-verify #7` detects its input
- **THEN** the search runs under the current name and the open pull request is found

##### Example: the pull request of an issue after a transfer

| Name in hand | Name searched | Found |
| --- | --- | --- |
| `o/old`, transferred to `n/new` | `n/new` | the open pull request |

<!-- @trace
source: idd-803-input-detection-current-name
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/references/config-protocol.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/plugin-dirs.py
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/repo-current-name/test.sh
  - plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh
  - plugins/issue-driven-dev/scripts/tests/reply-calibrate-header/test.sh
-->