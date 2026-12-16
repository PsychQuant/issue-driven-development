## MODIFIED Requirements

### Requirement: Issue writes pass the gates and leave over REST

`scripts/gh-egress.sh` SHALL stay the one way an issue is created, commented on or edited, with its attestation, privacy, mention and empty-body gates and its exit codes. After the gates it SHALL dispatch `create`, `comment`, `edit` and `edit-comment` with `gh api` REST calls in every environment, through `scripts/lib/gh_egress_rest.py`, which nothing else calls. On success stdout SHALL be one line, the URL of the issue or comment; on failure stdout SHALL be empty and the exit code SHALL be that of the `gh` call that failed, or 1 when that is not between 1 and 9 or when GitHub's answer holds no URL. The body SHALL reach `gh` on stdin, never as an argument.

The wrapper SHALL read its arguments as the transport does, so that the gates see what is sent: every flag that takes a value takes the next argument as it is, whatever it looks like, and `-b=X` is `X`. With exit 14, and before any request, it SHALL refuse: a flag the transport does not support, more than one body, a missing title or body of `create`, an issue reference, repository or host that could change the REST path (`#`, `?`, a `.` or `..` part, a user part), a label that is not in the repository, and a milestone that is no open milestone. It SHALL also refuse an argument of `edit-comment` that is not one comment number, `--repo` or the body file, a label or assignee list that is not CSV as `gh` reads it, and a list with an empty name. A body file it cannot read SHALL be refused with exit 12, and so SHALL a device path, a FIFO, a directory, and a file with NUL bytes or text that is not UTF-8.

What is sent SHALL be what the gates scanned: the wrapper SHALL read a body file once, into a private copy that it scans, sends and removes. The gates SHALL give the same answer in every locale: a login directly after a letter outside ASCII is a mention. A body of white space and invisible characters SHALL count as empty. Every Python process of the wrapper SHALL run isolated from the working directory and `PYTHONPATH`, and SHALL still find the Markdown parser in the user's site-packages.

The repository and its host SHALL come from one source: `--repo` as `HOST/OWNER/REPO` or a URL, the issue URL, else `GH_REPO`, else the git remote that `gh` would take. The host SHALL be passed to `gh` whenever one of these names it; a bare `OWNER/REPO` means `gh`'s default host. A write for which no repository can be told SHALL be refused with exit 14. When GitHub answers a write with a redirect, or answers a change with the address of another repository, the wrapper SHALL ask for the present name of the repository and send the write once more to it, and SHALL fail when there is no other name; it SHALL NOT repeat a write that created something.

#### Scenario: an issue URL that points elsewhere

- **WHEN** `gh-egress.sh edit 'https://github.com/o/r#/issues/5' --remove-label bug` runs with a valid attestation
- **THEN** it exits 14 and `gh` is not called

##### Example: what the gates see is what is sent

| arguments after `--repo o/r` and a valid attestation | result |
| --- | --- |
| `create --title T --body "clean body" --label bug` | `POST repos/o/r/issues` with title, body and label; stdout is the issue URL |
| `create --title T --body x --project Roadmap` | exit 14, naming `--project`; no call |
| `create --title T --body x --label missing`, a label the repository does not have | exit 14; no issue is created |
| `comment 5 -b "--title=cc @victim"` | exit 11: the mention gate reads the value |
| `edit 5 --remove-label -b --body-file=F`, F holding a home path | exit 10: the file is the body, and it was read |
| `edit 5 --body "<a long text>" --body ""` | exit 14: one body |

- **GIVEN** a stand-in `gh` that records its calls
- **WHEN** `gh-egress.sh` runs with the arguments of the row
- **THEN** it does what the row says

##### Example: the copy that was scanned is sent

- **GIVEN** a body file that is rewritten, with a home path and a mention, after the last scan and before the request
- **WHEN** `create`, `comment`, `edit` or `edit-comment` runs with it
- **THEN** the request holds the bytes that were scanned, and the copy is gone afterwards

##### Example: which repository and host a write goes to

| `--repo` or issue | `GH_REPO` | remotes of the directory | the call |
| --- | --- | --- | --- |
| `github.com/o/r`, or an issue URL of `github.com` | — | — | `o/r`, `--hostname github.com` |
| none | — | `origin` at `git@ghe.example.com:o/r.git` | `o/r`, `--hostname ghe.example.com` |
| none | — | `origin` `me/fork` and `upstream` `o/r` | `o/r`; `me/fork` once `gh repo set-default` marked `origin` |
| none | `ghe2.example.com/a/b` | any | `a/b`, `--hostname ghe2.example.com` |
| none | — | none | exit 14; no call |

- **GIVEN** the state of the row
- **WHEN** `gh-egress.sh comment 5` runs there
- **THEN** it makes the call of the row

##### Example: a write to a renamed repository

| GitHub's answer for the old name `o/old` | result |
| --- | --- |
| HTTP 307 or 301 to a `create`, `comment`, `edit` or `edit-comment` | sent once more to `o/new`; one URL on stdout |
| the address of an issue of `o/new`, as when a change was followed as a read | sent once more to `o/new`, the label step of the same `edit` included |
| HTTP 307 while the repository still has the same name | exit 1 after one write |

- **GIVEN** a repository `o/old` that is now `o/new`
- **WHEN** a write names `o/old`
- **THEN** it ends as the row says

##### Example: code in the working directory is not run

- **GIVEN** a working directory with its own `json.py`, `pathlib.py`, `re.py`, `html.py` and `os.py`, with and without `PYTHONPATH` naming it
- **WHEN** each verb runs there
- **THEN** none of those files runs, and a body with a path of `~/.claude.json` is still refused

---
### Requirement: Scripts read GitHub with one REST helper

`check-existing-work.sh`, `check-diagnosis-readiness.sh`, `check-closed-without-summary.sh`, `process-attachments.sh` and `idd-worktree.sh` SHALL read issues, pull requests and repositories through `scripts/lib/gh-rest.sh`, and through `gh api` for what it does not offer. The close stage and rest mode keep `scripts/lib/ghread.py`, whose process runner the helper uses. The helper SHALL only read. It SHALL return the field names and shapes of `gh … --json`, SHALL read every page up to `--limit`, SHALL give every comment for `comments`, SHALL leave pull requests out of issue lists, SHALL refuse a pull request in `issue-view` unless `--allow-pr` is given, which `check-closed-without-summary.sh --issue` does so that a merged one keeps its answer (state `MERGED`, exit 2), SHALL name the repository's host to `gh` by the rule of the requirement "Issue writes pass the gates and leave over REST", SHALL read the comments of several issues side by side, at most eight at a time, and SHALL exit 2 for a wrong call, 1 when GitHub could not be read, with a `hint:` line when the cloud session has no access to the repository.

#### Scenario: a repository that is not attached to the session

- **WHEN** GitHub answers that access to the repository is not enabled for the session
- **THEN** the helper exits 1 and its stderr has a `hint:` line that says to attach the repository

##### Example: REST answers in the shape of gh --json

- **GIVEN** pull requests whose REST data has `head.ref` `idd/42-x`, `created_at` and a null `merged_at`, an issue with 150 comments, and two closed pull requests of which one was merged
- **WHEN** `pr-list`, `issue-view --json comments` and `pr-list --state merged` run
- **THEN** the first has `headRefName`, `createdAt` and `mergedAt`, the second 150 comments from two pages, the third only the merged pull request

##### Example: a pull request is not an issue

- **GIVEN** number 12, a merged pull request
- **WHEN** `issue-view 12` runs with `--json number,state` or with `--json comments`
- **THEN** it exits 1 and says that #12 is a pull request; with `--allow-pr` its state is `MERGED`

---
### Requirement: A cloud run ends at verified

In a cloud session `/idd-all #N` SHALL behave as if `--review` was given: it pushes its branch, opens the pull request, stops at verified and says that it never merges or closes there. `close-stage.py init` SHALL record every cloud run with review on, whatever `--review` says. `close-stage.py run`, `confirm-close`, `delete-branch` and `push` SHALL exit 3 in a cloud session with the reason, before they read GitHub or write anything, and `settle-merge` SHALL do so when a result is there that may record a merge.

A cloud run that ends in any way before Phase 5 pushed SHALL keep its commits with one shared step, `scripts/keep-commits.sh`: it pushes the branch of the issue and opens no pull request. This holds for an abort in Phase 2 or 3, a stop in Phase 4, a CI gate that did not pass in Phase 4.5, the meeting unwind with its manifest commit, and a stop of Phase 5 before its push. When a finding it stops on is a security finding, or the step is not told whether one is, it SHALL NOT push and SHALL say that the commits exist only in the container: they may hold a secret. It SHALL record the commit it withheld after a security finding in the git configuration of the clone, and it and Phase 5's own push SHALL refuse any push that would publish a commit withheld then, until the verify of the present commit, over all the commits of the branch, is clean, or the person says that they may be published. It SHALL NOT push a resumed branch whose commits verify has not judged. Outside a cloud session the step does nothing and prints nothing.

In a cloud session the answer 3 of the local CI gate (no command configured) SHALL be treated like 10 (remote), attended or not: the run pushes and opens its pull request, the remote CI decides, and the report says so. A new container never holds the untracked file that names the command.

#### Scenario: the review flag was lost

- **WHEN** `close-stage.py init --review no` runs in a cloud session
- **THEN** the run state has review on, and stderr says so

##### Example: a cloud run is recorded with review and cannot merge

| `close-stage.py` in a cloud session | result |
| --- | --- |
| `init --review no` | exit 0; the run state has `review: true` |
| `run` | exit 3, `stopped`; no result is written |
| `confirm-close` | exit 3, `not_confirmed` |
| `delete-branch` | exit 3, `skipped` |
| `push` | exit 3 |
| `settle-merge`, no result there | exit 0, `none` |
| `settle-merge`, a result that records a merge | exit 3, `unsettled` |

- **GIVEN** a cloud session
- **WHEN** the command of the row runs
- **THEN** it ends as the row says, with the reason when it exits 3, and GitHub was not asked

##### Example: a cloud run ends with an open pull request at verified

- **GIVEN** an attended cloud session, `pr_policy: never`, issue #7 with a Simple diagnosis, and a `gh` that refuses GraphQL
- **WHEN** the bash blocks of `idd-all` run in their order from Step 0.2 to Phase 6, each in a shell of its own, with a commit in Phase 3 and a clean Claude-only report in Phase 4
- **THEN** the branch is on origin, one pull request from it onto the default branch is open and says that the run never merges or closes and that verify was Claude-only, the issue is open, the default branch did not move, and no call was refused

##### Example: a fresh container without a CI command still ends with a pull request

- **GIVEN** an unattended cloud session in a clone without `.claude/.idd/local.json`
- **WHEN** the bash blocks of `idd-all` run in their order, with a commit in Phase 3 and a clean report in Phase 4
- **THEN** Phase 4.5 says that no command is configured and that the remote CI decides, the commit is on origin, and one pull request is open

##### Example: every early stop of a cloud run keeps its commits

| the run ends | branch on origin, cloud | branch on origin, local |
| --- | --- | --- |
| Phase 4, the issue became a meeting | yes | no |
| Phase 4.5, the command fails or the gate cannot run | yes | no |
| Phase 5, the issue became a meeting or its comments cannot be read | yes | no |
| the meeting unwind, with its manifest commit | yes | no |
| a security finding, or the step was not told | no; the line says where the commits are | no |

- **GIVEN** a branch `idd/7-x` with a commit that was not pushed
- **WHEN** the run ends as the row says
- **THEN** the branch is on origin or not as the row says, and there is no pull request

##### Example: withheld commits stay withheld until verify is clean or the person says so

| after a commit was withheld for a security finding, with one more commit on top | result |
| --- | --- |
| an early stop without a security finding | not pushed |
| Phase 5, no new verify report, a clean one of the older commit, or one of the last commit only | not pushed, no pull request |
| Phase 5, a clean report of the present commit over the whole branch | pushed, one pull request; the record is gone |
| the step, told that the person approved | pushed |

- **GIVEN** the state of the row in a cloud session
- **WHEN** the step or Phase 5 runs
- **THEN** it ends as the row says

---
### Requirement: A lost answer stops a cloud run

A bash block of `idd-all` SHALL stop, and not go on with a guess, when the shell state it depends on was lost or GitHub did not answer: Step 0.5 without the path, the default branch or the issue title, Step 0.6 without the mode or without the default branch it would return to, Phase 3a without the mode, Step 5.5 of `idd-implement` without an answer to whether its caller opens the pull request, and Phase 5 without the path, a branch of the issue, the default branch or the login of the session. Step 0.5 SHALL print the branch it made or took. In a cloud session Phase 5 SHALL refuse the path `direct-commit`. Names that come from the repository SHALL enter a request encoded and a `jq` program as values. In a cloud session Step 0.6 SHALL NOT degrade an unattended run without the ralph-loop plugin to direct-commit: it removes the branch it made and stops, with the install command. Where the `spectra` command is missing, the spec preflight SHALL give its usual answer, `install-spectra`, and the run stops there.

#### Scenario: GitHub answers with an error

- **WHEN** the request for the issue title fails and `gh api` prints the error body on stdout
- **THEN** Step 0.5 stops, and no branch is named after that text

##### Example: a step that lost its state or GitHub's answer stops

| block | what is missing | result |
| --- | --- | --- |
| Step 0.5 | the default branch, or the issue title | stops; no branch is made |
| Step 0.6, cloud | the ralph-loop plugin | stops; back on the default branch, the empty branch removed |
| Step 0.6, local | the ralph-loop plugin | degrades to `(direct-commit, attended)` |
| Step 0.6 | the ralph-loop plugin, and the default branch cannot be read | stops; does not degrade |
| Step 0.6 | the path | stops |
| Step 0.6 | the ralph-loop plugin, and the name of the issue's branch while it is checked out | stops; does not degrade |
| Step 0.5, making the branch | the path | stops; no branch is made and the block does not end with 0 |
| Phase 3a | the path or the interaction | stops; `idd-implement` is not called |
| Step 5.5 of `idd-implement` | whether the arguments hold `--pr-by-caller` | stops; nothing is pushed |
| Phase 5 | the path | stops; says that nothing was pushed |
| Phase 5 | the branch: empty, or the default branch with commits on it | stops; the default branch on origin did not move |
| Phase 5, cloud | nothing: the path is `direct-commit` | stops |
| Phase 5 | the login of the session (`GET user` fails) | stops; no second pull request |
| Phase 5 | the default branch cannot be read | stops; no pull request |

- **GIVEN** the state of the row
- **WHEN** the block runs
- **THEN** it ends as the row says

##### Example: without Spectra the run stops with the contract's message

- **GIVEN** a cloud session, write access to the repository, and no `spectra` on the PATH
- **WHEN** the preflight block of the spec wrapper and that of `idd-all` run
- **THEN** both print `install-spectra` and the contract's message, not that the permission could not be read
