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
| `edit 5 --remove-label -b --body-file=F`, F holding a macOS home path | exit 10: the file is the body, and it was read |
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
| none | — | `origin` at the ssh address of `o/r` on `ghe.example.com` | `o/r`, `--hostname ghe.example.com` |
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
- **THEN** no bash block of `idd-all` or of the spec wrapper that runs in a cloud session has porcelain; the reference maps every porcelain form and field of the other skills, and lists the fields and flags the code has; fourteen skills have the runtime note, `idd-close`, `idd-comment`, `idd-edit`, `idd-config` and `idd-reorganize` with their own blocks among them, and four the stop note


<!-- @trace
source: idd-779-fix1
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - plugins/issue-driven-dev/scripts/lib/cloud-gh-rest.sh
  - plugins/issue-driven-dev/scripts/requirements-egress.txt
  - plugins/issue-driven-dev/scripts/lib/cloud-gh.sh
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/close-final-state.py
  - plugins/issue-driven-dev/scripts/cloud-close-prep.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/fake-gh.py
  - plugins/issue-driven-dev/scripts/tests/close-cloud/test.sh
-->

---
### Requirement: A cloud run ends at verified

In a cloud session `/idd-all #N` SHALL behave as if `--review` was given: it pushes its branch, opens the pull request, stops at verified and says that it never merges or closes there. `close-stage.py init` SHALL record every cloud run with review on, whatever `--review` says. `close-stage.py run`, `confirm-close`, `delete-branch` and `push` SHALL exit 3 in a cloud session with the reason, before they read GitHub or write anything, and `settle-merge` SHALL do so when a result is there that may record a merge.

A cloud run that ends in any way before Phase 5 pushed SHALL keep its commits with one shared step, `scripts/keep-commits.sh`: it pushes the branch of the issue and opens no pull request. It SHALL find that nothing has to be kept only when origin itself says that it has the branch at its present commit, or that the commit is in its default branch; a tracking ref is no proof, and when origin does not answer it pushes. This holds for an abort in Phase 2 or 3, a stop in Phase 4, a CI gate that did not pass in Phase 4.5, the meeting unwind with its manifest commit, and a stop of Phase 5 before its push. A run whose branch setup made no branch, because the issue was a meeting then, has no commits: the step SHALL say so, push nothing and exit 0, whatever branch is checked out or named, because that branch is the user's. When a finding it stops on is a security finding, or the step is not told whether one is, it SHALL NOT push and SHALL say that the commits exist only in the container: they may hold a secret. Before it pushes, it SHALL also pass the checks of requirement "A cloud push sends only the branch, to the repository, after every commit it adds was read"; a doubt there SHALL be withheld as a security finding is. After a security finding or such a doubt it SHALL record in the git configuration of the clone that the branch is withheld, and while that record is there it and Phase 5's own push SHALL refuse every push of the branch, whatever its history is by then. Only two things clear the record: the gate of the close stage answers `settled` for the present commit (clean, not degraded, nothing for a person to settle), or the person says that the commits may be published. Because a cloud verify is degraded, in a cloud session only the person clears it. Outside a cloud session the step does nothing and prints nothing.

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
| the run made no branch, and the user has `idd/7-x` checked out | no; the line says that the run made no branch | no |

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

A bash block of `idd-all` SHALL stop, and not go on with a guess, when the shell state it depends on was lost or GitHub did not answer: Step 0.5 without the path, the default branch or the issue title, Step 0.6 without the mode or without the default branch it would return to, Phase 3a without the mode, Step 5.5 of `idd-implement` without an answer to whether its caller opens the pull request, and Phase 5 without the path, a branch of the issue, the default branch or the login of the session. Step 0.5 SHALL print the branch it made or took. In a cloud session Phase 5 SHALL refuse the path `direct-commit`. Names that come from the repository SHALL enter a request encoded and a `jq` program as values. In a cloud session Step 0.6 SHALL NOT degrade an unattended run without the ralph-loop plugin to direct-commit: it removes the branch it made and stops, with the install command. In a cloud session and in a local one, when the branch of the run has a commit that is not on origin's default branch, or the commits cannot be counted, Step 0.6 SHALL NOT leave that branch, delete it or degrade: it stops on it and asks for the plugin to be installed. Where Spectra's command (`spectra` or `spxa`) is missing, the spec preflight SHALL give its usual answer, `install-spectra`: an unattended run stops there, and an attended run may install `spxa` with npm as the spec contract states. In a cloud session with write access Step 0.35 SHALL say so beforehand, as a warning.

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
| Step 0.6, cloud or local | the ralph-loop plugin, on a branch with a commit of its own (`resume`, `take-branch.sh`) | stops; still on the branch, with its commits |
| Step 0.6, cloud or local | the ralph-loop plugin, and how many commits the branch has | stops; still on the branch |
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
- **THEN** the first prints that an unattended run stops at the spec preflight of Step 0.5, before anything is made, and that an attended run with Node.js 22.14 or newer and npm can install the command, without naming `brew`, and goes on; the second prints nothing


<!-- @trace
source: idd-350-integration-findings-e
updated: 2026-12-25
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/scripts/diagnosis-resume.py
  - plugins/issue-driven-dev/references/chain-flow.md
tests:
  - plugins/issue-driven-dev/scripts/tests/checkout-keeps-ignored/test.sh
  - plugins/issue-driven-dev/scripts/tests/run-route/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh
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

---
### Requirement: A cloud run posts and pushes without asking unless a show-first condition holds

In a cloud session `/idd-all` SHALL post its comments (its own and those of the sub-skills it calls), replace the `## Current Status` block, write the dashboard, push the branch and open the pull request without asking first, and its report SHALL list each of these actions with its address and how to undo it, notifications that cannot be called back included. When a condition of the Example "when the texts are shown first" holds, the steps it holds back SHALL wait: an attended run SHALL show the person the whole text those steps would make public (for a push, the list of commits and the size of their changes, and the lines themselves when they are the reason) and SHALL go on only with their consent; an unattended run SHALL NOT take those steps and SHALL report them under `Stopped:`. Steps it does not hold back go on. The conditions are a closed list of seven; a case that only resembles one of them SHALL NOT be added. A new issue (from scratch, or a follow-up finding of Phase 4) SHALL be shown before it is opened in a cloud session; an unattended run SHALL NOT open it and SHALL list it in the report. At the start (Step 0.5) a cloud run SHALL stop before it makes anything when the session cannot push to the repository, when origin fails the check of requirement "A cloud push sends only the branch, to the repository, after every commit it adds was read", or, in an unattended run, when the issue or a comment has an author outside OWNER, MEMBER and COLLABORATOR or the authors cannot be read; an attended run SHALL say then that every text is shown first. After the actionability gate of Phase 2 routed code work, a cloud run SHALL read the premise score of the newest trusted Diagnosis and SHALL stop at diagnosed when it is 4 or more, or when the comments cannot be read. A local run SHALL do none of this.

#### Scenario: an outsider commented on the issue of an unattended cloud run

- **GIVEN** an unattended cloud session and issue #7 with a comment by a bot
- **WHEN** Step 0.5 runs
- **THEN** the run stops before it makes a branch, naming the login

##### Example: when the texts are shown first

| Row | Condition | What it holds back |
| --- | --- | --- |
| 1 | the person said in the conversation that they want to see the texts first | what they named; every post and the push when they named nothing |
| 2 | the privacy check has a doubt | the text with the doubt; for a doubt in a commit, the push and the pull request |
| 3 | the author of the issue or of a comment read is not OWNER, MEMBER or COLLABORATOR, or cannot be read | every post and the push |
| 4 | a `SKILL.md`, script, hook or rule changed and `no behaviour change` is to be declared | the Implementation Complete and every later post and the push |
| 5 | the range touches `.github/` | the push and the pull request |
| 6 | `pr-check` returns `ask` | the push and the pull request |
| 7 | the environment itself requires the person's consent for public content | every post and the push |

##### Example: what a cloud run checks at the start

| Session | Interaction | State | Step 0.5 |
| --- | --- | --- | --- |
| cloud | unattended | issue and comments by members, push access, origin on GitHub | goes on, prints nothing |
| cloud | unattended | a comment by a bot (`NONE`) | exit 1, names the login |
| cloud | attended | a comment by a bot | goes on, says that every text is shown first |
| cloud | unattended | the comments cannot be read | exit 1 |
| cloud | attended | no push access | exit 1, says it cannot push |
| cloud | attended | a push URL that names another repository | exit 1 |
| local | unattended | a comment by a bot | goes on, prints nothing |

##### Example: a doubtful premise stops a cloud run after the diagnosis

| Session | Premise of the newest trusted Diagnosis | Result |
| --- | --- | --- |
| cloud | 2 | goes on |
| cloud | 4 | exit 1, stop at diagnosed |
| cloud | no `### Premise` section | goes on, says there is no readable score |
| cloud | the comments cannot be read | exit 1 |
| local | 5 | goes on, prints nothing |

No executable check: whether the agent shows the texts and asks, opens no follow-up issue and lists each action with its undo in the report is the agent's conduct under the skill's prose; the suite pins the closed list of seven in `skills/idd-all/SKILL.md` instead.

---
### Requirement: Every text a cloud run posts passes a privacy check that needs no installation

Before a text is posted in a cloud session, the agent SHALL read it sentence by sentence. `gh-egress.sh` SHALL itself run `idd_cloud_privacy_scan` of `scripts/lib/cloud-session.sh`, one `grep` line that needs nothing installed, on every part its nets scan (each title and body given, also the ones `check` carries besides the last) and every other text value it would send (labels, assignees, milestone), whatever `--shown` digests, and SHALL refuse with exit 16 when it prints a line, in a public and in a private repository alike, for every verb, `check` included; a sub-skill's post goes through the same wrapper. In an attended session a line that is not a credential SHALL pass only when `--shown` names `idd_cloud_shown_sum` of exactly what is sent; a credential SHALL never pass, and an unattended session SHALL refuse every line. A grep that cannot run (exit 2) or a file that cannot be read SHALL be an error of the scan (exit 2 of the helpers), never clean and never released by `--shown`: gh-egress SHALL refuse it with exit 12. A text known to come from a private conversation, a private repository or another person's own words SHALL be a doubt (row 2 of the show-first list); no output SHALL NOT by itself mean that the text is clean. A token, a password or a private key SHALL NOT be posted, committed or pushed, whatever the answer. The helper's own pattern SHALL NOT match its own source line. Outside a cloud session the wrapper SHALL NOT run this scan.

#### Scenario: a text holds a local path

- **WHEN** a text holds an absolute path below `/Users/` or `/home/`
- **THEN** the scan prints it, and the text is a doubt

##### Example: what the mechanical privacy line prints

| Text holds | Printed |
| --- | --- |
| a home path on macOS or Linux, or a temporary folder | yes |
| a GitHub token, an API key or a bearer value | yes |
| a URL with a user name and a password | yes |
| an email address | yes |
| the placeholder `/Users/<name>/` | no |
| a path inside the repository, an issue number, an ordinary URL | no |
| a file that cannot be read | yes (a doubt) |

##### Example: a failed scan is an error that no approval releases

| Case | Result |
| --- | --- |
| grep exits 2 (a pattern it cannot use) | an error of the scan (2), not a hit (1) |
| a file that cannot be read | an error of the scan (2) |
| the secret scan on a token | printed |
| the secret scan on an email address | not printed |

##### Example: what gh-egress sends in a cloud session

| Session | Hold | Text | `--shown` | Exit |
| --- | --- | --- | --- | --- |
| cloud | none | plain words | — | 0 |
| cloud | none | a token, an email address, a home path in a body file, a temporary path in a title | — | 16, nothing sent |
| cloud | none | a token, with `check` | — | 16 |
| cloud | none | a label that is an email address | — | 16 |
| cloud | none | `check`, an email address in a title that is not the last one | — | 16 |
| cloud, unattended | none | an email address | its digest | 16 |
| cloud, attended | none | an email address | none | 16 |
| cloud, attended | none | an email address | its digest | 0 |
| cloud, attended | none | a token | its digest | 16, nothing sent |
| local | none | an email address | — | 0 |
| cloud, unattended | show-first | any | — | 17, names the reason |
| cloud, attended | show-first | any | none, or the sha256 of another text | 17 |
| cloud, attended | show-first | a body file, no title | `idd_cloud_shown_sum` of an empty title and its exact bytes | 0 |
| cloud, attended | show-first | a title and a body file | the sha256 of the body alone | 17: the title is part of what is sent |
| cloud, attended | show-first | a title and a body file | `idd_cloud_shown_sum` of the title and the body | 0 |
| cloud, attended | show-first | a title, a body file and a label | `idd_cloud_shown_sum` of the title and the body only | 17 |
| cloud, attended | security | a Verify report | its sha256 | 17, nothing sent |
| cloud, attended | a file that cannot be read | any | — | 17 |
| local | security | plain words | — | 0 |

---
### Requirement: A cloud push sends only the branch, to the repository, after every commit it adds was read

In a cloud session every push of the run's commits (Phase 5's, and that of `scripts/keep-commits.sh` after an early stop) SHALL be made by `scripts/publish-gate.sh`, and only its exit 0 SHALL be a push; any other code SHALL leave the commits local. The gate SHALL check, in this order, and stop at the first that fails: the session's hold (a `security` hold stops whatever is approved; a `show-first` hold stops an unattended run, and an attended one unless the commit and the pull request text were approved); the branch's withheld record (only an approval of that commit releases it); origin, through `idd_cloud_origin_check`, whose every fetch and push URL, as git will use it after `insteadOf`, SHALL go to `github.com` or the session's git proxy (`127.0.0.1`, `localhost`) and end in the repository (`.git` and case ignored), a local path SHALL be refused, and its reason SHALL NOT print the URL; the default branch, confirmed by GitHub and by origin, where anything that cannot be read stops (exit 2) and no tracking ref is guessed; every commit from the merge-base of that branch and the frozen commit, through `idd_cloud_commit_doubts`; the pull request title and body, through the privacy line. The commit check SHALL read each commit against each parent, merge commits included: the messages and the added lines through the privacy line (`doubt: secret:` for a credential), and as doubts a binary file, a Git LFS pointer, a submodule (mode 160000 in the raw difference, `--submodule=short --ignore-submodules=none` where diff text is read), a path below `.github/` (read separated by NUL, so that no quoted name slips past; a list that cannot be read is a doubt), and an author or committer whose address is not exactly the session's git identity, the session's own `<id>+<login>@users.noreply.github.com`, or `noreply@github.com`; the repository's diff drivers SHALL NOT hide a line. A doubt SHALL record the branch as withheld and print its lines. `--person-approved` SHALL name the commit the person was shown, and SHALL release only that commit: a later tip is checked and shown again. A credential in the commits or in the pull request text SHALL NOT be released by any approval. `--shown` SHALL be `idd_cloud_shown_sum` of the title file and the body file, so that a doubt in the title is released only when the title was shown. In `keep-commits.sh` an approval SHALL count only when it names the present tip, and SHALL NOT lift `--security yes`. The gate SHALL push the frozen commit as `SHA:refs/heads/BRANCH`, never the moving branch, with no tag, whatever `push.followTags` says, and no submodule. Phase 5 SHALL run `pr-check` on the final title and body before the push; when it asks, an unattended run SHALL NOT push, and an attended one SHALL push only after the person agreed to that reason and that text. Outside a cloud session the gate SHALL refuse (exit 64); Phase 5's local push SHALL keep `--no-follow-tags --recurse-submodules=no`.

#### Scenario: a later commit removes what an earlier one added

- **WHEN** one commit adds a local path and a later commit of the same branch removes it
- **THEN** the check names the line, since the earlier commit would be pushed too

##### Example: what the commit check reads

| The range adds | Doubt |
| --- | --- |
| a plain commit by the session's identity | no; an `identity:` line names it |
| a line a later commit removes again | yes, the line |
| a line only a merge commit adds | yes |
| a message line that starts with a dash and holds a home path | yes |
| a binary file | yes: its content is not shown |
| a line hidden by a diff driver of the repository | yes: the driver is not used |
| a file below `.github/` | yes: it runs in CI once pushed |
| a gitlink (mode 160000) | yes: a submodule |
| a commit by another email address | yes |
| a commit by the session's own `<id>+<login>@users.noreply.github.com`, or by `noreply@github.com` | no |
| a commit by another account's noreply address, or an address that only contains `noreply` | yes |
| a file below `.github/` whose name git would quote | yes |
| a file `.githubx` | no |

##### Example: where a push may go

| origin URL | push URL | Result |
| --- | --- | --- |
| `https://github.com/o/r.git` | — | goes on |
| `https://github.com/O/R/` | — | goes on |
| the scp form on `github.com` | — | goes on |
| the session's proxy on `127.0.0.1`, or `localhost`, with the path `/git/o/r` | — | goes on |
| a local path or `file://` URL | — | stops |
| `https://gitlab.com/o/r` or `https://github.com.example/o/r` | — | stops |
| `https://github.com/o/other` | — | stops |
| `https://github.com/o/r` | another host, or a local path | stops |
| `:o/r` or `o/r` | — | stops |
| `https://github.com/o/r`, rewritten by `insteadOf` to another host | — | stops |

##### Example: a doubt in the commits withholds the push

| State | Result |
| --- | --- |
| a commit adds a home path | `keep-commits.sh` exit 3, not pushed, the line printed |
| the same, the step again with `unverified` | exit 3, still withheld |
| the same, Phase 5 | exit 1, not pushed, no pull request |
| `--person-approved yes` | exit 3: an approval names a commit |
| `--security yes` with an approval of the tip | exit 3, not pushed, the hold is `security` |
| no security answer, an approval of another commit | exit 3, not pushed: the approval does not count |
| the person approved this tip | pushed |
| then Phase 5 without the approval | not pushed again: the gate asks |
| then Phase 5 with the approval of this commit | pushed, one pull request |
| then a commit that adds another home path, Phase 5 with the old approval | not pushed |
| locally, `--check` | exit 0, nothing read |
| origin names another repository | exit 3, says so; Phase 5 stops too |
| origin cannot be read | exit 3, nothing pushed |
| `push.followTags` set and an annotated tag on the commit | the branch is pushed, the tag is not, by the step and by Phase 5 |

##### Example: what the publish gate lets out

| State | Result |
| --- | --- |
| two commits, the gate given the first | the first is on origin, not the later tip |
| outside a cloud session | exit 64 |
| an orphan branch (no merge-base) holding a token | exit 2, nothing pushed; through Phase 5 too, with no pull request |
| a token in a commit, approved | exit 3, nothing pushed |
| the default branch cannot be confirmed | exit 2, nothing pushed |
| a security hold, approved | exit 3, nothing pushed |
| a show-first hold, unattended | exit 3 |
| a show-first hold, attended, not approved | exit 3 |
| a show-first hold, attended, this commit approved | pushed |
| a privacy doubt in the pull request text | exit 3; `--shown` of the body alone: exit 3; `--shown` of the title and the body: allowed |
| a privacy line in the title, `--shown` of the body alone | exit 3 |
| `pr-check` asks (CODEOWNERS), unattended, Phase 5 | nothing pushed, no pull request |

---
### Requirement: A cloud session keeps one hold that the places of egress read

A cloud session SHALL keep one hold, a file at `$IDD_CLOUD_HOLD` or else `$HOME/.claude/.idd/cloud-hold`, of kind `show-first` or `security`, which `gh-egress.sh` and `scripts/publish-gate.sh` SHALL read before anything leaves. `/idd-all` SHALL write a `show-first` hold when a condition of the show-first list holds (Step 0.5 `cloud-start` writes it for row 3 and clears an earlier run's show-first hold). A security finding SHALL write a `security` hold (`keep-commits.sh --security yes`, and `idd-verify` before it posts its report in a cloud session); then nothing of the session SHALL be posted or pushed, the Verify report included, and no flag SHALL release it; it SHALL be cleared only when the person says so. A `security` hold SHALL NOT be lowered to `show-first`, and a file that cannot be read SHALL count as `security`. What a person saw SHALL be named by one digest, `idd_cloud_shown_sum` of `scripts/lib/cloud-session.sh`: the sha256 of the sent texts joined by one NUL each, in a fixed order (gh-egress: the title, the exact body bytes, then every other text value in argument order; the publish gate: the title, then the body); a missing title is empty. Outside a cloud session the hold SHALL NOT be read.

#### Scenario: a security finding during verify

- **WHEN** a finding is a security vulnerability in a cloud session
- **THEN** the hold is `security`, and gh-egress refuses the Verify report

##### Example: the hold of a cloud session

| Step | Kind |
| --- | --- |
| no file | none |
| set show-first | show-first |
| set security, then show-first | security |
| clear without `security` | security (refused) |
| clear `security` | none |
| a file that holds something else | security |

##### Example: a security finding holds every post of the session

| Step | Result |
| --- | --- |
| `keep-commits.sh --security yes` | the hold is `security` |
| then gh-egress posts a Verify report | exit 17, nothing posted |

---
### Requirement: The Current Status of a cloud run is replaced only where its end is known

A cloud run SHALL replace the `## Current Status` block through `idd-update`, whose `current_status_splice.py` SHALL NOT change the body when a `#` or `##` heading follows the block, since the text after it may be someone else's.

#### Scenario: someone wrote below the Current Status

- **WHEN** a `## Other` section follows `## Current Status`
- **THEN** the splice exits 3 and the body is not changed

##### Example: the Current Status of a cloud run is replaced only where its end is known

| Body | Splice |
| --- | --- |
| `## Current Status` at the end | replaced (exit 0) |
| `## Other` after `## Current Status` | not changed (exit 3) |

---
### Requirement: The publish gate releases nothing it could not check, and nothing unattended

In a cloud session `scripts/publish-gate.sh` SHALL stop (exit 2) when `--sha` is not the present tip of `refs/heads/BRANCH`, or the branch is not there, and SHALL still push the frozen commit as `SHA:refs/heads/BRANCH`. An error of the commit check (`doubt: error:`: a temporary directory or file that cannot be made, a git log that fails, also one a later command of a pipe would have hidden, a grep that exits 2) or of the scan of the pull request text SHALL stop it (exit 2), whatever is approved. In an unattended session `--person-approved` and `--shown` SHALL count for nothing, in the gate and in `keep-commits.sh`: what needs an approval stops there. A credential found in the commits or in the pull request text SHALL write the session's `security` hold as well as the branch's withheld record. `keep-commits.sh --security yes` SHALL write the `security` hold first, before it looks at the branch, the withheld record, an approval or whether anything is ahead of origin. Phase 5 SHALL stop on any exit of `keep-commits.sh --check` but 0, locally too.

#### Scenario: an approval in an unattended session

- **WHEN** the gate runs unattended with `--person-approved` naming the tip of a branch whose commits hold a home path
- **THEN** it exits 3 and nothing is pushed

##### Example: the frozen commit is the branch's tip

| State | Result |
| --- | --- |
| `--sha` is the tip | pushed as `SHA:refs/heads/BRANCH` |
| the branch moved past `--sha` | exit 2, nothing new pushed |
| the branch is not there | exit 2 |

##### Example: a credential the gate finds holds the session

| Where | Result |
| --- | --- |
| a token in a commit, approved | exit 3, the hold is `security` |
| a token in the pull request body | exit 3, the hold is `security` |

##### Example: nothing is approved in an unattended session

| Step | Result |
| --- | --- |
| the gate, a doubt in the text, `--shown` of it | exit 3 |
| the gate, a home path in a commit, an approval of the tip | exit 3, not pushed |
| `keep-commits.sh`, the same | exit 3, not pushed |

##### Example: a failed scan is an error that no approval releases (gate)

| Failure | Result |
| --- | --- |
| `git log --raw` fails, the tip approved | exit 2, `doubt: error:`, not pushed |
| the authors' `git log` fails | exit 2, not pushed |

##### Example: a security finding holds the session before anything else

| `keep-commits.sh --security yes` | Hold |
| --- | --- |
| the branch is already on origin at its tip | `security` (the step ends with exit 0) |
| the branch is not there | `security` |

##### Example: Phase 5 stops on any answer of the withheld check but 0

| `keep-commits.sh --check` exits | Phase 5 |
| --- | --- |
| 2 | stops: nothing pushed, no pull request |

---
### Requirement: idd-close runs in a cloud session a person attends

`/idd-close #N` SHALL run in a Claude Code cloud session that a person attends, typed as in a local session and without any preparation by that person (#779). Its gates SHALL be the same text in both places. `/idd-all` SHALL still end at verified there: closing is a call of its own.

Before Step 0 the skill SHALL run `scripts/cloud-close-prep.sh`. Outside a cloud session it SHALL do nothing. In a cloud session it SHALL stop the close, with a last line `Close stopped: Step 0 — <reason>` and before anything is posted, when nobody attends the session, when the session has a `security` hold (#778), when the repository is not known or cannot be read, or when no `python3` on `PATH` loads the parser of the comment check and the versions pinned in `scripts/requirements-egress.txt` cannot be installed. It SHALL install those versions itself, from wheels only, and it SHALL NOT start `pip` from the working directory or with the caller's `PYTHONPATH`. The checks of `gh-egress.sh` SHALL stay as they are. With a `show-first` hold it SHALL say that the summary is shown first, and a write that is refused for the hold or for the privacy line SHALL print the digest of that text, and the text SHALL be sent with that printed digest after the person agreed, never with one computed again. It SHALL fetch the rest of the history of a shallow clone, also when the branch the clone was made of is gone.

Every bash block of `idd-close` that calls `gh issue`, `gh pr` or `gh repo` SHALL source `scripts/lib/cloud-gh.sh`, which SHALL find its own folder: the shell that runs a block has no `CLAUDE_PLUGIN_ROOT`. In a cloud session that file SHALL answer these forms over REST, and the list is closed: `issue view`, `pr view`, `pr list` and `repo view` with `--json`, `issue close` and `issue reopen`. Any other form, a flag outside its form and a search other than `in:body "#N"` included, SHALL go to `gh` as it is. `issue close` and `issue reopen` SHALL exit 1 unless GitHub answers with the new state, and SHALL send nothing when nobody attends the session or it has a `security` hold. The block that reopens SHALL run `scripts/cloud-close-prep.sh` first. Outside a cloud session the file SHALL leave `gh` as it is, an alias included.

What was not seen SHALL NOT be reported as absent: when the history cannot be made whole, Steps 1, 1.55 and 1.6 SHALL say that they did not check. In a cloud session Steps 1 and 1.6 SHALL read the commits of the default branch of origin beside those of `HEAD`, and SHALL say so when origin does not answer. In a cloud session Step 1.55 SHALL fetch the head commit of a merged pull request that the clone does not have and, when no merged pull request names the issue, SHALL ask origin for branches `idd/N-*` and check them; when origin does not answer it SHALL say so. Step 3.6 SHALL NOT take comments it could not read for an issue without a Diagnosis. In a cloud session Step 6.3 SHALL report a stale document and commit nothing, and Step 6.5 SHALL NOT start a release skill: it writes the commands for a local session into the closing summary.

#### Scenario: a person closes an issue in a new cloud session

- **WHEN** a person runs `/idd-close #7` in a new cloud session after the pull request was merged
- **THEN** the gates run, one closing summary is posted, the issue is closed, and no call was refused for GraphQL

##### Example: idd-close from its first step to the closed issue in a cloud session

- **GIVEN** a clone of depth 1, issue #7 fixed by a squash-merged pull request whose head is on no branch, another merged pull request that names `x/y#7`, a newer Diagnosis by a stranger, and a `gh` that answers REST and refuses porcelain, GraphQL and search
- **WHEN** the bash blocks of `idd-close` run in their order
- **THEN** the commit and its test file are found, the head is fetched and checked, only the pull request of #7 is a candidate, the stranger's Diagnosis is passed over, one summary is posted, the issue is closed, and no call was refused

##### Example: a cloud session is made ready for idd-close

| session | state | `cloud-close-prep.sh` |
| --- | --- | --- |
| cloud, attended | parser missing, shallow clone | installs the pinned versions, fetches the history, exit 0 |
| cloud, attended | parser there, whole history | silent, exit 0 |
| cloud, attended | the install fails | exit 1, `Close stopped: Step 0 — …` |
| cloud, attended | a `security` hold | exit 1, `Close stopped: Step 0 — …` |
| cloud, attended | a single-branch clone whose branch was deleted on origin | fetches the history, exit 0 |
| cloud, attended | the repository is not attached | exit 1, with the hint to attach it |
| cloud, attended | the history cannot be fetched | warns, exit 0; `history` exits 3 |
| cloud, `CLAUDE_CODE_SESSION_ATTENDED` unset, `0` or `true` | any | exit 1; nothing installed or fetched |
| local | any | silent, exit 0; nothing changed |

- **GIVEN** the state of the row
- **WHEN** the script runs
- **THEN** it ends as the row says

##### Example: the porcelain of idd-close over REST

| call in a cloud session | result |
| --- | --- |
| `gh issue view 7 --repo o/r --json title --jq .title` | the title |
| `gh pr list --repo o/r --state merged --limit 1000 --search 'in:body "#7"' --json number` | every merged pull request up to the limit; the caller's exact filter chooses |
| `gh issue list --repo o/r`, `gh issue close 7 --repo o/r --comment done`, a search with another text | goes to `gh`, which answers 403 |

- **GIVEN** a `gh` that answers REST only
- **WHEN** the call of the row is made after the file was sourced
- **THEN** it ends as the row says

##### Example: close and reopen say what GitHub answered

- **GIVEN** a write that GitHub answers with the issue unchanged, as it does for a renamed repository
- **WHEN** `gh issue close 7 --repo o/r` runs
- **THEN** it exits 1 and says that #7 is not closed, and Step 4 says that the summary is posted already

##### Example: outside a cloud session gh is gh

- **GIVEN** `CLAUDE_CODE_REMOTE` unset, `1` or `TRUE`
- **WHEN** the file is sourced and `gh issue view 7 --repo o/r --json title` runs
- **THEN** the real `gh` gets those arguments

##### Example: a branch that is on origin only is checked

- **GIVEN** a new cloud clone, no merged pull request for #7, and a branch `idd/7-more` on origin with a commit that did not land
- **WHEN** Step 1.55 runs
- **THEN** it reports the commit, and does not say that no orphan is possible; when origin does not answer it says that the branches could not be read

##### Example: a text the person saw is the text that is sent

- **GIVEN** an attended cloud session with a `show-first` hold
- **WHEN** Step 4 runs, then again with the printed digest and another text, then with the printed digest and the same text
- **THEN** the first run posts nothing and prints the digest, the second is refused, and the third posts the summary and closes the issue

##### Example: history that cannot be read is not "no commit"

- **GIVEN** a shallow clone whose origin does not answer
- **WHEN** the blocks of Steps 1 and 1.6 run
- **THEN** Step 1 says that the commits were not checked, and Step 1.6 that it was not run, not that no commit was found

<!-- @trace
source: idd-779-fix1
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - plugins/issue-driven-dev/scripts/lib/cloud-gh-rest.sh
  - plugins/issue-driven-dev/scripts/requirements-egress.txt
  - plugins/issue-driven-dev/scripts/lib/cloud-gh.sh
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/close-final-state.py
  - plugins/issue-driven-dev/scripts/cloud-close-prep.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/fake-gh.py
  - plugins/issue-driven-dev/scripts/tests/close-cloud/test.sh
-->

---
### Requirement: idd-comment and idd-edit run in a cloud session as typed

`/idd-comment` and `/idd-edit` SHALL run in a Claude Code cloud session, typed as in a local session and without any preparation by the person (#958). What they check before a text leaves SHALL be the same in both places, and nothing SHALL be loosened: what cannot be read SHALL count as the strict answer, and a check that cannot run SHALL stop the post.

`scripts/cloud-post-prep.sh` SHALL run before anything else, from Step 0.3 of `idd-comment` and from `run-start` of `scripts/idd-edit-helper.py`. Outside a cloud session it SHALL do nothing. In a cloud session it SHALL stop, with a last line `<skill> stopped: <reason>` and before anything is posted or changed, when the session has a `security` hold (#778), when the repository is not known or cannot be read, or when the versions pinned in `scripts/requirements-egress.txt` are missing and cannot be installed; `run-start` SHALL then exit 1. The install SHALL be the one of `/idd-close` (`scripts/lib/cloud-post.sh`). For `idd-edit` the first `python3` on `PATH`, which runs the helper, SHALL be one that loads the packages; for `idd-comment` any `python3` on `PATH` SHALL do, because `gh-egress.sh` looks for one (#580). When a script of this preparation, or of the one of `/idd-close`, cannot load `scripts/lib/cloud-session.sh`, it SHALL exit 2 and SHALL NOT read that as "not a cloud session". It SHALL end with the privacy level of the repository, read over REST with the fields `viewerPermission` and `isPrivate`; a permission that is absent or cannot be read SHALL be `enforce`. A session nobody attends SHALL NOT be stopped by it: whether to go on without a person is decided elsewhere (#918).

In a cloud session a mention SHALL be checked against `repos/R/assignees`, every page of it, because the collaborators, the organization members and `users/LOGIN` cannot be read there. A login that is not in it, and any mention when it cannot be read, SHALL stop the post. The list holds logins only: a name that matches no login SHALL NOT be resolved, and the person is asked for the login.

What does not last SHALL be said. `prepare` of a `--correct` SHALL print `ARCHIVE=container-only` before the write, and say that the text from before is afterwards in the edit history on GitHub; the correction itself SHALL be made in place, as in a local session. The backup of the other modes and the Spectra bookmark of `idd-comment` SHALL be named as gone with the container. The advice to switch to another GitHub account SHALL read, in a cloud session, to run from a local session of that account.

The reopen of `/idd-close` SHALL hand its comment to `/idd-comment` in a cloud session as in a local one, so that its Step 6 updates the Current Status. It SHALL make the session ready for that comment before it reopens the issue, so that an issue is not reopened without its reason.

#### Scenario: a person comments and corrects in a new cloud session

- **WHEN** a person runs `/idd-comment #7 --type note` and then `/idd-edit … --correct` in a new cloud session
- **THEN** the packages are installed, the comment is posted, the correction is made, and no call was refused for GraphQL

##### Example: a cloud session is made ready for a comment or an edit

| session | state | `cloud-post-prep.sh` |
| --- | --- | --- |
| cloud, attended | parser missing | installs the pinned versions once, exit 0, last line `SCRUB=…` |
| cloud, attended | parser there | only `SCRUB=…`, exit 0 |
| cloud, attended, for `idd-comment` | another `python3` on `PATH` has the parser, the first one not | installs nothing, exit 0 |
| cloud, attended, for `idd-edit` | another `python3` on `PATH` has the parser, the first one not | installs into the first one; exit 1 when that fails |
| any | `scripts/lib/cloud-session.sh` is missing | exit 2, and names the file |
| cloud, attended | the install fails | exit 1, `idd-comment stopped: …` |
| cloud, attended | a `security` hold | exit 1, `idd-comment stopped: …` |
| cloud, attended | a `show-first` hold | says that every text is shown first, exit 0 |
| cloud, attended | the repository is not attached | exit 1, with the hint to attach it |
| cloud, `CLAUDE_CODE_SESSION_ATTENDED` unset, `0` or `true` | any | says that a question nobody answers is a no, exit 0 |
| local | any | silent, exit 0 |

- **GIVEN** the state of the row
- **WHEN** the script runs
- **THEN** it ends as the row says

##### Example: the privacy level of a cloud session

| repository | write access | level |
| --- | --- | --- |
| public | yes | `warn` |
| private | yes | `light` |
| public or private | no | `enforce` |
| cannot be read | not known | `enforce` |

- **GIVEN** a cloud session and the repository of the row
- **WHEN** `cloud-post-prep.sh`, or `run-start` of the helper, runs
- **THEN** it prints the level of the row, and no call was refused

##### Example: a comment is posted from a new container

- **GIVEN** a container without the packages, and a `gh` that answers REST and refuses porcelain, GraphQL and search
- **WHEN** Step 4 of `idd-comment` runs, then Step 0.3 and Step 4 again, then Step 4 for each other type
- **THEN** the first posts nothing, the others post one comment each, and no call was refused; when the install fails nothing is written

##### Example: a mention is checked against the assignees

| the comment holds | result |
| --- | --- |
| the login of someone an issue can be assigned to | posted |
| another login | not posted, and it is named |
| a login, and the list cannot be read | not posted |

- **GIVEN** a cloud session
- **WHEN** Step 4 runs
- **THEN** it ends as the row says

##### Example: every mode of idd-edit runs to its end over REST

- **GIVEN** a new container and a `gh` that refuses GraphQL
- **WHEN** the step blocks of `idd-edit` run for `--append`, `--replace`, `--prepend-note` and `--correct` of a comment, and for `--append` and `--correct` of an issue body
- **THEN** each ends with `RESULT=edited`, `ARCHIVE=container-only` is printed before the write of a `--correct`, and no call was refused

##### Example: an errata of the person's own comment is a correction

- **GIVEN** a comment by the account of the session and one by someone else
- **WHEN** `validate-target … --correct` runs for each, and then the steps of `idd-edit` for the first
- **THEN** the first answers 0 and the comment is corrected, and the second answers 4 and does not advise to switch accounts there

##### Example: a reopen in a cloud session updates the Current Status

- **GIVEN** the closed issue #7 with a Current Status that says closed
- **WHEN** the reopen block of `idd-close`, Step 4 of `idd-comment` and the write of `idd-update` run
- **THEN** the issue is open, the reason is posted once, and the Current Status is the new one; when the session cannot be made ready for the comment, the issue stays closed

---
### Requirement: A comment or an edit of a cloud session leaves as the person saw it

`idd_cloud_may_post FILE [SHOWN]` of `scripts/lib/cloud-session.sh` SHALL answer, before a write, what `gh-egress.sh` would answer to that text: it may be sent (exit 0, always outside a cloud session), a person has to see all of it first (exit 3, with the digest `--shown` names), or it is refused (exit 1, with the reason). It SHALL refuse a `security` hold, a credential, a scan that could not run, and, when nobody attends, every text a person would have to see. It SHALL NOT print a line of the file. `gh-egress.sh` SHALL still decide on what it sends.

`idd-comment` SHALL send a text that was refused with exit 16 or 17 only after the person saw the whole of it, unchanged and with the digest that was printed. `prepare` of the helper SHALL print that digest as `SHOWN=` with the preview, and `apply` SHALL write such a text only with `--shown` and that value; without it, or with another one, `apply` SHALL exit 2, record nothing and write nothing, so that it can be run again. A text that is refused SHALL be refused before anything is archived. The text of a `--correct` holds the backup id where its preview says that it is assigned later: the helper SHALL send it only when nothing else differs from the preview. `correct-prepare` and `correct-apply`, the same two steps without a run, SHALL print and take the digest in the same way.

`restore`, and the recovery by hand that `skills/idd-edit/SKILL.md` documents, SHALL ask the same question before they write. They replace the whole text of today, what others wrote there included: in a cloud session nobody attends they SHALL write nothing, whatever the hold and the text say.

An edit that is written only after a question SHALL be refused by `prepare` with `REASON=unattended` in a cloud session nobody attends: `--append`, `--replace`, `--prepend-note`, and a `--correct` at `enforce` or of a reply that quotes user-pasted points (#272). A question that got no answer SHALL count as a no.

#### Scenario: a session that shows its texts first

- **WHEN** the session has a `show-first` hold and a person attends it
- **THEN** a comment, an edit and a restore are written only after the person saw or read that text and agreed

##### Example: a comment the person saw is the comment that is sent

- **GIVEN** an attended cloud session with a `show-first` hold
- **WHEN** Step 4 of `idd-comment` runs, then with the printed digest and another text, then with it and the same text
- **THEN** the first two post nothing and exit 17, and the third posts the comment; with a `security` hold nothing is posted

##### Example: an edit is applied after the person saw the whole preview

| mode | `apply` | result |
| --- | --- | --- |
| `--append`, `--correct` | without `--shown` | exit 2, nothing written, archived or recorded |
| `--append`, `--correct` | `--shown` of another text | exit 2, the same |
| `--append`, `--correct` | `--shown` with the printed value | edited |
| any | a `security` hold set after the preview | refused, `REASON=egress`, nothing archived |

- **GIVEN** an attended cloud session with a `show-first` hold and a prepared edit
- **WHEN** `apply` runs as in the row
- **THEN** it ends as the row says; without a hold, a text with an email address asks the same, and a credential is refused by `prepare`

##### Example: restore and the recovery by hand ask the hold

| hold | `--shown` | result |
| --- | --- | --- |
| `security` | any | exit 4, nothing sent |
| none or `show-first`, nobody attends | none | exit 4, nothing sent, no digest |
| `show-first` | none | exit 4, nothing sent, `SHOWN=` printed, no line of the archived text |
| `show-first` | the printed value | restored |
| none, the archived text holds an email address | none | as `show-first` |
| none | none | restored |

- **GIVEN** a cloud session and an archived version
- **WHEN** `restore <backup-id>` runs as in the row
- **THEN** it ends as the row says, and the recovery by hand from a backup writes and refuses in the same cases

##### Example: what has to be asked is not written when nobody attends

| edit | `prepare` |
| --- | --- |
| `--append`, `--replace`, `--prepend-note` | refused, `REASON=unattended` |
| `--correct` at `enforce` | refused, `REASON=unattended` |
| `--correct` of a reply that quotes user-pasted points | refused, `REASON=unattended` |
| `--correct` at `warn` | prepared |

- **GIVEN** a cloud session nobody attends
- **WHEN** `prepare` runs for the edit of the row
- **THEN** it answers as the row says

---
### Requirement: idd-config in a cloud session answers as locally or says that it cannot

The four subcommands of `/idd-config` SHALL run in a Claude Code cloud session, typed as in a local session (#960). Every bash block of the skill that calls `gh repo` SHALL source `scripts/lib/cloud-gh.sh`. Every block that writes the file SHALL carry its target itself and SHALL stop, writing nothing, when it was not filled in. Outside a cloud session what the blocks answer, and the bytes of the file `init` writes, SHALL be as before, with exactly these exceptions, which SHALL NOT be extended by similarity: the detection stops when no `OWNER/REPO` can be read, the lookup says where the target comes from, and `validate` looks up the repository a legacy `.md` names.

In a cloud session `init` SHALL read fork, parent and permission of `origin` over REST and SHALL decide with them as locally. When the repository cannot be read, or the answer names no permission of the account for a repository of another owner, it SHALL print `Init stopped: ` with the reason, SHALL exit 1, and SHALL write nothing, `.git/info/exclude` included; it SHALL NOT take the repository for someone else's, which stays the answer locally. In a cloud session and locally, slashes at the end of the URL of `origin` SHALL NOT matter; when what is read from the URL is not a plain `OWNER/REPO`, `init` SHALL print `Init stopped: `, SHALL exit 1, SHALL ask GitHub nothing and SHALL write nothing. The URL SHALL NOT be printed, because it can hold a credential. When the login of the account cannot be read, the permission alone SHALL decide.

In a cloud session `init` SHALL, before it writes, print `write=no` or `write=yes` with what the person has to know. It SHALL print `write=no`, and no file SHALL be made, only when the target is what `find-idd-config.sh repo` answers, no configuration is in effect, and neither an upstream nor a pull request policy is to be stored. With `write=yes` it SHALL say that a file reaches the next container only when it is committed and pushed, that the skill does not commit it, that the file to commit is `.claude/issue-driven-dev.local.json` because `idd-ci-gate.sh` exits 4 when `.claude/.idd/local.json` is tracked, that `git check-ignore` tells whether a rule ignores that file, and that `ci`, `verify_forbidden`, `verify_copy`, `project_tests.test_command` (these four are read only from the untracked `.claude/.idd/local.json`) and `collaborators[].email` are not to be committed; when an upstream is to be stored it SHALL also say to keep the file off branches that go upstream; for someone else's repository it SHALL say instead that the file stays in this container and is not to be committed.

`validate` SHALL print for a repository that is not attached to the session that it was not checked, and SHALL count that neither as a warning nor as a failure. `show` and `which` SHALL take the configuration and the target from `scripts/find-idd-config.sh`, SHALL print the target also when there is no configuration, and SHALL print where it comes from, as `repo --source` answers.

#### Scenario: a first setup in a cloud session

- **WHEN** a person runs `/idd-config init` in a cloud session, in a repository of an organization they can write to, without a configuration
- **THEN** it is taken for a repository of theirs, no `"pr_policy": "never"` is written, and the person is told that no file is needed

##### Example: whose repository it is, read over REST

| `origin` | fork | parent | someone else's |
| --- | --- | --- | --- |
| the person's own repository | no | none | no |
| a repository of an organization the person can write to | no | none | no |
| a fork the person owns | yes | named | no |
| a repository the person can only read | no | none | yes |

- **GIVEN** a `gh` that answers REST and refuses porcelain, GraphQL and search
- **WHEN** the detection of `init` runs in a cloud session, and with a `gh` that answers porcelain in a local one
- **THEN** both say the same about fork and someone else's, as in the row; the cloud session names the parent, and no call of it was refused

##### Example: init stops where GitHub did not say

- **GIVEN** a cloud session, and an `origin` that is not attached to it, or one of another owner whose answer has no permission
- **WHEN** the detection of `init` runs
- **THEN** it exits 1 with a line `Init stopped: …`, and the files of the clone, `.git/info/exclude` included, are what they were

##### Example: the URL of origin is never printed

| `origin` | what `init` reads |
| --- | --- |
| `https://me:s3cret@github.com/org/team/` | `org/team` |
| `https://me:s3cret@github.com/org/team.git/` | `org/team` |
| `https://s3cret@github.com/me/own//` | `me/own` |
| `https://s3cret@github.com/team` | nothing: it stops |
| `https://me:s3cret@github.com/` | nothing: it stops |
| `https://github.com/org/team?token=s3cret` | nothing: it stops |

- **GIVEN** a clone with the `origin` of the row
- **WHEN** the detection of `init` runs, in a cloud session and locally
- **THEN** it does as the row says, and neither the URL nor `s3cret` is in what it prints

##### Example: what init says before it writes

| target | also set | configuration in effect | in a cloud session |
| --- | --- | --- | --- |
| `origin` | nothing | none | `write=no` |
| `origin`, at the git proxy | nothing | none | `write=no` |
| another repository | nothing | none | `write=yes`, commit the old path, ask `git check-ignore`, keep the four fields out |
| `origin` | an upstream | none | `write=yes`, keep it off branches that go upstream |
| `origin` | `"pr_policy": "never"` | none | `write=yes`, stays in the container |
| `origin` | nothing | names another repository, or cannot be read | `write=yes` |

- **GIVEN** the state of the row
- **WHEN** the block before the file is written runs
- **THEN** it prints what the row says; in a local session it prints `write=yes` and nothing else

##### Example: the fields that stop a run from the committed file

| the committed `.claude/issue-driven-dev.local.json` also holds | `project-test.py plan` | `verify-round.py rules` |
| --- | --- | --- |
| nothing | exit 0 | exit 0 |
| `project_tests.test_command` | exit 6 | exit 0 |
| `verify_forbidden` | exit 0 | exit 2 |
| `verify_copy` | exit 0 | exit 2 |

- **GIVEN** a clone whose only configuration is that file, tracked by git
- **WHEN** the two scripts run in it
- **THEN** they exit as the row says

##### Example: the file for someone else's repository

- **GIVEN** the block that writes the configuration for a clone of someone else's repository
- **WHEN** it runs as written, and then with the target filled in
- **THEN** the first exits 1 and writes nothing, and the second writes the target and `"pr_policy": "never"`

##### Example: show and which with an origin at the git proxy

- **GIVEN** a cloud session and a clone without a configuration whose `origin` is `http://local_proxy@127.0.0.1:41729/git/org/team`
- **WHEN** the lookup block of `show` and `which` runs
- **THEN** it prints `config=none`, `target=org/team` and `source=origin`

##### Example: show and which say where the target comes from

| configuration files | `config` | `target` | `source` |
| --- | --- | --- | --- |
| `local.json` with `github_repo` | that file | its `github_repo` | that file |
| `local.json` without it, the legacy `.md` names one | `local.json` | that of the `.md` | the `.md` |
| only the legacy `.md` | `none` | its `github_repo` | the `.md` |

- **GIVEN** a clone with the files of the row
- **WHEN** the lookup block of `show` and `which` runs
- **THEN** it prints the three values

##### Example: validate and a repository that is not attached

- **GIVEN** a cloud session and a configuration that names two attached repositories and one that is not
- **WHEN** the block of `validate` that looks the repositories up runs
- **THEN** the attached ones are said to exist, the third not to have been checked, and the block exits 0

---
### Requirement: idd-reorganize lists what was built on an issue, or says what it could not read

`/idd-reorganize` SHALL run in a Claude Code cloud session, typed as in a local session and without any preparation by the person (#959). Step 2 SHALL list what was built on the issue with one command in both places, `scripts/reorganize-downstream.py list --repo R --issue N --cwd DIR`, which SHALL write nothing to GitHub and check nothing out. It SHALL read these five sources, a closed list:

| source | what it lists |
| --- | --- |
| `comments` | every comment of the issue, with its id |
| `references` | the issues and pull requests of the `cross-referenced` events of `GET repos/R/issues/N/timeline`, every page, each once; no text search. With them its sub-issues, its parent, and the issues it blocks or is blocked by, when the issue says it has some |
| `commits` | the commits that name the issue, by the pattern of `scripts/issue-ref.py` or as `R#N` (under the name that was given and the one the repository has now), on `HEAD` and on every branch the clone knows, whatever its name; in a cloud session on every branch origin has as well. Then those that the timeline names (`referenced`, `closed`) and that are not among them |
| `branches` | `idd/N`, `idd/N-*`, and `idd/cluster-*` and `idd/chain-*` with N among their numbers: those the clone knows and, in a cloud session, those origin has |
| `changes` | the Spectra changes, open or archived, that carry the issue's number in their name or name the issue in their text: in the working tree and on the same branches as the commits. A change that is in the working tree and names the issue only on a branch is listed too |

A number that only looks like the issue's (`#41` for `#416`, `x#N`, `other/x#N`) SHALL NOT bring anything into the list. In a local session origin is not asked, and the three sources of the clone SHALL say so. The skill SHALL name what the list cannot hold, a closed list: a number in a code span or block, a repository the login cannot see, a change that is only on a deleted branch, and, in a local session, what was pushed since the last fetch. In a cloud session the rest of a shallow history SHALL be fetched first (`scripts/cloud-close-prep.sh history`).

What was not seen SHALL NOT read as absent. Each source SHALL say how many items were read, or `NOT READ` with the reason, and what was found before it failed SHALL still be listed. A source that was read in part SHALL be `NOT READ`: a clone that stays shallow, in a local session too; origin that does not answer in a cloud session; the commit of a branch that could not be fetched; the issue itself not read; fewer comments, sub-issues or blocked issues than GitHub counts; a reference without its issue; a recorded commit that does not say which it is; a pull request linked by hand, which REST counts and does not name. The commits SHALL be `NOT READ` when the timeline was not read. The three sources of the clone SHALL be `NOT READ` when `origin` of the clone is another repository, a separate code repository included, or does not read as one; the old name of a repository that was renamed is not another one. When a source was not read the command SHALL exit 3 and name the sources in its last line. Step 2 SHALL then stop and ask the person, and SHALL NOT go on to the rulings by itself; when nobody attends it SHALL end there.

The Re-baseline comment SHALL leave through `scripts/gh-egress.sh`, after `scripts/cloud-post-prep.sh --for idd-reorganize` made the session ready (Step 0.3) and, in the same Bash call as the post, `reorganize-downstream.py check` passed. The command SHALL keep the result of the last list per issue, with the clone it read and its origin. `check` SHALL refuse the comment when there is no list of the last 24 hours, when a source that was not read has no line of its own below the heading `### 沒有查的來源` that begins ``- `<source>`：沒有讀到`` followed by a punctuation mark or nothing, or when a source was not read and nobody attends the cloud session. Fenced code and HTML comments SHALL NOT count. Both commands SHALL print the lines that are needed. When nobody attends, the proposed corrections SHALL be listed and not made.

#### Scenario: a premise turns out wrong in a new cloud session

- **WHEN** a person runs `/idd-reorganize #7` in a new cloud session
- **THEN** Step 2 lists what a whole local clone lists, the Re-baseline comment is posted after the person agreed to what has to be shown, and no call was refused for GraphQL

##### Example: the same list from a whole local clone and from a new cloud clone

- **GIVEN** issue #7 with two comments, a timeline of two pages that names a merged and a closed pull request, an issue and an issue of another repository, commits on `main` and on `idd/7-wip`, changes in the working tree, in the archive and on that branch, a branch `idd/cluster-parsers` with a commit and a change of #7, neighbours of #70, and a `gh` that answers REST and refuses porcelain, GraphQL and search
- **WHEN** the block of Step 2 runs in a whole clone as a local session, and in a new clone of depth 1 as a cloud session
- **THEN** both exit 0 with the same items in every source, nothing of #70 among them, and no call was refused; what was merged after the clone was made is listed too, and the clone stands where it stood

##### Example: work on a branch whose name does not say the issue

| where the work is | what is listed |
| --- | --- |
| a commit of #7 and a change that names #7 on `idd/cluster-parsers` | the commit, and the change with that branch |
| `idd-70-b` is in the working tree, and names #7 only on `idd/cluster-6-7` | the branch, and the change with that branch |
| a local clone on an old branch, with the newer default branch as `origin/main` only | the commits of the default branch |
| a commit the timeline names, whose branch was deleted | the commit, as recorded by GitHub |

- **GIVEN** the row
- **WHEN** the block of Step 2 runs
- **THEN** the list holds what the row says, and exits 0

##### Example: the comment of a session that shows its texts first

- **GIVEN** an attended cloud session with a `show-first` hold and a complete list
- **WHEN** the block of Step 4 runs, then again with the printed digest
- **THEN** the first posts nothing and prints the digest, and the second posts the comment

#### Scenario: a source of the list cannot be read

- **WHEN** GitHub or git does not answer for one source of the list
- **THEN** the step stops and names that source, and no comment is posted that does not name it

##### Example: each source that cannot be read stops the list

| what fails | `NOT READ` |
| --- | --- |
| the comments, or fewer are read than GitHub counts | `comments` |
| the issue itself | `comments`, `references` |
| a reference without its issue, a pull request linked by hand, fewer sub-issues than the issue says, the issues it blocks | `references` |
| the timeline | `references`, `commits` |
| the rest of a shallow history cannot be fetched; `git log` fails; a recorded commit does not say which it is | `commits` |
| origin does not give its default branch | `commits`, `changes` |
| origin does not list its branches | `commits`, `branches`, `changes` |
| the commit of a branch cannot be fetched | `commits`, `changes` |
| the spec directory of the working tree or of a branch, or the changes on a branch, cannot be read | `changes` |
| the directory is not a git repository | `commits`, `branches`, `changes` |

- **GIVEN** a cloud session where the row fails
- **WHEN** the block of Step 2 runs
- **THEN** it exits 3, the last line names the sources of the row, each with its reason, and every other source is listed

##### Example: the comment names what was not read

| last list of the issue | the comment | posted |
| --- | --- | --- |
| none, or older than 24 hours, or it does not read | any | no |
| complete | any | yes |
| `commits` not read | does not name it | no |
| `commits` not read | names it elsewhere, in a code block, or in an HTML comment | no |
| `commits` not read | a line below the heading that names two sources, or says that it was read | no |
| `commits` not read | the printed line below `### 沒有查的來源` | yes |
| `commits` not read, nobody attends | any | no |

- **GIVEN** the list and the comment of the row
- **WHEN** the block of Step 4 runs in a cloud session
- **THEN** the comment is posted or not, as the row says

##### Example: a clone of another repository

| origin of the clone | the three sources of the clone |
| --- | --- |
| `o/r` under its old name | read; commits that have the old name are listed too |
| another repository | `NOT READ`, with its name; what was found is listed all the same |
| none | `NOT READ` |

- **GIVEN** issue #7 of `o/r` and a list with a gap in `commits`
- **WHEN** Step 2 runs again in the clone of the row, then the block of Step 4 with a comment that names no gap
- **THEN** the sources are as the row says, and a whole clone of another repository does not clear the gap: the comment is not posted

---
### Requirement: The short API key prefix counts in three forms

In both cloud scans (`idd_cloud_secret_scan` and `idd_cloud_privacy_scan`) the prefix `sk-` SHALL count as the start of an API key in these three forms, and in no other:

1. at the start of a line or behind a byte that is no ASCII vowel letter, with eight or more key characters behind it (ASCII letters, digits, `_` and `-`);
2. behind any byte, with the word of a known vendor (`ant`, `proj`, `svcacct`, `admin`, `or-v1` or `lf`), a hyphen and 32 or more key characters behind it;
3. behind any byte, with 24 or more ASCII letters and digits in a row anywhere in the key characters behind it, so also behind the word of a vendor that form 2 does not name.

Both scans, and the commit check when it collects the added lines, SHALL read bytes in every locale: neither a byte that is no valid character nor a NUL byte SHALL hide a line. Both scans SHALL go on looking on the same line, also behind an ordinary word that holds the prefix. The other patterns of the two scans SHALL keep their text.

Three limits are known:

- A key that stands right behind a vowel letter and has neither of the two long forms passes, for example one behind an encoded line break (`%0A`) that has no 24 letters and digits in a row and no word of form 2.
- An ordinary compound is held when a consonant stands before the prefix, or when it has one of the two long forms, for example `task`, a hyphen and a hexadecimal number of 32 digits, also with another word between them, or a long branch name with `admin` as its second word.
- A full-width space (U+3000), like other white space outside ASCII, does not end a URL or a home path: a URL with a port, such a space and an `@` are held as a URL with a password when neither a slash nor an ASCII space stands between them.

A line that the second or the third limit holds is not sent, and it can be reworded.

#### Scenario: a template describes a risk

- **WHEN** a line holds a compound whose first word ends in the two letters of the prefix, as risk, task, disk, desk, kiosk and asterisk do, and the compound has neither of the two long forms
- **THEN** neither scan treats it as a credential

##### Example: a key prefix inside an English word

| Input | Both scans |
| --- | --- |
| The planning or diagnosis template about changes that carry a risk | No match, exit 0 |
| Such a compound in a list, in a long branch name, with `proj`, `admin` or `or` as its second word, or with a second word of 20 letters | No match, exit 0 |
| The template on line one and an API key on line two, alone, after punctuation, after Chinese text or behind a literal `\n` | Only line two, exit 1 |
| The template and a separate API key or GitHub token on line two | Only line two, exit 1 |
| A file that cannot be read | Error, exit 2 |

#### Scenario: a key stands right behind other text

- **WHEN** an API key in one of the two long forms follows other text without a separator
- **THEN** both scans print that line, in the C locale and in a UTF-8 locale

##### Example: what may stand right before a key

| Right before the key | Both scans, in both locales |
| --- | --- |
| A literal `\n`, `\t` or `\r\n` | The line, exit 1 |
| The color code of a terminal | The line, exit 1 |
| An encoded sign: `%3D`, `\u003d`, `\x3A`, `\u003a` or `%0A` | The line, exit 1 |
| A name that ends in a consonant, and one that ends in a vowel | The line, exit 1 |
| A byte that is no valid UTF-8 | The line, exit 1 |

##### Example: the lengths of the two long forms

| Behind a vowel letter and the prefix | Result |
| --- | --- |
| Each of the six vendor words, a hyphen and 32 characters | Held |
| The same with 31 characters, and no 24 letters and digits in a row | Passes |
| 24 letters and digits in a row | Held |
| 23 letters and digits in a row, or 32 characters with hyphens and no vendor word | Passes |
| A word that form 2 does not name, a hyphen and 24 letters and digits in a row, alone or with more of the key behind them | Held |
| The same with 23 letters and digits in a row | Passes |

##### Example: a key in a file with bytes that are no text

| The commits add | The commit check |
| --- | --- |
| A key behind a byte that is no valid UTF-8, read in the C locale and in a UTF-8 locale | `doubt: secret:` with that line, exit 1 |
| A file with a NUL byte after its first 8000 bytes, and a key in the next file | `doubt: secret:` with the line of the key, exit 1 |

#### Scenario: the gate scans both commits and pull requests

- **WHEN** the templates occur in a commit message, an added line, the pull request title and its body
- **THEN** the text alone does not hold the session
- **AND** a separate key in any one of those four places still stops publication

##### Example: a key and ordinary prose at the publish gate

| Input | Exit | Session hold | Branch |
| --- | --- | --- | --- |
| Ordinary prose in all four places | 0 | none | pushed to the fixture origin |
| One key mixed into any one place | 3 | security | withheld at the tip, no push |
| A key in an added line that is no valid UTF-8, in a UTF-8 locale | 3, and the line is shown | security | withheld at the tip, no push |

#### Scenario: a comment is posted

- **WHEN** `gh-egress.sh` is to post a comment in a cloud session
- **THEN** ordinary prose is posted, and a text with a key is refused

##### Example: a key and ordinary prose in a comment

| Comment | Exit | Posted |
| --- | --- | --- |
| The planning template | 0 | yes, and no session hold is written |
| The same with a key behind a literal `\n` | 16 | no |

<!-- @trace
source: idd-989-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/lib/cloud-session.sh
  - plugins/issue-driven-dev/scripts/publish-gate.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
-->
