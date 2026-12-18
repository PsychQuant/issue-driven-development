# cloud-session-runtime Specification

## Purpose

Defines how IDD recognises a Claude Code cloud session, how it reaches GitHub there without GraphQL, and where a run in such a session stops.

## Requirements

### Requirement: Two environment variables say what a cloud session is

The plugin SHALL decide whether it runs in a Claude Code cloud session, and whether a person attends it, from the environment only. `idd_is_cloud_session` of `scripts/lib/cloud-session.sh` SHALL succeed exactly when `CLAUDE_CODE_REMOTE` is the string `true`; `idd_cloud_interaction` SHALL print `attended` exactly when `CLAUDE_CODE_SESSION_ATTENDED` is the string `1`, and `unattended` otherwise, an unset variable included. `scripts/lib/cloudsession.py` SHALL make the first decision the same way for Python code. Nothing SHALL infer a cloud session from a GitHub error. Unattended is the safe answer because the questions of an attended run never time out.

#### Scenario: a session nobody attends

- **WHEN** `CLAUDE_CODE_REMOTE` is `true` and `CLAUDE_CODE_SESSION_ATTENDED` is not set
- **THEN** the session is a cloud session and the interaction is `unattended`

##### Example: which values mean a cloud session

| `CLAUDE_CODE_REMOTE` | `CLAUDE_CODE_SESSION_ATTENDED` | session | interaction |
| --- | --- | --- | --- |
| `true` | `1` | cloud | `attended` |
| `true` | unset, `0` or `true` | cloud | `unattended` |
| unset, empty, `1`, `TRUE` or `false` | `1` | local | `attended` |

- **GIVEN** the values of the row
- **WHEN** the bash helper and the Python helper are asked
- **THEN** both give the session of the row, and the bash helper its interaction

---
### Requirement: Issue writes pass the gates and leave over REST

`scripts/gh-egress.sh` SHALL stay the one way an issue is created, commented on or edited, with its attestation, privacy, mention and empty-body gates and its exit codes. After the gates it SHALL dispatch `create`, `comment`, `edit` and `edit-comment` with `gh api` REST calls in every environment, through `scripts/lib/gh_egress_rest.py`, which nothing else calls. On success stdout SHALL be one line, the URL of the issue or comment; on failure stdout SHALL be empty and the exit code SHALL be that of the `gh` call that failed, or 1 when that is not between 1 and 9 or when GitHub's answer holds no URL. The body SHALL reach `gh` on stdin, never as an argument.

The wrapper SHALL read its arguments as the transport does, so that the gates see what is sent: every flag that takes a value takes the next argument as it is, whatever it looks like, and `-b=X` is `X`. With exit 14, and before any request, it SHALL refuse: a flag the transport does not support, more than one body, a missing title or body of `create`, an issue reference, repository or host that could change the REST path (`#`, `?`, a `.` or `..` part, a user part), a label that is not in the repository, and a milestone that is no open milestone. It SHALL also refuse an argument of `edit-comment` that is not one comment number, `--repo` or the body file, a label or assignee list that is not CSV as `gh` reads it, and a list with an empty name. A body file it cannot read SHALL be refused with exit 12, and so SHALL a device path, a FIFO, a directory, and a file with NUL bytes or text that is not UTF-8.

What is sent SHALL be what the gates scanned: the wrapper SHALL read a body file once, into a private copy that it scans, sends and removes. The gates SHALL give the same answer in every locale: a login directly after a letter outside ASCII is a mention. A body of white space and invisible characters SHALL count as empty. Every Python process of the wrapper SHALL run isolated from the working directory and `PYTHONPATH`, and SHALL still find the Markdown parser in the user's site-packages.

The repository and its host SHALL come from one source: `--repo` as `HOST/OWNER/REPO` or a URL, the issue URL, else `GH_REPO`, else the git remote that `gh` would take. The host SHALL be passed to `gh` whenever one of these names it; a bare `OWNER/REPO` means `gh`'s default host. A write for which no repository can be told SHALL be refused with exit 14. When the remote `gh` would take names no repository, or a host `gh` has no login for, and another remote does name one, the call SHALL be refused instead of going to that other remote.

Before its first write the wrapper SHALL read what it is about to change (the repository for `create`, the issue or the comment otherwise) and SHALL send every write to the repository name in that answer, because GitHub redirects a write for a renamed repository and the write is lost. When the read fails or gives no address, nothing SHALL be written. `edit` SHALL refuse a pull request, and `comment` SHALL accept one; an issue that was moved to another repository under another number SHALL be refused. When GitHub leaves out an assignee that was asked for, stderr SHALL name that login, and the exit code SHALL stay 0, because the issue was written.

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
| none | — | `origin` at `git@work:o/r.git`, where ssh resolves `work` to `github.com`, alone or beside another remote | `o/r`, `--hostname github.com` |
| none | — | `origin` at a path or an unknown host, beside a remote at `github.com` | exit 14; no call |
| none | — | none | exit 14; no call |

- **GIVEN** the state of the row
- **WHEN** `gh-egress.sh comment 5` runs there
- **THEN** it makes the call of the row

##### Example: a write to a renamed repository

- **GIVEN** a repository `o/old` that is now `o/new`: a read follows the redirect, and a write to the old name changes nothing
- **WHEN** `create`, `comment 7`, `edit 7`, `edit 7 --add-label x` or `edit-comment 9` names `o/old`
- **THEN** every write goes to `o/new` and stdout is one URL; when the read shows issue 7 as `o/new` #31, the call exits 14 and nothing is written

##### Example: what is read before a write

| call | what the read gives | result |
| --- | --- | --- |
| `edit 7`, text or labels | a pull request | exit 14; nothing written |
| `comment 7` | a pull request | written |
| `edit`, `create` | the read fails | exit 1; nothing written |
| `edit`, `comment` | no address | exit 1; nothing written |

- **GIVEN** the answer of the row
- **WHEN** the call runs
- **THEN** it ends as the row says

##### Example: an assignee GitHub leaves out is named

| asked | assigned in the answer | stderr |
| --- | --- | --- |
| `create --assignee Bob,eve` | `bob` | names `eve` |
| `create --assignee Bob` | `bob` | nothing |
| `edit 7 --add-assignee bob,eve` | `amy` | names `bob` and `eve` |

- **GIVEN** the answer of the row
- **WHEN** the call runs
- **THEN** it exits 0, stdout is the URL, and stderr is as the row says

##### Example: code in the working directory is not run

- **GIVEN** a working directory with its own `json.py`, `pathlib.py`, `re.py`, `html.py` and `os.py`, with and without `PYTHONPATH` naming it
- **WHEN** each verb runs there
- **THEN** none of those files runs, and a body with a path of `~/.claude.json` is still refused


<!-- @trace
source: idd-416-fix3
updated: 2026-12-17
code:
  - plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/gh-rest.sh
  - plugins/issue-driven-dev/scripts/lib/gh_rest.py
  - plugins/issue-driven-dev/scripts/keep-commits.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-rest/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/fake-gh.py
-->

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
### Requirement: Nothing on the path of a cloud run needs GraphQL

Every GitHub call that `/idd-all #N` makes in a cloud session from its own bash blocks, from the spec wrapper's blocks and from the plugin's scripts SHALL be a REST call to a repository of the session. In the other skills of the path (`idd-issue`, `idd-diagnose`, `idd-plan`, `idd-implement`, `idd-verify`, `idd-update`, `idd-clarify`) and in `idd-list` the porcelain stays as it is: each SHALL carry one runtime note that points to `references/claude-code-remote-tools.md`, and that reference SHALL map every porcelain form, and every field, that their bash blocks use. The helpers of the close stage SHALL refuse a `gh` call that needs GraphQL in a cloud session before it is sent, with that reason.

`close-stage.py gate` SHALL read whether the verify report is hidden from the `minimized` field of the comment REST returns when it runs in a cloud session, and from GraphQL otherwise. An answer without that field SHALL make the result `unparseable`.

#### Scenario: a call that was not ported

- **WHEN** a bash block of `idd-all` that runs in a cloud session gains a `gh issue view` call
- **THEN** the cloud-session suite fails

##### Example: every script of the path answers over REST

- **GIVEN** a cloud session and a `gh` that answers REST and refuses porcelain, GraphQL and search with GitHub's 403
- **WHEN** the existing-work, readiness, attachment, summary, worktree and CI scripts, `gh-egress.sh` with `create`, `comment` and `edit`, and `close-stage.py` with `init`, `place`, `gate`, `next`, `rest-review` and `pr-check` run for an issue
- **THEN** each gives its usual answer, and none of their calls was refused

##### Example: a hidden verify report does not read clean

| `minimized` of the report | the gate |
| --- | --- |
| `null` | `clean` |
| `{"reason": "outdated"}` | `unparseable`, hidden on GitHub |
| the field is not there | `unparseable`, it could not tell |

- **GIVEN** a cloud session and a clean verify report
- **WHEN** `close-stage.py gate` reads it
- **THEN** it answers as the row says

##### Example: the skills and the reference agree

- **GIVEN** the skills, the spec wrapper, the reference, `gh_rest.py` and `gh_egress_rest.py`
- **WHEN** they are compared
- **THEN** no bash block of `idd-all` or of the spec wrapper that runs in a cloud session has porcelain; the reference maps every porcelain form and field of the other skills, and lists the fields and flags the code has; nine skills have the runtime note and four the stop note

---
### Requirement: A cloud run ends at verified

In a cloud session `/idd-all #N` SHALL behave as if `--review` was given: it pushes its branch, opens the pull request, stops at verified and says that it never merges or closes there. `close-stage.py init` SHALL record every cloud run with review on, whatever `--review` says. `close-stage.py run`, `confirm-close`, `delete-branch` and `push` SHALL exit 3 in a cloud session with the reason, before they read GitHub or write anything, and `settle-merge` SHALL do so when a result is there that may record a merge.

A cloud run that ends in any way before Phase 5 pushed SHALL keep its commits with one shared step, `scripts/keep-commits.sh`: it pushes the branch of the issue and opens no pull request. It SHALL find that nothing has to be kept only when origin itself says that it has the branch at its present commit, or that the commit is in its default branch; a tracking ref is no proof, and when origin does not answer it pushes. This holds for an abort in Phase 2 or 3, a stop in Phase 4, a CI gate that did not pass in Phase 4.5, the meeting unwind with its manifest commit, and a stop of Phase 5 before its push. When a finding it stops on is a security finding, or the step is not told whether one is, it SHALL NOT push and SHALL say that the commits exist only in the container: they may hold a secret. After a security finding it SHALL record in the git configuration of the clone that the branch is withheld, and while that record is there it and Phase 5's own push SHALL refuse every push of the branch, whatever its history is by then. Only two things clear the record: the gate of the close stage answers `settled` for the present commit (clean, not degraded, nothing for a person to settle), or the person says that the commits may be published. Because a cloud verify is degraded, in a cloud session only the person clears it. Outside a cloud session the step does nothing and prints nothing.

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

##### Example: a withheld branch stays withheld until a complete clean verify or the person clears it

| after the branch was withheld for a security finding | result |
| --- | --- |
| an early stop that says `no` or `unverified`, also after the commit was amended | not pushed |
| Phase 5 without a new report, with a clean but degraded one, or with a complete one of an older commit | not pushed, no pull request |
| Phase 5 with a complete clean report of the present commit | pushed, one pull request; the record is gone |
| the step, told that the person approved | pushed |

- **GIVEN** the state of the row in a cloud session
- **WHEN** the step or Phase 5 runs
- **THEN** it ends as the row says


<!-- @trace
source: idd-416-fix3
updated: 2026-12-17
code:
  - plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/gh-rest.sh
  - plugins/issue-driven-dev/scripts/lib/gh_rest.py
  - plugins/issue-driven-dev/scripts/keep-commits.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-rest/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/fake-gh.py
-->

---
### Requirement: What a cloud session cannot run is refused at the start

In a cloud session `rest-queue.py args` SHALL answer `refuse`, with the reason and what to do instead, for a call that means rest mode and for one with `--in-chain`; every other subcommand of `rest-queue.py` SHALL exit 3 with the reason and change nothing. `idd-find`, `idd-ask`, `idd-report` and `idd-discuss` SHALL carry a note that makes them stop there and say why, and `scripts/lib/discussions_api.py` SHALL refuse before it starts `gh`.

#### Scenario: no issue number in a cloud session

- **WHEN** a user calls `/idd-all` without an argument in a cloud session
- **THEN** the run ends with the reason and names `/idd-all #N` and a local session as what to do

##### Example: rest mode and --in-chain are refused at the first step

| arguments | `args` answers |
| --- | --- |
| none, `rest`, or `--review` alone | `refuse`, naming `/idd-all #N` |
| `#7 --in-chain` | `refuse`: the commits are lost with the container |
| `#7`, `#7 --no-pr`, `#7 #9` | `other` |

- **GIVEN** a cloud session
- **WHEN** `rest-queue.py args --` runs with the arguments of the row
- **THEN** it answers as the row says; `start`, `next` and `list` exit 3 with the reason; and GitHub was not asked

##### Example: Discussions are refused before any request

- **GIVEN** a cloud session
- **WHEN** a method of `discussions_api.GitHub` that needs GraphQL is called
- **THEN** it raises the module's error, which names GraphQL and the cloud session, and no process is started

---
### Requirement: A lost answer stops a cloud run

A bash block of `idd-all` SHALL stop, and not go on with a guess, when the shell state it depends on was lost or GitHub did not answer: Step 0.5 without the path, the default branch or the issue title, Step 0.6 without the mode or without the default branch it would return to, Phase 3a without the mode, Step 5.5 of `idd-implement` without an answer to whether its caller opens the pull request, and Phase 5 without the path, a branch of the issue, the default branch or the login of the session. Step 0.5 SHALL print the branch it made or took. In a cloud session Phase 5 SHALL refuse the path `direct-commit`. Names that come from the repository SHALL enter a request encoded and a `jq` program as values. In a cloud session Step 0.6 SHALL NOT degrade an unattended run without the ralph-loop plugin to direct-commit: it removes the branch it made and stops, with the install command. Where Spectra's command (`spectra` or `spxa`) is missing, the spec preflight SHALL give its usual answer, `install-spectra`: an unattended run stops there, and an attended run may install `spxa` with npm as the spec contract states. In a cloud session with write access Step 0.35 SHALL say so beforehand, as a warning.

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

##### Example: a cloud run without Spectra says at Step 0 where it will stop

- **GIVEN** a cloud session without the `spectra` command
- **WHEN** Step 0.35 runs for a repository you can write to, and for one you cannot
- **THEN** the first prints that an unattended run will diagnose the issue and then stop at the spec stage and that an attended run with Node.js 22.14 or newer and npm can install the command, without naming `brew`, and goes on; the second prints nothing


<!-- @trace
source: idd-416-fix3
updated: 2026-12-17
code:
  - plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/gh-rest.sh
  - plugins/issue-driven-dev/scripts/lib/gh_rest.py
  - plugins/issue-driven-dev/scripts/keep-commits.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-rest/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/fake-gh.py
-->

---
### Requirement: Verify in a cloud session is Claude-only and says so

In a cloud session `idd-verify` SHALL NOT start the Codex leg, on either backend, and SHALL NOT resolve codex-pro. The report SHALL say `Codex leg not run — cloud session (degraded: Claude-only)` in its engine line and under Process Gaps, and the number of reviewers it names SHALL count the Claude reviewers only. The missing leg is not a finding by itself. `--engine codex` SHALL stop. Outside a cloud session nothing changes.

#### Scenario: a verify report made in the cloud is read later

- **WHEN** a close stage in a local session reads a report with that Process Gaps line
- **THEN** it treats the verify as degraded and does not merge on it

##### Example: the report of a cloud verify names the missing leg

- **GIVEN** `skills/idd-verify/SKILL.md`
- **WHEN** its backend resolution, its Codex step and its report rules are read
- **THEN** the cloud signal sets `CODEX_ENABLED=false`, the engine gets that value, and the sentence above is required in the engine line and under Process Gaps
