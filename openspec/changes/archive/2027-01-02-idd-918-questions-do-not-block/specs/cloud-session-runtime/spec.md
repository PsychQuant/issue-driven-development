## ADDED Requirements

### Requirement: An approval in a run needs the consent in the question list

While a run of `idd-all` goes on in the session, `--person-approved` and `--shown` of `scripts/publish-gate.sh`, `--shown` of `scripts/gh-egress.sh` and the approval given to `scripts/keep-commits.sh` SHALL count only when `run-questions.py released` finds, in the question list of the session, a consent question for exactly that commit or digest that the person answered with yes. This SHALL only refuse: every condition that held before (`CLAUDE_CODE_SESSION_ATTENDED` is `1`, the commit is the present tip, no credential) still holds. When the list cannot be read, when the run that goes on could not write one (from whatever folder the gate is called), or when the marker of a run is there and no list, an approval SHALL NOT count. After the run its answers SHALL still decide, its silence and a no included. With no run going on, and none in the session that asked about that commit or digest, the approval counts as before.

#### Scenario: An approval in a run needs the consent in the question list

- **GIVEN** a cloud session a person attends, a run that is going on, and a commit with a doubt
- **WHEN** the gate runs with `--person-approved` naming that commit
- **THEN** it pushes only when the list says that the person agreed to that commit

##### Example: what the list says and what the approval is worth

| Run | Question list | The approval |
| --- | --- | --- |
| going on | the person agreed to this commit or digest | counts |
| going on | asked, no answer | does not count |
| going on | the person said no | does not count |
| going on | the person agreed to another commit or digest | does not count |
| going on | cannot be read | does not count |
| its marker is there | none | does not count |
| none | none | counts, as before |

## MODIFIED Requirements

### Requirement: Two environment variables say what a cloud session is

The plugin SHALL decide whether it runs in a Claude Code cloud session, and whether a person attends it, from the environment only. `idd_is_cloud_session` of `scripts/lib/cloud-session.sh` SHALL succeed exactly when `CLAUDE_CODE_REMOTE` is the string `true`; `idd_cloud_interaction` SHALL print `attended` exactly when `CLAUDE_CODE_SESSION_ATTENDED` is the string `1`, and `unattended` otherwise, an unset variable included. `scripts/lib/cloudsession.py` SHALL make the first decision the same way for Python code. Nothing SHALL infer a cloud session from a GitHub error. Whether a person attends does not decide whether a run asks or waits: every run prints its questions and goes on (capability `run-questions`, #918). It is a condition of letting something out that cannot be taken back (requirement "The publish gate releases nothing it could not check, and nothing unattended"), and there unattended is the safe answer.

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

### Requirement: What a cloud session cannot run is refused at the start

In a cloud session `rest-queue.py args` SHALL answer `refuse`, with the reason and what to do instead, for a call that means rest mode, for one with `--in-chain` and for one with `--no-pr` (#918); every other subcommand of `rest-queue.py` SHALL exit 3 with the reason and change nothing. `idd-find`, `idd-ask`, `idd-report` and `idd-discuss` SHALL carry a note that makes them stop there and say why, and `scripts/lib/discussions_api.py` SHALL refuse before it starts `gh`.

#### Scenario: no issue number in a cloud session

- **WHEN** a user calls `/idd-all` without an argument in a cloud session
- **THEN** the run ends with the reason and names `/idd-all #N` and a local session as what to do

##### Example: rest mode and --in-chain are refused at the first step

| arguments | `args` answers |
| --- | --- |
| none, `rest`, or `--review` alone | `refuse`, naming `/idd-all #N` |
| `#7 --in-chain` | `refuse`: the commits are lost with the container |
| `#7 --no-pr` | `refuse`: the commits are lost with the container; names the same command without `--no-pr` |
| `#7`, `#7 #9` | `other` |

- **GIVEN** a cloud session
- **WHEN** `rest-queue.py args --` runs with the arguments of the row
- **THEN** it answers as the row says; `start`, `next` and `list` exit 3 with the reason; and GitHub was not asked

##### Example: Discussions are refused before any request

- **GIVEN** a cloud session
- **WHEN** a method of `discussions_api.GitHub` that needs GraphQL is called
- **THEN** it raises the module's error, which names GraphQL and the cloud session, and no process is started

### Requirement: A lost answer stops a cloud run

A bash block of `idd-all` SHALL stop, and not go on with a guess, when the shell state it depends on was lost or GitHub did not answer: Step 0.5 without the path, the default branch or the issue title, Phase 3a without the mode, Step 5.5 of `idd-implement` without an answer to whether its caller opens the pull request, and Phase 5 without the path, a branch of the issue, the default branch or the login of the session. Step 0.5 SHALL print the branch it made or took. In a cloud session Phase 5 SHALL refuse the path `direct-commit`. Names that come from the repository SHALL enter a request encoded and a `jq` program as values. `idd-all` SHALL NOT depend on the ralph-loop plugin: it fixes and verifies again by itself, and no run changes its path because that plugin is missing (#918). Where Spectra's command (`spectra` or `spxa`) is missing, the spec preflight SHALL give its usual answer, `install-spectra`: the run stops there unless a person agrees to install `spxa` with npm as the spec contract states. In a cloud session with write access Step 0.35 SHALL say so beforehand, as a warning.

#### Scenario: GitHub answers with an error

- **WHEN** the request for the issue title fails and `gh api` prints the error body on stdout
- **THEN** Step 0.5 stops, and no branch is named after that text

##### Example: a step that lost its state or GitHub's answer stops

| block | what is missing | result |
| --- | --- | --- |
| Step 0.5 | the default branch, or the issue title | stops; no branch is made |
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
- **THEN** the first prints that the run stops at the spec preflight of Step 0.5, before anything is made, unless a person agrees to install the command with npm there (Node.js 22.14 or newer), without naming `brew`, and goes on; the second prints nothing

### Requirement: A cloud run posts and pushes without asking unless a show-first condition holds

In a cloud session `/idd-all` SHALL post its comments (its own and those of the sub-skills it calls), replace the `## Current Status` block, write the dashboard, push the branch and open the pull request without asking first, and its report SHALL list each of these actions with its address and how to undo it, notifications that cannot be called back included. When a condition of the Example "when the texts are shown first" holds, the run SHALL show the person the whole text the steps it holds back would make public (for a push, the list of commits and the size of their changes, and the lines themselves when they are the reason) as a question of the run (capability `run-questions`), and SHALL take those steps only with their consent; without it, and in a session nobody attends, it SHALL NOT take them and SHALL report them under `Stopped:`. Steps it does not hold back go on. The conditions are a closed list of seven; a case that only resembles one of them SHALL NOT be added. A new issue (from scratch, or a follow-up finding of Phase 4) SHALL be shown before it is opened in a cloud session; without the person's consent the run SHALL NOT open it and SHALL list it in the report. At the start (Step 0.5) a cloud run SHALL stop before it makes anything when the session cannot push to the repository, when origin fails the check of requirement "A cloud push sends only the branch, to the repository, after every commit it adds was read", or, in a session nobody attends, when the issue or a comment has an author outside OWNER, MEMBER and COLLABORATOR or the authors cannot be read; in a session a person attends the run SHALL say then that every text is shown first. After the actionability gate of Phase 2 routed code work, a cloud run SHALL read the premise score of the newest trusted Diagnosis and SHALL stop at diagnosed when it is 4 or more, or when the comments cannot be read. A local run SHALL do none of this.

#### Scenario: an outsider commented on the issue of a cloud run nobody attends

- **GIVEN** a cloud session nobody attends and issue #7 with a comment by a bot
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

| Session | The session | State | Step 0.5 |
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

### Requirement: A cloud push sends only the branch, to the repository, after every commit it adds was read

In a cloud session every push of the run's commits (Phase 5's, and that of `scripts/keep-commits.sh` after an early stop) SHALL be made by `scripts/publish-gate.sh`, and only its exit 0 SHALL be a push; any other code SHALL leave the commits local. The gate SHALL check, in this order, and stop at the first that fails: the session's hold (a `security` hold stops whatever is approved; a `show-first` hold stops an unattended run, and an attended one unless the commit and the pull request text were approved); the branch's withheld record (only an approval of that commit releases it); origin, through `idd_cloud_origin_check`, whose every fetch and push URL, as git will use it after `insteadOf`, SHALL go to `github.com` or the session's git proxy (`127.0.0.1`, `localhost`) and end in the repository (`.git` and case ignored), a local path SHALL be refused, and its reason SHALL NOT print the URL; the default branch, confirmed by GitHub and by origin, where anything that cannot be read stops (exit 2) and no tracking ref is guessed; every commit from the merge-base of that branch and the frozen commit, through `idd_cloud_commit_doubts`; the pull request title and body, through the privacy line. The commit check SHALL read each commit against each parent, merge commits included: the messages and the added lines through the privacy line (`doubt: secret:` for a credential), and as doubts a binary file, a Git LFS pointer, a submodule (mode 160000 in the raw difference, `--submodule=short --ignore-submodules=none` where diff text is read), a path below `.github/` (read separated by NUL, so that no quoted name slips past; a list that cannot be read is a doubt), and an author or committer whose address is not exactly the session's git identity, the session's own `<id>+<login>@users.noreply.github.com`, or `noreply@github.com`; the repository's diff drivers SHALL NOT hide a line. A doubt SHALL record the branch as withheld and print its lines. `--person-approved` SHALL name the commit the person was shown, and SHALL release only that commit: a later tip is checked and shown again. A credential in the commits or in the pull request text SHALL NOT be released by any approval. `--shown` SHALL be `idd_cloud_shown_sum` of the title file and the body file, so that a doubt in the title is released only when the title was shown. In `keep-commits.sh` an approval SHALL count only when it names the present tip, and SHALL NOT lift `--security yes`. The gate SHALL push the frozen commit as `SHA:refs/heads/BRANCH`, never the moving branch, with no tag, whatever `push.followTags` says, and no submodule. Phase 5 SHALL run `pr-check` on the final title and body before the push; when it asks, the run SHALL push only after the person agreed to that reason and that text, and without an answer SHALL NOT push. Outside a cloud session the gate SHALL refuse (exit 64); Phase 5's local push SHALL keep `--no-follow-tags --recurse-submodules=no`.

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

### Requirement: The publish gate releases nothing it could not check, and nothing unattended

In a cloud session `scripts/publish-gate.sh` SHALL stop (exit 2) when `--sha` is not the present tip of `refs/heads/BRANCH`, or the branch is not there, and SHALL still push the frozen commit as `SHA:refs/heads/BRANCH`. An error of the commit check (`doubt: error:`: a temporary directory or file that cannot be made, a git log that fails, also one a later command of a pipe would have hidden, a grep that exits 2) or of the scan of the pull request text SHALL stop it (exit 2), whatever is approved. In an unattended session `--person-approved` and `--shown` SHALL count for nothing, in the gate and in `keep-commits.sh`: what needs an approval stops there. While a run of `idd-all` goes on, an approval SHALL also count only when the question list of the session holds the person's consent to exactly that commit or digest (requirement "An approval in a run needs the consent in the question list"). A credential found in the commits or in the pull request text SHALL write the session's `security` hold as well as the branch's withheld record. `keep-commits.sh --security yes` SHALL write the `security` hold first, before it looks at the branch, the withheld record, an approval or whether anything is ahead of origin. Phase 5 SHALL stop on any exit of `keep-commits.sh --check` but 0, locally too.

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
