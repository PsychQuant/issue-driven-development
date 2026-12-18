## MODIFIED Requirements

### Requirement: A cloud run ends at verified

In a cloud session `/idd-all #N` SHALL behave as if `--review` was given: it pushes its branch, opens the pull request, stops at verified and says that it never merges or closes there. `close-stage.py init` SHALL record every cloud run with review on, whatever `--review` says. `close-stage.py run`, `confirm-close`, `delete-branch` and `push` SHALL exit 3 in a cloud session with the reason, before they read GitHub or write anything, and `settle-merge` SHALL do so when a result is there that may record a merge.

A cloud run that ends in any way before Phase 5 pushed SHALL keep its commits with one shared step, `scripts/keep-commits.sh`: it pushes the branch of the issue and opens no pull request. It SHALL find that nothing has to be kept only when origin itself says that it has the branch at its present commit, or that the commit is in its default branch; a tracking ref is no proof, and when origin does not answer it pushes. This holds for an abort in Phase 2 or 3, a stop in Phase 4, a CI gate that did not pass in Phase 4.5, the meeting unwind with its manifest commit, and a stop of Phase 5 before its push. When a finding it stops on is a security finding, or the step is not told whether one is, it SHALL NOT push and SHALL say that the commits exist only in the container: they may hold a secret. Before it pushes, it SHALL also pass the checks of requirement "A cloud push sends only the branch, to the repository, after every commit it adds was read"; a doubt there SHALL be withheld as a security finding is. After a security finding or such a doubt it SHALL record in the git configuration of the clone that the branch is withheld, and while that record is there it and Phase 5's own push SHALL refuse every push of the branch, whatever its history is by then. Only two things clear the record: the gate of the close stage answers `settled` for the present commit (clean, not degraded, nothing for a person to settle), or the person says that the commits may be published. Because a cloud verify is degraded, in a cloud session only the person clears it. Outside a cloud session the step does nothing and prints nothing.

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

## ADDED Requirements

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

### Requirement: Every text a cloud run posts passes a privacy check that needs no installation

Before a text is posted in a cloud session, the agent SHALL read it sentence by sentence and SHALL run `idd_cloud_privacy_scan` of `scripts/lib/cloud-session.sh`, one `grep` line that needs nothing installed. A line printed by it, or a text known to come from a private conversation, a private repository or another person's own words, SHALL be a doubt (row 2 of the show-first list), in a public and in a private repository alike; no output SHALL NOT by itself mean that the text is clean. `gh-egress.sh` SHALL still send the text, and its warn level SHALL NOT lower this check. A token, a password or a private key SHALL NOT be posted, committed or pushed, whatever the answer. The helper's own pattern SHALL NOT match its own source line.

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

### Requirement: A cloud push sends only the branch, to the repository, after every commit it adds was read

In a cloud session every push of the run's branch (Phase 5's, and that of `scripts/keep-commits.sh` after an early stop) SHALL first pass `keep-commits.sh`, in `--check` mode for Phase 5. It SHALL refuse with exit 3, recording nothing, when a fetch or push URL of origin, as git will use it after `insteadOf`, goes elsewhere than `github.com`, the session's git proxy (`127.0.0.1`, `localhost`) or a local path, or when its path does not end in the repository (`.git` and case ignored); its reason SHALL NOT print the URL. It SHALL then read every commit the branch adds to origin's default branch (the tracking ref stands in when origin does not answer), one at a time, merge commits included, through `idd_cloud_commit_doubts`: the messages and the added lines through the privacy line, and as doubts a binary file, a submodule, a Git LFS pointer, a path below `.github/` (read separated by NUL, so that no quoted name slips past; a list that cannot be read is a doubt), and an author or committer whose address is not exactly the session's git identity, an address ending in `@users.noreply.github.com`, or `noreply@github.com`; the repository's diff drivers SHALL NOT hide a line. A doubt SHALL withhold the branch as a security finding does, with its lines printed, until the person says that the commits may be published (`--person-approved yes`); the commit they approved SHALL be recorded, and later checks SHALL read only the commits after it. The push SHALL send the branch only: no tag, whatever `push.followTags` says, and no submodule. Phase 5's push SHALL use the same flags locally, where it changes nothing else; outside a cloud session the checks SHALL NOT run.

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
| a commit by another email address | yes |
| a commit by an address ending in `@users.noreply.github.com`, or by `noreply@github.com` | no |
| a commit by an address that only contains `noreply` | yes |
| a file below `.github/` whose name git would quote | yes |
| a file `.githubx` | no |

##### Example: where a push may go

| origin URL | push URL | Result |
| --- | --- | --- |
| `https://github.com/o/r.git` | — | goes on |
| `https://github.com/O/R/` | — | goes on |
| the scp form on `github.com` | — | goes on |
| the session's proxy on `127.0.0.1`, or `localhost`, with the path `/git/o/r` | — | goes on |
| a local path or `file://` URL ending in `o/r.git` | — | goes on |
| `https://gitlab.com/o/r` or `https://github.com.example/o/r` | — | stops |
| `https://github.com/o/other` | — | stops |
| `https://github.com/o/r` | another host, or a local path of another repository | stops |
| `:o/r` or `o/r` | — | stops |
| `https://github.com/o/r`, rewritten by `insteadOf` to another host | — | stops |

##### Example: a doubt in the commits withholds the push

| State | Result |
| --- | --- |
| a commit adds a home path | `keep-commits.sh` exit 3, not pushed, the line printed |
| the same, the step again with `unverified` | exit 3, still withheld |
| the same, Phase 5 | exit 1, not pushed, no pull request |
| the person approved | pushed |
| then Phase 5 | pushed, one pull request: what the person approved is not asked again |
| then a commit that adds another home path, Phase 5 | exit 1, withheld again |
| locally, `--check` | exit 0, nothing read |
| origin names another repository | exit 3, says so; Phase 5 stops too |
| `push.followTags` set and an annotated tag on the commit | the branch is pushed, the tag is not, by the step and by Phase 5 |
