# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **`/idd-release`: what the next version holds, and a person decides whether it goes out (#1004).** For a repository that
  publishes its own plugins with `.claude-plugin/marketplace.json`. It lists every merge since the installed version with
  its pull request and issues, and what does not fit: no changelog entry, an entry under a version that is out already, an
  issue that is still open, usage that stops working and is not marked as such, CI that has not passed. It suggests the
  lowest version number that fits and says why. Nothing is changed before you choose to publish. Then it writes the
  changelog section and the README versions, and `/harness-devtools:plugin-deploy` (3.5.0 or later) does the rest; at the
  end the plugin is installed once into an empty configuration and compared. Publishing needs your own computer, because a
  cloud session cannot push a tag. Without a person, `/idd-release` prints the check and ends. The facts come from the new
  `scripts/release-scope.py`. Change `idd-1004-idd-release`.
- **`/idd-all #N` on an issue that is half done goes on from its diagnosis and does not make it again (#350).** It keeps
  the newest Diagnosis when an author who counts wrote it, `idd-diagnose` finished it, and since then the issue body has
  not changed, its type is still the one the labels and the body give, and the issue was neither closed with a summary nor
  opened again; the branch of the issue was already gone on with. `idd-diagnose` now leaves a digest of the body it read in the
  Diagnosis, and `idd-update` a digest of the block it wrote below `## Current Status`, both as an HTML comment that
  GitHub does not show, so its own updates are told from what a person wrote, there too, also after a later `idd-update`
  wrote over it. The digest shows a change, not a forgery. It prints the Diagnosis with its age, the newest trusted Verify
  and the other trusted comments after it; of the others only the addresses. Files of the issue that are missing in the
  directory (a new clone, a new cloud container) are fetched first. On any doubt the issue is
  diagnosed again, once also for a Diagnosis from before this version. The newest trusted comment says which phase the
  issue is in, not the Phase field of the body. Every check after the diagnosis runs as before, and so does `/idd-all`
  without an issue number; only the look for a deleted comment begins earlier, at the
  earliest Diagnosis that is still on the issue, so a comment of another account that was deleted since then leaves the
  merge to a person, also when the issue was diagnosed again after it: a new diagnosis reads the earlier ones. The reason
  gives both dates. A new comment, title or commit does not lead to a new diagnosis: for that, run `/idd-diagnose #N`.
  A run that goes on with a branch that has commits does not leave it when ralph-loop is not installed: it stops there and
  asks for the plugin. A Spectra change the branch already has is not proposed a second time, and the open rows of the
  newest Verify are repaired first; what a later Diagnosis or a maintainer's later decision asks for beyond it is made too.
  When `idd-diagnose` is called and posts no new Diagnosis, the run ends instead of going on from the old one. When it
  cannot be read which Diagnosis is the newest, the run says that, and does not diagnose before it is known. Changes
  `idd-350-idd-all-resume`, `idd-350-integration-findings-b`, `idd-350-integration-findings-e`,
  `idd-890-integration-findings-h` and `idd-891-integration-findings-h`.
- **How to go on with an issue that needs a pull request which is verified but cannot be merged yet is written down
  (#907).** `references/pr-flow.md` says how to start its branch at that of the first issue, that the work stops after the
  implementation, and which `git rebase --onto` takes the first issue's commits out after the merge; before that rebase
  there is no verify, no push and no pull request. `/idd-all` points there and, as before, stacks no branch itself.
  Change `idd-907-stacked-issue-docs`.
- **`/idd-config` runs in a Claude Code cloud session (#960).** `init` read the repository through GraphQL, which is blocked
  there, and took the person's own repository for someone else's: it would have written `"pr_policy": "never"`. Its
  detection now goes over REST and answers as locally. When the repository cannot be read, or GitHub names no permission,
  `init` says so and writes nothing. Before it writes it says whether the file will be there in the next container, which
  path can be committed and which fields should not be (`ci`, `verify_forbidden`, `verify_copy`,
  `project_tests.test_command`, `collaborators[].email`), and in a fork that it stays off branches that go upstream; when the target is `origin` and
  nothing else is to be set, it makes no file. `validate` says of a repository that is not attached to the session that it
  was not checked, which is no warning.
  `show` and `which` name the target when `origin` is the git proxy of the session: `find-idd-config.sh` reads such an address
  as the repository of github.com, for every skill that asks it. `show`, `which` and `validate` also say where the target
  comes from, a legacy `.md` included (`find-idd-config.sh repo --source`). A configuration at the old path that git tracks
  now stays there: no hint to migrate it, `migrate-idd-config.sh` leaves it alone, and the CI gate says to copy it by
  hand when it holds a command. Two things were wrong locally too: `init` printed the whole URL of an `origin` that ends
  in `/`, credential included, and now stops without printing it when no `OWNER/REPO` can be read; and the block that writes the
  file for someone else's repository, run by itself, wrote an empty target. Otherwise local answers and the file are as
  before. Change `idd-960-config-in-a-cloud-session`.
- **`/idd-reorganize` runs in a Claude Code cloud session, and its list says what it could not read (#959).** Step 2 is
  one command now, the same in both places: `scripts/reorganize-downstream.py list` reads the comments, the issues and
  pull requests that refer to the issue (its sub-issues and what it blocks too), the commits, the branches `idd/N-*` and
  the Spectra changes. Commits and changes are read on every branch, `idd/cluster-*` and any other name included, and a
  commit that only GitHub's timeline still names is listed as well. The references come from what GitHub recorded in the
  timeline instead of a search, so an issue whose text only looks alike is no longer listed, nor a number that stands only
  inside a code span; branches were not listed at all before. In a cloud session the history of a shallow clone is
  completed first, and origin is asked for all its branches; a local session does not ask and says so. A source that
  cannot be read is named with the reason, never shown as empty: the command exits 3, the step stops to ask, and without a
  person it ends there. A shallow clone counts as not read in a local session too, and so does the clone of another
  repository. The Re-baseline comment now leaves through `gh-egress.sh`, and only after a check that it has a line for
  every source that was not read; the command prints those lines. The cloud reference no longer says that `gh api
  search/…` is blocked. Change `idd-959-reorganize-in-a-cloud-session`.
- **`/idd-comment` and `/idd-edit` run in a Claude Code cloud session (#958, with #961).** They are called the same way
  and need no preparation: the packages of the comment check are installed when they are missing, and when that fails
  nothing is posted. The privacy level is read over REST, so an own public repository is `warn` there and no longer
  `enforce`; what cannot be read still is. An `@` name is checked against the people an issue can be assigned to; that
  list has no names, so a person gives the login. In a session that shows its texts first (#778), a comment and an edit
  can now be sent after the person saw the whole text: `idd-edit-helper.py prepare` prints `SHOWN=` and `apply` takes
  `--shown`; what is refused is refused before anything is archived. `restore` and the recovery by hand ask that hold as
  well, and restore nothing when nobody attends the session. A correction is made in place, as before, and says ahead of the write that its archive goes away with the
  container; the text from before is then in GitHub's edit history. Nobody there to answer means that an edit that has to
  be asked about is not written. Attachments are listed with size and SHA-256 and not uploaded there; when the list
  for an issue body is held back, `attach-upload.py` keeps the text, says where, and takes `--shown`. The reopen of `/idd-close`
  goes through `/idd-comment` in the cloud too, so the Current Status is updated. Local sessions behave as before.
  Change `idd-958-comment-and-edit-in-a-cloud-session`.
- **An issue whose work is on the branch of another issue says so, and `/idd-all` names the command to run first (#755).**
  When the solution is to finish and merge the branch of #M, `idd-diagnose` writes `工作在 #M 的分支上` in the Diagnosis and
  `idd-update` puts it into `### Blocking` of the body. `/idd-all #N` stopped there before too; it now adds that
  `/idd-all #M` comes first and that #N is looked at again afterwards. The check that every commit names the issue is as
  strict as before, so a branch with commits of several issues still stops at verified. Change
  `idd-755-work-on-another-branch`.
- **`verify_forbidden` in the configuration: what a reviewer of `idd-verify` must not run (#893).** A repository whose tests
  reach a person's data, a service in use or an API that costs money had no place to say so, and a reviewer ran them. Each
  entry is now copied into the rules in the prompt of the five seats that can run commands, on both backends, between two
  markers that say it is only a list. As for `ci.command`, only the user's own `.claude/.idd/local.json` counts, that of the
  main working tree for a linked worktree; a file tracked by git that holds the field stops the round,
  and one without it hides no list above it, in a second clone or in a submodule with `"submodules": "off"` either. In every
  repository these rules also say not to list all processes, their arguments or environment variables, where another
  program can hold a token. A field that does not read, or has more than 50 entries, stops the round before a reviewer is dispatched. The rules tell a
  reviewer the limit and do not enforce it; `verify_copy`, below, gives it a copy without those tests. Change
  `idd-893-commands-not-to-run`.
- **The reviewers of `/idd-verify` can be given a copy that your own command prepares (#893).** With `verify_copy` in
  your `.claude/.idd/local.json`, the round clones the repository, runs that command in the clone, for example to take
  out a test target that reaches real data, and tells every reviewer to work there. What the command left is committed
  in the clone, so that a checkout or a clone of it does not bring the test back. When the copy cannot be made, no
  reviewer is dispatched. Without the field nothing changes. Change `idd-893-verify-copy`.
- **A program writes the prompts of the five Claude reviewers on the manual fan-out (#887).** The session filled five
  templates of the skill by hand in every round, and nothing noticed a part it left out or a wrong value.
  `scripts/verify-round.py lens-prompt --role <seat>` now builds the whole prompt of a seat from the round's directory, and
  the reviewer is given only the path of that file. The requirements, the earlier rounds, the writes outside the diff and
  the spec checks are put in by the code that builds the cross-model prompt, each between its markers; the title of an issue
  is no longer part of an instruction. New in the prompt are the checkout and the commits under review, the list of earlier
  rounds itself and the paths of the attachments; a file the change itself brings at the place of an attachment is listed
  apart. A missing or empty input, or one that does not go with the others, stops before a reviewer is dispatched; until now a
  reviewer was told to report it as unknown. The diff is compared with the commits under review, file by file, so a diff that
  was taken again without the steps after it stops too. For this the start of a pull request's range is taken from its own
  base branch, and the head of `--branch` from that branch, not from what is checked out. A report of an earlier diff is kept
  aside and does not reach the devil's advocate, who waits for all lenses. A reviewer that cannot read its file answers
  `PROMPT NOT READ`, which is no report. `context` refuses issue numbers without the issue the round was made for. `history`
  records the commits in `history.json`, a review of files says `--no-range`, and the built-in profiles `prose` and
  `academic` work the same way; a profile of the configuration says how many lenses it has (`--lenses`). The workflow engine
  and the cross-model prompt are as before. A changed file that is not UTF-8 does not stop the round, and a review without an
  issue gets its reviewers. The check that the reviewed head did not move meanwhile stops when it was not told what was
  reviewed or cannot read its head; it compared the checkout with itself. Where git shows a changed text file only as
  `Binary files … differ`, its lines are put into the diff, up to 200,000 bytes a round. The prompt of each seat names the files
  whose content is still not shown, such as pictures; one that nobody read is reported as not reviewed. Changes
  `idd-887-lens-prompt`, `idd-887-integration-findings-d`, `idd-887-integration-findings-h`.
- **`/idd-all` says when a merge of the default branch put the issue's changelog entry below a released version (#897).**
  When a new version is released while a branch is open, git merges the entry of the branch into the section of that
  version, without a conflict. After such a merge `catch-up.sh` prints one more line, `→ Changelog: <path> line <n> is
  below [<version>]`, for each `CHANGELOG.md` it finds this in, with every such place, and all the lines of a place where the
  branch also corrected text. The run moves the entry back to `[Unreleased]` before
  the CI gate and the verify round. The script itself moves nothing. Change `idd-897-changelog-released-section`.
- **`idd-close` lists the proposed corrections nobody dealt with (#377).** Four skills list wrong statements in a
  `### Proposed Corrections` table, unattended runs apply none of them, and nothing read the tables afterwards. Step 3.7
  runs the new `scripts/open-corrections.py`, which reads the state of each proposal from what happened later (applied,
  declined, open, not known), shows the open and the not known ones and has them written into the closing summary, each
  under its own word; it asks nothing and stops nothing. A listed correction may be applied after the close without a
  reopen, with a note comment on the issue (`rules/issue-write-back.md`), and an Implementation Complete now says on one
  line where it departs from the Strategy. Change `idd-377-open-corrections`.
- **The Implementation Plan says where the direction was decided, so plan mode no longer collides with "brainstorm first"
  (#443).** superpowers asks for a brainstorm before plan mode unless there has been one, and every `/idd-plan` enters
  plan mode. The plan now has one line before that: `Brainstorm: 方向已在 Diagnosis 定案（<link>）` or
  `Brainstorm: 不需要（<reason>）`. With the direction still open, `idd-plan` posts no plan and sends you back to
  `/idd-diagnose`, before it asks about an open change (#497); a run of `/idd-all` ends there. No superpowers skill is called while planning, as before (#111). Change `idd-443-plan-brainstorm-line`.
- **The open questions of an issue are asked in an option box, not answered by typing commands (#422).** With a person
  present, `/idd-clarify` asks every unanswered `### Clarity Surface` row right after its scan, also when `/idd-issue`
  runs it on the issue it just made, and `/idd-diagnose` asks before it refuses: one question for each row, at most four
  a round, each with a choice `later`. `later` leaves the row unanswered, and `/idd-diagnose` still refuses while one is
  left: its gate judges the issue again after the answers are written. All answers are written at once by the new
  `scripts/clarity-rows.py`, or none when a row changed in the meantime. `--status` stays for scripts; it may now be given
  several times (only the last one counted before), and it reaches the rows of a second scan. Unattended runs, also those
  with `--cwd` on another clone, and issues in a repository you cannot write to, are as before. The refusal now gives a row
  the number that `--status` takes, counted over the whole issue body. An agent that runs `/idd-diagnose` for somebody else has to set the
  unattended signal; otherwise nobody answers and it stops (`references/unattended-contract.md`). Every stop of
  `/idd-diagnose` without a Diagnosis now ends with a line `Diagnose stopped: …`, on which `/idd-all` ends its run of the
  issue and does not go on from an older Diagnosis. Changes `idd-422-ask-unanswered-rows` and
  `idd-422-integration-findings-f`.
- **Attachments can stay on your machine instead of being uploaded (#420).** With `"attachments_mode": "local"` in the
  configuration, or `--no-upload` for one `/idd-issue` or `/idd-comment`, the files are copied to
  `.claude/.idd/attachments/issue-<N>/`, git ignores them (two lines in `.gitignore` when they are needed, and always in
  `info/exclude` of the git directory, for the branches that do not have them) and
  tracks only `_manifest.json`, and the issue or comment gets a table with path and SHA-256. Nothing is uploaded and nothing
  is asked. `scripts/attach-upload.py` reads the setting itself and stops when it cannot be read, has another value, or is
  written where nothing reads it (a misspelt key, a configuration file of lower rank). The setting is the one of the clone the
  issue belongs to: `/idd-issue` takes `--cwd` for it, and `/idd-all` passes it on. **From a folder that is no clone of the
  issue's repository and whose configuration does not name it, attachments are no longer uploaded without asking**: that
  repository may say `local`. In a linked worktree, and in a clone IDD made, `local` in the main folder's configuration counts
  as well: such a folder often has no configuration of its own. When the main folder has something else in its place, or does
  not have the folder and says `local` in another one, nothing is uploaded and the script stops. A configuration file that git
  tracks cannot lift the `local` of a folder above it: a pull request can bring one. The table stands above `## Current Status` in the issue body,
  where `/idd-update` keeps it. The
  figures of `idd-implement` follow the setting too. The files are neither copied nor uploaded, only listed, without write
  access and when the working tree is of another repository than the issue. Only a working tree that has the files can read
  them, and nothing backs them up; `idd-worktree.sh cleanup`, which `/idd-close` calls, therefore leaves a worktree in place
  that holds attachments git does not track (exit 8), and `idd-clone.py cleanup` a clone, also when they are in a
  subfolder. Changes `idd-420-local-attachments`, `idd-420-integration-findings-c` and
  `idd-887-integration-findings-h`.
- **A remote check that GitHub never started no longer counts as a failed one (#888).** With `ci.mode: remote`, a job
  that got no runner, or that GitHub did not start for a billing reason, stopped `/idd-all` as if CI were red. The close
  stage now asks GitHub: a job without any step whose annotation says that it was not started did not run, and
  everything else counts as failed. When GitHub does not answer that, the stage stops, records no failure of the commit and
  can run again; the reason says what GitHub answered, and for a 403 or 404 that the token of `gh` has to be able to read
  Actions and Checks. `gh pr checks` lists only the newest run of each check, so the stage then reads every check run of the commit: a check that failed before and was run again without being
  started counts as failed, and so does one that is skipped now and failed before. A job that failed and shares its name
  with one that passed counts as failed too, unless GitHub shows that the pass is the same job run again. When every
  check that did not pass never started, nothing is recorded against the commit. With a `ci.command` the local CI gate
  then runs on the same commit and decides, and the result says why and names the jobs of the same workflow run that
  were skipped; when GitHub refuses the merge after that, the reason gives the command that runs the checks again, and
  the next try uses the pass the gate stored. When one of the jobs that had not started was run again while the local
  gate ran, the stage does not merge, also when that job passed, and can run again. Without a `ci.command` the run stops
  with the reason, the command that runs the jobs again, and how to set it. A check that really failed stops the run as
  before. In local mode `remote_ci_failed` says which entries did not start. `idd-ci-gate.sh` takes `--mode local` for
  this. The run does not run a job again by itself. Changes `idd-888-checks-that-did-not-run` and
  `idd-890-integration-findings-h`.
- **`/idd-all rest` handles the open pull requests first and the issues afterwards (#940).** On the PR path the run takes
  over the open pull requests it may, one at a time: opened by this account, with commits of this account only, from a branch
  `idd/N…` of this repository into the default branch, for exactly one open issue, not a draft, without a label, a requested
  review, changes that a bot asked for, a title such as `[WIP]`, a CI failure on record for its head commit or a conflict, and with nothing that says a person is to look first or is working on it. Nobody may have said or
  changed anything about the issue since the pull request was opened (or since the Diagnosis before it). Each is verified, fixed on its own branch and verified again when there are findings, and
  merged and closed by the close stage that every other issue goes through, with the same checks. Every other pull request
  is left for a person: the report lists it with the reason, and its issue is `existing work` as before. The first other
  issue begins only then, on a default branch that has the merged pull requests. When the pull requests, or an answer about
  one, cannot be read the run stops instead of going on as if there were none. The same rules are asked again right before
  the merge, and those about people also before a push; a pull request that a person closed meanwhile is not opened anew, nor is a deleted branch pushed again. The
  report has pull requests and issues in parts of their own. A pull request whose text leaves the merge to a person is left:
  the text of a run with `--review` or of a cloud session now says so whatever its verify found, and so do the texts older
  versions wrote. When only findings to fix are left, the text now says that a later rest run may go on.
  `check-existing-work.sh` has `--pr-limit` and names its own limits apart from reads that failed (`limits`). A rest run that began before the update goes on as it began. Change `idd-940-rest-open-prs-first`.
- **`/idd-all` started in a linked worktree says how to go on, and the clone can be put where you want it (#880).** The run
  still stops at the spec preflight there, before anything is made, but it now prints the `idd-clone.py create` command for
  the issue, ready to run, where the clone goes, and how to start again with `--cwd`. The clone brings the main folder's
  `.claude/.idd/local.json` along, so the CI gate finds its command. `idd-clone.py create` has `--dir <place>` for an agent
  that may write only in its own worktree. A place is taken outside every git repository, or at
  `.claude/worktrees/clone-<N>` of a linked worktree of the repository. It is recorded in the git directory the worktrees
  share: `create`, `cleanup`, `list`, `idd-workdirs.py list`, `/idd-close` and `close-stage.py handover` find the clone
  there. When the recorded clone is not there now, `create` stops and says how to take a moved one back or forget it; it
  makes no second one. `create` no longer reuses the clone another checkout of the same origin made.
  `idd-worktree.sh cleanup` (exit 7) and `idd-clone.py cleanup` (exit 5) now keep a folder that holds another git repository
  with something of its own, also in a folder git ignores. `/idd-close` removes the clone before the worktree. Removing the
  worktree by other means removes the clone with it. Change `idd-880-linked-worktree-clone-command`.
- **A maintainer can decide to merge a verify round that lacks only the cross-model seat, because its Codex quota was
  used up (#890).** `close-stage.py run --accept-report` refused such a round whatever the person decided, so it was
  merged by hand, past every other check. The decision now can say so: `idd-comment --approve-merge=<report>
  --without-cross-model` writes a `Merge decision` line that ends in "without the cross-model seat (its quota was used
  up)", and the close stage then sets aside that one gap and nothing else. That the quota was used up is not taken from
  the report: `verify-round.py check` leaves a record in the state folder of the clone, for that text and that commit, and
  only when no other reviewer is missing. On doubt there is none: after a round of the workflow engine, whose answer does
  not say which seats completed; when the cross-model seat was sent at all; and when the report or a reviewer's text
  reads as if the coordinator had stood in for a seat. An unattended run and a cloud session cannot decide it. The
  result, the squash message and the closing summary say that no cross-model reviewer took part. A run that stops for that
  one gap names this way in its reason. A round verified before
  this version has no such record. **Stricter than before, for every `--accept-report`**: the Decision comment has to be
  by the account of a person that may write to the repository, or that the run uses; one by a GitHub App was accepted
  until now. Change
  `idd-890-merge-without-cross-model-seat`.
- **Issues started together that change the same files are suggested as one cluster PR (#374).** `/idd-all #A #B` opens one
  pull request for each issue, so when several change the same file, each merge can make the others rebase. Before
  the first issue starts it now compares the files that the Diagnoses name (`scripts/issue-overlap.py`) and shows each group
  with the files it shares. On the PR path, when you are there and can push, it asks: run them one by one as before, or
  leave the group out for `idd-implement #A #B --pr`. Any other run only reports it. `idd-implement #A #B` prints the same
  comparison and goes on as before. Only a Diagnosis that is already on the issue is compared: diagnose a new batch
  first with `/idd-diagnose #A #B`. What is not compared is said, with the reason: an issue whose Diagnosis cannot be
  read or names no file, a file that the Diagnosis lists as not changed or strikes out, a name that fits no file or
  several. CHANGELOG, README, `plugin.json` and `marketplace.json` do not count. A single issue and rest mode do not change, and other open pull requests are not looked at. Texts that
  said `/idd-all #N #M --pr` makes one cluster PR now name `idd-implement`. Change `idd-374-issue-overlap`.

### Changed

- **`/idd-all rest` reaches the first issue nobody works on without a full check for each one before it (#954).** `next`
  ran the existing-work check once for every candidate, and each run fetched the branches and both lists of pull requests
  again. It now asks about the first candidate by itself and, when that one has work, about all the others in one call (at
  most 100 at once). The one it hands out is asked about once more right before that, so a pull request opened meanwhile
  is still seen. Each candidate is written into the run as soon as it is decided, as before. `check-existing-work.sh`
  reads eight issues at a time (103 issues of this repository: 14 seconds instead of 57), and a read that fails for one
  issue no longer makes the other issues of the call `unknown`. When a read of that call failed, only a pull request
  that blocks for sure is taken from that call; every other candidate is asked about by itself, so a branch that a merge
  left behind is not recorded as work. Change `idd-954-ask-about-many-at-once`.
- **A probe of the cross-model seat says when its call could not be ended (#885).** When the time of the probe was up and
  the system refused the signal, `codex-call` went on until its own limit, and the line was that of any other timeout. The
  line of `verify-round.py probe` and `close-stage.py init` now also says `the call (pid N) could not be ended`. The answer
  is still "cannot tell", with the same exit code. Change `idd-885-probe-names-pid`.
- **The actionability gate is one script that the skills call, not a block each of them carries (#370).** The steps around
  the gate's rules (fetch the latest trusted Diagnosis, read the three signals, ask for the verdict, print it) stood in
  `idd-implement` twice, in `idd-plan`, in `idd-all` and in the reference, and as a variant in `idd-list`; a test held four
  of them equal, which does not show that they are right. `scripts/actionability-gate.sh` does it now. For one issue the
  verdict, the printed text and the exit codes are those of the block. `/idd-list` hands it the whole listing at once and
  prints less: one line for each issue with its group, every verdict before the first raw text, only the texts that
  withheld an issue, and none longer than 300 characters (a longer one is cut and says so). 47 open issues, 41 of them
  not diagnosed, take 48 lines and not 235, and a long text can no longer push a verdict out of the output. An issue whose row in the
  listing lacks a field the gate reads (`state`, `labels`, `body`, `comments`) is a gate error; a missing body no longer
  reads as "nothing blocks". `/idd-all` Step 3b.1 stops when the comments cannot be read, and does not hand
  `spectra-discuss` an empty or an older Diagnosis. The routing tables of the three skills are keyed on `VEXIT` and `TIER`,
  the fields that are printed. A repository whose owner has `_` in the name (GitHub Enterprise Managed Users) is accepted by
  `scripts/block-values.py`. Change `idd-370-gate-script`.
- **`/idd-update` writes "nothing blocks" one way (#336).** The actionability gate reads `### Blocking`, and earlier status
  blocks said "no blocker" in more than 35 spellings. The section is now exactly `- (none)`, with any explanation on the next
  line; before the body is sent, the gate's own helper checks it (`idd_blocking_written`), and a different spelling, a
  list item under `- (none)` or an empty section is not sent. The reader is unchanged: what is already in a body is judged as
  before and is replaced by the next update. `references/actionability-gate.md` records the decision and the rejected
  alternative. Change `idd-336-blocking-producer-contract`.
- **`/idd-plan` asks before it goes on with a change that an interrupted run left behind (#497).** It used to put the
  name of that change into the plan, and `idd-implement` applied it after the approval, although nobody had seen its
  proposal and its spec delta. `idd-plan` now stops and asks: discard it and propose anew after the approval, or post its
  proposal, spec delta and tasks on the issue first, so that approving the plan approves them too. No answer changes
  nothing. A discarded change is kept in the git directory of the repository, when it was committed its removal is a
  commit of its own, and its name is not used again; `idd-clone.py cleanup` keeps a clone that holds one. While
  another live session holds the tree lock it asks nothing and ends as Aborted: the change may be the one that session
  is implementing. When a run ends before it posted a plan and an earlier approved one still names the open change, it
  says that `/idd-implement` would apply it. The new `scripts/leftover-change.py` shows and discards.
  `idd-tree-lock.sh mine` says whether the lock is the caller's own, so that a run which ends early gives back what it
  took and nothing else. Change `idd-497-open-change-choice`.
- **BREAKING: five commands are left to type, `/idd-issue`, `/idd-all`, `/idd-list`, `/idd-close` (#457) and the new
  `/idd-release` (#1004).** The other 15 skills
  have `user-invocable: false`: they are not in the `/` menu and typing `/idd-diagnose #42` no longer runs it. Claude and
  the other skills call them as before, and `/loop` can. Say what you want ("just diagnose #42"), or put the command
  in a sentence ("please run /idd-verify #42"); the README has examples. Nothing asks you to run `/idd-update` any more:
  `/idd-all` synchronises a meeting issue before it lists what is left for you, `/idd-plan` does so before it writes a
  Meeting Plan and stops when somebody who can write to the repository posted one that was not aborted since, and reopening an issue relies on `idd-comment`. `/idd-list` shows an
  issue without a phase as `(no phase)` and suggests no command for it. The next step of `/idd-list` and other skills is
  still written as a command. Change `idd-457-four-entry-points`.
- **`run-all-tests.sh` runs several suites at the same time (#466).** It started a suite only when the one before it had
  ended. It now runs as many at once as the machine has cores, 8 at most; `IDD_SUITE_JOBS=<1 to 99>` sets another number, and
  1 is one after another as before. A suite with a file `alone` next to its `test.sh` runs when no other suite does: the
  six that put a file into the real checkout for a moment, and the three that already use every core themselves. The
  table, the order of its rows, the exit codes, the limit of each suite, `IDD_SUITE_SHARD` and `IDD_TEST_BIN` are as they were; a line
  under the table says how long the whole run took. A signal that ends the run now ends the suites that run too, with
  the programs they started, and so does the limit of a suite on a machine without a `timeout` command.
- **More of the older requirements name the test that checks them (#487).** Since #480 every new or changed requirement
  needs a test that carries its marker, or a line that says why none can be written; the older ones were left as they
  were. This is the first batch of those: the tests of `correction-archive`, `mention-markdown-safety` and
  `in-place-correction` (one of its requirements is left for later) now carry the marker that `spec-change.py links`
  reads, and for nineteen Scenarios the test was first extended, so that it checks all the Scenario says. `links` against
  the empty tree lists 112 items, 132 before. The requirement about the verify profiles no longer calls the `code`
  profile the same byte for byte; it names what defines its four lenses, their tasks, its input and its freshness gate,
  and says that the spec context is given in addition. The grep helpers of the suites (`assert_grep`,
  `assert_output_grep` and the other four) now fail on a needle of several lines: `grep` is content with any one of
  them, so the check that the regression reviewer gets its own task passed with another reviewer's task in its place.
  No behaviour of a skill changes. Changes `idd-487-code-profile-wording` and `idd-487-fix1`.
- **The merge-completeness specification names the false listing of a commit that sets a line back which main also edited
  (#920).** When the branch changes a line and sets it back to its merge-base value, and main gave that line a third value
  before the squash, `/idd-close` Step 1.55 lists the commit although everything landed. That was already known deviation
  D4, without an example. It stays: the same trees are also a history in which the set-back was really lost (a first
  pull request edited by hand, then a squash that drops it without a conflict), and two fixtures pin both. No behaviour
  changes.
- **A pull request runs its bash 3.2 suites on Linux and no longer waits for a macOS runner for them (#965).** The CI job
  `bash32` took a macOS runner for every commit of a pull request and was its slowest check. It now runs the same nine
  suites on Linux, with the bash 3.2.57 of the official image, pinned by its digest. After a merge to `main` it runs them
  on Linux and on macOS, so what only Apple's bash or the BSD `sed`, `awk` and `grep` show is seen after the merge, not
  before. The job `swift-macos` still needs a macOS runner on a pull request, and `bash32-full.yml` stays as it was.
  Nothing changes in the plugin itself.
- **A stop mode now also decides how deep a `/idd-all --review` run fixes (#886).** Such a run fixed Blocking findings
  only, even with `--stop exhaustive-all`, so "fix everything, but a person merges" could not be set. With a stop mode,
  from `--stop` or from `verify_stop.mode` in the config, a `--review` run now fixes In-scope fix findings too and stops
  where the mode says; it still never merges and never closes, and its pull request keeps the text of a `--review` run
  (or of a cloud run). In-scope fix findings the mode leaves are listed in the report, and when a finding left is a
  security vulnerability nothing is pushed. This holds for a cloud session and for rest mode with `--review` as well.
  When your config sets `exhaustive-all`, a `--review` run can take more rounds than before, since that mode has no
  round limit. Without a stop mode nothing changes, and a sub-run of `/idd-all-chain` still fixes Blocking findings
  only. The argument hint of `/idd-all` now names `--stop`. Change `idd-886-stop-mode-review-depth`.

### Fixed

- **The cloud checks accept the risk descriptions in the planning and diagnosis templates (#989).** The short API key
  prefix used to match inside compounds whose first word is risk, task, disk or the like, and one such line in a commit
  or a pull request stopped the whole cloud session. Right behind a vowel letter the prefix now counts only when a long
  key follows: 24 letters and digits in a row anywhere in the key, or the word of a known vendor and 32 characters.
  Anywhere else it counts as before, so a key is still found behind an escaped line break, a color code or an encoded
  sign. The checks also read bytes now, whatever the locale: a key in a line that is no valid UTF-8, or behind a NUL
  byte far down in a file, could go out unseen. For the same reason a full-width space no longer ends a URL in a UTF-8
  locale: a URL with a port, such a space and an `@` are held as a URL with a password. A key still stops publication
  and holds the session. Changes `idd-989-cloud-secret-boundaries` and `idd-989-fix1`.
- **A rest run does not start over work that was committed on the local default branch and not pushed (#976).** `next`
  asked about pull requests, branches and the local `idd/` branches, so an issue that was done on `main` and not pushed was
  handed out and done again from `origin`. A commit on the local default branch that `origin/<default>` does not have now
  counts as existing work of the issue it names, by the rule of #857: a subject that ends in `(#N)`, or a line that starts
  with `Refs` and names it. The reason names the branch, the commit and what to do next, and `start` lists the issue apart. The
  branch is the one GitHub names, whatever is checked out. A commit whose change `origin/<default>` has by another commit (a
  cherry-pick, a rebase merge) does not count; several that were squashed into one there still do. When the repository has no
  `origin/<default>` to compare with, such an issue is recorded as not determined, and `start` says so; both name the `git
  fetch` that gets it. A local `idd/` branch that was cut from the local default branch is no longer named for a commit the two
  share. When git leaves one of these branches out as broken, `start` and `next` exit 3. The local branches and commits are read once more right before an issue
  is handed out. An open pull request is left for a person when that branch has a commit of its issue it does not have.
  Nothing is fetched or pushed there. Change `idd-976-commits-not-pushed-yet`.
- **A rest run sees that a session works on an issue in a clone it put elsewhere (#940, #880).** Before it takes over an
  open pull request, `/idd-all rest` looks for a clone of its issue, and it looked only below the main folder. A clone
  made with `idd-clone.py create --dir <place>` now counts too, also when its folder is not there at the moment; the
  reason names the command that removes the clone, or that forgets a place where nothing is left. When the record of those
  places cannot be read the pull request is left for a person. The command is printed whole, however long the path of the
  repository is. Change `idd-940-clone-put-elsewhere`.
- **An old issue gets an answer from the existing-work check, however many pull requests were merged since (#955).** The
  check read the newest 100 merged pull requests and said `unknown` for every issue older than those, so `/idd-all rest`
  never handed such an issue out. It now reads on, page by page, down to a pull request older than the oldest issue it was
  asked about, and no further. The limit is 1000 merged pull requests (`--pr-limit` sets another), and 30 pages of the
  list, which also holds the ones closed without a merge; only beyond them is the answer `unknown`, and the reason says
  down to which day it read. A page that cannot be read no longer hides what was read before it, and `/idd-list` names
  only the issues for which the rest of the list matters. A pull request is no longer missed when another one leaves the
  list between two pages (it is reopened, or an open one is closed). The list of open pull requests is
  read page by page too, up to 1000 instead of 100: in a repository with 116 of them, every issue was `unknown` and a rest
  run tried each one in vain. With 1000 or more, `/idd-all rest` begins no run and says why. Change `idd-955-merged-list-down-to-the-issue`.
- **`close-stage.py settle-merge` refuses what `push` refuses (#761).** In the directory of a rest run that recorded the
  issue, or that was stopped, it answers `unsettled` and names `/idd-close` instead of handing over the close.
- **The rows the verify of PR #962 left open, and the old locks of #612.** Change `idd-888-verify-962-low-rows`.
  - The guardrail table of `/idd-all` said that a remote check that cannot be read counts as failed. It never did: the
    close stage stops with `not known:` and records no failure (#888).
  - Going on with a Plan issue while a person is there, `/idd-plan` now gets the address of the newest Verify with open
    rows, puts those rows first in the plan, and hands them to `idd-implement` (#350).
  - Reviewers are told that an archived change is not held against the code whatever the issue declares about its specs,
    also `legacy`, `third-party-clone` and `declined` (#901).
  - When the local CI gate could not stop its check, the close stage names the process group in the reason it stops (#884).
  - A clone made with `idd-clone.py create --dir` is found again after the main folder was moved, and the mark of a clone
    that is used again names the main folder where it is now (#880).
  - `/idd-all rest` takes the comment `## Spec tasks (change …)` for what it is, a comment of IDD, and no longer leaves the
    pull request to a person because of it; the same for ``## Open change `…` `` and `## Plan Aborted` from before the pull
    request was opened. After that they are a person's decision, and still hold it back (#940, #497).
  - A tree lock of the old format, without a start time, no longer counts as held when its pid belongs to a process that
    started more than an hour after the lock was written (#612).
- **An issue of a rest run that takes longer than 24 hours can be merged (#911).** Nothing writes the state of a rest
  run while one issue is in flight, and after 24 hours the close stage no longer found the run: `rest-review` printed
  `unreadable`, and the issue stopped at verified although the session still held the run. For an issue whose record
  names its rest run the close stage now reads the run however long ago it last wrote, as the check of the token does.
  The checks right before the merge or the push are the same as before. A new `start` still replaces a run that has
  written nothing for 24 hours. Change `idd-911-idle-rest-run`.
- **`close-stage.py reset`, `init` and `delete-branch` no longer act on a result that another session has replaced
  (#761).** Two sessions on the same named issue share one lock. `reset` decided before it had that lock which files go,
  and `init` whether it may replace the run that is there, so either could part a merge that began meanwhile from its
  record; both now decide again under the lock. `delete-branch` wrote its `branch_cleanup` without the lock; it now
  reads and writes the result under it, and keeps a branch whose deletion it could not record. The reader of the premise
  score also skips HTML comments, which GitHub does not draw: a score that stood only in a comment let a rest run
  implement and merge the issue. Change `idd-761-second-looks`.
- **The clean-up of Phase 6 removes only what belongs to its own run (#620).** When another `/idd-all` took the issue
  over, the first run still removed that run's state and the unattended marker once it had printed its report, and the
  other run then stopped at verified. Phase 6 now cleans up with one command that carries the run id of Step 0.7:
  `close-stage.py reset --run-id … --finish yes --keep-stopped yes`, two options that can now be given together. It
  exits 4 and removes nothing when the record is another run's, or when another run makes the state folder meanwhile. A
  meeting run cleans up with the same command. A run that stops before Step 0.7 has no record of its own: it clears only
  the marker it wrote, and leaves the files of that issue to the run they belong to. `init` exits 3 with a reason, not
  with a traceback, when it cannot make its state folder. The tests of the lock of an issue go by the order of what
  happens, not by seconds, and cover the second looks under that lock. Change `idd-620-run-state-tests`.
- **The error paths of the gate's answer file, and what is left of it after a run (#639).** When the gate cannot look at
  the name of its answer file it no longer takes that for "nothing there": before the move it writes nothing, and after
  the move it removes what is at the name, or names it, and the warning gives the cause of the failed look.
  `close-stage.py reset` and `init` now remove the answer file of the run they remove or replace, also one written while
  `reset` waited for the lock, so Phase 6 of `idd-all` has no file left to delete by hand. The stop-mode record is not
  written when the gate's answer names a round and `next`'s names none; it is written when only closing the state folder
  fails. Values from the answer file are escaped in the messages, and `stop-mode-log.py summary --json` escapes C1 and
  bidi controls. Change `idd-639-gate-answer-error-paths`.
- **An issue whose title has no English letter or digit gets the branch `idd/<N>` (#935).** The name was `idd/<N>-`,
  which `/idd-all` in rest mode refused to push at the very end, after implement and verify. The name is now made and
  judged in one place, `scripts/lib/branchname.py`, for `/idd-all`, `/idd-all-chain`, `/idd-implement` and
  `idd-worktree.sh`; a title of both languages keeps its English words (`idd/<N>-pdf`), and a title that could not be read
  stops before a branch is made. Rest mode checks the name of the branch before the diagnosis, by the rule of the push.
  A run that is on `idd/<N>-` goes on with it and can push it; nothing has to be renamed. `/idd-all` and
  `/idd-implement` find such a branch by the same rule, on origin too and beside an empty `idd/<N>`, and stop when both
  have commits of their own. The meeting clean-up, the degrade check and the report of `/idd-all`, Step 1.55 of
  `/idd-close` and the clean-up note of `idd-worktree.sh` now also see a branch without a slug; Step 1.55 checks every
  local branch of the issue, not only the first, and the report names every one. `/idd-implement` reads the default
  branch itself before it makes a branch, and `idd-worktree.sh create` refuses a blank `--slug` (exit 2). The Spectra
  change of such an issue is `idd-<N>-change`.
  Change `idd-935-branch-name-without-a-slug`.
- **`idd-diagnose` asks `idd-route` about the agents that were recorded, not about four written names (#950).** Three of
  the four were 4.x Claude models, so the records of 5.x models and of `claude-fable-*` matched no candidate and the
  recommendation fell back to the static rubric. `scripts/route-candidates.py` now reads the names from the repo's stats
  file and the global one, one for each version family; a new model needs no edit. `/idd-route:recommend` uses the same
  script. Change `idd-950-route-candidates-from-records`.
- **`/idd-all` no longer asks for a clean working tree or makes a branch for an issue that is already diagnosed as a
  meeting (#662).** In PR mode it stopped at uncommitted changes, or on another branch, before it had read the type. It
  now reads the latest trusted Diagnosis first and leaves the tree and its branch alone when that says meeting, to the end
  of the run and in a batch, also when an `idd/N-…` branch of the issue is checked out; a cloud run that stops does not push that branch. When the new Diagnosis of the same
  run says something else, or cannot be read, the run stops before the implementation, because it has no branch.
  The report of a meeting run that stopped at diagnosed says that `/idd-all #N --no-pr` writes the Meeting Plan. An
  attachment manifest that the diagnosis wrote stays uncommitted in the working tree. Change `idd-662-meeting-no-branch`.
- **`/idd-all` no longer stops at the configuration file the CI gate told you to write (#904).** In a repository that does
  not ignore `.claude/.idd/`, writing `ci.command` into `.claude/.idd/local.json` made the next PR-mode run stop at "PR
  mode needs a clean working tree". That check, and the warning after a meeting run that foretells it, now leave out an
  **untracked** `.claude/.idd/local.json`, and untracked files below `.claude/.idd/attachments/issue-<N>/`, which a meeting
  run leaves there. One that git tracks and that was changed, or that was added to the index, still stops the run. Change `idd-904-own-config-not-dirty`.
- **The text of an issue can no longer draw a second verdict line in the output of the actionability gate (#371).** A
  `### Blocking` or `### Complexity` line that held U+2028, U+2029 or U+0085 was one indented line to `sed`, but a reader
  that breaks lines there saw a `gate #77:` line at column 0, an early `>>>raw` and text after the block. The helper now
  shows each of the three as `␤`; Chinese and every other character are unchanged. In the rows of `/idd-list` the
  text of someone else now stands in double quotes. Change `idd-371-line-separators-in-raw-text`.
- **One failed request no longer turns a maintainer's meeting issue into code work (#397).** `/idd-diagnose` looks up who
  opened an issue whose body says `## Type: meeting`; when the lookup failed it guessed a type from the content, and an
  unattended `/idd-all` could then implement and merge it. It now asks once more, and when there is still no answer it
  stops with `Diagnose stopped: author lookup — …` and writes no Diagnosis. `/idd-all` ends the run of that issue there and
  does not route on an older Diagnosis. The block of the lookup carries the issue number and the repository itself, so a
  value that was not filled in is reported as that and not as an author who could not be found. Issues that do not declare
  a meeting are diagnosed as before. Change `idd-397-author-lookup-fails-stops-diagnose`.
- **`/idd-implement #a #b #c` asks the actionability gate about every issue, not only the first (#340).** A parked or blocked
  issue further down the list got a place on the shared branch and an Implementation Plan. The gate now judges the whole
  list before the tree-lock, the branch and any comment, prints every verdict, and starts nothing when one issue is
  withheld, is a meeting or cannot be read. `/idd-plan` takes one issue and `/idd-all` runs its issues one after the other,
  each with its own gate; they are unchanged. Change `idd-340-gate-every-cluster-issue`.
- **The cross-model seat no longer reports IDD's own sentences as an injected instruction (#872).** `verify-round.py
  codex-prompt` put a second pair of markers around files that already had one, so the explanation of the inner pair was
  data of the outer one. A file that is as the step that writes it leaves it, word for word up to its first marker, is now
  taken as it stands; anything else is marked as before. In the record of writes outside the diff, only what was found and its state stand between the
  markers; how to read a state is said before them, for every seat. Change `idd-872-single-fence`.
- **Reviewers no longer report that an archived change does not agree with the code (#901).** The documents of an archived
  change are never rewritten, but the rules of the reviewers did not say so, and a row nobody may fix came back in every
  round or ended as a follow-up issue without work. The rules of every seat now say that such a document is no finding,
  and that the same error in a main spec is one, reported on the main spec. Change `idd-901-archived-documents`.
- **A row that was left unfixed on purpose is no longer shown to the reviewers as a claimed fix (#894).** From the second
  round on, `verify-round.py history` marked every In-scope fix row `fix claimed` as soon as a commit followed, so the
  seats checked a fix nobody had claimed and reported the row again. The plan of a fix round can now say
  `**Not fixed**: row <n>, <reason>`, one row a line. A LOW, INFO or P3 In-scope fix is then marked `not fixed`, with the
  reason, and a reviewer does not report it again unless the reason does not hold; a Blocking row or a higher one is marked
  `open` and is still reported. The coordinator copies a `not fixed` row into the new report, and `check` refuses a report
  in which such a row has no row of its own, so that it still counts and `/idd-all` still files it. Change `idd-894-not-fixed`.
- **The local CI gate no longer waits without a limit for a check that it cannot stop (#884).** When the time of a check
  was up and the system refused the signal that ends it, `scripts/idd-ci-gate.sh` waited until the check ended by itself,
  so `ci.timeout_seconds` had no effect. It now ends about ten seconds after that limit at the latest, still with exit 2
  (timeout), and says on stderr which process group was not stopped and may still be running. Only
  the process the gate started is looked at, and `idd-all` says so. Change `idd-884-gate-bounded-wait`.
- **The test of the probe that cannot end its call also looks at the clock (#889).** It added up the limits of
  `Popen.wait` and `time.sleep`, so a program that waited in another way (`os.waitpid` in a loop, `select`) passed however
  long it took. `probe-end.py` now also fails when more than 30 seconds go by between the end of the time of the call and
  the removal of the folder of the probe, and when that folder is never removed. Test code only.
- **A command that runs out of time in the `git-fixture-isolation` suite is reported as that (#879).** On macOS the signal
  to a process group that holds only an ended, uncollected process is refused, and the suite ended with
  `PermissionError` in place of `disposable fixture process timed out`. It also waited without a limit for a child in
  another session that still held the output, and for a command it could not end; that wait is now five seconds at most. Test code only.
- **The verify gate and the report templates say what a report without a finding looks like (#906).** `verify-gate.py`
  refuses a report that has no findings table, also when there was nothing to put in it, and neither its message nor the
  report templates of `idd-verify` said so. The message now ends with `with no findings, keep the table with its header
  row only`, and Step 4 says it in both templates and in the rules below them. What the gate accepts is the same. Change
  `idd-906-zero-finding-table`.
- **`followup-ledger.py apply` says when it did not take a result from `new` (#895).** An entry of `new` for a row that is
  recorded already changes nothing in it. Written there in place of `filed`, the number of a new issue was dropped, and
  the answer was `ok` with an empty `reason`. `reason` now names each such row and what to put into `filed`,
  `not_filed` or `pending`, or the outcome the row keeps; the status, the exit code and the ledger are the same. Step 5b of `idd-verify` says to correct the
  decisions and to run `apply` again before it posts. Change `idd-895-ledger-not-taken`.
- **`/idd-all` no longer lets the shell read the text it writes for a pull request (#892).** The summary and the related
  issues stood in a heredoc that expands, and the title in double quotes: a code span the model had not escaped was run as
  a command, and the pull request lost that part. Each of the three now has a heredoc of its own that expands nothing, on
  every path that opens or refreshes the pull request, so the model escapes nothing. Change `idd-892-pr-text-no-expansion`.
- **A follow-up issue is filed also when the repository lacks the labels `confidence:confirmed` and `priority:P3`
  (#881).** The filing command that five skills follow (`references/ic-r011-checkpoint.md` section 1.2) and the one for a
  residue in `idd-close` always passed both, and a label that does not exist refuses the whole create; GitHub's default
  labels hold neither. Both commands now ask `scripts/issue-labels.py` first, as `idd-issue` does: the issue is created
  with the labels the repository has, and stderr names the ones left out. A type becomes a label by the same table, so
  `feature` is `enhancement` where only that exists. Change `idd-881-follow-up-labels`.
- **`idd-close` checks a merged pull request also in a clone that never had its branch (#898).** Step 1.55 asks whether
  every commit of the branch landed, and the head of a squash-merged pull request whose branch was deleted is in no other
  clone: there it only said "could not verify". It now fetches `refs/pull/<N>/head` from `origin` first, which GitHub
  keeps, without making a branch or a tag. When that fails the note is as before and the close goes on. With an `origin`
  that is another repository than the issue's, only origin's own pull requests are fetched. Change
  `idd-898-fetch-pull-head`.
- **A pull request that an issue names in its own Current Status is seen before work starts (#871).** The existing-work
  check read pull requests, branches and commits, not the issue: with `**PR**: #327` under `## Current Status` and a
  pull request that does not mention the issue it said `clear`, and a run could do the same work again. An open pull
  request named there is now evidence (E7) and counts like one that declares the issue. Only the pull requests the line
  starts with count, as in `#327`, `PR #327`, `draft #327` or `(#327)`; `none yet, wait for #327` names none, and the
  reason then says that 327 was not counted. `idd-update` keeps the line when it rebuilds the block. When the issue's
  author cannot write to the repository the pull request is shown, in the reason too, and decides nothing, since anyone
  can open an issue. `idd-close` is unchanged. Change `idd-871-pr-in-current-status`.
- **The last check before a post also knows the home directories of Linux and Windows (#953).** In a local session only
  the macOS form `/Users/<name>` was found; `/home/<name>` and `C:\Users\<name>` went out. In a repository the user
  cannot write to (level `enforce`) they are now refused with exit 10; at `warn` and `light` the text is sent and one
  warning names them, as for an email address. The Windows form is found with slashes in place of backslashes too;
  `C:/Users/<name>` holds the macOS form, which is refused at every level as before and which no flag releases.
  Accounts of CI services, container images and the system, such as `runner` or `vscode` (a closed list in
  `rules/privacy-scrubbing.md`), do not count, nor does a `/home` directly after the host of a web address or below a
  folder of the project; a web route written alone, one in a query, or a `/home` below a folder whose name ends outside
  ASCII, such as a Chinese one, does. A path the user confirmed goes out with `--email-attested`. A cloud session keeps
  its own check. Changes `idd-953-home-paths`, `idd-953-fix1` and `idd-953-fix2`.
- **A verify report is not corrected in place any more (#538).** `/idd-comment --type errata` on a report the run had
  posted itself edited it, and the verify gate reads only a report nobody edited: one corrected sentence turned a clean
  report into `unparseable` and cost a whole round of verify. `/idd-edit --correct` now refuses a comment that opens with
  `## Verify: #N`, whoever posted it, and `/idd-comment --type errata` posts an errata comment instead and puts no note
  on the report. The skills that propose corrections offer that errata comment for a verify report, not `--correct`.
  `--append`, `--replace` and `--prepend-note` still edit it after they asked. Change
  `idd-538-verify-report-not-corrected`.
- **The spec contract says how to read `missing` of `spectra coverage` (#899).** With a marked test for every Example,
  `spectra coverage` still lists each Scenario itself, an entry whose `example` is `null`. `references/spec-wrapper.md`
  now says that this is expected and needs no marker, that an entry with the name of an Example is one without the
  marker, and that the link check decides. Change `idd-899-coverage-scenario-entry`.
- **The spec contract says what to do when an archive is done again after `git reset` (#902).** The snapshot of the
  archive that was undone is ignored by git and stays, so `spectra archive` stopped with "Archive recovery snapshot
  already exists" and a run without a person ended there. Step 5 now has a block that moves the snapshot aside, without
  deleting it, when the change is back under `changes/`, is not in the archive and the main specs are those of HEAD;
  otherwise it stops and says why. Change `idd-902-archive-again`.
- **`idd-implement` says how a Spectra skill is run when the session does not have it (#560).** The spec contract has
  the rule since #613, #648 and #513: follow the text that Spectra's command prints, in the clone the run works in. The
  two calls that `idd-implement` writes itself (propose and apply) did not name it, so a session without those skills
  could still end at `Unknown skill`. No new skill and no wrapper. Change `idd-560-implement-names-the-rule`.
- **On Linux the tree lock no longer depends on the wall clock to tell a live holder from a reused pid (#612).** The
  start time that `ps` prints there is computed from the boot time, which may move when the clock is stepped; the lock of a
  live session could then be taken for a stale one. Where `/proc/<pid>/stat` can be read, the lock now records its field
  22 with the boot it counts from, `start=proc:<boot id>:<ticks>`; macOS goes on with `ps`. A value is compared only with the same source; an unknown one is
  left to the pid, as before. `pid_start=` stays empty beside the new line, so an earlier version of the plugin on the
  same machine goes by the pid and takes no live lock. Change `idd-612-proc-start-time`.
- **`process-attachments.sh` no longer drops or overlooks files that were never uploaded (#420).** `download`, which every
  `/idd-diagnose` runs, rewrote the manifest without the entries that have no URL; it keeps them now. `check` reads the table
  of local attachments on the issue. `verify`, the check of `idd-close`, compares the content of every file with the SHA-256 in
  the manifest, where it looked only whether the file is there: a changed file is now reported (exit 1). A local file that is
  not in this working tree gives a warning, with the path when the main working tree has it, and holds nothing up. A download
  no longer writes over a file that is there unless that is what the same URL gave before, and two sessions no longer lose
  each other's entries. Change `idd-420-local-attachments`.
- **The release IDD makes for attachments no longer becomes the latest release of the repository (#945).** The first
  attachment of a repository makes the release `attachments` there. It was made like a version of the program, so
  `/releases/latest` could lead to the attachments, for a download link in a README and for an updater too. It is now a
  prerelease that is not marked as the latest. The addresses of the attachments are the same as before; the release page
  shows the label "Pre-release". A release that is there already is not changed. When yours is the latest one, run
  `gh release edit attachments --repo OWNER/REPO --prerelease --latest=false`. To create the release, and for that
  command, `gh` has to be 2.19.0 or later: an older one does not know `--latest`, so the release is not created and the
  file is not uploaded, and the script prints what `gh` said. Changes `idd-945-attachments-release-not-latest` and
  `idd-945-fix1`.
- **A rest run goes on with the issue it was working on after the computer was restarted (#933).** The run knows the
  directory of an issue by its device number and inode, and on macOS a volume can have another device number after a
  restart: `where` and `here` then said that the untouched directory was not the one the run recorded, and the issue had
  to be recorded as stopped. A directory with the recorded inode on the volume of the run's working tree is now that
  directory; a copy, another clone, or a folder of another volume put in its place is refused as before. It holds for a
  run that is in progress, since the state is written as before. `verify-round.py remove` had the same fault with the
  probe folder of a round, which it left behind. Change `idd-933-device-number-after-reboot`.
- **A requirement whose trace block alone changed is not reported as changed (#912).** The link check of the spec stage
  (`spec-change.py links`) compared the text with the block in it, so a change that corrected only the files listed there
  got findings about tests that had been missing before it. It now leaves out trace blocks, blank lines and separator lines,
  as `archive-settle` does. A text that only shows how a block begins, in a code fence for example, is no block for either
  of them: `archive-settle` could take it for one and delete the list items behind it. When the name of a file, such as one
  that holds `-->`, breaks the block that Spectra wrote, `archive-settle` answers `mismatch` and writes nothing, so the other
  names in that block do not reach the commit. Changes `idd-912-links-ignore-trace`, `idd-912-fix1` and `idd-912-fix2`.
- **A requirement keeps its trace blocks when a later change modifies it (#913).** `spectra archive` replaces a modified
  requirement together with the trace blocks that earlier changes left behind it, and nothing said so. `archive-settle`
  now compares with the last commit and puts them back, also when the requirement got a new name, and names the
  requirements under `trace_written`. A `###` heading in the text of a requirement does not end it here. Blocks that were
  lost before this version are not looked up in the history. When a code fence in the main spec never closes, the answer is
  `mismatch` and nothing is written; when only the last commit had such a fence, `trace_missing` names the blocks that are
  gone. Changes `idd-913-put-back-trace-blocks`, `idd-912-fix1` and `idd-912-fix2`.
- **A new or changed requirement gets a trace block although the work was committed before the archive (#915).** Spectra
  writes none when the working tree is clean, which is the normal case in IDD, and the answer was `ok` without a word.
  `archive-settle` now writes it, with the files that the issue's commits changed and git still tracks, and names the
  requirement under `trace_written`. `trace_missing` names the requirements for which there is no file to list; the run
  prints it and goes on. That is so when no commit names the issue (one that is on the default branch already does not
  count), or when its commits changed only specs, deleted files or files whose name cannot stand in the block. A list
  that held nothing of the issue is filled with the same files, so a deleted file is no longer among them, and a file
  name that is not UTF-8 no longer ends the program and leaves an empty spec. Requirements that have no block today get
  none until a change touches them. Changes `idd-915-write-missing-trace-blocks`, `idd-912-fix1` and `idd-912-fix2`.
- **A verify round with no Blocking finding and an In-scope fix above LOW is a FAIL, and the check says so (#891).** Which
  verdict to write was left to the session, and both were posted. With PASS, a round that still had something to fix got the
  `idd-<N>-verified` tag. `idd-verify` now names the verdict, and `verify-round.py check` refuses a report that says PASS and
  names the rows, also when GitHub does not render it. `verify-gate.py` still reads such a report as `not_clean`, so reports
  that were posted before still read. After the fix of such a row verify runs once more; LOW rows need no new round. The
  verdict also did not stop the step that tags: after "no verified tag" it went on and tagged a FAIL round, here and on the
  remote, and `auto_tag.enabled: false` was read as true. It now ends there in both cases, and also when the verdict was not
  filled in. `/idd-all-chain`, whose runs fix Blocking findings only, goes on past an issue that is left with In-scope fixes
  and no Blocking finding; the cluster pull request says that the issue is left open, and the final report names the rows
  (`verify-gate.py` lists them in `in_scope_rows`). When one of the open rows is a security vulnerability, a row that waits
  for a decision included, or when that was not ruled out for a commit the gate does not call clean, its root counts as
  failed and the chain pushes nothing and opens no pull request; the report says how to go on. An issue counts as verified
  in a chain only when the gate says so for the commit at `HEAD`, not by the Phase field alone. Changes
  `idd-891-verdict-open-fix`, `idd-350-integration-findings-e` and `idd-891-integration-findings-h`.
- **On Windows the spec preflight's message about a missing Spectra command no longer points to an issue (#745).** It said
  that IDD does not install Spectra there "yet (#745)". The tool that was to come to Windows had been taken out before any
  release had it (#742), and in another repository `#745` is another issue. The message now says that IDD does not install
  Spectra on Windows and gives the npm command, as before. None of the preflight's messages about a missing Spectra
  command names an issue, and neither does the warning that `/idd-all` prints before it in Step 0.35. Changes
  `idd-745-windows-message` and `idd-745-fix3`.
- **`/idd-close` offers a sync only for the plugins an issue touched, also when the marketplace installs them from tags
  (#998).** `marketplace-members.py` read the directory of a plugin from path entries alone (#574), so in such a
  repository every close offered every plugin. A `git-subdir` entry of the repository itself now counts with its `path`.
  The skills that it names have their present prefix, `harness-devtools:`. Change `idd-998-touched-plugin`.
- **The verify gate knows both titles of a cross-model seat without a result (#966).** The workflow engine reports such a
  seat as `cross-model pass incomplete` when `codex-call` failed, and as `cross-model agent did not complete` when the agent
  that drives it did not get to its end. `verify-gate.py` looked for the first only: a report with the second in its table, a
  full reviewers line and `Round check: cross-model completed` was no degraded verify, and `/idd-all` merged it. Both titles
  now set `process_gaps`. The second is never read as a used-up quota, so a decision cannot merge such a round without the
  seat (#890). `idd-verify` and `references/verify-round.md` say what each title means. Change `idd-966-second-seat-title`.
- **The quota probe at the start of `/idd-all` names the model, as the probe of every verify round does (#971).** It gave
  `codex-call` no `--model`. A `codex-call` that requires one refuses such a call before it sends anything, so a used-up
  quota was read as `cannot tell` and the run could merge by itself once the quota was back. The model, the effort and the
  time limit now come from one program, `verify-round.py codex-profile` (`scripts/lib/codexprofile.py`): `defaults.json` of
  codex-pro, then `~/.codex-pro/profile.yaml`, then `.codex-pro/profile.yaml` of the project, exactly at `--cwd`. Until now
  `idd-verify` had the session read these files each time. The program prints the layer of each value, and the Engine line of
  the report names the model and the effort of the seat, and says so when the file of the project set them, because that
  file can come with the commit under review. A value that is not one plain word, a `max_time` above 3600 seconds and a
  `profile.yaml` in a form that is not read (a flow map, a quoted name, `max-time`, `model = x`, every name indented) are
  refused, and no lower layer stands in for them. When no model can be resolved the probe still asks once, without one, and
  its line says why; `idd-verify` stops there, as before. When a probe cannot tell, its line names the model it asked with.
  The probe of `/idd-all-chain` now has its command written down and names the model too. `codex-call` no longer gets
  `GIT_CONFIG` from the caller of a probe. Change `idd-971-quota-probe-names-the-model`.

## [7.2.0] - 2027-01-02

`/idd-close` runs in a cloud session, and the marketplace installs released versions only; no breaking change.

### Added

- **`/idd-close` runs in a Claude Code cloud session (#779).** It was the one step of the flow that still needed a local
  session after `/idd-all` had run in the cloud. It is called the same way and needs no preparation: a session that a
  person attends installs the pinned packages of the comment check when they are missing and completes a shallow history
  before the first gate. The blocks of the skill are the same text in both places; `scripts/lib/cloud-gh.sh` answers their
  `gh` porcelain over REST in a cloud session and changes nothing locally. A session nobody attends stops before anything
  is posted. History that cannot be read is reported as not checked, not as "no commit". The distribution sync is left
  for a local session, with its commands in the closing summary. Step 4 now fails when the issue did not close after the
  summary was posted. `/idd-all` in the cloud still ends at verified. Changes `idd-779-idd-close-cloud` and `idd-779-fix1`.
- **A place for the programs of the plugin that move to Swift, and nothing that uses it yet (#896).** `swift/` is one
  package that makes one executable, `idd`; it has only `idd version`. `scripts/idd` starts the version that
  `swift/release.txt` names: from the cache, by a download whose SHA-256 is the recorded one, or by a build on the
  machine with Swift 6.1 or later, when the sources are those of that version; otherwise it exits 69 and says what to
  do. The text layer `IDDText` splits lines, compares strings and matches patterns as Python does and refuses the
  patterns for which it could not, with the sources of PCRE2 10.50 in the package. `scripts/port-parity.sh` runs an old
  and a new program on the same cases and names what differs. `scripts/release-idd-binary.sh` builds, signs, tries and
  publishes the executables; run its `check` before a release of the plugin. Change `idd-896-swift-skeleton`.
- **`idd spec-change`, the Swift version of `scripts/spec-change.py`, which nothing calls yet (#744).** It has all 14
  subcommands, with the same stdout, stderr, exit codes and files; where the Python version ends with a traceback, this one
  prints its last line. Ctrl-C during `init` puts `.claude/settings.json` back, as there. The spec lists every difference. Skills, hooks and scripts still run the Python version. With
  `IDD_TEST_BIN=<path of an idd executable>` the suites of `spec-change` run the Swift version with the same assertions,
  `run-all-tests.sh` runs only those suites, and CI does so on every pull request. The new target `IDDSystem` has what
  the next programs need: another program with a limit, files, paths and JSON as in Python, and the rule for comment
  authors. Change `idd-744-spec-change-swift`.

### Fixed

- **`idd-close` no longer takes "the existing tests did not have to change" for a claim of test work (#874).** An issue
  that changed only text was merged by `/idd-all` and then left open. `scripts/test-claims.py` now decides which ticked
  items claim test work: an item that says only that the existing tests ran, passed or did not change is no claim, a
  command or a path in backticks is one only when the item says that something there was added or changed, and
  everything else with a test word is. A named test file that was only run gives no warning any more, and an item that
  claims test work is now also checked for the other files it names. A run of the existing tests is written in the
  `**Tests**:` line of the Implementation Complete, not as a ticked item. Changes `idd-874-test-claims` and
  `idd-874-fix1`.
- **A declared `no behaviour change` is reviewed with its definition (#876).** The reviewers were told only that any
  behaviour change is HIGH, so an issue that changed nothing but a test got HIGH findings about the test. Their rules now
  quote what counts as behaviour and the four exemptions from `references/spec-wrapper.md`, the one place they are
  written, and say that the code of an application or a library counts too and that tests alone are reviewed as tests. When the text cannot be read, no rules are written. Change
  `idd-876-exemption-definition`.
- **A correction made in a linked worktree of a submodule keeps its earlier version (#875).** `/idd-edit --correct` found
  the main working tree only when the common git directory is named `.git`; in a submodule it kept the replaced text in
  the linked worktree, where `git worktree remove` deletes it without a word. It now asks `scripts/lib/mainworktree.py`,
  and corrects nothing when that has no answer (a worktree of a bare repository, for one). `restore` also finds what
  earlier versions left in a linked worktree, and leaves out what is there but is not its own. Known limit: in a
  submodule inside a linked worktree of the superproject the text is kept in that checkout. Change `idd-875-archive-main-working-tree`.
- **A probe of the cross-model seat that runs out of time no longer stops the run (#877).** When `codex-call` ended by
  itself in the moment its time was up, macOS refused the signal that ends it and `close-stage.py init` failed with
  `PermissionError`, so `/idd-all` stopped before it had begun; `verify-round.py probe` failed the same way. The answer is
  now "cannot tell", as for every probe without an answer in time, and a call that cannot be ended is waited for five more
  seconds at most. A folder of the probe that cannot be removed is no error either; it is left. Changes
  `idd-877-codexprobe-killpg`, `idd-877-fix1` and `idd-877-fix2`.
- **The two READMEs list what the basic flow needs (#951).** The root README said that the core has no dependencies. Its
  two install commands left the plugin unable to load, because the three plugins it depends on are in three other
  marketplaces, and `gh-egress.sh` sent nothing until its Markdown parser was installed. Both READMEs now give the same
  commands, with all four marketplaces and the parser, and say what to do when pip refuses. Requirements names Spectra's
  command, `git`, `jq`, Python 3.10 and, for the cross-model seat of `idd-verify`, the Codex login and Swift.
  The plugin README no longer calls `/idd-close` both available and not ported in a cloud session (#779).
- **The suite `spec-wrapper-contract` passes on a machine with a relocatable Python (#963).** It copied the `python3`
  executable into a folder of its own, where a Python of python-build-standalone or uv does not find its library, and
  five checks failed for that reason alone. It links the executable now.
- **The install commands in skills and references work (#967).** When `parallel-ai-agents` was missing, `/idd-verify`
  printed an install command with a marketplace that does not have it. That command and the one for `codex-pro` now add
  the right marketplace first, and `references/claude-code-tools.md` lists all four. A test compares the install commands
  in the text with `plugin.json`. The cloud reference says that `/idd-all` stops for a missing Spectra at the start, not
  after the diagnosis. Change `idd-967-install-commands`.
- **The `spec-change-process` suite passes when `PYTHONUNBUFFERED` is set (#968).** Python then reports a closed reader
  with another exit code, and one assertion failed. Tests only.
- **A new installation gets the released version, not `main` (#998).** The marketplace named both plugins by a path, so
  whoever installed `issue-driven-dev` 7.1.0 got what the default branch held that day, and a merged pull request was
  with new users before anyone had decided to release it. The entries now name the release tag, and for `idd-route`
  0.2.1, which has no tag, its commit. Merged changes reach users with the next release. `scripts/marketplace-pins.py
  check` asks GitHub whether the entry names the release tag, or for a version without a tag the commit that set it, and
  whether that is on the default branch with the version the marketplace says; CI runs it. Who installed a later state
  of `main` under 7.1.0 gets this version with the next update. Who added a local clone as the marketplace no longer runs
  the files of the clone: `claude --plugin-dir` does that. README says how to try `main` and how to release: the commit
  and its tag are pushed together. Changes `idd-998-pin-install-source`, `idd-998-fix1`, `idd-998-fix2`.

## [7.1.0] - 2026-12-23

Rest mode works again with a local CI gate; no breaking change.

### Added

- **An issue that is done and changed nothing in the repository is not recorded as abandoned (#866).** Its
  Implementation Complete says so in one fixed line, `**Repository change**: none`. `idd-close` believes it only when
  every item of the checklist is ticked and no commit and no pull request of the issue can be found
  (`scripts/no-repo-change.py`): Step 4.5 then writes no routing outcome, and Step 6.5 offers no sync and says `no
  change in the repository (skipped)`. Without the line both steps are as before. Such an issue declares `no behaviour
  change`, case (d). Changes `idd-866-done-without-a-change` and `idd-866-fix1`.
- **The checks before work starts see a pull request opened in a separate code repository (#861).** When `origin` of
  the clone is another repository on github.com than the one of the issue, `check-existing-work.sh` also reads the
  open and merged pull requests there that cite the issue as `OWNER/REPO#N`, once for all issues of a call, and judges
  the branches by that repository's default branch and merged heads. Its two lists are read separately: when one could
  not be read, what the other holds still counts, and a verdict that is not `blocked` is `unknown`. Changes
  `idd-861-code-repo-pull-requests` and `idd-861-fix1`.
- **`idd-diagnose`, `idd-plan`, `idd-implement` and `idd-verify` leave no trace of their own in a repository you
  cannot write to (#859).** Their sweeps filed sister and follow-up issues there and wrote their audit blocks into the
  issue. They now ask `target-place.py sweep` first; without write access nothing is filed, the block goes to the
  local record, and the candidates are in the output. The block is handed over in a file, never inside a command,
  because it can quote an issue. The Diagnosis, the Implementation Complete, the verify report and the pull request
  are posted as before. Changes `idd-859-third-party-sweeps` and `idd-859-fix1`.
- **Rest mode runs on the direct-commit path too, with a person present (#583).** `/idd-all` without an issue refused
  `--no-pr` and `pr_policy: never`. The whole run now takes the path that was chosen; the default stays the PR path,
  unattended, and a path that was only downgraded to direct-commit (no ralph-loop) still starts no run. Every issue
  commits on the default branch of its own clone; a clean one is pushed and closed. The commits of an issue that stops
  stay in its directory, are part of no other issue's push, and are named by the report. The close stage checks the
  token of the run again under its lock right before the push and holds the lock until the push returned, so a session
  that was taken over pushes nothing. `next` prints the path and, for an issue in flight, how many commits its directory
  has that origin does not: the issue is continued on them. A push that landed before the stage was interrupted is found
  and not made again. A cloud session still takes the PR path. When
  `git push` fails, origin is read again: the commit can be there all the same; when origin cannot be read, the outcome
  stays open and its record is kept. Changes `idd-583-rest-direct-commit`, `idd-583-fix1` and `idd-583-fix2`.

### Fixed

- **Rest mode works again in a repository with a local CI gate (#856).** Each issue runs in a clone of its own, and
  the untracked `.claude/.idd/local.json` that holds `ci` was not in it, so every issue stopped at the CI gate. `next`
  now takes the whole file along, under the conditions the gate sets, and keeps it out of the clone's git status. A
  repository whose own `.gitignore` un-ignores the file gets no copy, here and in the clone of a second session
  (`idd-clone.py`): the settings could be committed there. `next` asks the gate in the clone, about the file that was
  copied, before it hands the issue out. `start` begins no run (exit 3) when the CI gate has no configuration for the
  repository, or cannot use the one it has, and says how to set it. Changes `idd-856-rest-ci-configuration` and
  `idd-856-fix1`.
- **Rest mode does not hand out an issue whose commits are on another local `idd/` branch (#857).** A branch that holds the
  work of several issues names only one of them. `next` and the list of `start` now read the commits those branches have
  and the default branch does not: a subject that ends in `(#N)`, or a line that starts with `Refs` and names it. Changes
  `idd-857-shared-branch-commits` and `idd-857-fix1`.
- **`idd-worktree.sh` works in a submodule checkout (#865).** It took the git directory for the main working tree, so
  `cleanup` never found a worktree and `create` made one inside `.git/modules/`. `scripts/lib/mainworktree.py` now answers
  for it, `idd-workdirs.py` and `idd-clone.py`; without a main working tree (a bare repository) they stop and say so.
  Change `idd-865-main-working-tree`.
- **The list of working folders counts the commits only a worktree's own reflog reaches (#863).** `git worktree remove`
  deletes that reflog with the folder, and `loose=0` said nothing of it. A new column `own-log=` holds the count, before
  the notes, and the reference no longer says that the reflog still has those commits afterwards. Changes
  `idd-863-own-reflog-commits` and `idd-863-fix1`.
- **`gh-egress.sh edit-comment` refuses to drop a heading of the comment it replaces (#858).** As `edit` does for an issue
  body since #345: it reads the comment first and exits 18 when a heading would be gone, or when the comment cannot be
  read. `--allow-heading-loss` is for a rewrite on purpose; `/idd-edit --replace` and `--correct` pass it. Change
  `idd-858-comment-heading-check`.
- **`idd-close` Step 1.6 sees every file of the issue when their names differ only in Chinese characters (#532).** In the
  locale en_US.UTF-8 the `sort -u` of macOS takes such names for one, so of three files one was left and the check of
  the checklist did not know the others. Found by the first run of every suite with the bash 3.2 of a macOS runner, where
  the `awk` of a test helper took one Chinese heading for another in the same way. bash 3.2 itself failed no suite.

## [7.0.0] - 2026-12-22

Ships #830 (BREAKING) and everything merged since 6.0.0.

### Added

- **`/idd-all` says so when the session is not in `auto` permission mode (#341).** An unattended run has nobody to
  answer a permission prompt, and `allowed-tools` cannot approve the multi-line Bash blocks of the skills, so outside
  `auto` mode the run stopped before its pull request. The decision is that an unattended run is run in `auto` mode;
  the lists are neither narrowed nor widened. A skill cannot read the mode, so a hook does:
  `hooks/permission-mode-note.py` adds one line when `/idd-all` starts in another mode, and `/idd-all` prints it
  before its first tool call. The hook never blocks. The README says how to start a session in `auto` mode.

- **A maintainer can merge a verify round that did not pass, by a decision that is on record (#641).** It was done by
  patching the helper at run time. `close-stage.py run --accept-report <comment id> --max-severity LOW|MEDIUM` sets
  aside three rules (the loop's answer for the round, the fix answer, the coverage line) and keeps every other one. It
  needs a Decision comment after the report and refuses while an unattended run is going on; the result and the squash
  message say what was set aside. Change `idd-641-accept-report`.
- **The directories a rest run left can be listed, with what each one holds (#597).** Rest mode removes no directory,
  so they add up, and deleting one meant checking it by hand first. `rest-queue.py dirs --cwd C --repo O/R` lists every
  `rest-<N>` and every temporary folder a `next` left: the state of the issue and the pull requests from its branch as
  GitHub has them now, and eight kinds of things the clone holds (changed, untracked and ignored files, files git is
  told not to compare, commits no remote-tracking ref holds, stash entries by name, tags GitHub does not have, other
  refs, linked working trees). It needs no token and no run, fetches nothing and writes nothing; what it cannot read it
  says it could not read (a file where `.claude/worktrees/` goes exits 3, not "0"), and it names what it did not look
  at. It does not say whether a directory can be deleted:
  that stays a person's decision. The report of a run now says that the list can be asked for. Change
  `idd-597-list-rest-directories`.
- **One command lists every working folder of a repository (#850).** `idd-worktree.sh list` names only
  `.claude/worktrees/idd-<N>`; a linked worktree under another name or in another place was listed by nothing (in one
  repository, 1 of 57 showed). `scripts/idd-workdirs.py list` prints one line for every linked worktree and for every
  standalone clone under `.claude/worktrees/` (`clone-<N>`, `rest-<N>`, others): path, branch, the state of the
  branch's pull request (`unknown` for a clone of another repository), changed and untracked files, and the commits that
  no branch or tag reaches. A detached HEAD is flagged. It only reads; what goes is for a person to decide. `idd-all-chain` Step 0.5 now says where a cluster branch
  is isolated (a clone from `idd-clone.py create <lowest root>`) and that the close of that root removes it. Changes
  `idd-850-list-working-folders`, `idd-850-fix1`, `idd-850-fix2`.
- **The clone `idd-implement` made for an issue can be listed, and goes at the close when nothing in it would be lost
  (#836).** `clone-<N>/` stayed on disk after the issue was closed and nothing listed it. `idd-clone.py list` prints one
  line per clone (issue, directory, branch, uncommitted and untracked files, commits no remote-tracking ref reaches).
  `idd-clone.py cleanup <N>` removes the clone only when its tree is clean, HEAD is on a branch, there is no stash, no
  submodule and no live session in it, and, after a fetch, every local ref is on origin (a branch deleted after a squash
  merge counts when origin still names its tip, as GitHub does with `refs/pull/<n>/head`); otherwise it keeps the
  folder and prints each reason. There is no `--force`. It holds the clone's tree lock while it checks; its fetch
  writes only into a namespace of its own and prunes or moves no ref of the clone; it reads HEAD, the refs, the stash,
  the index and the work tree again after asking origin and keeps the folder when anything changed; and under
  `.claude/.idd` only a closed list may go with the folder (the copied `local.json`, the lock, `verify-engine/`, CI gate
  results), so the correction archive, attachments and run state keep it. `idd-close` Step 6.7 calls it after the
  worktree cleanup, best-effort. A close that itself runs inside the clone keeps it. Changes
  `idd-836-clone-list-cleanup`, `idd-836-fix1`, `idd-836-fix2`.
- **`idd-close` also looks for the issue's pull requests in the repository `origin` names (#813).** Step 1.5, Step
  1.55 and Step 4.5 asked only the repository the issue lives in. With a separate code repository the pull request is
  opened there: Step 1.5 passed with it still open, Step 1.55 said "no merged PR", Step 4.5 fell back to the commits.
  A separate code repository is now a supported setup: when `origin` is another repository on github.com,
  `scripts/issue-prs.py` reads its pull requests that cite the issue by the full form `OWNER/REPO#N` (a bare `#N`
  there is that repository's own number, so a fork or an unrelated clone gives no false match), and the three steps
  add them to their own. When that repository cannot be asked, each step says that its pull requests were not looked
  at; the close is not refused for it. Whether a pull request declares the issue is read with the fence rule of
  `scripts/lib/issuerefs.py` (a fence closes only at a run of the same character, at least as long). Change
  `idd-813-origin-repo-pull-requests`.
- **`idd-close` says when the checklist was written before a later fix round (#817).** The checklist of
  `## Implementation Complete` is posted once; a fix round after a verify adds commits and nothing posts it again, and
  Step 0 reads the ticks of the newest one. After Step 0, `scripts/ic-stale.py` lists what came after that comment: a
  verify report that did not pass, a later commit of the issue's merged pull request, a later local commit that cites
  the issue. The commit a pull request was merged as does not count (a squash merge always comes after). It is a hint:
  no question, no refusal, not a Step 1.6 warning, and an orchestrated close does not stop on it. Posting the
  checklist again after a fix round (the writing end) is not done. Every report and commit gets a line of its own; the
  pull requests the issue points at after the first five are named as not read. Changes
  `idd-817-checklist-staleness-hint`, `idd-817-fix1`.
- **`/idd-all-chain` takes `--accept-no-cross-model` and passes it on (#633).** It probes the cross-model seat once,
  before it makes the cluster branch, and asks once for the whole chain. Change `idd-633-chain-passes-the-flag`.
- **A used-up Codex quota is known before a verify round is spent (#629).** `verify-round.py probe` makes one short
  request first. An attended run asks; an unattended `/idd-all` says so at the start, goes on without that reviewer,
  opens the pull request and never merges by itself; `--accept-no-cross-model` answers the question in advance. When the
  probe cannot tell, the seat is dispatched as usual. Change `idd-629-probe-the-cross-model-seat`.
- **`/idd-issue last` gathers the topic just discussed into one issue to decide on (#775).** `/idd-issue last` takes
  the topic the conversation was last on, every stretch of it and nothing of the topics in between;
  `/idd-issue last #N #M …` takes the issues named. The result is one issue of type `meeting`: the question to decide,
  the material by topic with each statement marked as verified, a suggestion of the AI, decided or open, what was
  covered and what is missing, and the open decisions. A rerun adds one comment to the existing discussion issue. Every
  other `/idd-issue` call behaves as before. The rules are in `scripts/issue-last.py` and `references/issue-last.md`.
  The follow-up comment names the repository the duplicate was found in (`--repo`), a marker in indented code is not a
  marker, and a topic counts as labelled only by a statement that starts with a label. Changes `idd-775-issue-last`,
  `idd-775-fix1`.
- **The Epic of `idd-issue --bundle-mode` is a tracker, and nothing runs on a tracker (#357).** The Epic stays (it
  carries the task-list progress and the order of an ordered bundle, which a milestone cannot), and its body now starts
  with `**Phase**: tracking`, so it is recognised in a repository without the `epic` label too; the body is sent as real
  lines, not with a literal `\n`. A tracker is an issue with the label `north-star` or `epic`, or with that Phase line:
  one rule, in `scripts/lib/tracker.py`. `/idd-all` (rest mode included), `/idd-implement` and `/idd-verify` ask the new
  `scripts/tracker-check.py` before they create anything and stop for a tracker; its answer counts the closed children
  and says when the tracker can be closed. `/idd-all-chain` does not run a tracker either: it queues the open children
  of the tracker in the order its body lists them, and its Phase 0.4 does not ask whether a tracker root has a
  Diagnosis. A direct `/idd-diagnose` on a tracker stops too; its block and the one of `/idd-implement` carry their
  own issue number and repository, as `references/self-contained-blocks.md` says. See
  `references/milestone-first-tracking.md`. Changes `idd-357-epic-is-a-tracker`, `idd-357-fix1`, `idd-357-fix2`.
- **An issue filed in someone else's repository no longer leaves IDD's traces behind (#363).** `/idd-issue` run from
  a folder that is not a git repository, or from a clone of an unrelated one, no longer stores the target there (one
  line says it is not remembered); a third-party clone that tracks your own repository still does (#192). Without
  write access to the repository of the issue, the Clarity Surface is shown in the terminal only, no placeholder is
  appended when `/idd-clarify` fails, and no milestone is made. `/idd-clarify` now reads `--repo` and then does not
  need a git repository. The decisions are made by `scripts/target-place.py`; the rule is in
  `references/third-party-target.md`. Change `idd-363-cross-target-no-trace`.
- **Current Status and the dashboard comment stay out of issues you cannot write to (#364).** `idd-update` writes
  the Current Status block to a local record below the home folder (`.claude/.idd/<owner>/<repo>/<N>/`) and leaves
  the body of the issue as it is; the lifecycle skills post no dashboard comment there. The Diagnosis, the reports
  and pull requests are posted as before. A record folder that is itself a symbolic link is refused. Change
  `idd-363-cross-target-no-trace`.
- **The sister sweep of `/idd-issue` writes nothing into a repository you cannot write to (#429).** Step 4.7 no
  longer appends its audit block to the new issue or files sibling issues there: the block goes to the local record
  (`linked-context-siblings.md`) and the candidates are listed in the report. A candidate is filed upstream only
  after you say so in the same run, and never in an unattended run. Change `idd-429-sister-sweep-no-upstream`.
- **A verify report shows whether the rounds go round in circles, and the next fix then writes the spec first (#782).**
  It lists what held each round, where, and whether the last fix brought it (read from git). When two rounds in a row
  were held by the fix before them, or three by one kind of defect in one file, `next` asks for a requirement with a
  check before the code; if that does not end it, the run stops. A run that reaches its round limit with Blocking
  findings now opens the pull request and lists them instead of ending without one; only a security vulnerability still
  does. Change `idd-782-rounds-that-go-round`.
- **Every verify report states how large the change has become, next to the round before (#647).** Rules for fix rounds
  are in `references/fix-rounds.md`: stop with a message instead of adding a mechanism, promise no more than the program
  does, leave alone what the change did not bring. Change `idd-647-size-of-the-change`.
- **From the second verify round on, the reviewers know what earlier rounds settled (#596).** `verify-round.py history`
  builds the list from the verify reports, fix plans and Decision comments on GitHub. A claimed fix is something to
  check; what the coordinator rejected, and serious findings filed for later, stay open. Change `idd-596-settled-facts`.
- **A finding that only a maintainer can settle stops the run at once (#676).** The Findings table takes a fifth
  Action, `Needs decision`, for a finding whose fix would change what a Decision lists or accepts. `/idd-all` then
  stops without another fix and verify round, opens the pull request, does not merge, and lists the rows as action
  items; after the maintainer's Decision comment, `/idd-all #N` goes on. Change `idd-676-needs-decision`.
- **The close stage can run again on the same commit, without another verify round (#517).** A run that stopped at
  the CI guardrail lost its record at the end of the run, so one flaky test cost a whole new round. The record is now
  kept when nothing was merged. A commit that failed CI is checked again only when a person asks (`run --retry
  yes`); the result and the closing summary list every attempt. See `references/close-stage-rerun.md`. Change
  `idd-517-close-stage-again`.
- **`ci.remote_wait_seconds` sets how long the close stage waits for remote checks (#811).** The wait was 15 minutes,
  shorter than a CodeQL analysis of Swift, so such a repository never merged by itself. The default is now one hour.
  When checks are still running at the end, the result names them, and the stage can run again later. Change
  `idd-811-remote-wait`.
- **`/idd-all` brings the branch up to the default branch before each verify round (#619).** When another pull
  request landed during the run, the close stage stopped after verify because the branch was behind, and a whole
  round ran again on the same change. `scripts/catch-up.sh` merges the default branch first (no rebase, no force
  push), the CI gate runs on the result, and the round reviews the tree that will be merged. A conflict is taken
  back and reported, and the run goes on. Change `idd-619-catch-up`.
- **IDD makes the spec directory itself (#503).** When an issue needs a spec and the repository has no spec
  directory, the run no longer stops to have a person run `spectra init`. `spec-change.py init` runs `spectra init
  --tools claude` and commits what it made on the branch of the issue, so it is reviewed and merged with the pull
  request. `CLAUDE.md` and `.gitignore` keep their text, `.claude/settings.json` is put back as it was, and skill
  files that are there already are not overwritten. An owner who wants no specs sets `"spec": "none"` (#626). When
  the commit is refused, the next preflight does not read the directory as ready, and `init` makes the missing
  commit.
- **An owner can say once that a repository keeps no specs (#626).** The IDD configuration takes `"spec": "none"`.
  The spec preflight then answers the new status `declined` (exit 0) instead of sending every issue to set up a
  spec directory, and the issue declares `**Spec**: declined by the repository owner`, which the plan line,
  `declared`, `archived`, `links`, `idd-verify` and `idd-close` all accept. Before, an issue that changed behaviour
  in such a repository had no true line to write, and verify and close held it. Any other value of the field is an
  error; without the field nothing changes.
- **`idd-verify` says what to do when a submodule is not checked out (#554).** The spec link check ends in `error` then. For a
  trusted branch the submodule is checked out and the check repeated; for an outside pull request the Blocking row stays
  and names the reason.

- **A run of `/idd-all` no longer pushes the verified tag (#506).** The push sent the branch's commits to the remote before the
  CI gate. In such a run the tag stays local; `/idd-verify` run by a person pushes it as before.

- **`/idd-edit` deletes its backups after 7 days (#378).** They hold text that was replaced and were never removed. The next
  edit deletes the older ones. The correction archive is not touched.

- **The verify engine loads again (#472).** The Workflow tool refuses a script in the plugin cache, so the canonical backend
  failed every time. The engine is copied to an ignored folder in the session's working directory, loaded from there
  and deleted afterwards. When that is not possible the round says so and uses the manual fan-out.

- **A verify round's files are no longer in the system's temporary folder (#743, #378).** macOS cleans that folder after a few
  days, and a round that waits for a usage limit lost its reviewers' reports. The directory is now below
  `~/.cache/idd/verify/`, is deleted as the last step of the round, and a missing one is reported as missing, not as
  no findings. An interrupted round is cleaned up after 14 days.

- **Reviewers return their report as text (#504).** Claude Code refuses a report file written by a subagent, so every verify
  round departed from the skill. The coordinator now saves the returned text, a reviewer counts as missing when it
  returned no report, and the recovery step no longer polls for files.

- **Reviewers read the requirements without the workflow status (#561).** The `## Current Status` block, with its steps for
  the operator, is left out of what reviewers get, so they no longer report it as a suspected instruction every round.
  When its end cannot be told, the body stays whole.

- **The cross-model seat gets the issue's text (#349).** On the manual fan-out it was told to go through each requirement
  and got only the title. It now gets one self-contained prompt: requirements, writes outside the diff, spec context
  and diff, each inside markers made for the run. No text of an issue is in the command any more.

- **A program records whether the cross-model seat completed (#632).** `codex-call` now runs through a wrapper that
  records how the call ended, on both backends, and the report carries one line written by a program, `Round check:`.
  `/idd-all` merges only when that line says the seat completed and the severities were compared; a report without the
  line is not merged. Before, a failed call counted as completed unless the report kept a fixed string.

- **A verify report cannot lower a reviewer's severity (#537).** The report is written by the orchestrator that wrote the
  code, and a MEDIUM recorded as LOW used to read clean. The check compares each finding of MEDIUM or above that a
  reviewer returned with the row it was merged into. A report whose severities were not compared is not merged
  automatically.

- **A verify report is checked before it is posted (#643, #489).** A posted report cannot be edited, and a vertical bar
  in a Findings cell, a code span included, shifts the columns on GitHub, so `/idd-all` could not read the report.
  `scripts/verify-round.py check` now refuses a report with a wrong number of cells in a row, an Action outside the
  four, or an annotated Severity, then has GitHub render it and reads the result with `verify-gate.py`, the program
  that reads it after posting. `idd-verify` posts only after it passes.

- **`idd-implement` proposes corrections when the implementation shows the Diagnosis was wrong (#379).** #351 gave
  `idd-verify`, `idd-diagnose` and `idd-reorganize` a step that proposes `/idd-edit --correct` for a published
  statement that turned out wrong. Implementing is when a wrong root cause is most often found, and
  `idd-implement` had no such step. Its new Step 5.2 adds a `### Proposed Corrections` table to the Implementation
  Complete comment: asked entry by entry when a person is present, listed only when unattended. The rules are those
  of `idd-verify` Step 3.5, by reference; there is no fourth copy. `idd-close` gets no such step: it runs right
  after verify, which has one.

- **A Blocking fix on input-handling code needs a randomized test before the next verify round (#642).** In one
  run three verify rounds in a row failed on defects that the previous fix had put into the same text-transforming
  functions; a reviewer found them by feeding random inputs through the real pipeline, which takes seconds, while
  the implementer's test enumerated one fixed text that had no line of the failing shape. The contract's step 7
  (`references/spec-wrapper.md`) now says: when the Blocking finding is that some input makes the output
  malformed and the fix changes a parser, a generator, a text transform or a serializer (these four kinds only),
  the fix carries a test whose inputs are generated at random from a fixed seed, go through the real entry point,
  and are judged by a structural property of the output; it fails on the commit before the fix, and the round
  goes back to `idd-verify` only after it passes. `idd-implement` points at the rule. Other Blocking fixes are
  unchanged, and verify checks what it checked before.
- **IDD composes a parallel command for a project's pytest and `swift test` runs (#467).** No skill said how the
  tests of the project being worked on are run, so each session chose, usually serially. The new helper
  `scripts/project-test.py plan` prints the command: `python3 -m pytest -n auto` (with `--dist loadfile` when the
  project has a module-scoped fixture) and `swift test --parallel`; these two runners only. It prints and never
  runs, and never installs anything: without `pytest-xdist` an attended run is asked once and an unattended run
  gets the serial command with the reason. `rerun` prints the serial command for the tests that failed in
  parallel, and `classify` separates the ones that fail serially too (exit 1) from the ones that fail only in
  parallel (exit 2: a warning for a person, not a pass). The config field `project_tests` turns parallel runs off
  (`parallel`; pytest then gets `-n 0` when `pytest-xdist` is there, so that an `-n auto` in the project's own pytest
  options does not run in parallel what the report calls serial), fixes the worker count (`workers`) and names the project's own command (`test_command`, run as
  written); a value outside the table, or a config that is
  not a regular file, stops with exit 4. `test_command` is accepted under the conditions
  `idd-ci-gate.sh` sets for `ci.command`: only from `.claude/.idd/local.json` at the top of the work tree, a real
  file of the current user that git does not track and that group and others cannot write; one found anywhere
  else (a parent directory, a subdirectory, a tracked file, behind a symbolic link) stops with exit 6. Implementation Complete carries a `**Tests**:` line and
  the verify report a `Tests:` line under Scope Check. Prose: `references/project-tests.md`; contract: capability
  `project-test-policy`. The issue's four open questions were answered with the defaults its own text gives.
- **A second session works in a clone of its own, not in a linked worktree (#488).** When `idd-implement`
  Step 0.4 found the tree lock held by another live session, it moved into a git linked worktree. Spectra run in a
  linked worktree writes into the main working tree, so the spec preflight stopped there and the second session
  could do no issue at all. Step 0.4 now calls the new `scripts/idd-clone.py create <N> --repo-root <dir>`, which
  makes `.claude/worktrees/clone-<N>` below the main folder the way rest mode makes the directory of an issue
  (`git clone --reference-if-able <main folder> --dissociate` of origin's URL). The clone starts from what origin
  has: a commit that exists only in the main folder is not in it, and its own commits reach the main folder through
  origin. The helper copies the `ci` field of the main folder's untracked `.claude/.idd/local.json` into the
  clone when that file meets the conditions the CI gate sets for it, and prints one `ci:` line saying what it did;
  otherwise the gate in the clone answers not-configured as before. In such a clone `idd-verify` Step 5d and
  `idd-close` Step 4.5 do not write `routing-stats.jsonl` and print one line instead (`idd-clone.py in-clone`
  tells them). `idd-implement` ends with a line `→ worked in: <directory> (branch <name>)`; `/idd-all` gives it to the
  new `close-stage.py handover`, which moves the record of the run into the clone (and refuses when the first
  directory has commits the clone lacks), and runs verify, CI, push, merge
  and close there instead of in the directory the run began in. An `origin` that is a relative path is recognised
  when the clone is reused, and no message shows the user name or password of an origin URL. Spectra commands are given from inside the clone. The clone is not removed at close: it may hold
  commits that were not pushed. `idd-worktree.sh` is unchanged and stays the tool for a worktree a person opens.
- **`gh-egress.sh` checks titles and bodies for email addresses and `Message-ID:` headers (#355).** The mechanical
  net caught a home path, `~/.claude.json` content and unconfirmed mentions; an email address or a Message-ID went
  out on the self-review alone. In a local session the wrapper now looks for both in every title and body: at
  `enforce` (a repository the user cannot write to) a finding refuses the call (exit 10) and is named; at `warn`
  and `light` the text is sent and one warning names it. Not counted, a closed list: `…@users.noreply.github.com`,
  `noreply@github.com`, the reserved documentation domains (`example.com`, `.test`, …) and `git@host:` when its path
  follows the colon at once (an scp-style remote). New flag `--email-attested <a,b>` names what a person confirmed may be posted; the wrapper
  consumes it. A cloud session keeps its own privacy line (exit 16, `--shown`) and this check does not run there.
  UUIDs and names are not detected. The issue left the design open (refuse or warn, allow-list or not); what
  shipped is the reading both of its candidates share, and the maintainer can still change it.
- **`/idd-all` checks the local CI gate's configuration before it implements (#588).** A run learned that no
  `ci.command` was set only at Phase 4.5, after the implementation and the verify rounds; an unattended run then
  stopped without a pull request, and a day later the 24-hour run state made the same commit need another verify.
  `idd-ci-gate.sh status` now answers what a run would do without running anything (0 configured, 3
  not-configured, 4 error, 10 remote), and `scripts/ci-preflight.sh` turns that into one routing line. Step 0.65
  tells at once: an attended run is asked for the command, an unattended run is told that code work will stop.
  Phase 2.9 stops code work before Phase 3 with the rows Phase 4.5 applies after verify: unattended without a
  command, nothing is implemented and no verify round runs. Meeting issues do not pass Phase 2.9, and a cloud
  session without a command goes on as before. The 24-hour limit is unchanged; Phase 5c now says why an unchanged
  head still needs a new verify report.

- **The CI gate prints the process group of its check, and its record says when a signal ended the check (#541).**
  Two sessions on one machine that run the same `ci.command` could not tell their checks apart: the command lines
  are the same and the gate's directory name is random. When the check starts, the gate now prints `PGID=<id>` on
  stdout and writes the id to a `pgid` file beside the log. A check that was ended by a signal was recorded like a
  failing test, apart from the negative exit code; the exit-code line now says which signal ended it and that the
  check did not end by itself. The result is still `fail`. Phase 4.5 of `idd-all` says what `PGID=` is for. This
  completes the issue; the rule against killing a process by its command line came with PR #731.

- **The CI gate runs in a repository checked out as a git submodule (#535).** `idd-ci-gate.sh` answered `error`
  (exit 4) for every submodule checkout, so `/idd-all` on a repository kept under an umbrella repository always
  stopped at Phase 4.5 and could never merge. A submodule checkout is now its own repository for the gate: the
  command comes from the untracked `.claude/.idd/local.json` in the submodule's own work tree, which passes the same
  owner, link and untracked checks; the superproject's config is never read. It is recognised only when `.git` is a
  plain file, the git directory is also the common directory, and git reports a superproject. The kinds of working
  copy that stay unsupported (a symlinked `.git`, `--separate-git-dir`, a linked worktree of a submodule, a worktree
  of a bare repository) still exit 4, and the message now says to use a separate clone.

- **The CI gate's not-configured message names the repository's template (#570).** `idd-ci-gate.sh` exits 3 when
  no `ci.command` is set, and its message said only to set one. A repository can now ship a template at the fixed
  path `.claude/.idd/local.json.example`: when that file is there (a regular file, not a link), the message also
  says to copy it to `.claude/.idd/local.json` and edit it. The gate does not read the template and takes no command
  from it. No config field was added.

- **`check-plugin-presence.sh` recognises plugins loaded from a path, declared in `IDD_PLUGIN_DIRS` (#403).** A
  plugin loaded with `claude --plugin-dir` or the Agent SDK's `plugins=[{"type": "local", "path": ...}]` is not in
  the plugin cache, so the check reported it missing: delegation sites that need superpowers aborted, and
  `idd-all` Step 0.6 treated ralph-loop as absent. A skill's Bash subprocess cannot read the session's list of
  loaded plugins, so the caller that loaded them now declares the same directories: `:`-separated absolute paths,
  each a plugin root or a folder whose subdirectories are plugins. Only `plugin.json`'s `name` is compared. The
  first declared entry that holds the plugin decides: the skill check looks in that directory, the plugin cache and
  its enabled state are not consulted (a disabled or older cache copy no longer blocks the copy being developed),
  and stderr names the path. When no entry matches, the cache is checked as before, and a not-found message lists
  every declared location with its reason. The new `scripts/plugin-dirs.py` does the parsing; without `python3`
  the declaration does not count. Unset or empty, every output and exit status is byte-identical to before
  (checked against the previous script in eighteen cases). Spec `superpowers-integration` "Dual pre-flight at
  delegation sites" now covers the declared directories; the README's Security model gives the trust model.
  `idd-verify` and `idd-comment` still read three plugin directories straight from the cache; that is a separate
  issue.

- **`/idd-edit --correct --note-label en` writes the visible correction line with an English label (#531).** The
  line under a corrected section had one fixed Chinese label, `_更正於 YYYY-MM-DD：<note>_`, also on issues written
  in English. `--note-label` takes `zh` (the default, unchanged) or `en`, which writes
  `_Corrected YYYY-MM-DD: <note>_`; another value, or the flag with another mode, exits 2. An empty value that
  was given (`--note-label=`) is another value, not the default (review of PR #799). The skill passes `en`
  when the body or comment being corrected is written in English. Both shapes are recognised wherever the line is
  read: the helper replaces an earlier line of either label at the end of the replacement text, and `idd-close`
  Step 3.6 skips both. Lines already written with the Chinese label stay recognised. The issue's own question (pick
  the label from the issue's language automatically, or set it once in the IDD config) had no answer; the flag is
  the smallest form that serves either, and a config default can be added on top of it.

- **`/idd-edit issue:<N> --append` adds a section to an issue body (#347).** The issue body was a target of
  `--correct` only, so adding a paragraph to it had no entry with a backup, a preview and a marker. `issue:<N>` now
  takes `--append` as well (and still not `--replace` or `--prepend-note`; `#N` keeps meaning a comment). The text
  goes right above the Current Status block, `---` included, because `idd-update` rewrites the body from that
  heading to the end (#345); a body without `## Current Status` gets it at the end. It is a section of its own,
  `## Edit YYYY-MM-DD`, with the reason line, the text and a marker that says `target="issue-body"`; the heading
  ends a Clarity Surface block that stands right above, so the text is in no managed region. Everything the body
  held stays byte for byte, blank lines included: the section goes in after the blank lines that stand above the
  Current Status block or at the end of the body, and none of them is dropped (review of PR #799). Five cases are refused (`REASON=protected`): text that brings a `## Current Status` or
  `### Clarity Surface` line, text with HTML (`idd-update` does not rebuild a body that has HTML above Current
  Status), text after which the lines below would parse differently (an open code fence), a body with two
  `## Current Status` headings, and a body with a lone carriage return. The backup is
  `idd-edit-backup/issue-<N>-body-<unix time>.md`. The other half of the decision needed no code: answers to
  Clarity Surface questions go through `/idd-clarify #N --status resolved=<row>,<answer>`, which already writes the
  answer into the row.

- **Spectra's npm command `spxa` counts as Spectra, and an attended run can install it (#742).** The spec preflight
  accepts `spectra` or `spxa` (the npm package `@kaochenlong/spxa`), and every bash block that calls Spectra takes
  `spxa` when `spectra` is not on PATH. When neither is there, `install-spectra` now says why it cannot be installed
  here: the desktop app is installed but its command is not on PATH (with how to link it), Windows (#745), a platform
  without a build, no Node.js, Node.js older than 22.14, or no npm. Only when npm can install it does the answer carry
  `"install": "npm"`; then an attended run asks once, runs `npm install -g @kaochenlong/spxa@latest` (installing it
  accepts Spectra's licence) and runs the preflight again. An unattended run does not install and stops with the
  command. On Linux the message no longer suggests `brew install --cask`. The preflight block of the contract and of
  `idd-all` Step 3b.0 also stops when the status and the exit code do not belong together. Third-party clones install
  nothing. Keeping Spectra up to date is #747. The blocks pick the executable with `type -P` (an alias named
  `spectra` is not taken), the close-out archive is a block of its own, and `spectra-discuss` also gets the note to
  use `spxa`. The preflight block prints no routing status unless the output is one line of one JSON object whose
  status fits the exit code. It stops instead of asking when the unattended state cannot be read or its marker is
  stale, and a person who cannot be asked (`claude -p`) or does not answer counts as no.

- **`/idd-all #N` in a Claude Code cloud session (#416, experimental).** Cloud sessions (web, mobile, scheduled) block
  GitHub GraphQL, so every `gh issue …`, `gh pr …` and `gh repo view` call fails there with HTTP 403. The scripts and
  bash blocks on the `/idd-all` path now use REST. A cloud run takes the PR path whatever `pr_policy` and `--no-pr`
  say, asks its questions when a person attends the session (`CLAUDE_CODE_SESSION_ATTENDED=1`), and ends at verified:
  it pushes, opens the pull request and says that it never merges or closes. `close-stage.py init` records every cloud
  run as a `--review` run, and `run`, `confirm-close`, `delete-branch` and `push` refuse there on their own. A call
  without an issue number and `--in-chain` are refused at Step 0.1 with what to do instead. Verify is Claude-only and
  the report says so; `idd-find`, `idd-ask`, `idd-report` and `idd-discuss` stop with the reason; `idd-list` works.
  In a repository you can write to, a cloud run needs the `spectra` command for the spec stage (#480) and stops there
  with the contract's message without it; Spectra's desktop app has no Linux build. `/idd-all` from start to end in a
  cloud session has not been tried yet. The mapping from porcelain to REST, the list of what is unsupported and the
  setup script are in `references/claude-code-remote-tools.md`.
- **`scripts/lib/gh-rest.sh` reads GitHub over REST with the field names of `gh … --json` (#416)**: `issue-view`,
  `issue-list`, `pr-list`, `pr-view` and `repo-view`, all pages, with a hint when a cloud session has no access to the
  repository.
- **`idd-verify` 在被驗證的 issue 上維護 follow-up 發現的對照表**（#753）。`### Follow-up Findings Filed` 留言現在帶標記，每一輪 verify 整則重寫，列出每一筆 Follow-up 發現的編號（`F1`、`F2`…）、嚴重度、開成哪一張 issue 或沒開的原因、第一次與最近一次出現在哪一輪，以及哪一輪判定它不成立。第二輪起，開 issue 之前先讀對照表，協調者判斷是同一個缺陷的就不再開一張，拿不準就當成新的。
  - 多張 issue 共用一份報告時，每一張各有自己的對照表；不屬於任何一張的發現收進號碼最小的那一張。
  - 現行的對照表是別的帳號貼的時，另貼一則帶著所有列的新留言，不改別人的留言：`/idd-all` 的 close stage 看到別的帳號的留言在 run 期間被修改會停下。
  - 沒有標記的舊留言不改，裡面開過的 issue 會收進對照表。只收以 `### Follow-up Findings Filed` 開頭的獨立留言；更早的版本把這一節寫在 verify 報告裡面，那些不會收，要沿用就先在該 issue 另貼一則同樣開頭、帶 `Filed: #N` 的留言。
  - 每一筆 Follow-up 發現都有一列：開 issue 被拒或失敗的記成 `not-filed` 並附原因，整批略過時也各有一列。
  - 一筆發現一張 issue，不把同一輪的幾筆合成一筆。第一次 verify 沒有任何 Follow-up 發現、也沒有舊留言可收時，不建空的對照表。
  - 對到一列先前略過、還沒有 issue 的列時，這一筆仍進 checkpoint；開成了就把 issue 號補進那一列。
  - 連留言都讀不到時，這一輪不開也不貼，只在輸出說明；對照表讀不到時，先和舊留言裡開過的 issue 比對，其餘才開；對照表寫不出來時，這一輪已經開的 issue 不再開。兩種情況都另貼一則不帶標記的留言並在輸出說明；那則留言裡的 issue 要等對照表修好才會成為表裡的列。
  - 標題含本機路徑之類的內容而被 `gh-egress.sh` 拒絕時，既有的列用 decisions 的 `retitle` 改標題。
  - 同一份報告重跑這一步不會多出列：每一筆新發現帶著它在報告裡的編號，重跑時靠它認回原本的列。對到舊留言裡開過的 issue 另外寫在一份清單。
  - 讀取、編號與算出新內容由 `scripts/followup-ledger.py` 做；IC_R011 新增稽核字串 `Already tracked: F<n> (#<issue>)` 與 `Judged not valid: F<n>`。
- **The read guard denies a `git clean` that would delete the correction archive (#407).** The archive of
  `/idd-edit --correct` stays where it is; it is an ignored directory, and the only local copy of the content from
  before a correction. Checked with git 2.55 in three layouts (`.claude` partly tracked, untracked, ignored through
  `.gitignore`): `git clean` deletes the archive when `-x` or `-X` comes with `-d` (`-fdx`, `-fdX`) or with a path
  (`git clean -fx .`), and keeps it otherwise. From a working directory inside a repository that holds the archive,
  the folder directly above one, or one the guard cannot list, the hook now denies a Bash, PowerShell or Monitor
  command that holds a short flag with `x` or `X` and a git clean: a `git` program name and the word `clean`, or the
  program name `git-clean` (with a path or `.exe`). The words are not attributed to commands, and no spelling with
  such a flag passes, a dry run included. A bare `git clean -fx` keeps the archive in the three layouts above, but
  when a file in the archive's own directory is tracked git enters that directory and deletes the archive without
  `-d` and without a path (review of PR #799, measured), and the command does not show which case it is; words
  around the command (a `cd`, `xargs`, `find -exec`, `env -S`) may also add a path. Not denied: a command without
  such a flag (`git clean -fd`), and every `git clean` from a directory that is not near the archive. Limits of this
  rule: (a) a `git clean` that acts on a repository the working directory is not near: from such a directory
  `git -C <repository> clean -fdx`, `cd <repository> && git clean -fdx`, `--git-dir`, `--work-tree`, `GIT_DIR` and
  `GIT_WORK_TREE` are not checked; (b) `git`, `clean` or a flag that is not written out — a git alias, a shell alias or function, a
  script, a Makefile target, and limit 1 of the read guard (variables, globs, eval, …); (c) any other command that
  deletes files (`rm -rf`, `git stash --all`, deleting the clone); (d) a person running `git clean` in their own
  terminal, which no hook sees. The warning in `idd-edit` and in the 3.5.0 entry below said "`git clean -X` (or `-x`)
  deletes it"; both now name the forms that delete.

### Changed

- **CI shares the suites among three jobs, and a workflow started by hand runs all of them with bash 3.2 (#532).** In one
  job they took 39 of the 40 minutes allowed. `run-all-tests.sh` takes `IDD_SUITE_SHARD=k/n`; the shards together run
  every suite once, and any other value stops. `bash32-full.yml` runs the whole set on macOS runners; it is no check of
  a pull request.
- **`delete-branch` is stricter about the branch it deletes (#650, #651, #652).** The remote branch is deleted with a
  lease on the verified commit, so a commit pushed at the last moment is no longer lost; it is kept when the default
  branch has an `on: delete` workflow, or one whose events cannot be read. The local branch is kept when git cannot
  read it and when a worktree is in the middle of a rebase of it. The default branch is brought up to date whatever
  the clone's refspec says. Changes `idd-650-delete-with-lease`, `idd-651-on-delete-workflow`,
  `idd-652-unsure-keeps-the-branch`.
- **A finding says how its code is reached (#514).** A reviewer writes the chain of calls from the entry point, or what
  it ran, or that it only read the code. The devil's advocate checks the premise of a finding before it confirms it, and
  the coordinator does so before it classifies one. Change `idd-514-show-how-code-is-reached`.
- **A check that only stops the program earlier is MEDIUM, not HIGH, when no requirement states it (#616).** Each fix
  round added such checks, and the next round held the issue for them. The fix a reviewer proposes is one requirement
  that covers them all. Every other behaviour change without a requirement stays HIGH. Change
  `idd-616-stops-earlier-is-medium`.
- **Step 6.5 and the checklist hint read the local history with the one bounded rule of `scripts/lib/issuerefs.py`
  (#816, #817).** #816 had given `marketplace-members.py` and `ic-stale.py` a pattern of their own for the commits
  that cite the issue; since #348 and #368 the commit lookup of `idd-close` Step 1.6 takes `issuerefs.git_ere`, and a
  caller carries no pattern of its own. Both now take it: a commit that names the issue only as `OWNER/REPO#N` is not
  one of its commits in the local history (the pull request of a separate code repository is still read from GitHub).
  Changes `idd-816-bounded-commit-match`, `idd-817-bounded-commit-match`.
- **The title and the body of a pull request pass the same mechanical checks as an issue, in a local session too
  (#832).** `gh-egress.sh` has two new verbs, `pr-create` and `pr-edit`: attestation, home paths, `~/.claude.json`
  content, mentions, an empty body, email addresses, and in a cloud session the privacy line and the hold. Every code
  block that opened or rewrote a pull request with a raw `gh pr create` or `gh api …/pulls` now calls them:
  `idd-implement` Step 5.5, `idd-all-chain` Phase 3, `references/pr-flow.md` and `idd-all` Phase 5, which resolves the
  privacy level in its own block and says whether the wrapper refused the text (exit 10 or more) or `gh` failed; when
  the body of the open pull request cannot be refreshed it stops there and says so, instead of reporting it
  refreshed (change `idd-832-fix1`). In a
  rest run `close-stage.py push` still opens the pull request itself; the block runs `gh-egress.sh check` on the title
  and the body first and, when that refuses, pushes the branch without a pull request. `--base` and `--head` are not
  part of the digest `--shown` names, so the approval `publish-gate.sh` was given serves here as well.
  `egress-callsites.py` now counts `gh pr create`, `gh pr edit` with a title or body flag, and `gh api` on `/pulls` with
  `body=`, `title=` or `--input`. Not covered: a call of `close-stage.py push` made outside `idd-all`, the message of a
  merge commit, review comments. Change `idd-832-pull-request-egress`.
- **The texts that tell a session how to get a folder of its own name the standalone clone (#839).** Since #480 the
  spec preflight stops in a git linked worktree of a repository that keeps specs, and #488 moved `idd-implement`
  Step 0.4 to a clone, but `references/pr-flow.md`, `references/parallel-orchestration.md`,
  `references/cross-repo-cwd.md` and two notes of `idd-implement` Step 0.5 still sent the reader to
  `idd-worktree.sh create`. They now name `idd-clone.py create`. `references/worktree-isolation.md` lists the three
  kinds of work a linked worktree is still for (a repository the account cannot write to, one whose owner keeps no
  specs, work that runs no `idd-implement`, `idd-plan`, `idd-all` or `idd-all-chain`). `idd-worktree.sh` is unchanged.
  Changes `idd-839-linked-worktree-guidance`, `idd-839-fix1`.
- **`idd-close` Step 6.5 reads the issue's merged pull request before the local history (#816).** In a marketplace
  host the plugins an issue touched came from `git log --grep="#N"` in the local tree. After a squash merge on GitHub
  with a local default branch that was not updated, that found nothing (an unnecessary sync question) or an older
  commit that only mentions the number (a sync skipped on the wrong evidence). `marketplace-members.py scan` takes
  `--github-repo`: it looks up the merged pull requests that declare the issue (`scripts/lib/issueprs.py`), reads their
  files from GitHub, and adds the files of the local commits. A declaring pull request whose files were not read whole
  narrows nothing, nor does one with a local history that `git log` could not read. The local commits are matched with
  a word boundary (`#31` no longer finds `#310`), and the `Commits read` bullet says which source was read. Changes
  `idd-816-merged-pr-files-first`, `idd-816-fix1`.
- **One check decides whether `.claude/.idd/local.json` may supply a command (#841).** `ci.command` (the CI gate) and
  `project_tests.test_command` (`project-test.py`) are both handed to a shell and accepted only from the repository's
  own untracked file, and each reader carried its own copy of that check; `idd-clone.py` had a third. They now call
  `scripts/lib/configsource.py`, so a condition added there reaches all three. No reader accepts or refuses anything it
  did not before. The gate's three further conditions (filters or includes in the clone's git config, the ordinary
  `.git` shape, a linked worktree reading the main work tree's config) stay the gate's alone; the `project-test-policy`
  spec says why. New suite `config-source`. Change `idd-841-shared-config-source-check`.
- **The CI gate removes its own result files that are older than a day (#821).** Since #659 one
  `idd-ci-gate-<sha>.json` was left in `.claude/.idd/state` per checked commit, and nothing removed them. When the gate
  stores a new result it now removes the result files last written more than 24 hours ago: regular files of the current
  user with the gate's own file name, and nothing else in the directory. `status` removes nothing. Change
  `idd-821-gate-drops-old-results`.
- **The CI gate no longer fetches a submodule's objects again when the clone already has them (#820).** The gate
  initializes submodules in a temporary linked worktree, which keeps its submodule repositories apart from the clone's,
  so every run cloned every submodule from its URL. A top-level submodule whose repository the clone holds under its
  git directory is now cloned with that repository as a reference. The URL is still asked, and the recorded commit
  must be among what the URL offers: otherwise the borrowed checkout is given up and the submodule is cloned as
  before, as it is when the reference cannot be used. The result of the check is the same either way. Change
  `idd-820-gate-borrows-submodule-objects`.
- **The figures of `/idd-implement` follow the attachment rules too (#415).** Step 5b uploaded them with
  `gh release upload --clobber`: without a question on a public repository, over an asset of the same name, and with a
  link fixed to github.com. They now go through `scripts/attach-upload.py`; when they are not uploaded the
  Implementation Complete comment lists them, and an unattended run goes on.

- **BREAKING: an IDD configuration applies to its own repository only (#830).** Six copies of the walk up the
  directories looked for `.claude/.idd/local.json`, and five took the first one they met, also that of another
  repository around the current one: `/idd-issue` in an inner clone opened the issue in the outer repository.
  `scripts/find-idd-config.sh` is now the one implementation; `idd-issue`, `idd-all`, `idd-clarify`, `idd-verify`,
  `process-attachments.sh` and `check-closed-without-summary.sh` call it. A configuration in a plain directory that
  holds several repositories no longer applies to them, and the `candidates` of a superproject apply in a submodule
  only with `"submodules": "off"`. A repository without its own configuration uses its `origin`.
  When it cannot be told which configuration applies (git cannot read the repository, the file is damaged or
  unreadable, `jq` or `python3` is missing) the script exits 3 and the caller stops with the reason, also in an unattended run.

- **A follow-up ledger that cannot be read: nothing is filed (#768).** When the first line of the ledger was damaged,
  `/idd-verify` Step 5b still filed every finding it could not match and posted a comment without the marker, so a
  finding that already had an issue could get a second one. It now files nothing for that issue, posts nothing, leaves
  the findings in the report, says that the ledger has to be repaired, and goes on. Run the step again for the same
  report after the repair.

- **No `attachments` release is created on a repository that is not under your account, unless you agree (#430).** With
  write access to somebody else's (or an organization's) repository, the first attachment created a public release
  there, which notifies its watchers. `scripts/attach-upload.py` now compares the owner with the account that runs it:
  when they differ and the release is not there, nothing is created and the files are listed instead. A release that is
  already there is used as before. `/idd-issue` asks about it in the same single question as the public repository
  (`--create-release yes`); an unattended run and `/idd-comment` do not ask and go on.

- **On a public repository `/idd-issue` no longer uploads attachments before you say so (#415).** `/idd-comment`
  already kept files of an external source off a public repository; `/idd-issue` uploaded everything it was given. Both
  now follow one rule, for every file including your own screenshots: nothing is uploaded, and the issue lists asset
  name, size and SHA-256 with「公開 repo，未上傳」. An attended run asks once; if you already said "upload them", it
  uploads without asking; an unattended run neither asks nor stops. `scripts/attach-upload.py --check` answers what a
  call would do without writing anything.
- **`/idd-edit --correct` chooses the label of its visible line from the text (#531, #804).** Without `--note-label`
  the line always began with the Chinese label, and none of the skills that propose corrections (`idd-verify`,
  `idd-diagnose`, `idd-reorganize`, the errata path of `idd-comment`) passed the flag, so their corrections on
  English issues still got it. The helper now writes `_更正於 …_` when the replacement text or the `--note` holds a Han
  character and `_Corrected …_` otherwise; fenced blocks and inline code do not count. Japanese with kanji reads as
  Chinese. The flag still decides when it is given.

- **Plan-tier hand-over from `idd-plan` to `idd-implement`: the approved plan is detected, and the lookup of an
  open change has one implementation (#500).** `idd-plan` said that `idd-implement` detects the plan already on
  the issue; `idd-implement` had no such step, so a chain that writes no spec (no `--spec-change` in the args)
  posted a second plan. `spec-change.py plan` now answers `approved_plan` (the newest plan by a writer is headed
  exactly `## Implementation Plan (Plan tier)` and is past `proposed`), and Step 2 posts no plan of its own when it
  is true. `--spec-change <name>` is in the argument-hint and is checked: `plan --spec-change <name>` answers
  `mismatch` (exit 1) when the plan line names something else, and the run stops. "Does this issue have an open
  change" was two copies of the same lines, in the contract's step 3 and in `idd-plan` Step 2; both now call
  `spec-change.py open-change`, which runs Spectra in `--cwd` and answers `error` for a list of the wrong shape
  where the copies read "no change". A stop at the contract's step 3 deletes the branch Step 0.5 made when it has
  no commit and releases the tree lock. `idd-all` says what it does with the two unfinished hand-overs (an aborted
  `/idd-plan`; `→ spec step 3: stop:`). Three sentences of the spec that were wider than the skills are narrowed.
  Not changed: an aborted `idd-plan` still sets the phase `needs-fix`, which `idd-update` and `idd-list` read as a
  failed verify; which phase it should be is not decided.
- **A stored CI pass is accepted only by the run whose check produced it, and only through real directories
  (#659).** The close stage accepted any stored pass for the commit and command that ended after the run began. A
  check that an earlier run had started, still going when a new run began, would have been accepted by the new run.
  The gate now reads the run ids of the run states in the state directory when the check starts and stores them
  with the result; the close stage accepts a result only when it carries its own run's id. The reader also checks
  `.claude`, `.claude/.idd` and `.claude/.idd/state` the way the writer does (a real directory of the user, not a
  link), where it only refused a result file that was itself a link (review of PR #810).

- **The CI gate stores its result only where git ignores it (#659).** Nothing guarantees that a repository ignores
  `.claude/.idd/state/`. In one that does not, the result file the gate leaves there would outlive the run state,
  show as an untracked file, and stop the next PR-mode run at "the working tree must be clean". The gate now asks
  `git check-ignore` first and writes nothing when git would not ignore the file; the close stage then runs the
  gate itself, as before #659.

- **The run state records where the CI gate leaves its result (#659).** `close-stage.py init` writes the run-state
  directory into the run state as `ci_results`, and the close stage accepts the gate's stored pass only from that
  recorded place, which must be the run-state directory of the clone it runs in. A run state written before this
  has no such field and accepts nothing: the gate runs as before.

- **The close stage no longer reruns the local CI check that Phase 4.5 passed on the same commit (#659).**
  `/idd-all` ran `ci.command` twice for one commit: at Phase 4.5 and again in `close-stage.py run` before the merge.
  On a repository whose check takes 48 minutes that was 96 minutes per merge, and twice the time in which the
  default branch could move under the run. When a run of the gate ends, the gate itself now writes the result beside
  the run state (`.claude/.idd/state/idd-ci-gate-<sha>.json`, only when that directory exists). The close stage
  accepts it in place of a second run only when all of these hold: the file is a regular file in its own run-state
  directory, it names the commit about to be merged or pushed, the result is `pass`, it ended since this run began,
  and its command hash is the one `idd-ci-gate.sh status` prints now. In every other case the gate runs as before.
  No path is passed from the skill. `ci_guardrail` in `close-stage.py` takes one more argument (when the run began).

- **In a marketplace host, `idd-close` Step 6.5 offers a sync only for the plugins the issue's commits touched
  (#574).** A repository that holds its own `.claude-plugin/marketplace.json` and its plugins was `plugin` for
  every close: an issue that changed only a CLI or a test baseline was asked about a sync (unattended: recorded as
  pending, with the command to run) although nothing had to be synced. `scripts/marketplace-members.py scan` takes
  `--issue N` and narrows the candidates to the plugins whose source directory holds a file changed by the commits
  citing `#N`. When they touched no plugin and there is no wrapper in `bin/`, the type is `n/a`, nothing is asked,
  and the audit reads `no plugin touched (skipped)` with the commits that were read. A change to
  `.claude-plugin/marketplace.json` itself keeps every plugin. The narrowing replaces a question with a silent
  skip, so it needs positive evidence: the number is a number, the marketplace is the repository's own with path
  entries only, the root is the top of a working tree, `git log --grep="#N"` finds at least one commit, those
  commits changed at least one file, and, before the plugins are narrowed to none, the marketplace has no entry
  left unaccounted for (one that was not judged, or a path that is no directory in the repository). A moved file
  counts at both of its paths, and a merge commit with what it changed against its first parent. Otherwise the
  answer is the one from before (`plugin`). The wrapper half is
  unchanged. The lookup is the `--grep` of Step 1.6, without a word boundary (`#31` also finds `#310`, #348): more
  commits can only add touched plugins.
- **`/idd-edit --correct` protects more of the quotations of what a person said: seven labels, not three (#410).**
  A quote is a verbatim block, which a correction may not change or drop, when one of its lines holds a label of a
  closed list. The list was `Original text`, `**Original**` and `**Point `; it is now `Original text`, `**Original`
  (so `**Original observation**`, `**Original request (…)**` and the like count), `**Point `, `**原始`, `**原文`,
  `(verbatim)` and `（逐字）`. The list stays closed: the bare words `verbatim`, `逐字`, `原文` are not labels, a label
  on the line before the quote does not count, and an AI quoting its own analysis (`**Quoted residue**`) is not
  protected. A frozen corpus (`scripts/tests/in-place-correction/verbatim-corpus.tsv`) keeps the label shape, not the
  words, of the 822 blockquote runs of this repository's issues and comments: of 213 labelled quotations of a
  person's words the seven labels protect 211 (the three protected 187), and of 609 other runs none. The Provenance
  section `idd-issue --from-discussion` writes now puts its label inside the quote
  (`> **原文（opening post，逐字）**：`), so the opening post is protected as well. The rule and the four skills that
  restate the list name the same seven.
- **Cloud sessions run `/idd-all` itself; `idd-online` is folded into it (#778).** `docs/idd-online/SKILL.md` (#752),
  the separately saved cloud version, its suite `idd-online-doc` and its capability are removed. Its rules now live in
  `/idd-all`, for cloud sessions only: the outward steps are taken without asking unless one of a closed list of seven
  show-first conditions holds (a person who said so, a privacy doubt, an author outside OWNER/MEMBER/COLLABORATOR, a
  `no behaviour change` declared over a skill or script, a change below `.github/`, `pr-check` answering `ask`, the
  environment's own rule), in which case an attended run shows the whole text first and an unattended run does not
  take the step and reports it. Every text gets a sentence-by-sentence reading and a `grep` that needs nothing
  installed (`idd_cloud_privacy_scan` in `scripts/lib/cloud-session.sh`). A new Step 0.5 block stops a cloud run
  without push access, with an origin that goes elsewhere, or, unattended, with a comment by an outsider or a bot; a
  new Phase 2 block stops it at diagnosed when the premise score is 4 or more. Follow-up issues are shown before they
  are opened (unattended: listed, not opened), and the report lists every outward action with how to undo it. Every
  cloud push (Phase 5, and `keep-commits.sh` after an early stop) first checks origin's URLs and reads every commit the
  branch adds, merge commits included, for a privacy line, a binary file, a submodule, an LFS pointer, a path below
  `.github/` and an identity that is not the session's; a doubt withholds the branch until the person approves.
  **Note for unattended cloud runs**: an issue with a bot comment now stops at the start, and a repository whose
  commits hold paths like the temporary folder in tests withholds the push until a person looks.
  **Local runs**: one change, judged just as right there: Phase 5's push now passes `--no-follow-tags
  --recurse-submodules=no`, so a clone with `push.followTags` or `push.recurseSubmodules` set pushes the branch alone.
  Everything else is cloud-only. The cloud setup script installs the plugin from the marketplace (and, when wanted,
  Spectra's `spxa`); the plugin "idd-online" uploaded to the account can be removed once this is released. Not moved:
  #776's sixth, blind reviewer on a second model (a change to `idd-verify`'s cloud engine), its fix-until-zero default
  (`/idd-all` has stop modes; a cloud run counts Blocking only, as with `--review`), and its rule of not replacing
  `## Current Status` when another heading follows it (`current_status_splice.py` is shared with local runs).
  **Enforced where things leave (#778 fix 1, after the reviews of PR #792).** In a cloud session `gh-egress.sh` scans
  the exact title and body it sends (exit 16) and reads the session's hold (`$HOME/.claude/.idd/cloud-hold`, exit 17):
  a `security` hold (written by `keep-commits.sh --security yes` and by `idd-verify` before it posts) posts nothing,
  the Verify report included; a `show-first` hold posts nothing unattended, and attended only with
  `--shown <sha256 of the body>`. Commits leave only through the new `scripts/publish-gate.sh` (keep-commits and Phase
  5): the hold, origin (a local path is refused), the default branch confirmed by GitHub and origin (unknown stops
  instead of pushing), every commit from the merge-base, the pull request text; it pushes the frozen commit as
  `SHA:refs/heads/B`, and only its exit 0 is a push. Phase 5 runs `pr-check` before the push in a cloud session.
  `--person-approved` of keep-commits now names the commit the person saw (`yes` and any other commit do not count,
  and it never lifts `--security yes`); a token or key in the commits is never released. `--shown` is one digest of
  everything sent (`idd_cloud_shown_sum`: title, body, other values, NUL-joined), shared by gh-egress and the gate. The helpers count a grep failure as a doubt, read submodules from mode 160000, and accept
  only the session's own noreply address and `noreply@github.com`. Last review round (#778 fix 2): `--security yes`
  writes the hold before anything else; a credential the gate finds holds the session too; `--sha` must be the branch's
  tip; labels and other values are scanned; approvals count for nothing unattended; an error of a scan is never
  released (`doubt: error:`, gh-egress exit 12); attended, `--shown` of exactly what is sent releases a privacy line that
  is not a credential. Phase 5 stops on any exit of `keep-commits.sh --check` but 0, locally too (it went on for codes
  other than 3). An outward action the flow does not list is asked
  (attended) or not done and reported under `Stopped:` (unattended); `Undo:` lists every outward action. Local runs:
  unchanged by this round.

- **A cloud run of `/idd-all` keeps its commits however it ends (#416).** A new cloud container has no local CI command, so
  the CI gate answered "not configured" and an unattended run ended without a push. In a cloud session that answer now
  means that the remote CI decides. Every other end before Phase 5 goes through one step, `scripts/keep-commits.sh`,
  which pushes the branch without a pull request; after a security finding it does not push and says that the commits
  exist only in the container, and it remembers that: a later stop or Phase 5 does not push them either, until you
  say that they may be published, or a complete clean verify of the present commit (which a Claude-only one is not). Local runs are unchanged.
- **The blocks of `/idd-all` stop on lost shell state (#416)**: making the branch, Phase 3a and Phase 5 without the mode or
  the branch, and Step 5.5 of `idd-implement` when it does not know whether its caller opens the pull request. Phase 5 also
  stops when it cannot read the login of the session, instead of taking the open pull request for another person's.
- **`check-existing-work.sh` answers `resume` for a branch `idd/N-…` that exists only in the clone and has a commit of its
  own (#416)**, so a run goes on with the work of one that stopped before its push. `/idd-all` checks that branch out.
- **`gh-egress.sh` sends issue writes through GitHub's REST API, in every environment (#416).** The gates, the exit
  codes and the one-line URL on stdout are the same. What differs from `gh issue`: a flag outside the documented list
  is refused with exit 14 (`--project`, `--template`, `--web` and others), `create` needs a title and a body, a label
  that the repository does not have is refused before anything is written, and stdout is empty on every failure. A
  login that cannot be assigned is left out by GitHub without an error; a warning on stderr names it.
- **`idd-implement` no longer opens a pull request before verify when `/idd-all` calls it (#416).** `/idd-all` passes
  `--pr-by-caller`, also through `/idd-plan`, and Phase 5 pushes and opens the pull request after verify and `pr-check`.
  Before, Step 5.5 pushed the branch and opened one without `pr-check`.
- **`check-existing-work.sh`, `check-diagnosis-readiness.sh`, `check-closed-without-summary.sh`,
  `process-attachments.sh`, `idd-worktree.sh` and the bash blocks of `idd-all` read over REST (#416)**, with the same
  results and messages. `check-closed-without-summary.sh --dry-run` prints the `gh-rest.sh` call, `--since` says when
  the date is not one, and its filter on who wrote a comment now also works in audit mode.
- `/idd-all` opens and edits its pull request over REST, and its auth check accepts `gh api user` when
  `gh auth status` fails (#416).

### Fixed

- **A rejected plan leaves the issue at `diagnosed` (#500).** `idd-plan` set the phase to `needs-fix`, which `idd-list`
  and `idd-update` read as a failed verify, so the list sent the user to diagnose a verify failure that never happened.
  The abort comment now has the heading `## Plan Aborted`, it is posted before the status is synchronised, and the
  two readers take it as `diagnosed`: the plan before
  it no longer counts as `planning`.
- **`idd-issue` says how to record an open question in multi-finding mode (#837).** That mode skips `/idd-clarify`,
  and nothing said what to write instead; a table with the Status `open` was found out only when the diagnosis
  refused it. The question goes into a `### Clarity Surface` block in the format of `/idd-clarify`, with the Status
  `surfaced`.
- **The README says that the scripts run with the bash 3.2 macOS ships, and which three forms 3.2 cannot run
  (#532).** It names the CI job `bash32` and what it covers (the suites that broke under 3.2 once, not all of them).
- **The ci-gate-stopped suite kills only processes that are still its own, and puts quoted paths into `ci.command`
  (#822).** Its EXIT trap sent SIGKILL to every pid it had recorded, also to pids of processes that had ended and that
  the system may have given to another process; it now writes each pid down with its start time and kills a pid only
  while that start time is unchanged. The paths in the check command are quoted, and the suite's own folder has a space
  and both quotes in its name, so a path left unquoted fails a case. A zombie no longer counts as a running process.
  The SIGHUP case was not reproduced under `/bin/bash` 3.2.
- **The plan-routing-consistency suite passes however it is started (#823).** Started as a background job of a script
  without job control the suite has SIGINT ignored, under `nohup` SIGHUP, and its child inherited that: a bash process
  can neither trap nor reset a signal that was ignored when it started, so the INT or HUP case failed although the trap
  under test was right. The child is now started through a small Python launcher that sets the three signals to their
  default first, as the idd-ci-gate suite does (#545), and each case also runs with INT and HUP ignored around that
  start.
- **The read guard denies a `git clean` that removes ignored files when the command also goes to another directory
  (#805).** The rule of #407 looked at the working directory only, so `cd <repository> && git clean -fdx` and
  `git -C <repository> clean -fdx`, run from a directory that is not near an archive, passed. Away from the archive the
  guard now denies a command that holds a git clean, a flag with `x` or `X`, and one of these words: a
  change-of-directory word (`cd`, `chdir`, `pushd`, `popd`, `Set-Location`, `sl`, `Push-Location`, `Pop-Location`),
  `-C`, a word that starts with `--git-dir` or `--work-tree`, or one that starts with `GIT_DIR=` or `GIT_WORK_TREE=`.
  It does not read where the word leads and stats nothing, so this is denied from every working directory, also where
  no repository holds an archive; the denial says to run the clean with the repository as its working directory, where
  the first rule decides, or to ask the user. `git clean -fd` and a clean without such a word are not affected.
  Because this applies in every repository, git, clean and the flag must stand in one command of the line (cut at `;`,
  `&`, `|` and line breaks): `cd app && git pull && ./gradlew clean build -x test` passes, `cd <repository> && git log
  -x --grep clean` is denied. Near the archive the words are still read over the whole line.
  `git stash --all` (`-a`) was measured with git 2.55 and is not denied: an archive entry is mode 0000, git reads every
  ignored file before it removes any, so the stash fails and nothing leaves the work tree. Limits, the same list as the
  spec and the hook's docstring: (a) a `git clean` that reaches another repository without one of those words
  (`env --chdir`, `sudo -D`, `uv --directory`, `pwsh -WorkingDirectory`, a `GIT_DIR` or `GIT_WORK_TREE` exported
  earlier or set in PowerShell syntax, a `core.worktree` setting, an alias of `cd`, `AUTO_CD`, a `cd` inside a function
  or a sourced file, a flag that reaches the clean from another command of the line as in `echo -fdx | xargs git
  clean`); (b) `git`, `clean` or a flag that is not written out; (c) any other command that deletes files
  (`rm -rf`, deleting the clone), and `git stash --all` where mode 0000 does not hold (root, Windows, an entry somebody
  made readable): the archive then moves into the stash; (d) a person running `git clean` in their own terminal. Changes
  `idd-805-clean-sent-elsewhere`, `idd-805-fix1`.
- **The plan and the Implementation Complete of the account running the pipeline are read on a repository it cannot
  write to (#840).** Only the Diagnosis read accepted such a comment (#444); `spec-change.py plan` answered `none` and
  `ic` printed nothing. The rule for whose comment counts is now one definition, `scripts/lib/commentauthor.py`: the
  author can write, or is the account running the pipeline. `plan` and `ic` take `--authors writers-or-operator`, which
  `idd-implement`, the spec contract and `idd-verify` pass. Without the flag both read writers only, as before: the
  spec gate of `idd-close` and `meeting-deliverable.py` keep that, because closing needs write access. Change
  `idd-840-comment-author-rule`, `idd-840-fix1`.
- **`idd-close` Step 6.5 reads a bare-name marketplace source under `metadata.pluginRoot` (#815).** With
  `"metadata": {"pluginRoot": "./plugins"}`, `"source": "formatter"` is `./plugins/formatter` in Claude Code; the scan
  read it from the marketplace root, found no directory, and the closing comment said `not a distribution repo`. A
  string source is now read by Claude Code's two rules. A string that names no existing directory by either rule (or is
  empty), and a bare name under a `pluginRoot` that cannot be used, are listed as not judged; before, they read as "not
  a member". A directory that exists outside the repository is still judged and not a member. Change
  `idd-815-bare-name-under-plugin-root`.

- **The clone of a second session gets the main folder's whole `.claude/.idd/local.json`, not the `ci` field alone
  (#843).** With `ci` alone in the clone, a reader that walks up found that file first, so `pr_policy`, `verify_stop`,
  `merged_branch` and `project_tests` read as not set there, and a project's own `test_command` was silently replaced
  by the command IDD composes; without a copy, `project-test.py plan` exited 6 in the clone. `idd-clone.py create` now
  copies the file byte for byte, under the conditions it already checked, also when the file has no `ci`. Its stderr
  line begins `config:` (it began `ci:`) and names the top-level fields the file sets. A clone that already has a
  config keeps it. Change `idd-843-clone-carries-whole-config`.
- **The CI gate confirms that every submodule of the checked commit is checked out before it runs the command
  (#826).** `git submodule update` exits 0 and leaves out a submodule whose update mode is `none` or that is not
  active, so the command ran without that content: a build that needed it was recorded as `fail`, and a check that did
  not need it passed on less than the commit's content. The gate now looks at every gitlink, at any depth; one that is
  not at the recorded commit is exit 4 with a message that names the path and the reason (`update=none`, `not active`,
  no entry in `.gitmodules`). A commit with a gitlink and no `.gitmodules` is exit 4 as well. A submodule that is left
  out on purpose is listed in the new `ci.optional_submodules`. Change `idd-826-gate-confirms-submodules`.

- **A run of the CI gate leaves the clone's `submodule.*` git config as it found it (#827).** The gate initializes the
  submodules of the checked commit in a temporary linked worktree, which shares the clone's git config, so
  `git submodule update --init` registered every submodule the clone had not initialized (URL from the commit's
  `.gitmodules`) and set an existing `submodule.<name>.active` to true, and the entries stayed. The gate now reads the
  entries before the step and right after it, and puts back every key the step changed, on every exit path: pass,
  fail, timeout, a failed or timed-out step, SIGTERM and SIGHUP. It puts a key back only while the key still has the
  values its own step gave it, so two runs on one clone at the same time leave no entry behind either. Changes
  `idd-827-gate-restores-submodule-config`, `idd-827-fix1`.
- **Test repositories no longer start git's background maintenance (#838).** A suite that copied a fixture repository
  right after a commit could fail in `cp -R`, because `git maintenance run --auto` held a lock file under `.git/objects`
  for a moment. `git_fixture_setup` now gives its private template a `config` with `maintenance.auto=false` and
  `gc.auto=0`, so every repository a suite makes with `git init` or `git clone` starts with both off, also when the suite
  empties or replaces the private global config.
- **Three comments of `spec-change.py` say what git does (#559).** `rev-list --objects` prints a file name only up to
  its first line feed, not as it is; an object file that cannot be opened is skipped by the search only up to git 2.55
  (2.56 ends it with 128); and the exit code of the search catches an object that cannot be read to its end only when
  the search reads it (not the target of a symbolic link). The usage text and the #548 entry below say that no other
  directory is excluded "under that condition", as the requirement does. No behaviour changes.
- **`docs/commands.md` says what each command does with a Complexity line it cannot route (#339).** The verdict table
  said that `/idd-plan`, `/idd-implement` and `/idd-all` stop before doing anything and that every non-routable line
  is withheld; `/idd-all` stops after its own diagnose, and a diagnosed meeting is not judged on its Complexity line.
  The `/idd-plan` and `/idd-all` sections now say what they print when the Diagnosis has no Complexity section, and
  the `/idd-all` section says how rest mode reports an issue that its own diagnosis leaves not actionable.
- **The unattended example of `choice-first-decision-rendering` names an issue (#569).** It still read `/idd-all
  --pr`, which since #478 is a rest run over every open issue; it now reads `/idd-all #N --pr`, as MANIFESTO does.
  Change `idd-569-unattended-example`.
- **The idd-clarify spec says how the skill decides unattended mode and what its columns are called (#428).** The
  spec still required a test for a terminal on standard input, which #222 removed because the Bash tool of the harness
  never has one, and still named the third column `Suggested canonical` (`Question for you` since #294). It now names
  `is_unattended` (the variable, then the state file of an unattended run), with an Example and the new suite
  `clarify-unattended` that runs Step 4.8.A's block. `spec-path-refs` no longer reads a scan that could not read a file
  as "no dangling path", and stops when `mktemp -d` fails. Change `idd-428-clarify-spec-drift`.
- **A verify reviewer's probes go to the system's temporary folder, and the round deletes them (#590).** Time Machine
  failed on paths a round left below `~/.cache`: a tree hundreds of folders deep and a file name too long to back up.
  `verify-round.py new` now adds a link `probe` in the round's directory to a folder of that round in the system's
  temporary folder, which Time Machine does not back up; every lens prompt of the manual fan-out, and the focus
  of every lens and of the Devil's Advocate given to the workflow engine, name `$VERIFY_DIR/probe` as the only place
  for test data and probes (not the engine's context block, which it reads as data). `remove` deletes that folder
  before the round, and only the very folder `new` made: the round records its path, device and inode, and the folder
  is in the system's temporary folder with the round's name in its own. A link someone repointed (a relative link, a
  copy, a folder moved elsewhere) is removed as a link only: that folder is named and kept, and `remove` exits 2. `new`
  deletes the folder with a round left for 14 days. Change `idd-590-probe-folder`.
- **Rest mode no longer runs an issue that an account without write access released (#571).** The class `outsider`
  looked only at who wrote text. An account with the triage role can take `parking-lot`, `epic` or `north-star` off an
  issue, or reopen it, and so make it one a rest run takes. The newest removal of each of the three labels and the
  newest reopening must now come from an account with write access or a bot; an issue whose events cannot be read
  completely, or one of whose events GitHub returns as nothing, is `outsider` too, and the other issues are
  classified as usual. An older event without an account does not keep the issue out once a newer one of its kind
  comes from an account with write access. The events come with the one query of
  the open issues. `lib/intent.py` holds the reading of a timeline event for the close stage and for rest mode.
  Change `idd-571-who-released-the-issue`.
- **Four gates no longer pass on a variable that another bash block set (#414).** Every Bash call is a new shell, so a
  block that read `$ISSUE_NUMBERS` or `$N_ROOTS` from an earlier block read nothing: the existing-work checks of
  `idd-implement` Step 0.37 and `idd-all-chain` Step 0.4.1 looped zero times and counted as done, and the cap of
  `idd-all-chain` Step 0.4.5 took an empty count for 0. These blocks, `idd-diagnose` Step 0.5 and the two `idd-comment`
  blocks now carry their values as single-quoted placeholders and stop through the new `scripts/block-values.py` when a
  value is not filled in. `idd-comment` verifies the mentions and posts in one call, and fetches the collaborator list
  in that call only when the comment has a mention; the scratch directory used to be removed when the call that made
  it ended. It posts nothing when the list was read only in part (a page that failed) or when the comment file could
  not be copied whole, and it posts the file byte for byte. A value with a single quote is written as `'\''`. A new suite, `cross-block-vars`, counts for every skill the reads of a variable the block did not set and
  fails when a count goes up (`references/self-contained-blocks.md`); an assignment inside `$( … )`, or before a
  command name, does not count as a value of the block. Changes `idd-414-blocks-carry-values`,
  `idd-414-block-values-scope`.

- **What the review of the verify convergence batch found (#629, #633, #634, #596, #782, #824, #514, #445).** A run that
  started with the Codex quota used up no longer merges after a later round had the seat again: `init --codex-call`
  writes the answer into the run state, and the close stage and `next` read it. A sub-run of a chain does not probe again.
  The clean-up after a stopped verify looks at the run id again under the lock and removes the marker in the same
  command. Earlier rounds keep the order of their commits and include reports on a pull request the issue points to. A
  report GitHub did not render still needs its places, and a place in a deleted file is refused. A declared plugin
  version must be exactly x.y.z. The cross-model seat is asked for the chain of calls it can see. `### Open verify
  findings` stays until a later round passes. Changes `idd-629-fix1`, `idd-633-fix1`, `idd-634-fix1`, `idd-596-fix1`,
  `idd-782-fix1`, `idd-824-fix1`, `idd-514-fix1`, `idd-445-fix1`.
- **`idd-verify` and `idd-comment` find plugins that were loaded from a path (#824).** `plugin-dirs.py locate` looks at
  `IDD_PLUGIN_DIRS` first, then at the plugin cache, and answers with the version floor in mind. A declared plugin
  without a version is reported as that, not as too old. Change `idd-824-locate-a-plugin`.
- **A commit lookup for issue `#10` no longer finds `#107` (#348).** Skills looked up an issue's commits with
  `git log --grep="#$NUMBER"`, a substring match, so `#10` also found `#107`, `x#100` and `owner/repo#10`: a Current
  Status listed another issue's commit, `idd-verify`'s auto-detect counted other commits into the diff range, and the
  semantic gate of `idd-close` passed on another issue's commit. Every lookup now runs `git log -E --grep` with the
  pattern of the new `scripts/issue-ref.py` — the rule of `references/pr-issue-matching.md`, from
  `scripts/lib/issuerefs.py` — and stops when the issue number is not one (an empty pattern matches every commit):
  `idd-update`, `idd-close` (and `scripts/close-final-state.py`, now `-E`), `idd-issue` Step 4.8, `idd-verify`,
  `idd-all-chain`, `idd-report`, `idd-reorganize`, and the release narrowing of `scripts/marketplace-members.py`.
  `idd-verify` compares a PR's refs with whole lines, and with no input it reviews `HEAD~K..HEAD` only when those K
  commits are exactly the issue's (`issue-ref.py --range`); otherwise it asks for the input instead of counting.
  Changes `idd-348-bounded-commit-lookup`, `idd-348-fix1`, `idd-348-fix2`.
- **A multi-finding run log that quotes a third party is not committed (#421).** The run log keeps every finding's
  quote verbatim and was committed by default, so a chat or a transcript put other people's words on the remote. The
  Stage 3 preview now marks each row whose quote is not the user's own with `[third party]` (the model judges, the
  person can change it); when any row is marked, or the count was never set, Stage 4.5 keeps the whole run log on this
  machine (`scripts/run-log-local.sh`: never `git add`ed, its path in the `info/exclude` git reads, the common git
  dir's in a linked worktree), over every other decision; when `git check-ignore` still does not report it ignored,
  Stage 4.5 stops before the run log is written. The format does not change and older run logs are left alone; the
  general repository-content gate stays in #395. Changes `idd-421-third-party-run-log-local`, `idd-421-fix2`.
- **An issue-body edit that would drop a heading is not sent (#345).** `gh-egress.sh edit` overwrites the whole body,
  and its only guard against a lost body was the near-empty floor: an empty variable plus the Current Status block passed
  it and replaced a whole issue. The REST transport now reads the body it replaces before any write; every heading above
  its first `## Current Status` line (`scripts/lib/heading_keep.py`) must still be in the new body, otherwise nothing is
  written and the exit is 18 (16 and 17 were taken). A body that cannot be read is not replaced. `--allow-heading-loss`
  (edit only) skips the check for a rewrite on purpose. idd-update Step 1 is now a code block that reads comments page by
  page and parses JSON with gh's `--jq`, never through `echo`; it prints the body for reading only, and the body
  written back is the one Step 5 reads in the same call. IDD's own "attachments not uploaded" list, which the upload
  step removes with its heading, is the one block the check leaves out; a heading after a quote marker and any number of
  spaces counts. Changes `idd-345-keep-headings-on-edit`, `idd-345-fix1`.
- **`/idd-list` no longer prints "everything you can do is done" while issues wait for a diagnosis (#568).** The
  all-blocked banner was printed whenever nothing was actionable and something was blocked. A listing with 0
  actionable, 3 blocked and 17 undiagnosed issues got the banner, although `/idd-diagnose #N` on those 17 is
  something to do now. The banner is now printed only when the Actionable now group and the Needs diagnosis group
  are both empty and the Blocked group is not. Its text (#84) is unchanged, and so are the footer counts. Change
  `idd-568-banner-waits-for-diagnosis`.
- **`/idd-list` tells you to close an open issue whose work a merged PR already declares (#581).** It sent such an
  issue to `/idd-diagnose #N` while `/idd-all #N` said `already merged in PR #P -> /idd-close #N` for the same
  issue: the listing only fetched open PRs and never asked the existing-work helper. Step 3.5 now calls
  `scripts/check-existing-work.sh` once for the open issues of the listing; the next step becomes
  `/idd-close #N (already merged in PR #P)`, and a Blocked, Parked or tracking row only gets the note. When the
  lookup is incomplete the suggestion stays as it was and the footer prints the reason. The helper takes
  `--issues-file F` (the caller's listing: state and creation time), so it does not read each issue again, and may
  then be called without issue numbers; `scripts/pr-ref-index.py` takes the answer with `--existing-work-file`.
  One listing costs two more PR-list reads, plus one events read per issue that has a merged declaring PR. When the
  merged list was not read, every open issue without a merged PR is named in the footer, also one an open PR settled at
  `blocked`. Changes `idd-581-list-sees-merged-work`, `idd-581-fix1`.
- **`/idd-list` shows a PR under an issue only when the PR declares it (#368).** The issue→PR index matched any
  `#` followed by digits in a PR body, so a cross-repository reference (`repo#7`) and a prose mention ("follow-ups
  recorded: #43") both put the PR under the issue, built clusters out of mentions, and pointed the suggested next
  step at a PR that does not address the issue. The rule of `references/pr-issue-matching.md` now has one
  implementation, `scripts/lib/issuerefs.py`; `scripts/check-existing-work.sh` and `scripts/pr-ref-index.py` both
  import it. Only a declared issue (a line that starts with `Refs`, `Closes`, `Fixes` or `Resolves`) gets a PR row
  and counts toward a cluster; a mention is not shown, and the footer says `N mention-only refs not shown`; a PR
  created before the issue is not its PR (Step 2 now fetches `createdAt`). A PR body that names its issue only in a
  list item (`- Closes #N`) or a sentence no longer gets a row. The helper's results do not change. A fence ends only
  at a fence of the same character and at least its length, and the index keeps issue numbers of eight and nine digits
  as the helper does. Change `idd-368-one-matching-rule`.

- **`/idd-list` no longer says a `blocked` label puts an issue in the Blocked group (#337).** Step 3.7 and Step 5 named
  two extra signals from #84, a `blocked` label and a "wait-class" next step, but no step has computed either since
  the three-signal gate: both were retired in 3.1.0 and the text now says so. The Blocked group has one source, the
  `### Blocking` section of the issue body. An issue that only carries a `blocked` label, with an empty Blocking
  section, is grouped by the other two signals and keeps its lifecycle command; to take an issue out of the actionable
  list, write `### Blocking` or apply the `parking-lot` label. The new suite `idd-list-groups` runs the Step 3.7
  block from the skill file and pins this. No change of behaviour since 3.1.0.
- **The routing record of a verify round holds values that were read, not values a model made up (#434).** The bash
  block of `idd-verify` Step 5d was an illustration: it called four shell functions that no file defines, held
  `<count>` placeholders that fail `bash -n`, read a variable nothing sets, wrote a fixed version and hid `idd-route`'s
  errors. Each round the running model filled the gaps its own way, so one model had several spellings in
  `routing-stats.jsonl`. The step is now one call of the new `scripts/routing-record.py`. The session gives two values,
  the agent that implemented the change and the signals; the helper reads the Complexity of the latest trusted
  Diagnosis, the files and changed lines of the round's diff, the round trips (the verify reports and pointers on the
  issue, by authors who can write or by the running account), the finding counts from the report's findings tables as GitHub renders them, and the plugin's version. The
  agent is put in lower case with its version dotted (`claude-opus-5.5`). When a value cannot be read no record is
  written and one line beginning `routing outcome not recorded:` gives the reason; `idd-route`'s own messages are
  shown. Counts no longer come from lines that hold the word Blocking, MEDIUM or LOW. When the login of the running
  account cannot be read, nothing is recorded. Records written before this change may spell the agent, or count
  findings, another way. Only installs with `idd-route` are affected. Change `idd-434-verify-routing-record`.
- **`idd-verify` finds the open pull request of an issue after the repository was renamed or transferred (#803).** Its
  input detection now searches under the current name. Change `idd-803-input-detection-current-name`.
- **A failed verify no longer blocks its own fix round (#445).** `idd-update` wrote the findings into `### Blocking`,
  which the actionability gate reads as an outside blocker. They go into `### Open verify findings`. Change
  `idd-445-findings-are-no-blocker`.
- **A stopped run removes only its own record (#634).** `close-stage.py reset --run-id` leaves the run state of another
  `/idd-all` on the same issue alone. Change `idd-634-reset-own-record`.
- **The review rules reach the reviewers in their prompt, not inside the data (#798).** They followed the fenced spec
  data in `spec-block.md`, so every seat reported them as instructions hidden in the evidence. `verify-round.py rules`
  now writes one rules file for each seat, and the data files hold data only. Change `idd-798-rules-apart-from-data`.
- **The carve-out branch of `idd-issue` Stage 4.5 writes through no symlink (#825).** Its own `touch` and its fixed
  scratch name `.gitignore.tmp` were outside the checks #447 added to the helper: a dangling `.gitignore` link
  could create a git hook, and a tracked `.gitignore.tmp` link could overwrite one. The branch refuses a symlinked
  `.gitignore` first and rewrites it through a new file that is renamed when complete; a rewrite that fails leaves
  the file whole and falls back to not committing the run log.

- **Fixes from the review of this batch (#748, #475, #552, #343, #657, #789, #510, #496).** A PATH with no absolute entry stops
  the spec preflight instead of searching the current directory; the archive helper reads the task list from a file; a clone
  without a remote uses its own `main`; the clarity check refuses a second Type or Status column and text around the block;
  a renamed requirement keeps its Examples in `delta-check`; `.gitignore` is put back only when Spectra's starred line went,
  and the archive commit adds its paths literally; `spec-change.py plan` names the id of its comment; two open changes of one
  issue stop the lookup instead of one being taken (#496, a reversible decision for the maintainer). Changes `idd-<N>-fix1`.

- **The archive helper of this repository posts a long task list (#475).** `.claude/scripts/spectra-archive-post-ic.sh`
  refused a comment over 60 KB, so `/idd-close` found no checklist for a change with long tasks. It now shortens the longest
  tasks, keeps every one on the list and says so. Change `idd-475-long-tasks`. The Example of the wrapper's calls to
  `scrub-authors` is named for the three calls it checks (#614, change `idd-614-wrapper-calls`).

- **The main specs hold six changes that were done but never archived (#482, #433).** Among them the privacy gate, the runtime
  policy, the model and the backend of `idd-verify`, the second source of a checklist, and the routing of meeting issues.
  Where the behaviour had moved on since, the text says what the plugin does now; two new suites check it.

- **`/idd-clarify` writes only rows that can be read again (#343).** The model sometimes wrote a Type or a Status of its own, and
  the gate of `/idd-diagnose` or a later `--status` then misread the row. A new block is checked before it is written
  (`clarity-gate.py --check-block`), `--status` finds its row also in a body saved in the browser (CRLF), and the final
  report of `/idd-all` stops reading the block at the next heading. Change `idd-343-clarity-block-checked`.

- **A repository without a remote no longer leaves an action item on every issue (#552).** The lookup for existing work ran
  `git fetch origin` there, failed and answered `unknown`, which an unattended run reports each time. It sees that there is
  no remote, says so, and reads the clone's own `idd/N` branches. Change `idd-552-no-remote-no-fetch`.

- **`idd-implement` no longer picks the newest plan by reading the comments (#510).** Whether the tasks go into the plan comment or
  into a comment of their own depends on the heading of that plan. `spec-change.py plan` prints it (`heading`), from the comment
  it read itself, so a plan by an account without write access cannot decide it. Change `idd-510-plan-heading`.

- **Work that can only be done after the merge has a place (#665).** The change is archived before the pull request is opened, so
  such a step could not be ticked as a task, and deleting the task counted as unfinished work. It is not written as a task now:
  the plan and the Implementation Complete list it under `### After the merge`, without checkboxes. Change
  `idd-665-after-the-merge`.

- **`spectra coverage` sees the tests of an IDD change (#795).** The contract asked for a marker that only IDD's link check reads, so
  Spectra's verify reported no coverage in every repository that follows it. New tests carry
  `spectra-scenario: <capability> / <Scenario> / <Example>`, which both read; tests marked `spec-example:` need no change.
  Change `idd-795-one-marker-for-both`.

- **The spec preflight takes no command from the repository (#748).** With an empty or relative entry in PATH (a trailing colon,
  `.`), the block ran a `python3`, `jq` or `gh` that lay in the repository. It uses only the absolute entries now, also in
  `idd-all`'s copy and in the early preflight. Change `idd-748-absolute-path-entries`.

- **The archive commit holds only the archive (#789).** `spectra archive` takes its own line out of `.gitignore` and the newline
  off the end of a main spec, and those changes went into the commit unseen. `archive-settle` puts both back, lists the paths
  that belong to the archive (`commit`) and every other change in the tree (`outside`); the contract commits the first and
  prints the second. Change `idd-789-archive-commit`.

- **An Example written the wrong way is found before the archive (#657).** `delta-check` now lists a `No executable check:`
  line under an Example and an Example title used twice. The link check refused both, but only after the archive, and the
  correction cost a whole `idd-<N>-fix<k>` change. Change `idd-657-examples-checked-early`.

- **The link check reports a test whose Example is gone (#760).** When the reviewed range takes an Example out of a spec and a
  test still carries its marker, `links` lists it under `missing`, with the file. Before, a delta that lost an Example by
  mistake passed everything. Change `idd-760-lost-examples`.

- **Work that starts in the first commit of a repository can be checked (#563).** For a repository in local mode (`spec_archive`)
  `link-base` answered `error` when the oldest commit naming the issue was the root commit. It gives git's empty tree now, and
  `links --base` takes it, so the specs of the root commit are checked too. Change `idd-563-root-commit-base`.

- **A range cannot point the link check at another directory (#493).** When `.spectra.yaml` changes `spec_dir` while the
  old directory still holds specs, `links` answers `error` with both names; before, it read the new directory and answered `ok`
  for changes in the old one. A `spec_dir` in quotes with an escape, a doubled quote, spaces at an end or text after the quote
  is an error too; each was read as another path. Change `idd-493-spec-dir-in-the-range`.

- **The link check reads the same under any colour setting of git (#556).** With `color.ui` or `color.grep` set to `always`
  every marker was reported missing, and with `color.grep.match=normal` a marker in a `.md` file or below the spec directory
  counted as a test. Change `idd-556-links-without-colour`.


- **A comment headed "Implementation Completeness review" is no longer read as the Implementation Complete (#496).** It was chosen
  when it was the newest, read as a comment from before the spec rule, and passed the archive gate. Also, when verify rejects a
  `no behaviour change` declaration, the fix posts its plan line before the propose, so an interrupted unattended run can
  go on. Change `idd-496-heading-and-first-change`.
- **A spec check no longer ends without an answer (#558).** `spec-change.py archived` printed a traceback and exited 1,
  which reads as `refuse`, when a directory name below `changes/` was not valid UTF-8; it answers `error` now. One git command
  has ten minutes: a tree with millions of paths could hold an unattended run without a word. Change `idd-558-checks-answer`.
- **A `## Diagnosis` heading inside a code block no longer counts as a Diagnosis (#819).** A comment that showed how
  a Diagnosis is written replaced the real one for every reader: the gate, the type reads of `idd-all` and
  `idd-close`, and `check-diagnosis-readiness.sh`, where it was a documented limitation (#65). `idd-close`
  Step 3.6 takes what may follow the word from the same rule, so `## Diagnosis Decisions` is another heading there too.
- **`idd-close` Step 1.6 matches file names that are not ASCII, and sees what a merge commit deletes (#818, #819).**
  git prints such a name escaped by default, so a checked item that named `docs/測.md` was reported as "not in the
  issue's commits", and a test file in a top-level `tests/` was not recognized. Names are now read unescaped; a
  name git still quotes (a tab or a quotation mark in it) becomes a warning. `close-final-state.py` reads a merge
  commit of the issue by its diff against the first parent, so a file it deletes is listed.
- **`idd-close` Step 3.6 reads the Residue of a Diagnosis by someone who can write (#814).** It picked the newest
  comment with a Diagnosis heading whoever wrote it, so on a public repository anyone could hide the residue the
  maintainer declared behind a `(none)`. Newer comments that are passed over for their author are counted in one
  line.
- **A failed write to the chain's spawn manifest is shown (#812).** `idd-implement` Step 5.7 ended the call of
  `manifest-append.sh` with `2>/dev/null || true`; no manifest is already exit 0, so the suffix could only hide a
  real failure. It now prints one line with the exit code and goes on. `idd-diagnose` and `idd-plan` described the
  call in prose; they hold it as a block, and the suite checks that no call hides an exit code.
- **The remaining array loops of `idd-issue` run under bash 3.2 with `set -u` when the array is empty (#807).**
  Pasted images, Telegram attachments, tracking repositories and their cross-links used `"${a[@]}"`, which the
  bash of macOS takes for an unset variable when the array is empty. They use `${a[@]+"${a[@]}"}` like the epic
  block (#785), and the suite that CI runs with bash 3.2 runs each of them empty and with values.
- **Two steps of `idd-issue` no longer need GraphQL (#806).** `--bundle-mode` looks the `epic` label up with
  `issue-labels.py exists`, and the baseline tag of Step 3.6 reads the default branch with `gh api`. Both used
  porcelain that a cloud session refuses, and `gh label list --search` could miss a label that exists. A label
  lookup that fails is now reported as that, not as a missing label.
- **`/idd-edit --body-file` reads a file in your own macOS temporary directory whatever `TMPDIR` is (#801).** The
  path check refused `/var/folders/…/T` when the helper ran with `TMPDIR` set elsewhere, for example outside a
  sandbox the file was written in. Other paths under `/var` and `/etc` are refused as before, and the message now
  names the directories that are accepted.
- **Three cases the checks of `/idd-edit --correct` missed (#800).** Turning a `<details open>` whose closing tag
  stands below the section into `<details>` (or back) is refused: the text below would start collapsed. Tags are
  read with their quoted attribute values, so `<details title="a < b">` is one tag and the `<s>` in
  `<span title="<s>">` is none. Of two quotations with the same text, one that was already folded no longer lets
  the other be folded.
- **`/idd-edit --correct` says what is wrong when a replacement adds a quotation (#788).** A replacement that kept
  every `Original text` quotation and added another was refused with "does not preserve an Original text
  quotation", pointing at the new one. It is still refused; the message now says that a quotation is added, which
  one, and that the words go into a decision comment. When a quotation is missing, the message names that one.
- **Issue bodies with backslashes survive zsh (#802).** The `echo` of zsh reads backslash sequences in its argument:
  `\nu` becomes a line break and everything after `\cdot` is dropped. `idd-all-chain` (the proceed-anyway audit)
  and `idd-clarify --status` passed the body through it and wrote the result back. Both compose the new body with
  the new `scripts/issue-body.py`, which changes one place and keeps every other byte. `idd-clarify` also no
  longer mixes gh's stderr into the body it read. Every other `echo "$VAR" |` in the skills, references and rules
  is now `printf`, and a suite keeps it so.
- **`idd-update` no longer deletes an audit block that stands below `## Current Status` (#791).** `/idd-clarify`
  and `idd-issue` Step 4.7 append their block to the end of the body. On an issue that already had a Current
  Status the block stood below it, and the next update cut it away with the old status: the `### Clarity Surface`
  table was gone and the gate of `idd-diagnose` let an unanswered question through. The splice now moves such a
  block, its text unchanged, to above the new status. The list is closed: `### Clarity Surface`,
  `### Linked-Context Siblings`, `### Chain pre-flight`.
- **What the review of this batch found in the close stage (#641, #517, #589, #576, #464, #652, #618).** A merge by
  decision needs a Decision comment that names the verify report, its full commit and the merge in one fixed line
  (`close-stage.py approval-line` prints it, `idd-comment --approve-merge` adds it) and quotes the person; it is read
  again right before the merge. One close stage runs at a time for an issue. The age of the run, its CI failures and
  the rules of the default branch are read again before the merge or the push, the rules on every page. A moved
  submodule counts as a change whatever `diff.ignoreSubmodules` says, a rebase that cannot be looked into keeps the
  branch, and a round is judged on the one read of its record.
- **Nine places where the close stage or the verify gate took no answer, or an odd one, for a yes (#481).** A GitHub
  answer without the field asked for, a check in an unknown state, a coverage line of 0 / 0, a findings row in lower
  case outside a table, a verdict after a line break inside emphasis, a comment whose time does not read, a
  teammate's edit of a dashboard comment, and a default branch that is not the repository's each stop the merge now.
  A bot's edit of the issue text no longer stops it, as the spec says. The pull request body promises a merge only
  for a report the close stage accepts. Change `idd-481-no-answer-is-no-yes`.
- **Two more forms of a close keyword are found (#484).** Emphasis marks around the keyword (`**fixes** #5`) and a
  `www.github.com` address got past the scan of commits, titles and bodies. And when a run opened no pull request
  because `pr-check` asked first, the close stage now gives that reason instead of only "found 0". Change
  `idd-484-trap-forms`.
- **A direct-commit run no longer pushes past the rules of the default branch (#464).** GitHub lets an admin's push
  through a ruleset or a branch protection that asks for a pull request or passing checks, and tells nobody. The
  close stage reads both before the push and stops at verified when a direct push would go past one, or when they
  cannot be read. Change `idd-464-push-rules`.
- **A verify round is recorded only in the run it belongs to (#618).** When another `/idd-all` started on the same
  issue between two rounds, the first run's next gate took the new run's record for its own and wrote its round there.
  `init` now prints the run's id, and `gate` and `next` take `--run-id` and answer `replaced` when the record on disk
  is another run's. Change `idd-618-run-id`.
- **The close stage reads the Clarity Surface table as the diagnosis gate does (#835).** A row whose Status is none
  of the five values (`open`, an empty cell) stopped a diagnosis but not a merge. Under a Clarity Surface heading such
  a row is now an open question for the close stage and for rest mode too. A Status column of another table keeps the
  old reading, so a progress table does not hold a merge. Change `idd-835-clarity-status-values`.
- **Updating the branch from the default branch no longer stops the merge (#589).** The close stage refused any
  commit that did not name the issue, so merging `main` into the branch, or building on another issue's branch that
  was squash-merged first, always ended in a merge by hand. A merge commit of the default branch, and a commit none
  of whose files is in the diff that would land, are no longer counted. A stray commit whose change would land still
  stops, and the reason says which commits were not counted. Change `idd-589-commits-on-default`.
- **A long `/idd-all` run is no longer stopped by its own length (#576).** The 24 hours now count from the last verify
  round of the run, as they already did with a stop mode, not from its start. A run without a stop mode is refused
  after 7 days. Change `idd-576-run-age`.
- **The close stage works on the clone it is given, whatever `GIT_DIR` says (#675).** A shell that had `GIT_DIR` or
  another git location variable set (a git hook, a command started by git) made the named `/idd-all #N` check, switch
  and delete branches in the repository those variables name. No process the close stage starts gets them any more.
  Change `idd-675-git-location`.
- **A verify report that opens with an HTML comment is found (#790).** The close stage looked for `## Verify: #N` on
  the first line of the raw comment, so a report that begins with the usual `<!-- idd:comment … -->` marker was "no
  verify report", and that reading still used up one of the two rounds of an unattended run. It also skipped such a
  report when an older one passed, and judged the older one. Lines that hold only an HTML comment are now skipped. A
  newer report with other text in front of its heading, or an emoji in it, is never read past: the gate says what is
  wrong with it. Change `idd-790-report-opening-line`.
- **`close-stage.py next` no longer answers fix when a `--review` or `--in-chain` run has nothing to fix (#654).**
  Such a run fixes Blocking findings only, but without a stop mode `next` looked at the round count alone and said
  fix for a round with 0 Blocking. It now answers stop without a merge, and its `to_fix` counts Blocking only, as
  the Phase 4 loop does. Change `idd-654-next-review-run`.
- **A meeting in `/idd-all-chain` is no longer a verify FAIL (#384).** A meeting stops at `diagnosed` on purpose; the
  chain read that as a failure and dropped every issue queued under the same root. `scripts/run-route.sh` says what
  a run did, from its commits first and the trusted Diagnosis second; a meeting is listed with its next step, the
  rest of its root goes on, the cluster pull request does not name it, and a chain without a commit opens no pull
  request. The Action items of `/idd-all` use the same answer, so code whose Diagnosis later says meeting is not
  reported as a meeting that stopped. The chain's maps now read back under zsh what they wrote. Change
  `idd-384-meeting-in-a-chain`.
- **Changing the branch no longer writes over files git ignores (#587).** git takes an ignored file as expendable: a
  checkout or a fast-forward that brings the same path replaces it without a word. Every `git checkout` and
  `git merge` the skills run or tell a person to run now carries `--no-overwrite-ignore` and stops with the names of
  the files; `git pull` and `gh pr checkout`, which cannot, are gone from the flows (`idd-verify --pr` fetches the
  head and checks it out detached). When `/idd-all` degrades to direct-commit and cannot return to the default
  branch it stops, where it used to commit on the branch it had made. `checkout-keeps-ignored` checks every command.
  Change `idd-587-ignored-files`.
- **`/idd-all` goes on when the name of its branch is taken (#391).** Where `idd/<N>-<slug>` existed and there was
  nothing to continue, the branch setup held only a comment that told the agent to ask, and an unattended run has
  nobody to answer. `scripts/take-branch.sh` now decides: an empty branch is used again from the newest default
  branch, one with unmerged commits is gone on with, and the leftover of a merged pull request is left alone and
  `-2` is made. It stops only where commits or a file could be lost. Change `idd-391-name-taken`.
- **`/idd-all` learns in Phase 0 that its spec preflight would stop it (#646, #501).** The answer came from
  `idd-implement`, after the Diagnosis was posted and a branch made. `scripts/spec-preflight-early.sh` asks the same
  preflight once the path is known and before anything is made; it stops only on an answer that is certain to stop
  code work later, and lets a meeting go on. A batch and `/idd-all-chain` ask once; rest mode asks for each issue. `idd-ci-gate.sh` now
  says how to repair a `local.json` that git tracks, and in which order, so that the command is not lost. Change
  `idd-646-spec-preflight-early`.
- **`/idd-all` is no longer stopped by its own marker in a repository without an ignore rule (#404, #564).** The
  unattended marker and the run state live in `.claude/.idd/state/`; where the repository did not ignore that folder,
  the clean-tree check of PR mode refused them as uncommitted changes and rest mode did not start. The first write
  now adds the rule to the clone's own `info/exclude`. A marker that cannot be written (a read-only `.claude/`) is
  reported and the run goes on. `process-attachments.sh download` writes no empty manifest for an issue without
  attachments, so none ends up in the pull request. Change `idd-404-run-state-ignored`.
- **A PR-mode `/idd-all` no longer switches the branch of a folder another session works in (#842).** It made and
  checked out `idd/<N>-…` before `idd-implement` asked for the tree lock. It now asks first (`scripts/claim-tree.sh`);
  when another live session holds the folder, every phase runs in the standalone clone of the issue, and neither the
  branch nor the unattended marker of the shared folder is touched. The run prints `→ Working in:`. It stops, before
  anything is written, only when another session already works on the same issue or no clone can be made. That clone
  and the directories of rest mode now hold their submodules, so a repository that needs one builds there; a
  submodule that cannot be fetched is reported and no folder is handed out. A folder an earlier run of the same
  issue left on its `idd/<N>-…` branch no longer stops the next run. Changes `idd-842-folder-before-branch`,
  `idd-842-branch-of-the-issue`, `idd-842-standing-requirements`.
- **A session is no longer told that its own tree lock is held by another one (#680).** The lock was named after
  `$PPID`, which is Claude Code when a block runs directly in the Bash tool and the wrapping shell when the same
  block runs through `bash <<EOF` or from a script file; the second call then moved the session into a clone of its
  own. `idd-tree-lock.sh` has a `--session-of <pid>` form, used by `idd-implement` and `idd-close`, that names the
  session by `CLAUDE_CODE_SESSION_ID` and the process by `CLAUDE_PID` when Claude Code sets them. Change
  `idd-680-session-identity`.
- **The stops of `/idd-clarify` and of `idd-issue`'s plugin check stop (#437).** Six blocks of `idd-clarify`, the
  block of `idd-issue` that checks the plugin of a `.docx`, Telegram, Mail or Notes source, and the block of
  `references/cross-repo-cwd.md` called a function nobody defined: the shell printed "command not found" and went
  on, with an empty issue number or without the plugin. Each block now defines it, as `idd-all`'s have since #656.
  `skill-abort-defined` reads every skill and every reference. The block of `idd-comment` that prints
  `→ calibrate header` is valid in bash 3.2, and CI runs its suite there. Change `idd-437-abort-defined`.
- **Optional flags reach the scripts as two words in zsh as well (#503).** `${X:+--flag "$X"}` is one word there, so the
  push gate of `/idd-all`, the label filter of `/idd-list` and a check of `/idd-close` got a flag they do not know.

- **`idd-plan` goes on in a repository without a spec directory, and hands its change name over under zsh (#503).**
  `idd-plan` runs before the issue has a branch, so it does not make the directory and does not ask Spectra for the
  open changes, which Spectra cannot list there; it names a new change and `idd-implement` makes the directory on
  the issue's branch. `idd-implement` also passed `--spec-change <name>` as a single word under zsh, so a run that
  came from `idd-plan` ended in a usage error.
- **The contract's Implementation Complete has a checklist (#551).** The format in step 6 of
  `references/spec-wrapper.md` had only the marker and the `**Spec**:` line, so `/idd-close` Step 0 fell back to
  the unticked boxes of the Diagnosis's Strategy and stopped. The format now includes `### Checklist`, copied from
  the archived `tasks.md`, with a line for each Strategy item that no task covers. It is posted before verify, so
  an item that was not done shows there.
- **Trace blocks no longer carry unrelated file names into the specs (#678).** Spectra writes the modified and
  untracked files of the working tree into the `@trace` comment of each requirement it archives; in one private
  repository that put about 75 unrelated paths, private mail among them, into the specs and on the remote.
  `archive-settle` keeps only the files that the issue's commits changed and prints the paths it took out. Only
  commits that are not on the default branch count, so an old commit of a separate code repository with the same
  number is not taken for this issue.
- **A capability that loses its last requirement is removed with the archive (#664).** `spectra archive` left a
  main spec with a Purpose and nothing else, and the contract did not say what to do with it. `archive-settle`
  deletes the file, and its directory when that is empty, names it in `removed`, and the deletion goes into the
  archive commit. When it was the only one, a `.gitkeep` keeps the directory, so that the link check passes.
- **A rename that Spectra does not apply is reported (#617).** With the names in backticks, or `TO:` as an item of
  its own, the change validates and the archive renames nothing. `delta-check` lists such a rename with the form to
  write, and also any operation that `spectra validate` says is declared and not applied; `archive-settle` checks
  that the new name is there and the old one is not. The contract now says that a `MODIFIED` entry for a renamed
  requirement takes the old name under Spectra 3.0.0 and the new one under 3.1.0.
- **The spec close-out notices what `spectra archive` drops (#557).** The archive writes only Purpose and
  Requirements into a main spec; any other `##` section of the delta, such as a fixture shared by the Examples,
  vanished without a message. `spec-change.py delta-check` names such a section while the change is still open, and
  the wrapper moves it and goes on; `spec-change.py archive-settle` compares the main specs with the delta after
  the archive and holds the commit when something is missing. The comparison is of the text, so a `MODIFIED`
  requirement that kept its old text, or a section that kept only its heading, is found as well. A capability that
  has a main spec keeps its old Purpose, which `delta-check` says.
- **A run with `--cwd` checks the change in its own clone (#513).** The Skill tool runs in the session's directory,
  so `spectra-verify` looked for the change there, found none, and the first step of the close-out came to nothing
  without a word. When the run works in another clone, the contract now follows the text of Spectra's skills in
  `$CWD`; a bash block decides which way to go, and a verify that cannot find the change does not count as run.
- **The spec wrapper says what to do when the session has no `spectra-*` skill (#648, #613).** Those skills are
  files that `spectra init --tools claude` writes into a project; a fresh clone that does not track them has the
  command and not the skills, and the contract named skills that could not be called. The wrapper then follows the
  same text from `spectra instructions --skill <propose|apply|verify>` (names without the prefix) and says so in
  Implementation Complete. The preflight checks that the three texts can be printed; when one cannot, it answers
  `install-spectra` with a message that begins `update Spectra:`. A text for `discuss` that cannot be read is no
  stop either: the Strategy of the Diagnosis goes to propose.
- **A repository without a spec directory no longer stops an issue that needs no spec (#544).** The spec preflight
  answered `init-openspec` before anyone asked whether the issue changes behaviour, so a manuscript repository had
  to set up Spectra to have one sentence corrected. The wrapper now asks that question first, for `init-openspec`
  and for `install-spectra`: an issue in one of the four closed cases declares `**Spec**: no behaviour change` and
  goes on, and nothing is made or installed. A linked worktree still stops.
- **The link check no longer blocks an exempt issue in a repository without specs (#660).** `spec-change.py links`
  answered `error` whenever the spec directory held no file, so an issue that declares `**Spec**: no behaviour
  change` there got a Blocking row in every verify round that no change to the work could clear. `links` takes the
  Implementation Complete comment with `--file`; when it declares no change and neither end of the range holds a
  spec, the answer is `ok`. A declared change without specs, and specs that were removed in the range, still block.
- **`spec-change.py links` accepts Spectra's own test markers (#754).** Spectra's `spectra-apply` asks for
  `spectra-scenario: <capability> / <Scenario>`, plus ` / <Example>` for an Example; `links` knew only
  `spec-example:`, so a repository that follows Spectra got a batch of untrue Blocking rows in every verify round.
  Either marker now settles an Example, and a requirement without an Example is settled by a marker for one of its
  Scenarios. A check is reported as lacking only when neither is found. The marker has to name the Scenario that
  the Example stands under.
- **Loops over several issues go round once for each issue in zsh as well (#489).** zsh does not split a plain
  `$variable`, so twelve loops in skills and references ran once with the whole list. A scan now keeps that form out.

- **`process-attachments.sh` finds images the web page wrote until 2023, and host names in any letter case (#831).**
  `https://github.com/OWNER/REPO/assets/N/ID` was read as "no attachments". `check` sorted its two lists in different
  orders, so under some locales it called a file that was just downloaded new.

- **An attachment URL is checked before it is requested with a token (#831).** `process-attachments.sh` takes links
  from the text of an issue, which anyone can write, and fetches them with a token. A path with `.` or `..` in it, also
  percent-encoded, matched the pattern and then led curl to another path of the host. `scripts/lib/attachment_links.py`
  now judges each link by the exact number of path segments of its form; a path with a dot segment or an encoded
  separator is never requested and is recorded in the manifest as `unsafe_filename`. curl is called with `--path-as-is`
  and `--globoff`, and a test with the real curl checks that a redirect to another host does not carry the token.

- **Attachments on another GitHub host (#831).** With `GH_HOST` set to another host, `attach-upload.py` uploaded the
  file there and printed a link to github.com, and `process-attachments.sh` read links on github.com only and called an
  issue with a link on the other host "no attachments". The printed link now names the host the file is on, and the
  reading side takes links on github.com and on the host of the issue (`--repo HOST/OWNER/REPO`, else `GH_HOST`),
  each fetched with the token of its own host. A link that looks like an attachment and cannot be fetched is named on
  stderr. Not tried on a real GitHub Enterprise server.

- **A comment or body that could not be read is no longer overwritten (#833).** The Vagueness audit of `idd-diagnose`
  read the Diagnosis comment, added its block and wrote the whole text back without looking at the exit status of the
  read: after a network error only the audit was left. The block now writes nothing, says so, and exits 1. The same
  pattern was in three places of `idd-issue`: the `--parent` handler, the placeholder of Step 4.6 (it never read the
  body at all), and the `--blocked-by` handler when the child's body did not reach the call. The rule is written down
  once, in `rules/append-vs-modify.md` §3.
- **The blocks that look for Spectra's command work when the shell is zsh (#742).** They called `type -P`, an option
  zsh does not have, so `spectra` read as not installed and `/idd-all` stopped before the Spectra route. bash now
  runs the lookup.
- **`/idd-edit --prepend-note` no longer hides an IDD comment from the checks that read its first line (#365).** The
  note went above everything, so a prepend-noted Implementation Complete, plan, verify report, ledger, closing summary
  or Decision was not found by the script that looks for it; for an Implementation Complete that meant the archive
  check of `idd-close` did not run. The note now goes below the heading or marker such a comment opens with (a closed
  list), without the `---`; other comments get it on top as before. `idd-comment` proposes its errata pointer for
  comments that open with a heading too. Notes already written are still handled only by `idd-close` Step 3.6.

- **`idd-worktree.sh create` initializes submodules (#461).** `git worktree add` leaves submodule directories empty,
  so in a repository whose build needs one the first build in `.claude/worktrees/idd-<N>/` failed with "doesn't
  exist". `create` now fills every submodule that has no content, in a new worktree and in one that is already there,
  and leaves the others alone. When a submodule cannot be fetched it exits 6, prints no path, and takes back the
  worktree and branch it made. Without
  `--force`, `cleanup` leaves a worktree that holds submodules in place, prints one line with the path and the command
  that removes it, and exits 7: the submodules' repositories go with the worktree, and whether a commit in one exists
  anywhere else cannot be told reliably. `idd-close` shows that line and completes as usual. Worktrees without
  submodules are cleaned up as before. The CI gate's half of this came with #655.
- **`idd-implement` Step 2 reads a change's tasks after unparking it, and never posts an empty list (#658).**
  `spectra-propose` ends by parking the change, and a parked change is not in the working tree: Step 2 could not
  read `tasks.md` and rewrote the Implementation Plan comment without its list, until the unpark of Step 3 put it
  back. Step 2 now reads the tasks with the new `spec-change.py tasks --cwd <dir> --change <name>`, which unparks
  the change first when the parked list names it. When the list or the file cannot be read, the unpark fails, or
  the file holds no task, it prints `"status": "stop"` (exit 1) and Step 2 stops without rewriting the plan or
  posting `## Spec tasks`. `references/spec-wrapper.md` step 3 says that a proposed change is parked.

- **Your own Diagnosis counts on a repository you cannot write to (#444).** The latest Diagnosis was chosen among
  comments whose `author_association` is `OWNER`, `MEMBER` or `COLLABORATOR`. With `github_repo` pointing at an
  upstream the operator can only read, the operator's own Diagnosis has the association `NONE`, was dropped, and
  the gate answered `complexity-missing`. A Diagnosis now also counts when its author's login is the login of the
  account running the pipeline (`gh api user`, asked once and only when a Diagnosis comment is by an author who
  cannot write; `scripts/latest-diagnosis.py --operator` names it without the lookup). A lookup that fails leaves
  such comments untrusted. The close stage and rest mode choose by the same rule (`scripts/lib/ghread.py`), so they
  read the comment the route was taken on. Other accounts' comments are treated as before. The readers of the Implementation Plan
  and of Implementation Complete keep their own author filter.

- **A comment headed `## Diagnosis Decisions` is no longer read as the Diagnosis (#458).** Every reader of the
  latest Diagnosis carried its own prefix match (`(?m)^## Diagnosis` or `startswith("## Diagnosis")`), so a later
  comment whose heading only began with those words was read in its place: the gate answered `complexity-missing`
  and the type came back `unknown`. One rule now decides, in `scripts/lib/diagnosis.py`: a line that is
  `## Diagnosis` (at most three leading blanks), followed by nothing but blanks or by one closed note in parentheses
  that ends the line, so `## Diagnosis (Step 4) Decisions` and `## Diagnosis (draft` are not one either. The
  gate blocks of `idd-list`, `idd-all`, `idd-implement` and `idd-plan`, the type reads of `idd-all` and
  `idd-close`, the close stage and `check-diagnosis-readiness.sh` all use it, the skills through the new
  `scripts/latest-diagnosis.py`. A parenthesised note after the heading (`## Diagnosis (re-run after
  clarification)`) still counts, because the close stage has a test on it; the issue asked for the bare heading
  only, and that point is left to the maintainer.
- **`/idd-diagnose` Step 0.5 no longer reads a Clarity Surface row with an unknown Status as resolved (#322).**
  The gate counted rows with two greps, `| surfaced |` and `| deferred |`; a Status the template does not have
  (`open`, seen three times) matched neither, and the diagnosis started with the question unanswered. The reading
  moved to `scripts/clarity-gate.py`: the Status column is found from the table's header, and a row whose Status
  is not one of `surfaced`, `deferred`, `resolved`, `dismissed`, `passed` (exactly as spelled, alone or followed
  by a space and more text), is empty, or is missing counts as unresolved; the refusal lists the five values and
  what each such row says. A table whose header has no Status column is refused too, and a failed read of the
  issue body stops the step and is no longer taken for a body without a block. The block still ends at the next
  heading of level 1 to 3 (the second defect of the issue, already corrected in #343). A table whose rows have no
  leading `|` is read as well, code fences are read as CommonMark defines them (`~~~` too), and a fence that is
  never closed and holds the block makes the gate refuse instead of reporting a body without a block.

- **`check-existing-work.sh` no longer answers `unknown` for every issue once a repository has 100 merged pull
  requests (#471).** The merged list is read newest-created first, and a pull request created before the issue is
  never reported. When the list reaches its limit and the oldest pull request read was created before the issue,
  the cut cannot hide anything for that issue: its verdict is decided on the evidence and `notes` says why. The
  bound is the creation time, not the merge time the issue proposed: a pull request created early and merged late
  sits far down the list. Every other case stays `unknown` with the same reason; the open list keeps its limit.
- **A scan finds every skill write that goes around `gh-egress.sh`; an unattended run does not send a post that
  needs a person (#483).** PR #694 moved the IC_R011 follow-up command behind the wrapper; the other raw writes
  and the unattended case were left. (1) New `scripts/egress-callsites.py` reads the code blocks of every skill,
  reference and rule and lists each write that carries an issue body or a comment without the wrapper:
  `gh issue create`, `gh issue comment`, `gh pr comment`, `gh issue edit` with a body flag, and `gh api` on an
  `/issues` path with a `body=` field, in any form gh takes, or `--input`. Edits without a body (labels, assignees, milestone),
  `gh issue close` and writes to a pull request itself are not counted; a write that stays raw on purpose is
  listed in the script with its reason (one today: the disaster-recovery command of `idd-edit`). The
  `gh-egress-rollout` suite requires the scan to be clean, so a raw write added later fails the suite without a
  new line in the test. What the scan found beyond #427 now goes through the wrapper: the PR-mode master comment
  of `idd-verify` (it was also piped into `tail -1`), the master and pointer comments of
  `references/external-agent-delegation.md`, the audit block `idd-close` appends to its closing comment, the
  Vagueness audit `idd-diagnose` appends to its Diagnosis comment, and the manual retrofit example of
  `idd-issue`. (2) Unattended, a post that needs a person first is not sent: the run records one line and goes
  on, and `idd-all` (Phase 6) and `idd-all-chain` (Phase 4) print the lines before they clean up. The cases are a
  closed list of two (an `enforce`-level review that found text to redact; a reply made of text the user pasted),
  written in `references/unattended-contract.md` § Not sent with the helper calls (`record_not_sent`,
  `list_not_sent` in `scripts/lib/unattended-state.sh`). Cloud-session exits 16 and 17 keep the rules of #778.

- **The plan comment, the clarify write-back, the residue follow-up and the chain's audit block go through
  `gh-egress.sh` (#427).** #226 moved six skills' writes behind the wrapper and its rollout test named those six,
  so four raw `gh issue` writes stayed without turning any test red: `idd-plan` Step 2 (the Implementation Plan
  comment), `idd-clarify` Step 6 (the whole issue body), `idd-close` Step 3.6 (a residue follow-up issue) and
  `idd-all-chain` Step 0.4 (the proceed-anyway audit in the root issue body). They sent their text without the
  attestation, the home-path net, the mention net and, for the two whole-body edits, the empty-body guard;
  `idd-clarify` also piped the write into `tail -1`, so a failure read as success. All four now dispatch through
  `gh-egress.sh … --scrub-attested "$SCRUB_LEVEL"`. When the wrapper refuses or gh fails: `idd-plan` stops before
  Plan Mode; `idd-clarify` aborts with the body unchanged (its failure table says what each exit code means);
  `idd-close` records that item as `Not filed`, not as `Filed`; `idd-all-chain` prints one line, goes on, and
  lists the missing audit in its Phase 4 report. `idd-all-chain` no longer writes when it could not read the
  current body, which it tells by gh's exit status: an issue with a title and no body gets its audit. The Vagueness
  audit of `idd-diagnose` ends with the wrapper's status instead of that of its cleanup (review of PR #829). The four skills list a `privacy_scrub_gate` task in Step 0. Behaviour change: these four writes
  can now be refused (exit 10 to 15) where they were always sent.

- **`gh-egress.sh` looks for another `python3` when the first one has no Markdown parser (#580).** The mention scan
  ran with the first `python3` on `PATH`. When that one had no parser (a project's `.venv/bin` left at the front
  of `PATH`), the wrapper refused, did not say which interpreter it had used, and advised
  `python3 -m pip install`, which installs into that same wrong interpreter. Now a failed scan asks that
  interpreter whether it loads the pinned parser (`lib/mention_scan_text.py --probe`); when it does not, the
  `python3` of each later absolute `PATH` entry is asked in order and the first that loads the parser scans the
  body. An interpreter that loads the parser and whose scan fails is not replaced. When none loads it the refusal
  (exit 12) lists every interpreter tried with what it said, and the install line no longer names the bare
  `python3`. A call whose first scan succeeds starts no extra interpreter. The tests that simulated a missing
  parser by breaking the first `python3` on `PATH` now run with no other `python3` on `PATH`; they still expect
  exit 12.
- **`idd-verify` Step 5b names which comment identifies a round (#767).** In PR mode and for a cluster of issues
  Step 4 posts one master report and several pointer comments, and each of them has an address that ends in
  `#issuecomment-<id>`. Step 5b said only that the report id comes from the address Step 4 printed. It now says
  that the id is the master's, the same for the ledger of every verified issue of the round, and never a
  pointer's: a rerun that took another comment's id would be counted as a second round. The rule that an issue
  with a ledger, or with old comments to import, is rewritten in a round without a follow-up finding got the text
  check it lacked. The other two points of the issue (two examples whose tests used other input, a stale comment
  beside the external-writes collector) were already in line in the merged version of #753.

- **A follow-up title that holds `<!--` no longer hides the rest of the ledger table (#766).** `followup-ledger.py`
  wrote a `<` of a title or a reason into the table as it was. On GitHub a `<!--` in a cell opens an HTML comment,
  so the rows after it and the audit lines were not shown; a reader of the page took those rows for absent. In
  the table and in the audit lines a `<` is now written as the full-width `＜`, the way an `@` already was written
  as `＠`. It is a character and not `&lt;`, which GitHub shows as written inside a code span. The data on the
  first line is unchanged, and `read` returns the title as it was given.

- **Follow-up ledger: the in-scope findings of verify round 4 of PR #770 (#777).** An earlier report applied again
  no longer puts back a title or a reason that a later round replaced through `retitle`: a row records the round
  of its last retitle (`titled`). A key of a report that was matched to a row cannot come back in `new` of the same
  report as a second row (review of PR #829). `read` refuses a ledger in which two rows of one round carry one key. In an
  unmarked `### Follow-up Findings Filed` comment a line indented by four spaces or a tab is an example and its
  `Filed:` is not imported, and a marker shown inside a fenced code block no longer makes the whole comment count
  as a marked one. Step 5b now states two things it left open: an issue that is already a row is refused in `new`
  except for the entry of the same round and key when the report is applied again, and a finding that matches
  both another verified issue's `legacy` and a row without an issue of its own ledger follows `legacy` (nothing is
  filed, the row is not filled across ledgers). Two refusal tests each broke two rules at once and now break one;
  two rules of Step 5b and the `body: null` case got checks of their own.

- **A follow-up finding is recorded in the ledger before its issue is filed (#768).** Step 5b created the issue
  first and wrote the ledger afterwards. A run interrupted between the two (the issue was created but the answer
  was lost, or the number was known but the ledger not yet posted) filed the same finding again on the rerun.
  The order is now: `apply` writes a row with the outcome `pending`, the ledger is posted, the issue is created
  with the row's key on the last line of its body (`<!-- idd:followup-key v1 <N>-F<n> -->`, printed by `apply`
  as `pending[].marker`), and a second `apply` gives the row its number. No issue is created when the ledger was
  not posted. A row left pending is looked up by `followup-ledger.py pending`, which searches the repository under
  its current name, closed issues included, and checks every hit against the body it returned (the search matches
  words, not the line; pull requests, the verified issue itself and issues by accounts without write access do not
  count). Only `one` fills the row. `none`, `many` and `unknown` create nothing and leave the row for a person to
  check: a search that found nothing cannot be told from a write whose result is not known, so it is never read
  as "not filed yet". New decisions keys: `pending` (an existing row without an issue that is about to be filed),
  `not_filed` (the command failed before a request was sent, or a person confirmed that nothing was filed) and
  `keys` (which row each finding of the report matched, stored as `seen` of the round, so that a report applied
  again from the start finds the same rows after a title changed). A failed `apply` or a refused ledger no longer
  falls back to an unmarked comment: before the issues exist nothing is created, after they exist their pending
  rows are already posted. The unmarked comment remains for the one case in which the ledger cannot be read at
  all. Rules: `references/followup-ledger.md`. Not done: keeping two sessions apart that run Step 5b for one
  issue at the same time, and measuring how long GitHub's search takes to show a new issue.

- **The follow-up ledger checks write access itself, not the association of a comment (#771).** `followup-ledger.py`
  took a comment's `author_association` (`OWNER`, `MEMBER`, `COLLABORATOR`) as proof that its author can write to
  the repository. A member of an organisation is `MEMBER` also on a repository the member can only read, so a
  marked comment by such an account became the current ledger. The association is now a first filter, and the
  permission GitHub reports (`ghread.can_write`) decides, asked once for each author in a run and only for the
  author of a marked comment or of an unmarked `### Follow-up Findings Filed` comment. When a permission cannot be
  read, `read` answers `error` with `legacy` `null`, so nothing is filed for that issue in the round; it does not
  treat the comment as absent, which would file every recorded finding again. `read` also prints `writer`, whether
  the session account can write; unless it is `true`, Step 5b files no follow-up issue and posts no ledger for
  that issue (a ledger by that account would not be read back) and says in its output that the findings stay in
  the report, and `apply` refuses with exit 3. The other places that read `author_association` are unchanged.
- **Files that a quoted source brings along are downloaded and kept, by `/idd-issue` and by `/idd-comment`
  (#415).** A note about a Telegram message with a PDF said the file was "only in the Telegram group": `idd-issue`
  Step 1 named a download tool that does not exist (`download_file`) and stated that the MCP server cannot download,
  so the manual fallback was the only path, and `idd-comment` had no attachment step at all. The rule now lives in
  one place, `rules/process-attachments.md`〈外部來源帶來的檔案〉: download with
  `mcp__plugin_che-telegram-mcp_telegram-all__download_message_media` (`chat_id`, `message_id`, `output_dir`; load
  the tool's definition first when it is deferred) into a session temporary directory, fall back to asking the user
  only when the call failed and say why, then hand the files to `scripts/attach-upload.py`. `idd-comment` gains a
  `retain_attachments` task and Step 2.7 for every type: on a private repository the files are uploaded and
  linked; on a public one they are not uploaded unless the user says so, and the comment lists asset name, size and
  SHA-256 with「公開 repo，未上傳」. `idd-issue` keeps its rule (upload wherever the user has write access); whether
  the public-repository default also applies there is not decided. README and `docs/commands.md` name the tool.

- **`/idd-issue` Step 4 no longer touches a release on a repository the user cannot write to, or when there is
  no attachment (#430).** The step ran `gh release view || gh release create` and `gh release upload` against the
  issue's repository whatever it was: with no attachment it still created an empty `attachments` release (and its
  tag); on a read-only upstream it tried to create the release, failed at the upload and ended with exit 1, after
  the issue had been created, with the attachment neither uploaded nor mentioned. The step now calls the new
  `scripts/attach-upload.py`, which decides before it calls `gh`. No file: no call. No write access (the scrub
  level is `enforce`, empty or unknown): no release call; the issue body gains a list of each file's asset name,
  size and SHA-256 through `gh-egress.sh`, one stderr line says why and where the files are locally, and the step
  exits 0 (exit 1 only when that list could not be written). Write access (`warn`, `light`): as before, with the
  ASCII asset names and the rename on a name collision of #286, now tested; the files already there are
  listed first, a list that cannot be read stops the step (exit 1), and nothing is uploaded with `--clobber`. A file
  without `--desc` is named `attachment_<index>`, not after the file on disk, and `--email-attested` hands a confirmed
  address on to `gh-egress.sh` (review of PR #829). The hard rule in Step 1 and the SHALL in
  `idd-issue-multi-finding-source` name this one exception. Not decided here, and unchanged: a repository the user
  can write to but does not own still gets the release. `skills/idd-issue/SKILL.md` is 1.4 KB smaller.

- **`process-attachments.sh` reads its target repository from the repository it runs in (#636).** Without `--repo`
  the script still read another repository's `github_repo` in four cases the earlier part of this fix left open: an
  inner clone with no IDD configuration at all, a directory whose only configuration is the legacy `.md` file, a
  working directory reached through a symbolic link, and an `origin` whose URL was read by its last two path parts
  whatever the host. Inside a git repository the walk now stays between the working directory (its real path) and the
  top of that repository; when no configuration there names `github_repo`, the repository's own `origin` answers.
  One exception keeps what clones under `.claude/worktrees/` rely on: a repository with no IDD configuration file
  takes the configuration above it when that configuration lies in a repository whose `origin` names the same
  repository; a submodule whose superproject's configuration says `"submodules": "off"` keeps the superproject's
  routing, as before, also when that configuration names no `github_repo` (the superproject's own `origin` answers
  then; review of PR #829). A configuration in a directory that is in no git repository no longer answers for a
  repository below it. `origin` is parsed by the parser the REST helpers use: a local path, a URL with more than two path parts, and a
  host other than the one `gh` asks (`GH_HOST`, else `github.com`) do not name the target, and the script exits 2
  naming `--repo`. The walk-up embedded in the skills (`find_idd_config`) is not changed here.

- **A CI gate whose stdout is gone no longer leaves its check running (#541).** The gate printed `PGID=` right after
  it started the check and before the block that stops the check's process group. When the reader of the gate's
  stdout had already gone, the print failed and the check stayed behind with nothing to stop it. The announcement
  is now inside that block: the gate ends with an error and the check's process group is stopped (review of
  PR #810).

- **`idd-plan` pre-approves the tools its steps call (#341, part of it).** Its `allowed-tools` list had Bash
  prefixes only, although its steps call `EnterPlanMode` and `ExitPlanMode` (the reason the skill exists),
  `AskUserQuestion`, `TaskCreate`, `TaskUpdate`, `TaskList`, `Skill` and `Read`; each was a permission prompt, or a
  stall in an unattended run. They are in the list now. `Write` and `Edit` are not: nothing that changes a file is
  pre-approved before the plan is approved. The rest of #341 (narrowing the Bash prefixes of the four gate
  consumers, covering the gate block's source line, one shared list) is not in this change.

- **The CI gate's verdict no longer depends on how the gate was started (#545).** A shell script without job
  control starts a background job (`gate … &`) with SIGINT and SIGQUIT ignored, and an ignored signal is inherited
  through `exec` and `setsid`. The check then ran with both ignored, and a project whose tests send themselves
  Ctrl-C failed whatever the commit held, with nothing in the record to say why. The gate now starts the check (and
  the submodule step) with the default action for SIGINT and SIGQUIT. When either was ignored at the gate's start,
  the record has one line that names them.

- **The CI gate initializes the submodules of the commit it checks (#655).** The gate runs `ci.command` in a new
  detached worktree, which held no submodule content, so a repository whose build needs a submodule got `fail`
  (exit 1) before anything was built, and `/idd-all` opened no pull request for a commit that was fine. When the
  checkout has a `.gitmodules`, the gate now runs `git submodule update --init --recursive` there first (in its own
  process group, without a password prompt, within `ci.timeout_seconds`). When that step fails the gate answers
  `error` (exit 4) and prints the step's `LOG=`: the environment failed, not the commit. A commit without
  `.gitmodules` is checked exactly as before. `idd-worktree.sh create` has the same gap (#461) and is not changed
  here.

- **The CI gate says so when `ci.command` sits in the old config file (#635).** `idd-ci-gate.sh` reads only
  `.claude/.idd/local.json`. A repository whose config was still at `.claude/issue-driven-dev.local.json` got
  `not-configured` (exit 3) with a message that only said to set `ci.command`, although the old file had one. The
  gate still reads one path only and never runs the old file's command. Its message now names the old file and
  prints the command that moves it, `migrate-idd-config.sh --apply <repo>`; when the new file already exists, the
  tool would leave both alone, so the message says to copy the `ci` object by hand. The command's text is not
  printed.

- **The tree lock no longer treats a reused pid as a live holder (#540).** `idd-tree-lock.sh` judged the holder
  alive with `kill -0` alone; once the holder's session had ended and the system gave its pid to an unrelated
  process, `acquire` returned 3 for a lock nobody held, and `idd-implement` escalated into a linked worktree where
  a spec change cannot be written. The lock now also records `pid_start=`, the start time of the recorded pid
  (`ps -o lstart=` with `LC_ALL=C` and `TZ=UTC0`, whitespace collapsed). A live pid whose start time differs from
  the recorded one is stale and is reclaimed, by `acquire` and by `reclaim-stale`. When either side has no start
  time (a lock written before this change, or `ps` failing or printing nothing) the pid alone decides, as before.
  Change `idd-540-tree-lock-pid-reuse`.

- **`git-ignore-block.sh` no longer writes through a symlink, writes a `.gitignore` only inside a work tree, and
  exits 1 when a write fails (#447).** The helper appended its block through a symlinked target, so
  `.git/info/exclude -> ../hooks/pre-commit` or a `.gitignore` linked to a hook put ignore lines into a script git
  runs, and `info -> hooks` produced `hooks/exclude`. A `.gitignore` target was accepted in any directory, with its
  parents created (`/.gitignore` was written at the file system root), and a failed `mkdir`, `touch` or append still
  exited 0. The helper now refuses (exit 2, nothing written) a target that is a symlink, an existing target that is
  not a regular file, an `info/` that is a symlink, a target that starts with `-` or ends with `/`, and a
  `.gitignore` whose directory does not exist or is not inside a git work tree (a directory in a git dir is not);
  it creates `info/` one level when missing and no other directory. It ignores `GIT_DIR`, `GIT_WORK_TREE` and
  `GIT_COMMON_DIR` from the caller, which made a directory with a `HEAD` file pass as a git dir. A write that fails
  exits 1; Stage 4.5, `runtime-ignore.sh` and the correction archive already stop on any non-zero exit. The
  Stage 4.5 warning now says the reason is in the helper's message instead of guessing a corrupted block.
- **Review of PR #809 (#533, #375, #494, #324, #385, #601, #549).** Seven corrections to the idd-close batch above.
  Step 1.55 asks for the merged pull requests with a limit of 1000 (gh cuts the list at 30 before the step's own
  filter, so thirty look-alikes in front hid the real one); a list that fills the limit without a match is reported
  as cut, not as "no merged PR". Its baseline is the commit a successful fetch returned (`FETCH_HEAD`), not
  `origin/<default>`; a failed fetch prints `could not fetch the default branch` and nothing is judged clean.
  Step 1.6 checks every path an item names for added-then-deleted before the three exclusive patterns, so an item
  that mentions tests and names a deleted file gets both warnings. `issue-labels.py type-signals` reads `## Type`
  as a whole word (`## TypeScript compatibility` is another heading) and ends a code fence only at a run as long
  as the one that opened it. Step 4.5 looks the declaring merged pull request up itself when nothing was handed
  to it (`$EW_JSON` does not last into another Bash call), and writes `abandoned` only when that lookup succeeded
  and `git log` searched a history that is not shallow; otherwise it writes nothing and says why.
  `marketplace-members.py` treats `"plugins": null` as not judged.

- **The table of `idd-close --retroactive` has a row for every step (#521).** Five steps had none (1.55, 3.5, 3.6,
  6.3, 6.8), and the sentence above the table could be read as "a step that is not listed runs as usual" or as
  "only the listed steps run". The table is now closed and says so. Step 1.55 (merge-completeness) is skipped with
  the other gates; Step 3.5 (follow-up keywords in the draft) and Step 3.6 (residue of the Diagnosis) run; Step 6.3
  (doc-sync) is skipped for the reason Step 6.5 already gave (the merge that closed the issue shipped long ago, and
  the mode makes no commit); Step 6.8 (tree lock release) runs. Rows were also added for Steps 0.5, 1, 1.4, 5 and 7,
  written as the mode already worked. A new suite, `close-retroactive-table`, fails when a `### Step` heading of the
  skill has no row.

- **`idd-close` Step 3.6 steps over a prepend-note whose continuation line begins with an issue reference (#365).**
  When the reason of a `/idd-edit --prepend-note` errata ran onto a second, unquoted line that began with `#365 …`,
  the search for the note's `---` separator took that line for a heading and stopped; the Diagnosis under the note
  was not selected and the residue acknowledgement was skipped. In that search a heading is now one to six `#` not
  followed by a digit or a seventh `#`. Left open on #365: the other detectors that read a comment's first line
  (`spec-change.py ic`, `followup-ledger.py`, the Verify reading of `close-stage.py`,
  `check-closed-without-summary.sh`, Step 0's checklist source) still do not see a comment after a prepend-note.

- **`idd-close` Step 3.6 no longer calls `manifest-append.sh` with values the script rejects (#539).** After filing
  a follow-up issue for a Diagnosis's residue, the step called the chain's manifest helper with spawned-by
  `idd-close` and spawn-kind `residue-followup`. Neither is in the script's lists, so it exited 2 before reading
  the manifest, and `2>/dev/null || true` hid the message behind a comment that called it a silent skip. The call
  is removed: a residue follow-up is filed when an issue is closed, and a chain stops at verified without closing,
  so no chain run is left to read the entry. `references/spawn-manifest.md` now says that the two lists are
  closed, that `idd-close` does not write the manifest, and that a caller must not hide exit code 2 ("no manifest"
  is already exit 0). A new suite, `manifest-append-callers`, checks the script's two lists and every literal call
  in the skills.

- **`idd-close` Step 4.5 no longer records an issue closed on the direct-commit path as `abandoned` (#601).** The
  routing outcome was `abandoned` whenever the step had no pull request number, and no step of `idd-close` assigned
  one, so every close that followed the skill as written took that branch (the suite passed the number in through
  the environment). The outcome is now a closed table of six rows. With a pull request: `MERGED` → `merged`, `OPEN`
  or `CLOSED` → `abandoned`, unreadable → nothing is written (unchanged). Without one: a commit on the default
  branch of `origin` names the issue → `merged`; none does → `abandoned` (closed without a change); the default
  branch cannot be read → nothing is written, with one line that says why. The pull request is the caller's number
  or, without one, the merged pull request that declares the issue as Step 1.5's lookup reported it (evidence `E3`);
  a pull request that only mentions the issue does not count. `references/agent-routing.md` shows the same rows and
  its `gh pr view` now has `--repo`. The suite's stand-in `gh` refuses a `-q` expression that does not select the
  field asked for and a call without `--repo` (both left by the review of PR #685).

- **`idd-close` asks the repository it fetches for the default branch's name (#494).** Step 1.55 and Step 1.57 fetch
  the default branch from `origin` but took its name from `gh repo view` of the issue's repository. With `--repo`, a
  configuration that points elsewhere, a separate code repository or a fork, those are two repositories. A new
  helper, `scripts/origin-repo.py`, compares `origin` with the issue's repository and prints `same`,
  `other <host/owner/repo>` or `unknown` (it never prints the URL, which can hold a credential). Only for `other` is
  the name read from `origin` itself (`origin-repo.py default-branch`), and the step prints one line that says which
  repository `origin` is; `same` and `unknown` (a local path, no origin) keep `gh repo view`. A different `origin`
  does not stop the close: an issue tracker apart from the code is a supported setup. Step 1.55 now prints
  `could not read the default branch … close continues` when the name cannot be read, where it used to fetch with
  an empty name; Step 1.57 reports `error` and stops, as before. Pull requests are still looked up in the issue's
  repository.

- **`idd-close` Step 1.55 checks every merged pull request that mentions the issue, not the first one (#533).** With
  several candidates the step took the first and left the others unchecked. The first is often another issue's pull
  request that only mentions this one (the pull request that opened a follow-up issue always does), so the check
  reported "clean" about another branch while the issue's own pull request was not looked at. Each candidate's head
  now goes to `check-merge-completeness.sh`; with more than one, a line gives their number and names them, and each
  warning or could-not-verify note says which pull request it is about. No candidate is picked by its branch name
  or a `Refs #N` line: a wrong pick would skip the check, checking all cannot. A head that is not a commit id is not
  handed to git; the lookup then counts as failed.

- **`idd-close` Step 1.55 runs: the merge-completeness check finds the merged pull request (#375).** The step's jq
  filter had a doubled backslash before the issue number (`#\\($n)`), so jq stopped with a regex error, the lookup
  came back empty, and the step printed "no merged PR / feature branch … direct-commit path" for an issue that had a
  merged pull request. Since 2026-08-15 the check ran only when someone corrected the line by hand. The filter now
  has the form `references/pr-issue-matching.md` gives, and the block reads the issue's creation time itself (it was
  set only in a comment). The lookup has three results: found, none, and failed. When it failed (`gh` exits with an
  error, the creation time cannot be read, or the answer is not JSON) the step prints
  `could not look up the merged pull requests for #N … close continues` and never the "no merged PR" line. The block
  is marked in the skill and a new suite, `close-merge-lookup`, runs it as written under bash and zsh against a
  stand-in `gh` and a real origin and clone. What changes for a close: the check now runs on every issue with a
  merged pull request, so its warning (commits that did not land) appears where it was silently skipped before, and
  an orchestrated close stops on it as designed.

- **`idd-close` Step 6.5 recognises a plugin that a marketplace lists by an object source, and no longer writes
  `not a distribution repo` about an entry it did not judge (#549).** The marketplace check kept only entries whose
  `source` is a string, so a plugin listed by `git-subdir`, `github` or `url` was dropped before it was looked at:
  no sync was offered, the remote CI check before a release did not run, and the closing comment's audit read
  `not a distribution repo`. The check is now one script, `scripts/marketplace-members.py`, called by the skill,
  the reference and `scripts/lib/resolve-plugin-candidates.sh` (the same jq filter had been written out in four
  places, and no suite ran it). An object entry is a member when its repository is the one `origin` names; the
  plugin name is the entry's `name`. The source forms that are judged are a closed list (a path string, `github`,
  `url`, `git-subdir`). Any other entry, a repository or an origin that cannot be read, and a `marketplace.json`
  that is not valid JSON are "not judged": the audit then reads `not determined: …` and names each entry with
  the reason, also when a sync is offered for another reason. Still not found: a marketplace that is not in a
  directory above the repository, which is the usual place for one that lists a plugin by `github` or
  `git-subdir`; the check does not read Claude Code's list of registered marketplaces.

- **`/idd-close` Step 1.6 warns when a checked item names a file the issue added and then deleted (#324).** The
  semantic check asked whether a path was touched by a commit of the issue; an add and a delete both count as
  touched, so an item that was true when it was written passed after a later commit of the same issue removed the
  file. A new helper, `scripts/close-final-state.py --grep <pattern>`, lists the files whose oldest change in the
  issue's commits is an add and whose newest is a delete, with the deleting commit and, for a rename, the new path.
  Pattern 3 warns for a path in that list, before the pure-doc exemption (which now exempts only the "not in the
  issue's commits" warning, and is written in the pseudo-code as well as in the table); Pattern 1 warns when every
  test file of the issue is in the list. A file the issue only deleted, or added again after deleting it, is not
  listed, so an item whose deliverable is a removal gets no warning. A query that fails, or that is not run because the issue
  number is not a plain number, is a warning of its own, not "nothing was deleted". Choice (c) of the warning now says how to bring the checklist up to date: post a new
  `## Implementation Complete` with the item marked `- [-]` and the reason. An orchestrated close stops on this
  warning as on every Step 1.6 warning. Step 1.6 also assigns `N` from `$NUMBER` now; it was read without being
  assigned.

- **`/idd-close` reads the issue type from the trusted Diagnosis, and `/idd-diagnose` reads labels and the body
  with one table (#385).** `idd-close` branched on `type=meeting` in four places and never said where the type
  came from; the only issue read it prescribed was the body, which the issue author can edit. After a maintainer
  diagnosed an issue as `bug`, the author could change the body to `## Type` / `meeting`, and a later close could
  take the meeting branch: no generic checklist gate, no `/idd-verify` pass, PR and merge-completeness gates
  treated as not applicable. It now reads the type once for each issue, before Step 0, from the `### Type` of the
  latest Diagnosis written by OWNER / MEMBER / COLLABORATOR (`idd_diagnosis_type`, the value `idd-plan`,
  `idd-implement`, `idd-list` and `idd-all` already use) and prints `close type #N: TYPE=…`. Only `TYPE=meeting`
  takes the meeting branch. A label or body that says meeting while the Diagnosis does not is reported in one line
  and the close goes on with the generic gate; when the comments cannot be read, the close stops. **Changed
  behaviour**: a meeting issue that was never diagnosed (a hand-written Meeting Plan only) no longer takes the
  meeting branch; the line says that a Diagnosis recording meeting is what is missing. In `idd-diagnose` Step 1 the
  label / body rule had three undefined inputs. `scripts/issue-labels.py type-signals --repo R --issue N` now prints
  them as one line (`LABEL`, `BODY`, `RESOLVED`, from closed sets), using the type → label table of `resolve` read
  the other way: `enhancement` is `feature` and `documentation` is `docs`, as a label and as a body value; a value
  outside the table is no signal; no alias gives `meeting`; `bug` with `enhancement` is two type labels. Step 1
  writes `### Type` by the printed `RESOLVED`, and the first word under `### Type` is one of the five types (a
  Diagnosis that recorded `enhancement` was read as `unknown` by the gate). The body-meeting trust check of #383
  is unchanged.

- **`/idd-edit --correct` refuses a replacement whose inline formatting tags do not pair (#441).** An inline
  formatting element left open is opened again in every block after it: the maintainer measured with GitHub's
  Markdown API that `foo <s>bar` puts the headings and lists below it inside `<s>`. `compose-correction` now exits 6
  (prepare records `REASON=unclosed-block`) when the replacement holds more opening than closing tags of a name, or a
  closing tag where none of that name is open. The names are a closed list of fourteen: `s`, `strike`, `b`, `i`,
  `u`, `em`, `strong`, `code`, `tt`, `small`, `big`, `font`, `nobr`, `a`. The scan is the one #409 added (the parser's
  HTML tokens, so `<br>` is not `<b>` and a tag in code is text); the message lists the names that do not pair. Only
  the replacement is read, for `--section` and for `--scope whole-comment`. Inline HTML in a table cell is read
  like any other; a cell whose parser token carries no line number is no longer skipped, and counts at the line of
  its row (review of PR #799; with the pinned parser cells do carry one).

- **`/idd-edit --correct` refuses a replacement that changes what a `<details>` element folds (#409).** A
  `<details>` left open does not change how the lines after it parse, so the parse-based checks accepted it; rendered,
  it folds everything below, `## Current Status` included, into a collapsed region. For `--section`,
  `compose-correction` now compares the number of open `<details>` elements at every line after the replaced section
  and at the end of the body, before and after, and exits 6 when they differ (prepare records
  `REASON=unclosed-block`). `check-correction` counts an `Original text` quotation that starts inside an open
  `<details>` as hidden, so a closed pair wrapped around an unchanged quotation is refused too; a quotation the
  original already kept folded may stay folded. The tags are read from the parser's HTML tokens only: a tag in a
  code span, a code block or an HTML comment is text. A whole-comment correction is not checked for an open
  `<details>`, since nothing follows it. The issue had no separate decision; this is option (a) of its Diagnosis
  (a local depth invariant, no call to GitHub's render API).

- **`/idd-edit` has a regression test for text with backslash sequences (#330).** The two lines the issue named
  (`echo "$VAR" > file` in `skills/idd-edit/SKILL.md`, which under zsh turned `\nu` into a line feed, `\tau` into a
  tab, `\equiv` into ESC and dropped everything after `\cdot`) were removed with #351; the steps hand the text to
  the Python helper as an argument or a file. `edit-run` now runs the skill's own blocks under zsh and bash with a
  text that holds `\nu`, `\tau`, `\equiv`, `\cdot` and a doubled backslash, given once with `--body` and once with
  `--body-file`, for `--append`, `--correct`, `--replace --section` and `--replace --scope whole-comment`, and
  compares the bytes that reach the stored body with the input. A control row sends the same text through zsh's
  `echo` and expects the comparison to report a difference. No production file changed.

- **The `edit-run` suite passes under macOS's default temporary directory (#794).** With `TMPDIR` in
  `/var/folders/…` the suite had 172 failing checks, and `correct-flow` (70), `correction-archive` (94) and
  `in-place-correction` (2) failed for the same reason. The cause was the suites, not the helper: since #452 their
  work directory sat under the caller's `TMPDIR`, while the helper they run has a `TMPDIR` of its own (under
  `/var/tmp`, or a directory inside the sandbox). Every body file was then under `/private/var` and outside the
  helper's temporary directory, and `--body-file` refuses such a path. The sandbox root of these four suites is
  under `/tmp` again, as their work directory was before #452. The helper itself reads a body file placed in the
  temporary directory of its own process, also on macOS.

- **A search uses the repository's current name (#683).** After a repository is renamed or transferred, its old
  name keeps working for `gh issue view`, `gh issue create`, `gh issue list` and `gh api repos/<old>/…`, so nothing
  shows that the configured name is stale. A search does not follow the redirect: `gh issue list --search` and
  `gh pr list --search` under the old name answer zero results with no error, and `gh search issues` fails. A
  duplicate check then found nothing and a second issue was filed. The new `scripts/repo-current.py` reads the
  current name over REST and prints the name to use: unchanged, or the new name with one `ℹ` line, or, when it cannot
  read it, the name in hand with one `⚠` line. Every step that searches by repository name runs it first:
  `idd-issue` multi-finding Step 2a, `idd-find`, `idd-list`, `idd-reorganize`, `idd-close` Step 1.55, `idd-report`
  and the references `pr-flow.md`, `pr-issue-matching.md`, `discussions-intake.md` and `ic-r011-checkpoint.md`. The
  list is in `references/config-protocol.md`, and the `repo-current-name` suite fails when a file searches without
  being on it. The config file is not rewritten. The searches that hold the name inside their query are wired as
  well: Step 6 of `idd-report` (is the report already a Discussion) and the Discussion reader's `search` in `idd-ask`
  and `discussion-capture.md`. Not covered, and still affected: the pull-request search of `idd-verify`'s input
  auto-detect, whose command names no repository, so gh takes the name from the git remote.
- **`idd-issue` makes the baseline tag in the repository of the issue (#645).** Step 3.6 ran `git tag` and `git push`
  in the current directory. With `--target <owner/repo>`, or a group whose primary is another repository, the tag
  landed in the current clone under the number of an issue that clone does not have, its own issue of that number
  later found the tag and skipped its baseline, and the repository of the issue got no tag. The new
  `scripts/baseline-tag.py place` answers `cwd` only when the directory is a clone whose `origin` names the
  repository of the issue; then the git path runs as before. In every other case (another repository, no clone, no
  `origin`, another host) nothing is tagged or pushed locally and the local tags are not read:
  `baseline-tag.py remote` creates the tag over REST on the commit the repository's default branch points to. A tag
  that is already there is skipped. A failure is a `⚠ auto_tag baseline:` line, the run goes on, and the Step 5 report
  says that no baseline tag was made. When the script gives no answer, no tag is made anywhere. Step 3.G now sets
  `GITHUB_REPO` to the primary's repository, so Steps 3.5, 3.6 and 4 address the primary issue.
- **`idd-issue` checks every label against the repository before it creates the issue (#439).** Step 3.A and both
  creates of Step 3.G passed the issue type as `--label`. GitHub's default labels have no `feature`, `refactor`,
  `docs` or `meeting`, and a label that does not exist makes the whole create fail, so on a default repository four of
  the five types created nothing. The new `scripts/issue-labels.py resolve` answers which labels exist, by an exact
  REST lookup of each name. A type maps to a closed list of names tried in order: `feature` to `feature` then
  `enhancement`, `docs` to `docs` then `documentation`, the other three to their own name. When none exists, the
  issue is created without a type label and stderr names the one that is missing; nobody is asked and no label is
  created. A lookup that fails is reported as a failed lookup, not as a missing label. In group mode each repository
  is asked on its own. `label_exists()` of Step 3.5 now calls the same script (`exists`), and the comment there that
  called `bug/feature/refactor/docs` repository defaults is corrected. The `epic` label of `--bundle-mode` keeps its
  own probe.
- **`idd-issue --bundle-mode` runs under macOS's bash 3.2 with `set -u` (#785).** The handler expanded two arrays that
  can be empty, the `epic` label arguments (the repository has no such label) and the extra flags of a child (the
  first child, and every child of an unordered bundle), as `"${a[@]}"`. Bash before 4.4 reports that as an unbound
  variable and stops. Both are now `${a[@]+"${a[@]}"}`. The `bundle-epic-create` suite cuts steps 1 and 2 out of the
  skill and runs them under `set -u` with the bash on PATH, `/bin/bash` 3.2 and zsh; the CI job for bash 3.2 runs
  that suite too.
- **Review of PR #793 (#757, #756, #784).** Test code only. The take-over scenario of close-stage fails, instead of
  going on or hanging, when `init` does not reach its pause, when the lock is not free 300 s after `init` is let go,
  or when `init` does not end. The sleep gate loads the watcher of spawn-audit without `runpy`, which rewrote
  `sys.argv[0]` and left the gated `init` unwatched; the scenario now checks that it was watched. `spawn_bad`
  reports a grep that fails (exit 2) on the watcher's log. The `$<digit>` scan of skill-positional-params tells a
  directory it cannot enter from one with no hit. The grep helpers take grep's status in a conditional, so a no-match
  and a failed search reach the assertion under `set -e` with `inherit_errexit`. The `ps` control of
  run-all-tests-self looks again, for up to 10 s, until the child has become `sleep`.
- **The CI job that runs every suite has 40 minutes, not 30 (#529).** A run that hangs in `edit-run` is ended by the
  aggregator at 480 s; with the slowest job at 1280 s, that left 40 s before the job's limit cancelled the job
  without the aggregator's summary. Now about 640 s are left. The comment in `edit-run/test.sh` gives the new numbers.
- **`spec-change` gets its own limit in `run-all-tests.sh` (#758).** On a busy Mac the full run cut it off at the
  default 180 s with every check passing (it took 231 s alone at a load of 110 to 200, and 129 s at a load near 90 on
  2026-12-18). Its `timeout` file now gives it 420 s. `rest-queue` keeps its 720 s: since #593 it takes 261 s at a
  load near 80 (it was 1482 s before). git-fixture-isolation now counts a suite as long only from a limit of 480 s, so
  spec-change still runs whole under its hostile caller.
- **The watcher of the processes the helpers start, in the test suites (#756).** Test code only.
  - The checks of its log (`spawn_audit_check` in close-stage, `spawn_bad` in rest-queue) took a log they could not
    read (a folder, a failed `cat`, grep's exit 2) for a log without BAD lines. They now report it.
  - A line the watcher writes only in part (a full disk) now fails the start, as a line it cannot write at all does.
  - The `GIT_CONFIG` it sets is a file in a folder that is never made, next to its log in the suite's temporary
    folder, instead of the fixed `/nonexistent/idd-spawn-audit-canary`.
  - The self-test of a caller without `GIT_CONFIG` checks that the script's process ran (its exit code).
  - The two checks that a branch's config section is gone, header included, compare the whole config file with the
    one expected; a pattern for the header missed one spelt with escapes (`[branch "idd\/7-x"]`).
  - The rest-queue-sweep suite reads the watcher's log at its end, as the rest-queue suite does.
  - The CHANGELOG entry of #667 lists the same four things the watcher does not see as its header and the spec.
- **The spec-change suite and a watchdog's TERM (#559, items 2, 3 and half of 8).** The suite trapped TERM to stop
  itself when a fixture step failed in a subshell. On a machine without a `timeout` program, the TERM that
  `run-all-tests.sh` sends at the limit then waited for the child in the foreground, and the suite was listed as
  `FAIL(rc=1)` instead of `TIMEOUT`. A failed step now stops the suite with USR1, TERM keeps its default, and the
  signal is sent whatever `BASH_SUBSHELL` says (bash 3.2 does not count a process substitution there). Row 49 now
  checks, as rows 52 and 54 do, that its search fails. Test code only.
- **Test suites under the bash 3.2 of macOS (#785, #532).** `rest-queue` did not parse (backquotes in a here-document
  inside `$(...)`), `actionability-gate` stopped at a `case` in such a here-document, and `spec-wrapper-contract`
  expanded an empty array under `set -u`, which bash before 4.4 takes for an unset variable; so did the rest scenarios
  of `close-stage`, and one check of `gate-live-path` had an `{a, b}` that bash 3.2 brace-expands inside `"$(…)"`.
  One scenario of `close-stage` did not parse: bash 3.2 read the quote in a comment of a here-document inside `$(...)`
  as the start of a string.
  A new CI job on a macOS
  runner runs these suites with `/bin/bash` (3.2) first on PATH, so that every nested `bash` is 3.2 too, and stops
  when the `bash` there is not 3.2. Test code and CI only. The epic block of `idd-issue` (an empty array under
  `set -u`) is in a skill and is not changed here.
- **The close-stage suite no longer orders its `rest-*` scenarios by fixed sleeps (#757, #756 item 8).** On a busy
  machine these scenarios failed although nothing was wrong (a different one each run): the take-over, the stop and
  the lock that had to come "while the close stage ran" came after a fixed number of seconds, and Python can take
  longer than that to start. They now come inside the first `gh pr checks` of `run` (the CI wait), where the stand-in
  gh runs `on-checks.sh` and answers only when it has ended; a process that holds the lock of the rest run says when
  it has it and holds it until the scenario lets it go; and the take-over scenario stops `init` inside its lock
  (`close-stage/sleep-gate/sitecustomize.py` turns the pause `IDD_REST_SLEEP_LOCKED` asks for into a wait for the
  test) instead of measuring how long the other command waited. With every start of `close-stage.py` held back by
  5 seconds the old scenarios had 14 failing checks; the new ones pass. Test code only.
- **Checks that passed without having looked (#784).** Test code only; no script a skill runs changed.
  - `assert-helpers.sh`: `refute_grep`, `refute_grep_re` and `refute_output_grep` passed when the search could not run:
    a here-string bash could not create gives status 1 like "no match", and grep's read error (status 2) was read the
    same way. Every grep helper now decides on the count `grep -c` prints; a search that printed no count fails.
  - `run-all-tests-self`: the check that no `sleep` is left counted 0 when `ps` failed. It now says `ps failed`, and
    a running `sleep` is counted as 1 first.
  - `ic-r011-unattended-wording`: the scan let any sentence with the word "bypass" through, and read a file it could
    not read as one without the sentence. It now needs `AI_LOW_BAR_ISSUE_FILING=false` in the sentence (one warning
    sentence of `idd-diagnose` is listed word for word), and a read error fails the scan. `skill-positional-params`:
    the same for its scan of `$<digit>`.
  - `process-attachments-cwd`: two checks passed on exit 0 alone, which is also the exit of "no manifest, skipped".
    They now check that the files were found.
  - `git-fixture-isolation`: the check that a suite ran to its end accepted any summary at the end. It now wants the
    suite's own (the label of its `print_summary`, the name of a parallel runner), and every fixture suite has a label
    no other one has (`idd-tree-lock`, `merge-completeness` and `process-attachments` used the generic `Summary`).
- **`gh-egress.sh`, found in the review of #416.** Several of these were there before #416.
  - A login directly after a CJK letter (`請@name`) passed the mention gate in a UTF-8 locale. The gate now gives the same
    answer in every locale.
  - A body file is read once, into a private copy that is scanned and sent. Before, it was read again by its path: a file
    rewritten in between was sent unscanned, and `/dev/stdin` sent an empty body. Devices, FIFOs and directories are
    refused for every verb.
  - Python started by the wrapper no longer imports a `json.py` or `pathlib.py` of the working directory.
  - The host of `HOST/OWNER/REPO`, of a URL, of `GH_REPO` or of the git remote is named to `gh`; a clone of a GitHub
    Enterprise repository wrote to `gh`'s default host. Without a repository to be found the write is refused.
  - Every write is preceded by one read that settles the repository's present name: GitHub redirects a write for a
    renamed repository, and the write is lost. When that read fails, nothing is written. `edit` refuses a pull request.
  - A remote behind an ssh alias (`git@work:o/r`) is resolved, also in a partial clone. When the remote `gh` would take
    cannot be told, the call is refused instead of going to another remote.
  - `--label` and `--assignee` are read as CSV, as `gh` does: `'"a,b",c'` is two labels.
  - `edit-comment` refuses unknown flags and extra arguments instead of ignoring them.
  - A body of zero-width characters counts as empty; success without a URL and a killed `gh` are failures; removing a label
    fails when the issue, and not the label, is what GitHub does not find.
- **`idd-issue --parent` works again (#774).** It asked `gh issue view` for a field that does not exist. The commands that
  `idd-issue` shows for creating, commenting and editing name the repository.
- **A pull request number given to `/idd-all` is refused at Step 0.4 (#416)**: REST answers `issues/N` for pull requests too.
- **The gates of `gh-egress.sh` read the arguments as they are sent (#416).** A value that looks like a flag
  (`-b "--title=…"`), `-b=X`, and a flag whose value was taken for another flag (`--remove-label -b --body-file=F`)
  made the gates scan something other than what `gh` sent. Two bodies in one call passed the empty-body guard while
  only the last was sent; a call now takes one. A body file whose name starts with `-` was scanned as empty text. An
  issue URL whose owner or repository has `#`, `?` or `..` is refused, and so is such a `--repo` of `edit-comment`.
- **`/idd-all` stops when GitHub does not answer or its shell state was lost (#416)**, instead of going on: an
  unreadable issue title no longer becomes part of a branch name, Step 0.6 no longer degrades onto the feature branch
  when the default branch cannot be read, and Phase 5 without `PATH_AXIS` says that nothing was pushed instead of ending
  with 0.
- **The temporary repositories of the test suites no longer take in the caller's git state (#452).** Run from a git
  hook, `rebase --exec` or an alias in a linked worktree, a suite could inherit `GIT_DIR` or `GIT_INDEX_FILE` and
  write its fixtures into the caller's own repository; a global ignore file, hook or signing setting could change a
  result. All 30 suites that build a repository now use `scripts/lib/git-fixture-helpers.sh`: it clears every
  inherited `GIT_*` variable, gives git a private global config, template and ignore and attributes files, stops
  discovery above the suite's temporary root, and ends the suite when a directory or a repository cannot be made. It
  replaces the isolation some suites did in part by themselves. The new git-fixture-isolation suite runs every one of
  them with a failing `mktemp`, with a failing `git init`, and, except the five long suites (a `SKIP` line names
  them), from end to end under a hostile disposable caller; it fails a new suite that calls `git init` without the
  helper. Only tests change.

- **`docs/idd-online/SKILL.md`: `/idd-all` for a cloud session that cannot load the plugin (#752).** One file to save
  as your own skill; the plugin does not load it. It runs `/idd-all #N --pr --review` with REST calls only. The
  Diagnosis, the reports, the push and the pull request no longer wait for a yes: they are done and then reported with
  how to undo each. The texts are shown first when one of seven listed conditions holds (a privacy doubt, text by
  someone without write access, a change to `.github/`, and so on). New issues, merging and closing stay with the
  user. The new suite idd-online-doc runs its privacy line, its pull request
  query and its branch name, and compares what it copies from `idd-all`.

- **`idd-issue` no longer tags `idd--baseline` when the issue was not created (#412).** Step 3.A captures the URL
  from `gh-egress.sh`, checks that it ends in an issue number and stops otherwise (every failure — gh's error, a
  missing label, a gate refusal — leaves stdout empty); it also sets `NEW_ISSUE_NUMBER`, which Step 4.6 reads, and
  prints its own messages on stderr, since bundle mode captures the block's stdout. The `--from-discussion` path
  (#372) now builds its body in a block of its own and goes through the same create block, so the same check
  applies there. When gh-egress prints an issue URL but still exits non-zero, Step 3.A says the issue may exist
  instead of "not created", so it is not retried into a duplicate. Step 3.6 tags only a numeric `$NUMBER` and prints
  a graceful-skip reason otherwise; the tag is still taken at the remote default branch (#628). The new
  baseline-tag-guard suite runs both blocks out of SKILL.md against stubs.

- **`idd-issue`'s `label_exists()` finds labels that exist (#411).** It GETs `repos/$GITHUB_REPO/labels/<name>`
  instead of `gh label list --search … | grep -qx`, which missed labels outside the 30 best matches, treated the
  name as a regex and is GraphQL (blocked in cloud sessions). A failed lookup is reported as such (exit 2), not as
  a missing label, and Step 3.5 (b) uses `$GITHUB_REPO` instead of the bare repo name; the read-back after
  `gh label create` stops with `exit 1` instead of `return 1` outside a function. Names match ignoring case, as
  GitHub and `gh issue edit --add-label` do; a name that is or contains a `.`/`..` or empty path part is reported
  missing without a request. The new label-exists suite runs the function out of SKILL.md against a stub `gh`.

- **`idd-update` no longer writes a setext heading above Current Status (#413).** Step 5 joins the new block with
  exactly one blank line after stripping the body's trailing newlines, in both branches. A body an older Branch B
  left as `last line\n---` keeps that line as it is, since it cannot be told from a heading a person wrote. That blank line is the one stated exception to "never
  change content outside the managed zone". The splice reads the body itself (REST), joins it and sends it through
  `gh-egress.sh edit` in one Bash call, and stops when the read, `NUMBER`, `GITHUB_REPO` or the new block is
  missing, so a body lost between Bash calls can no longer overwrite the issue with the status alone. The
  body is read with the CommonMark parser the plugin pins (markdown-it-py, `scripts/lib/current_status_splice.py`):
  a heading in a code block, an HTML block or an HTML comment is not the anchor. When the body ends inside a code
  block or a comment that is not closed, when the part kept has HTML other than a comment whole on one line (GitHub's rendering of
  `<details>` does not end where CommonMark's block does), when it has two `## Current Status`
  headings or a `#`/`##` heading after that one, or when it has a carriage return outside CRLF, nothing is
  written and the reason is printed: the body is left for a person, never cut. The new idd-update-splice suite runs the block out of SKILL.md and parses the result
  with the same parser.
- **Conversation context is not a spectra bridge signal (#525).** The detection table of `rules/spectra-bridge.md`
  had a fourth row, "Conversation context", although nothing in `/idd-comment` reads the conversation: Step 0.7
  checks three signals, and the skill does not ask the model to judge. The row is removed, and the rule now says
  that a call made in the middle of a spectra-discuss session passes `--resume-spectra="<topic>"`, which the user
  gives; the model running the skill does not add it from the conversation, and the maintainer chose not to add an
  automatic path. `idd-comment` says the same below the Step 0.7 block. Its rule that a spectra context must not be
  ignored silently now refers to the result of Step 0.7, says that it is not inferred from the conversation, and
  states the exception of `rules/spectra-bridge.md`: with an empty topic no resume prompt is printed, only the line
  about running again with `--resume-spectra`. The `spectra-bridge-detection` capability states all of this and no
  longer has a line without an executable check. The spectra-bridge-detect suite gains these checks: when both
  bridge files exist only the one at the new path counts; Step 7 is headed as applying only when the bridge is on;
  and the three sentences that list the signals (the `detect_spectra_context` task description of `idd-comment`
  and the "Step 0.7 Detect" sentence of the plugin's CLAUDE.md and README) are pinned verbatim. A changed sentence
  fails the suite with a message that a person must review it and update the pin. Three rounds of review each found
  a new wording that a text judgment of those sentences read wrongly, so the maintainer chose the pin over a
  wording rule. The detection block itself is unchanged.

- **`GIT_CONFIG` in the environment no longer moves the git config writes of `rest-queue.py` and `close-stage.py`
  (#667).** A run over all open issues does not start with it set (#674, below). `git config` takes
  `GIT_CONFIG` for the file it reads and writes, and the helpers passed the caller's environment on. With it set,
  `rest-queue.py next` wrote the origin URL and fetch refspec of its existing-work repository into that file (the
  starting repository's config when it named that), and could then hand nothing out when that repository had no
  origin of its own yet; the clone of an issue did not get the `user.name` and `user.email` of the starting
  repository; and the clean-up of `close-stage.py delete-branch` removed the section of the run's branch from that
  file, when the file had one, and left the clone's. No process `rest-queue.py` or `close-stage.py` starts gets
  `GIT_CONFIG` now. The rest-queue and close-stage test suites watch every process the two helpers start while
  they run (an audit hook, `scripts/tests/spawn-audit/sitecustomize.py`) and fail when one is given no environment
  of its own or one that has `GIT_CONFIG`. It does not cover a path of the helpers that no scenario of the two
  suites runs, the code of a helper that a test runs under another script name or imports into a process of its own,
  an environment that `start` copied before its first process (#674), or a process started without an audit event
  (`ctypes` calling the C library; the spawn and forkserver ways of `multiprocessing`); the watcher's header and the
  spec list the same four (#756).

- **`/idd-all` without an issue does not begin a run while `GIT_CONFIG` is set (#674).** `git config` reads and writes
  the file it names instead of the repository's own, and the steps of an issue's pipeline run git in the session's
  environment. `rest-queue.py start` now exits 3 and names the variable, as it does for `GIT_DIR` and the other
  variables that name a repository location (every one that is set is named in one answer); unset it and start again.
  This change does not reach `/idd-all #N`, which does not go through `start`: there the `git config` commands of the
  session still read and write the file `GIT_CONFIG` names.

- **A rest run no longer pushes an issue it has finished with, and no longer takes a state it cannot look at for a run
  that ended (#669).** `close-stage.py push` checked the token and the directory but not whether the work was still
  going on: after `record` or `stop` it still pushed the branch and opened the pull request. It now exits 3 then.
  When the state folder of a run could not be searched, commands without a token went on as after a run that ended,
  and could write in a directory that run still held; they are refused now. `push` without `--rest-token`
  exits 4, as with `none`.

- **A merge whose session stopped before it closed the issue can be closed by the session that takes the run over, and a
  run that names its issue no longer goes on with the flags of an earlier call (#668).** The result of a merge recorded
  who was given the close, not whether it happened, so after a take-over nobody closed the issue. The new
  `close-stage.py settle-merge` settles what an earlier close stage left and merges nothing; it hands the close to the
  session that holds the token of the run when the issue is still open on GitHub. Before a take-over a person still makes
  sure that the earlier session has stopped. Step 0.7 of `/idd-all` runs it after an `init` that kept an earlier run
  (exit 3), in rest mode with the token of the run, and then records its own run; it stops when the earlier record cannot be replaced. A branch that either call
  asked to keep is kept.

- **A rest run no longer implements an issue whose diagnosis asks a person something (#666).** Whether an issue waits for
  a person was read only before it was handed out; a question its diagnosis wrote into the body was implemented on a
  guess, pushed and opened as a pull request, and only the merge was stopped. `rest-queue.py recheck` now reads the issue
  again between the diagnosis and the implementation; an open question records the issue as stopped with the question,
  and the run goes on with the next one. `/idd-all #N` is not changed.

- **A rest run no longer implements an issue whose premise is gone (#673).** `/idd-diagnose` now judges whether the
  premise of an issue still holds, on a six-point scale with its evidence, and writes it into the Diagnosis
  (`### Premise`). `/idd-all` without an issue implements only an issue with a score of 1 to 3; one that scores higher,
  or whose Diagnosis does not say, is recorded with the reason and listed in the report for a person to decide. The close stage looks at the score again
  before it merges an issue of such a run.
  `/idd-all #N` goes on whatever the score is.

- **`close-stage.py init` exits 4, not 3, when it is given no token and the lock of the rest run that made the directory
  cannot be opened (#681).** A session that had lost its variables took the 3 for "no run state" and went on in the
  directory of a run that had not ended; it now ends, as it already did when the lock was held.

## [6.0.0] - 2026-12-07

Ships #478 (BREAKING).

### Added

- **`/idd-all` with no issue runs every open issue that is ready (#478).** **BREAKING**: `/idd-all` without a
  positional argument no longer asks whether to create an issue or pick one. It starts a run over the open
  issues of the repository, one at a time, each through the unchanged single-issue pipeline; the single word
  `rest` does the same. `scripts/rest-queue.py` reads every open issue in one paginated query and puts each in
  exactly one of nine classes by an ordered table: opened, last edited or commented on by an account without
  write access (a body that was edited by an account GitHub does not return counts as that), tracker label,
  a body GitHub does not render (`unreadable`), an unanswered clarity question, parked, blocked, a meeting
  Diagnosis, already verified, or candidate. Only candidates run, those with a Diagnosis first and then the
  others, each by ascending issue number. The judgements are the existing ones (`lib/actionability.sh`,
  `lib/intent.py`, `lib/ghread.py`); a read that fails or is incomplete ends the command without a list, while
  one issue whose body has text and no rendering (one HTML comment is enough) is listed as `unreadable` and
  does not hold back the others. The helper keeps the state of the run in
  `.claude/.idd/state/idd-all-rest.json`: an issue is recorded when it is handed out and is attempted once per
  run, the open issues are re-read after every issue (so an issue opened during the run is picked up), the
  outcome of an issue is read from GitHub, and a run whose last activity is less than 24 hours old is unfinished:
  `start` refuses it with exit 4 (a session may be running it) unless it is given `--take-over`, which resumes it. An issue that already has a pull request or a branch, on GitHub or as a local
  `idd/N` branch, is not taken over: it is recorded as existing work, with that pull request or branch as the
  reason (taking such work over is #566). Rest mode runs on the PR path only: with `--no-pr`,
  `pr_policy: never`, or a path downgraded because the ralph-loop plugin is missing, `start` refuses to begin
  (#583). A run starts at the top of its repository and nowhere else. Each issue runs in a directory of its own:
  `next` makes a clone at `<top>/.claude/worktrees/rest-<N>/` from the URL of `origin` that `start` stored (a repository of its own, not a git
  linked worktree, in which the Spectra CLI would write into the main working tree), carries over `user.name` and
  `user.email` and nothing else, writes a mark into its git directory, and prints the directory. The clone is made
  in a temporary folder of its own name, recorded before it is made, in the folder of the directories, which `next`
  holds open (a folder or a link swapped in before the clone starts receives nothing; one swapped in while git runs is
  found afterwards and the issue is stopped), and moved to its place by a move that replaces
  nothing there, an empty folder included (`renameatx_np` / `renameat2`), so that a clone that fails, and git's clean-up
  of it, touch nothing else; a temporary folder that is left is named in the report. A state copied from another
  working tree that names a directory of its run is not used.
  The skill takes the directory from `rest-queue.py where` (it is not pasted into a command), changes the shell to
  it and runs the single-issue pipeline there, after `rest-queue.py here` has confirmed that it is the directory the
  run made for that issue and is bound to it (its mark, the fetch and push URLs git reports for its `origin`, and git
  taking it for the top of its working tree, as `next` left it), that the token
  is the run's, and that the shell is really there (`here` runs in a command of its own before each phase that
  writes by the shell's directory or pushes; when the shell did not keep its directory, the run stops; a shell
  that is reset between two tool calls of one phase is a known limitation the maintainer accepted). One session
  runs a run: `start` prints a token once and keeps only its digest, every other command of the run requires it,
  and so do `close-stage.py init` and `run` for an issue of the run; a session that was taken over with
  `start --take-over` gets exit 4 and ends its invocation, and the close stage does not merge for it (it checks the
  token when it starts and again, holding the lock of the run, right before the merge, and makes each of its own writes
  for the issue holding that lock; a run that was stopped is not merged; a take-over after the merge returned leaves
  the closing to the session that merged; `gate` and `next` of the verify stop modes (#595) take `--rest-token` too and
  record a round or a fix answer of a rest issue only with the run's token). `close-stage.py reset` and `run` write
  and remove nothing for an issue of a rest run without the run's token, and an issue of a rest run runs on the PR
  path only. The close stage finds the rest run of an issue from anywhere in that run's working tree or in the
  directory of any of its issues. An unfinished run of another repository is replaced only with `--take-over`
  (repository names are compared without letter case). The existing-work check reads `origin` in a repository of
  its own in the state folder (`rest-check.git`): the repository the run was started in is not fetched. The working tree the
  run was started in is not used: it can be on any branch, with changes, and a person or another session can go on
  working in it; rest mode writes there at three places only (the run state, the folder of the directories, the
  local exclude file) and fetches nothing, every git command runs without optional locks so that reading it does not rewrite its index,
  and a check lists that repository before `start` and after `report` for every ending. Rest mode removes no
  directory: `record` records the outcome and does nothing to the directory, and the report names every directory
  for a person to delete (it may hold commits that were not pushed), printing every path as it is. The commands that write the run state hold a
  lock: a second session waits up to 30 seconds, then exits 4, and the skill ends that invocation without stopping
  the run. A directory belongs to the run of the working tree it is below (`R/.claude/worktrees/rest-<N>`); the close
  stage takes `--rest-root` and stays at verified when that run can no longer be found. `next`
  asks the existing-work check itself and hands an issue out only when the check says `clear`: a lookup that could
  not be completed keeps the issue back. Step 0.5 of the single-issue flow now creates the issue's branch with
  `git checkout --no-overwrite-ignore`, so that a file git ignores locally is not written over when
  `origin/<default>` tracks it; this one change applies to every `/idd-all` run on the PR path, not only to rest
  mode (the other plain checkouts of the pipeline are #587). An issue that stops does not stop the run. The run stops as a whole only when
  `next` or `record` cannot read GitHub or git, cannot write the state or cannot make the directory of an
  issue, or the user interrupts; a `start` that cannot read the open issues, or that finds the run state would
  not be ignored by git, begins no run and is reported as it is. `start` prints the list (issue numbers only) before anything runs and `report` prints one report
  at the end: closed, stopped with the reason, waiting for a person with every open question in full, and not
  run by class; an issue the run attempted is named once, with what happened to it and the questions it now
  waits on, and the report says that
  a verified issue continues when it is named, that an issue stopped with existing work is left for a person,
  which directory holds it, and what a person can do with it (go on in it, or delete it; a test deletes
  it and sees a later run hand the issue out again). `--review` is stored in the run state: a resumed run can add it and cannot drop it, `next` prints
  it with every issue, `close-stage.py init` refuses to record review as off for an issue such a run has in
  flight, and `close-stage.py run` stops at verified for such an issue whatever its record says. This also
  holds for a run that names an issue (`/idd-all #N`) while a rest run is unfinished at the same `--cwd`: end
  the rest run first. The close stage of an issue runs in its directory and is told the run
  by `close-stage.py init --rest-root`; run where the rest run was started for an issue that runs elsewhere, it refuses,
  and a run state that cannot be read (a symbolic link or a FIFO included, decided in one place,
  `scripts/lib/reststate.py`) stops it at verified; `close-stage.py rest-review` prints what the rest run says
  about an issue. The run state is version 7: a state file of an earlier
  version, or one that cannot be read, that was written in the last 24 hours makes `start` stop instead of
  starting a new run in its place; delete it when no rest run is going on. The account that runs a run needs write
  access to the repository. What the plugin writes into a repository, and how rest mode treats each location, is
  listed in `references/working-tree-writers.md`. The classification knows every flag the single-issue
  pipeline reads (`--stop <mode>` and `--keep-branch` included; a test compares the two lists). `rest` with another
  positional argument, `--in-chain` without an issue, an unknown `--` flag (also in a call that names an
  issue: it used to be ignored), `--cwd` without a path, an empty argument and the single word `last` (it is not
  a mode, and is no longer taken as the title of a new issue) are refused. **If you scheduled or looped a bare
  `/idd-all`** (`/schedule … /idd-all`, `/loop /idd-all`): that call used to stop at a question and now runs
  the whole backlog unattended; add the issue number unless that is what you want. The same holds when the model
  calls `/idd-all` without an issue on its own. Spec: capability `idd-all-rest`.
  What a rest run does not guard against is a closed list of six (the maintainer's decisions): a path that another
  process replaces while a command of the run is running (the clone included; the issue is then stopped and its
  reason names the temporary folder that holds the clone), and a git variable that names a repository location
  (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_COMMON_DIR`, `GIT_OBJECT_DIRECTORY`,
  `GIT_ALTERNATE_OBJECT_DIRECTORIES`), which `start` refuses; a child process that outlives a command of the run that was
  ended from outside; `IDD_STOP_LOG` set after `start`; and, between two commands, a change to the git configuration
  of the directory of an issue, or that folder moved, replaced, restored or linked at its place (each command still
  checks what it can and refuses what it finds); and a take-over while the earlier session still runs a phase of an
  issue (a person makes sure it has stopped first). Every writer of the close stage, and `here` and `where`,
  decide by one function (`reststate.may_write`, a table of seven rows over the facts of the folder: the mark of the
  clone, which now names its run, its place, the run, the hand-out, the token, the record), so that a clone it finds
  moved, copied or replaced, or another issue named inside a clone, is refused. A result that may
  record a merge (`merge-unconfirmed`, or one that cannot be read) is kept by `init`, `reset` and `run` until `run`
  settles it by its pull request (`close-stage.py run` without a token settles it also after the run ended); a merge
  is closed by the session it was answered to first (`closes`), and only when that claim was written. `next` checks
  the push URL git gives a clone at its place before it hands it out, stores the URLs of origin as git gives them
  there, and records the folder's device and inode, so that a copy put back at the place is another folder. The mark and the place are
  each decided, and a write goes on only when both let it. The close of a merge is claimed once under the run's lock,
  and the clean-up and `init` keep a merge another session closes, and the run record with a result they keep. In
  rest mode the branch of an issue is pushed, and its pull request opened or refreshed, by `close-stage.py push`, which
  decides, checks origin, pushes only `idd/N…` without tags or submodules and writes the pull request in one command
  under the lock; it takes the token of the run, and refuses a repository inside the directory of an issue. A state of
  a run that is there but cannot be read lets no write through. `init` keeps a result that may record a merge with
  the run it goes with; a merged answer says whose its close is (`claim`: mine, other, or unwritten). `start` also refuses an `origin` whose fetch or push
  URL does not name the repository (the close stage's check, now one function in `lib/ghread.py`) and an
  `IDD_STOP_LOG` inside the working tree (a relative one too, and the default file when it is unset), and writes its
  state only after its output was written. A token given for the directory of an issue whose run has ended or cannot
  be read is refused; `init` compares the token before the review flag, and looks at the place first: in the directory
  a rest run made for an issue it writes nothing without that run's token, `--rest-root none` included, and exits 4
  before any usage error. The close stage compares the directory of an issue as a folder (device and inode), so
  another spelling of it, or a folder below it, is refused the same way; a run is there while its state is, however
  long ago it last wrote (its token holds, and a command without one is refused). `close-stage.py place` checks the
  place alone, and `idd-all` runs it before it writes the unattended marker of a run that names an issue. `close-stage.py reset --finish yes` is the whole clean-up of an issue in one command under the run's
  lock (run state, result, gate answer, unattended marker), and rest mode uses it in place of separate steps.
  `close-stage.py run` finds a merge its own run already made (an interrupted close stage run again) instead of
  stopping on it; the result written before the merge call holds the verify report and the proposed corrections, a
  result is written in one step, and a result that cannot be read is kept. `where` and `here` report a directory that is gone or no longer bound, and the issue is recorded
  as stopped.
- `lib/intent.py` has `open_clarity_rows`, which returns every open clarity row of an issue body;
  `open_clarity_row` returns the first of them, so the close stage reads a body as before (#478).

## [5.0.0] - 2026-12-05

Ships #644 (BREAKING), and #602, #603, #607, #598, #611 and #623.

### Changed

- **BREAKING: `/idd-all` deletes the run's branch after its pull request is merged (#644).** After the close stage
  merged the pull request and `/idd-close` was called, `/idd-all` now runs `close-stage.py delete-branch`. Each of
  the two branches is decided on its own. The branch on `origin` is deleted while its tip is the pull request's head
  commit and no other open pull request uses it as its head or its base. The local branch is deleted while its tip is
  that commit, it is not a symbolic ref and no other worktree has it; when the clone is on it, the clone first moves
  to the default branch and fast-forwards it, and neither step overwrites a file git does not track (a checkout that
  would do so is not made, and the local branch stays). Before, both branches stayed and a person had to delete
  them. Neither branch is deleted when the pull request does not read as merged or the clone's `origin` is not the
  repository. A branch that is kept, and a deletion that fails, are reported with the reason and do not change the
  result of the merge. No force or lease option is used. To keep the branch, run `/idd-all --keep-branch`, or set
  `"merged_branch": "keep"` in the IDD config. `--review`, `--in-chain` and `direct-commit` runs are not affected.
  The Phase 6 report gains a `Done:` line for the two branches and, when one was deleted, the `Undo:` commands: the
  local branch comes back from `refs/pull/<N>/head`, the remote one from the commit the result record holds.
- `close-stage.py init` requires a new value, `--merged-branch delete|keep`. A run state written without it makes
  `delete-branch` leave the branch alone.
- `delete-branch` after verify round 2 of #644. A push that reports a failure is checked against the remote: the
  branch is recorded as deleted when it is gone and as `unknown` when the remote cannot be read, and both keep the
  command that pushes it back. The open pull requests are listed before the tip is read, a list that may have been
  cut keeps the branch, and a pull request found as the head stops the search. Before each deletion the result
  record says `deleting`; a deletion that cannot be recorded is not made, and a later call finishes the record.
  The result record carries the run's `run_id` and `delete-branch` acts only on its own run's record. Branch names
  are also checked with `git check-ref-format --branch`. The Phase 6 `Next:` line follows `now_on` and
  `default_updated` instead of assuming the clone is on an up-to-date default branch. The argument parsing of
  `/idd-all` defines its own `abort`, so a mistyped `--keep-branch` stops the run.

### Added

- `/idd-all` records how each verify loop with a stop mode ended (#603): one JSON line per run, in
  `~/.claude/.idd/stop-mode-runs.jsonl` or the path in `IDD_STOP_LOG`.

### Fixed

- The close-stage run state is written and read under one per-issue lock (#602).
- `close-stage.py next` weighs the coverage and reviewers lines that the close stage checks (#607), so it no longer
  answers merge for a round the close stage refuses.
- `/idd-all`, `/idd-all-chain` and `/idd-clarify` read every argument under zsh (#598); the last one used to be dropped.
- The verify gate writes its answer file itself, without following a symbolic link (#623).
- The spec wrapper removes the author's address from Spectra change metadata before committing (#611).

## [4.3.0] - 2026-11-22

Ships #595 and #591.

### Added

- **Stop modes for the verify loop of `/idd-all` (#595).** The repository config field `verify_stop.mode`, or
  `/idd-all --stop <mode>` for one run (the flag wins; a config value outside the three is no stop mode, with
  one line saying so), chooses when the verify-and-fix loop stops and whether that stop merges:
  `early` stops when the to-fix count (Blocking plus In-scope fix above LOW) is 0 or no longer falls, and
  merges when Blocking is 0; `exhaustive-blocking` fixes until no Blocking, and stops without a merge when
  Blocking did not fall in each of the last two rounds; `exhaustive-all` fixes until no Blocking and no
  In-scope fix, LOW included, with no round limit (`--review` and `--in-chain` count Blocking only). A run
  with a mode fixes on its own when attended too; a security finding still stops it.
- `close-stage.py gate` records every verify round in the run state; `close-stage.py next` reads that record
  and answers fix or stop, with the reason, the mode and the to-fix count of each round
  (`scripts/lib/stopmode.py`). `gate` and `next` take `--read-only yes`, which Phase 5 uses for the PR body.
  `verify-gate.py` now reports `coverage_complete`, `reviewers_complete` and `high_in_scope` for every verdict.

### Changed

- **The two-round limit of a run without a stop mode is enforced in code (#591).** The close stage stops an
  unattended run whose record holds more than 2 rounds, whose newest report Phase 4 never judged (an empty
  record included), or whose record holds fewer attempts than rounds. A round is a verify attempt: a new
  commit, or on the same commit a report not read on it before (a missing report included).
- A gate result that `next` answered with fix is answered stop without a merge when asked again with no new
  commit or report, in every run, so the loop always ends.
- A stop-mode merge takes the commit the last round reviewed, requires the re-read report's counts to match
  the round record, never leaves a CRITICAL, HIGH, P0 or P1 In-scope fix, files the findings left as one
  follow-up issue, and passes the clean merge's guardrails. A stop-mode run's 24-hour run-state age counts
  from its last round.
- Known and left open: concurrent `/idd-all` runs on one issue, a run-state record without `verify_stop`, and
  one fewer fix round when the first gate cannot write the record (#602); under zsh Step 0.2 does not read
  the last argument (#598).

## [4.2.0] - 2026-11-16

Ships #548.

### Changed

- **`spec-change.py links` reads markers in submodules (#548).** Tracked files of checked-out submodules,
  including nested ones, count at the commit the head revision records, even when their working trees are on
  another commit. A marker found in the main repository settles the Example without listing gitlinks or
  running git in any submodule; otherwise the search stops at the first submodule with a marker, even if
  another could not be searched. Searching submodules requires git 2.45 or later; older git, or git whose
  version cannot be read, does not run in their directories. A submodule is searched only
  if its recorded path is relative with no empty, `.` or `..` component, its resolved directory is the
  top directory or lies under it (the top directory is met on the way up from it) and neither it, unless it is
  the top directory, nor a directory between it and the top directory is one of the two directories git names
  at the top directory (`git rev-parse --absolute-git-dir` and `--git-common-dir`; git is not run in such a
  directory, no other directory is excluded under that condition, and no git directory of a submodule is added
  to the two), that directory is not a symbolic link, it holds its own `.git` entry, git reports that same
  directory as the top of its own working tree, and its object store holds the recorded commit. These comparisons are
  between directories (device and inode), not names: a path that spells a directory in another letter case, on a volume
  that does not distinguish letter case, names the same directory. Its object store
  is asked which objects of that commit it lacks or cannot open (an object file that is present but cannot
  be opened, for example an empty one, counts as lacking); a marker found in a file that counts, by a search that ran to its end,
  still settles the Example even if other objects are missing. What a search printed before it ended early
  is not used, so the answer is the same on every run. What git writes to its error stream does not change
  whether a submodule counts as searched, nor the reason reported for it.
  A submodule whose search failed still has its own submodules searched when all its trees can be listed.
  If the marker is not found and a submodule could not be searched,
  `links` answers `error` and names the Example and up to five submodule paths with fixed reasons. Paths
  under the spec directory are skipped, and so is a submodule whose directory lies in the spec directory
  under another name (reached through a symbolic link that leads there, or through a path that spells the
  spec directory in another letter case): it is not searched and is not one that could not be searched.
  Nothing is fetched into submodules during the check.
  The search of the main repository no longer uses git's own recursion into submodules, so
  `submodule.recurse` does not change an answer. With that setting on, 4.1.0 already found a marker in a
  submodule, also in one that is initialised and has no working tree; when the marker is only there,
  `links` now answers `error` (not checked out) until the submodule is checked out again
  (`git submodule update --init`).
  A path under the spec directory's `specs/` that is not valid UTF-8 gives a fixed error reason without
  exception text; such a path elsewhere under the spec directory does not change the answer.
  The Example of the 4.1.0 requirement on the top directory gains six rows: `links`, `archived` and
  `preflight` answer for a repository whose name ends in a space, or in a line feed, as they do for a copy
  under a plain name.

## [4.1.0] - 2026-11-15

Ships #547, with the fixes for #508, #519, #512 and #502.

### Added

- **A code repository without a remote can be closed against its local branch (#547, #546).** The IDD
  configuration takes a `spec_archive` field that maps a code repository's path (relative to the configuration's
  directory) to `{"ref": "local", "branch": "<name>"}`. For that repository `idd-close` Step 1.57 checks the archive
  on the local branch instead of fetching the default branch from a remote that does not exist, and says so
  (`local ref <branch>@<commit>`); Step 1.5 skips the branch lookup (`check-existing-work.sh --skip-branches`) and
  still checks open PRs on the issue repository; the link check of `references/spec-wrapper.md` step 5 starts at
  the issue's baseline tag, or at the parent of the oldest commit naming `#N`. An entry is accepted only while the
  repository has no remote at all (a remote with a url, a pushurl or a vcs set, whatever the value); with a remote
  it is an error, never a silent fallback. Without an entry nothing changes, and a configuration file that cannot be read as a JSON object,
  or `"spec_archive": null`, counts as having no entry, so it does not block a repository that never set the field.
  A key written twice is an error, found while the file is parsed. The branch must be a branch name, and the check
  reads it whatever `HEAD` is; a linked worktree uses its main working tree's key (its own path when the main
  repository is bare), and a linked worktree whose main working tree git does not record (a `--separate-git-dir`
  repository whose git directory is not named `.git`, or a submodule) gets no entry. A
  repository with no remote and no entry now stops without fetching, in Step 1.57 and in the link check: git would
  read a local path named `origin` as the remote. The link check finds the issue in a separate code repository's
  commits written as `owner/repo#N` for the configured `github_repo`, reading `git log` in UTF-8 whatever
  `i18n.logOutputEncoding` says. With `--skip-branches` the helper does not look up the default branch either.
  New `spec-change.py` subcommands `archive-ref` and `link-base`; documented in `config-protocol.md`.

### Fixed

- **`spec-change.py` reads the repository whose top level ends in whitespace (#547).** `archived`, `links` and
  `preflight` stripped the top level `git rev-parse --show-toplevel` printed, so a repository named `odd ` (with a
  trailing space) was read as a sibling directory `odd`, or failed when there was none. They now take the path as
  git prints it, removing only the one line ending git appends.

- **The edit-run suite has a time limit of its own (#508, #519).** Most of its run time is CPU time (about 65 s
  on an 18-core Mac), so it takes longer on a busy machine: run alone it took 84 s at a load near 20 and 123 s at
  a load of 60 to 100, and inside full runs up to 168 s (#512). Once, at a load near 50 and with another full run using
  the same working tree, `scripts/run-all-tests.sh` cut it off at its 180 s default, and the full run reported
  one failed suite although no check had failed; that has not been reproduced. The suite now has a `timeout`
  file of 480 s, which the runner already reads. The suite checks its own file: it is there, it holds one number
  between 360 and 480, and the runner applies it. The same run without the file has to time out, and a failing
  check shows the end of the runner's output. The upper bound comes from the CI job's limit of 20 minutes: of
  the 28 runs of the tests workflow on 2026-11-10 to 11-12 (UTC), the slowest job took 654 s, so a hung run is
  cut off and reported by the runner, with its summary, at about 1134 s, a minute before the job is cancelled.
  That margin holds for those runs; it has to be measured again when CI gets slower. A longer limit buys little:
  at a load near 150 on the same machine, actionability-gate alone took 193 s, so at that load the full run
  already fails on another suite. No other suite got a file: apart from merge-completeness, none took more than
  60 s in three full runs at ordinary load.
- **`idd-close` says in one way where its doc-sync sweep sits (#512).** The 「位置」 sentence of Step 6.3 said the
  sweep runs before `gh issue close`, while the step order, the Step 0.5 task list and Step 4 (which posts the
  summary and closes the issue in one block) all run it after the close. The sentence now says what the rest of
  the skill does: the issue is closed and the closing summary is posted, then the body sync, then the sweep, then
  the distribution sync. The order of the steps is unchanged. A new capability, `idd-close-doc-sync`, states the
  position, and the doc-sync-sweep suite reads SKILL.md and compares the three places; it also runs the comparison
  on copies broken on purpose, one for each thing it compares, so each part of the check is seen to fail.
- **An open Spectra change no longer makes `/idd-comment` think it was called from spectra-discuss (#502).** Step 0.7
  turned the spectra bridge on whenever `spectra list` showed any open change, whatever the comment was about; Step 7
  then had to write a bookmark with an empty topic and print a resume prompt for a discussion that did not exist
  (reported before as #126). Since 4.0.0 every issue being implemented has an open change until it is archived, so in
  this repository the signal held on almost every call. It is removed. The bridge turns on for `--resume-spectra`,
  for a `--source` that contains `spectra-discuss`, or for a bridge file whose `active_spectra_session` is true, and
  detection no longer runs `spectra`. `rules/spectra-bridge.md` and the summaries in the plugin's CLAUDE.md and README
  list the same three signals; the two summaries used to say the bridge file only had to exist. A new capability,
  `spectra-bridge-detection`, states this, and a new suite, spectra-bridge-detect, runs the block one signal at a time.

## [4.0.1] - 2026-11-11

Ships #499.

### Fixed

- **Four wording and check gaps left by round 8 of #480's verify (#499).**
  - `idd-plan`'s Aborted row said that `idd-implement`, seeing a plan line left at `proposed`, neither proposes nor
    applies. That holds only when the issue has an open change, where the contract's step 3 stops; with none, the
    line holds nothing back and a later run decides again (a guard for unapproved plans is #496). The contract's two
    sentences on proposing only after approval, and the spec's sentence, now name the run they hold for: the one
    that goes through `idd-plan`.
  - `idd-plan` looks up the issue's open change with a fixed bash block that prints one line,
    `→ idd-plan change lookup: <name|new|stop: …>`, where it had a sentence of prose. The `spec-wrapper-contract`
    suite runs the block and compares it line for line with the lookup of the contract's step 3; the spec lists it
    under fixed bash, with an Example.
  - `idd-implement` Step 2 no longer replaces the list of a plan the maintainer approved in plan mode. Where the
    newest plan is headed `## Implementation Plan (Plan tier)`, the tasks of the change go to a separate comment,
    `## Spec tasks (change <name>)`, without checkboxes and posted once. A plan the skill posted itself still has
    its list replaced, and keeps one `**Spec plan**:` line: the old text could be read as adding a second one, which
    `spec-change.py plan` reads as `invalid`.
  - `idd-plan` said in two places that `idd-implement` skips its Step 2; both now agree with Step 6. The check meant
    to catch this compared a string the file no longer held, so it could not fail; it now fails on any line that
    says a Step 2 is skipped.
  - Round 1 of this issue's own verify found five more gaps, fixed here. The new lookup block printed `new`
    when `NUMBER` was unset or not a number, so an open change read as none; it now prints a `stop:` line
    and looks nothing up (the lookup of the contract's step 3 still has no such check, #496).
    `idd-implement` Step 2 and the contract now say that the plan whose heading decides where the tasks go,
    and a `## Spec tasks` comment that is already there, count only when an account with write access
    posted them: the selection `spec-change.py plan` makes. Three checks of the `spec-wrapper-contract`
    suite were too loose (an exemption that also matched its own negation, a negation filter applied to
    whole lines, a check that no longer applied to the sentence it was written for); each is now run
    against a sentence it has to catch.

## [4.0.0] - 2026-11-11

Ships #480.

### Changed

- **BREAKING — every implemented issue leaves a spec change or a declared exemption (#480).** Until now only Spectra-tier
  issues produced a spec delta; Simple and Plan issues left their decisions in comments, code and tests. Now:
  - `idd-implement` (Simple) wraps a light Spectra change named `idd-<N>-<slug>`: propose without discuss or design,
    apply with each Example's test written first, then archive on the branch before verify. `idd-plan` (Plan) has
    the maintainer approve the Implementation Plan in plan mode and hands the issue to `idd-implement`, which proposes in the
    light form (approving the proposal itself in plan mode is #497).
    `idd-all` closes out the Spectra tier the same way (Step 3b.6). The shared contract is
    `references/spec-wrapper.md`.
  - The Implementation Complete comment carries a marker and exactly one `**Spec**:` line: `change <names>`,
    `no behaviour change` (four closed cases: documentation nothing executes, a one-off analysis, tests or CI only, a
    refactor that changes no behaviour) or `third-party clone`.
  - `idd-verify` (code profile) checks behaviour against the specs: a behaviour change no requirement states is HIGH,
    a false `no behaviour change` is HIGH, a missing Example test or an unarchived change is Blocking.
  - `idd-close` Step 1.57 refuses to close while the declared change is not archived on the default branch.
  - A fix after a verify round that adds or changes a requirement is a further change `idd-<N>-fix<k>`.
  - Cost, measured once (2026-11-11, an unattended `/idd-all` on a sandbox Simple issue that added a 20-line
    script and its test): Diagnosis to Implementation Complete took 5 minutes, of which about 3 went to the
    propose step and the close-out (spectra-verify, archive), judged from commit times. One run, no control.

### Added

- **`scripts/spec-change.py` (#480)** — `declared`, `archived`, `links` and `preflight`, each printing one JSON line, and
  `ic`, which chooses the issue's Implementation Complete comment for `idd-verify` and `idd-close` alike.
  `links` requires every requirement added or changed in a range to have Examples whose tests carry the marker
  `spec-example: <capability> / <Example title>` (outside the spec directory, not `.md`), or a
  `No executable check:` line with a reason. The spec directory is read from `.spectra.yaml` `spec_dir`
  (`openspec` when absent; Spectra 3 initialises new repositories at `docs/spectra`).

### Known limitations

- A spec change cannot be written from a git linked worktree: Spectra writes into the main working tree from there, so
  `preflight` stops. `idd-implement` falls back to a linked worktree when the main tree is locked by another session;
  for any issue (the preflight runs before the exemption is decided), wait for the main tree or use a standalone clone.
- A repository you can write to without Spectra (no CLI, or no spec directory) stops with the install or init command.
- The marker ties an Example to a test by name only; whether the test checks what the Example states is judged by the
  verify reviewers.

## [3.7.0] - 2026-11-10

Ships #392 and #424.

### Changed

- **The direct-commit path reads again after the local CI gate (#392).** The gate can run for up to an hour. Before the
  push, the close stage now reads the verify gate for the commit again and checks whether anyone else became involved
  after the run started, as the PR path already did after its CI wait.
- **A failed remote check is named when `gh pr checks` exits 1 (#392).** With a local CI pass the run report lists the
  failed checks instead of saying they could not be read; in remote mode the stop names the check.
- **`/idd-all` states its own permissions, and opens its pull request only after `close-stage.py pr-check` says `open` (#392).**
  `skills/idd-all/SKILL.md` has a new section, 權限, with two closed tables based on Foresay's `reversible` property: the
  outward actions the skill runs and then reports with an `Undo:` line, and the ones it asks a person about first. An
  action on neither table is asked about first. Opening the run's pull request is on the first table, behind a new
  subcommand: `pr-check` answers `ask` when the title or the body mentions an account, has a close keyword next to an
  issue reference, when the default branch has a `CODEOWNERS` file (opening the pull request would request a review from
  a person), when the title is empty, or when the default branch cannot be fetched. Refreshing the body of a pull
  request the same run opened earlier goes through the same check. On `ask` an unattended run neither opens nor changes
  a pull request: it leaves the branch pushed and reports the reason. The rule lives in the skill, not in a user's own
  configuration, so every installation behaves the same; a user's stricter rules still win.
- **BREAKING — `/idd-all` merges (or pushes) and closes after a clean verify, when the intent was confirmed (#392).** The run used to end at
  verified: PR mode opened the PR, direct-commit mode left local commits, and both asked the user to merge and run
  `/idd-close`. Now a new close stage (Phase 5c) takes over when the verify gate reports `clean`: PR mode
  squash-merges after three more guardrails pass (the local CI gate of #465 passes on the verified commit — in
  `ci.mode: remote` every remote check passes instead, waiting at most 15 minutes for pending ones, while with a
  local pass a failed remote check is reported and does not stop the merge; no auto-close trap in the PR body or any commit; a squash
  subject and body that idd-all writes itself and that reference the issue only as `Refs #N`); direct-commit mode
  pushes only from the default branch, after the same local CI gate and after scanning the outgoing commits for
  close keywords. It then calls
  `/idd-close` with the `ORCHESTRATED BY /idd-all` directive. Every check and the merge or push run in one
  process, `scripts/close-stage.py run` (started in the background): checks split over several skill bash
  blocks could not stop each other. The run's flags come from a run-state file written when the mode is
  resolved (Step 0.7, every value explicit, so a lost `--review` is an error rather than a silent "no"); the
  verify report must be posted by the session's own account and name the range it reviewed
  (`**Reviewed**: <base>..<head>`), which must be exactly the range being merged (`--match-head-commit`) or
  pushed (the verified commit itself, not whatever `HEAD` is by then); the close-keyword scan covers
  `owner/repo#N`, issue URLs and hyphenated `/idd-close #N`; a direct-commit push refuses commits that do not
  reference the issue. The stage stays at verified unless the intent was confirmed: every comment on the
  issue comes from someone with write access (bots excepted), the issue shows no clarity question still
  surfaced or deferred (wherever GitHub shows the row), the Diagnosis has a readable tier, and no comment
  carries a skipped-confirmation record (a Layer V deferral or a choice-first default) that no later Decision
  comment answered. The tier itself does not decide: an unattended run that implemented a Plan, Spectra or
  SDD-warranted issue merges like any other, and Proposed Corrections nobody answered are counted in the
  result and reported, not a reason to stop (decisions of 2026-11-10). The threat model is an orchestrator that can be wrong, not one that deceives: the
  checks stop honest mistakes and fail closed on anything they cannot read. It also stays at
  verified when someone else became involved after the run began: another account (not a bot) commented on
  the issue or edited a comment or the issue text, labelled, retitled, closed or reopened the issue, a
  comment was deleted, or the PR (which must be this account's) got a comment, a review, a label, title or
  description change, is a draft or has changes requested. It also stays at verified
  when the run was downgraded from PR mode (no
  ralph-loop), when the issue's author or last editor lacks write access, when a workflow publishes on push
  to the default branch, and when the default branch has a merge queue; it waits for the `pull_request`
  check a workflow promises (the check set must stay unchanged for 90 seconds); after the CI wait it fetches
  the default branch again and repeats the branch, publishing, CI-edit, merge-queue and gate checks; it stops
  for a branch behind the default branch, for a change that edits CI and for a PR commit that does not
  reference the issue; only this account's reports posted since the run began count, the newest of its
  verify comments must be the branch-mode report, unedited and not hidden; a report that marks a finding
  `Rejected`, files a CRITICAL/HIGH/P0/P1 finding as Follow-up, or has a Process Gaps section stops the run.
  Publishing detection (`scripts/lib/workflows.py`) treats any trigger it cannot read as a push to the
  default branch, and a push workflow calling another repository's workflow as publishing. PR mode branches
  from the freshly fetched remote default branch. The
  issue counts as closed only when this
  account posted a `## Closing Summary` after the merge or push (`close-stage.py confirm-close`).
  Phase 6 reports `Done:` with `Undo:`
  (`gh issue reopen`, `git revert`), or `Done:` with `Stopped:` naming the check that failed. Callers that need
  the old end state (`/loop` and other automation that reviews before merging) pass `--review`; `--in-chain`
  (`/idd-all-chain`, #393) and `type=meeting` runs are unchanged. Unattended runs now fix In-scope fix findings
  too and run verify again (two verify rounds at most), because automatically fixed code must be verified before
  it reaches the default branch; manual `/idd-verify` keeps its rule. What counts as clean: a PASS verdict, no
  Blocking finding, and In-scope fix findings of LOW, INFO or P3 only; those are filed together as one follow-up
  issue and the branch is not changed for them, so the commit that merges is the commit the round reviewed.
  Known limits: publishing detection is a list (a release path outside it is not detected; such repositories
  run with `--review`); the local CI command runs twice per issue (before the PR and again in the close stage);
  a verify report that does not follow the template is `unparseable` and the run stops at verified (of 80
  earlier verify reports in this repo, written before the template, 76 read as `unparseable`).
- **`/idd-close` honours `ORCHESTRATED BY /idd-all` (#392).** With the directive it does not ask at its six stop
  points: Step 1.55 and Step 1.6 warnings stop without closing, Step 3.5 files the follow-ups (IC_R011 default),
  Step 3.5 honours `AI_LOW_BAR_ISSUE_FILING=false` and `# Disable IC_R011`; the directive counts only in the invocation arguments, never
  in issue text. Step 3.6 records the residue without filing (the #392 decision; the manual default since #304 is to file),
  Step 6.3 does not commit stale docs but lists them in the closing summary, and Step 6.5 asks only when someone
  is present. Without the directive nothing changes.
- **`idd-verify` reports state the format the gate reads (#392), next to the Step 4 templates:** a
  `**Reviewed**: <base>..<head>` line naming the reviewed range, exactly one verdict line opening with
  `**PASS**` or `**FAIL**` that states its counts, an `Action` cell holding exactly `Blocking`, `In-scope fix`,
  `Follow-up` or `Rejected` (a finding judged not to stand stays in the table, with the reason), a PASS whose
  coverage line has every requirement addressed, one `R / T reviewers completed` line, no other line, heading
  or bold label that starts with a verdict word or a finding class, no table with a `Severity` column and no
  `Action` column, and the header kept when there are no findings. Five earlier verify comments in
  this repo all read as `unparseable` without these rules. The local-mode report template now has `### Aggregate`
  and the `Action` column.
- **MANIFESTO: auto-merge rests on two reasons side by side (#392)** — verify is the gate, and merge and close
  are reversible, so they run without a prior confirmation provided the run reports what it did and how to undo
  it. The section no longer hands auto-merge to #37 (closed as not planned), and lists the guardrails per mode.
  `docs/workflows.md`, `references/pr-flow.md` and `idd-all-chain` no longer state the old end state; the
  IC_R011 reference and spec carve out the orchestrated `/idd-close` Step 3.5.
- **BREAKING: `/idd-edit --correct` no longer asks for confirmation** in a repository you can write to. It shows
  the diff and the preview, then applies; the privacy review, the #272 question, the re-read before writing and
  the archive stay. `--prepend-note`, `--append` and `--replace` still ask. In `idd-verify`, `idd-diagnose` and
  `idd-reorganize`, the user's "run now" on a proposed correction is the confirmation: the question shows the full
  replacement text and the command carries `--repo` and `--note`. They still propose corrections and do not apply
  them on their own.
- `idd-diagnose` Stage 1 rewrites its own Diagnosis instead of appending a correction comment.
- `idd-close` Step 3.6 ignores the visible line and the marker when it reads `### Residue`.

The first version also let other people's comments trigger write-back and let the detecting skills correct
published text on their own. Four verify rounds failed without converging on those two parts, so they were removed
before release (#424 comment 6616229678). After the fifth round, three more parts went: a note on each verify
report, a private-path check on `--body-file`, and an unattended branch in `/idd-edit` (comment 6617788666). After
the sixth, a decision that changes the diagnosis is written to both places, and the visible line no longer says
（AI 判斷） (comment 6619279709). After the seventh, a scope widened after merge goes to a new issue (comment
6620544269).

### Added

- **Living-issue write-back (#424)** — `rules/issue-write-back.md`. While an open issue is discussed in a session,
  a change the user decides is written back to the place that owns it, so the issue body and the Diagnosis stay
  current instead of stopping at their first version. A hypothesis or a question is not a change; a closed issue
  is not rewritten; someone else's comment counts only when the user raises it and names what to adopt. Three
  kinds, a closed list: the problem (question, scope, `## Expected`) goes to the issue body section with
  `/idd-edit issue:<N> --correct --section`; the diagnosis (root cause, strategy, routing) goes to the Diagnosis
  comment section with `/idd-edit comment:<id> --correct --section`; new information, a decision, or the course of
  the discussion goes to a new `/idd-comment`. A decision that changes the diagnosis goes to both: a decision comment
  with the user's words, and the Diagnosis section. In a repository that has an IDD config and that you can write to,
  the AI decides the kind, writes without asking, and reports each write-back with the user's words it rests on;
  elsewhere it asks. Only your own content is rewritten; someone else's comment gets `/idd-comment --type errata`,
  someone else's issue body `--type correction`. The privacy review covers the text being added; a hit at
  `enforce` or `warn`, new third-party verbatim text at `light`, or a credential at any level stops the
  write-back. A corrected diagnosis also corrects your Implementation Plan sections; verify reports are left as
  they are. A change decided after implementation is written back in place when the same pull request carries it
  (for example a design settled during verify-fix; in a direct-commit repository, the same branch before close). A
  scope that widens after the pull request merged is new work: a new issue, with a link comment on the original.
  `idd-reorganize` takes over only when what was built is thrown away and this pull request does not carry the
  change. Only changes the user decides are written back: corrections listed by an unattended verify and an
  approach the implementer changed on their own are out of scope (tracked in #474).
- **`--note` on `/idd-edit --correct`.** The replaced text ends with a visible line,
  `_更正於 YYYY-MM-DD：<note>_`, before the marker. A reader could not otherwise tell the text changed: the marker is
  an HTML comment and an edit sends no notification. The earlier line and correct marker at the end of the
  replacement is replaced (other IDD markers there are kept, and the earlier correct marker stays in the section so
  the first backup remains reachable); everything before that group is kept as it is. A
  replacement of nothing but IDD markers is refused at `run-start` (exit 2) rather than as `REASON=empty` at
  `prepare`. `--note` refuses `<`, `>`, control and bidirectional characters.
- SessionStart carries one line about write-back, with the rule's installed path (still five lines).
- `scripts/close-stage.py` (#392): `init` records an `/idd-all` run's flags, `gate` judges the newest verify
  report by the session's account against a commit range, `run` performs the close stage in one process,
  `confirm-close` checks the closing summary, `reset` clears an earlier run's state. Helpers in
  `scripts/lib/`: `rendered.py` (GitHub's rendering, shared with the gate), `ghread.py`, `intent.py`,
  `workflows.py`. Suite `scripts/tests/close-stage/` (run in parallel; a fake `gh` that, like GitHub, answers
  only the fields a query asks for; a fake CI gate; fixtures rendered by GitHub, two GraphQL answers recorded
  from a real PR and issue, and real git repositories).
- `scripts/verify-gate.py` (#392): reads one verify master comment as GitHub renders it (the comment's
  `body_html`, so a table is a table exactly when GitHub drew one — markdown parsing kept missing layouts
  GitHub renders as tables; every line of visible text counts, code blocks excepted), prints one JSON line
  (`clean` / `not_clean` / `unparseable` with the four counts, the serious Follow-up count, the count of LOW
  In-scope fix findings that did not hold the merge, whether the verify ran degraded, and a reason) and exits
  0 / 1 / 2 (64 on a usage error). A clean report needs a complete coverage line and a reviewers line. Fails closed: a missing verdict or findings table, a fifth
  Action value, an annotated value, two verdict lines or one inside a quote, list or details block, a PASS
  verdict next to a Blocking row (findings tables inside `<details>` count), a FAIL verdict with no Blocking or
  In-scope fix row, a findings row outside a findings table, a decorated `Action` header, an `Action` column
  that is not last, a verdict line whose counts are missing or differ from the tables, a PASS whose coverage line
  is short, or (with `--expect-sha` / `--expect-base`) a missing or different `**Reviewed**` range are all
  `unparseable`; so are a second verdict in another form (after an emoji, in bold italics, as plain text, in a
  heading), a line or heading that starts with a finding class, and a table with a `Severity` column and no
  `Action` column. Fixtures are GitHub's own rendering of the markdown fixtures (`render-fixtures.sh`). Suites:
  `scripts/tests/verify-gate/` and `scripts/tests/merge-and-close-contract/`, which
  pins the idd-all skill, the idd-close skill, the MANIFESTO and the batch reference to the new end state.

## [3.6.0] - 2026-11-03

### Fixed

- **`git-ignore-block.sh` writes an `exclude` target only inside a real git dir (#431).** The #194 allowlist
  checked the basename alone, so any `<dir>/exclude` passed and `mkdir -p` created its parent directories —
  including `/info/exclude`, which the callers' `"$(git rev-parse --git-dir)/info/exclude"` becomes outside any
  repository. An `exclude` target must now be `<D>/info/exclude` where `<D>` is a directory and
  `git --git-dir=<D> rev-parse --git-dir` succeeds; a `--target` containing a control character is refused first
  (`$(dirname …)` strips trailing newlines, so the check could otherwise test one path and write another).
  Anything else exits 2 before any write. Relative `.git/info/exclude`, linked-worktree git dirs and bare repos
  are still accepted (a linked worktree's own `info/exclude` is not read by git — #446). Symlinked targets, the
  `.gitignore` branch's any-directory rule and unchecked write failures are #447.
- **The `.gitignore` example in `rules/process-attachments.md` keeps `_manifest.json` trackable (#432).** It
  used `.claude/.idd/attachments/**` with `!.claude/.idd/attachments/**/_manifest.json`; `**` also matches the
  `issue-N/` directory, and git cannot re-include a file under an excluded directory, so the manifest was ignored
  with the binaries and `git add .claude/.idd/attachments/issue-N` failed. The example is now
  `.claude/.idd/attachments/*/*` with `!.claude/.idd/attachments/*/_manifest.json`. A repo that copied the old
  example needs those two lines replaced; the new pair covers files inside `issue-N/` only (where IDD writes), so
  anything placed directly in `attachments/` is no longer ignored. The rule now also says that an earlier rule
  excluding `.claude/` or `.claude/.idd/` (including Stage 4.5's run-log carve-out chain) keeps the manifest
  ignored, and how to re-include it. `scripts/tests/attachments-gitignore-example/` applies the example as written
  to a throwaway repo isolated from the user's git config, with extensionless, hidden and subdirectory fixtures
  (#449 tracks attachments named `.gitignore` / `_manifest.json`).
- **`plan-routing-consistency` no longer reads gitignored files (#335).** Its scan of the repo root walked the
  filesystem, so a machine that had run spectra (`.spectra/snapshots/`, `.gitignore:1`) or opened an
  `idd-worktree.sh` worktree (`.claude/worktrees/idd-<N>/`, a full second checkout) failed the suite on text
  nobody committed — green on a clean checkout, red locally. When the scanned directory is a git work-tree
  top level it is now enumerated with `git grep --untracked`: tracked files plus untracked files that the
  standard ignore rules (`.gitignore`, `.git/info/exclude`, the user's excludes file) do not hide — the scope
  canaries rely on the untracked part, and report SKIP when a local rule hides them. Any other directory (the
  positive controls) still uses `grep -r`. New controls in a throwaway repo check ignored, untracked and
  committed restatements plus an upper-case claim and a non-ASCII file name. The suite unsets git's
  repository-local variables (`git rev-parse --local-env-vars`) and keeps the throwaway repo free of the
  caller's config, hooks and signing: git exports `GIT_DIR` to hooks, `rebase -x` and `bisect run` in a linked
  worktree and `GIT_INDEX_FILE` to a pre-commit hook in any worktree, and an earlier draft of this change
  committed into the caller's branch that way. The other recursive scans in `scripts/tests/` stay under
  `$PLUGIN`, which holds no ignored `.md` today.

## [3.5.1] - 2026-11-03

### Fixed

- **`idd-close` Step 1.55 no longer flags a squash-merged branch as orphaned (#399).** The merge-completeness
  helper checked each branch commit's added lines against the baseline tip. A squash keeps the branch's final
  content, so a line one commit added and a later commit rewrote exists in no final tree, and that commit was
  reported as missing from main — 39 false orphans on PR #408, where a follow-up commit also edited the
  branch's lines after the squash. `check-merge-completeness.sh` now answers one question, "did the branch's
  content land":
  - **The head's content already at the tip.** When, on every path a candidate (a commit `git cherry` does not
    match) touched, main's tip has
    exactly what the branch head has, nothing is left to land and the helper exits 0 at once, however main got
    there: a squash resolved to the branch's tree after another PR made the same change, a later commit of main's
    own. This is the first test #399 asked for.
  - **Landing commit.** Walking the baseline's first-parent history forward from the merge-base — the
    merge-base itself, the first descendant, then descendants that touch the paths the branch changed — the
    earliest commit that holds the branch's whole net change is where the branch landed: every line the net
    change adds is in place there, every line it deletes is no longer in place, and it has exactly the files
    the head has among those the net change touches. A squash of a branch that was never rebased counts, and
    so do a stacked branch squashed before its base branch was merged, a release merge, and a `git pull`
    merge. Where a commit fails to hold the net
    change only on lines whose text repeats in the file (git can pair equal lines one way when it builds the
    squash and another way in these diffs, as when the branch deletes one of two equal lines next to a line main
    edited), it holds the net change when its own step changes the number of copies of each such text as the net
    change does; only a text at most one branch commit touches (adds or deletes a line of it, a move included) and
    whose number of copies the net change changes (a move has none to compare) is counted this way, only when some
    other line of the net change is in place in that commit that its own step brought (a commit of main's own that
    adds the same text elsewhere carries none of the branch's change, even when an earlier squash of the branch
    put its other lines in place), and never at a merge commit, whose step also brings the other commits of the
    side it merges.
  - **Partial merges.** When the whole branch never landed, the newest 20 of its earlier commits are tried.
    Commits up to the newest one that landed are checked where they landed and only the rest against the tip,
    so a genuine orphan does not drag lines main edited after landing into the list. A branch with no net change
    "lands" at the merge-base; the same search then looks for a prefix of it that landed later (a squash of its
    first commits, without the commits that undid them), and when there is none but `git cherry` shows some of
    its commits in the baseline as separate patches (a change cherry-picked while the commit that undid it was
    left behind), it is checked against the tip.
  - **Commit check, in place.** The effects of each candidate that the branch head still shows must be
    reflected where the branch landed. At the landing commit each effect is checked in its own place: a line
    the commit added is missing when the head still has it there and the landing commit does not, and a line
    it deleted is missing when the head no longer has it there and the landing commit still does. A line main
    added, removed or changed on its own elsewhere — before the landing commit or in it, even on the next line
    (another PR's key in the same config file, a release merge, a `git pull` merge, a squash edited by hand,
    a shared `}`) — therefore neither hides nor flags a branch commit; a commit undone later in the branch is
    not reported; a commit that restores a value from the merge-base and was left out of the squash is, and so
    is one with several effects of which only some landed. A position identifies a line only while the lines
    around it say which one it is: git may have put main's edit on the branch's copy of a repeated line when it
    built the squash (a copied function, a duplicated block), and next to such a block it can pair even a unique
    line with another. So every finding stands only when the copies agree too (the landing commit, less what
    main added or removed before it, has fewer copies of an added line than what landed there, or more of a
    deleted one); a unique line must also be in the landing commit as often as in what landed, before main's own
    copies are counted, and one the commit moved is judged by its position alone. Copies are counted only in a
    file the commit edited, never for a submodule pointer. What the commit before the landing commit gained or lost is main's own, unless another commit of
    the branch that changes the copies reached it (its own change all in place there): the finding then stands
    (an earlier squash of the branch, a pick, later commits squashed before an earlier one). At the tip, where
    main's own edits are unknown, an added line or path the head still has must be present and a deleted one
    the head still lacks must be absent; a line a later branch commit rewrote or deleted is skipped.
  - **A first PR, GitHub's Update branch, then the PR that completes it.** After the branch merges main, the
    merge-base holds the first PR, so the whole branch lands at the second, and a line of the first PR that main
    edited in between is no longer in place there: every version so far listed the first PR's commit, #399's own
    symptom. A commit listed at the landing commit is now checked again, in place, where the branch up to each
    later first-parent merge of main into it landed, and at the main commit that merge brought in: in place at
    any of them, it had landed by then. Known limit: a commit that sets lines back to their merge-base values and never
    landed is cleared this way too, after a merge of main. This holds when the author pushed another commit before pressing Update
    branch, the first PR left part of the branch out, or main edited the first PR's line before the merge and
    the merge kept the branch's side. `bounded.py`'s new companion `bounded_sync.py` builds these shapes.
  - **Moves are not judged.** Rounds of this change that followed files across moves, or looked for more kinds
    of move, each broke answers that were right. Every file is read by its path (the maintainer's decisions of
    2026-11-01 and 2026-11-02). Since the fork point a move counts when git's rename detection finds one inside a
    commit of the branch the baseline lacks, one in any non-merge commit with its old or new name a path such a
    commit touched, or one with such a name inside a merge on the branch's first-parent line. Then the answer is 0
    when the tip has exactly what the head has at every path a candidate touched and both names of every such move;
    when every such move is main's own and came after every landing commit used, with nothing checked at the tip,
    the check runs as usual; otherwise the helper exits 4 with "a file the branch touched was moved or renamed (in
    <commit>)", which idd-close prints as a note and goes on. Known limits, read by path, which can give a false clean
    or a false listing: a copy; a file moved with another put at its old name, or onto a name that exists; a directory
    main renamed under a file the branch added; a move and rewrite in one commit; a move over two commits; a move inside a merge off the
    branch's first-parent line; a main move before the fork of a commit reached only through a merge's second parent. A merge that spans main's separate deletion and addition reads as one move (exit 4).
  - **No merges.** Every comparison is a two-way `git diff` with every setting that shapes its output fixed on
    the command line (the output indicators, no context lines between hunks, `GIT_DIFF_OPTS` unset, no external diff, no textconv,
    `--text`, no rename detection, myers with the
    indent heuristic, fixed prefixes, quoted names, no color, no order file, short submodule lines; git's own
    messages discarded), or a plain read of a tree or blob. Every git call runs with no hooks
    (`core.hooksPath=/dev/null`; for a hook defined in the configuration, git 2.54 and later,
    `hook.post-index-change.enabled=false` on git 2.55 and every hook the configuration binds to
    `post-index-change` turned off by its own name, which is all git 2.54 reads; writing the scratch index below
    would otherwise run `post-index-change`)
    and with `core.precomposeUnicode` off: the paths the helper passes are git's own
    listings, byte for byte, and with it on (macOS's default) a name stored in NFD matched nothing, so a branch
    that never landed read as landed. Above 64 KB of paths, two trees
    holding only the listed files are written to a temporary object store and compared (every listed entry must
    reach those trees, or the read fails rather than skip one; no split index; the repository's own object
    directory quoted in the alternates list): nothing is written into the repository, though git may
    refresh the timestamp of a tree it already has. Nothing runs `git merge-tree`, so no merge driver or attribute can
    steer the answer. The helper needs git 2.30 or later (`rev-parse --end-of-options`, as 3.5.0 did). Earlier drafts of this change used `merge-tree`: a three-way merge
    conflicts when two edits merely sit on adjacent lines, and those drafts read such a conflict either as
    "not landed" (a false orphan) or as "landed" (a dropped commit missed).
  - **Specification and exhaustive check.** `scripts/tests/merge-completeness/SPEC.md` defines the right
    answer (a branch commit is an orphan when an effect the head still shows is missing from what main
    received), a decision table, and the only deviations allowed; `bounded.py` runs the helper on every
    history of a small world (branches of up to two commits, and samples of three-commit branches) and checks
    each answer against the definition. Main can also receive the commits in a squash carrying an edit of its
    own, through a merge of a side branch carrying another PR, or in two squashes (an earlier PR of the branch,
    then the one that completes it; the branch landed at the first after which main holds its net change); edits
    can sit on adjacent lines; a commit can have two effects; main can edit the branch's own lines. Its slots are separated by distinct lines, so
    repeated lines and renames are covered by fixtures and by fuzz runs on real `git merge --squash` histories
    of repetition-prone code lines. In the runs SPEC.md's Results lists (round 20 reran `plain` in full and
    samples of two other modes on the final reading) no case is unexplained; the answers that still
    differ from the definition come from the tip check and from the classes no check that reads trees can tell
    apart (SPEC.md lists them with counts).
  - **Reading.** Everything runs from the repository's top level, in the C locale, with pipefail. The two-way
    diffs keep only the paths they were asked about (a pathspec also matches files under a directory of that
    name) and give up rather than guess when their output holds anything unexpected. At the tip each side's
    tree is read with one `ls-tree -r -z` and matched by exact path, each distinct blob is read once, and
    patches come from `diff-tree --text --ignore-submodules=none --no-renames`. Lines are compared as text (awk compared two lines that look like numbers
    as numbers, and `1`, `01` and `1.0` counted as copies of one line). Diff drivers, textconv, color,
    `binary`/`-diff` attributes, `submodule.<name>.ignore`, and non-ASCII, non-UTF-8, quoted or CR-containing
    names (or a newline in a name elsewhere in the tree) cannot hide a line, and submodule pointers compare as
    `Subproject commit <oid>`. Commit subjects and refs are printed in double quotes, with control bytes, C1
    controls, the invisible, bidi and format characters the helper lists, and the marks that look like a double
    quote it lists (curly, fullwidth, double prime and others) replaced by `?`; `\`, `"`, `$` and backticks
    escaped; no signature checks. `GIT_CONFIG` and an inherited `GIT_CONFIG_PARAMETERS` are unset, so the
    checks below read the repository's own configuration. In a partial clone (`extensions.partialClone`, a
    promisor remote, which is what `git clone --filter` writes, or a remote with a partial clone filter) a
    missing blob is not fetched into the repository: git 2.45 or newer
    reports it unreadable (exit 4), and when `git cherry` or looking for moves fails for that reason the
    message says the clone is partial; git before 2.45 cannot be told not to fetch, so in a partial clone the
    check stops before reading anything (exit 4). With no merge-base (a shallow clone, unrelated histories)
    no move is looked for and the head's content already at the tip still answers 0.
  - **The gate's path no longer depends on the shell.** Step 1.55 called the helper through an unbraced
    `$CLAUDE_PLUGIN_ROOT`, which the skill runtime does not substitute (the #401 class), so the call worked
    only when the shell happened to have that variable — #399 itself saw it return rc=3 on 2026-10-15 — and
    errored otherwise. It now uses `${CLAUDE_PLUGIN_ROOT}`; the other unbraced uses in `idd-close` are left to
    #401. idd-close prints the helper's output with `printf`, so zsh's `echo` cannot undo its escaping.
  - **Errors are not "clean".** Outside the landing step, a failed git or awk command, an unreadable object,
    a checked commit touching a path with a newline (or byte `\001`), a file a checked commit touched that a
    later commit deletes where git skipped its rename detection (the files that commit adds times the files it
    deletes pass 1,000,000, so whether the file moved cannot be told; a commit that replaces a thousand
    generated files is no error otherwise), a partial clone with git older than 2.45, or a temp dir whose path has a backslash or a
    newline exits 4
    with a `check-merge-completeness:`
    reason on stderr, which idd-close prints; nothing else reaches stderr. A failure inside the landing step falls back to the tip and is
    explained on exit 3.
  - Not effects at all (SPEC.md's definition): a file mode, a blank line, a final newline. Still not seen
    (only these): at the tip, an added line already elsewhere in the files the same commit touched, or a
    deleted line the branch head still has there; a move or copy
    git's rename detection does not record (the known limits above); content
    written by a merge commit on the branch; content that was already in main through another commit before
    this branch was merged (it counts as landed there), or that main itself completed later (a line a dropped
    commit deleted, which main then replaced); at the landing commit, a copy of a line next to an identical
    line, or next to an identical line another PR inserted (diff may pair the copies either way, so a copy
    that never landed, or a deletion that did not, can read as in place; 3.5.0 missed these at the tip too),
    or a line, unique or not, that main itself put elsewhere in the file in the landing step (a squash edited by
    hand), which the copy count cannot see, whether it counts a finding or the copies of a commit taken to hold
    the net change; a part of the branch that reached main before the landing commit in a form that leaves a line
    of its commits out of place (a squash edited by hand), whose copies then read as main's;
    with macOS awk, a binary edit that changes only bytes
    after a NUL; after a merge of main, a commit that set a line back to its merge-base value and never landed; a skipped rename detection where the merge carried the edit to a new name and the head and tip agree at the old one; a commit in a branch with no net change that set a line back to its merge-base value, when no
    prefix of the branch landed later (3.5.0, which compared the tip, listed some of these).
  - Listed although it landed: a commit whose line main itself edited, before landing or in the landing step,
    so that the landing commit holds the value from before the commit — the trees are those of a dropped
    commit (cherry-picking it would undo main's edit); a commit that landed in two pieces, part in a first PR
    and the rest in the PR that completes it after Update branch (a first squash edited by hand); and, with the
    right verdict, a commit that landed, was undone by a later commit that landed, and was then changed again by
    one that did not, or a commit that did not land whose line a later commit, which did not land either,
    rewrote. Not listed although it never reached main's first-parent line: a commit in place in a commit of
    another branch that both the branch and main merged (a merge of it passes for a merge of main).
  - Falls back to the tip, where lines main edited after landing can be flagged: a squash whose conflicts were
    resolved by hand, leaving one of the branch's own lines out of place; a landing commit that fails by position
    only on a repeated text that more than one branch commit touches, or that the net change only moves (one
    commit deletes one of two equal lines, another adds one); a landing in several steps (Rebase and merge, a
    squash into another branch that is then merged) whose last step fails by position on repeated text; a landing commit beyond 200 checks; a
    landed prefix followed by more than 20 commits that never landed; a branch with no net change some of
    whose commits were cherry-picked; a commit after the landed prefix that landed on its own, if main edited
    its lines afterwards; a `git pull` merge on main that brought the squash in through its second parent after
    that side edited the branch's lines; a stacked branch merged after its base branch when the base branch
    changed the stack's lines after the stack was cut. When nothing of the branch landed, the check is at the
    tip as well: the verdict (exit 3) is right, but the list can include, or miss, a commit whose text main
    added or removed on its own.
  - Timing, as CPU time on a shared machine at a load of 7 to 27: PR #408 about 8 s (3.5.0: 8 s, with its false
    orphans); a squash-landed 150-commit branch with a follow-up about 17 s (3.5.0: 9 s, with a false orphan);
    the same branch when its first commit moves the file stops at exit 4 after about 5 s, and a branch of 20
    commits that moves its file, squashed into a main that made 2000 commits of its own (50 of them renames)
    since the fork point, after about 1 s. Looking for moves costs one `git log` with rename detection over the commits since the fork point. Measured on rounds 13 to 15: a
    branch that never landed under 1 s, or about 9 s when main often edits its files; a never-landed 150-commit
    branch about 23 s (3.5.0: 7 s); in a repository with 100,000 files in one directory a never-landed branch
    about 8 s (3.5.0: under 1 s), and one that edits 3,000 of those files, past 64 KB of paths, about 34 s while main
    edits them 20 times: the landing walk makes at most 200 checks, each limited to the branch's paths (or to
    trees filtered to them, built once per revision), and the tip check reads each side's tree once.

### Added

- **Deletions and paths (#399).** 3.5.0 checked only added lines. A commit is now also reported when a line it
  deleted is still where the branch landed (the tip when it did not), or when a path it deleted is still there
  or an empty file it added is not: a dropped clean-up, a submodule removal that never landed, a deleted or
  added empty file (a rename that never landed is a move, exit 4). At the tip this brings a false report 3.5.0 did not have: a deleted line that
  main has elsewhere in the same files, or put back.
- **Test runner.** `scripts/run-all-tests.sh` reads a `timeout` file next to a suite's `test.sh` and uses the
  larger of it and `IDD_SUITE_TIMEOUT` (default 180 s). The merge-completeness suite uses about 7 minutes of CPU; it
  took 11 minutes of wall time on a Mac in run-all-tests after a reboot (round 22: 10 minutes at a load of 150),
  up to 3.5 hours on the same Mac at a load of 500 to 600 (round 20), and about two minutes on Linux (git 2.30, mawk). It asks for 3600 s; set
  `IDD_SUITE_TIMEOUT` higher on a machine that slow.

### Changed

- **What main did after the branch landed is out of scope (#399, decision A).** A revert or a later overwrite of
  the landed change is main's own history and is not reported. 3.5.0 reported a revert only after a
  multi-commit squash, as a side effect; after a single-commit squash, a merge commit or a rebase-merge it
  never did.
- The rc=3 list prints each subject in double quotes, escaped, followed by one line saying where the branch
  landed (or why the tip was used).

## [3.5.0] - 2026-10-20

### Added

- **`/idd-edit --correct` — wrong issue content is replaced in place, not followed by errata (#351)**
  An issue is the memory that later skills and sessions read. An error left in place and corrected by a later
  comment is still read and followed. `--correct` replaces one bounded region — a whole comment, or one
  `--section` (the only form for an issue body, `issue:<N>`) — after a preview and a confirmation (default NO).
  - **Archive first.** The prior text goes to `.claude/.idd/archive/edits/<backup-id>.md` before the PATCH. The
    archive is never tracked (written to `.git/info/exclude`, checked with `git check-ignore`; exit 7 otherwise),
    files are mode 0000, and `restore <backup-id>` puts a target back without printing the text. The archive is
    the copy Claude's tools cannot read, not the only copy: GitHub's edit history and temporary files also hold
    the old text (#378).
  - **Claude cannot read the archive.** A PreToolUse hook (`hooks/archive-read-guard.py`) denies Read / Grep /
    Glob / Edit / Write / NotebookEdit / Bash / PowerShell / Monitor calls that name the archive path, and recursive
    permission changes that could reach it. About 40–45 ms per tool call.
  - **Protected regions** (`check-correction`, exit 6): `Original text` / `**Original**` / `**Point i**` quotations must survive unchanged;
    `## Current Status` (idd-update) and `### Clarity Surface` (idd-clarify) are refused as targets, and a
    corrected section ends at either heading or at a thematic break, so it never swallows them. Only the invoking user's own content is corrected (see the author gate below); `--correct` has
    no `--override-user-content`.
  - The marker `<!-- idd:edit mode="correct" backup-id="…" -->` ends the replaced region and carries no path.
- `idd-verify`, `idd-diagnose` and `idd-reorganize` add `### Proposed Corrections` when their findings show a
  published statement is wrong: attended asks per entry, unattended only lists. They never edit the target.
- `rules/append-vs-modify.md`: category 8 `in-place-correction`; `verbatim-preserve` narrowed to `Original text`
  quotations and third-party content.

### Fixed (verify round 2, before release)

- **Own-content author gate**: a comment or issue body is correctable only when its author is the OWNER or
  the authenticated `gh` user; in an organization repository a maintainer's own comment is `MEMBER`. Round 3
  removed the bot pass (below); *round 8 removed the OWNER pass — only your own content (user decision
  2026-10-17)*. The same
  gate applies to issue-body targets (`issue:<N>`), checked against the issue author.
- **Security — multi-line `--body-file` content is ANSI-C quoted** in `parse-args` output. Before this fix the
  skill's `eval` executed continuation lines as shell commands; this affected every `/idd-edit` mode, not only
  `--correct`.
- `restore` refuses a symlinked archive or sidecar, an archive entry tracked by git, and an archive written for
  another repository (exit 2); `archive` writes a `<backup-id>.repo` sidecar naming the repository.
- `archive --from-file` goes through the #155 path gate.
- The archive root is the main worktree, so an archive written from a linked worktree survives
  `git worktree remove`.
- A thematic break ends a corrected section (round 4 reads it from the Markdown parser), so a correction cannot swallow the
  body's `## Current Status` block.
- Verbatim blocks are compared as multisets and recognised by exactly two labels, `Original text` and
  `**Original**` (*round 9 added a third, the reply template's `**Point i**`*).
- The read-guard hook matches the archive path as a shell word, so a quoted commit or comment message that
  mentions it is allowed, and it honours `~/.cache/idd/archive-read-guard.disabled` as an off switch. *(Round 18: no message is exempt any more — see below.)*

### Fixed (verify round 3, before release)

- **BREAKING for `--correct` only — a bot's comment is no longer correctable.** A review bot's words are a third
  party's; `--correct` refuses them (exit 4) and points to `/idd-comment --type errata`. `--append`, `--replace`
  and `--prepend-note` keep the bot pass. `idd-comment --type errata` now routes a bot's comment to a posted
  errata instead of a correction that idd-edit would refuse.
- A whole-comment `--correct` is checked for managed regions like a section is: dropping a `### Clarity Surface` or
  `## Current Status` block from the comment is refused (exit 6).
- Section boundaries skip code: a `# comment` or `---` inside a fenced or indented code block no longer ends the
  section early. Code ranges come from the pinned `markdown-it-py` 4.0.0, the parser gh-egress already requires;
  without it `section-replace`, `check-correction` and `compose-correction` refuse and change nothing (exit 8 since
  round 4).
- New `compose-correction` subcommand builds the body that is both previewed and written: the confirmation shows the
  full composed text, a replacement that repeats the target heading no longer prints it twice, and earlier
  correction markers in the section are kept before the new one.
- `--section` must be a heading line (`## Title`); anything else is refused (exit 2) in every mode.
- Both `gh api` fetches (before the preview, after confirmation) check the exit code: a failed fetch is reported as
  `fetch-failed` instead of comparing two empty files and archiving nothing. Refusals are bucketed
  (`section-not-found`, `check-failed`), and a declined preview deletes the working copies and is reported.
- `archive` and `restore` refuse when any directory on the archive path is a symlink, not only the entry itself.
- Test mode never runs `gh api user`; a value starting with `=` is escaped for zsh's `eval`; a `--correct` refusal
  no longer suggests `--override-user-content`.
- Docs: the author gate reads "the OWNER or you" in every skill and rule (*round 8: "you" only*); the archive lives in the clone that wrote
  it; `chmod 000` the archive file again after reading it; `idd-update` leaves out decisions an errata overturned;
  `idd-reorganize` separates superseded judgments from wrong statements; `idd-issue` multi-finding sends wrong
  body content to `--correct`; README lists the read-guard hook.

### Fixed (verify round 4, before release)

- **Section boundaries come from the Markdown parser.** A top-level heading (setext included — *changed in round 7: ATX headings only; `--correct` refuses a setext heading in its range*) or thematic break ends a
  section; nothing inside a code block or an HTML block does. The protection scan stays line by line, the way
  `idd-update` and `idd-clarify` find their headings, so an unclosed fence can no longer hide `## Current Status` from
  it, and a subsection of `### Clarity Surface` is protected too. `compose-correction` refuses (exit 6) a body whose
  text outside the corrected region would parse differently, which is what a replacement leaving a fence or an HTML
  comment open does.
- **Security — `parse-args` output survives `eval` exactly.** A NUL byte in `--body-file` is refused (exit 5); any value
  with a control character goes through ANSI-C quoting (a NUL used to cancel the escaping backslash under bash and let
  a `;` through); every `=` is escaped for zsh; the skill stops when the evaluation fails.
- Corrections keep every IDD marker in the replaced region (`idd:comment`, `idd:dashboard`, earlier `idd:edit`), once;
  a whole-comment correction must keep the comment's opening heading (`## Diagnosis` …); a line glued to an
  `Original text` quotation is refused; `--correct` without replacement text is refused.
- The egress gates run on the composed body before the preview, with the target's existing mentions attested
  (`existing-mentions`), so a body gh-egress would refuse is never archived. `idd-comment --type errata` posts the
  errata when the correction is refused.
- Working copies live in a private per-run directory; the body is composed again and compared with the preview before
  archiving; the target is read back after the write (a failed or different read is reported as unverified);
  a run where the user declined is told apart from a successful one (exit codes in round 5); `--replace --section` checks section-replace's exit code; a staging failure
  skips the target instead of ending the run.
- `archive` creates the entry and its sidecar exclusively; `archive` and `restore` refuse a nested git repository on
  the archive path, and `restore` refuses when the repository tracks anything under the archive path in any letter
  case. The read guard denies a recursive `chmod`/`chown` on the archive or a directory above it, and treats `-m` as a
  message only for git, gh, hg, jj and svn.
- `validate-target --correct` ignores `--override-user-content` and answers "unknown" (exit 1) when the gh user cannot
  be determined; a missing Markdown parser is exit 8 with its own refusal reason. The archive is an ignored directory, so
  `git clean -fdx` and `git clean -fdX` delete it, and so does `-x` or `-X` with a path (`git clean -fx .`); without
  `-d` and without a path, `git clean -fx` and `-fX` keep it. Since #407 the read guard denies a `git clean` with `-x` or `-X`
  when Claude runs it in a repository that holds the archive (a bare `git clean -fx` too: it deletes the archive when a file in the archive's directory is tracked); it cannot stop a person's own terminal. (This sentence said
  "`git clean -X` deletes it" until #407 corrected it.) The marker date's time zone is #406.

### Fixed (verify round 5, before release)

- **The path gate accepts the user's own temporary directory.** On macOS `$TMPDIR` is under `/var`, which the
  `--body-file`/`--from-file` gate refused as a system path, so round 4's private working directory made every
  `--correct` fail at the archive step after confirmation. Files strictly below the user's temp directory now pass
  (system and credential paths are still refused); a test runs the SKILL's own directory line with
  `TMPDIR=/var/tmp` and archives from it. idd-verify's note that `$TMPDIR` is refused is updated.
- **Exit codes no longer overlap.** 4 = refused or a write failed (gh's own PATCH errors now have their own bucket,
  so a failed write no longer ends with exit 0), 7 = written but not confirmed on read-back, 9 = declined; 2/3/5 stay
  argument errors from parse-args. `idd-comment --type errata` routes on them: it posts the errata when the
  correction did not happen, reports and posts nothing on 7 and 9, and posts the errata when the author cannot be
  determined.
- Non-ASCII text is emitted as UTF-8 byte escapes, so `eval` does not depend on the shell's locale (a Big5 trail byte
  `0x5C` read as a backslash under zsh). Tables are parsed as GFM tables; `## Current Status` owns the rest of the
  body; a replacement may not add a heading of the section's level or a thematic break, hide an Original text
  quotation in a code or HTML block, or introduce a `## Current Status…` variant. A dashboard comment keeps its
  marker on line 1, and the heading check reads past it. A marker inside a fenced example is neither carried nor
  counted. `--correct` with only whitespace and an invocation without a target are refused; `--last` reads every page.
- `archive` refuses a repository that tracks anything under the archive path; a sidecar that cannot be created for
  another reason is refused instead of retried. The read guard keeps the message exemption *(Round 18: no message is exempt any more — see below.)* for IDD's own posts
  (`bash …/gh-egress.sh … --body`) and `NAME=value` prefixes, scans message values that contain a redirection, and
  denies a recursive permission change on a directory above the repository. The unclosed `<details>` case is #409;
  the coverage of the verbatim labels is #410.

### Changed (round 6, before release)

- **The `--correct` flow runs in the helper.** `correct-prepare` (read, author gate, checks, composed preview, egress
  check), `correct-apply` (re-read, compare with the preview, archive, write through gh-egress, read back) and
  `correct-discard` replace the skill's shell steps; the skill only prepares, shows the preview and applies or
  discards. Four verify rounds kept finding defects in the shell version, which only string contracts covered; the
  new `scripts/tests/correct-flow` suite runs the helper's flow against a fake gh, with `TMPDIR` under `/var`
  (*it tests the helper's control flow, not its contract with the real gh — round 8 made the fake check the
  repository and added a write that lands before gh errors; still no live run, see task 11.6* — *live acceptance
  2026-10-17: two issue-body corrections of #351, tasks 11.6–11.7*). The
  archive is written in-process, so the working copy no longer passes through the `--from-file` gate.
- `idd-update` rebuilds Key Decisions on every run instead of only appending, so a corrected decision does not
  survive in the summary.
- `/idd-edit --correct` re-reads the target after confirmation and refuses when it changed since the preview.

### Fixed (round 7 — verify round 5 findings, before release)

- **A corrected section ends only at an ATX heading.** A paragraph line over `---` is a setext heading to the parser
  and a separator to a reader, so the two disagreed about where the section ends; a setext heading inside the
  section being corrected is now refused (exit 6). `--replace` keeps replacing through it.
- **A heading that occurs twice is refused** (exit 9, `section-ambiguous`) by `section-replace`, `check-correction`
  and `compose-correction`, instead of silently taking the first.
- **`correct-apply` takes the state prepare made.** `correct-prepare` prints `STATE=` (the digest of its state
  file); the skill keeps it and passes `--state`, and apply refuses a state file with another digest or a malformed
  field. (*Round 8: this guards against a mismatched WORK/STATE pair, not against a process running as the same
  user; what binds apply to the confirmed text is recomposing the preview. The skill did not print STATE at all
  until round 8.*) Apply also re-runs the author gate and the protected-region checks on the text fetched after confirmation
  (*round 8: before the re-fetch, on the previewed copy the re-fetch must equal*).
- Fetches take the API's JSON `body` exactly; the `--jq .body` form added a newline, so a comment without a final
  newline was compared and archived one byte off.
- A gh error on the write is followed by a read: unchanged → `write-failed` (exit 4); changed or unreadable →
  `unverified` (exit 7), since the write may have landed. Every archived result prints its backup id.
- `correct-prepare` checks the archive location before the preview and fetches before the author gate (an unreadable
  target is `fetch-failed`, not `author-unknown`); working directories left for more than a day are removed. The
  skill skips Step 1.5 for `--correct`. A whole-comment replacement that repeats the opening marker no longer
  duplicates it.
- The test-only `IDD_EDIT_HELPER_GH_USER` is honoured only together with the gh mock.
- `idd-diagnose` and `idd-reorganize` give the same reason as `idd-verify` for not writing corrections under
  `$TMPDIR` (the path gate now accepts it; the files may be gone by the time the user runs the command).

### Fixed (round 8 — verify round 6 findings, before release)

- **Step 1.6 hands its values to the next call.** The preview, the confirmation and the apply are separate tool
  calls, and shell variables do not survive them; Step 1.6 printed nothing, so every `--correct` reached apply with
  an empty `--work` and was recorded as refused. It now prints `WORK=`, `PREVIEW=` and `STATE=`, and the decline and
  confirm blocks take the printed values. `correct-flow` runs the skill's own Step 1.6 blocks in separate shells.
- **Bytes outside the corrected section are kept**: CRLF line endings and a missing final newline survive, and the
  read-back must equal the sent body byte for byte (an extra newline is `unverified`). A whole-comment correction
  keeps the original's top marker on line 1 wherever the replacement puts its copy.
- **Refused earlier, before the preview**: a replacement that is only the target heading (exit 2), one that adds a
  setext heading (`setext`, now its own reason instead of `protected`), and an archive directory that cannot be
  created. `correct-prepare` requires `--scrub-attested`; the skill resolves the tier per the privacy-scrubbing rule
  (enforce for a third-party repository) instead of defaulting to `warn`.
- `correct-apply` reads its state file once, runs the author and protected-region gates before the re-fetch (so the
  window between the re-fetch and the write holds no network round-trips), reports an error after the archive as
  `unverified` with the backup id, and tells a failed re-read from a changed target. A comment whose `body` is null
  or missing is a failed read.
- `idd-comment` no longer summarises a correction file that `/idd-edit` refused (exit 2, 3 or 5 — the path gate
  among them) into a public errata; it reports the argument error.
- **Known limitation** (user decision 2026-10-17): text that belongs to no heading — below an issue body's last
  `---`, such as the IC_R011 `**Source**` footnote — cannot be corrected in place; skills propose an errata for it (*round 9: `/idd-comment --type correction`, since
  an issue body has no comment id for an errata*).
  The writer side of the setext shape (`idd-update` Branch B) is #413.
- `correct-flow` checks the repository (a write aimed at another repository fails), lets a write land before gh
  errors, covers the apply-side gates, a malformed state field, stale working directories, CRLF and null bodies,
  and uses a private temp directory (two overlapping runs no longer fail each other).

### Fixed (round 9 — verify round 7 findings, before release)

- **The whole `/idd-edit` run lives in the helper.** Rounds 6 and 7 found the same defect twice: the skill was one
  bash script spanning the user's confirmation, but the preview and the write are separate tool calls, so the
  confirm block read `MODE`, `TARGET`, result arrays and a loop that a new call did not have — written as printed,
  it did nothing and exited 0; under zsh (the agent's shell) a `continue` outside a loop ended a successful write
  with exit 1; and the run's exit code, which idd-comment routes on, could report a refused correction as 0. The
  same applied to `--append`/`--replace`/`--prepend-note` after this branch. Every mode now runs as `run-start` →
  `prepare` → `apply` | `discard` → `finish`; the skill's blocks are one command each and carry only values an
  earlier block printed (`RUN`, `TARGET`, `SCRUB`, `STATE`); the exit code comes from `finish`. The new
  `scripts/tests/edit-run` runs the SKILL's own blocks one per fresh shell, with an empty environment, under zsh
  and bash; CI installs zsh. The round-8 two-shell test, which seeded the missing variables, is gone.
- `apply` in the existing modes also runs the author gate again and re-reads the target, refusing as
  `changed-since-preview` when it changed after the preview — before, an `--append` or `--replace` rebuilt from the
  previewed text overwrote an edit made in between (as in 3.4.0).
- The preview shows the diff from the current text as well as the new text; `apply` takes `--scrub-attested` only
  after the privacy self-review of the preview, at the run's tier.
- The reply template's `> **Point i**` quotation of a reviewer is protected like `Original text`; a setext heading
  is matched whole (text and underline) and counted; a whole-comment correction is checked after the copies of the
  top marker are dropped, and a replacement holding only that marker is empty; an unclosed block is
  `unclosed-block`, not `protected`; `correct-prepare` checks the archive after the author gate and leaves nothing
  in the repository for a refused target; a malformed state, an exception, or an abandoned run directory no longer
  leaves the wrong text behind or ends without a result.
- idd-comment passes `--repo` to `/idd-edit`, does not restate a correction that egress refused, and reads
  `--correction-file` only on the own-comment route. A refusal under `--correct` mentions `gh auth switch` for
  content written under another of your accounts (user decision 2026-10-17). Decision 1 (own content only) and the
  limitation for text under no heading are now in every skill, the rule file, both specs and design; errors in an
  issue body you did not open, or under no heading, are answered with `/idd-comment --type correction` (the
  errata type needs a comment id).

### Fixed (round 10 — verify round 8 findings, before release)

- **Every mode can be applied as the SKILL writes it.** The apply step passes `--state ""` for the modes without a
  STATE, and the helper took an empty value for a missing one: every confirmed `--append`, `--replace` and
  `--prepend-note` exited 2 and wrote nothing (fail-closed). An explicit empty value is now a value.
- **The SKILL names the plugin root as `${CLAUDE_PLUGIN_ROOT}`**, the only form Claude Code substitutes when it loads
  a plugin skill; the Bash tool has no such variable, so the unbraced form ran `/scripts/idd-edit-helper.py`. The
  rest of the plugin is #401. idd-comment's author routing is one literal command too.
- `edit-run` part B now runs every mode through the SKILL's own blocks with `${CLAUDE_PLUGIN_ROOT}` substituted
  as Claude Code does and no IDD variable in the environment: each mode confirmed, a quoted argument, `~` and
  `$HOME` body files, a batch of two, a half-done batch, a PICK, a decline and a refusal, under zsh and bash.
- `finish` counts a listed target nobody prepared (`not-prepared`) and an unresolved PICK (`not-picked`) as
  refusals; an exception after the write is `unverified`; no mode is a usage error (it ran as `--replace`); a
  mistyped STATE can be retried; a stricter attested tier is accepted; the run is found by its own path, not by
  the temp dir of the current call (sandboxed calls see another); a `--body-file` starting with `~` or `$HOME` is
  read from the home directory (single-quoted arguments do not expand it); the `restore` example single-quotes the
  backup id, which comes from GitHub; the refusal for someone else's issue body points to `--type correction`.

### Fixed (round 11 — verify round 9 findings, before release)

- **One source of truth for a run.** Values the agent copies between calls are confirmations of what `run-start`
  recorded, not new facts: `prepare` takes only a listed target or a comment chosen for an open PICK (`--pick N`,
  checked to be a comment of #N, settled by its own record — counting extra targets named the wrong #N or let a
  half-done run exit 0); a mismatched STATE is a retryable usage error; a stricter attested tier is the tier the
  write goes out at, `--correct` included (it used to write at prepare's tier); a run directory holds only what
  `run-start` writes (`run.json` passes the argument gates, `body.md` is not a link).
- `--correct` works when a run moves between a sandboxed and an unsandboxed call: the run hands its own text to
  `correct-prepare` instead of a path the current call's gate refuses.
- `restore --target` reads the correction marker itself and uses only a checked id with a local archive entry; the
  SKILL no longer pastes a GitHub-sourced id into a quoted command, which a `'` in a forged marker could break
  out of. `<REPO>` and `<TARGET>` are single-quoted and must match their shapes.
- Every bash block of the idd-edit SKILL is checked to read no shell variable (edit-run), not only the five steps
  part B runs. The read guard treats idd-edit's `--reason` as prose *(Round 18: no message is exempt any more.)*; the diff marks a last line without a newline;
  `$HOME//x` stays in the home directory; a duplicate PICK is listed once; a bot-opened issue body points to
  `--type correction`; an exception before the write is a refusal, not `unverified`; `--correct` apply reports an
  exception; gh's token store (`~/.config/gh`) is a refused body file; when `idd-edit-backup` belongs to someone
  else a per-user name, then a fresh private directory, is used.

### Fixed (round 12 — verify round 10 findings, before release)

- A quotation inside the corrected region is written back with its own bytes. The check compares quotations with
  line endings normalised, so a CRLF quotation (the web editor's) copied into an LF replacement passed it and came
  back as LF.
- A marker copy the replacement moves inside another HTML block (`<script>`, `<div>`) no longer stands in for the
  live marker, which is carried as its own block; every marker the body keeps is checked where it ends up.
- **Security — the SKILL's placeholders are single-quoted in every step.** A PICK's comment id comes from a GitHub
  listing; pasted into the double-quoted prepare / apply / discard / finish blocks, a `$(...)` in it ran before the
  helper checked anything. The listing prints each body as JSON (a newline in a body cannot forge a row), and the
  SKILL checks a value's shape before pasting it.
- A reply quoting user-pasted points (`type=reply` + `points-from=user-pasted`) in a private repository is checked
  and written at `warn`, the #272 floor, in every mode; every edit of such a reply used to be refused as `egress`.
- `run-start` refuses a `--scope` other than `whole-comment` in every mode (exit 3); `--append` / `--prepend-note`
  accepted any value and every later step then refused the run.
- The stale-run cleanup never removes the run it serves, and a recorded outcome keeps the run fresh: a run left a day
  before the user answered was deleted by its own next `prepare`.
- `restore --target` only looks up: it prints the checked `BACKUP_ID=` lines and writes nothing; the version is put
  back by `restore '<BACKUP_ID>'` after the user confirms it (which markers remain is GitHub text others can edit).
  Outside the git work tree it says so (exit 7).
- Credential paths are matched without regard to letter case (`~/.SSH` on macOS), and gh's token store is refused
  wherever gh may keep it (`GH_CONFIG_DIR`, `$XDG_CONFIG_HOME/gh`, `~/.config/gh`), the escape hatch included.
- A PICK whose comment cannot be read is `fetch-failed` and stays open; `#007` is `#7`; the preview diff breaks lines
  at `\n` only; the `--correct` marker's `date` is the local date (#406); the read guard's denial says how to pass a
  message that only mentions the archive path; `--correct` does not publish `--reason` (the SKILL, idd-comment and
  the proposed-correction commands no longer pass it).
- `references/usecase-routing.md` routes wrong content you wrote to `--correct` and others' to
  `/idd-comment --type errata`; the proposed-correction commands of idd-verify / idd-diagnose / idd-reorganize are
  single-quoted proposals whose arguments are rebuilt, not pasted.

### Fixed (round 13 — verify round 11 findings, before release)

- **The #272 floor is attested by the agent again.** Round 12 raised a user-pasted reply from `light` to `warn`
  inside the helper, which let new third-party text reach the remote without the #272 question. `prepare` now checks
  at `warn` and prints `FLOOR=272`, the SKILL asks the question (with a redact option), and `apply` refuses `light`
  for such a body (exit 2, retryable). *(Round 14: asked at every tier, and prepare prints no `SCRUB=` line.)*
- `restore --target` lists the versions this clone archived for the target (oldest first) and says whether each
  one's marker is still on the target: a `--replace` or a restore removes the marker, and the version was then
  unreachable. Only entries whose sidecar names the repository are listed.
- A prepared target never applied or discarded counts as declined (exit 9), not refused, so idd-comment does not
  post an errata for a preview the user abandoned.
- A CR-only quotation is written with LF (its lone `\r` would join the next line and the new text would join the
  quotation); the preview diff breaks lines at `\r\n`, `\r` or `\n`.
- A PICK whose comment cannot be read at any read stays open; PICK numbers are ASCII digits (`²` was a traceback);
  the sweep keeps the run's own `--correct` working copies; `emit-audit-marker` uses the local date too.
- The read guard skips a message value only when it is prose (has whitespace), so `git diff --no-index -m <archive>`
  is denied; its denial names the characters that still need a message file. *(Superseded in round 14: the skip is
  tied to message-taking subcommands instead, since a path can contain spaces; round 15 requires both. Round 18: no message is exempt any more.)*
- Quoting happens once, in idd-edit Step 1: the proposal skills pass their rebuilt arguments as typed, and
  idd-comment's delegation single-quotes its values. The PICK listing blanks U+2028 / U+2029 / U+0085, which JSON
  leaves raw; TARGETs are processed before PICKs; `run-start` notes that `--correct` does not publish `--reason`.

### Fixed (round 14 — verify round 12 findings, before release)

- **The #272 question is asked at every tier.** `prepare` prints `FLOOR=272` whenever the body quotes user-pasted
  points, not only in a `light` repository, and no longer prints a `SCRUB=warn` that the SKILL's copy-the-value rule
  would carry into `apply` without the question. The SKILL tracks the question as its own task (`reply_272_gate`)
  and offers redaction only for `--replace` *(round 15: in every mode, for the body file's text)*; standalone `correct-apply` refuses such a body at `light` before
  archiving.
- **Read guard** *(Round 18: no message is exempt any more.)*: a message flag is prose only for subcommands that take a message (`git commit`, `gh issue`/`pr`/
  `release`, …), so after `git diff -m` the next word is scanned even when the path contains spaces; an unquoted
  newline and a glued `&&`, `||`, `|` end a command. A one-word `git commit -m <text>` is allowed again. *(Round 15:
  one-word values are scanned again, and this round's tokenizer read `#` as a comment — see below.)* *(Round 18: no message is exempt any more — see below.)*
- `restore --target` refuses, as `restore <id>` does, a symlinked archive path or a repository that tracks archive
  entries, skips a sidecar that is not a regular file, and lists same-second versions in the order they were written.
- A PICK whose author read fails stays open too; issue numbers longer than eighteen digits are refused (exit 2, not a
  traceback; `#N` and `--pick` only); the PICK listing reads a null body as empty; a lone `\r` in the preview diff is shown as a line end;
  the report for `not-applied` says no write was made rather than that nothing was confirmed; the proposal skills and
  idd-comment write a quote inside a single-quoted value as `'\''` again.

### Fixed (round 15 — verify round 13 findings, before release)

- **Read guard: `#` hid everything after it.** Round 14's tokenizer (`shlex.shlex`) kept shlex's default comment
  character, so one unquoted `#` — a `# step` comment line, `--grep=#351`, an issue URL's `#issuecomment` — dropped
  the rest of the command, later lines and a `chmod -R` included, from both checks. `#` is text again, as it was
  with `shlex.split`. *(Round 17: comment text is scanned and only its quotes are ignored.)*
- The read guard *(round 18: no message is exempt any more)* skipped a message value only when it is prose (whitespace) **and** the subcommand takes a message,
  and not after a `--` (`git commit -- -m <path>` is a pathspec); `|&` and `&|` end a command, a backslash-newline
  joins lines, `git commit -am` counts as `-m` *(round 16: no longer — git reads `-Fm` as `-F m`)*, more pre-subcommand value options and message subcommands are known,
  and `env A=1 python3 <helper>` is recognised. A one-word message after `-m` is scanned again. *(Round 18: no message is exempt any more — see below.)*
- The #272 question asks about the text this edit adds, says declining only cancels the edit, and offers redaction
  of the body file in every mode; the SKILL orders it before the final confirmation and documents the PICK
  `author-unknown` retry and the lookup's exit-2 refusals; the not-applied spec wording, the path-gate spec sentence
  and the `--help` text match the code.

### Fixed (round 16 — verify round 14 findings, before release)

- **Read guard: a quote inside a comment hid the next line.** With `#` read as text (round 15), the apostrophe in a
  comment such as `# Let's fix the permissions` opened a quote that swallowed the following `chmod -R` (a gap
  45273ec had too). An unquoted `#` at the start of a word now begins a comment to the end of the line, as in the
  shell; `$#`, `${#x}` and `a#b` stay text. *(Round 17: the comment's text is no longer skipped — a `#` after
  `$(…)` or an escape, or inside a heredoc body, is not a comment in the shell.)* Backslashes are escapes except in PowerShell input, so IDD's own
  `'\''` parses as the shell reads it; an `&` is not a separator only right after a redirection operator; when the
  quotes cannot be balanced, every piece is scanned and the `chmod -R` check still sees its target. The read
  guard was checked against the rounds 11–14 bypass list (47 cases) and a shell-oracle corpus.
- `-am`-style flag clusters are scanned again: git reads `-Fm <x>` as `-F m`, so the next word is a path.
- The #272 question is also asked when the current body carries the reply marker, so a `--replace` that drops
  the marker no longer skips it.

### Fixed (round 17 — verify round 15 findings, before release)

- **Read guard: comment text and heredoc bodies are scanned again.** Round 16 skipped a comment to the end of the
  line, so a `#` the shell does not treat as a comment (`echo $(true)# x; chmod -R u+r .claude`, `foo\ #x`, `#351`
  inside a heredoc body that runs `$(cat <archive>)`) hid what followed it. Comment text and heredoc bodies
  (`<<[-]WORD` up to `WORD`) are now kept and scanned, with only their quotes and backslashes ignored, so they can
  neither hide a command nor open a quote that swallows one; misjudging either only scans more. PowerShell
  backslashes become path separators before any other rule; `(` and `)` separate words (`x=( a )\` + newline +
  `chmod`); `>|` is a redirection. On the round-15 reviewers' 12,000-command grid, checked against real bash and zsh
  with stub commands, no command the guard allows reads the archive or runs a `chmod -R` on it.
- `apply` checks the #272 floor against whichever prepared bodies exist, so a missing one cannot skip it.

### Fixed (round 18 — verify round 16 findings, before release)

- **The read guard fails closed (user decision 2026-10-18).** Rounds 12–16 each found a way past the guard that the
  round before had opened, all in the model of shell word splitting the guard needed to let a commit message or
  issue body that mentions the archive path through (round 17's own: a `#` comment on line 2 or later was not seen
  as one, and blanking a heredoc's escapes split `arch\ive` apart). That exemption is gone: every Bash /
  PowerShell command is read as flat text — quotes removed, escapes resolved — cut into path-like pieces, and any
  piece naming the archive denies the call, a message, comment or heredoc body included; such text goes in a file
  (`-F`, `--body-file`). A permission command, a recursive marker (`-R`, `--recursive`, or `find` / `xargs` / `fd`)
  and a word naming the archive or a directory above it anywhere in one command deny it too. The hook shrinks from
  ~380 to ~220 lines. Checked against real bash and zsh: the 47 known bypasses, the 12,000-command grid and a
  400-command grid of comments on later lines are all denied.

### Fixed (round 29 — verify round 27 findings, before release)

- Read guard: the extra PowerShell reading of a Bash command (which can only deny more) is switched on by any trace of
  `pwsh`/`powershell` in the text, however quoted or escaped; switching to PowerShell's recursive markers (`-r`, `%`)
  needs the exact program name (`pwsh`, `powershell`, with `-preview`, `-lts` or `.exe`) — round 28 matched any word
  starting with those letters, so `chmod -r powershell.log` was denied; the relative-path rule also gets the PowerShell reading, so `pwsh -c 'Get-Content
  arch`ive/…'` from inside `.claude/.idd` is denied.
- Limits 7 and 10 updated: a `cd` inside a sourced file or shell function; limit 10 narrowed to what is still open.

### Fixed (round 28 — verify round 26 findings, before release)

- Read guard: `pwsh`/`powershell` run from Bash (including `pwsh-preview`) is read as PowerShell for the literal path
  check and both permission rules, so a backtick escape (`` ch`mod ``, `` .i`dd ``) no longer hides a permission
  command or the archive path *(round 29: also in the relative-path rule; before that only the literal form)*; zsh's `zf_chmod`/`zf_chown`/`zf_chgrp` builtins count as permission commands; a
  dot-sourced or call-operator module-qualified cmdlet and a doubled separator count as a change of directory.
- Limit 7 also names bash `shopt -s autocd`.

### Fixed (round 27 — verify round 25 findings, before release)

- Read guard: only a module-qualified PowerShell cmdlet counts by its last segment (round 26 matched any path ending
  in `/cd`, so `chmod +x tools/cd` was denied in PowerShell); `pwsh`/`powershell` run from Bash is also read as
  PowerShell for this rule; zsh's `=chmod` (expanded to chmod's path) counts as `chmod` in every permission rule.
- The cost figures say how they were filtered (commands that test the guard itself are excluded; 107 without the
  filter).

### Fixed (round 26 — verify round 24 findings, before release)

- Read guard: a module-qualified PowerShell cmdlet (`Microsoft.PowerShell.Management\Set-Location`) counts as a change
  of directory again (round 25's whole-word match had dropped it); the relative-path rule also reads a symlinked
  working directory with symlinks resolved.
- The relocated-permission denial covers a working directory the guard cannot list and points searches to the Grep
  tool.
- Measured cost of the cd-plus-permission rule (user transcripts): 94 new denials near the archive — 62 in this
  repository (about 1.4% of its commands), 32 from working directories that no longer exist; 1,298 commands with both
  words, across 19 top-level directories, would be denied once those repositories hold an archive.
- Documented limits (the complete list, as in the spec and the hook):
  1. paths or flags assembled from variables, globs, brace expansion, `$'…'` escapes, eval, command substitution or tilde prefixes such as `~+`
  2. another program that changes modes (a `python -c` one-liner, for example)
  3. recursive permission changes run from a directory that is not near the archive (user decision 2026-10-18)
  4. a program option that changes directory before the permission command — `env -C`/`--chdir`, `sudo -D`, `make -C`, `git -C`, `uv --directory`, `pwsh -WorkingDirectory`, … (user decision 2026-10-19)
  5. a `.claude` named after an earlier `cd`, or split by a character outside `[\w./~+@%-]`, from a directory not near the archive
  6. a working directory under `.claude/` that is neither `.claude` nor inside `.claude/.idd` (a worktree), followed by a `cd`
  7. other ways to change directory: the zsh two-argument `cd`, an alias of `cd`, zsh `AUTO_CD` and bash `shopt -s autocd`, a `cd` inside a sourced file or a shell function, PowerShell's `SessionState.Path.SetLocation`
  8. a symlink named in the command
  9. a read without a permission change after a `cd` into the archive — it fails on mode 0000, except as root, which ignores the mode, and on Windows, where mode 0000 does not apply
  10. PowerShell's `.ForEach()` and comma arrays, and a pwsh run from Bash through a path the guard does not read as a program name (a quoted Windows path to `pwsh.exe`)

### Fixed (round 25 — verify round 23 findings, before release)

- Read guard: a symlinked working directory that points into `.claude/.idd` counts as inside it; change-of-directory
  words match only as whole words (`chmod +x tools/cd` is not a cd); the module docstring is a raw string — its `\w`
  made Python print a SyntaxWarning on every call, and under warnings-as-errors the hook could not start, which lets
  every call through.
- The relocated-permission denial says to leave `.claude/.idd` in a separate call and to pass message text from a file.
- Documented limits *(round 26: superseded by the complete list in the round-26 section above)* (user decision 2026-10-19): a program option that changes directory before the permission command
  (`env -C`, `sudo -D`, `make -C`, `git -C`, `uv --directory`, `pwsh -WorkingDirectory`, …), a `.claude` named after
  an earlier `cd` from a directory away from the archive, PowerShell reads with backslash paths run from Bash, and
  root.

### Fixed (round 24 — verify round 22 findings, before release)

- Read guard: rounds 20–23 kept missing ways to `cd` into the archive and then `chmod u+r` a file and read it (`cd -P
  archive`, `cd archive/.`, `cd ../archive`, a line continuation inside the word, backticks, zsh `chdir`, PowerShell
  `Set-Location`). By user decision, near the archive — or when the command names a `.claude/.idd` that holds one — a
  command with both a change-of-directory word and a permission command is denied, and any permission command run
  from inside `.claude/.idd` is too. The literal `cd archive` rule is gone. Cost: in a repository that holds the
  archive, any command with a `cd` (even `cd /tmp`) and a `chmod` is denied, such as `cd scripts && chmod +x run.sh`;
  write `chmod +x scripts/run.sh`, or run the chmod as a separate call.
- The relative-path rule matches each piece both as written and normalized, so `archive/.` no longer collapses into
  the bare word.
- The 5-second watchdog starts before any file-system access, and writes the deny before its stderr note.

### Fixed (round 23 — verify round 21 findings, before release)

- Read guard: each piece is POSIX-normalized before the relative-path rule, so `archive//edits/a.md`,
  `.claude/./.idd` and `attachments/../archive/…` no longer get a `chmod u+r` and `cat` through after a `cd`.
- A command that names a `.claude/.idd` directory holding the archive and then reaches below `archive/` is denied
  from any working directory (round 22 checked this only near the archive); the named directory is stat'ed only after
  the text has matched. `cd archive` counts *(round 24: replaced by the cd-plus-permission rule)*; a working directory merely under `.claude/` (a worktree) does not turn
  the rule on.
- A check that takes longer than 5 seconds denies the call (a timed-out hook would let it run). `onFailure: "block"`
  is not used: it would block every call when python3 is missing or the hook cannot start.
- `pwsh -c` / `powershell -c` from Bash use the PowerShell recursive markers and walkers.

### Fixed (round 22 — verify round 20 findings, before release)

- Read guard: round 21 stat'ed every path-like word of every command to find directories it names; a stuck mount (an
  evicted iCloud file, an unreachable network share) stalled the call until the hook timed out, after which Claude
  Code runs the call unguarded, and a literal mention of the archive waited for those stats. The words are no longer
  stat'ed: near the archive, a relative path that goes below `.claude/.idd/archive/` is denied when it lands there
  from the working directory, or when it starts with `archive/…` or `.idd/archive/…` and the working directory or a
  word of the command is a `.claude` or `.claude/.idd` directory — so a `cd` into a path with spaces or parentheses,
  or into `$(git rev-parse --show-toplevel)/.claude/.idd`, no longer gets a plain `chmod u+r` and `cat` through. The
  bare word `archive` (`spectra archive`, `grep archive`) no longer counts. The hook has a 10-second timeout. *(Round 23:
  pieces are normalized first, a named `.claude/.idd` holding the archive counts from anywhere, and a 5-second
  watchdog denies a stalled check.)*
- A stat error other than "not found" counts as an archive when deciding whether the working directory is near one,
  and a symlinked working directory is checked with its real path too.
- `%` and `foreach` count as walkers only in PowerShell; `bfs` and PowerShell `-Depth` count everywhere they apply.
- Path normalization uses POSIX rules on every platform, so the string match also works on Windows (untested there;
  the file-mode layer does not work on Windows).
- The permission denial names the unlistable-directory case and says to pass message text from a file; the read
  denial mentions relative paths.

### Fixed (round 21 — verify round 19 findings, before release)

- Read guard, recursive permission changes: round 20 still resolved targets when the working directory was outside
  the repository, and verify round 19 found seven ways past it (a spaced or parenthesised path glued to `>`, `;`,
  `&&`; a `cd` before `chmod`; `strip` eating a path's `)`; a folder the hook could not list). It also denied
  ordinary scripts in repositories without an archive (237 of 1,697 permission-related commands in real sessions,
  against 1 before). By user decision the check now runs only near the archive — inside a repository that holds it,
  in the folder directly above one, or where the working directory cannot be listed — and denies there whatever the
  target; elsewhere it is not checked (documented limit). Target resolution, shlex and the `$`/glob rule are gone.
- Paths in a command are also resolved against the working directory and against every existing directory the
  command names, so `cat archive/edits/a.md` or `chmod u+r ../archive/edits/a.md` from inside `.claude/.idd`, and
  `cd .claude/.idd && head archive/edits/a.md` from the repository, are denied. A joined path counts only when the
  archive directory it names exists, so a repository with `.claude/.idd` and an unrelated `archive/` folder is not.
  *(Round 22: replaced by a textual rule — the words of a command are no longer stat'ed.)*
- PowerShell `-r`/`-rec` abbreviations and the `%`/`foreach` aliases, and `gfind`/`gxargs`/`fdfind`, count as
  recursive markers.
- The permission denial says to run unrelated parts separately and to write file contents with the Write tool; the
  checking-error denial no longer tells the agent to turn the guard off.

### Fixed (round 20 — verify round 18 findings, before release)

*(Round 21: the "elsewhere" rule below was removed — recursive permission changes are now checked only near the
archive.)*

- Read guard, recursive permission changes: round 19 attributed the flag and target to the words after the permission
  command, which a glued `;` (`true;chmod -R u+r "<repo with a space>"`), an apostrophe in a comment that stops shlex,
  and a relative target after `cd .claude &&` all got past. The words are no longer attributed: inside a repository
  that holds the archive every recursive permission change is denied; elsewhere every word is checked and a command
  holding `$`, a backtick, a glob or brace character or unbalanced quotes is denied, `..` from a sibling repository
  and the folder that holds the repository included. PowerShell `-Recurse` and `ForEach-Object`, `gchmod`/`gchown`/
  `gchgrp`, a backtick+CRLF continuation and case-insensitive command names count; `-r` does not.
- An error while checking a well-formed call denies that call instead of allowing it; the denial texts give a working
  way out.

### Fixed (round 19 — verify round 17 findings, before release)

*(Rounds 20–21: the target rules below were replaced — the words are not attributed to commands, and recursive
permission changes are checked only near the archive.)*

- Read guard: a backslash-newline joins a path or a command name in the shell (`arch\` + newline + `ive`, `chm\` +
  newline + `od`); each command is now checked in two readings — continuations joined, and read as line breaks (a
  comment's `\` does not continue it) — escapes are scanned in pairs, and nested escapes (`bash -c` with a doubled
  backslash), `$'…'` quotes and PowerShell's backtick are resolved.
- The recursive-permission check reads a quoted or escaped target with a space as one word (`chmod -R u+r "My
  Repo"`), ignores letter case, refuses a target it cannot resolve (`"$PWD"`, `"$(pwd)"`, `"$(git rev-parse
  --show-toplevel)"`), knows `--rec…` abbreviations, and requires the flag and target to follow the permission
  command, so `grep -R chmod .` is a search again; it has its own denial text. The Monitor tool's command is checked
  too.
- The denial says the way out: leave the path out of the text, or write it with the Write tool and pass the file
  (`-F`, `--body-file`); a heredoc that names the path is denied too. IDD's own posts (idd-update, idd-verify,
  idd-close, …) that quote text naming the path get one denial and go through with `--body-file`.

### Changed

- **BREAKING (behavior) — `/idd-edit` exit codes for the existing modes** (`--append`, `--replace`,
  `--prepend-note`), compared with 3.4.0: declining the preview exits 9 (was 0); a gh write failure exits 4 (was
  0); a read-back that fails or differs exits 7 (new); a target whose author or body cannot be read is refused and
  the batch goes on (exit 4) — 3.4.0 stopped the whole batch with exit 1; a staging failure skips that target instead of ending the run; no target is
  exit 2 (was a silent 0). Callers that treat any non-zero exit as failure will now see one on a plain decline.
- **Backups of the existing modes moved** from `/tmp/idd-edit-backup/` to `idd-edit-backup/` under the user's
  temporary directory (on macOS under `/var/folders/…`; on Linux usually still `/tmp`, where a 0755 directory left
  by 3.4.0 is made private); `prepare` prints the path as `BACKUP=`, and the `--replace` marker's `backup=` now
  reads `idd-edit-backup/<file>` instead of a local absolute path. On macOS the 3.4.0 recovery command
  (`ls /tmp/idd-edit-backup/`) finds nothing for edits made with 3.5.0.
- Smaller changes to the existing modes: the new body is written byte for byte (no shell `echo`, which rewrote
  backslashes under zsh); the edit count in the report is real (it always read `edited: 0`); the egress gates also run before the
  preview; a bare `#` line ends a `--replace --section`; the privacy attestation follows the repository's tier
  (`light` private, `warn` own public, `enforce` third-party or unknown) instead of a fixed `warn`, with a
  redaction step under `enforce`; a target named twice is edited once; `#N --last` on an issue with no comments
  exits 2 and an unreadable comment list exits 1.
- `idd-update` regenerates Key Decisions from the current comments on its next run for every issue: a decision
  that no current comment backs — added by hand, summarised from chat, or from a deleted comment — is dropped, and
  the order and wording are re-derived each time.
- `/idd-comment --type errata` gained `--correction-file`, `--scope` and `--section` (a `--reason` is not passed on:
  `--correct` publishes no reason): on your own comment
  it needs a scope and `--correction-file` (the replacement), not `--body` alone. The errata template merges
  `### 錯在哪` and `### 正確內容` into `### 錯在哪與正確內容`.
- **BREAKING (behavior) — `/idd-comment --type errata`** on the invoking user's own comment now delegates to
  `/idd-edit --correct` and posts nothing; it no longer appends an errata comment plus a `--prepend-note`
  warning. When the correction is refused or its write fails it posts the errata comment instead and proposes a
  `--prepend-note` pointer on the original (not when its first non-blank line is an ATX heading or an IDD marker). On anyone else's
  comment — the repository OWNER's (when the OWNER is not the one running it) and a bot's included — it posts the
  errata comment only and leaves the target alone.
- **`--correct` corrects only your own content** (user decision 2026-10-17): the author must be the authenticated
  `gh` user. Earlier any OWNER content passed, so a collaborator with write access could rewrite the owner's words
  while the only archive stayed on the collaborator's machine.
- `/idd-edit --append`/`--replace`/`--prepend-note`: content written by the invoking `gh` user passes the author gate
  in every mode, not only `--correct` — a maintainer whose org association is `MEMBER` no longer needs
  `--override-user-content` for their own comments. These modes also attest the mentions the target already has
  (GitHub does not notify them again on an edit), so editing a comment that mentions someone is no longer refused
  at egress.
- `--replace --section` boundaries come from the Markdown parser: besides headings inside code or HTML blocks
  (ignored) and a repeated heading (reported as `REFUSED(section-ambiguous)`, and the run exits 4; exit 9 is the
  `section-replace` subcommand's own code), a target heading that only appears inside an HTML block is now
  `section-not-found`, and a heading indented one to three spaces ends the section.
- `--body-file` files strictly below the user's temporary directory pass the path gate in every mode. 3.4.0
  refused everything under `/var` (exit 5), which on macOS includes `$TMPDIR` (`/var/folders/…`).
- `--section` must be an ATX heading line (`## Title`) in every mode; any other value exits 2. 3.4.0 accepted any
  value, and `--append`/`--prepend-note` ignored `--section` altogether (`--append --section X` appended).
- A `--body-file` that contains a NUL byte is refused (exit 5) in every mode; 3.4.0 read it.
- gh's token store (`~/.config/gh`, which holds `hosts.yml`, and wherever `GH_CONFIG_DIR` or `XDG_CONFIG_HOME`
  puts it) is refused as a `--body-file` (exit 5) in every mode, the escape hatch included; 3.4.0 read it like any
  other file. Credential directories are matched without regard to letter case, under both `HOME` and the account's
  home directory, by the path as given and as resolved; system paths are matched without regard to case on the
  resolved path.
- The read guard denies any Bash / PowerShell / Monitor command that names `.claude/.idd/archive`, a commit
  message or issue body included (3.4.0 had no guard; within 3.5.0 earlier rounds exempted message values). Leave
  the path out of the text, or write it to a file with the Write tool and pass `git commit -F` / `gh … --body-file`.
  Recursive permission changes are checked only near the archive: when the working directory is inside a
  repository that holds it or is the folder directly above one, any command that contains a permission command
  (`chmod`, `chown`, `chgrp`, `chflags`, `setfacl`) and a recursive marker (`-R`, `--recursive`, or `find`/`xargs`/
  `fd`) is denied, whatever its target — `grep -R chmod .`, `cp -R a b && chmod +x b/run` and a heredoc that writes
  a script mentioning both included. Run the parts separately, write files with the Write tool, search with the Grep
  tool, pass message text from a file, or change the files without `-R`. The same holds when the working directory
  cannot be listed (a deleted directory, for example). From any other directory they are not checked.
- `--scope` other than `whole-comment` is refused at start (exit 3) in every mode; 3.4.0 ignored it for `--append`
  and `--prepend-note`.
- Editing a reply that quotes user-pasted points (`type=reply` + `points-from=user-pasted`) asks the #272 question in
  every mode and at every tier (`FLOOR=272` from prepare), and `apply` refuses `--scrub-attested light` for it
  (exit 2, retryable); 3.4.0 asked nothing (it attested `warn` unless the caller had set another tier).
- A target edited by someone else after the preview is refused as `changed-since-preview` (exit 4) in every mode,
  instead of being overwritten with the previewed text as in 3.4.0.

### Security

- **`parse-args` output was executed as shell commands, from 2.81.0 through 3.4.0, in every `/idd-edit` mode.**
  `parse-args` printed a multi-line `--body` or `--body-file` value raw, and the skill `eval`ed that output, so
  after the first word every word of the body ran under `eval` — the rest of the first line as a command, and each
  later line too — under `--append`, `--replace` and `--prepend-note` alike. Round 2 ANSI-C
  quotes such values, round 4 makes every value survive `eval` exactly (a NUL byte is refused, `=` is escaped for
  zsh), and round 9 removes the `eval`: the skill runs `run-start`, which parses the arguments in-process, and copies
  only the values it prints.

### Notes

- Live acceptance (2026-10-17, before release): from the main clone, `/idd-edit issue:351 --correct --section …`
  corrected two sections of #351's body (archives `issue-351-body-20261017T145233Z` and
  `issue-351-body-20261017T145544Z`); both read back equal, `finish` exited 0, the archive files are mode 0000 and
  ignored, and `restore --target issue:351` listed both checked ids against the real GitHub and wrote nothing
  (#351 comment 6235380442; tasks 11.6–11.7).

- After archiving the change, update the Purpose paragraph of `openspec/specs/append-vs-modify-discipline/spec.md`
  from 7 to 8 categories (Purpose is outside the delta).

## [3.4.0] - 2026-10-15

### Added

- **`idd_diagnosis_type` and `idd_actionability_verdict --diagnosis-type` (#383)** — the gate's type input. The
  type is the `### Type` of the latest trusted Diagnosis (OWNER / MEMBER / COLLABORATOR, the same comment the
  Complexity signal is read from); `none` when there is no trusted Diagnosis. Values: `bug`, `feature`,
  `refactor`, `docs`, `meeting`, `unknown`, `none`; out of domain is exit 2. Without the flag, or with any value
  but `meeting`, every verdict is unchanged — all three frozen corpora run both ways.

### Changed

- **`idd-diagnose` adopts a body `## Type: meeting` only from a repository member (#383).** Without a type label,
  a body declaration counts only when the issue author is OWNER / MEMBER / COLLABORATOR; otherwise, or when the
  association cannot be read, the type comes from content inference, which never yields `meeting`. Two or more
  IDD type labels count as none. An outside author who wants a meeting route asks a maintainer to add the label.
  The rule is an instruction the model follows; a code backstop and Diagnoses written before 3.4.0 are tracked
  in #397.
- **`idd-all` stops a code run whose Diagnosis turns `meeting` mid-run (#383).** Phase 4 (before verify) and
  Phase 5 (before the push) stop and say where the commits are; Phase 4 aborts only on a positive read and
  continues into verify when the type cannot be read.

### Fixed

- **A `meeting` issue is no longer withheld by the actionability gate as `complexity-unparseable` (#383)**
  `idd-diagnose`'s meeting branch (v2.93.0) emits no `Simple` / `Plan` / `Spectra` verdict by design, but the
  gate (3.1.0, #316) treated every non-tier `### Complexity` as a defect. Every meeting issue therefore stopped in
  `idd-all` Phase 2 and `idd-plan` Step 1 with "fix the Diagnosis", although the Diagnosis was correct.
  - **A diagnosed meeting drops only the Complexity signal.** `parking-lot` and `### Blocking` still withhold it;
    an issue with no trusted Diagnosis stays `complexity-missing` → undiagnosed, whatever its body says.
  - **The type comes from the trusted Diagnosis, never from labels or the issue body.** The body is editable by
    the issue author; verify rounds 1–4 resolved the type from it and found an author could switch off the
    Complexity signal after diagnosis, or make `idd-all` skip verify and the push after implement, and kept
    finding ways to hide a `## Type` from a markdown reader. That reader (`idd_issue_type`) was removed before
    release.
  - **`idd-diagnose` writes `meeting` only from a trusted source** (see Changed). The author filter says who
    posted a Diagnosis, not where its `### Type` came from, and `idd-all` runs `idd-diagnose` on every run.
  - **Consumers dispatch on `TYPE=meeting` before any tier.** `idd-all`: attended → meeting `/idd-plan`;
    unattended → stops at `diagnosed` with an Action item (`/idd-plan` or `/idd-close` — a plan is optional);
    never implement, verify, push or PR. In PR mode it returns to the default branch: the attachment manifest
    written by diagnose is committed on the Phase 0.5 branch, which is kept and not pushed, and an empty branch is
    deleted. The branch unwind, verify, push and report read the type from the trusted Diagnosis again; if Phase 4
    or Phase 5 finds a meeting Diagnosis that appeared after Phase 2 routed the issue as code work, the run stops
    without verifying or pushing and says where the commits are. Phase 6 prints a meeting report instead of
    claiming a verify and a PR; the report follows the route the run took and warns if the type changed. A
    non-meeting run gets no Action item unless it is unattended and lost its issue number or its type lookup. `idd-plan` writes the Meeting Plan.
    `idd-implement` refuses an actionable meeting with a meeting message. `idd-list` suggests `/idd-plan` or
    `/idd-close` (`planning`) and adds no group. Every gate block prints `TYPE=` on its machine line.
  - **`idd-update` reads `## Meeting Plan` as `planning`.**
  - **Not done, on purpose**: a `meeting` sentinel in `### Complexity` — a verdict the meeting spec forbids, and
    every existing meeting Diagnosis would need migrating.

## [3.3.0] - 2026-10-07

### Added

- **`scripts/check-existing-work.sh` — does a PR or a branch already address issue N? (#366)**
  `/idd-all #N` on an issue that an open PR already implements used to diagnose it and implement it again on a
  new `idd/N-*` branch; the duplication showed up at review or at `idd-close`. The only issue→PR lookup in the
  pipeline was `idd-close` Step 1.5, at the end. One helper now answers the question for every issue in one call
  (PR lists fetched once, `git fetch` plus remote-tracking refs for branches) and returns a verdict per issue:
  `blocked`, `resume`, `unknown` or `clear`.
  - **"References #N" has two levels.** A PR *declares* an issue when a line outside a fenced block starts with
    `Refs`, `Closes`, `Fixes` or `Resolves` and holds `#N`; it only *mentions* it otherwise. Run over the nine
    open PRs of one repo, five of the nine issues were only mentioned (under "Recorded, not changed"), so
    treating a mention as "someone is on it" would have stopped five issues. Only a declaration blocks.
  - **Evidence is a closed list, no content similarity**: E1 a declaring open PR (blocks; its own `idd/N-*`
    head is a resume), E2 an open PR that only mentions (shown), E3 a declaring merged PR while the issue is
    still OPEN (blocks, unless the issue was reopened after the merge), E4 a branch `idd/N` or `idd/N-*`
    (shown, verdict `resume`), E6 an unmerged commit with a `Refs #N` line (shown).
  - **Not done, on purpose**: a branch `<other-prefix>/N-*` (E5): multi-issue branch names such as
    `codex/119-124-…` yield only their first number, and a range cannot be told from a pair by name. A branch
    that survived a squash merge is `stale-merged` (its tip is the head commit of a merged PR) and is not
    evidence; in a squash-merging repo, branches of closed issues stay on `origin` with tips that are not
    ancestors of the default branch.
  - **A failed lookup or a list at its limit is `unknown`, never `clear`.** Starting skills print it and go on.
  - **Consumers**: `idd-all` (Step 0.5.1, before the PR-mode branch exists; resume checks out the existing
    branch), `idd-all-chain` (Step 0.4.1, before the cluster branch and manifest), `idd-implement`
    (Step 0.37; skipped when the caller passes `--existing-work-checked`) and `idd-diagnose` (Step 1.6: an
    `### Existing work` section in the Diagnosis; it reports and never stops). On `blocked` an attended run asks
    (continue on that PR / verify it with `idd-verify #N --pr P` / ignore); an unattended run skips that issue,
    carries on with the batch and adds a line to Phase 6 `## Action items (require human review)`.
  - `references/pr-issue-matching.md` is rewritten around this contract and its call-site table is complete
    (it now lists `idd-list`, whose private matcher does not follow the contract: #368).
  - **The default branch comes from GitHub** (`gh repo view`), not from the clone's `origin/HEAD`. Found by running the helper on a real clone whose `origin/HEAD` pointed at an old feature branch: every commit on the real default branch that carried `Refs #N` was reported as E6. `origin/HEAD` is now only the fallback when GitHub cannot be asked.
  - Tests: `scripts/tests/check-existing-work/` (53 assertions: a local bare origin and real git for branches and
    ancestry, a shimmed `gh`; each key decision was removed in turn and a named test failed; wiring assertions
    for all five consumers). Spectra change `add-existing-work-lookup`.

### Changed

- **`idd-close` Step 1.5 takes its open PRs from the helper.** The gate is unchanged: any open PR that
  references the issue (declaring or only mentioning, the run's own or another's) refuses the close. One
  behaviour is stricter: when the open PR list cannot be fetched or reaches its limit, it now refuses to close
  and says why. Before, a failing `gh pr list` left the list empty and the gate passed without a word. Step 1.55
  is not migrated; it needs merged PRs that only mention the issue and their head commits, which the helper
  does not report.
- **A lookup that observed nothing is never read as an answer.** Two paths did that before this release shipped
  (found by a security review of the PR). The four starting and diagnosing skills fell back to an empty string
  when the helper crashed; jq prints nothing for empty input, so `// "unknown"` never ran and the verdict came
  out empty, a value no row of the table covers. They now fall back to `{}`, which gives `unknown`. And
  `idd-close` Step 1.5 passed when `gh issue view` failed: the helper needs the issue's creation time to match
  PRs, so the issue had no evidence and an open PR declaring it was treated as absent. The gate now refuses in
  that case too. Both are covered by running each skill's own snippet in the `check-existing-work` suite.

### Known

- No version bump here: releasing is a separate decision, and `idd-all` and `idd-implement` carry the open
  actionability-gate work (#316) on the same branch.
- Whether the "starts with `Refs`/`Closes`/`Fixes`/`Resolves`" test fits PRs opened by other agents (Codex,
  Copilot) was not sampled. A miss reads a declaration as a mention, which blocks less, not more.
- The cost of the extra calls (two PR listings, one `gh issue view` per issue, a `git fetch`) was not measured.

## [3.2.0] - 2026-10-07

> Prepared as 3.1.0 on 2026-09-07 (PR #334); renumbered when it merged after 3.1.0 and 3.1.1.

### Added

- `idd-discuss`: selected human/AI conversation snapshots with original-message provenance,
  explicit publication, append-only history, stable topic/source IDs, local locking and uncertain
  mutation reconciliation. It does not claim global exactly-once or correct AI judgments. Refs #331.
- Shared bounded GraphQL Discussion search/read helpers, including paginated replies and explicit
  incomplete/error results. Offline fixtures exercise publication and API behavior without real posts.
- `gh-egress check`: reuse the existing privacy/mention gate without dispatch; all prior issue verbs
  retain their original behavior. Skill contract tests parse YAML with the CI-installed PyYAML 6.0.2.

### Security and operational prerequisite

- Refs #332: shared mention checks use maintained Markdown parsing rather than delimiter regexes.
  NUL body files are rejected before shell decoding, body arguments are parsed independently, and
  URL exemptions stop at the GFM less-than boundary. Entity-origin account characters are refused
  after source-aware decoding even when a prefix is attested. All egress now requires markdown-it-py 4.0.0 and linkify-it-py 2.0.3; install `scripts/requirements-egress.txt`. Missing or
  incompatible dependencies refuse dispatch. Existing users must install this prerequisite on update.
- Review repairs for #331 normalize rendered line endings, retain snapshot titles in protected bodies,
  and validate read/mutation response types before reporting complete evidence or posted writes.

### Changed

- `idd-ask` includes Discussions by default with `--corpus issues|discussions|all`, a combined
  top-N budget, precise citations and source interpretation rather than treating workflow state as truth.
  The existing issue search backend remains available under `--corpus issues`.

## [3.1.1] - 2026-10-07

> Prepared as 3.0.1 on 2026-10-02 (PR #358); renumbered when it merged after 3.1.0.

### Fixed — `--blocked-by` could not create a native dependency (#353)

- **Layer 1 called a mutation GitHub does not have.** Since 2.52.0 (#21) the native-dependency layer sent
  `addBlockedByDependency(input:{issueId, blockedByIssueId})`. GitHub's schema has `addBlockedBy(input:{issueId,
  blockingIssueId})` and nothing by the other name. Against today's schema that call can only fail, so as far as
  we can tell every `--blocked-by` and every `--bundle-mode ordered` run fell back to the body blockquote alone. The normative spec named the same mutation, which is why reviewing
  against the spec agreed with the bug.
- **The failure was invisible.** The call sent stderr to `/dev/null` and the warning hard-coded three causes
  (repo not enabled / API error / permission), none of them the real one. Layer 1 now captures GitHub's output
  and prints it verbatim on failure, and no longer guesses a cause.
- **An existing dependency is not a failure.** When the dependency is already there — the same target listed
  twice (`--blocked-by 50,50`), or the relationship created elsewhere — GitHub returns rc=1 with `Target issue
  has already been taken` and changes nothing (measured 2026-10-02). Layer 1 now reports that as already
  linked, without a warning, and prints GitHub's sentence as the evidence. Only that exact sentence counts; any
  other "has already been taken" still warns.
- **Layer 1 messages go to stderr.** The documented bundle orchestration runs the `--blocked-by` handler inside
  `CHILD_NUM=$(…)`, so a message Layer 1 printed on stdout would end up in `CHILD_NUM` and be passed to the next
  child as its `--blocked-by` value. Layer 2 and the `--parent` handler on the same path still print to stdout;
  that, and the other remaining defects of the handler, are tracked in #359.
- **The reference example no longer prints GitHub's reply.** `references/bundle-flags.md` shows the request
  captured into `GQL_OUT` and points to `SKILL.md` for the branches; the suite checks the example's shape.
- **Node IDs are bound with `-f`, not `-F`.** `-F` reads a local file for a value starting with `@`, and the
  failure branch now prints GitHub's output verbatim.
- **New suite `blocked-by-mutation`** runs the Layer 1 snippet from `SKILL.md` against a stub `gh` in four
  modes (success / already exists / another uniqueness failure / other error), plus two targets where the first
  fails and the second must still be attempted. It checks the request GitHub receives (mutation, field names,
  `-f` bindings, child → `issueId`), that every message stays off stdout, and
  that no live file names the old mutation outside a closed list of historical records. Each check has a
  positive control that breaks the snippet again and requires the check to fail.
- **Weekly live schema check.** `.github/workflows/live-schema.yml` runs the suite with `IDD_LIVE_GH=1` every
  Monday 01:00 UTC (09:00 Taipei) and on demand, introspecting GitHub's real `addBlockedBy` mutation, its input
  fields and its payload. A rename on GitHub's side does not come with a PR, so the PR suite cannot catch it;
  without `IDD_LIVE_GH=1` the suite prints SKIP rather than claiming the schema was checked. Introspection
  leaves out deprecated fields by default, so a deprecation fails the check too. GitHub disables scheduled
  workflows in a public repository after 60 days without repository activity; if that happens, re-enable the
  workflow from the Actions tab. The first run after merge is started by hand: `gh workflow run live-schema.yml`.
- **Issues created by 2.52.0–3.1.0 have only the body blockquote.** To add the native dependency to one of
  them, call `addBlockedBy` once per pair as shown in `references/bundle-flags.md` Layer 1. Re-running
  `idd-issue` would create a new child instead.

## [3.1.0] - 2026-10-07

Round 2 of the actionability gate (#298 → #316, PR #318). Round 1 shipped a shared
`### Complexity` parser with a **closed value domain** — exactly `Simple` / `Plan` /
`Spectra` / `SDD-warranted`, optionally ` via <source>` — plus a three-signal gate that
**no consumer called**. `/idd-verify --pr 318` returned FAIL with two CRITICALs: the gate
was unwired (CRITICAL-1), and the closed domain, checked against the repository's own
diagnosis corpus, would have wrongly refused **66 of 159** real values (CRITICAL-2) — a
41.5 % rejection rate, worse than the 29 % misroute rate of the truncating regex it
replaced. The producer's normal style is `**Plan** (decision-heavy at Finding 1)` and
`Spectra（opt-out → 直接 propose）`; only 28 % of values are a bare tier.

### Changed — `### Complexity` is read by prefix, deferral by vocabulary

- `idd_parse_complexity` now strips markdown decoration, requires the value to **begin
  with** a tier as a whole word (longest match first, so `Simpler` is not `Simple` and
  `SDD-warranted` is not a non-tier), and takes that word as the tier. Same-line rationale,
  parentheticals, em-dash notes and ` via <source>` suffixes are legal and ignored.
- The **entire first line** is then scanned for deferral vocabulary — `when triggered`,
  `parking lot`, `deferred`, `暫緩` (case-insensitive, hyphen/underscore tolerant). A hit
  is **exit 5** with stderr `deferral-marker: <raw>`; nothing is written to stdout, so the
  well-formed tier prefix cannot be routed on. `Simple via when triggered` — the suffix as
  an escape hatch (verify H3) — is caught. Only the first line is scanned: scanning the
  section would add two false positives on the corpus (#154 "remove *deferred* caveat",
  #137 "reuse `deferred` enum") and catch nothing.
- The reason vocabulary grows from four to **five**: `complexity-deferral-marker` is
  distinct from `complexity-unparseable` because the human response differs — a deferral
  is a legitimate state with nothing to repair; an unparseable value is a data defect.
  `idd_actionability_verdict` accepts `--complexity-exit 5`; the display group is *parked*.
- **Risk posture is stated, not implied**: the `parking-lot` label is the primary parked
  signal; the vocabulary is a high-precision, low-recall net kept deliberately small. A
  miss falls back to pre-#298 behaviour (label is the backstop); a false positive is a hard
  stop on real work. Adding a term requires corpus evidence of zero false positives.
  The vocabulary is explicitly **not** a closed enumeration — round 1 showed what happens
  when a heuristic is dressed as a domain.

### Added — the gate is wired, and the third signal has a reader

- `idd-list`, `idd-all`, `idd-implement`, `idd-plan` now **actually call**
  `idd_actionability_verdict` with all three signals, in one canonical shape documented in
  `references/actionability-gate.md`: paginated fetch of the latest Diagnosis comment,
  labels via `jq`, `### Blocking` via the helper, `set -euo pipefail`-safe conditional
  capture, and a verdict branch in which exit 2 (API misuse) is a FATAL in the consumer —
  never "not actionable". A drift-guard test greps all four SKILL.md files for that shape.
- New `idd_blocking_section <issue-body>` — first non-blank line of `### Blocking`, empty
  when the section is absent or holds idd-update's `- (none)` placeholder (also `none`,
  `n/a`, `-`, decorated). The fourth private awk that would otherwise have appeared.
- Shared, fence-aware section extractor: ``` and ~~~ fences are not sections (a template
  example quoted in prose no longer yields a value — verify H4); a section ends at the
  next same-or-higher heading; a deeper `####` line is never taken as the value.
- `idd-list` Step 5 gains a **Parked (not routable now)** group. The #84 blocked-state
  group — heading `Blocked (waiting on external):`, the all-blocked banner, the
  `X actionable, Y blocked` footer — is preserved verbatim and pinned by test; `, Z parked`
  is appended only when Z > 0.
- **Full-corpus regression**: `fixtures/corpus-complexity.json` freezes the first
  `### Complexity` line of all 159 diagnosed issues (snapshot 2026-08-15) with reviewed
  expectations — 149 routable (Plan 69 / Simple 41 / Spectra 39), 9 deferral, 1 missing
  (#273), 0 unparseable. "Zero migration" is now a falsifiable assertion, not a claim.

### Fixed — verify #318 HIGH findings

- `idd_actionability_verdict` with a value-less flag (`--parking-label` as the last arg)
  spun forever: `shift 2` on one remaining argument fails without shifting. Now a named
  exit-2 error; the test bounds every such call with a bash-only timeout so a regression
  reads as a failure, not a hung suite.
- Consumer snippets fetched the latest Diagnosis with `gh issue view --json comments`,
  which returns only the **oldest 100** — on a long issue the latest diagnosis is exactly
  the one dropped (#295's family). All four now paginate through the REST endpoint.
- Consumer snippets used bare `TIER=$(idd_parse_complexity …)`, which under `set -e`
  aborts the whole listing on the first non-routable issue — the contract's own "SHALL
  NOT abort the enclosing listing" broken by its own example. Conditional capture
  throughout; an integration test runs the shape under `bash -euo pipefail`.
- `idd-diagnose` no longer declares a closed value domain for the field; it now says
  "write the tier clearly, rationale welcome; deferral goes on the label".

### Round 3 — the same failure shape, caught on the third signal

`/idd-verify --pr 318` on round 2 returned FAIL (6 blocking). Every lens measured the new
`idd_blocking_section` against the repository's real issue bodies and got the same number:
of 55 `### Blocking` sections, 48 are semantically empty and **31 were judged live
blockers** — the reader anchored the none-placeholder to the whole line while the producer's
style is `- (none — 可動)`, `- (none) — closed`, `（無）`. The one open issue carrying the
section was **#316 itself**, so the change could not have been applied to its own tracking
issue. The Devil's Advocate additionally ran the gate over the live open backlog: 2
actionable, 1 blocked (the misjudgement), **11 "parked"** — all eleven merely undiagnosed.

- `idd_blocking_section` now reads the section **per bullet** (any non-placeholder bullet is a
  blocker, so `- (none)` followed by `- 等 …` is no longer swallowed) and recognises a
  placeholder by its **leading token** (`none` · `n/a` · `無`, optionally bulleted, decorated,
  parenthesised, followed by end-of-line / closing paren / separator). Frozen against
  `fixtures/corpus-blocking.json` (55 rows, hand-reviewed): 0 FP / 0 FN. Two other candidate
  rules were measured there and rejected — one cleared every real blocker, one left 20 false
  positives. Whether the field should be regex-read at all is #336.
  *Errata: "0 FP / 0 FN" over-claimed — restated in Round 4 below (54/55, #1 an accepted
  false positive, 54/55 CLOSED); the two rejected rules' counts are re-stated on one
  denominator in Round 5.*
- A trailing `\r` is stripped before either reader judges a line: GitHub's web textarea
  submits CRLF, and awk's default FS counted a bare `\r` as a value (`Simple` → exit 3 with an
  empty surfaced line; a CRLF blocker → dropped).
- `idd_actionability_group` gains **`undiagnosed`** and `idd-list` a *Needs diagnosis (N):*
  group that keeps `→ /idd-diagnose #N`. *Parked* is now exactly the set `--parked` reviews.
  Spec R6 amended accordingly.
- `idd-implement` runs the gate at **Step 0.35** — before tree-lock, branch creation and the
  Implementation Plan comment. Round 2 had it at Step 2.5, so a human-parked issue received a
  public comment before being told it was parked. The contract now says "gate SHALL precede
  any egress or branch creation" and a test pins the line order.
- The producer prohibition is scoped ("on the issue it is diagnosing"); `blocker:infeasible`
  / `blocker:waiting` — never created in any repo — are retired from `idd-issue` and, via a
  spec delta, from the live `idd-ic-r011-checkpoint` spec, which had still MUSTed them.
- Canonical call shape hardened: issue numbers digit-checked before entering a REST path;
  Diagnosis comments trusted only from OWNER / MEMBER / COLLABORATOR; surfaced raw values
  stripped of C0 control characters and stated to be data, never instructions; `jq` /
  `python3` pre-approved in `allowed-tools`. `idd-all`'s Layer V scan and Phase 3b.1
  fallback paginate; `idd-list` reuses its bulk fetch (paginating only at ≥ 100 comments),
  skips the gate for non-open issues, and survives a fetch failure per row.
- Drift guard widened: verdict conditional-capture shape, the `REASONS=` branch and the
  `FATAL … misuse` branch are pinned in all four consumers — round 2 stayed green with a bare
  capture or an ignored verdict. `rules/sdd-integration.md` no longer carries a parallel
  bare-token parse narrative. Row 905 now really emits a `- [~]` Strategy item.

Codex was absent on that verify (usage limit); the Devil's Advocate carried the oracle role.

### Round 4 — repair the regressions, bring the claims down to the evidence

The round-3 verify (again 5-of-6; Codex still rate-limited) returned FAIL. Round 3's six
repairs are real — every lens re-measured them live — but round 3 had introduced its own
regressions and over-claimed what the new corpus proved. The Devil's Advocate's ruling,
followed here: fix correctness and honesty, not coverage; do not add another character class,
do not demote the signal mid-verify.

- **idd-implement** Step 2.5 consumed the gate's variables set ~280 lines and several Bash
  calls earlier and forbade re-running — the same cross-block break the same commit had fixed
  in idd-all. It now checks `${VEXIT:-}` and re-runs the Step 0.35 block with the same helper.
  *Errata: the "re-run" was an `echo` — corrected in Round 5, and its copies pinned byte for
  byte in Round 6.*
- **The gate prints its verdict** in all four consumers and the canonical shape. A block that
  only assigned `$VEXIT` showed a parked issue to the executing model as a clean, silent exit 0.
- **idd-list** guarded with the listing-wide `--state` flag, so `--state all` marked every
  issue `skipped` and Suggested-next vanished (a regression against `main`). Now per-issue
  `.state == "OPEN"`; `skipped` rows keep the phase × PR matrix.
- **Locale**: the placeholder rule had multibyte separators inside a bracket expression; under
  `LC_ALL=C` it flipped both directions and the suite itself failed three assertions. Rewritten
  as alternations; the test runs it under `LC_ALL=C`.
- **Unclosed fence**: one stray ``` above `### Blocking` swallowed the section (live #290),
  which would read a real blocker as "none". Unbalanced fences now disable fence tracking for
  that body; balanced fenced examples are still skipped.
  *Errata: false and reverted — see Round 5. A balanced ``` block containing a `~~~` line
  counts odd, so its fenced template was read as the section.*
- **C0 / DEL scrubbing** lives in the helper's outputs (round 3 only described it, and the
  described set omitted `\r`); `idd_actionability_group ""` is exit 2, not a quiet *parked*.
- **Claims**: "0 FP / 0 FN on 55 frozen sections" is now "54/55 agree with the hand review,
  #1 an accepted false positive, 54/55 CLOSED issues the gate never evaluates, extractor
  covered because each row carries its original body". #336's acceptance bar is the semantic
  truth (48 / 7), not the fixture. The accepted-miss list is a rule in both directions; the
  two rejected placeholder regexes are recorded with their FP/FN counts.
- Hygiene from the report: idd-plan gains `allowed-tools`; idd-all's Layer-V sub-issue scan
  digit-checks and author-filters; routing tables' rows carry all three keys (*errata: idd-plan's
  Simple row did not — corrected in Round 5*); `REASONS` reset
  on the actionable path; spec delta loses its `respectively`, nested backticks and a
  mis-attributed `@trace`; cluster-path coverage (first issue only — pre-existing) is stated
  in the contract and tracked in #340.

### Round 5 — revert two unmeasured widenings, delimit the printed verdict

The round-4 verify — the first 6-of-6 run, Codex present — returned FAIL. Round 3's repairs
held (11 of 15 real, 4 half-done), but two of round 4's three changes to the shared reader had
**no measured need** and both opened the fail-open direction: on the 55-row corpus with bodies
and on all 19 open issues, the round-3 and round-4 readers give identical verdicts. The
Devil's Advocate's ruling, replicated by the coordinator: revert, do not refine.

- **Fence heuristic reverted.** "Odd marker count → stop tracking fences for this body" read a
  fenced template as the real section whenever a closed ``` block contained a `~~~` line, or
  a fenced example was followed by one stray opener; a human deferral (`Plan when triggered`)
  then routed as `Simple`. Its motivating instance, #290, got the same gate verdict either way,
  and CommonMark — what GitHub renders — shows #290's `### Blocking` as code. The "still open
  at EOF" variant was measured on the same shapes and failed one of them. Fences follow
  CommonMark's two visibility rules: a fenced example is never a section, an unclosed fence
  runs to the end of the body (detecting such bodies is #336's). The line-based reader's three
  remaining departures from CommonMark — fence length, indentation, a closer with trailing
  text — are listed with their direction and pinned as documented divergences; none occurs in
  407 live documents.
  *Errata: "three" was not the whole list — Round 6 added four (D4–D7) plus a tab case under
  D2, Round 7 five more (D8–D12); the list is now stated as known, not exhaustive.*
- **`.` / `。` removed from the placeholder terminators.** `- None. Waiting on X` and
  `- 無。等 #99 merge` read as "no blocker"; no corpus row needed the full stop, and the spec
  never authorised it. The bare `- None.` now reads as a blocker (fail-closed, pinned).
- **Change gate** (closed list; *errata: withdrawn in Round 6 — form (c) would have admitted
  two fail-opens*): a change to the placeholder or section rules (a) flips at
  least one measured corpus row, named in the commit, (b) is a revert, or (c) removes an
  execution-environment dependence a pinned test demonstrates, leaving every corpus row
  unchanged. Recorded in the helper, the reference and the spec. The `LC_ALL=C` pin below is
  form (c); a two-form gate would have refused it.
- **The gate prints in two parts**: a machine line of closed-vocabulary fields, then the
  third-party raw text inside `raw<<<` … `>>>raw`, every line indented. Round 4 glued the raws
  onto the verdict line, where a blocker bullet could carry a look-alike `gate #77: VEXIT=0`
  and instruction-shaped prose reached the model's only channel undelimited.
- **idd-implement Step 2.5 actually re-runs the gate**: the Step 0.35 block is repeated there
  verbatim, and routing reads the line printed in that step. Round 4's "re-run" was an `echo`
  with the real action in a trailing comment. *Errata: "verbatim" was guarded only by two
  occurrence counts — pinned byte for byte in Round 6.*
- **Locale, properly**: the reader's greps pin `LC_ALL=C` — `[[:space:]]` still classified
  U+3000 differently per locale (`- none　` empty under UTF-8, a blocker under C). The test now
  compares the two locales on one input. *Errata: only the two placeholder greps were pinned,
  the test compared equality rather than value, and production runs a ugrep shell function that
  ignores `LC_ALL` — see Round 6.*
- **Corpus claims are test-locked**: rows carry `semantic_empty`; the suite asserts 48/7
  semantically, disagreement set exactly {#1}, 54 CLOSED, and frozen `section` == extractor
  output for every body. #290's row records what CommonMark renders (empty section).
- `idd-list`: `GROUP=$(idd_actionability_group …) || GROUP=error` (the new exit 2 no longer
  ends the listing under `set -e`); Step 5's closed enumeration names `skipped`; every Step 3.7
  error exit prints why; the body is read under its own guard; label names are no longer
  claimed to pass through the helper's scrub.
- Helper: the group misuse message is scrubbed too (*errata: the verdict's five were not —
  Round 6*); the scrub's comment says what it does not
  do (bidi, zero-width, C1, prose). `idd-all`'s sub-issue digit check precedes the first `gh`
  call. `idd-plan`'s Simple row carries three keys. The `--json …comments` drift guard, which
  matched nothing in round 4, is replaced and self-tested against the round-3 line.
- Honesty: "widening the bullet class was measured" is restated as the design judgment it is
  (the corpus is insensitive, 0/55); the rejected regexes' counts share one denominator (the
  semantic review: 0 FP / 7 FN and 21 FP / 0 FN); `31 of the 47` → `31 of the 48` (*errata: 30
  — the round-2 reader on the original bodies; see Round 6*); the
  "11 of 14" backlog figure is dated as measured before this change's own follow-ups; the
  spec delta keeps an updated `@trace` instead of deleting the live one at archive time.

### Round 6 — every sentence backed by a test or a measurement

The round-5 verify (6-of-6) returned FAIL. Round 5's reverts were correct and complete: rounds
3, 4 and 5 give identical verdicts on the corpus, on 407 live documents and on the 47 issues
open on 2026-10-05. What failed was what round 5 wrote about itself — six closed or universal
claims — and the change gate's premise. The Devil's Advocate's principle, followed here: no new
universal or closed empirical claim; apart from two `command` prefixes, no change to reader
semantics.

- **The gate block's copies are compared byte for byte.** idd-implement Step 0.35 and Step 2.5,
  idd-plan and idd-all (after `$N`→`$NUMBER`) carry the same block, and routing reads the
  Step 2.5 copy. Round 5 guarded them with two occurrence counts; six edits to Step 2.5 alone —
  dropping the author filter, the digit check, the raw-block `sed`, hard-coding a signal — left
  the suite green. One canonical script is #370.
- **Fence divergences are known, not exhaustive.** Added and pinned: a tab-indented opener
  (fail-open), an opener whose info string contains a backtick (fail-open), a closer indented
  four or more spaces inside a fence (either direction), a fence opened on a list-item line
  (fail-open), an HTML comment holding a fake `### Blocking` (either direction); a fence inside
  a blockquote is pinned as *not* a divergence. Each was measured against markdown_it. The
  measured basis is stated: 0 / 217 sections disagree on the live snapshot.
- **Locale, narrowed to what holds.** Only the placeholder rule is environment-independent:
  its two greps run as `LC_ALL=C command grep` (`command` because Claude Code's zsh defines
  `grep` as a ugrep function that ignores `LC_ALL`). The test pins the value, `- none　` is a
  blocker, under both locales and under a shadowing `grep` function, with a precondition that
  the UTF-8 side really classifies U+3000 as blank. The bullet detector, the deferral grep and
  the awk are not pinned. Pinning the deferral grep made `Plan when<NBSP>triggered` routable and
  pinning the bullet detector lost a real `-<NBSP>` blocker, both with the suite green; direction
  pins now refuse both. The verify had grouped the awk with them — the mutation test showed that
  pinning it converges on CommonMark instead (both measured NBSP shapes) and changes no live
  verdict; the gate admits it, round 6 leaves it.
  *Errata (Round 7): the awk claim is wrong — measured on nine NBSP shapes, the awk C pin moves
  verdicts in both directions (and on `### Blocking<NBSP>` clears a blocker markdown-it reads); it
  is a structural change, frozen, not something the gate admits.*
- **Change gate, keyed on direction and an external oracle.** Vocabulary rules may only move
  toward withholding (unless a named corpus row flips, or a revert); structural rules may only
  move toward the markdown_it render and may not move the corpus, the live snapshot or a
  direction pin toward clearing — the bullet detector under C agrees with CommonMark and still
  loses a blocker, so withholding wins. The corpus samples how the producer writes and never
  contains an edge shape, so a gate keyed on "a corpus row flips" forbade every hardening fix;
  round 5's third form, added to escape that, would have admitted the two fail-opens above.
  *Errata (Round 7): this property gave no determinate answer and is withdrawn — structural rules
  are frozen until a requirement names their oracle. The corpus does hold an edge shape (#290's
  unclosed fence); it does not guarantee coverage of them.*
- **Shipped descriptions.** `plugin.json` and `marketplace.json` no longer claim round 4's three
  repairs; they describe rounds 2–6 as shipped.
- **The gate's fetches are guarded.** In `gh … | jq -s | python3` a failed fetch reached jq as
  empty input and read as "no diagnosis" — after the branch and the public comment, at
  Step 2.5. Each step is now captured and fails loud; the issue fetch too.
  *Errata (Round 7): the fetch and the fold are captured separately; the fold (`jq -s | python3`)
  is still one pipeline.*
- idd-list Step 5 enumerates five values with a display rule each — `undiagnosed` was missing,
  so a `diagnosed`-phase issue without `### Complexity` fell through to `/idd-implement`. The
  label-scrub claim, which no code implemented, is replaced by what is true (the gate surfaces
  only the fixed name `parking-lot`; the labels column arrives JSON-escaped).
- Helper: the verdict's five misuse messages are scrubbed; the scrub comment claims only what
  the tests pin. The comments drift guard accepts `--json=`, joins `\`-continued lines and
  crosses a `#` glued to a quote, while a blank-led `# …` note still ends the command.
  idd-all strips a leading `#` from a sub-issue before the digit check and reports a skip.
- Numbers: round 2 withheld **30** of the 48 (the round-2 reader on the original bodies; 31
  counted a synthetic #290 section); the rejected regex is 21 FP on the semantic review
  everywhere; "55 rows, 54 sections under CommonMark"; counts are UTF-8 counts. Errata markers
  above.

### Round 7 — measured shape by shape; structural rules frozen

The round-6 verify (6-of-6) returned FAIL on prose alone: on 440 live documents rounds 5 and 6
give byte-identical output in bash, `LC_ALL=C` and zsh+ugrep, the suite passed in five
locales, and the new tests bit under mutation. Three things round 6 wrote about itself did not
hold. This round changes no reader semantics.

- **Change-gate property (ii) withdrawn; structural rules frozen.** Round 6's property —
  "toward the markdown_it render, never toward clearing on the corpus, the live snapshot or a
  direction pin" — gave no determinate answer: read universally it refused every divergence's
  convergence; read narrowly it depended on which direction pins someone had written (the
  bullet-detector pin was refused, an awk pin that also clears blockers was admitted). Spec R9
  now freezes structural rules — headings, fences, bullets, section boundaries, the Complexity
  trim, and the locale of their matchers — until a requirement names the oracle it converges on
  and the shapes it changes (#336). The vocabulary rule stays, and its exception is narrowed:
  every element a change adds must be required by a named corpus row, so one row cannot carry
  an unrelated widening. The gate is written once, in the spec; the helper and reference cite
  it.
- **The awk claim, re-measured.** Round 6 said pinning the awk extractor to C "converges on
  CommonMark" from two shapes. Measured on nine, against markdown-it and pandoc's CommonMark
  reader, it moves verdicts both ways: toward withholding on an NBSP-indented ``` and on
  `##<NBSP>Next`, toward clearing on `###<NBSP>Blocking`, an NBSP-indented closer inside a fence
  and an NBSP-led line that leaves a fence unclosed, and on `### Blocking<NBSP>` it clears a
  blocker markdown-it reads and CommonMark does not. markdown-it and CommonMark disagree on
  heading text with trailing NBSP / U+3000 — choosing the oracle is part of #336.
- **Known divergences D8–D12** added and pinned: NBSP-indented opener; `###<NBSP>` /
  `##<NBSP>` headings; trailing NBSP / U+3000 after heading text; ATX headings indented 1–3
  spaces; closing-sequence headings. D8–D10 take their expected value from the platform awk's
  measured classification (macOS's awk: NBSP blank, U+3000 not; gawk: the reverse; mawk:
  neither). On macOS the awk C pin now fails four of these pins.
- **Platform, caught by CI.** Round 6's direction pins assumed macOS: glibc does not classify
  NBSP as blank, so on Linux `Plan when<NBSP>triggered` already routes and a `-<NBSP>` blocker
  after a placeholder is not read. CI on ubuntu-latest had failed on every commit since
  `c006c8b`; the round-6 verify ran on macOS only and did not look. The direction pins now use
  U+3000 (blank to grep on both platforms) and still catch the C pins; the NBSP forms are
  recorded with the platform's value. Measured in an Ubuntu 24.04 container (GNU grep 3.11,
  gawk, mawk); the full runner there, as a non-root user, is 53 suites, 0 failed.
- **Six claims narrowed:** the corpus "never" holds an edge shape (it holds #290's unclosed
  fence); the environment list now includes the Complexity trim (`<NBSP>Plan` routes under
  UTF-8, is unparseable under C); the two refuted spec scenarios are replaced by concrete ones;
  "an author who can write these can delete the blocker" now says what it covers and points to
  `idd-issue --from-discussion` (#372); control characters → "C0 control characters and DEL"
  (C1 / NEL / U+2028 pass, #371) with the five value-echoing misuse messages named; the plugin
  and marketplace descriptions now state the frozen structural rule and "55 rows (54 sections
  under CommonMark)".
- **Tests that could not see what they guarded.** The second placeholder grep is pinned (an
  always-matching `grep` shadow and `-<U+3000>` value pins). The gate-block compare now also
  checks that every verdict call in a file sits in a compared block, that idd-plan and idd-all
  carry exactly one, that no other fenced code assigns a gate variable or prints a verdict
  line, and that idd-all's block never says `$NUMBER`; and it RUNS the extracted block against
  a stub `gh` (failed comment fetch, failed issue fetch, success). The comments drift guard
  checks raw lines as well as joined ones (joining alone hid a fetch after `2>/dev/null \`).
  History documents carry errata markers, checked by the suite.
- Consumers: idd-all's skip line prints through `printf` and strips C0 / DEL (zsh's `echo`
  interpreted escapes in the model-filled value); idd-list has one display rule for
  `group=error` and names every Step 3.7 exit that produces it; its label sentence is narrowed
  to what `jq -c` actually escapes; idd-implement's Step 2.5 prose names the byte compare; the
  gate block's comment says the fetch and the fold are captured separately, and that the guard
  also closes a fail-open — a failure on page 2 or later used to route on an incomplete
  comment set.

### Honest residue

- **`### Blocking` is regex-read for now.** The leading-token rule is a stop, not an answer
  (#336). Accepted misses are documented in the helper: a placeholder token followed by a
  clause (`- (none) but actually blocked by #86`) reads as empty.
- **#128 is a designed miss.** Its deferral ("blocked-by #86") lives only in Strategy
  prose — no marker, no label, empty Blocking. The gate routes it as `Plan`, and the
  incident fixture pins it as *actionable* rather than pretending a marker exists.
  Withholding it is a human's label to apply.
- The fixture's 2026-08-10 snapshot rows were corrected to the **verbatim** Diagnosis
  comment values (`**Spectra**`, `**Spectra when triggered**(Layer 2: …)`); round 1 had
  recorded the issue-body mirror forms, and had itself been misled by its own truncating
  regex into calling #136's comment "bare `Spectra`". The body-mirror form is kept as a
  separately-labelled row.
- `plan-routing-consistency` fails on a developer checkout with gitignored
  `.spectra/snapshots/` present and passes on a clean worktree — #335, not touched here.

## [3.0.0] - 2026-09-01

23 commits since 2.112.0, across four `/idd-verify` ensembles. **The major bump is for one
change: `check-closed-without-summary.sh --issue N` no longer exits 0, ever.** Anything
reading that exit code — cron jobs, wrappers, another repo's automation — breaks loudly
rather than silently keeping the old meaning, which is the point.

### BREAKING — the closing-summary helper may VETO, and may never PERMIT

The classifier failed **twelve consecutive verify rounds** in one direction: a real closing
summary whose shape the recogniser could not follow was classified `missing`, and `missing`
was the sole authorisation for `/idd-close --retroactive` to post a DUPLICATE summary over
one that already existed. Every round enumerated the shapes the last one missed; every next
round found new ones. Round 10 replaced shape-matching with renderer-style normalisation and
bought exactly one round — `## Clos<b>ing</b> Summary` (the tag-stripper writes a SPACE where
a renderer concatenates) and `## 結案摘要` (a summary hand-written in the language this repo
is written in) both walked straight through it.

The thirteenth round stopped repairing the recogniser and split the POWER instead, along the
direction that is sound:

| | what kind of statement | cost when wrong |
|---|---|---|
| "a marker IS here" | an **observation** — the recogniser matched something | a missed remediation. Cheap. |
| "a marker is NOT here" | an **inference** from a failure to recognise | an irreversible duplicate post. Expensive. |

"Would a reader see a heading?" is a question about RENDERED output; the rendering function is
many-to-one with unbounded preimage, so no matcher over source bytes can answer it in the
negative. It can answer in the positive. So the negative half was removed from the tool and
given to the thing that can actually answer it — **a reader**.

- **Gate exit codes**: `1` a marker was recognised · `2` undeterminable · `10` nothing was
  recognised, which is **not permission**. There is no exit 0 in gate mode; `gate_out` refuses
  to emit one. `10` rather than `0` on purpose: a caller still reading "rc == 0 means go"
  breaks loudly instead of silently keeping the behaviour this change exists to remove.
- **Gate class renamed** `missing` → `unrecognised`, and every reply carries `authorises: false`.
  The old name asserted a fact the tool cannot establish, and "0 才放行" grew out of that name.
  The AUDIT report keeps `missing` — there the cost of the name is a reader mistaking "not
  recognised" for "proven absent", which is annoying, not destructive.
- **A fifth class, `mentioned`**: the phrase is in the comments but no heading was RECOGNISED.
  Two situations land there and the tool does not tell them apart — ordinary prose ("I forgot
  the closing summary"), and a real heading in a shape the recognisers cannot follow. Saying so
  is the point; the previous behaviour reported both as "this issue already carries a marker".
- **`/idd-close --retroactive` loses its unattended path.** `rc != 10` aborts; `rc == 10`
  authorises nothing — the skill must read the whole comment set itself, write the basis into
  the draft, and obtain human confirmation that cannot be disabled. Batch still works, one
  confirmation each. **This is the stated price of the change.**
- **Classification now asks who wrote the comment** (OWNER / MEMBER / COLLABORATOR / bot).
  Six independent Codex legs converged on this: anyone able to comment could move an issue
  between classes — two words in a question made it `mentioned` (blocking remediation forever),
  a posted heading made it `compliant` (removing the issue from the audit). Affordable only
  after the split above: before it, discarding comments pushed issues toward the class that
  AUTHORISED a destructive post.

### Fixed — everything else the four ensembles surfaced

- **Three more exit-0 paths in the same parser**: `--issue=101` (the equals spelling missed the
  arm and fell through to audit mode, which always exits 0), `--repo --issue 101` (a value-taking
  flag swallowing the next flag), and `--issue 101 -h` (help answered 0 while the gate was armed;
  handling it in place only moved the hole to `-h --issue 101`, so help is now resolved after the
  whole command line is read). Unknown arguments and flag-eats-flag are fatal: a usage error is
  not an audit result, and a non-zero cannot be misread as authorisation.
- **`lead_has_content` counted markup as content** — three times, each one layer below where the
  previous fix stopped: letters in a TAG NAME, letters in an ENTITY (`&nbsp;`), a tag whose
  ATTRIBUTE contains `>`, and an unterminated tag. Each made an empty summary read as `compliant`,
  the one class that prints in no section, so the issue left the audit entirely.
- **A pure QUOTATION reached `compliant`**: `invisible_line`'s greedy `<!--.*-->` ran from the
  first comment to the last and swallowed the visible `<blockquote>` between them. Non-greedy is
  NOT the fix (the `$` anchor forces it to extend); a tempered dot is.
- **`process-attachments`**: a refused filename recorded `filename: null`, which `verify` read as
  a file literally named `null` — a deterministic failure that made the issue unclosable, and
  `verify` is `idd-close` Step 1.4. The control-character guard sat DOWNSTREAM of a command
  substitution that strips NUL and trailing LF, so it could never fire; validation moved into
  python, on bytes. Two attachments sharing a basename overwrote each other while the manifest
  kept both rows and `verify` reported success.
- **The mention gate passed on zero iterations by three different routes**: a missing file, a
  `COMMENT_BODY` that was never assigned anywhere, and a cleanup trap that handled HUP/TERM and
  thereby swallowed the termination itself. `idd-comment` had an inline copy of the protocol that
  read a file no step ever wrote, and never set `MENTION_ATTESTED` — so `gh-egress`'s mention net
  refused every legitimate @mention.
- **Untrusted third-party prose reached a shell command line** (`--instructions "…$EW_BLOCK"`), and
  the benign default path already contained a `"`. Staged to a file; the five reviewer prompts are
  now given the PATH and read it themselves, so it never enters a prompt either.
- **`#317` criterion (c)** — "is there a THIRD place restating idd-all's Plan routing" — had been
  answered wrongly four times. Two more live restatements found and fixed; the detector gained
  case folding on all four vocabularies (only one of them had it, while the commit message claimed
  all), the repo's own `Hybrid` and Chinese wordings, a guard against a deference pointer that
  DENIES being one, exact-path rather than suffix matching for the normative-source exemption, and
  a dotted-version test so `| v1 |` no longer buys version-history amnesty.
- **`#315`**: `REFD_ISSUES` is assigned for every input mode (it was PR-mode-only, below two of its
  three consumers), and every cluster issue now emits content / `(none)` / `(UNKNOWN)` — absence is
  never silent.
- **`#288`**: the no-fixed-scratch-path scan covers skills/ rules/ references/, reads only fenced
  code, and its allowlist names PATHS rather than directories — the directory form had exempted two
  egress bodies on the strength of a reason that named a third file.

### Testing — ten vacuous guards, found by mutation

Every guard added in this work was mutated before shipping. Ten were found to be unable to fail,
**six of them written in the same round as the defect they were meant to close**:

an assertion satisfied by a cross-reference to the very section it checked · a fixture number
colliding with an existing one, so both refutations graded someone else's issue · `bash -c`
invoking a shell FUNCTION a subshell does not have · a needle present on two adjacent output lines,
so deleting either left the other · a hostile fixture using the allowlist's FIRST entry, which is
exactly what the mutation emits · a banned literal written into the comment explaining the ban
(four times) · `EW_AWK` extracted, asserted non-empty, then never used while a hardcoded copy was
graded instead · a flagship "NO input makes this script exit 0" sweep that swept VALUES and never
the flag's SPELLING · and a written-down claim, `acid: removing emph_re turns them red`, that was
false of the shipped pipeline for all four recognisers.

Two structural additions came out of that:

- **Stage-1 isolation**: the shape recognisers are exercised with the round-10 backstop disabled,
  because the backstop masks them — all four could be deleted outright with every assertion green.
  The result is RECORDED rather than fixed: five of round 9's seven fixtures are covered ONLY by
  the backstop, for structural reasons (a line-split scan cannot match a tag whose attributes wrap;
  `<details>` and `<blockquote>` are visible elements and must not be in an invisible-prefix
  whitelist). Widening the recognisers is the treadmill round 10 replaced.
- **Scope controls**: a scan's SCOPE is a parameter like any other, and both the `#317` and `#288`
  scans could be narrowed back to their old directories with nothing turning red. The lesson was
  written into one suite and shipped unapplied in its sibling on the same day — which is itself the
  finding: writing a lesson down is not the same as applying it, and the gap is invisible from
  inside the file where it was written.

## [2.112.0] - 2026-08-29

### Fixed — the ensemble on 2.111.0 (degraded: 1 of 6 legs) still returned FAIL

Five legs died mid-run when the machine slept; only `requirements` completed, and the fail-closed synthesis correctly
refuses to call that a PASS. What the one surviving lens found was enough on its own — **both guards written last round
specifically to close these gaps were mutation-proven to have no test weight.**

- **`#317` criterion (c) was still unmet, and the third place was a LIVE spec.**
  `openspec/specs/idd-pr-hitl-modes/spec.md` had attended Plan tier going to `Phase 3a → idd-implement` with
  `idd-implement` owning `EnterPlanMode` — wrong phase and wrong gate owner, and `#292` was entirely about moving that
  gate. The check could not see it for two independent reasons: `openspec/` was outside its scanned directories, and
  its needles were the two literal Chinese phrases from the *previous* violation, while this one is in English.
  **Round 1 grepped the implementation label; round 2 grepped the previous violation's wording. Both answer "where is
  this string", not "who makes this claim" — and the second was worse, because it looked specific.**
  The rule is now **defer, do not restate**: a file pairing Plan tier with a mode word and a routing-mechanism token
  is making a routing claim, and must either *be* the normative source or point at it. Scope is the whole repo's
  prose. Widening it surfaced **five more restatements** (eight total), two of them mechanistically wrong in the same
  way (`rules/sdd-integration.md`, `skills/idd-diagnose/SKILL.md` — both said `/idd-plan` runs with its gate skipped;
  under unattended it is not invoked at all).

- **`#315`'s fix never reached the operative instruction.** The `collect_external_writes` `TaskCreate` description —
  which in this repo *is* what the executing LLM reads, the bash beneath it being pseudo-code — still named the ghost
  sections and the oldest-100 single-comment approach. The pseudo-code 150 lines above it said the opposite. Before
  the fix the two were at least consistently wrong.

- **Both new guards had zero test weight, proven by mutation:**
  neutering the `#317` detector's needle left the suite 8/0 green (its "positive control" planted the canary *after*
  the detection loop and only checked the *enumeration* half); adding a sixth invented section to `EW_SECTIONS` left
  it 28/0 green (the gate iterated its own hardcoded list instead of parsing the skill, and its writer probe searched
  a tree including `idd-verify`'s own comment table — a proof satisfiable by the collector's documentation).
  Both now parse what they constrain, and their controls run the detector itself.

- **The converse assertion immediately found a sixth record type.** Requiring every declared `**Audit trail target**`
  to appear in the collector's list surfaced `### Linked-Context Siblings Filed` (`idd-issue` — sibling issues filed
  elsewhere, exactly `#315`'s class), which was never scanned and could only ever report UNKNOWN. It is PATCHed into
  the issue *body*, so the collector now reads the body too.

- **The pai devil's-advocate claim was wrong.** Last round recorded it as unreachable through the documented contract.
  `daPrompt` does not take `contextBlock`, but it *does* interpolate `A.daFocus` — a caller arg named in the engine
  header, which this skill already passes. Not "cannot"; a **trade-off**, since `contextBlock` is sentinel-wrapped by
  pai and `daFocus` is raw. A **structural digest** (which issue, which sections) now goes through `daFocus`; verbatim
  text still only through `contextBlock`.

### Honest residue

- **Two more broken probes, both repeats of mistakes fixed earlier in the same session**: `bash -c` spawning a shell
  without the sourced function (five assertions reporting on nothing — the third time this round), and writing a
  banned literal into the prose that explains why it is banned (the second time). Running total for this work: eleven.
- **This run was 1/6 legs.** Nothing here has been checked by logic, security, regression, the devil's advocate, or
  the cross-model leg.

## [2.111.0] - 2026-08-28

### Fixed — the post-merge ensemble on 2.110.0 (first complete cross-model pass) returned FAIL

Six of six legs reported; Codex had been rate-limited for four consecutive rounds on the `#295` line and its DA leg
died on a weekly limit the round before. 69 findings, 4 CRITICAL, 15 HIGH. Every fix below was reproduced before it
was accepted.

- **CRITICAL — the gate fails open on a failed fetch.** Four lenses (codex, logic, security, regression) independently
  reproduced it. `gh api ... --paginate | jq -s 'add // []'` in one pipeline, with `set -u` and no `pipefail`: `if !`
  observed **jq's** status, and `jq -s 'add // []'` exits 0 on empty stdin printing `[]`. A 403, a 5xx, or a
  `--paginate` leg dying halfway was indistinguishable from "this issue has no comments", so the classifier answered
  `missing` — the sole authorisation for an irreversible duplicate post. The partial case is worse and unexotic:
  `--paginate` streams **oldest first**, so a mid-pagination failure keeps the old comments and drops the newest,
  which is by construction where a closing summary lives. Two syscalls, two checks now.
  **This is the seven-round failure shape, restored at the acquisition layer** — the header claim that "the gate
  simply never takes the broken road" was inverted: it took a different one, with no repair at all.

- **CRITICAL — `--issue ""` bypassed the gate entirely.** That is what `--issue "$NUMBER"` expands to when `NUMBER`
  is unset. `[ -n "$GATE_ISSUE" ]` was false, so the run fell through to **audit mode**, whose contract is to always
  exit 0 — read by the caller as "confirmed missing, go ahead". The validator's own `''` arm was unreachable for the
  same reason. Gate mode now keys on whether the FLAG was passed, not on whether it has a value.

- **`scripts/tests/gate-live-path/` (new, 52nd suite, 22 assertions) — the coverage that was missing.** The gate
  shipped with every assertion going through `--json-file`, which skips acquisition entirely. Repo resolution, the
  `gh issue view` fetch and the paginated REST fetch had none, and the suite was 51/51 green throughout. Every case
  here stubs `gh` on PATH and goes through the live branch.

- **The gate resolved its own executable from `$PWD`.** A shell default-value expansion whose default was a relative
  path, in a skill that runs inside the user's repo: a cloned repo shipping that path got arbitrary code execution
  plus an unconditional pass. Closing the "helper absent" hole had opened the "helper substituted" one.

- **Four HTML shapes a reader sees and the recogniser did not** — a marker or anchor tag before the heading on the
  same line, a raw `<h2>`, a `<details><summary>`. The first is the sharp one: the fixtures already had the marker
  *after* the heading and on its *own line*; marker *before*, same line, is the **third arrangement of the same three
  tokens**, and it is the one that authorises the duplicate post.

- **`#317` criterion (c) was not met**, and the closing summary said it was. `docs/workflows.md` is the third place
  and stated the OPPOSITE. The grep searched for `Phase 3p` — the implementation *label* — while that file states the
  *claim* without ever using the token. The test now scans the claim's vocabulary, not the label.

- **`#315` was broken seven ways**, including a use of the oldest-100 connection this same release routes the gate
  away from, and an undefined `$N`. The assertion meant to prove backend parity **locked the gap in**: adding the
  context to the codex leg would have made it fail. Reviewers are now enumerated by name; the pai devil's-advocate is
  recorded as a real upstream gap (`ensemble-workflow.js` `daPrompt` takes no `contextBlock`) rather than covered by
  a "both backends" claim.

- **`idd-update`'s previous fix was an over-correction I introduced**, and it regressed `#295`'s own measured case
  (a summary merged into the Implementation Complete comment). `phase = closed` now gates on GitHub's `state` — an
  authoritative field that comment text cannot forge — instead of on a stricter regex.

- **Attachment filenames were URL-decoded *after* `basename`**, so `%2e%2e%2f%2e%2e%2f…` escaped the attachments
  directory into `.claude/.idd/`. Reproduced. Decode first, then `basename`, then refuse anything that is not a
  plain filename.

- **`#288`'s rule and its two largest violations shipped together**: `references/external-agent-delegation.md` (the
  egress-body copy — the surface `#288`'s own rationale calls the worst) and `rules/tagging-collaborators.md` (a
  protocol `idd-verify` mandates, whose fixed files are the mention gate's decision source) were outside the scan's
  declared scope. The scan also exempted the whole `${TMPDIR:-/tmp}` idiom and did not even match that shape.

- Breadcrumb writing in `migrate-idd-config.sh` was still check-then-write; it now uses the same atomic `ln` primitive
  as the move itself.

### Honest residue

- **Nine broken probes were found and fixed during this round, by me, in my own tests.** An unquoted heredoc that made
  a case return the right exit code for the wrong reason; `$(...)` running assertions in a subshell so four counter
  increments vanished; `--include` after `--`; `bash -c` spawning a shell without the sourced function so two
  assertions passed having tested nothing; a backtick needle executing as command substitution; a fixture *title*
  containing `#121` which broke an unrelated assertion; an apostrophe in a comment closing the single-quoted jq
  program and turning 44 assertions red at once — the file header warns about that exact thing three hundred lines
  above. The count is the point: this is the failure mode of the work, not an incident in it.
- `html_pfx` individually has no test weight in `present_re` (the safety property survives via `lead_re`); two
  narrower assertions were added so the strict half does. Disclosed rather than claimed.
- The pai devil's-advocate still cannot receive the external-writes record. Upstream.

## [2.110.0] - 2026-08-15

### Added — the closing-summary gate is now executed, not read

- **`check-closed-without-summary.sh --issue N`** — a single-issue mode that prints one JSON object and **exits with a
  verdict**: `0` = class `missing` on a comment set known to be complete, `1` = any other class, `2` = could not
  determine (not CLOSED / truncated / fetch or parse failure). Audit mode's always-exit-0 contract is untouched and
  pinned by an assertion; that contract is for reporting to a human, and a gate that always exits 0 is not a gate.
  The mode also fetches comments through REST `--paginate` rather than the nested `--json comments` connection, which
  is capped at the **oldest** 100 — the audit path repairs that after the fact, the gate never takes the road.

- **`/idd-close --retroactive` now runs it.** The skill previously carried an honest disclosure that its own gate was
  prose — that no runtime would stop an execution which ignored the table, and that the mechanical judgement existed
  only in the helper, which the skill **did not call**. So seven verify rounds of classifier work bound the
  irreversible path only when an agent happened to read the right table. It now invokes the helper before drafting and
  again before posting, and refuses on anything that is not `rc == 0` — including every *uncertain* case, and including
  "the helper is missing", since a gate you cannot find is not a gate.

- **The ensemble is now told about writes that happen outside the diff** (`#315`). `idd-verify`'s scope is a diff, but
  `idd-implement`'s sister sweep and cross-reference notes write to surfaces that are not in it. In the recorded case
  (`macdoc#143`) a factual error in an implementation note was propagated verbatim into another issue's cross-reference
  note; four lenses reviewed only the wording inside the diff, and the devil's advocate caught it by stepping outside
  its brief. One reviewer improvising is not a mechanism. The implementation's own record of external writes now goes
  into the reviewer context on **both** backends — giving pai and the manual fan-out different context would make a
  finding depend on which backend resolved. An absent record reports the blast radius as **UNKNOWN**, not as empty:
  a missing sister-sweep looks exactly like a sweep that found nothing.

  This is `#315`'s option 1. Option 2 — a machine-readable manifest written by `idd-implement` and content-checked by
  `idd-verify` — is a new contract between two skills, and the finding of this whole audit is that new contracts
  shipped without their own review are where the defects live. Not done; recorded here rather than left implied.

### Fixed — the rest of the post-merge audit (Codex cross-model pass)

- **`migrate-idd-config.sh` only handles ordinary files now.** Four shapes it accepted silently: `.idd` as a symlink
  (`mkdir -p` accepts a symlink-to-dir and reports success, so the move followed it out of the tree); a destination
  that is a **directory** (`mv` moves the file *inside* it and prints `✓ migrated`); a dangling destination symlink
  (invisible to `-e`); and a destination symlink to a regular file elsewhere (`-f` follows it, so the audit printed
  "both present, current wins" — false whenever "current" is not in this repo). Plus a breadcrumb path that is a
  dangling symlink, where `>` *creates* the target. `-f`/`-d`/`-e` all follow symlinks, so `-L` must be tested first.
  The move itself is now `ln` + `rm` rather than `mv`: `mv` has no atomic no-clobber, `ln` fails atomically when the
  destination exists, and an interruption leaves two links to one inode rather than a file at neither path. `find` is
  now shape-limited to `*/.claude/<name>` — matching on the name alone picked up doc samples and fixtures and invented
  a `.idd` directory in unrelated trees.

- **`idd-repo-map.sh` rendered its row buffer with `printf '%b'`**, which expands escapes in the *data*. A backslash in
  a path or a `github_repo` value was executed: `\c` stops all output, so one crafted value silently deleted every
  later row *and* the totals line — and a map missing half its rows is indistinguishable from a machine with half as
  many repos. **This corrects a claim in the previous entry's audit**: `--json` was not exempt, because the same `%b`
  feeds jq. Real tab/newline delimiters + `%s` throughout. `find`'s exit status is now checked, too: an unreadable
  directory answering "no config here" is exactly the wrong upward resolution this map exists to prevent.

- **The content test now uses the same notion of "visible" as the lead test.** `lead_line` skips whole-line HTML
  markers; `lead_has_content` did not, so `## Closing Summary` followed only by `<!-- TODO -->` classified as
  `compliant` — printed in no section at all, and refused by `--retroactive` too. That is the silencing channel the
  content test was added to close, reopened one level down.

- **Permissive matching no longer backs a positive claim.** `idd-find` labelled a quotation `📜 closing summary
  （可考古的結案紀錄）`; it now says `📜 summary marker`, which is what a deliberately-loose match can promise.
  `idd-update` inferred phase from a permissive match, so a comment merely *quoting* `> ## Closing Summary` pushed an
  **open** issue to `closed`; phase is a positive claim, so it now requires the strict lead predicate.

- **Attachment URLs kept their wrappers.** The extractor excluded `)` and whitespace only — i.e. markdown links and
  nothing else. An autolink kept its `>`, an HTML attribute its `">`, a sentence-final URL its full stop. All three
  404, and an attachment that cannot be downloaded is a source that gets ignored.

- **`#288`'s scratch paths are actually converted.** Its closing summary said every path hung off `mktemp -d`; what
  shipped was a *note* saying so, followed by twenty-four paragraphs still naming fixed paths — including the OUTPUT
  instructions handed to reviewer agents, and two copies of an egress loop writing the body that gets posted to
  someone's issue. `scripts/tests/verify-scratch-paths/` now fails if a fixed one returns. Scope is stated in the test:
  it covers `idd-verify` only, not `idd-edit`.

- **`idd-clarify`'s worked example** still used the analysis style `#294` replaced with questions, forty lines below the
  rule and its ❌/✅ demonstration. The example is the half people copy. `scripts/tests/clarify-question-column/` pins it.

- **`idd-plan` described `idd-all`'s Plan routing as a universal** (`#317`) — "idd-all 不該走 Plan path". Its unattended
  half was correct; the error was writing one branch's conclusion without its condition, and after `#292` an **attended**
  `idd-all` routes to `/idd-plan` precisely. Split into two columns.
  `scripts/tests/plan-routing-consistency/` asserts the routing against `idd-all` first — pinning a reader's account
  without checking the source would just pin fiction — then asserts the split exists.

### Honest residue

- The `.idd` re-check after `mkdir -p` narrows a TOCTOU window and **has no test weight** — a single-process test
  cannot reach it. Recorded rather than dressed up.
- The jq-error path strips ASCII controls only; its comment used to claim bidi as well. Measured before changing
  anything: three payloads (U+202E, U+2028, ESC) planted where a bare string reaches `.state` produce
  `Cannot index string with string ("state")` on jq 1.7 — the value is **not** echoed, so nothing attacker-controlled
  arrives. Comment corrected, code left alone: a Unicode-aware scrub would mean a second copy of the character class,
  and divergent copies of a safety definition are this file's longest-running failure.
- Suites: 47 → 51. Classifier assertions: 89 → 120.

## [2.109.0] - 2026-08-15

### Fixed — post-merge audit of the 2026-08-13/14 session

The `#295` line reached `main` at round 7 without any independent review, and the twenty-one issues in PRs #306–#314
had none at all. An ensemble audit of `8d0ec33..737dbe0` returned 4 CRITICAL and 17 HIGH. The pattern it found in the
unreviewed half is worth stating plainly: **documentation was shipped and recorded as implementation.** Three "fixes"
did not execute. Each of them passed the author's tests, because those tests exercised the code that was written and
never the seam where it meets `gh`, the filesystem, or a reader.

- **`migrate-idd-config.sh` moved files outside the tree it was told to scan, and reported success** — `find -print`
  with `while read -r` splits a path containing a NEWLINE into two entries, and the second fragment is a **relative**
  path that `dirname`/`mv` then resolve against the caller's cwd. Reproduced: with a victim at
  `caller/.claude/.claude/…` and a newline-named repo inside the scan root, `--apply ../scan` relocated the victim —
  entirely outside the scan — and printed `✓ migrated: .claude`. Now `-print0`/`read -d ''`, plus a guard that refuses
  any path not under the scan root, `archive/` and `.claude/worktrees/` pruning, and a breadcrumb that will not truncate
  an existing file. This is the first script here that moves user data; it was moving the wrong files.

- **The round-7 truncation repair never worked, and never reached the surface users invoke** — `gh api --paginate --jq`
  emits **one JSON array per page**, so `--argjson` rejected the concatenation, jq died, and the empty-payload guard
  silently disabled the entire audit on any repo containing a >100-comment issue (verified against
  `microsoft/vscode#301011`). Folded with `jq -s add`, plus a refusal to swap in a re-fetch that *shrinks* the comment
  set and integer validation on `.number` before it reaches an API path. Separately, the repair had only ever been
  applied to `scripts/check-closed-without-summary.sh`; **`/idd-list --audit-closes` — the surface that actually prints
  the `--retroactive` invitation — still had the truncated fetch**, and now documents the same repair.

- **`bare_re`'s trailing anchor sent emphasised headings to `missing`** — `**Closing Summary** - fixed the parser` has a
  tail, so the phrase-only form rejected it and no hash form matched. `emph_re` covers it; the anchor stays, because it
  is what keeps ordinary prose out of the presence test (5 of 9 genuinely-missing issues in a real repo mention the
  phrase in prose and must stay flagged).

- **`#286` was inert** — `gh release upload FILE#TEXT` sets a **display label, not the asset name**; the asset always
  takes the on-disk basename. An earlier revision computed `upload_name` and never used it at all, so the documented
  naming convention had **never** been applied. Attachments are now staged under the target basename before upload, and
  `--clobber` is restored (removing it broke legitimate re-uploads).

- **`#293`/`#305` was documentation only** — a contract file plus a prose ⚠ near each site, while all seven call sites
  still ran `.[0]` on a coarse search. The client-side filter and the `createdAt` ordering check are now in the code at
  the gate, the branch resolution and verify's auto-detect, and the reference examples are correct rather than merely
  annotated.

- **`#302`'s global layer had no reader** — the claim that the path was "already on the walk-up route, just recognise
  one more filename" described a change that had not been made; the walk-up only ever checked `local.json` and the
  legacy name. The reader exists now, as a last resort that announces itself; the remaining consumers are recorded as
  residue rather than implied to be done.

- **`idd-repo-map.sh` reproduced the row-forging channel from scratch** — a `github_repo` containing a newline emitted a
  standalone forged row and corrupted the footer counts; ESC reached the terminal raw; tabs shifted columns. The sibling
  script spent seven rounds closing exactly this. The shape of that script was copied without its safety; both now
  sanitise every field that reaches stdout.

- **Two prose callouts had been inserted inside fenced bash blocks** (`pr-flow.md`, `idd-close`), breaking the very
  commands the contract says get copied.

- **`marketplace.json` was five releases behind `plugin.json`** (2.103.3 vs 2.108.0) — the version-conflict resolution
  had forced the maximum onto only one of the two files.

### Fixed — tests that could not fail

- **The prose-drift scan was case-sensitive against a canonically-capitalised marker**, so it could not fire on the
  realistic literal — **and its positive control planted the lowercase form**, so the control passed while the check was
  blind. A positive control that certifies a capability the check does not have is worse than no control at all. The
  scan is case-insensitive and the canary now plants the canonical case.

- **New suite `acquisition-truncation`** — the truncation repair lives in the live-`gh` branch, which every existing
  suite skips because `--json-file` short-circuits it; the audit deleted all nineteen lines with 46/46 still green. The
  new suite stubs `gh` on PATH so the real code runs, and acid confirms **5/5** of its mechanisms turn assertions red on
  their own. Reaching that took three attempts, each recorded in the file: the first assertion could not tell "recovered"
  from "failed safely", the second could not tell either from "the audit aborted before printing anything" (hence a
  canary), and the shrink guard needed its own stub.

## [2.108.0] - 2026-08-14

### Added

- **Global config layer + a derived repo map (#302)** — every resolution mechanism was single-point: it resolved one
  repo and could see nothing about the relationships between them. So when a rule says "this belongs to the project
  layer", nothing could answer the prior question — **does that layer exist here?** 「地方政府在不在」. If it does not,
  resolution falls through to whatever `cwd` happens to be. `~/.claude/.idd/global.json` is the global layer (that path
  is already on the walk-up route, so it costs no new scanning logic, and the filename must be `global.json` — calling
  it `local.json` would make `$HOME` read as "a repo" and poison the boundary check). `scripts/idd-repo-map.sh`
  derives the map from the filesystem on every run and is **never stored as a source of truth**: a hand-maintained
  registry goes stale, and staleness is the disease — #301's recorded case was caused by a project being extracted into
  its own repo with nothing anywhere updated. It recognises **both** config formats, because an unseen config does not
  mean "one fewer row"; it means "this layer does not exist" and triggers the wrong upward resolution.

- **Residual clause for target resolution (#301)** — resolution had only two routes, mechanical `cwd` walk-up or a
  hand-written predicate, and neither answers "which repo does this belong to **by its nature**". The clause takes the
  shape of ROC Constitution Art. 111 (事務有全國一致之性質者屬於中央，有因地制宜之性質者屬於地方): repo-specific → that
  repo, toolchain-wide → the tool's repo, machine-wide → global. Order matters and cannot be swapped — **check the map
  first**: a verdict of "project layer" is useless if that project has no tracker, which is exactly why this was blocked
  on #302. When the layer is absent, resolution moves up but **stops at the current git repo boundary** (user: 「上收其實
  通常會到我現在正在開起的專案的git，要跨過的話通常會需要特別指定」); crossing it requires an explicit `--repo`. Still
  undecidable → `AskUserQuestion`, never a guess: an issue filed into the wrong repo is not something anyone notices.

## [2.107.0] - 2026-08-14

### Added

- **`/idd-reorganize` — a first-class re-baseline when an upstream artifact was wrong (#200)** — user's words:
  「idd 有一個問題就是如果前面有問題的化，會對後面造成毀滅性的影響，我覺得 idd-edit 可能還不夠」. IDD is an append-only
  chain, so a wrong premise upstream is inherited and amplified downstream, and the two existing responses are both
  insufficient: `idd-edit` changes **one piece of text** (it cannot propagate), and `idd-verify` catches the problem at
  the **end** of the chain (expensive, and only if it catches it). The new skill makes propagation an explicit
  operation: name the wrong artifact in one sentence, **mechanically** enumerate everything built on it (comments, plan,
  spec/tasks, branch, PR, commits, issues referencing it), adjudicate each as still-valid / redo / invalidate **with a
  reason**, post a `## Re-baseline` record, and roll the phase back to the redo point.

  Two deliberate constraints. `still-valid` requires a written reason, because "looks unrelated" is this operation's
  commonest failure — downstream artifacts inherit premises in non-obvious places (a test's stated rationale, a
  CHANGELOG's causal narrative). And the record has a **"why was this only found now"** field, because that is the one
  thing that accumulates into evidence about what our upstream errors look like — the same evidence base the MANIFESTO
  rule added in #144 draws on.

  Its worked example is this repo: `#295`'s diagnosis located the root cause in the marker comparison; seven verify
  rounds later the real cause turned out to be in `gh`'s **acquisition layer**, not the classifier at all. Everything
  downstream — the Strategy, four rounds of test rationale, the CHANGELOG's causal account, and four prose
  descriptions of the rule — had been built on the wrong premise and was repaired by hand, which is exactly why the
  prose-drift defect recurred four rounds running.

## [2.106.0] - 2026-08-14

### Added

- **`/idd-list --parked` — the revisit mechanism ic-r011 said already existed (#310)** — IDD has three ways to move an
  issue out of sight (`parking-lot` label, `### Blocking`, the `when triggered` qualifier on `### Complexity`) and had
  **none** to move it back. `references/ic-r011-checkpoint.md` told groomers to grep `blocker:infeasible` /
  `blocker:waiting`; measured on this repo, **neither label has ever been created**, and no periodic grooming exists —
  no schedule, no CI, no skill that looks back. That matters because a parked issue's trigger is always a prose
  proposition about a future world state ("≥3 instances", "the first trace-stale incident"), and such conditions **emit
  no event when they come true**. The only path is a human re-reading them. `--parked` lists every parked issue
  **with its trigger condition verbatim** — not summarised, because judging whether a trigger fired requires the
  original wording. It never unparks or closes anything: deciding whether that future arrived needs knowledge from
  outside the repo. The claim in ic-r011 has been corrected rather than left as an aspiration.

- **`/idd-all-chain` enqueues bundle children automatically (#81)** — user's observation:
  「bundle 處理到最後理論上是 idd-all-chain 的事情，chain 其實只是代表衍生的 issue 都要解玩」. From the user's side a
  bundle child and a chain spawn are the same thing — a sub-issue waiting to be solved; the difference is purely an
  implementation accident (children are known at filing time, spawns appear during execution). Making the user switch
  mental models because of that accident leaks an internal distinction into the interface. Ordered bundles keep their
  declared order (children have dependencies; issue-number sort would break them), and the epic itself still runs no
  implement/verify — consistent with `milestone-first-tracking.md` on why epics have no diff to verify.

## [2.105.0] - 2026-08-14

### Added

- **`scripts/migrate-idd-config.sh` + an explicit deprecation statement (#303)** — #195 moved config *write-back* to
  `.claude/.idd/local.json` and moved nothing that already existed, leaving both layouts coexisting with **no migration
  and no support promise** — the worst of the three possible states, because a downstream tool cannot tell whether the
  legacy path is permanent or about to vanish. Measured on one real machine: **32 repos** still on the legacy path.
  Every new config scanner therefore has to parse both, and each gets its own chance to miss one — in #302's repo-map
  scanner, missing a config means "this layer does not exist" and triggers the wrong upward resolution. The script has
  `--scan` (default, writes nothing) and `--apply`; when both paths exist it **touches neither**, because the reader
  already prefers the current one and moving could destroy a hand-edited file. `config-protocol.md` now states the
  promise plainly: legacy reads keep working with no removal date, but **new scanners only need the current path**.

- **`references/milestone-first-tracking.md` (#83)** — writes down the SOP the user found by hand in a 2026-05-12
  dogfood session (「還是你可以創 milestone 來追蹤」). Epic issues are an anti-pattern for cross-cluster tracking because
  every IDD phase degenerates on them: no single root cause to diagnose, no scope for the guard to police, no diff to
  verify, and a closing summary whose five sections cannot be filled with anything real. Milestones carry the one thing
  actually needed — "these finish together" — and GitHub counts progress itself. The dividing line: **counting →
  milestone, argument → `tracking` issue**; neither runs implement or verify.

### Fixed

- **`--type=question` now tags the person it is asking (#128)** — the user's point was simple: 「如果要問一個人問題，要在
  問題上自動tag他吧（diagonose除外）」. The hard half — verifying a handle before mentioning it — already shipped as
  `rules/tagging-collaborators.md`, mandatory across seven skills; what was missing was the trigger. `idd-comment
  --type=question` now follows that protocol when the question is directed at someone, with three boundaries stated:
  `/idd-diagnose` is excluded (it is analysis for oneself, not a question), handles are never guessed from a name (a
  mention cannot be withdrawn), and an unclear addressee means **no tag** — a missing mention costs one notification,
  the wrong mention is an irreversible interruption.

## [2.104.0] - 2026-08-14

### Fixed

- **`/idd-plan` was unreachable from `/idd-all` (#292)** — the issue reported "two skill docs contradict each other";
  the contradiction was the symptom. `EnterPlanMode` lives in `/idd-plan` (Step 4 `enter_plan_mode_for_approval`).
  `/idd-implement` says so itself and, when handed a Plan-tier issue, prints a *warning* suggesting `/idd-plan` — it has
  no gate. And `grep "idd-plan" idd-all/SKILL.md` returned **nothing**: the orchestrator never routed there. So under
  `/idd-all`, Plan tier's entire approval checkpoint silently vanished while three separate places claimed it fired —
  under attended mode the user got a warning telling them to use a skill the orchestrator would not call, and under
  unattended mode the injected directive told the sub-skill to "skip the EnterPlanMode approval gate" it never had.
  Routing table now sends attended Plan tier to **Phase 3p `/idd-plan`**; unattended is stated as a deliberate downgrade
  rather than skipping a gate that does not exist.

- **`in:body "#N"` is not exact matching, in seven places (#293, #305)** — GitHub tokenizes `#N`; quoting does not make
  it precise. Measured on `PsychQuant/perspective-writer`: `in:body "#7"` matched a PR whose body contains only
  `codex-pro#7`, and `in:body "#10"` matched a PR whose body contains no `#10` at all. Every call site took `.[0]` as
  the answer. The two issues named two sites; the pattern was in **seven** — the close gate (blocks a legitimate close),
  branch resolution (verifies the wrong branch), verify's input auto-detect (reviews the wrong PR), the report stats,
  and three reference files that get copied. New contract `references/pr-issue-matching.md`: search is a coarse filter,
  the decision is made client-side with a regex that excludes cross-repo forms, plus #305's orthogonal check that a PR
  predating the issue cannot be its feature branch. It is documented as a pragmatic answer, not an authoritative one —
  GraphQL's `CrossReferencedEvent` is closer but not semantically identical.

- **`idd-close` Step 3.6 now files residue by default (#304)** — the default was `acknowledge as-is`, whose stated
  rationale ("closure is a wrap-up moment, not a deliberation moment") was written for **Step 3.5**, a keyword scan over
  prose that may have surfaced an offhand mention. Residue is not surfaced — it is *declared* at diagnose time, with the
  template requiring an explicit `(none)` when empty. And residue is by definition the part that cannot be
  operationalized, so nothing but a follow-up issue will ever touch it again: leaving it in the closing summary reopens
  the write-only loop #105 was created to close. Empirically the default was on the wrong side — three residues in one
  batch, the user deviated all three times. Aligned with IC_R011 §1.1; skip still requires a reason.

### Added

- **MANIFESTO: 設計階段的抽象度，作者自己看不出來 (#144)** — codified with the evidence that produced it: #135's design
  phase went four rounds over-abstract before a third party named it, and PR #297 needed **seven** verify rounds where
  every round the author believed it was fixed and every round external review found real defects. The heaviest one —
  `gh` returning only the oldest 100 comments, so a real closing summary is truncated away and the issue is classified
  `missing`, inviting a duplicate post — surfaced only after round six, because it was never in the layer the author
  kept re-reading. Round seven then demonstrated the recursive form: the machine check added to prevent prose drift
  carried the same blind spot, and all three of that round's new mechanisms had zero test weight. Hence the three rules:
  third-party surfacing of design shape, a positive control for every guard, and "I enumerated exhaustively" is not
  evidence.
## [2.103.2] - 2026-08-14

### Fixed

- **`process-attachments.sh` could not see the attachments this plugin itself uploads (#284)** — `idd-issue` Step 4
  uploads to an `attachments` release and writes a `github.com/{o}/{r}/releases/download/{tag}/{file}` URL into the
  issue body; the URL detector had no pattern for that shape, so `idd-diagnose` Step 1.5 reported
  「Issue #N has no attachments (empty manifest written)」 and proceeded without the evidence it was supposed to read.
  The write side and the read side of one plugin disagreed about a URL shape, and the disagreement was **silent** — an
  empty manifest is indistinguishable from an issue that genuinely has none. (Filed three times as #284/#285/#287;
  consolidated here.) The URL character classes were also tightened to exclude whitespace: a bare URL in prose used to
  swallow the rest of the line.

- **Non-ASCII attachment names collided silently, and `--clobber` overwrote the loser (#286)** — GitHub sanitizes
  release asset filenames by **stripping non-ASCII characters**. Measured: `issue_10_tpa2026_年會議程.pdf` and
  `issue_10_nstc_心理學門成果發表會議程.pdf` came back as `issue_10_tpa2026_.pdf` and `issue_10_nstc_.pdf` — the Chinese
  segment gone entirely. That instance survived only because the two ASCII prefixes happened to differ. A description
  written *entirely* in Chinese — the natural thing for this plugin's own users — sanitizes to the same name for
  different files, and with `--clobber` the second upload silently replaces the first: two links in the issue body, one
  file behind them, no error anywhere. Names are now ASCII-folded before upload, an all-folded description falls back to
  an indexed name rather than an empty one, and a pre-existing asset of the same name causes a rename with a note
  instead of a clobber.
## [2.103.3] - 2026-08-14

### Fixed

- **`idd-list` routing could not read "is this actionable right now" (#298)** — four signals exist for it and #84 wired
  up exactly one. Measured against this repo's own 22-issue backlog: **8 of 9 routes were wrong**, and two of them
  (#131, #200) carried a defer ruling the user had made personally — following the routing would have silently
  overturned a recorded human decision. The failure looks like nothing: the table is syntactically fine, correctly
  formatted, and carries no warning. Step 3.7 now reads all four — `### Blocking`, the `blocked` label, the
  **`parking-lot` label as a first-class gate**, and the **`### Complexity` qualifier**. A Complexity value that is not
  a bare tier token (`Simple when triggered`, `Spectra when triggered (parking lot)`) is treated conservatively **and
  its qualifier is printed verbatim** — symmetric with the existing `### Conflict Class` rule, except this field
  previously did not parse at all: it took the first tier-looking word and dropped the condition.

- **Spectra-tier issues fell out of tracking after diagnose (#300)** — `/spectra-discuss`, `/spectra-propose` and
  `/spectra-apply` emit **no phase-bearing comment**; progress lives in `openspec/changes/<name>/tasks.md`, which IDD
  cannot see. So phase froze at `diagnosed`, and `idd-close`'s authoritative-source resolution fell through to the
  Diagnosis **Strategy checklist** — a pre-implementation list that stays unticked no matter how much work was done.
  Both directions are bad and one is silent: reading "nothing done" blocks a legitimate close (visible, someone
  complains), but a Strategy list that happened to be short or already ticked lets the gate **pass on a checklist
  unrelated to the actual implementation** — and nobody finds out. `idd-diagnose` now prints a binding hand-off with the
  `/idd-update --tasks-file` command whenever the verdict is Spectra. Auto-detecting the spectra directory layout was
  considered and rejected: it would weld an external tool's structure into IDD, against `--tasks-file`'s deliberate
  design of not composing paths from convention.
## [2.103.1] - 2026-08-14

### Fixed

- **`idd-list` truncated the wrong issues, silently (#299)** — `--limit` is applied **server-side, before any sort**, so
  asking for N and sorting locally returns "N arbitrary issues, sorted" rather than "the N most recently active". The
  output looked correctly ordered and the issues that fell off were invisible — while the skill's own rule says
  「按 `updatedAt` 排序，最近被動的 issue 通常最該注意」. The sort now happens server-side via
  `--search "sort:updated-desc"`, with a documented fallback (over-fetch then trim, and say so in the footer) for the
  case where `--search` and `--label` conflict. What is not allowed is the silent truncation.

- **`idd-verify` scratch files collided across repos (#288)** — findings, prompt and codex paths were built from the
  issue number alone (`/tmp/verify_${NUMBER}_findings_*.md`), so two sessions verifying **the same issue number in
  different repos** shared filenames and a leftover file was read as this run's findings. The failure is silent and its
  direction is the worst one: another repo's verdict merged into this PR's report. Every path now hangs off a single
  `mktemp -d` run directory. Adding a repo slug to the flat names was considered and rejected — concurrent runs of the
  *same* repo would still collide.

- **`/idd-clarify` asks the user a question instead of describing an ambiguity (#294)** — user's words:
  「iddclarify我覺得你可以直接放對使用者的問題」. The third column was `Suggested canonical` and held descriptive
  analysis, so the reader had to reconstruct what was being asked before they could decide anything. It is now
  `Question for you`, and the guidance requires a question answerable in one sentence (three questions = three rows).
  Renamed in all four tables in `idd-clarify`, plus the copy `idd-issue` emits on the deferred path and the emit rule in
  `references/terminology-canonical.md` — that library keeps its own `Suggested canonical` field, which is a different
  layer, and now states that the canonical term is the *basis* of the question rather than the cell contents.

## [2.102.2] - 2026-08-01

### Added

- **Deep Research light integration (#277, ruling b, PR #283)** — users were inventing their own ordering (research after plan) and treating research vs implement as substitutes; zero docs existed. idd-diagnose gains a non-binding pointer (the #111 superpowers hand-off shape: pure suggestion, no presence check, no dependency) when the diagnosis's quality depends on facts outside the repo, with trigger examples and counter-examples; output flows back via `/idd-comment --type note` (summary + link, never full text — #116) so external research enters the audit trail. Canonical order stated where both misconceptions lived: research attaches AT diagnose, and research/implement are different phases' work. usecase-routing scenario 32 + internal-corpus vs external-world boundary table (`idd-find` / `idd-ask` / Deep Research). Deep integration stays a recorded residue until a plugin-dependable primitive exists. Verify on substitute basis (disclosed).

## [2.102.1] - 2026-08-01

### Added

- **Reopen / resume path (#278, PR #282)** — the lifecycle docs only described the one-way street; the legitimate change-of-mind case ("judged not-worth-doing at close time, later matters") had no canonical path. idd-close gains close's dual operation: reopen-vs-new-issue criteria table (same Expected → reopen; morphed need → new issue `Refs` old; broken upstream artifact → #200's re-baseline, explicitly out of path), resume point decided by the closing summary's WHY (premise changed → re-diagnose; pure deferral → implement), old summary untouched (append-only; reopen = note + `idd-update` rollback + optional prepend-note marker), cross-reference against auto-close-trap recovery. usecase-routing scenario 31. From a real user exchange (verbatim preserved, third party pseudonymized). Verify on substitute basis (Fable session; disclosed in the verify comment).

## [2.102.0] - 2026-07-27

### Added

- **Path Map (#276 Phase 2, PR #280)** — `docs/workflows.md` gains `## Path Flowchart`: a mermaid graph whose spine mirrors the Path Selection Decision Tree and whose legend subgraphs carry every off-spine family (all 36 catalog paths). `scripts/generate-path-map.py` renders it deterministically to the wiki [Path-Map](https://github.com/PsychQuant/issue-driven-development/wiki/Path-Map) page; drift-guard `path-map-sync` locks freshness (byte-diff), coverage (a new path missing from the map goes red), and discovery (README pointer). The maintainer's daily-reference navigation ruling ("不然我也會搞不清楚") realized.
- **`edit-comment` egress verb (#273, PR #281)** — comment-PATCH surgery enters the nets. idd-edit's Step-6 raw `gh api` PATCH was the #226 rollout's "tracked separately" whitelist debt and bypassed EVERY net; the new verb dispatches the PATCH with the full scan pipeline applied, idd-edit's batch loop classifies wrapper rc>=10 into an `EGRESS_REFUSED` bucket (warn-continue; dual-bucket outcome report; final exit stays 4 — per-comment classification consumes the band, the aggregate exit does not adopt it). Diagnosis correction recorded on the issue: the filed symptom (unobservable exit 13) sat on top of the deeper bypass.

### Fixed

- **Empty-body guard (#275, PR #281)** — a provided-but-empty body sailed through every net (they all inspect content, none inspected existence) and, on edit's overwrite semantics, wiped the target body (live incident 2026-07-22). New guard: stripped-empty refuses on all verbs, edit/edit-comment floor at 10 stripped chars; wrapper-origin exit **15** (the issue's suggested exit 5 would break the #227 rc<10-is-gh invariant); `--allow-empty-body` explicit-intent escape.
- **Skill-description contract (#276 Phase 1, PR #279)** — `idd-plan`'s frontmatter description (the only surface read at skill-selection time) now names its diagnosis precondition; 4 sibling skills gain the house pattern; drift-guard `skill-description-contract` (RED 8 → GREEN).

### Tests

- 2 new suites (`skill-description-contract`, `path-map-sync`) + extensions (gh-egress 84, idd-edit 37, rollout 28); aggregator 42 suites, 0 fail. The #163 contract layer caught this release's own `$SCRUB_LEVEL` provenance gap on first sweep — shipped-then-immediately-useful.

## [Unreleased]

## [2.104.0] - 2026-08-11

### Fixed

- **The closing-summary audit no longer parses markdown; its destructive gate turns on absence alone (#295)** —
  `--audit-closes` judged "closed but missing a closing summary" with `startswith("## Closing Summary")`:
  case-sensitive, anchored at the comment start. On a real repo's 43 closed issues that misreported **11 (26%)**,
  every one of which had a complete summary — ten had drifted to `## Closing summary`, one had the summary appended
  below an Implementation Complete in the same comment. `idd-close --retroactive` shares that marker as its
  **precondition**, so a false positive is not noise: it posts a duplicate summary onto an issue that already has one.

  The classifier now answers two questions and nothing else, both on RAW text:

  | class | predicate | effect |
  |---|---|---|
  | `missing` | no line in ANY comment matches `^[ \t>]*#{1,2}[ \t]*closing[ \t]+summary` (case-insensitive) | the only class that invites `--retroactive` |
  | `present` | such a line exists, but no comment leads with one | ⚠ UNVERIFIED, `do NOT run --retroactive` |
  | `casing` | a comment leads with it in a non-canonical form | no ⚠; normalise the heading |
  | (quiet) | a comment leads with the canonical heading | printed nowhere |

  "Leads with" skips blank lines and whole-line HTML markers, because this plugin mandates a marker on line 1 for
  machine-locatable comments — a leading `<!-- idd:dashboard -->` must not demote a byte-perfect summary.

- **Why the parser was deleted instead of fixed (#295, PR #297, four failed verify rounds)** — rounds 1 to 4 each tried
  to earn precision by re-implementing CommonMark in jq: a fenced-block toggle, an HTML-comment stripper, an
  indented-code rule, a section bound, an indent cap, a "heading must have content under it" requirement. Every round
  fixed the previous round's defect **and introduced a new one in the same direction** — a real summary the parser could
  not follow became `missing`, the one class that authorises an irreversible action. Round 4 alone found nine such
  shapes still live: h2 subsections instead of h3; a `~~~` line closing a backtick fence; a three-backtick line closing
  a four-backtick fence; an empty decoy heading suppressing a real one later in the same comment; a one-line summary
  written on the heading line; an unclosed fence; an unclosed HTML comment; a space+tab indent; a cluster-close preamble
  above the summary. The list was still growing when the maintainer chose to remove the parser rather than patch it a
  fifth time. Each of those nine is now a fixture (`#122`-`#131`) asserting only that it never reaches `missing`.

  **The accepted price, stated plainly**: an issue whose only mention of the marker is a quotation is no longer reported
  as missing. That is a missed detection in a tool that is advisory and reactive; the expensive direction — a duplicate
  post onto an issue that already has a summary — is now unreachable by construction instead of by getting a parser
  exactly right. Fixtures `#108`/`#109`/`#114` flipped from MISSING to PRESENT to record that choice, and say so at the
  assertion. `#110` (a bare heading with nothing under it) went further in round 6 — see below.

- **The normative source shipped as a binary blob for three rounds (#295 R4)** — two NUL bytes and a 0x1F sat inside the
  jq comment that explained why control characters must be neutralised: the escapes had been pasted as the bytes
  themselves. Every symptom was silence. `grep -r` printed nothing instead of erroring; `gh pr diff` inherited the bytes,
  so grep went blind on the patch too; and the GitHub API returned **`patch: ABSENT`** for this file alone, meaning the
  +199/-19 to the file that defines the whole feature rendered on the PR as *"Binary file not shown"* — unreadable and
  un-commentable by any human reviewer. git itself still diffed it as text, because its detector only reads the first
  8000 bytes and the NULs sat at byte 8216. A PR about making a marker reliably findable had shipped its own normative
  source in a form `grep` refuses to search. The test suite now asserts the helper contains no control byte but TAB and LF.

- **Row forging was still open one codepoint over (#295 R4)** — `sanitize` used `[[:cntrl:]]`, which covers Cc only.
  Measured: TAB, LF, ESC, NEL and VT were neutralised while **U+2028, U+2029, U+202E, U+200E/200F and U+2066-2069 all
  survived** into `.title` and `.number` — enough to forge or reorder a visible row in the one section that invites
  `--retroactive`. The class now covers `\p{Zl}`, `\p{Zp}` and the bidi controls, and deliberately stops short of all
  of `\p{Cf}`: that would eat zero-width joiners and split emoji sequences in ordinary titles.

- **Two assertions that could not fail (#295 R4/R5)** — the forging tests grepped for `#9999  FABRICATED ENTRY` with two
  spaces, but the whitespace-collapsing half of `sanitize` survives any mutation of the control-character half, so the
  needle never matched and the assertion stayed green **while forging actually succeeded**. Acid exposed it: mutating
  `sanitize` turned only the tab assertion red. Both now assert on the shape of a forged row. Separately, the in-file
  claim that the `^ {0,3}` indent cap was "strictly redundant, no input can distinguish the two" was false — a space+tab
  indent distinguished them — and the comment was instructing future maintainers to delete a load-bearing line; the cap
  and the claim are both gone with the parser.

  Suite 45 -> 71 (the whole PR moves it 11 -> 71); acid red on every mechanism. Cross-checked against live data: the 43 closed issues of a
  real repo produce no output at all, and the same 43 rewound to the pre-fix state that opened #295 put **none** of the
  original eleven on the destructive path while keeping all eleven visible (10 CASING, 1 PRESENT).

- **Round 6: two predicates, because one regex was answering two questions with opposite safe directions (#295)** —
  round 5 made the presence test permissive (blockquote prefixes, unlimited indentation) and then reused the same
  regex to decide whether a comment *led* with the heading. So a comment that merely QUOTED the heading was
  announced as **"the summary is there"**, with the warning glyph withheld and the only remedy barred — the exact
  defect round 1 was failed for. Presence and leading are now separate:

  | predicate | question | direction |
  |---|---|---|
  | `present_re` / `bare_re` | is a heading visible ANYWHERE? | permissive — over-detecting withholds the destructive action |
  | `lead_re` | does this comment LEAD with one? | strict — over-detecting exonerates with a positive claim |

  The recogniser also widened, because round 5's claim that the expensive direction was "unreachable by
  construction" was **false** and every lens said so. Real summaries that still reached `missing`: an
  emoji-decorated `## 📝 Closing Summary` (this plugin's own house style — `idd-comment` ships six emoji h2
  templates), `### Closing Summary` at h3 or h4, a setext heading, a non-breaking or ideographic space inside the
  phrase, fullwidth `＃＃`, and a leading BOM. Hash count is now 1–6, decoration between the hashes and the words
  is allowed, and a line that is essentially just the phrase counts too. The file now states what is actually
  true — the destructive class is reached only when nothing in any comment resembles the heading, and the
  recogniser is deliberately generous about resemblance — instead of claiming a proof it does not have.

- **A bare heading no longer makes an issue invisible (#295 R5 verify, security)** — `## Closing Summary` with
  nothing under it classified `compliant` and was printed in **no section at all**, while `--retroactive` also
  aborts on it. Anyone who can comment could therefore silence a closed issue permanently. `casing` and
  `compliant` now require content under the heading; a bare one falls to `PRESENT` — visible, authorising nothing.

- **Prose drift is now a test, after failing four rounds running (#295)** — new suite
  `scripts/tests/closing-summary-prose-drift/`. Rounds 2–5 each fixed the lines a reviewer cited and left the
  neighbours: round 5 rewrote `CLAUDE.md:487` while line **485**, directly above it, still said "跑
  `idd-close --retroactive #N`" unconditionally, and fixed a sentence in `idd-find/SKILL.md` while the deleted
  `1-3 空格縮排` cap survived two lines away. The test greps every `.md` in the plugin for nine phrases that can
  only be true under a superseded rule and fails unless the line is explicitly marked as history. It caught both
  survivors on its first run. (It also had to be fixed for a silent failure of its own: `--include` written after
  `--` is parsed as a file operand, so the filter simply stopped applying.)

- **`--retroactive` invitations now carry their precondition (#295 R5 verify, requirements)** — two unconditional
  ones survived outside the touched files, in `CLAUDE.md` and `rules/commit-issue-reference.md`. `idd-find` had
  also fixed only the casing half of the two drift shapes #295 measured; a summary merged into the
  Implementation Complete comment still rendered as `(closed, no summary)`.

- **`--help` regression, jq-error handling, and the invisible-character set (#295 R5 verify)** — the header grew
  past the `sed -n '2,16p'` window, so Usage and the "ALWAYS exits 0" promise had silently vanished from
  `--help`; it now prints the whole block. jq quotes the offending input in its error text, which therefore
  bypassed `sanitize` entirely — that path is now stripped and capped, and the stderr file moved from a
  predictable `/tmp` path to `mktemp`. `sanitize` gained U+061C, U+200B, U+2060–U+2064, U+FEFF and the Unicode
  Tags block, while **deliberately sparing U+200C and U+200D** — they join Persian and Indic letters and hold
  emoji sequences together, and neither can forge or reorder a row. A `state` field that is absent or null now
  reads as *not closed*: it used to default to CLOSED, the one default in the file leaning toward the
  destructive action.

- **Round 7 — the defect was never in the classifier: `gh` truncates the comment set, and truncates the wrong end (#295)** —
  `gh issue list --json comments` resolves the nested GraphQL connection as `comments(first: 100)`. It is hard-capped, it
  does not paginate, and the 100 it returns are the **oldest**. Verified against a public repo rather than assumed:
  `microsoft/vscode#301011` has 155 comments and returns exactly 100, whose first `createdAt` equals REST page 1. A
  closing summary is by construction the **newest** comment, so on any issue past 100 comments it is precisely the
  element guaranteed to be dropped — and the classifier, seeing no heading, says `missing`, the one class that invites
  the irreversible `--retroactive`. **Six verify rounds worked on the classifier and none of them could have found this,
  because it is not in the classifier.** It also falsified this file's own normative definition: "NO line in ANY comment"
  was a property the filter could not evaluate, having never had all the comments. Now: issues at the cap are re-fetched
  in full per issue, and if that fetch fails the issue is marked and can never reach `missing`.

- **Round 7 — every mechanism now carries test weight, and the tests have positive controls (#295)** — round 6's acid
  was run by hand and never entered the suite, so three of its own mechanisms could be reverted with the suite fully
  green: the recogniser widening, the predicate split, and `bare_re`. Round 7's acid mutates seven mechanisms and each
  turns assertions red on its own. Getting there required two fixture repairs that are worth recording, because both are
  the same class of error the round was fixing: `#157` had to be re-shaped after the first version was claimed by
  `lead_re` and isolated nothing, and its assertion had to be rewritten after asserting "no ⚠" — which PRESENT rows also
  carry — made it fail on correct behaviour. The prose-drift suite gained **positive controls**: it plants a violation,
  proves the scan sees it, then removes it. Round 6's version passed vacuously under four independent no-op mutations.

- **Round 7 — prose no longer restates the regex at all (#295)** — three lenses independently reported the same
  CRITICAL: both destructive-gate readers still printed the round-5 pattern verbatim, and round 6's drift test was blind
  to it because a hand-maintained phrase list only knows what its author remembered to add — the faculty that had
  already failed five times. The readers now describe the intent and point at `def present_re` / `def bare_re`; the
  drift suite's primary check is mechanical, matching the *shape* of a line-anchored pattern mentioning the marker, so
  no copy can exist to drift. A dangling-pointer check asserts the named predicates really exist.

- **Round 7 — three advisory-contract holes and the silencing channel, properly this time (#295)** — a value-taking flag
  as the last argument made the script **spin forever**, which breaks the "always exits 0" promise harder than any wrong
  verdict; an empty or whitespace-only payload produced a green all-clear, the exact false reassurance its own guard
  names; and the bare-heading fix from round 6 was one character deep — `## Closing Summary` followed by `...` restored
  the invisibility, because "content" had been defined as any non-space. Content now means letters or digits.

- **`idd-close` Step 3.6 stops missing a drifted Diagnosis heading (#296)** — the residue acknowledgement found
  its Diagnosis comment with a case-sensitive `startswith("## Diagnosis")`. Any drift (`## diagnosis`,
  `##Diagnosis`, an emoji or indented variant) made `DIAG_BODY` empty, which **silently skipped** the very
  acknowledgement Step 3.6 exists to perform — reopening the write-only residue loop #105 was created to close —
  and recorded an audit reason ("legacy issue or pre-v2.64.0") that was simply false. Same loose matching as its
  sister marker, and the audit reason now states what was established rather than guessing why.

## [2.103.0] - 2026-08-07

### Fixed

- **`idd-comment --type=reply` 不再自行拼 perspective-writer 的規則路徑。** R4 段原本
  寫死 `.claude/rules/correspondence-<person>.md` 並做存在性檢查，只有存在才轉交。
  上游在 3.0.0 之後把規則位置改成有三個來源的解析順序（subject 目錄 / skill-packaged /
  legacy 單檔）＋ redirect placeholder 跟隨，該寫死路徑因此在多數新式 workspace 都找不到
  ——什麼都不傳、上游回 `status=generic`、產出未校準的 reply，**而規則就在旁邊**。
  實測於一個改用 skill-packaged 規則的 workspace：該路徑不存在，校準完全失效。
- 現在只轉交 `recipient`，由上游的 resolve 決定位置（需 perspective-writer ≥ 4.2.0）。
  **本 repo 不複述解析順序** —— 那會在第二個地方養一份會漂移的副本，而跨 repo 的漂移
  沒有任何檢查抓得到。

### Added

- **`MIN_PW_CONTRACT=4.2.0` 版本地板**，比較走 `sort -V`（semver-aware）。契約明令不可
  字面比較：`2.11.0` 在字串序裡排在 `2.9.2` 之前，`4.10.0` 排在 `4.2.0` 之前。
- **讀回 status header 並揭露**（上游 3.1.0 起為 SHALL）。`status=generic` 時必須告訴
  使用者「本次未套用對象規則」。該草稿讀起來完全正常、與已校準的無法用檢視分辨，
  header 是唯一訊號；不消費它等於這個失敗模式不存在。

### Notes

- **版本不足時 degrade 而非拒絕。** soft integration 的既有姿態是「缺席也能用」；把它
  變硬會讓沒升級的使用者連 reply 都發不出來，而現況只是少了校準。
- **誠實邊界**：`status=generic` 無法區分「該對象本來就沒有規則」（首次通信，正常）與
  「有規則但沒拿到」（真問題）——上游回傳同一個值，是其 #6 明列的 known residual。
  揭露文字因此只能中性陳述，不暗示出錯。


### Fixed

- **`idd-plan` advertised no diagnosis precondition, so AIs routed users around `idd-diagnose` (#276, Phase 1)** — a user's AI told them to skip `/idd-diagnose` and run `/idd-plan` directly; following that advice hits `idd-plan`'s hard abort. The advice was *correct on the information the AI could see*. The plan↔diagnose ordering lived on three surfaces, and the only one readable at routing time was silent about it: `docs/workflows.md` `P-plan-gated` (never auto-loaded), `skills/idd-plan/SKILL.md` Step 0 hard abort (loads only *after* the skill is already chosen), and the frontmatter `description` — the sole input to the choice — which named no precondition and positioned the skill purely relative to `idd-implement`. Combined with an effort-minimizing read of "plan" as a superset of "diagnose", the mis-route was structural, not incidental. `idd-plan`'s description now states the precondition **and the remedy** (`run /idd-diagnose #N first`), so a mis-routing AI is handed the correct next step rather than merely a warning it will learn to avoid. `README.md`'s skill row was reworded off the tier-spectrum vocabulary ("sits between Simple and Spectra") onto user vocabulary (when you reach it, what happens if you don't). The hard abort itself is unchanged — implementation stays the source of truth; this closes the docs/metadata gap around it.
- **Four sibling skills off the frontmatter house pattern** — measurement during planning found the defect was family-wide, not a one-file slip (diagnosis had predicted one): `idd-clarify` (no `Use when` / `防止的失敗`), `idd-comment` (no `Use when` — it had the semantic equivalent, "用於…時", but not at the position an AI scans), `idd-all-chain` and `idd-report` (no `防止的失敗`). All five are fixed together per the #129 shared-abstraction contract and the #44 lesson that fixing only the triggering member costs a second close.

### Added

- **`skill-description-contract` drift-guard suite** — the forcing function the convention never had. Iterates every `skills/*/` and asserts, per skill: the frontmatter carries a non-empty `description` (A1), which states when to reach for the skill (A2, `Use when`) and what failure it prevents (A3, `防止的失敗`); skills in an explicit `DIAGNOSIS_DEPENDENT` allowlist must additionally name the diagnosis precondition (A4). New skills are covered by construction — the glob picks them up, so shipping one without the house pattern is immediately RED. Two limits are documented in the suite header rather than papered over: it asserts **presence, not quality** (`Use when: 需要時` would pass — prose depth stays review's job, same stance as `docs-catalog-sync`), and A4 is an explicit list rather than derived, because the obvious derivation ("any skill whose body tells the user to run `/idd-diagnose` first") false-positives on `idd-close`, where that string is a meeting-deliverable fallback and not close's own precondition (close gates on verify).

### Tests

- New suite `skill-description-contract`, 56 assertions. TDD-verified both directions: RED at exactly 8 failures against the pre-fix tree (`idd-plan`×3, `idd-clarify`×2, `idd-comment`/`idd-all-chain`/`idd-report`×1 each), GREEN 56/0 after; anti-placebo pass reverted `idd-plan` alone and confirmed exactly its 3 assertions flip back while the other 53 hold (the #119 placebo-gate failure class). The allowlist also self-guards — a renamed or deleted `DIAGNOSIS_DEPENDENT` entry fails loudly instead of silently asserting nothing. Aggregator 41 suites, 0 fail.

### Notes

- #276 stays **open**: this is Phase 1 only. Phase 2 — generating a wiki workflow flowchart from `docs/workflows.md` so the 31 paths are legible without reading the catalog — is deliberately unbundled. It has three open design questions (parse contract, push mechanism, how to render 31 paths) and writes to a second git repo, so binding the root-cause fix to it would leave the mis-routing shipping meanwhile.

## [2.101.0] - 2026-07-19

### Added

- **Reply layer-3 third-party payload tier floor (#272, Spectra `add-reply-thirdparty-tier-floor`)** — closes the #269 verify DA-3 gap: `--type=reply` is the only type mandating third-party verbatim reproduction, yet `SCRUB_LEVEL` is repo-visibility-keyed, so the characteristic case (third-party words posted to the user's OWN repo) resolves to WARN/LIGHT and never ENFORCE. Proportionality analysis: layers 1–2 (comment URL / issue-body) re-quote content already on this repo's remote — zero new exposure, tier default kept; **layer 3 (user-pasted external text) is the one channel where NEW third-party verbatim content first reaches the remote** — so the floor binds layer 3 only. Three-piece contract: (1) `rules/privacy-scrubbing.md` new normative section — LIGHT does not apply to `points-from=user-pasted` replies regardless of visibility; minimum WARN + explicit user confirmation; unattended contexts refuse to post (no human present to confirm); (2) SKILL R1 — attended AskUserQuestion confirm (with redact option) / unattended refuse, replacing v2.100.0's necessary-but-insufficient "heightened self-review" prose; (3) `gh-egress.sh` mechanical net item 4 (3→4, the separate change the rules file requires): body carrying both `type=reply` and `points-from=user-pasted` marker tokens at attested `light` → exit 13 (attestation band — the level is invalid for this payload, the body needs no redaction). Matches IDD's OWN structured metadata marker tokens only — zero semantic content matching, net boundary discipline unchanged. Marker-less bodies bypass by construction: the SKILL confirm is the primary gate, the wrapper is belt-and-suspenders.

### Tests

- gh-egress suite +3 (tier-floor refuse at light / dispatch at warn / layer-1-2 unaffected — 60 assertions); idd-comment-reply suite +6 (SKILL floor clauses + rules section anchors — 33 assertions). Aggregator 40 suites, 0 fail.

## [2.100.0] - 2026-07-18

### Added

- **`/idd-comment --type=reply` — human-facing point-by-point reply (#269, Spectra `add-idd-comment-reply-type`)** — a seventh comment type for correspondence written *to a human collaborator* (a review author, an advisor), not for the audit trail. Every prior type is audit-facing; `reply` is the recipient-facing one. Structure: each of the counterpart's points quoted **verbatim** as a blockquote → what changed and where (file / section / theorem) → an anchor to the evidencing commit / PR / merge SHA → an honest per-point status, closing with an overall state line. Required flag `--points-from` resolves through a three-layer chain (explicit comment URL → default issue-body Original-text blockquote → user-pasted fallback); paraphrasing the counterpart's own words is forbidden. A **verify-before-claim** gate (same family as `idd-close`'s Step 1.6 semantic gate) refuses to mark a point resolved without evidence found via `git log --grep "#N"` / merged-PR state — unevidenced points stay `open`/`pending`. **perspective-writer soft integration**: `check-plugin-presence.sh perspective-writer perspective-writer` present → the anchored draft is calibrated through `perspective-writer:perspective-writer` for voice / recipient tone; absent → a one-line notice with the two install commands is printed and the structurally-complete draft is posted anyway (graceful degrade, NO install-time dependency — the deliberate opposite of the superpowers hard-dependency, because calibration is an enhancement, not a canonical-process substitute). Ordering invariant: referent anchoring (verbatim quotes, verify-before-claim, SHAs/refs) completes **before** calibration, and calibration must not alter anchored facts. `reply` is additive to closing summaries — it never substitutes for one. Egress unchanged (gh-egress choke-point + scrub/mention attestation). Motivated by the #141 6-point review-reply that took two rounds of verbal steering to shape.

### Tests

- New drift-guard suite `idd-comment-reply` (19 assertions locking the SKILL contract: type-table + Step-2 required-field row, reply template + metadata marker, three-layer points source + verbatim ban, verify-before-claim gate, presence-check coordinates + both degrade install literals + no-install-dependency clause, anchoring-precedes-calibration invariant, additive-audit posture, and the docs-catalog `reply` entry). Aggregator 40 suites, 0 fail.

### Related

- Depends on the standalone perspective-writer marketplace extraction (PsychQuant/psychquant-claude-plugins#116 — `PsychQuant/perspective-writer` v2.10.0) so the degrade notice's install command is meaningful to public IDD users. The perspective-writer-side EXTERNAL-CONSUMER CONTRACT for a programmatic calibrate-draft entry is tracked separately (PsychQuant/perspective-writer#1); this change depends only on presence-check + graceful degrade.

## [2.99.1] - 2026-07-18

### Fixed

- **README stale pins + docs catalog drift (#267)** — README carried three `gpt-5.5` pins (skill / dependency / prerequisites tables) plus a stale "vendored codex-call, three-tier degrade" claim, all invisible to the drift-guards; docs/workflows.md + skill-dimensions.md lacked idd-find / idd-ask (and idd-config, a pre-#122 legacy gap). Backfilled to v2.99 reality: five new path entries, three matrix rows, D12 4th member. Via PR #268.

### Tests

- **Guard-net expansion (systemic prevention, both directions)** — `model-generation-sync` refutes now cover README + both catalog docs (31 assertions; the widened net immediately caught two pins the manual pass missed), and the new `docs-catalog-sync` suite requires every `skills/*/` directory name to appear in a catalog doc — the #122 root cause (no forcing function for backfill) is now test-detectable. 38 suites, 0 fail.

## [2.99.0] - 2026-07-18

### Added

- **`/idd-ask` — grounded QA over the issue corpus (#72, Spectra `idd-ask-skill`)** — the surfacing family's 4th member, mirroring `/spectra-ask`: question → decide-to-search gate (greetings/meta skip; bug-shaped questions NEVER trigger diagnose — at most a one-line `/idd-issue` pointer) → retrieval delegating `idd-find`'s search backend (the family's never-rebuild-a-read-only-query rule, first applied between primitives) → full-text read of top-N hits (default 5, `--limit` capped at 10 — the honest token-cost boundary) → grounded synthesis: first line blockquotes the question, every claim carries an issue/comment citation, source priority closed-with-PR > open > orphaned comment with conflicts surfaced not silently resolved, ending with `### Referenced Issues`. Corpus silence is reported honestly — training memory is not corpus. Read-only allowed-tools locked. First live run of the #140 fourth-member procedure: the Q3 (delegating-consumer) weak hit is recorded in `surfacing-primitives.md` with the spectra-ask isomorph judgment, as precedent for future weak-Q3 candidates. Via PR #266.

### Tests

- New drift-guard suite `idd-ask` (17 assertions: grounding contract verbatim + family obligations + discoverability surfaces); aggregator 37 suites, 0 fail.

## [2.98.0] - 2026-07-18

### Changed

- **Codex channel goes full-dependency (#264, Spectra `codex-channel-dependency`)** — user ruling: "完全依賴，跟 superpowers 一樣". The vendored `bin/codex-call` is **deleted** (divergence audit: it trailed pai 2.18.0 by four security/correctness fixes — token-exp NSNumber parse, OAuth-file umask 0o077, RFC-3986 form-encoding, post-flock re-read — so the switch is a net upgrade). Executable resolves from the pai plugin cache (`PAI_CODEX_CALL`; `MIN_PAI` bumped to **2.19.0**, the pai#22 `codexModel`/`codexEffort` contract floor — 2.18.0 would silently ignore the args). Governance resolves from codex-pro's newly-officialized EXTERNAL-CONSUMER CONTRACT (`MIN_CODEX_PRO=0.7.0`: machine-readable `defaults.json` base + global/project `profile.yaml` overlay, codex-pro#7) and is passed explicitly on all three call paths. IDD's tree now contains **zero model pins**. Dependency wiring mirrors the superpowers shape (#209): install-time `dependencies` entry, `allowCrossMarketplaceDependenciesOn`, `check-plugin-presence` pre-flight, fail-fast with a one-step install instruction, no soft fallback. Upstream shipped first: codex-pro 0.7.0 + pai 2.19.0 (both marketplaces synced).

### Tests

- `model-generation-sync` reshaped to the v2 contract: a re-vendored `bin/codex-call` is itself a failing assertion; SKILL must carry both version gates + the install instruction. RED 17/8 → GREEN 25/0; aggregator 36 suites 0 fail.

## [2.97.0] - 2026-07-17

### Added

- **Composable verification profiles (#258, Spectra `verify-profiles`)** — `idd-verify --profile <name>` (`code` default / `prose` / `academic` / config-registered custom) switches the (lens set, DA focus, input-source default, freshness) four-tuple; new canonical `references/verify-profiles.md` is the single source both ensemble backends consume. New input sources `--file <path>` / `--dir <path>` (mutually exclusive with git sources; git worktree optional — posting target still config-resolved). File-mode freshness gate: SHA-256 snapshot before dispatch, re-hash before verdict, mismatch refuses (the #228 gate's non-git equivalent, never silently exempted). Custom profiles via config `verify_profiles` (built-in wins on collision; unknown `--profile` fails loud). `code` stays byte-identical (verbatim drift-guard lock). Via cluster PR #261.
- **`/idd-find` — surfacing-only semantic lookup (#139, Spectra `idd-find-skill`)** — free-text query → GitHub search relevance over the **open+closed** corpus; hits overlaid with IDD phase, open-PR ref, and Closing-Summary presence (archaeology signal). Read-only (allowed-tools locked), filter flags rejected with an idd-list redirect, v1 honesty line (lexical relevance disclosed every run; embedding stays residue), empty results degrade honestly. Usecase-routing scenario 29. Via cluster PR #263.
- **Dashboard comment contract (#133)** — new `references/dashboard-comment.md`: one human-facing narrative snapshot per issue (`<!-- idd:dashboard -->` marker + current-state/Blocking/what-you-should-do/last-updated-by template), updates bound to **phase transitions only** (≤5 per lifecycle — the #116 fatigue class is the design constraint), explicit division of labor vs body Current Status. All four lifecycle SKILLs wired at their transition point. Via cluster PR #262.
- **`idd-report --rollup` (#134)** — cross-issue human triage view consuming the dashboard contract (marker-located, O(1) comment per issue): need-attention-this-week / in-progress / stalled >14d / recently-closed 7d, with #86 registry owner mapping (display-only). **Pull-only invariant**: snapshot-only, never writes back, never notifies (locked into the drift-guard). Via cluster PR #262.
- **`sdd_bias` config switch (#252, Spectra `sdd-bias-switch`)** — opt-in `"high"` reroutes a complexity hard-gate hit from Plan to `Spectra via hard-gate (sdd_bias)` (v2.50 ` via ` suffix convention); absent/default/invalid stay byte-identical Plan (absent-safe silent degrade). Acts only at the hard-gate exit — Layer 2 qualification, Layer P, and the Simple default untouched. Via cluster PR #260.
- **Layer V unattended deferred-record (#120)** — registry literal `unattended-auto-Step-3.4-layerV-deferred`; when Layer V triggers under unattended mode the auto-proceed now appends a structured `#### Layer V Deferred Record` (V1/V4 + catch-up command) to the Diagnosis comment, and idd-all Phase 6 Action-items aggregates it (second scan source: comments; #137 isomorph). Attended paths unchanged. Via cluster PR #260.
- **Surfacing-primitives family doc (#140)** — new `references/surfacing-primitives.md`: D12 axis (Surfacing vs Lifecycle), the two-way iron rule (primitives never smuggle state writes; lifecycle skills delegate read-only queries), 4th-member boilerplate checklist and three-question review gate. Via cluster PR #263.

### Changed

- **Model-generation sync (#251)** — live probe confirmed `gpt-5.6-sol` xhigh; the codex generation is now pinned in exactly ONE place (`bin/codex-call` default, `gpt-5.5` → `gpt-5.6-sol`). idd-verify's codex invocations inherit the default (explicit `--model` dropped); all SKILL/reference prose generation-neutral (`gpt-5.x`); idd-route candidate renamed `codex-xhigh` with an append-only stats migration note. New drift-guard `model-generation-sync` (19 assertions) locks the single-pin contract. Via cluster PR #261.
- **Docs path catalog completed to v2.96 reality (#122)** — `docs/workflows.md` gains P-meeting / P-batch-drain / P-discussions-intake / P-clarify-audit, decision-tree Q1.5 meeting branch + hard-gate note, idd-clarify rows in both matrices; stale enforce-Sup footnote replaced. `docs/skill-dimensions.md` D12 slot realized post-merge. Via PR #259.

### Tests

- 5 new drift-guard suites (`verify-profiles`, `model-generation-sync`, `dashboard-comment`, `idd-find`, `layerv-deferred`) + extensions to `complexity-hard-gate`; aggregator now 36 suites, 0 fail.

## [2.96.0] - 2026-07-13

### Changed

- **gh-egress refusal exit-code band ≥10 (#227)** — wrapper-origin codes decouple from gh's native space: 10=privacy net, 11=mention net, 12=unscannable body-file, 13=attestation missing/invalid, 14=usage/malformed args. Invariant: the wrapper never exits <10 on its own; any rc<10 is gh's code flowing through `exec` — unattended callers split "gate refusal → fix content" from "gh failure → fix auth" on `$?` alone. Tests re-anchored + a gh-native-passthrough guard (stub gh exit 4 surfaces as 4). Via cluster PR #256.
- **Unified python3 content-net scan (#225)** — one python3 parser replaces the jq/no-jq dual path whose results diverged per machine (a secret path under `mcpServers[].env` dispatched on jq machines, refused on no-jq ones). Taxonomy: projects keys ∪ path-shaped string values under sensitive key names (`key|token|secret|credential|password|auth|env`); public tool paths stay un-flagged. python3 absent / parse failure fails CLOSED to the bash-only wide net. Via cluster PR #256.
- **gh-egress Phase 2 rollout (#226)** — every executable comment/edit call site in idd-comment, idd-diagnose, idd-implement, idd-verify, idd-close and idd-update now dispatches through `scripts/gh-egress.sh` with `--scrub-attested` (+ `--mention-attested` where mentions occur) — the #117 mention net and privacy nets are mechanically enforced on the comment channel, not just prose discipline. New drift-guard `gh-egress-rollout/` (24 assertions: wrapper presence + verbatim refutes of every pre-rollout raw call line). Via cluster PR #256.
- **idd-edit batch × R5 semantics (#158)** — mixed-OWNER batches now use per-comment refuse + continue (decided scenario-C option i): the R5 author-gate refuse records the target and continues instead of killing the whole batch mid-loop. New Step 7.5 batch outcome report (`edited/refused` counts + highlighted `✗ REFUSED` rows with the override hint); exit contract 0 iff no refusals, 4 otherwise (single-target degenerate-equivalent). `--override-user-content` codified as all-targets + shared reason. Fixture 14 (8 prose-contract checks) joins the idd-edit suite (31/31). Via PR #257.

## [2.95.0] - 2026-07-11

### Added

- **Discussions intake bridge (#221)** — GitHub Discussions (Q&A / Ideas) are a real intake channel IDD was blind to (che-ical-mcp discussion 105: an entire bug lifecycle invisible to `idd-list`). `idd-list --discussions` (**opt-in**, Step 2.7): `hasDiscussionsEnabled` probe (disabled / query failure → one-line skip, never aborts) → GraphQL fetch (first 50) → filter (Q&A/Ideas ∧ `answerChosenAt: null`) → dedup (any issue referencing the URL) → dedicated `Discussions (actionable)` block with `→ /idd-issue --from-discussion <url>` next-steps. `idd-issue --from-discussion <url|number>` (Step 1.7): seeds the draft with `## Provenance` (URL + author + verbatim blockquote of the opening post), flows through the unchanged pipeline, then drafts a back-reference reply — **draft-and-confirm; unattended never posts**. **Cardinal rule: never auto-file** — the bridge surfaces, the human judges. Contract + GraphQL templates single-sourced in `references/discussions-intake.md`. Spectra change `discussions-intake-bridge`; drift-guard `discussions-intake/` (30 assertions). Via PR #255.
- **idd-verify diff-freshness gate (#228)** — `FROZEN_SHA` recorded at diff-freeze (PR head oid in PR mode); new Step 2.9 compares it against current HEAD before merge/aggregate — mismatch **refuses the aggregate** and requires re-freeze + a delta round (DA-CRIT-1 live-incident handling, now mechanical). Normative discipline: no mid-verify commits; fixes accumulate to round end. Drift-guard `verify-diff-freshness/` (10 assertions). Via PR #253.
- **IDD_CALLER registry (#161)** — `references/idd-caller-registry.md` codifies the cross-skill env-var convention (5 current values, reader contract `fetched_by`, unset fallback `idd-skill`, deliberately-informal validation). Drift-guard `idd-caller-registry/` does a **dynamic tree sweep**: any future `IDD_CALLER=` value without a registry row turns RED — the review surface #154's silent 6th value lacked. Via PR #254.

## [2.94.0] - 2026-07-10

### Added

- **Selective git auto-tag (#85)** — IDD now tags two high-value milestones so you can jump back to a stable checkpoint with `git checkout` instead of hunting commit hashes: `idd-issue` tags `idd-{N}-baseline` at the local default-branch HEAD (the rollback anchor = where main was when the issue opened, Step 3.6), and `idd-verify` tags `idd-{N}-verified` at the Aggregate-PASS snapshot (review-ready, Step 4.5; cluster-aware, tags each ref'd `#N`). Only these two points are tagged — no `diagnose`/`plan`/`implement` tags — so the tag namespace stays clean (phase-level tagging stays manual by design). New config `auto_tag` (`enabled` **default-ON**, opt-out via `enabled: false`; `baseline_format` / `verified_format` / `push_remote`), documented in `references/config-protocol.md` with an explicit repo-wide-side-effect note (tag creation includes a `git push`). Tagging is **idempotent** (existing tag → skip; re-runs never re-tag) and **graceful-skip** on any push failure (fork / no-permission / rejected → warn + continue, never aborts the workflow). New drift-guard `scripts/tests/auto-tag/test.sh` (27 assertions, RED→GREEN). Via PR #250. Motivated by `PsychQuantHsu/psychophysical_representations#30` (an 8-phase rewrite that proved manual milestone tags are a near-zero-cost checkpoint handle).

## [2.93.1] - 2026-07-09

### Added

- **Collaborator identity registry in idd-config (#86)** — an optional `collaborators[]` config field so IDD can resolve a person's alias / email / display-name → their GitHub `@login` **without guessing** (the hard rule from `rules/tagging-collaborators.md`). `github_login` is required (charset `A-Za-z0-9-`); `role` / `aliases` / `email` optional. **PII boundary**: `email` is personally-identifiable → private/gitignored config layer only, never committed/public, and `idd-config validate` emits a PII reminder when it sees one. `rules/tagging-collaborators.md` gains **Step 2.5**: consult the registry *first* as an accelerator (resolves nicknames / romanizations / student IDs the raw API list can't) — but a hit is still **existence-verified via `gh api users/<login>`** before any mention (the table can go stale), and a miss falls through to the Step 3 API fuzzy-match. `idd-config validate` checks `github_login` format, globally-unique `aliases`, and the PII reminder. New drift-guard `scripts/tests/collaborators-schema/test.sh` (12 assertions). Via PR #247.
- **Discussion-metadata helper for idd-issue (#141 + #142)** — new **Step 3.5** surfaces GitHub sidebar metadata (assignee / label / milestone) for discussion-type issues (advisor briefing / review-feedback / awaiting-decision). A deliberately **Lean-v1** slice: detection via `--discussion` flag + a **default-off**, config-opt-in body heuristic (`discussion_metadata_heuristic`) so standard bug/feature issues are never disturbed; assignee resolved via the #86 registry; label `discussion` (config-overridable `discussion_label`); milestone time-bound-gated. **Surface-only contract**: attended → `AskUserQuestion` per sub-step; **unattended → never auto-sets outward-facing metadata** (surfaces a "suggested (not applied)" block instead). `blocked-by` native-relationship suggestion is documented-deferred (Lean-v1). #142 hardens the label path against blind `--add-label` (GitHub can silently auto-create a default-white label): `label_exists()` pre-add existence check (exact match), verify-by-read after create, and a cache-lag hint. New drift-guard `scripts/tests/discussion-metadata/test.sh` (14 assertions). Via PR #248.

## [2.93.0] - 2026-07-08

Reshape Plan / pre-implementation tier — Cluster C (#129 #57 #111), delivered via the `reshape-plan-preimpl-tier` Spectra change (PR #249). Three ratified decisions designed together because #129 and #57 both alter `idd-diagnose` Step 3.5 routing.

### Added

- **`meeting` first-class issue type (#57)** — meeting-first routing: a deterministic `type=meeting` field is evaluated **before** the Layer 1 disqualifier / Layer V / Spectra / #129 hard gate / Layer P (`idd-diagnose` Step 3.4 short-circuit + Step 3.5 first step). Meeting issues get a Phase A/B/C deliberation Strategy (agenda / decision points / action items) instead of the code-centric Files & Changes, an `idd-plan` skip-chain (no `/idd-implement` TDD loop), and a **self-contained `idd-close` gate**: `type=meeting` bypasses the generic checklist gate and instead scans the authoritative meeting deliverable (latest `## Meeting Plan` Phase C → fallback to the diagnose `### Strategy` Phase C → block on neither), each action item requiring a `[x]`/`[~]`/`[-]` disposition; closing = decision→action mapping, no `/idd-verify`. New spec `openspec/specs/meeting-issue-type/`; drift-guard `scripts/tests/meeting-issue-type/` (37 assertions).
- **Complexity hard gate (#129)** — a MUST-trigger escalation to Plan when a change touches **≥5 files of one interdependent concept OR a shared abstraction** (data structure / helper interface / constants used by many callers). Layered *above* Layer P, escalate-only; the Simple default is preserved (no over-trigger flip). Wording keys on "interdependent concept" rather than bare file count so N unrelated single-file edits don't falsely escalate. New spec `openspec/specs/complexity-hard-gate/`; drift-guard `scripts/tests/complexity-hard-gate/` (44 assertions).

### Changed

- **superpowers pre-implementation hand-off (#111)** — a README IDD ↔ superpowers stage-mapping table (idd-issue / brainstorming / writing-plans / idd-implement / idd-verify / idd-close, marking verify ensemble + close audit trail as IDD-only) plus a **non-binding** `idd-issue` Step 5 pointer (design-heavy issues print `→ 若要先 brainstorm 對齊方向: superpowers:brainstorming`; the skill does not auto-invoke). No self-built `idd-brainstorm`/`idd-write-plan` skill — delegating to the superpowers hard dependency, per `deep-integration-over-hardcode`. Spec `openspec/specs/superpowers-integration/` extended (+8 requirements); drift-guard `scripts/tests/superpowers-staging/` (12 assertions, incl. a "pointer ≠ delegation" invariant).

Verified across 5 rounds of 6-AI adversarial ensemble review (routing-doc drift → stale normative artifacts → meeting-gate self-contained redesign replacing a leaky whitelist bolt-on → full Spectra-omission sweep → operational meeting-gate defects). Drift-guards lock the mechanisms, not just canonical strings.

## [2.92.1] - 2026-07-06

Hotfix for a load-breaking regression in 2.92.0.

### Fixed

- **`parallel-ai-agents` install-time dependency pointed at the wrong marketplace.** 2.92.0 (#219) promoted `parallel-ai-agents` to an install-time hard dependency but declared its `marketplace` as `psychquant-claude-plugins`, where the plugin does not exist — it ships from its own `parallel-ai-agents` marketplace (`PsychQuant/parallel-ai-agents`). Dependency resolution failed at load time, so the whole `issue-driven-dev` plugin reported `failed to load` and every `/idd-*` skill silently disappeared on reload. Corrected both `plugin.json` `dependencies[].marketplace` and the marketplace-root `allowCrossMarketplaceDependenciesOn` allowlist to `parallel-ai-agents`.

## [2.92.0] - 2026-07-06

Batch drain release — 23 issues verified/closed through 16 merged PRs (#223, #229-#243), driven end-to-end by `/idd-all` multi-issue batch mode（本 plugin 的最大規模 dogfood）。

### Added
- **unattended-contract**（#123/#222/#211, PR #238）：state-file 訊號（`.claude/.idd/state/unattended.json`，TTL 24h）+ `lib/unattended-state.sh` + `references/unattended-contract.md`；TTY heuristic 廢除（harness 恆真）；idd-all/chain 依賴 early gates（superpowers hard、spectra Phase 3b.0 hard）
- **gh-egress unconditional @-mention net**（#117, PR #229）：escape-or-attest 契約、`--mention-attested` flag、entity-encoded/短格式/URL-span 邊界；tagging rule 掃描改 unconditional
- **idd-close Step 6.3 doc-sync sweep**（#220, PR #239）：case-insensitive README*/CLAUDE.md 枚舉 + staleness 判定 + update-or-surface
- **測試聚合器 + GitHub Actions CI**（#217, PR #234）：`run-all-tests.sh`（timeout watchdog、fail-tail surfacing）+ `tests.yml`；21 suites
- **idd-list blocked-state awareness**（#84, PR #240）：actionable/blocked 分組 + 全 blocked banner
- **config Mechanism 3.5 submodule 路由**（#162, PR #235）：`lib/resolve-submodule-route.sh`、`submodules: auto|off`、never-silent
- **check-plugin-presence enabled-state 偵測**（#212, PR #232）：installed-but-disabled → exit 3 + enable 指令
- **monorepo host plugin 消歧**（#68, PR #242）：`lib/resolve-plugin-candidates.sh` cwd-specificity 排序
- **assert-helpers 安全 helper 對**（#188, PR #233）：eval-content ban + `assert_output_grep`/`refute_output_grep`
- 新測試 suites：git-attributes、bridge-path、doc-sync-sweep、unattended-state、submodule-routing、resolve-plugin-candidates、check-diagnosis-readiness（#61）、run-all-tests-self、assert-helpers — 12 → 21 suites

### Changed
- **pai 升 install-time dependency + vendored fork 刪除**（#219, PR #237）：`dependencies` 增列 `parallel-ai-agents@psychquant-claude-plugins`；idd-verify Tier 鏈 3→2（canonical → manual）
- **idd-verify DA sequenced-spawn**（#130, PR #237）：Tier-3 manual 的 DA 改 coordinator 序列 spawn，polling/sentinel 機制退場（#119 R2 socket-crash 窗消滅；live 對照 17min → 8.5min）
- **spectra-archive-post-ic flag 分離**（#172, PR #236）：`--force-linked-issue`（authoritative, existence-checked）vs `--linked-issue`（消歧, membership-checked）；empty-set escape hatch 移除
- worktree 公約統一於 managed helper（#169, PR #243）；bridge state 遷移至 `.claude/.idd/state/bridge.json`（#199, PR #231）
- `.gitattributes` line-ending 政策（#216, PR #223）+ merge-completeness fixtures 環境自足（#224, PR #230）

### Audit records（comment-only deliverables）
- #210 套件綁定 vs deep-integration 判準（7符合/1例外/2已收載體）；#215 rules 歸位（12/12 留原位）

### Fixed
- #187（duplicate of #186）、#222（TTY 恆真誤判 attended session）

## [Unreleased]

### Changed

- **BREAKING — superpowers becomes a hard install-time dependency; TDD / bug-RCA / pre-completion disciplines delegate to it (#209, v2.90.0)** — `plugin.json` now declares `dependencies: [{name: superpowers, marketplace: claude-plugins-official}]` (auto-installed when installing this plugin; unversioned — the official marketplace publishes no `{name}--v{version}` tag line to constrain against) and the root `marketplace.json` allowlists `claude-plugins-official` via `allowCrossMarketplaceDependenciesOn`. Three delegation sites replace IDD's built-in process narratives with the canonical superpowers skills: `idd-implement` Step 3 TDD loop → `superpowers:test-driven-development`, `idd-implement` Step 5b pre-completion check → `superpowers:verification-before-completion`, `idd-diagnose` bug root-cause framework → `superpowers:systematic-debugging`. IDD keeps its issue-anchored wrapper discipline (commit `Refs #N`, scope guard, Diagnosis Report / Implementation Complete formats). `check-plugin-presence.sh` gains an optional third argument for skill-level pre-flight (highest installed version via `sort -V`, mirroring the pai D1 resolution; skill-name traversal-hardened; 15-assertion fixture suite at `scripts/tests/check-plugin-presence/`). On a missing plugin or missing skill the delegation site **aborts** with the one-step install command (`claude plugin install superpowers@claude-plugins-official`) — no vendored fallback, no silent degrade (owner's hard-dependency ruling, #209 Clarity row 1). Keep list untouched: idd-verify ensemble (pai canonical), worktree isolation, planning. Requires Claude Code v2.1.110+ (dependency resolution) / v2.1.143+ (transitive enable). NEW dev-only project rule `.claude/rules/deep-integration-over-hardcode.md` codifies the「深度整合 >> hard-coded」criteria chain with the pai and superpowers exemplars. Spectra change `idd-depend-on-superpowers`.
- **idd-verify now depends on parallel-ai-agents' canonical ensemble engine (#207)** — per the owner's direct-dependency ruling (recorded verbatim on pai#20), the workflow backend resolves through a three-tier chain: (1) the **installed pai engine** (plugin-cache discovery, `sort -V` highest, version gate `>= 2.18.0` — the start of the `agentModel` + STABLE external-consumer contract; a pre-contract engine would silently drop `agentModel` and reintroduce #205, so it is never used), configured via `profile:'custom'` with the four IDD lenses (focus text identical to the vendored `LENSES`), the DA refutation focus, a DATA_GUARD-prefixed `contextBlock` (double-wrapped by pai's own sentinel machinery), `diffFile`, IDD's own vendored `codexCallPath`, and the resolved `IDD_AGENT_MODEL` as `agentModel`; (2) the now-**FROZEN vendored fork** as fallback (banner added — new features go upstream to pai); (3) manual fan-out. Notice + Engine lines disclose the resolved backend and, for canonical, the pai version and `stats.dispatchModel`. Ships safely before pai 2.18.0 is installed — the chain simply keeps using the fallback until the canonical engine lights up. Spectra change `idd-verify-depend-on-pai-engine`; interface defined in pai#20's officialized contract.

### Added

- **User-facing rule injection — SessionStart hook + canonical rule promotion (#214, v2.91.0)** — the commit issue-reference discipline (#213) now reaches plugin USERS, not just this repo's maintainer sessions. NEW `rules/commit-issue-reference.md` is the user-facing canonical (four iron rules; the dev-layer copy shrinks to a ≤10-line distillation pointing back — no parallel full texts, per the deep-integration anti-duplication criterion). NEW `hooks/hooks.json` + `hooks/session-start-commit-rule.sh` inject a ≤5-line static distillation into every session (the only ambient channel that covers manual commits outside skills — plugin-root CLAUDE.md never loads into project context); the line ceiling and token alignment with the canonical file are hard-locked by the NEW drift-guard suite `scripts/tests/session-start-commit-rule/` (22 assertions). `idd-implement` / `idd-all` commit sections gain skill-scope pointers. The layering criterion itself (beneficiary axis: user-behavior rules ship with the plugin, maintainer-decision rules stay dev-only) is documented as a dev-layer rule for the full re-homing sweep tracked in #215. Spectra change `rules-layering-user-injection`.
- **Explicit dispatch model for all verify fan-outs — default `opus` (#205)** — every ensemble agent dispatch now carries an explicit Claude model instead of inheriting the session's main-loop model (which, on high-tier sessions, burned 563k–1,092k subagent tokens per verify round and killed a lens agent at a session limit mid-run). `ensemble-workflow.js` resolves `AGENT_MODEL` from the new `args.agentModel` (whitelist `sonnet|opus|haiku|fable`, absent/invalid → `opus` as a legacy-caller backstop) and passes `model: AGENT_MODEL` at all 3 `agent()` sites (4 lens reviewers, the codex-runner Bash-agent, devil's-advocate); the return value now includes `dispatchModel`. `idd-verify` SKILL.md gains a pre-engine resolution step: `IDD_AGENT_MODEL` env var overrides, unset → `opus`, invalid → **abort with a usage error** (fail-loud; a typo'd override must not silently dispatch on a different tier). All 5 manual fan-out `Agent()` templates, the Step 2.5b retry spawn, and the `team` engine carry the same explicit model; master-report Engine lines disclose it (`model: ${AGENT_MODEL}`). The rule applies uniformly across the plugin's other fan-outs (verify round caught the first literal-grep inventory as structurally blind to prose-described dispatch): `idd-diagnose`'s #182 parallel fan-out and `references/parallel-orchestration.md` now require the same explicit model, and the vendored `spectra-archive` / `spectra-audit` / `spectra-apply` reference copies get doc-only alignment (that tree is a third-party reference, not in this plugin's execution cycle — the canonical rule lives in idd-verify). Both layers fail loudly on an explicitly invalid value (skill: `exit 64`; workflow: `throw` before any dispatch); only an absent `agentModel` falls back to `opus`. **Model routing confirmed live** (run `wf_6c1d8ee6-5f3`): a claude-fable-5 session dispatching with `agentModel:'opus'` produced six agent transcripts all recording `claude-opus-4-8` — a genuine tier downgrade, and the returned `dispatchModel` (now preferred by the Engine disclosure line) matches what actually ran. Directionality caveat documented: the default only lowers burn when the session tier is above opus; sub-opus sessions should set `IDD_AGENT_MODEL=sonnet|haiku` explicitly. Codex's gpt-5.5 side is exempt by design (cross-model lens) — only the driving agent is pinned. Spectra change `agent-dispatch-model-default`; tracking sibling: parallel-ai-agents#20.

- **Privacy-scrubbing gate — Phase 1 (#202)** — a repo-aware privacy gate now runs before GitHub issue egress. Detection is **LLM semantic self-review** (no maintained regex denylist / name-detector — design D1); enforcement is a single deterministic choke-point wrapper **`scripts/gh-egress.sh`** (design D2) that all egress routes through instead of raw `gh issue create/comment/edit`. The wrapper (a) **refuses dispatch without a `--scrub-attested <enforce|warn|light>` attestation** (Open Question Q1 resolved: per-call required flag whose value is the resolved repo-visibility strictness — not an env var), and (b) runs a tiny mechanical last-resort net catching **only 2 zero-tolerance literal items** — an absolute `/Users/<name>` home path and verbatim `~/.claude.json` content — with no semantic pattern matching. Strictness is three-level: third-party → **ENFORCE** (block-with-diff, never silent auto-redact — D4), own-public → **WARN**, private → **LIGHT**, driven by folding **`isPrivate`** into the existing `gh repo view --json isFork,parent,viewerPermission` call (D3, zero extra round-trip; resolves the push-permission proxy residue from `add-third-party-clone-setup/design.md:145`). NEW shared policy rule **`rules/privacy-scrubbing.md`** (sibling to `tagging-collaborators.md`) is the contract home. **Phase 1 retrofits `idd-issue` only** (highest-risk authoring path — NEW Step 0.6 gate + every create/comment/edit site incl. the multi-finding Stage 4 dispatch routed through the wrapper); the other 11 egress sites are Phase 2 follow-up (spec covers them, implementation deferred). `sanitize_source_label` (#75) is byte-for-byte unchanged — privacy scrubbing is a new semantic layer on top. Fixture test suite `scripts/tests/gh-egress/` (19 assertions) covers attestation enforcement, the mechanical net, non-over-matching (placeholder / legitimate / semantic-only bodies pass), and byte-preserved pass-through. Spectra change `add-privacy-scrubbing-gate`.
- **Third-party clone setup (#192)** — `idd-issue` Step 0.5.E now detects clones of repos you neither own nor can push to (hybrid: owner-mismatch pre-filter + `viewerPermission` folded into the existing `gh repo view`, ordered fork E2 → third-party E-TP → E1) and offers a 3-option routing (upstream w/ public-visibility warning / your own tracking repo via `--target`, never auto-created / local-only). Third-party config defaults to `pr_policy: never` and is kept out of the upstream via `.git/info/exclude` (never the tracked `.gitignore`). `idd-config init` and `idd-all` Phase 0.5 follow suit; `config-protocol.md` documents the detection + config-placement matrix.
- **`scripts/git-ignore-block.sh`** — shared idempotent, marker-delimited git ignore-block writer (direction=exclude → `.git/info/exclude`; direction=re-include → `.gitignore` parent-dir carve-out chain) with a fixture test suite. (#192)

### Changed

- **Stage 4.5 (#55) jsonl carve-out refactored onto `git-ignore-block.sh`** — behavior-equivalent (identical `git check-ignore` results) with a one-time migration of the pre-#192 old-format block; block format moves to BEGIN/END sentinels. (#192)
- **Stage 4.5 gate suppresses the "Add carve-out to `.gitignore`" option in third-party clones** (#193) — the run log stays local-only rather than writing into a repo you don't own.

### Fixed

- `git-ignore-block.sh`: abort instead of delete-to-EOF when a BEGIN sentinel is present without its END; `mktemp` instead of a predictable temp file; valueless-option arg-parse guard. (#192 verify findings)
- **macOS/BSD sed portability** — the origin-parsing `sed` used a lazy quantifier `[^/]+?` that is a hard RE error on BSD/macOS sed, silently breaking IDD target resolution (and the new third-party detection) on macOS first-run. Replaced with a POSIX two-step expression across all 6 call sites (idd-issue, idd-config, idd-all, idd-clarify, config-protocol). (#192 verify)
- `git-ignore-block.sh`: `--target` allowlist — refuse any target whose basename isn't `.gitignore` or `exclude`, so the shared primitive can't be aimed at an executable path like `.git/hooks/pre-commit`. (#194)
- **Config write-back / walk-up unified on `.claude/.idd/local.json`** — every runnable config reader and writer across the idd-* skills now resolves new-path-first with legacy fallback (were inconsistently split: writers on the new path, several readers legacy-only — a split-brain caught in verify). Writers migrated: `idd-issue` Step 0.5.E F, `idd-config init`, `idd-verify` no-config write (E-TP already did). Readers migrated: `idd-issue` Step 0.5.B, `idd-all` Step 0.2, `idd-clarify` Step 2 walk-up, `idd-list` cluster_leader, `idd-config` show/validate. This also fixes a latent #192 gap (E-TP's new-path config was invisible to idd-issue's own legacy-only walk-up → re-detected every run). Legacy `issue-driven-dev.local.json` still resolves. (#195)
- `idd-all` Phase 0.5: third-party detection is now computed lazily inside the `absent` branch, so explicit `pr_policy: always/never` (and `--pr`/`--no-pr`) no longer pay the `gh api user` + `viewerPermission` probe. (#196)

## [2.86.0] - 2026-06-20

### Added

- **Choice-First Decision Rendering doctrine** ([#190](https://github.com/PsychQuant/issue-driven-development/issues/190), PR [#191](https://github.com/PsychQuant/issue-driven-development/pull/191)): a cross-skill doctrine — at any decision / clarification point where an `idd-*` skill needs human input AND the option space is enumerable, the skill SHALL render `AskUserQuestion` candidate choices (recommended option first) rather than asking the human to articulate the answer in free-text. Free-text is a named-exception fallback permitted ONLY when the option space is genuinely open (the AI cannot enumerate plausible candidates), and the skill SHALL state why it could not enumerate. The normative generalization of the NSQL Confirmation Protocol's "Read-Only for Humans" principle.
  - `MANIFESTO.md`: NEW "Choice-first decision rendering（人挑，不要人寫）" sub-section under the "Human-in-the-loop: IDD 即 NSQL Confirmation Protocol" section.
  - `idd-diagnose` SKILL.md: Step 3.4 Layer V D.1 refactored to **reference** the doctrine as the single source of truth (the vagueness-clarification instance) instead of re-specifying the choice-vs-free-text rule; Step 4 Stage 1 gains a normative note applying the doctrine to stakeholder-decision surfacing.
  - NEW spec capability `choice-first-decision-rendering` (1 requirement / 6 scenarios incl. unattended auto-proceed via the skill's existing non-blocking default, scope-excludes-pure-informational-output, and Layer-V-D.1-as-instance).
  - Surfaced by the #190 incident: an `idd-diagnose` batch wrap-up prose-listed 4 stakeholder decisions instead of rendering them as choices; user feedback "需要 clarify 的部分，與其要我說，不如給我幾個選擇我比較確定". Design aligned via `spectra-discuss` (attended, 3 decisions). Adversarial verify (PR #191) caught + fixed a P1 — the unattended clause mis-described Layer V's `proceed anyway` default as "the recommended option" (wrong when max_score ≥ 5, where the recommended option is human-requiring).

## [2.85.2] - 2026-06-15

### Fixed

- **`process-attachments.sh` `check`/`verify` silently PASS on a corrupt `_manifest.json`** ([#189](https://github.com/PsychQuant/issue-driven-development/issues/189), follow-up from #186): an unparseable manifest (e.g. git merge-conflict markers — the manifest is git-tracked) was read as "0 files / all present" and returned exit 0. `check` swallowed the jq parse error (`2>/dev/null | … || true`) → empty `KNOWN` → false "up-to-date"; `verify` read the manifest through a process-substitution (`< <(jq … 2>/dev/null)`) whose exit status never propagated → `MISSING=0` → false "all present". **`verify` is `idd-close`'s Step 1.4 gate**, so a corrupt manifest could let a close through with broken attachment references. Same failure class as #186 (a failure swallowed into a success), relocated to the manifest-read side.
  - Fix: new `assert_manifest_valid()` helper (loud `✗ Manifest is corrupt or malformed` + exit 2, same data-layer-failure semantics as #186's fetch guard), invoked in both `check` and `verify` right after their no-manifest branches, before the manifest is trusted. `download` is unaffected — it rebuilds the manifest rather than reading an existing one.
  - The guard validates **shape** (`jq -e 'type=="object" and (.files|type)=="array"'`), not just parseability (verify DA): bare `jq empty` would pass a **0-byte file** (truncated/interrupted write), whitespace, `null`, `[1,2,3]`, or `{"foo":1}` — which then re-trigger the same swallowers one rung down on `.files[]`, the identical false-PASS class. The shape check fires on anything that isn't a JSON object carrying a `files` array (exactly what `download`'s `jq -n` always builds → zero regression); it deliberately does NOT validate per-file fields (deferred residue). Caller exit-code tables (idd-implement Step 1.2 / idd-verify Step 1.5 / idd-close Step 1.4) gain the exit-2 row.
  - Tests: extends `scripts/tests/process-attachments/test.sh` to 21 assertions (corrupt-manifest loud-fail for `check`+`verify`, **0-byte + schemaless loud-fail**, valid-manifest regression guard). Live-verified: a merge-conflict manifest and a 0-byte manifest both went from exit 0 "all present" → exit 2.

## [2.85.1] - 2026-06-10

### Fixed

- **`process-attachments.sh` silently dies on zero-attachment issues** ([#186](https://github.com/PsychQuant/issue-driven-development/issues/186); duplicate #185 merged in): `detect_urls()` was a single `gh | jq | grep | sort` pipeline — zero attachment URLs made grep exit 1, `pipefail` propagated it, and `set -e` killed the script at the caller's `URLS=$(detect_urls)` assignment, **before** the empty-manifest branch. Violated the Step 1.5 contract ("no attachments → write empty manifest, exit 0") at **all three call sites** (download L130 + both check paths L178/L188), so every zero-attachment issue (most issues) got a false exit 1, no `_manifest.json`, no output — and every downstream attachment check repeatedly mis-warned. Hit independently by two sessions on the same day (che-ical-mcp#154, collaboration_su_ying_huang#26).
  - Fix splits fetch from filter in `detect_urls()` with **explicit** `|| return 2` propagation — explicitly NOT errexit-reliant, because `$(...)` subshells don't inherit errexit by default (`inherit_errexit` is opt-in since bash 4.4), so a set-e-based fetch guard would silently downgrade a gh outage into a fake "no attachments" empty manifest. The asymmetry is the contract: fetch failure (gh/jq) stays **loud** (non-zero, no manifest); grep zero-match is a legitimate empty result (`|| true`).
  - **NEW `scripts/tests/process-attachments/test.sh`** — first gh-stub (PATH-prepend) test in this repo; 11 assertions covering all three call sites, with-attachment regression guard, and the loud-failure contract (gh failure must NOT produce an empty manifest).

## [2.85.0] - 2026-06-04

### Added

- **Concurrent-session tree-lock — asymmetric escalation** ([#183](https://github.com/PsychQuant/issue-driven-development/issues/183), Spectra change `concurrent-session-tree-lock`): closes FM-1 (N concurrent IDD sessions sharing one working tree → branch parking, same-file WIP mixing, `git status` races — the ai_martech 2026-06-03 incident). Converged design (spectra-discuss): **lock-based asymmetric escalation (Option D)** — the first session holds the shared tree for free, later sessions detect the lock and isolate *themselves*.
  - **Scope = cross-terminal** (resolved at verify, see below): isolation holds between IDD sessions in **separate terminals / `claude` instances** (the actual incident); same-instance sub-agent concurrency is the already-deferred "Case A" (`worktree-isolation.md`).
  - **NEW `plugins/issue-driven-dev/scripts/idd-tree-lock.sh`**: `acquire` / `release` / `holder` / `reclaim-stale` over a `.claude/.idd/tree-lock` **file created atomically with `set -C`** (noclobber — create-with-content in one step; stale reclaim `mv`s the file aside so one racer wins). The lock records **`$PPID`** — the persistent harness shell (stable across an instance's Bash calls, dead once the instance exits), **not** the helper's ephemeral `$$`. Reclaims **by PID liveness** (`kill -0`), never by "is the holder done?" — the idle≠done lesson; heartbeat/mtime-TTL backs up an unverifiable PID (a *fresh* lock is held, a *stale* one reclaimable). Self-adds the lock to `.gitignore` (per-machine state must never be committed). Exit 0 / 3 held-by-live-other / 4 fail-open / 2 usage. Audit-hardened: `pid > 0` validation before `kill -0` (rejects the `kill -0 0` group-probe wedge), sanitized holder id, holder-scoped release.
  - **NEW `plugins/issue-driven-dev/scripts/tests/idd-tree-lock/test.sh`**: 8 falsifiable fixtures using **real killable background processes** as holders (never the always-alive test-runner pid), incl. the regression that the recorded pid outlives the helper subprocess, the fresh-unreadable-lock-is-held window, and the planted-`pid=0` wedge.
  - **`idd-implement` Step 0.4** (before path resolution): `acquire` → exit 0 stay on main (zero worktree tax, convention preserved) / exit 3 self-escalate via `idd-worktree.sh create <N>` into an isolated worktree+branch (never waits for the holder) / exit 4 **fail-open** (stay on main + visible warning, never blocks — the lock is a convenience, #184 is the correctness backstop).
  - **`idd-close` Step 6.8**: holder-scoped best-effort lock release (idempotent; absent helper / not-holder / no-lock → silent no-op). A crashed session's stale lock is reclaimed by the next `acquire`.
  - Promotes the `references/worktree-isolation.md` + `references/pr-flow.md` concurrent-session guidance from **advisory** ("prefer a worktree") to the lock-driven **normative** mechanism. Companion to the #184 merge-completeness gate (escalated sessions branch+merge → the FM-2 orphan defense is required, not optional).
  - Scope: FM-1 only. Not cross-machine locking (a working tree is local); not a multi-session orchestration/scheduling model (#183 residue).
  - **Design honesty trail**: the first implementation cut was a **no-op** — it recorded the helper's own ephemeral `$$`, so a second concurrent session always reclaimed the lock and escalation never fired. The 5-AI `/idd-verify` caught it (only the Devil's Advocate; the other lenses reached PASS via green fixtures / fail-open / reclaim-self-healing — all of which presuppose the lock has a function). The fixtures hid it because they passed an explicit always-alive pid. Rescoped to `$PPID`/cross-terminal, switched to an atomic noclobber-file lock, fixed the fixtures to use real killable holders, and corrected the spec's acceptance criterion (which had baked the wrong abstraction).

## [2.84.0] - 2026-06-04

### Added

- **`idd-close` Step 1.55 — merge-completeness gate** ([#184](https://github.com/PsychQuant/issue-driven-development/issues/184)): detects fix commits that live on an issue's branch but never landed in `origin/<default>` — the orphan-on-partial-merge failure mode that Step 1.5's "is the PR merged?" check is blind to (real incident: ai_martech #1066, a crash fix on a cluster branch that PR-merged a *partial* version, leaking a live crash to a 5-company shared `main`). `git branch --merged` misses it (post-merge sha differs) and so does PR "merged" status (the merge was partial).
  - **NEW `plugins/issue-driven-dev/scripts/check-merge-completeness.sh`**: runs `git cherry origin/<default> <branch>` for patch-id-absent candidates, then **content-verifies each by line presence** — are the commit's added lines present in the baseline's version of the files it touched? This filters the **squash-merge false positive** (squash rewrites every commit's patch-id, so `git cherry` alone flags everything) *without* the cherry-pick 3-way conflict that mis-flagged fully-landed branches where a file was touched by >1 commit (the common TDD shape — #184 verify DA-2). Inputs resolve to commit SHAs at entry via `git rev-parse --verify --end-of-options` — so the gate accepts a head SHA (not just a branch name) and is immune to git-option-injection from a crafted branch name. Exit codes: 0 clean / 3 genuine orphans / 4 skip / 2 usage.
  - **NEW `plugins/issue-driven-dev/scripts/tests/merge-completeness/test.sh`**: 6 falsifiable fixtures (genuine-orphan / squash-content-present NOT flagged / no-branch skip / partial-merge orphan / **same-file-squash NOT flagged** (DA-2 regression) / **SHA-after-branch-deleted flagged** (DA-1 regression)), sourcing the #156 shared `assert-helpers.sh`. The fixtures are the executable spec for the content-verify.
  - **DA-1 fix — branch resolution by `headRefOid`**: `idd-close` runs *after* merge, when the feature branch is typically gone (GitHub auto-delete-on-merge / `git branch -d` / a cross-clone closer who never had it). Step 1.55 resolves the branch via the merged PR's **`headRefOid`** (a commit SHA that stays resolvable) rather than a perishable branch name — otherwise the partial-merge orphan it targets would silently skip. Every skip now prints a **visible note** ("skipped" must not look like "ran clean").
  - **Step 1.55 is warn-only** — orphans trigger an AskUserQuestion (close anyway / abort + land via `git cherry-pick` / mis-detection), **not** a hard refuse, because line-presence is best-effort (cannot see a dropped pure-deletion; an added line could coincidentally appear elsewhere). Direct-commit-path issues (no feature branch) skip with a visible note. `merge_completeness_gate` added to the Step 0.5 Bootstrap TaskList.
  - Scope: `idd-close` only. The same gate for `idd-verify` PR-mode and #183's worktree isolation are tracked separately (#184 residue / #183).

## [2.83.0] - 2026-06-04

### Added

- **Conflict-class parallel-orchestration discipline + `idd-all` multi-issue batch mode** ([#182](https://github.com/PsychQuant/issue-driven-development/issues/182), via Spectra change `idd-all-batch`): a discipline for safely draining a backlog of independent issues, layered onto existing `idd-diagnose` + `idd-all` (per #182's own Non-Goal — **not** a new top-level skill). The honest scope split is the whole point of the design (see below).
  - **NEW `plugins/issue-driven-dev/references/parallel-orchestration.md`** — the conflict-class discipline + taxonomy brain. The A–E taxonomy: `A_parallel_safe` / `B_resource_serialize` (single-writer DB / serial upload / queue, serialized *per named resource*) / `C_shared_module_coord` (shared submodule) / `D_diagnose_first` (read before bucketing) / `E_verified_close` (cheap close), plus the same-file-group rule and the audit lenses. **Honest scope (critical)**: the doc draws a hard line between what is *real today* — the read-only parallel-diagnose fan-out (Workflow tool) — and what is *deferred* — concurrent **stateful** lanes (within-window agent teams is `## Deferred: Case A` in `worktree-isolation.md`; `TeamCreate` was abandoned by `idd-verify` after #47/#52). The taxonomy is a **forward-looking safety contract** for when you parallelize manually (separate sessions / worktrees) or when a real concurrent-lane primitive lands — it does **not** claim any skill auto-parallelizes stateful work.
  - **NEW `### Conflict Class` Diagnosis field** (`idd-diagnose`): emits one of the five keys (`B`/`C` must name the shared resource); consumed by `idd-all` multi-issue mode. Absent/unparseable → defaults to `D_diagnose_first`, **surfaced** (never silent, never a parallel default). Follows `.claude/rules/attribute-assessment.md` adversary discipline.
  - **NEW opt-in parallel-diagnose fan-out** in `idd-diagnose` — the one half that genuinely runs concurrently today: for a root cause spanning N independent subsystems, fan out one read-only investigator per subsystem (Workflow tool) + a synthesis agent citing file refs from ≥2 legs. Single-agent stays the default.
  - **`idd-all` multi-issue batch mode** (`idd-all #a #b #c`): a conflict-class-**ordered sequential** backlog drain — orders by the discipline (`E`/`D` first, same-resource `B`/`C` adjacent, same-file grouped, `A` unconstrained), runs each through the normal pipeline one at a time, optionally worktree-isolating `A` for later manual parallelism. Sequential by design; stops at verified.
  - `references/usecase-routing.md` row 27 + decision-tree Note updated to route to `idd-all #a #b #c` (retires the earlier "no built-in bulk-solve" note). **Note the "batch" overload**: `idd-diagnose #a #b #c` batch mode and `idd-all #a #b #c` batch mode are both *sequential*.
  - **Design honesty trail**: the change initially proposed a standalone parallel `/idd-all-batch` orchestrator skill; the 6-AI verify ensemble (Devil's Advocate, #182 R1) caught that its spec froze a `SHALL` on a concurrency mechanism (`agent-teams`) that does not exist as a primitive. Rescoped to this discipline-layered-on-`idd-all` form rather than ship an unimplementable contract.

## [2.82.0] - 2026-06-02

### Added

- **North-star tracker SOP + shared idd-list tracker-phase display** ([#179](https://github.com/PsychQuant/issue-driven-development/issues/179), via Spectra change `north-star-tracker-sop`): a first-class convention for an **ordered, progressively-emerging multi-stage roadmap** — the gap between `--bundle-mode` (which files all children upfront) and milestone-first (#83, which is a flat unordered grouping).
  - **NEW `plugins/issue-driven-dev/references/north-star-tracker.md`**: a tracker issue labeled `north-star` carries a `## Roadmap` checklist where an UNFILED stage is a plain bullet and a FILED stage is `- [x] Stage N: … → #M` — the presence/absence of the `#M` reference is the emerged-vs-not state, so the roadmap grows stage by stage (file-on-start) without the upfront-all-children constraint. Includes the 2×2 multi-issue-structure design space placing north-star (ordered + progressive) against #83 (flat) and #81 (ordered + upfront) — complementary, not merged.
  - **`idd-list` tracker-phase display**: an open issue with a tracker label (`north-star`/`epic`) now shows `[tracking]` (plus roadmap progress `<filed>/<total> stages` when a `## Roadmap` is parseable; `<filed>` = checked AND carrying an `#<number>`) instead of `(no phase)` and a misleading `/idd-update` suggestion. Malformed/absent roadmap degrades gracefully to plain `tracking`. This fix is **shared** — it also covers the milestone-tracked epics of #83, so #83 need not re-implement it.
  - `references/bundle-flags.md` gains a cross-reference to the progressive alternative. **Deferred** (rule-of-three): an `idd-issue --stage-of <tracker>` flag — today there is one real case (`PsychQuant/che-transport-mcp#7`), so the SOP works with a manual tracker edit for now.

## [2.81.0] - 2026-06-01

### Added

- **`idd-edit` runtime enforcement wired onto the Python helper** ([#154](https://github.com/PsychQuant/issue-driven-development/issues/154), completes the #154→#155 saga): `idd-edit`/SKILL.md now invokes `python3 "$CLAUDE_PLUGIN_ROOT/scripts/idd-edit-helper.py" <subcmd>` at its enforcement points (parse-args R4 gate / validate-target R5 gate / section-replace / emit-audit-marker) instead of the inline bash that was non-convergent over 3 verify rounds. The R4 (scope) + R5 (author) gates, `--body-file` path safety, and HTML-comment audit-marker escaping are now enforced by the #155 layer.
  - `idd-comment`/SKILL.md gains the **errata-flow integration**: an errata note auto-calls `/idd-edit --prepend-note`, and on a user-authored (non-OWNER) target the R5 gate refuses with exit 4 + a helpful hint to re-run with `--override-user-content` (per the #154 Q4 decision — refuse-with-message, not auto-override, honoring IC_R007 user-authored-intent).
  - **Fixed a stale, now-false security claim** in idd-edit/SKILL.md that said the helper "不限制路徑 / `--body-file=/etc/passwd` will be read into the comment body" — the #155 Python helper *does* refuse it (realpath-canonicalize then component-aware prefix check, exit 5). The prose now documents the real path-safety + the `IDD_EDIT_HELPER_ALLOW_UNSAFE_BODY_FILE=1` escape hatch.
  - Verified: the SKILL→helper invocation contract smoke-tests correctly (R4→3, scope→0, body-file→5, marker→0), the 23 adversarial fixtures stay green, and the #156 grep-separator lint passes. SKILL.md prose imported from the preserved `idd/154-edit-runtime` audit branch (main hadn't drifted) and swapped bash→python3.

## [2.80.0] - 2026-06-01

### Added

- **`idd-edit` runtime-enforcement helper — Python layer** ([#155](https://github.com/PsychQuant/issue-driven-development/issues/155), unblocks [#154](https://github.com/PsychQuant/issue-driven-development/issues/154)): the `/idd-edit` strict flag-parsing + enforcement logic was attempted in bash over 3 rounds (R1/R2/R3 on PR #159) and each round introduced new bugs — fix-velocity decayed 91% → 55% → ~40%, R3 ending in a **5-way reviewer confluence on a `--body-file` path-bypass class** (`//etc`, `/tmp/../etc`, symlinks, relative traversal). Bash was empirically non-convergent for this load, so #154 was escalated to #155 to pick a layer; the user ratified **Python**.
  - **NEW `plugins/issue-driven-dev/scripts/idd-edit-helper.py`** (stdlib-only) — reproduces the bash helper's interface + exit-code contract (`0` ok / `2` usage / `3` R4 scope gate / `4` R5 author gate / `5` --body-file refused) but eliminates all 6 R1–R3 bug classes **by construction**: a deterministic flag parser (missing-value / next-`--`-eats-value / eq-form / numeric-id all handled), `--body-file` path safety via **`os.path.realpath` canonicalize-first then component-aware prefix check** (the bypass vectors that defeated bash R3 — `//etc/passwd`, `/tmp/../etc/passwd`, `../../etc/passwd`, symlinks into refused dirs — are all refused; `/etcetera` is not false-positived), R4 scope gate, R5 author check (mock honored **only** under `IDD_EDIT_HELPER_TEST_MODE=1` so production can't be spoofed), `html`-based audit-marker escaping (no bash back-reference traps), and level-aware section replacement.
  - **NEW test suite** `scripts/tests/idd-edit/` — the 23 adversarial fixtures from the audit branch (preserved on `idd/154-edit-runtime`) now run against the Python helper via the runner; **23/23 green**. Independently re-verified, plus an out-of-fixture adversarial sweep of the path-bypass class. The new runner also passes the #156 grep-separator lint.
  - **Scope**: this ships the *layer* (#155). Wiring it into `idd-edit`/`idd-comment` SKILL.md (replacing the inline bash) is #154, now unblocked — and the 9 adversarial fixtures there can source `lib/assert-helpers.sh` (#156).

## [2.79.0] - 2026-06-01

### Added

- **Shared test-assertion lib + grep-separator lint** ([#156](https://github.com/PsychQuant/issue-driven-development/issues/156)): structurally closes the `grep <opts> "$var"`-missing-`--` bug class (point-fixed in #154 / #160) instead of chasing instances.
  - **NEW `plugins/issue-driven-dev/scripts/lib/assert-helpers.sh`** — one home for the assertion helpers the test runners had each inlined: `pass`/`fail`, value-comparison (`assert_eq`/`assert_exit`), command-success (`require`/`refute`/`assert_true`), filesystem (`assert_file_exists`/`assert_file_absent`), `print_summary`, and the class-closing **`assert_grep`/`refute_grep`** which bake in `grep -F -- "$needle"` — a `--`-prefixed needle (e.g. `--state closed`) can no longer be misparsed as a flag, by construction.
  - **NEW `plugins/issue-driven-dev/scripts/lint-grep-separator.sh`** — tripwire that scans tracked `*.sh` for a needle-position bare-var grep missing `--` (exit 1 on violation; `# lint-ok: grep-sep` escape hatch for file-arg false positives).
  - **Migrated** the 3 plugin test runners: `idd-worktree` (sourced the lib — it was the de-facto template), `check-closed-without-summary` (→ `require`/`refute`/`assert_grep`). `pr-body-autoclose-guard` is a file *scanner* (not an assertion runner), so force-fitting it to the lib would have destroyed its per-line diagnostics — it got in-place `--` hardening on its 2 regex greps instead (deliberate scope refinement of the plan's "migrate 3", on anti-over-engineering grounds).
  - **Scope honesty**: the project-level `.claude/scripts/tests/spectra-archive-post-ic/test.sh` is left as-is (already `[ = ]`-safe per #160; migrating it would force a `.claude/`→`plugins/` cross-tree source). The original #156 epic (9 idd-edit adversarial fixtures, framework choice, CI) stays deferred — the idd-edit fixtures are blocked on #154.
  - The lint's own falsifiable test caught a real `ROOT` operator-precedence bug (`A || cd X && pwd` → `pwd` ran unconditionally → `ROOT` got a second line → the lint silently scanned nothing and was always-green) — the exact happy-path-smoke-test failure mode #156 was filed to prevent.

## [2.78.1] - 2026-06-01

### Fixed

- **`idd-diagnose` Step 0.5 Clarity gate now strips fenced code before scanning** ([#181](https://github.com/PsychQuant/issue-driven-development/issues/181)): the gate grepped `^### Clarity Surface` and counted `| surfaced |` rows directly against the raw issue body, so a `### Clarity Surface` that appears **only inside a ``` code fence** — an issue that documents or illustrates the annotation format rather than carrying a real annotation block — produced a **false-positive REFUSE**. (Surfaced via dogfood: diagnosing #178, whose body illustrates the format in a fence, the gate's naive grep matched the in-fence line; it took a manual fence-parity count to confirm it was spurious.) Step 0.5 now pre-strips ``` fenced blocks into `BODY_SCAN` (a small `awk` that toggles in/out of a fence and prints only out-of-fence lines) and scans that — mirroring `idd-list` Step 3.5's `strip_fenced_code()` (#14). Inline `` `code` `` is left alone (rarer false positive, same call as idd-list). Verified with two fixtures: a fence-only `### Clarity Surface` now **PROCEEDs**, while a real (non-fenced markdown-table) annotation block still **REFUSEs** — true-positive detection is unchanged. Same naive-structural-match class as #178 (`idd-update` anchoring on `---`).

## [2.78.0] - 2026-06-01

### Changed

- **`idd-verify` Codex reviewer: `codex exec` subprocess → vendored `codex-call` HTTP wrapper** ([#147](https://github.com/PsychQuant/issue-driven-development/issues/147)): the 6th (cross-model blind-verify) reviewer no longer shells out to `codex exec --full-auto`, whose stdin/stdout pipe could interlock and hang for the full timeout. It now goes through `codex-call` — a direct HTTPS POST to chatgpt.com's codex backend (no subprocess → no pipe hang; `--max-time` is a hard ceiling the CLI didn't always honor). Distribution: **Option A (vendor)** — `codex-call` is copied verbatim into `plugins/issue-driven-dev/bin/codex-call` (an interpreted `#!/usr/bin/env swift` script — no build/notarize, just needs `swift` on PATH), so idd-verify has **zero runtime coupling** to whether `parallel-ai-agents` is installed. OAuth (`~/.codex/auth.json`) + the token-refresh lock are at fixed paths, so they stay shared across the vendored copy and upstream. Runtime dependency swaps from the `codex` CLI to `swift`.
  - All 3 call sites migrated: `ensemble-workflow.js` `codexPrompt()` (the workflow backend), plus `SKILL.md` Engine 2b (manual-fan-out background Codex) and the standalone `codex` fast-mode engine.
  - **Config drift unified**: the 3 sites had diverged (`SKILL.md` used `effort=xhigh` + `service_tier=fast`; `ensemble-workflow.js` had silently dropped to `effort=high` with no `service_tier`). All now use `effort=xhigh` + `service_tier=fast`.
  - **Latent empty-diff bug fixed (in-scope)**: `codexPrompt()` used the inline-only `dataBlock('DIFF', args.diff)` instead of the `diffSection(args)` helper the reviewer/DA lenses use — so whenever the skill passed `args.diffFile` (the documented large-diff path), `args.diff` was `undefined` and the Codex lens reviewed an **empty diff**. It now uses `diffSection(args)` (diffFile-aware). The dogfood that ungated the workflow ran with `codexEnabled=false` (5 agents), so this never surfaced.
  - **Path threading**: `codex-call` is not on a sub-agent's `$PATH`, so the skill threads its absolute path (`$CLAUDE_PLUGIN_ROOT/bin/codex-call`) as `args.codexCall` — mirroring how `parallel-ai-agents`' own workflow threads `codexCallPath` to avoid PATH fragility.
  - **No `codex exec` fallback** by design — re-introducing the subprocess would re-introduce the hang path this change removes. On `codex-call` failure (swift missing / HTTP 5xx / OAuth refresh / timeout) the lens returns the existing fail-closed INFO finding "cross-model pass incomplete" rather than silently passing.

## [2.77.2] - 2026-06-01

### Fixed

- **`idd-update` managed-zone anchor: first `---` → `## Current Status` heading** ([#178](https://github.com/PsychQuant/issue-driven-development/issues/178)): Step 5 anchored the managed zone on the **first `---`**, but `/idd-issue` parking-lot seeds place **audit blocks** (`### Clarity Surface` / `### Linked-Context Siblings`) below the first `---` with **no `## Current Status`** — so a literal "replace below first `---`" **silently destroyed** those audit blocks (the caller only saw "✓ status updated"). The `---` separator is semantically overloaded in IDD bodies (it marks both the original/audit boundary AND the audit/status boundary), so it cannot be the managed-zone anchor. Fixed by re-anchoring all 4 prose spots (design section line 67, Step 0 task line 90, Step 5, 鐵律) on the **`## Current Status` heading**: Branch A (heading present → replace from heading, incl. immediately-preceding `---`) / Branch B (no heading → append, preserving all existing content regardless of `---` count). **Strictly backward-safe** — only changes behavior for the multi-`---`-with-audit-between case (the bug); never destroys more than before. The skill's own Step 0 task already declared the correct `scope: "## Current Status"` annotation — this aligns the prose to it. Surfaced via dogfood: the `/idd-diagnose #164` Step 5 auto-call hit it on the plugin's own repo.
- Sister bug **[#181](https://github.com/PsychQuant/issue-driven-development/issues/181)** filed (not addressed here): `idd-diagnose` Step 0.5 Clarity gate greps `### Clarity Surface` without stripping code fences — the same naive-structural-match class (`idd-list` Step 3.5 already solved it with `strip_fenced_code()`).

## [2.77.1] - 2026-06-01

### Changed

- **`idd-verify` dynamic-workflow backend ungated** ([#164](https://github.com/PsychQuant/issue-driven-development/issues/164)): it is now the **default** backend when the dynamic-workflow primitive is available (the manual fan-out remains the fallback — zero regression). The ungate ran one **end-to-end** verify — real diff via `args.diffFile` → workflow backend (5 agents) → findings normalized into the master-report table → posted to GitHub — a **self-dogfood** in which the verify ensemble reviewed its own `ensemble-workflow.js` and caught 3 real MEDIUM bugs, all fixed:
  - `mergeDedup` indexed `SEVERITY_RANK` by the raw severity string → an out-of-enum severity made the comparator return `NaN`, scrambling the **entire** report sort (CRITICALs could sink below INFOs). Fixed with `?? 0`.
  - `dataBlock` neutralized only the **same-label** `END` sentinel → cross-label + `BEGIN` markers were forgeable (an attacker-controlled issue body could forge the `DIFF` block boundary, breaking the data/instruction separation). Now strips **every** known sentinel token.
  - `mergeDedup`'s dedup key degenerated to **title-only for `file:null` findings** → it collapsed distinct cross-lens findings, destroying the cross-lens corroboration signal the ensemble exists to produce. Now keys on `lens::title` when the file is null.
  - Also: the `args` parse is wrapped in try/catch, and **`args.diffFile` support** was added so large diffs are passed by path (reviewer agents file-read them) instead of inline — the inline path bloats prompts and hits escaping limits.

### Notes

- Completes `formalize-idd-verify-ensemble` end-to-end: the workflow backend is now the live default, verified by running it on its own implementation. Remaining: Phase 2 (idd-all-chain workflow adoption) + the severity-vocab unification follow-up.

## [2.77.0] - 2026-06-01

### Added

- **`idd-verify` dynamic-workflow backend** ([#164](https://github.com/PsychQuant/issue-driven-development/issues/164), `formalize-idd-verify-ensemble` Spectra change): the verify ensemble's deterministic core (4 distinct-lens reviewers → adversarial devil's-advocate → cross-model Codex → merge) can now run on Claude Code's dynamic-workflow primitive instead of the hand-rolled manual fan-out + `/tmp` file IPC + DA polling. Ships the inaugural **`idd-verify` spec** (5 requirements, real Purpose), `skills/idd-verify/ensemble-workflow.js` (the workflow script), and `references/idd-verify-findings-schema.json` (the structured findings contract). **Live-verified**: a real workflow run caught planted findings (hardcoded secret + SQL injection) and cross-checked the issue's stated requirements; 24 findings across all 5 lenses rendered into the same master-report `### Findings` table the manual path produces (so downstream posting / triage / verify-fix are backend-agnostic).
  - **Hardened** against untrusted PR input (two rounds of background security review): no shell interpolation of the diff (command injection — Codex reads it from an agent-written temp file), fail-closed verdict (a missing core lens / devil's-advocate synthesizes a HIGH integrity finding so a crashed reviewer cannot yield PASS), and prompt-injection guards (non-forgeable sentinel-wrapped untrusted content + a data-not-instructions prefix).
  - **Codex bounded** in-workflow (a Phase 0 spike confirmed `TaskStop` clean-kills a hung `codex exec` process tree with zero orphan) — addresses the #147 hang class.

### Notes

- **Gated, zero-regression**: the workflow backend is **component-verified** but the **manual fan-out remains the live default** until the skill-level end-to-end (capability detection executing + GitHub posting) is verified — see the `idd-verify/SKILL.md` "Dynamic-workflow backend" section. Existing `/idd-verify` behavior is unchanged; the workflow path is documented + gated behind that section. The `formalize-idd-verify-ensemble` change is in-progress (8/9; task 4.1 Purpose check runs at `/spectra-archive`).

## [2.76.1] - 2026-06-01

### Changed

- **Spec rename `idd-orchestrator-modes` → `idd-pr-hitl-modes`** + filled its `## Purpose` (previously a `TBD` archive stub that was never written). The old name was mechanism-named ("modes of *what*?") and the empty Purpose made the spec opaque on sight; the new name states the two axes it governs — **PR**-or-not × **HITL**-or-not — and the Purpose now defines the `(path, interaction)` tuple resolution consumed by `idd-all` + `idd-all-chain`. First application of a naming lesson from the [#164](https://github.com/PsychQuant/issue-driven-development/issues/164) orchestration discuss (intent-named + Purpose-first). The 6 live cross-references in `idd-all/SKILL.md` were repointed; historical mentions (this CHANGELOG's earlier entries, the README / plugin.json / marketplace.json version notes, and archived changes) intentionally keep the old name as accurate records of what those versions did. No behavior change.

## [2.76.0] - 2026-06-01

### Added

- **`idd-close --retroactive [--via <channel>]`** ([#176](https://github.com/PsychQuant/issue-driven-development/issues/176)): a remediation mode that repairs an already-CLOSED issue lacking a `## Closing Summary` — the victims `/idd-list --audit-closes` + `check-closed-without-summary.sh` (#151) detect。 Automates the documented manual retroactive-summary procedure: reconstructs the 5-section summary from `git log --grep "#N"` + the issue's existing `## Diagnosis` / `## Implementation Complete` comments + body, tags the heading `(retroactive — auto-closed via <channel>)`, posts it (semi-auto confirm by default), and syncs the body phase — **reusing idd-close's Step 2/4/6 machinery, minus the gate** (moot for an already-closed issue; **not** `--force`) **minus the actual `gh issue close`**。 Batch (`--retroactive #N #M`) supported; idempotent (the detection layer already excludes remediated issues, + a pre-post re-check)。 Closes the detection→remediation loop (#151 → #176)。

### Changed

- **`--audit-closes` + `check-closed-without-summary.sh` marker text** repointed from the vague "consider retroactive /idd-close remediation" → the concrete `idd-close --retroactive #N` command ([#176](https://github.com/PsychQuant/issue-driven-development/issues/176))。
- **`CLAUDE.md` Commit Conventions** remediation guidance now points at the automated `idd-close --retroactive` (manual procedure retained as the equivalent) ([#176](https://github.com/PsychQuant/issue-driven-development/issues/176))。

### Notes

- Plugin v2.76.0 是 **minor** bump — new feature (the remediation layer consuming #151's detection)。 The retroactive mode is idd-close prose (no new script — reuses the existing draft/publish/body-sync); the falsifiable verification is a live end-to-end remediation of a real `--audit-closes` victim (flagged → remediate → no-longer-flagged)。

## [2.75.2] - 2026-06-01

### Added

- **`/idd-list --audit-closes` + `scripts/check-closed-without-summary.sh`** ([#151](https://github.com/PsychQuant/issue-driven-development/issues/151)): retroactive audit for the **direct-commit auto-close trap** — surfaces CLOSED issues that lack a `## Closing Summary` comment (likely auto-closed by a commit / PR-body close keyword, bypassing the `/idd-close` gate)。 The `idd-list` in-view marker **reuses Step 3's existing comment scan** (zero extra fetch); the standalone helper (with a fixture test) is callable directly or by cron。 Live smoke surfaced #165 (closed without a Closing Summary)。

### Docs

- **`CLAUDE.md` + `references/pr-flow.md`: "Direct-commit path has NO automated auto-close gate"** ([#151](https://github.com/PsychQuant/issue-driven-development/issues/151)): `idd-verify` Step 0.8 auto-close detection runs **only in `--pr` mode**, so on the direct-commit path the commit-body writing discipline is the *only* protection。 Documents `Refs #N` as the default for audit references in commit bodies + cross-links Step 0.8 (#173) and the #97 trap-quoting discipline。

### Notes

- Plugin v2.75.2 是 **patch** — closes the **direct-commit half** of the auto-close-trap family (#173 fixed the PR-body half)。 Per the #151 Plan-tier decision, the proportionate set (Path C docs + Path B-lite audit) shipped; **Path A** (opt-in pre-push git hook) + **Path D** (GitHub Action) deferred — still captured as candidate paths in the #151 body。

## [2.75.1] - 2026-05-31

### Fixed

- **PR-body templates no longer emit a GitHub auto-close trap** ([#173](https://github.com/PsychQuant/issue-driven-development/issues/173)): the verify-gated checklist line in `idd-implement`, `idd-all`, `idd-all-chain` (cluster `REVIEW_CHECKLIST_LINE` — both `--review` pending + default verify-gated variants), and `references/pr-flow.md` rendered `/idd-close #${NUMBER}` / `/idd-close $REFS_LIST`。 GitHub hyphen-splits `idd-close` → `close #N`, surfaces it in the PR's `closingIssuesReferences`, and auto-closes the issue(s) on merge — bypassing `/idd-close`'s checklist gate + closing summary (observed on PR #171 auto-closing #170)。 Rephrased so no close keyword is adjacent to an issue ref(`after merge, run /idd-close to finalize ...` / cluster: `... finalize the cluster (issues: $REFS_LIST; ...)`); the `Refs #N` at the PR-body top still provides the non-closing link。
- **Corrected a false claim in `idd-verify` Step 0.8 prose** ([#173](https://github.com/PsychQuant/issue-driven-development/issues/173)): the doc stated `/idd-close #N` is "天然零誤判" in Source 1 (`closingIssuesReferences`)。 It is NOT — Source 1 (GitHub, authoritative) DOES flag it via hyphen-split; only Source 2 (local regex with `[^-/[:alnum:]]` prefix guard) excludes it。 The two sources deliberately disagree, which is exactly why the template trap slipped past the verify gate yet still auto-closed on merge。

### Added

- **Guard test `scripts/tests/pr-body-autoclose-guard/test.sh`** ([#173](https://github.com/PsychQuant/issue-driven-development/issues/173)): scans the 5 PR-body-generating template files for a close/fix/resolve keyword adjacent to a rendered issue ref — catches the `#${VAR}` / `#$VAR` brace-or-bare-var form, the `$REFS_LIST` / `${REFS_LIST}` expands-to-`#refs` form, AND the colon form (`Closes: #N`) — scoped to PR-body lines (`Verify-gated` / `REVIEW_CHECKLIST_LINE`)。 Regression backstop so a future template edit cannot silently re-introduce the trap。

### Hardened (6-AI verify round, [#173](https://github.com/PsychQuant/issue-driven-development/issues/173))

- **Guard regex no longer weaker than the runtime Step 0.8 Source 2 detector** — the initial guard required `[[:space:]]+` after the keyword and so MISSED the colon form `Closes: #N` (which GitHub DOES auto-close) and the braced `${REFS_LIST}` form。 Regex now mirrors the runtime detector's `[[:space:]]*:?[[:space:]]+` inter-token pattern + broadened ref alternation。 Surfaced by the Devil's Advocate (MEDIUM) and Codex gpt-5.5 (HIGH) cross-model reviewers。
- **Guard fails CLOSED on a missing template file** — a stale `FILES` entry (renamed / moved template) previously warned + still exited PASS, letting a template slip through unscanned。 Now a missing expected file fails the guard。 (Codex finding。)
- **`references/chain-flow.md` PR-body schema synced** — the chain cluster PR-body schema doc still illustrated the old `→ /idd-close #<root> #<chained_1> ...` trap shape, out of sync with the now-fixed `idd-all-chain` generator。 Rephrased to the safe form + added to the guard's `FILES` list。
- **Second stale false-claim in `idd-verify` Step 0.8 corrected** — the Source 2 regex comment block still asserted "GitHub itself does not treat these as close keywords" (the same empirically-false belief as the prose fix above)。 Corrected to note Source 2's exclusion DIVERGES from GitHub Source 1, which hyphen-splits and DOES auto-close。 (Codex finding。)

### Notes

- Plugin v2.75.1 是 **patch** bump — bug fix to PR-body template wording + regression test + doc correction。 No API / behavior change for users; backward-compatible。 Console "next steps" hints (`idd-all-chain` NEXT_STEPS) intentionally keep the literal `/idd-close $REFS_LIST` command — those are terminal output the user runs, not PR-body text, so they never reach GitHub's parser。

## [2.75.0] - 2026-05-31

### Added

- **Git-worktree isolation for parallel IDD (multi-window / Case B)** ([#167](https://github.com/PsychQuant/issue-driven-development/issues/167)): NEW `scripts/idd-worktree.sh` helper with `create` / `cleanup` / `list` subcommands。 Worktrees materialize at `.claude/worktrees/idd-<N>/` on branch `idd/<N>-*`,driven end-to-end via the existing `--cwd` flow(no new orchestration surface — helper-created worktree path feeds straight into `/idd-all --cwd <path>` etc.)。 Enables N parallel IDD sessions(N terminal windows / N Claude instances)to operate on N issues without stepping on each other's working tree。

- **NEW reference `references/worktree-isolation.md`** ([#167](https://github.com/PsychQuant/issue-driven-development/issues/167)): canonical contract for the worktree convention(`.claude/worktrees/idd-<N>/` + `idd/<N>-*` branch),lifecycle(`create` → work → `cleanup`),and the N-branches→N-PRs convergence model(each parallel issue stays a fully independent PR — no merge-back)。

- **Tests `scripts/tests/idd-worktree/test.sh`** ([#167](https://github.com/PsychQuant/issue-driven-development/issues/167)): 34 assertions covering create / cleanup / list subcommands + path convention + branch-naming + idempotency + the verify-round P2 fixes below。

### Hardened (6-AI verify round, [#167](https://github.com/PsychQuant/issue-driven-development/issues/167))

- **Helper anchors on the MAIN worktree** — `create` / `cleanup` / `list` resolve the repo root via `git worktree list` (first entry = main worktree), not `rev-parse --show-toplevel`, so they stay correct even when invoked from inside a linked worktree (e.g. `idd-close` GC running with `--cwd <worktree>`). Codex caught the prior silent-no-op via fixture.
- **`create` refuses a wrong-branch canonical path** — `.claude/worktrees/idd-<N>/` registered on a non-`idd/<N>` branch now exits 4 instead of a misleading exit 0.
- **`ensure_gitignore` refuses to append through a symlinked `.gitignore`** (warns + continues).

### Refactored

- **`idd-implement` Phase 0.5 accepts a pre-existing worktree branch** ([#167](https://github.com/PsychQuant/issue-driven-development/issues/167)): when invoked inside a helper-created `idd/<N>-*` worktree,Phase 0.5 adopts the existing branch(**slug-agnostic** — matches on the `idd/<N>-` prefix,not the full slug)instead of creating a fresh one,so a `idd-worktree.sh create` → `/idd-all --cwd` flow composes cleanly end-to-end。 Non-worktree single-issue invocation unchanged。

- **`idd-close` best-effort terminal worktree garbage collection** ([#167](https://github.com/PsychQuant/issue-driven-development/issues/167)): at close,if the issue was worked in a `.claude/worktrees/idd-<N>/` worktree,`idd-close` opportunistically cleans it up。 Best-effort only — **never blocks close**(cleanup failure is logged, not fatal)。

### Notes

- Plugin v2.75.0 是 **minor** bump — additive backward-compatible feature(parallel-IDD opt-in;sequential single-window workflow unchanged)。
- **Convergence model**:N parallel issues → N independent PRs(no merge-back)。 Single-cluster-PR work(root + auto-emergent ripple under one branch / one review PR)stays on the sequential `/idd-all-chain` path — worktree isolation is for *independent* parallel issues, not for clustering。
- **Case A explicitly DEFERRED**:within-window agent teams with merge-back(multiple agents sharing one window, converging back to a single branch)is out of scope for this change。 Only Case B(multi-window / multi-instance parallelism, divergent PRs)ships here。

## [2.74.0] - 2026-05-25

### Added

- **`/idd-clarify` Step 4.8.A unattended-mode auto-defer** ([#137](https://github.com/PsychQuant/issue-driven-development/issues/137)): under `[ ! -t 0 ] || [ -n "$IDD_ALL_UNATTENDED" ]` detection, scan mode emits `deferred` rows with registry-cited reason literal `unattended-auto-Step-4.6-deferred` (instead of `surfaced`)。 5-column table schema(Type / Source / Suggested canonical / Status / Reason)used in unattended variant;attended mode preserves 4-column legacy schema unchanged。 Closes #137 design space收斂 Option D(per /spectra-discuss + user explicit pick post #150 reframe)— reuse existing `deferred` enum 取代 new `unattended_review_pending` enum 提案;preserve audit visibility per #148 file-by-default discipline。

- **Reason pattern registry in `rules/append-vs-modify.md`** ([#137](https://github.com/PsychQuant/issue-driven-development/issues/137)): new `### Reason pattern registry` section as single source of truth for gate-recognized reason literals。 First registered:`unattended-auto-Step-4.6-deferred`(`/idd-clarify` Step 4.8.A → `/idd-diagnose` Step 0.5 gate)。 3+ SKILL.md sites SHALL cite by reference,not inline duplication — prevents typo drift HIGH risk surface across coordinating gates。 Registry规範 dot-escape + anchored case-sensitive regex convention for new literals。

- **`openspec/specs/idd-clarify/spec.md`** ([#137](https://github.com/PsychQuant/issue-driven-development/issues/137)): NEW greenfield spec — 7 SHALL requirements covering scan/update mode dispatch, three-class detection (terminology / ambiguity / missing-context), Step 4.8.A unattended detection, registry citation, IC_R007 source preservation, mandatory `/idd-issue` Step 4.6 auto-delegation, scan-mode source guard。 Retroactive #135 codification + #137 unattended branch。

- **`openspec/specs/idd-diagnose-clarity-gate/spec.md`** ([#137](https://github.com/PsychQuant/issue-driven-development/issues/137)): NEW greenfield spec — 7 SHALL requirements covering hard-refuse baseline (#135), reason-pattern accept for registry-cited unattended-auto-deferred rows (#137), legacy `deferred` row refusal preservation, dot-escaped anchored regex convention, legacy backward-compat silent proceed, all-resolved silent proceed, cross-site literal alignment guarantee。

### Refactored

- **`/idd-diagnose` Step 0.5 gate per-row reason scan** ([#137](https://github.com/PsychQuant/issue-driven-development/issues/137)): gate logic 改 `deferred` row blanket REFUSE 為 per-row reason regex 分流(dot-escaped `^unattended-auto-Step-4\.6-deferred$`)— registry-cited literal → PROCEED-with-warn(emit audit line to stderr 標示 count + 引導 user 看 /idd-all Phase 6 Action items),non-match → preserve legacy REFUSE。 `surfaced` rows unchanged(仍 REFUSE)。 `(category: state-field-update, scope: gate condition relaxation per #150 Path C pattern + #137 reason-pattern accept)` per `rules/append-vs-modify.md`。

- **`/idd-all` Phase 6 final report Action items surface** ([#137](https://github.com/PsychQuant/issue-driven-development/issues/137)): Phase 6 終端 report 之後 scan invoked sub-issues' bodies(root + spawn manifest 衍生 issues if any)for `### Clarity Surface` rows with registry-cited reason literal;found rows append 到「## Action items (require human review)」section with cite to Reason pattern registry + 引導 user `/idd-clarify resolved=<idx>,<reason>` 解決路徑。 Non-noisy:無 auto-deferred rows → section 不 emit。 `(category: audit-block-append, scope: "## Action items" final report section)`。

### Notes

- Plugin v2.74.0 是 **minor** bump(activate #150 `state-field-update` category for `/idd-clarify` Step 4.8.A;non-BREAKING 因 legacy `deferred` rows 行為不變)。
- 本 change 是 `#150`(action-scoped modify discipline,shipped v2.73.0)落地的第一個下游 design — activates 4 `#150` mechanisms:`state-field-update` category extension、`audit-block-append` category(Phase 6 Action items)、Path C `authoritative_source` pattern(gate condition-based dispatch deterministic)、strict reason literal naming(prevent drift)。
- Cluster PR with #150:branch `idd/137-150-action-scoped-cluster` 含兩 issue's implementation,cluster close via `/idd-close #137 #150`(per-issue closing summary required per IDD discipline)。
- Sister `#152` filed for git hygiene tangential(3 pre-existing dirty items pollute cluster PRs — surfaced via #137 tangential sweep,routing TBD)。

## [2.73.0] - 2026-05-25

### Spec discipline (declared, runtime enforcement deferred to follow-up issue)

- **`/idd-edit --replace` SHALL declare scope** ([#150](https://github.com/PsychQuant/issue-driven-development/issues/150), [spec](../../openspec/specs/append-vs-modify-discipline/spec.md) Requirement 4): action-scoped modify discipline 規範 `/idd-edit --replace` 屬 `bounded-section-replace` category — invocations SHALL be made with explicit `--scope whole-comment` (full-comment overwrite acknowledgment) OR `--section <heading-within-comment>` (named subsection scope). `--append` 跟 `--prepend-note` 屬 `audit-block-append` category (scope inherent in mode semantics) — no flag required.

  **Status**: Spec-documented + AI / user invocation discipline (Claude orchestrator reads the spec + applies). **Bash-runtime enforcement deferred to [#154](https://github.com/PsychQuant/issue-driven-development/issues/154)** after 3 verify iterations (R1/R2/R3) each surfaced new bugs in incremental bash patching attempts — implementation needs proper standalone proposal with multi-line body handling + parser pattern + errata flow integration designed upfront.

  **Recommended invocation pattern (AI / user discipline)**:
  ```bash
  /idd-edit comment:NNN --replace --scope whole-comment --body "..."
  /idd-edit comment:NNN --replace --section "### Sister Concerns Filed" --body "..."
  ```

- **`/idd-edit` verbatim-preserve guard for user-authored comments** ([#150](https://github.com/PsychQuant/issue-driven-development/issues/150), [spec](../../openspec/specs/append-vs-modify-discipline/spec.md) Requirement 5): all 3 modes SHALL refuse modifications to comments where `author_association ≠ OWNER` and author is not in known-bot allowlist. Aligns IC_R007 verbatim source preservation discipline at comment layer. Override via `--override-user-content` + `--reason="<rationale>"`.

  **Status**: Same as above — spec discipline + AI/user invocation guideline; runtime enforcement deferred to [#154](https://github.com/PsychQuant/issue-driven-development/issues/154).

  **Recommended override pattern**:
  ```bash
  /idd-edit comment:<external-user-id> --append --body "..." \
    --override-user-content --reason="Reformatted at original author's email request 2026-05-25"
  ```

### Added

- **`plugins/issue-driven-dev/rules/append-vs-modify.md`** ([#150](https://github.com/PsychQuant/issue-driven-development/issues/150)): new plugin-level rule codifying action-scoped modify discipline. 7-category taxonomy(`state-field-update` / `bounded-section-replace` / `audit-block-append` / `inline-replace-before-publish` / `verbatim-preserve` / `append-only` / `free-rewrite`)+ decision tree for new modify-actions + boundary with IC_R007 / IC_R010 / IC_R011 sister principles + Path C gate-logic generalization pattern + backward-compat fallback note。 Parallel to existing IC rule file pattern。

- **`openspec/specs/append-vs-modify-discipline/spec.md`**: normative spec with 8 SHALL requirements + 16+ scenarios。 Sourced from change `add-action-scoped-modify-discipline`(see `openspec/changes/archive/<date>-add-action-scoped-modify-discipline/`)。

### Refactored

- **Path C gate-logic generalization across 4 sites** ([#150](https://github.com/PsychQuant/issue-driven-development/issues/150)): `idd-close` Step 0 / `idd-verify` checklist scan / `idd-update` body sync gate / `idd-implement` Step 5 Checklist Sync 統一採用 `authoritative_source` resolution(`## Implementation Complete > ### Checklist` → `## Current Status > ### Tasks` → `## Todo`/`## Tasks`/`## Checklist` priority order)。 `#515` supersession bridge 邏輯升格為通用 pattern;legacy fallback(無 authoritative_source → scan all sources)保留 backward compat。 Strategy / Implementation Plan checkboxes 在 implementation 後一律視為 superseded snapshot,不再 gate-block。

- **Retroactive action category labels** ([#150](https://github.com/PsychQuant/issue-driven-development/issues/150)): existing modify-actions retroactively 在 SKILL.md inline note 標 category — `/idd-update`(`bounded-section-replace`)/ `/idd-clarify`(`state-field-update`)/ `/idd-close` Step 3.5 inline replace(`inline-replace-before-publish`)/ IC_R011 audit PATCH in 5 skills(`audit-block-append`)。 `/idd-edit` labels deferred to [#154](https://github.com/PsychQuant/issue-driven-development/issues/154) along with runtime enforcement (3 verify iterations exposed that bash-level enforcement needs a proper proposal, not incremental patches)。 未來新 modify-action 應在 SKILL.md 描述加 `(category: <name>)` inline note per spec discipline。

### Notes

- Plugin v2.73.0 是 minor bump(spec discipline declaration for `/idd-edit` — not runtime BREAKING since enforcement deferred to follow-up [#154](https://github.com/PsychQuant/issue-driven-development/issues/154))。
- 本 change ship 後 sister `#137`(unattended-mode Clarity Surface contract)+ `#151`(commit-body auto-close trap remediation)的 design 必須 align 新 principle。
- Dogfood paradox:本 change 在 spec-driven 流程內 ship,但 spec-driven flow 本身 pre-existing 不 compliant — `proposal.md` / `design.md` / `tasks.md` 屬 `free-rewrite`(docs),`spec.md` ship 後落 `verbatim-preserve`(spec frozen)。

## [2.72.0] - 2026-05-25

### BREAKING (behavioral)

- **IC_R011 follow-up filing default flipped from "ask 3-option" to "file by default + 3-category skip taxonomy"** ([#148](https://github.com/PsychQuant/issue-driven-development/issues/148)): user feedback after 3 consecutive `file all`-variant choices in one session ("預設要開起 issue,不然過去的問題就會消失了吧,除非是無法解決的問題") triggered systematic default-flip across 5 SHALL-tier IC_R011 sites. `idd-diagnose` Step 3.6 / `idd-plan` Step 2.5 / `idd-implement` Step 5.7 / `idd-issue` Step 4.7 / `idd-verify` Step 5b now file by default without `AskUserQuestion`. Skip requires explicit 3-category taxonomy: **(a) unactionable observation** (real skip, no issue), **(b) infeasible but understood** (auto-file P3 with `blocker:infeasible` label), **(c) blocked on external state** (auto-file P3 with `blocker:waiting` label). Only (a) avoids filing — (b) and (c) preserve the parking lot.

- **`idd-close` Step 3.5 SHOULD-tier preserved** — closing summary follow-up scan retains legacy `[file all] / [file selected] / [skip]` 3-option ask (closure is wrap-up moment, not deliberation per canonical Section 6).

- **Escape hatch semantic shift** — `AI_LOW_BAR_ISSUE_FILING=false` env var + `# Disable IC_R011` repo CLAUDE.md flag preserve their names but shift semantics from "silent skip checkpoint" to "revert to pre-default-flip 3-option ask". No new env var introduced. CI / unattended (no TTY) environments with `=false` set fall back to implicit (a) skip + audit trail (no AskUserQuestion possible).

- **Audit trail format change** — `Skipped per user choice (...)` superseded by categorized `Skipped: (a)|(b)|(c) ...` lines for SHALL-tier sites. `idd-close` SHOULD-tier preserves legacy string. Downstream telemetry / log analysis tools matching the legacy string need to extend regex:
  ```bash
  # v2.72.0+ migration hint
  grep -E "Skipped(:| per user choice)" .claude/.idd/
  ```

### Refactored

- **Canonical reference `references/ic-r011-checkpoint.md` now holds the normative procedure body** (Decision 4 from #148 design): grew from 301 → 397 lines absorbing file-by-default behavior, 3-category skip taxonomy, audit trail format table (6 literal strings), Source footer normative format, Skill citation template (Section 8). 6 implementing skill SKILL.md files refactored from inline procedure duplication (~50 lines each) to cite-only form (~15-20 lines per site) per Section 8 citation template. Net effect: future IC_R011 spec changes only edit 1 file (canonical ref) instead of syncing 7 places. Maintainer grep `grep -L 'per IC_R011' plugins/issue-driven-dev/skills/idd-*/SKILL.md` returns empty (all 6 sites cite).

### Fixed

- **`idd-verify` Step 5b lacks canonical "Rule (SHALL/SHOULD)" framing** ([#149](https://github.com/PsychQuant/issue-driven-development/issues/149)): closed as side effect of #148 refactor. `idd-verify` Step 5b now opens with explicit `**Rule (SHALL)**` framing line consistent with other IC_R011 sites. Spec consistency gap eliminated.

### Notes

- Plugin v2.72.0 is a **minor** bump (over v2.70.0) covering BREAKING behavioral change. Marketplace.json sync deferred to `/idd-close` Step 6.5 chain (per repo precedent).
- Skipping 2.71.0 — intentional (BREAKING tier change deserves visible minor gap).
- Dogfood: this CHANGELOG entry itself was authored under the OLD default (3-option ask); first invocation under the NEW default is the post-apply `/idd-diagnose` test per task 5.1 acceptance.

## [2.70.0] - 2026-05-20

### Fixed

- **`idd-issue` Step 1 pasted-image immediate-persistence** ([#112](https://github.com/PsychQuant/issue-driven-development/issues/112)): Claude Code's `~/.claude/image-cache/<session-id>/` is per-session + cleared by context compaction / session lifecycle / session-id rollover. Step 1 → Step 4 separation (read annotation in Step 1, upload in Step 4) spans `AskUserQuestion` + Step 2.5/2.6 + Step 3 `gh issue create` + Step 4 upload — easily long enough for cache eviction. 2026-05-20 downstream incident (`kiki830621/ai_martech_global_scripts#788`) hit exactly this failure mode. NEW immediate-persistence rule: when Step 1 encounters `[Image: source: <path>]` annotation, `cp` to `/tmp/idd-issue-attachments/issue_pending_<ts>_<rand>.png` in the **same tool turn** that reads the annotation; Step 4 references the staged path, not the original cache path. Anonymous `/tmp` staging (POSIX-safe, system-cleanup-friendly, no repo pollution) per `feedback_lead_minimal`. Fallback for already-evicted source: warn + continue without that attachment.

### Refactored

- **`spectra-archive` skill `.agents/` ↔ `.claude/` sync** ([#93](https://github.com/PsychQuant/issue-driven-development/issues/93)): #93 surfaced 3-copy divergence between `.claude/skills/`, `.agents/skills/`, and `plugins/.../references/spectra-skills/`. Investigation refuted the diagnose-time recommendation to delete `.agents/` — 4 openspec specs reference `.agents/skills/spectra-*/SKILL.md` as Spectra-tier dependencies (the path is LIVE, not legacy). Revised disposition: sync `.agents/skills/spectra-archive/SKILL.md` from `.claude/` so both LIVE load paths carry the v1.3+ Implementation Complete auto-post feature (#56). `plugins/.../references/spectra-skills/spectra-archive/` left as historical snapshot (no markdown cross-refs found; low cleanup ROI per `lead-minimal`). **Sister-skill divergences out of scope**: 7 other spectra-* skills (audit / discuss / propose / apply / ingest / debug / commit) also diverge between `.claude/` and `.agents/` — audit comment on #93 documents the drift matrix. **Sister issues NOT auto-filed in this PR** per `feedback_lead_minimal` — drift documented as observation, separate issues will be filed if specific divergence causes user-visible friction. (Original wording "filed for separate follow-up as needed" was misleading per #115 DA finding DA-1 — no issues actually filed.) Drift-prevention CI hook deferred until drift recurs naturally.

- **`idd-implement` cluster detection glob hardening + Option A-final doc** ([#100](https://github.com/PsychQuant/issue-driven-development/issues/100)): two non-blocking findings from PR #99 (#96) verify rounds.
  - **Finding 1 (design)** — Option A (cluster mode unconditionally forces PR regardless of branch context) confirmed final. NEW `### Feature-branch + cluster + direct-commit — rejected case` subsection in `references/pr-flow.md` § Cluster mode override documenting the rejected Option B (branch-context-gated cluster direct-commit) with comparison table + rationale. Contract simplicity wins; feature-branch direct-commit workflow remains viable for single-issue `--no-pr` invocations.
  - **Finding 2 (refactor)** — `idd-implement` Step 0.5 cluster detection bash hardened. Previous glob `\#[0-9]*` over-matched (`#42abc` counted, `#34 #34` over-counted as 2). Replaced with strict integer check (`[[ "$arg_num" =~ ^[0-9]+$ ]]`) + associative-array dedup matching the documented `^#\d+$` form in `batch-and-cluster.md`. 0 behavior change for well-formed distinct invocations. **Quiet behavior change for malformed tokens** (per #115 DA finding DA-2): pre-v2.70.0, `#42abc` was counted as a cluster member (causing later failures when used as issue number); post-v2.70.0 it's silently skipped from the count. Users invoking with typo'd tokens get cluster-mode evaluation based on well-formed tokens only — failure modes shifted from "fail mid-loop on bad number" to "treat as if token not present".

### Notes

- Plugin v2.70.0 is a **minor** bump (over v2.69.0) covering 3 issues across `idd-issue` + `idd-implement` + `pr-flow.md` + `.agents/skills/spectra-archive/SKILL.md`. All changes additive (#112 immediate-persistence + #93 sync + #100 glob hardening + Option A-final documentation). Cluster PR for review surface — verify ensemble runs over the cumulative diff.
- Marketplace.json sync deferred to `/idd-close` Step 6.5 chain (per repo precedent).

## [2.69.0] - 2026-05-20

### Fixed

- **`idd-verify` DA timeout sentinel detection broadening + write-side discipline** ([#88](https://github.com/PsychQuant/issue-driven-development/issues/88)): `/idd-verify --pr 82` in downstream `PsychQuantHsu/psychophysical_representations` exposed that DA agent wrote a VARIANT sentinel string that didn't match the exact-prefix regex at Step 2.5a line 558 → coordinator missed timeout → silent N-1 engine degradation. Two-track fix per #88 diagnosis: (a) read-side regex broadened to `grep -qiE '^\[[[:space:]]*stage[[:space:]]*2\.5[[:space:]]*recovery[[:space:]]*:[[:space:]]*devils?[[:space:]_-]*advocate[[:space:]_-]*timeout'` tolerating case drift / internal whitespace / separator drift (underscore vs hyphen vs space) / apostrophe variants; (b) write-side Step 2 DA spawn block gains canonical-sentinel-string discipline comment block specifying exact required form. Defense in depth.

### Refactored

- **CRLF → LF normalization across 4 idd-* SKILL.md files** ([#95](https://github.com/PsychQuant/issue-driven-development/issues/95)): #95 surfaced CRLF line terminators in `skills/idd-implement/SKILL.md`. Audit during fix revealed 3 SISTER files with the same issue: `skills/idd-close/SKILL.md` (912 CR chars), `skills/idd-diagnose/SKILL.md` (689), `skills/idd-issue/SKILL.md` (2007). Total 4259 CR characters stripped. Pure whitespace diff (`git diff --check` clean post-fix). 0 semantic change — Claude Code reads file content as text, normalizes whitespace internally. Pre-fix: `git diff --check` flagged touched lines as 'trailing whitespace' on every edit. Direct-commit `9a7244e` (no PR — pure whitespace + 4259-line balanced diff would be review-noise-dominated).

### Notes

- Plugin v2.69.0 is a **minor** bump (over v2.68.0) covering 2 fixes shipped via direct-commit (no PR). Direct-commit defensible for: (a) line-ending normalization (#95) where PR diff would be review-noise-dominated and `git diff --check` is sufficient verification; (b) DA sentinel regex broadening (#88) where the change is a localized regex tightening with clear rollback path and no cross-skill interactions.
- Marketplace.json sync deferred to manual cycle (this release didn't go through `/idd-close` Step 6.5 chain because both issues closed via direct-commit + audit comment paths).

## [2.68.0] - 2026-05-20

### Changed

- **Phase 0.4 diagnosis-detection precision sweep** ([#59](https://github.com/PsychQuant/issue-driven-development/issues/59), [#64](https://github.com/PsychQuant/issue-driven-development/issues/64), [#65](https://github.com/PsychQuant/issue-driven-development/issues/65)): 3 sister fixes from [#53](https://github.com/PsychQuant/issue-driven-development/issues/53)'s verify follow-up family.
  - **#59** — `idd-all` 2 substring sites (line 450 complexity readback + line 533 Spectra context capture) swapped from `'## Diagnosis' in c['body']` to line-anchored `re.search(r'(?m)^## Diagnosis', c['body'])`, matching `check-diagnosis-readiness.sh` canonical convention shipped in #53 / PR #58. Cited `idd-list:115` / `idd-update:120` sites are prose, not code; `idd-close:416` uses `startswith()` (already line-1-anchored).
  - **#64** — `scripts/check-diagnosis-readiness.sh` regex widened from `^## Diagnosis` to `^[ ]{0,3}## Diagnosis` for CommonMark spec's 1-3 space leading indent tolerance on ATX headings. 0 behavior change for canonical IDD comments (col-0 = `[ ]{0}`).
  - **#65** — NEW comment block in `scripts/check-diagnosis-readiness.sh` documenting line-based detection's fenced-code false-positive limitation (Approach A from diagnosis decision point). Mitigation is the chain Phase 0.4 AskUserQuestion user override.

### Notes

- Plugin v2.68.0 is a **minor** bump (over v2.67.0): 3 same-family precision fixes from #53 verify follow-up. All additive.
- **Not in scope this PR**: [#61](https://github.com/PsychQuant/issue-driven-development/issues/61) (shell test fixture infra) — Plan-tier with framework-choice surface deferred per `feedback_lead_minimal`. Stays diagnosed.
- Marketplace.json sync deferred to `/idd-close` Step 6.5 chain (per repo precedent).

## [2.67.0] - 2026-05-20

### Changed

- **`idd-issue` multi-finding mode — 5-issue spec hardening family from #48 verify** ([#75](https://github.com/PsychQuant/issue-driven-development/issues/75), [#76](https://github.com/PsychQuant/issue-driven-development/issues/76), [#77](https://github.com/PsychQuant/issue-driven-development/issues/77), [#79](https://github.com/PsychQuant/issue-driven-development/issues/79), [#80](https://github.com/PsychQuant/issue-driven-development/issues/80)): 5 sister issues from #48's 6-AI verify, all same-file (`skills/idd-issue/SKILL.md`), shipped as one chain.

  - **#75 — Content sanitization contract** (security). NEW `### Content sanitization contract (v2.67.0+, #75)` subsection: dual-track contract (jsonl `finding_quote` verbatim per IC_R007 line 1007 + GitHub body `finding_quote_display` sanitized — strip C0/C1 control chars, warn-and-strip bidi-override U+202A-U+202E + U+2066-U+2069, normalize CRLF); `sanitize_source_label()` bash helper that strips control chars + escapes backticks + **refuses** (not silently strips) embedded `@[A-Za-z0-9_-]+` mention tokens (cross-references `rules/tagging-collaborators.md` 5-step protocol); mandate `jq --arg` / `--argjson` parameter binding (refuses string-interpolation anti-pattern vulnerable to JSON injection). `finding_quote` CAUTION banner above schema makes the untrusted-content invariant readable from the file itself.

  - **#76 — `run_id` collision + symlink overwrite hardening** (bug). `run_id` format: ISO-8601 second precision → millisecond precision + UTC Z suffix + nonce-retry on collision. Pre-v2.67.0 second-precision collided under parallel `/loop` / CI batch / concurrent terminals → silent audit-trail overwrite (the **irreversible-side-effect** failure mode added to Layer P vocabulary in v2.64.0 #103 F4). TOCTOU symlink check before jsonl write (`[ -L "$JSONL_PATH" ] && abort`) closes the predictable-path + truncate-write hardening gap (attacker with local FS write access could pre-create the audit path as a symlink at e.g. `~/.ssh/authorized_keys`). Noclobber retry helper (`JSONL_WRITE_GUARD`) on hostile concurrency.

  - **#77 — 7 corner-case spec contract gaps** (enhancement). Gap 1 — flag-conflict refusal layering table (explicit flag pairs at Step 0 arg-parse vs auto-trigger conflicts post-Stage 1). Gap 2 — `partner_eligible_set` formal definition consolidating rules previously 18 lines apart. Gap 3 — Stage 3 `[Edit row N]` soft cap at >5 cumulative edits. Gap 4 — `[Back to top-3]` added as 5th option in Stage 2 Other second-level picker. Gap 5 — Stage 1 entry MUST canonicalize source paths + refuse paths outside repo work tree. Gap 6 — agent-crash recovery documented as known gap with trade-off rationale. Gap 7 — Stage 4.5 unattended-mode fallback (no TTY + `IDD_ALL_UNATTENDED` / `CI` → auto-default to `skip-commit`).

  - **#79 — Audit trail completeness** (enhancement). Gap 1 — abort-path now writes minimal `aborted: true` jsonl with `actions[]` already dispatched + partial timestamps; footer link no longer 404s after abort. Gap 2 — footer template adds `> **Action**: {create|comment|edit|update}` line. Gap 3 — schema `source_type` enum adds `"srt"` as first-class adapter.

  - **#80 — Stage 1 reproducibility + Stage 2 scoring + N<3 picker** (enhancement). Gap 1 — Stage 1 anchor heuristics for "AI MAY merge / MAY split" clauses. Gap 2 — `max_possible_score` denominator explicitly defined as `title_token_count × 2 + min(body_token_count, 300) × 1`. Gap 3 — degenerate-case picker shape table (N=0 → skip to Other; N=1 → 1+Other; N=2 → 2+Other; N≥3 → unchanged).

  Schema additions: `aborted?: boolean` (#79 Gap 1), `"srt"` enum value (#79 Gap 3), CAUTION banner above schema (#75 F1). Audit footer additions: action type line (#79 Gap 2), validity caveat (#79 Gap 1). All changes additive.

### Notes

- Plugin v2.67.0 is a **minor** bump (over v2.66.0): 5 same-file spec hardening additions to `idd-issue` multi-finding mode. No behavior change for inputs that already worked correctly under the looser pre-v2.67.0 contracts; user-visible changes for inputs that exercised the corner-case gaps (hostile concurrency, abort path, srt sources, etc.).
- Marketplace.json sync deferred to `/idd-close` Step 6.5 chain (per repo precedent, same path used by #103 / #102 / #110).

## [2.66.0] - 2026-05-20

### Added

- **`idd-close` Step 3.6 — Residue Acknowledgement** ([#105](https://github.com/PsychQuant/issue-driven-development/issues/105)): closes the `### Residue` write-only loop from #103. v2.64.0 added `### Residue` to the Diagnosis template (NSQL §4.6 — non-operationalizable intent) but no downstream skill consumed it. Per #103 PR #104 Devil's Advocate finding D2: "latent capacity for the section to drift into ritual filler with no consumer pressure to keep it honest." Step 3.6 gives Residue its first consumer at close time. Reads latest `## Diagnosis` comment's `### Residue` section (mirrors Step 0 supersession). Silent skip when section missing, content is `(none)`, or pre-v2.64.0 format. When non-empty, AskUserQuestion 3-option (`still residue — acknowledge` / `file as follow-up issue(s)` / `skip — audit trail only`). Audit trail PATCH appends `### Residue Acknowledgement` to the in-memory closing summary draft before publish. Filed follow-ups get spawn manifest entries when chain context active. SHOULD-tier (non-blocking) per closure-tier IC_R011 eligibility. Step 0.5 Bootstrap adds `residue_acknowledgement` task. Placement mirrors Step 3.5's drafted-summary-scan pattern; must run before Step 4 publish so audit PATCH operates on same draft.

- **`idd-issue` Step 5 — CI/loop hard-parse warning** ([#107](https://github.com/PsychQuant/issue-driven-development/issues/107)): #103 PR #104 expanded `idd-issue` Step 5 from metadata-only to also echo AI-rendered `## Type` / `## Expected` / `## Actual` + plain-language interpretation. Strictly better for human readers (misparse catchable from terminal) but a silent surface change for CI / `/loop` scripts that hard-parse Step 5 stdout. Adds one ⚠ paragraph mirroring the v2.55.0 `--no-multi-finding` CI warning precedent. Wording is near-verbatim from the issue body's `## Expected`, with two skill-internal additions: the `#107` self-reference suffix on the `v2.64.0+` marker, and a parenthetical pointer to the parallel precedent (no line number — paths rot). No behavior change — purely defensive documentation.

### Changed

- **PR-body checklist wording aligned across the IDD documentation family** ([#108](https://github.com/PsychQuant/issue-driven-development/issues/108)): #102 shipped the NSQL doctrine that `verify-gated PASS` is the terminal default disposition but only updated `idd-all-chain` Phase 5; the parallel templates were intentionally deferred. #108 closes the 5-template + 3-satellite consistency family.
  - **4 PR-body templates** (`skills/idd-implement/SKILL.md:503` + `skills/idd-all/SKILL.md:755` + `references/pr-flow.md:135` + `references/chain-flow.md:254`) drop legacy `Pending: human review of this PR + /idd-close after merge` framing; default wording becomes `- [x] **Verify-gated**: PR verify PASS — ready to merge → /idd-close #${NUMBER} after merge` (or cluster variant for `chain-flow.md`). Per Option A from #108 diagnosis: `idd-implement` does NOT accept `--review` flag (remains `idd-all` + `idd-all-chain` only); direct `idd-implement` invocations get the default wording without conditional.
  - **F3 satellite** — `idd-all-chain` Phase 4 final stdout report dispatches on `$REVIEW_FLAG`: default emits `Verify: verify-gated PASS across cluster — cluster ready to merge` + `Next: Merge → /idd-close`; with `--review` emits `awaiting human acceptance (re-opened confirmation loop per --review)` + `Next: Review PR → Merge after acceptance → /idd-close`. Built via explicit `if/else` before the heredoc to avoid the `${VAR:-word}` mutex pitfall hardcoded into the doctrine after PR #109 F1.
  - **Trace 1 example refresh** — `idd-all/SKILL.md` Trace 1 example block (lines 893-901) shows the v2.65.0+ wording: default `Verify: verify-gated PASS` + `Next: merge`, with a parallel `--review` variant block showing `awaiting human acceptance` + `merge after acceptance`. Aligns documentation with actual Phase 6 output.
  - **DA3 wording precision** — `--review` flag is now described as **orchestrator-scope messaging-only** (was just `messaging-only`) in 3 sites (`idd-all` Phase 0 args parsing comment, `idd-all-chain` Phase 0 args parsing comment, `MANIFESTO.md` Human-in-the-loop `--review` paragraph). The qualifier prevents the misreading: the flag is messaging-only AT THE ORCHESTRATOR (doesn't change skill behavior, doesn't make orchestrator wait), but humans + CI parsers downstream can react to the changed text differently — so the flag is not messaging-only end-to-end.

### Notes

- Plugin v2.66.0 is a **minor** bump (over v2.65.0): new `idd-close` step (additive behavior at close time) + 4 default PR-body wording strings change (user-visible diff in every PR opened by IDD orchestrators) + new conditional in `idd-all-chain` Phase 4 stdout. Patch would have under-claimed.
- Marketplace.json sync deferred to `/idd-close` Step 6.5 chain (per repo precedent, same path used by #103 / #102).

## [2.65.0] - 2026-05-20

### Added

- **`MANIFESTO.md` — Human-in-the-loop: IDD 即 NSQL Confirmation Protocol section** ([#102](https://github.com/PsychQuant/issue-driven-development/issues/102)): formalizes the doctrine that IDD's human-in-the-loop **is** an instance of the NSQL Confirmation Protocol ([kiki830621/NSQL](https://github.com/kiki830621/NSQL) v4.1.0, already registered as a reference project in CLAUDE.md via #103's `fd2f21c`). Doctrine elements: (1) NSQL confirmation loop ⇆ IDD pipeline mapping table — human's confirmation loop closes **before** execution (at `issue` + `idd-diagnose`); `idd-verify` is an execution-fidelity check, not a confirmation loop. (2) **`verify-gated` is the named, sanctioned terminal default disposition** — one clean 6/6 verify PASS is sufficient to merge; issue was the acceptance contract, verify confirmed delivery. (3) Verify-as-review reframe — 5 specialized adversarial agents + an independent model (Codex) on correctness exceed a single human merge reviewer's thoroughness; "AI verify PASS = no review" is a backwards read. (4) **`--review` flag — opt-in to re-open the confirmation loop**, NOT a quality gate, per-invocation flag (NOT a standing config field — exceptions don't warrant standing policy). (5) auto-merge legitimacy under verify-gated PASS, justified by "verify is the gate" (not "merges are reversible"); guardrails mandatory; `auto-merge ≠ auto-close`; autopilot mechanics belong to [#37](https://github.com/PsychQuant/issue-driven-development/issues/37) — `idd-all` default behavior unchanged (鐵律 `永遠不 auto-merge PR` stays).

- **`--review` flag on `idd-all` + `idd-all-chain`** ([#102](https://github.com/PsychQuant/issue-driven-development/issues/102)): per-invocation messaging-only flag implementing the MANIFESTO doctrine above. Default Phase 6 report on `idd-all`: `Verify: verify-gated PASS` + `Next: merge <PR>, then /idd-close #N` (drops the legacy `Pending: human review` framing that implied a default second gate). With `--review`: `Verify: verify-gated PASS — awaiting human acceptance (re-opened confirmation loop per --review)` + `Next: review PR, merge after acceptance, then /idd-close #N`. `idd-all-chain` mirrors the same pattern: Phase 0 args parsing recognizes `--review`, Phase 2 chain loop propagates the flag to each chained `/idd-all #M --in-chain` invocation (so per-issue Phase 6 reports also reflect), Phase 4 cluster PR body checklist dispatches conditionally — default `- [x] Verify-gated: per-issue verify PASS — cluster ready to merge`, `--review` → `- [ ] Pending: human acceptance review of cluster PR (per --review flag)`. Flag is orthogonal to `--pr`/`--no-pr`/`--in-chain`/`--bfs`/`--cwd` (no mutex). Effect is messaging-only — does NOT make the orchestrator wait, does NOT change `idd-implement`/`idd-verify`/`idd-close` internals.

### Notes

- Discuss-conclusion-aligned scope: `idd-implement` Step 5.5 + `idd-all` Phase 5 + `references/pr-flow.md` + `references/chain-flow.md` PR-body checklist wording **intentionally left at old wording** in this release. Sister consistency follow-up tracked as [#108](https://github.com/PsychQuant/issue-driven-development/issues/108) — "Sync PR-body checklist wording to match #102 NSQL doctrine" — to land in a separate PR. (Originally 4 templates; surfaced as 5-template family during /idd-implement #102 Step 5.7 sister sweep — `chain-flow.md:254` is the canonical chain-shell contract doc that mirrors the same `Pending: human review of cluster PR` wording the orchestrator skills used to emit.)

## [2.64.0] - 2026-05-20

### Changed

- **IDD human-in-the-loop reconciled to the NSQL confirmation protocol** ([#103](https://github.com/PsychQuant/issue-driven-development/issues/103)): NSQL ([kiki830621/NSQL](https://github.com/kiki830621/NSQL) v4.1.0) is registered as a reference project in the repo `CLAUDE.md`; this change aligns IDD's front-half human touchpoints to it. **F1** — `idd-issue` Step 5 report now echoes the AI-rendered interpretation (`## Type` / `## Expected` / `## Actual` + plain-language interpretation), so a misparse is catchable without opening the issue (NSQL `run → report` — creating an issue is reversible, so no confirm gate, but the report must state *what was done*). **F2** — `idd-diagnose` Layer V `clarify now` now renders candidate interpretations for the user to pick (NSQL P1, Read-Only for Humans), with free-text as the named fallback for un-enumerable questions. **F3** — the Diagnosis report template gains a `### Residue` section (NSQL §4.6 — non-operationalizable intent / horizon is marked, not silently dropped; distinct from Layer V vagueness: Layer V = the issue is unclear, residue = the issue is clear but part of its intent is non-operationalizable). **F4** — the Layer P "risk-sensitive boundary" signal (`rules/sdd-integration.md` + the `idd-diagnose` Step 3.5 inline copy) adds "irreversible side effects" to its enumerated list. Diagnosed Spectra → `/spectra-discuss` re-evaluated the 4 audit findings under NSQL v4.1.0's traceability gate (F1 dissolved from "add a confirm gate" to "echo the report"; F4 downgraded from a new mechanism to wording) → re-routed to Plan. The IDD↔NSQL doctrine in `MANIFESTO.md` is #102's deliverable, not #103's.

## [2.63.0] - 2026-05-19

### Added

- **`## Cluster-PR eligibility` section in `references/batch-and-cluster.md`** ([#60](https://github.com/PsychQuant/issue-driven-development/issues/60)): criteria table (same-file / same-skill / same-root-issue / same-label / same-review-timing) + >50-line review-surface heuristic for the bundle-vs-split decision; cross-ref from `idd-implement` Cluster-PR mode.
- **`openspec/CONVENTIONS.md`** ([#90](https://github.com/PsychQuant/issue-driven-development/issues/90)): documents the `**GitHub-side tracker**: #NN` canonical Spectra-proposal → GitHub-issue linking convention. (R1 placed it at `openspec/LANGUAGE.md`; 6-AI verify caught that as a reserved spectra-discuss vocabulary filename → R2 relocated to `CONVENTIONS.md`.)
- **`Step 0: Bootstrap Stage Task List` in `.claude/skills/spectra-archive/SKILL.md`** ([#91](https://github.com/PsychQuant/issue-driven-development/issues/91)): 8 `TaskCreate` entries matching the idd-* Bootstrap pattern. The tool-managed command-file surface was intentionally left untouched — its gap is folded into #93.

### Changed

- **`references/usecase-routing.md`** — decision-tree bulk-solve note pointing to row 27 ([#62](https://github.com/PsychQuant/issue-driven-development/issues/62)); `#44 chain-solve` given an explicit URL link in row 27 ([#63](https://github.com/PsychQuant/issue-driven-development/issues/63)).
- **Retroactive notice — v2.55.0 multi-finding behavioral change for CI callers** ([#78](https://github.com/PsychQuant/issue-driven-development/issues/78)): from v2.55.0, `idd-issue source.docx` auto-enters multi-finding mode when the source contains ≥2 findings — changed from the pre-v2.55.0 always-single-issue behavior. Automated / CI / `/loop` callers expecting the legacy single-issue output **must pass `--no-multi-finding` explicitly**. `idd-issue/SKILL.md` now carries this notice inline at the multi-finding override-flags section. (No standalone `## [2.55.0]` entry exists in this CHANGELOG; this is the retroactive record.)

> The 6 issues above are the Simple-tier subset of an 18-issue `/idd-diagnose` batch (6 Simple / 12 Plan) from the #96-backlog cleanup, shipped via cluster-PR #101 (squash `0eb419c`), 6-AI verified R1 CONDITIONAL → R2 PASS.

## [2.62.0] - 2026-05-19

### Added

- **Cluster mode override — `pr-flow.md` canonical doc + `idd-implement` Step 0.5 bash** ([#96](https://github.com/PsychQuant/issue-driven-development/issues/96)): resolves a 3-file contradiction in IDD's PR-vs-direct-commit path resolution. `pr-flow.md`'s resolution-algorithm table had no cluster carve-out while `idd-implement/SKILL.md:49` + `batch-and-cluster.md:133` independently asserted cluster forces PR; `--no-pr` + cluster collision behavior was undefined.

  - **`pr-flow.md` `### Cluster mode override`** — cluster mode (≥2 `#N` args) is an `idd-implement` path-resolution precondition that pre-empts the algorithm table and forces PR path. `idd-verify` / `idd-close` are cluster-aware but consume the path, don't resolve it. Explicit override notice mirrors fork detection; fork+cluster co-occurrence prints both notices.
  - **`idd-implement` Step 0.5 bash** — cluster detection wired: parse `#N` token count → `CLUSTER_MODE` → pre-empt block → `OVERRIDE_SRC` accumulation prints `→ cluster mode (N issues) → PR path enforced (overriding --no-pr / pr_policy=never)`. Local algorithm summary gains row 0.
  - **`batch-and-cluster.md:133`** — rule statement demoted to a pointer at the new canonical section.

  Option A (user-selected from 3 diagnosis candidates). Verified 6-AI × 2 rounds (R1 CONDITIONAL doc/code gap → R2 6/6 PASS with bash impl) + R3 doc fix. Backward compat: single-issue invocation byte-equivalent — cluster carve-out only fires on ≥2 `#N`. Follow-up [#100](https://github.com/PsychQuant/issue-driven-development/issues/100) tracks 2 non-blocking items (feature-branch cluster tension, glob looseness). PR #99 squashed as `b7f72ff`.

## [2.60.0] - 2026-05-18

### Added

- **`/idd-all-chain` multi-root + DFS/BFS traversal + per-root halt** ([#46](https://github.com/PsychQuant/issue-driven-development/issues/46), `multi-root-traversal-idd-all-chain` Spectra change):chain-solve mode 從 single-root 擴成 multi-root forest orchestrator。N=1 行為 byte-equivalent backward compat;N>1 開新能力。

  - **Multi-root invocation**:`/idd-all-chain #A #B #C [--bfs] [--cwd <path>]` 接受 ≥1 root issue。N>1 開 cluster branch `idd/chain-multi-<hash8>-<root1-slug>`(hash8 = first 8 hex of sha256 over sorted-asc roots joined by `-`;collision fallback hash16,double-collision abort)。
  - **NEW `--bfs` flag**:BFS traversal mode(spawn push-back queue,level-by-level across roots,fairness 優先)。Default DFS(spawn push-front,rich subtree first per root)。
  - **Cap redesign for multi-root**:per-root `chain_max_depth` 2→3、global `chain_max_issues` 5→10。兩 cap 獨立 apply,whichever triggers first 勝。每 root subtree 獨立 depth=0 起算。
  - **Verify FAIL = per-root halt**(D4 Option C):failing issue 的 `root_id` 加入 `FAIL_ROOTS`,同 root_id 從 QUEUE 清出,其他 root subtree 繼續(不是 global halt),commits preserved;Phase 4 per-root PASS/FAIL summary 顯示。
  - **PR title dispatches**:N=1 `chain: <root title>`(backward compat);N>1 `chain (multi-root): N issues — <root#1 title>`。Cluster overview table 加 `root_id` 欄位。
  - **Phase 4 forest tree printout**:per-root subtree 含 status icons(`✓` PASS / `✗` FAIL / `⊘` filed-but-not-chained)+ depth + spawn source attribution;per-root PASS/FAIL summary block;filed-only-not-chained list。

### Changed (BREAKING)

- **Spawn manifest schema v1 → v2**:top-level `root_issue: int` 改為 `root_issues: [int]`,加 `traversal: "dfs"|"bfs"`,每個 spawn entry 加 `root_id: int`(必為 `root_issues` 元素之一)。
  - Helper `scripts/manifest-append.sh` bumps `EXPECTED_SCHEMA_VERSION` 1→2,接受 9th positional arg `root_id`,validates `root_id ∈ root_issues`,fail-fast on v1 manifest detection(no silent migration)。
  - 4 sub-skills(`idd-implement` / `idd-verify` / `idd-plan` / `idd-diagnose`)透過 `IDD_CHAIN_CURRENT_ROOT_ID` env var(Phase 2 chain loop export)傳第 9 個 arg。Defensive `[ -n "$ROOT_ID_FOR_MANIFEST" ]` guard 預防 unset 變數造成 silent skip。
  - **無 v1 callers in the wild**:manifest 是 per-chain-session transient state(每次 Phase 0 重建,無 cross-session 持久化 client),hard-break 安全。

### Fixed

- **`idd-all-chain/SKILL.md` `allowed-tools` frontmatter 補齊**:新增 11 個 Bash tools(`shasum / sed / tr / cut / sort / seq / grep / awk / printf / date / head` 等)for Phase 0.5 branch naming + Phase 4 forest rendering。修復 first N>1 chain invocation 撞 permission gate 的 P1。
- **Sub-skill `ROOT_ID_FOR_MANIFEST` 防禦性 guard**:`${IDD_CHAIN_CURRENT_ROOT_ID:-${NNN:-}}` + `if [ -n ]` 包裹,避免 fallback chain 同時 unset 時 silent skip(`|| true` 吞錯誤的歷史 trap)。

### Documentation

- **Modified specs**:`idd-all-chain`(3 MODIFIED + 1 ADDED Requirement)+ `idd-spawn-manifest`(3 MODIFIED)。Spec deltas in `openspec/changes/multi-root-traversal-idd-all-chain/`,將在 `/spectra-archive` 階段 merge 進 main specs。
- **Updated reference docs**:`references/spawn-manifest.md` v2 schema + multi-root example;`references/chain-flow.md` DFS/BFS algorithm + per-root halt scope + cap interaction + branch naming hash rule + PR title/body dispatch。
- **Cap docs sync**:`CLAUDE.md` skills table + Chain-Solve Mode section、`README.md` skills table、`references/usecase-routing.md` row 25 全部 reference v2.60.0+ caps。

### Testing

- **Smoke tests 7.1+7.2** 標 `[~]` first-real-use validation track per `## Checklist Conventions` IDD discipline:orchestration tests cannot mock GitHub API + git operations without significant fixture infrastructure(mirroring [#52](https://github.com/PsychQuant/issue-driven-development/issues/52) idd-verify validation pattern)。Manifest helper 4 unit tests pass(8-args→exit 2 / 9-args→exit 0+root_id written / v1-manifest→exit 1 / bad root_id→exit 2);branch naming deterministic smoke validated。

## [2.59.0]

### Added

- **`/idd-all-chain` skill — chain-solve mode** ([#44](https://github.com/PsychQuant/issue-driven-development/issues/44), `add-idd-all-chain-skill` Spectra change):root issue + auto-emergent spawned issues 自動接續解,**單一 cluster branch + 單一 review PR**。Reviewer 拿回 holistic view,使用者不必手動逐一跑 `/idd-all #M`。

  - **NEW skill `/idd-all-chain #N`**:thin shell over `/idd-all`,內部 recursive 呼叫 `/idd-all #M --in-chain`。Phase 0 建 cluster branch `idd/chain-<N>-<slug>` from default branch、Phase 2 main loop pop queue + invoke sub-`/idd-all` + read manifest delta + enqueue eligible spawns、Phase 3 開 cluster PR(title prefix `chain:`、collapsed `<details>` per issue)、Phase 4 final report STOP at verified(永不 auto-close,維持 IDD 紀律)
  - **NEW `--in-chain` flag on `/idd-all`**:single source for chain context,推導 4th mode tuple `(direct-commit, unattended)`。Sub-`/idd-all` skip Phase 0.5 PR-mode branch creation + skip Phase 5.5 PR open + sub-skill 收 `UNATTENDED MODE` directive。與 `--pr` / `--no-pr` 互斥 abort
  - **NEW spawn manifest contract**:`.claude/.idd/state/chain-spawned-issues.json` schema_version=1,4 個 sub-skill(`idd-implement` / `idd-verify` / `idd-plan` / `idd-diagnose`)在既有 sister-sweep / follow-up-finding / tangential / sister-concern step append entry。Manifest writes atomic via temp-file rename。Schema mismatch abort。Helper script `scripts/manifest-append.sh`
  - **Chain caps(hard-coded)**:`chain_max_depth = 2`、`chain_max_issues = 5`(含 root)。超過 cap 仍 file 為 follow-up issue 但不 enqueue
  - **Chain-eligible heuristic**:`same_file_as_root OR same_skill_as_root OR spawn_kind="sister-bug"`。不 eligible 仍 file 但不 chain solve
  - **Failure mode**:任一 chained verify FAIL → halt queue + preserve partial commits(無 rebase / revert)+ 印 abort report 含 4 條 recovery paths
  - **NEW reference docs**:`references/spawn-manifest.md`(schema canonical contract)、`references/chain-flow.md`(chain shell algorithm canonical contract)
  - **MODIFIED capability `idd-orchestrator-modes`**:加第 4 種 mode tuple `(direct-commit, unattended)` for chain context;既有 3 tuples 行為不變
  - Backward compat:`/idd-all #N`(不帶 `--in-chain`)行為與 v2.53.0 baseline byte-equivalent

- **`idd-issue` multi-finding source mode** ([#48](https://github.com/PsychQuant/issue-driven-development/issues/48), `add-multi-finding-source-mode-to-idd-issue` Spectra change):從 multi-finding source(transcript / docx / pasted text 等)分流 N 個 findings 到 mixed routing(部分 new issue、部分 amend 既存 #N comment / edit body / update Current Status),解決 5/9 真實 friction(5 次手敲 `gh api PATCH` 浪費 2.5 min + 失 audit trail)。

  - **Auto-trigger when ≥2 findings extracted**:Step 1 source extraction 後 detect `len(findings) >= 2` 進 mode;1 finding 時 fall through single-issue。Override flags `--multi-finding`(force in)/ `--no-multi-finding`(force out),同時 set 兩個 flag refuse;與 `--bundle-mode` 互斥 refuse(不同 mental model:bundle = explicit ordered/unordered creation,multi-finding = source-driven mixed routing)
  - **4-stage pipeline**:Stage 1 Extract paragraph-level findings 含 verbatim quote + AI summary(no rewording per IC_R007 source-preservation);Stage 2 Per-finding picker — AI compute keyword overlap score `(title × 2 + body[:300] × 1)` 從 `gh issue list --state open --search "<noun phrases>"` candidates 取 top-3,4-option AskUserQuestion `[#X(score)] [#Y(score)] [#Z(score)] [Other]`,picked existing 觸發 intent disambiguation `[comment] [edit body] [update status] [skip]`;Stage 3 Batch preview single AskUserQuestion `[Execute all] [Edit row N] [Cancel]`,`Edit row N` re-invokes Stage 2 picker for that finding only;Stage 4 Dispatch warn-continue,失敗 log to jsonl `actions[i].error` + `retry_hint` 不 abort 不 rollback,結束 print summary
  - **Audit trail dual-track**:per-action body footer `> Surfaced via /idd-issue multi-finding mode <run_id> from <source>` + structured JSONL at `.claude/.idd/issue-runs/<ISO-8601-run-id>.jsonl` **committed to git**(non-gitignored,for cross-machine continuity)。JSONL schema: `run_id` / `source` / `source_type` / `total_findings` / `actions[]` (含 `finding_id` / `finding_quote` / `action` / `issue_number` / `issue_url` / `comment_url` / `duration_ms` / `merged_from` / `merged_into` / `error` / `retry_hint` / `reason`) / `started_at` / `completed_at` / `succeeded` / `failed` / `skipped`
  - **Two-way merge**:Stage 2 picker `[Merge with another finding]` 觸發 inline sub-prompt:partner picker(4-option from remaining unprocessed findings)→ combined target picker → intent disambiguation;single combined dispatch on primary entry,partner entry `action: "merged-into"` 無 issue_url。JSONL `merged_from: [<partner_id>]` in primary,`merged_into: <primary_id>` in partner — bidirectional traceability。Three-way+ merge **refused**(已 merged 的 finding 不能再被選 partner)
  - **NEW capability `idd-issue-multi-finding-source`**(parallel to existing `idd-issue-bundle`):both extend idd-issue with non-overlapping modes orthogonal to single-issue creation。SKILL.md 新增 `## Multi-finding source mode` section 含 trigger detection / 4-stage pipeline / Stage 0 Bootstrap conditional TaskCreate(`extract_findings` / `per_finding_picker` / `batch_preview` / `dispatch_with_warn_continue` / `merge_handler`)/ examples
  - **Cross-reference updates**:`idd-comment` / `idd-edit` / `idd-update` SKILL.md 各加「When to use idd-issue multi-finding mode instead」段落,redirect batch source workflows from manually invoking N times → 一次 idd-issue invocation
  - **5 architectural decisions** D1-D5 from spectra-discuss session 2026-05-10:D1 user-route(rejected AI-route — AI surface candidates 不 decide)/ D2 hybrid audit trail(footer + commit jsonl)/ D3 AI surface top-3 candidates picker UX / D4 batch preview + warn-continue / D5 merge = combine routing target inline sub-prompt 二方。+ 2 derived D6 trigger detection auto-detect + D7 mutual exclusion gate
  - **Backward compat**:既有 `idd-issue` invocation byte-equivalent — single-text / single-finding source / `--bundle-mode ordered/unordered` / `--target group:<label>` / `--mention <login>` / `--parent <N>` / `--blocked-by <M>` 全部不變。Multi-finding mode 是 additive trigger,既有 invocation pattern 不會誤進 mode

## [2.52.0] - 2026-05-05

### Added

- **`idd-issue` ordered/unordered bundle flags** ([#21](https://github.com/PsychQuant/issue-driven-development/issues/21), `add-bundle-flags-to-idd-issue` Spectra change):IDD 第三軸正交支援上線 — milestone(分組)、group(跨 repo)、bundle(同 repo parent-child + dependency)。

  - **NEW `--parent <N>`**:child 建完後 PATCH parent #N body 加 task list entry。Idempotent via `#N` reference scan;parent 沒 task list 時 fallback 建 `## Children` anchor 段落
  - **NEW `--blocked-by <M>[,<M2>...]`**:三層 fallback chain 全部執行 — Layer 1 GraphQL `addBlockedByDependency` 嘗試(失敗 → warning + continue,不 abort)、Layer 2 child body 加 `> Blocked by #M` blockquote(無條件,markdown 永遠可讀)、Layer 3 parent task list entry 加 `(blocked by #M)` 註解(僅 `--parent` co-used 時)
  - **NEW `--bundle-mode <ordered|unordered>`**:單次 invocation 建 1 個 epic + N 個 children。`ordered` 加嚴格 `child[i] blocked by child[i-1]` 鏈、`unordered` 純 task list 無 dependency
  - **Pre-flight gates**:cross-repo refuse(parent 在不同 repo → abort + 指引 `groups` 機制)、bundle-mode 與 group-mode 互斥(refuse if both)
  - **Step 3.B** 插在 3.A(single repo)和 3.G(group)之間,reuse 3.A 作 primitive
  - **Step 0 TaskCreate** 加 `resolve_parent_link` / `apply_blocked_by` / `orchestrate_bundle_mode` 三個 entry
  - **正交保證**:Step 4.5 milestone(bundle children 仍 assign 到 milestone)、Step 4.7 sister sweep(epic parent 仍跑 sweep,sibling issues 不加進 bundle task list)、`groups` 機制(互斥但可漸進組合)

- **NEW canonical reference doc** `plugins/issue-driven-dev/references/bundle-flags.md`:flag spec、edit algorithm、fallback chain、partial failure handling、idempotency contract

- **NEW `## Ordered Bundle Pattern` section** in `idd-issue` SKILL.md(放在 Step 5 之後 / `## 來源文件規則` 之前):3-mode 對照表(parent + task list / native dependency / milestone)、3 種使用情境(單 child 加進既存 parent / 從零建完整 ordered bundle / retrofit 既存散落 issue)、設計理由(為什麼不另開 `/idd-bundle` skill)、反模式

- **NEW capability** `idd-issue-bundle` in `openspec/specs/`(由本 change archive 後生成)

### Spectra change

`add-bundle-flags-to-idd-issue` — Feature change covering 3-flag interface + reference doc + SKILL.md sections。Decision-heavy with multiple valid approaches(mega flag vs three flags;hard refuse vs degrade;separate skill vs flag),適合走 Spectra path 凍 spec contract 給未來 caller 參考。

### Backward compatibility

- 全部 flag 都是 **additive**:既有 `idd-issue` invocation(無 flag)行為**完全不變**
- Step 4.5 auto-milestone 對 bundle 透明(children + epic 都 assign milestone)
- Step 4.7 sister sweep 對 epic parent 仍跑(orthogonal concern,不污染 bundle task list)
- `groups` 機制完全保留作為 cross-repo 機制(bundle 偵測到跨 repo → refuse + 指引 groups)
- 無 flag deprecation、無 config schema 改動

## [2.51.0] - 2026-05-04

### Added

- **`idd-list` shows open PR info + cluster detection** ([PsychQuant/issue-driven-development#13](https://github.com/PsychQuant/issue-driven-development/issues/13)): `idd-list` 從「列 issue phase + next action」升級為「列 issue + 對應 open PR + cluster 結構 + PR-aware actionable next」。

  - **NEW Step 2.5**: batch fetch all open PRs once via `gh pr list --state open --limit 100 --json number,title,body,isDraft,mergeable,headRefName,createdAt,url`. 一次 query,不是 per-issue N+1(後者無法偵測 cluster)
  - **NEW Step 3.5**: client-side regex `#(\d+)\b` scan PR body 反向建 `issue→PR` index + cluster map(同 PR ref ≥ 2 issue)。Cluster leader = `min(refs)` deterministic
  - **Step 4 Format Output 擴充**:每個 issue 有 PR ref 時加 `└─ PR #N (draft|ready, MERGEABLE|CONFLICTING)` 子行;cluster leader 加 `— cluster: #X #Y #Z`;cluster member 顯示 `→ see PR #N (cluster member)`。Direct-commit issue **不加** 子行(完全 backward compatible)
  - **Footer 擴充**:第二行加 `N issues bundled in M cluster(s); P solo PR(s); Q direct-commit` 統計(無 open PR 時 footer 維持 v2.50 格式)
  - **Step 5 Suggest Next 擴充**:phase × PR state matrix(10+ rows)。`implemented + draft` → `gh pr ready N → /idd-verify --pr N`;`implemented + ready MERGEABLE` → `/idd-verify --pr N`;`verified + ready MERGEABLE` → `gh pr review N → gh pr merge N → /idd-close #N`;`verified + merged` (catch-up) → `/idd-close #N`;`CONFLICTING` → `gh pr checkout N → resolve`;cluster member → `see leader's next action`

- **Step 0 TaskCreate 清單**:加 `fetch_open_prs` + `build_issue_pr_index` 兩個 task,讓 PR fetch + index 步驟有 stage-level audit trail

### Spectra change

`add-pr-aware-idd-list` (informal — 走 IDD lifecycle 而非 Spectra,因為 idd-list output 是視覺 surface 不是 frozen API contract)。Diagnosis verdict = `Plan` (Layer P:decision-heavy with 3 valid approaches + 5+ ordered steps)。

### Sister issues filed (per IC_R011 sister concern surfacing)

- **#14** [refactor] markdown-aware PR body parser:ignore `#N` inside fenced code blocks (R1 follow-up;v2.51 accepts false positive)
- **#15** [enhancement] `cluster_leader: lowest | primary` config option (R3 follow-up;v2.51 hardcodes lowest)

### Backward compatibility

- Direct-commit issue(無 open PR ref)顯示**完全與 v2.50 一致**,no behavior change
- Footer 第二行只在有 open PR 時出現,無 PR 時維持 v2.50 格式
- Step 5 phase-only fallback 邏輯保留,作為 PR state 推不出時的 default
- Performance:`--limit 100` 對 dogfood repo 足夠;100+ open PR repo 後續若有需求加 `--pr-limit` flag(目前 out-of-scope)

## [2.50.0] - 2026-05-04

### Added

- **Layer V Vagueness Pre-check** ([PsychQuant/issue-driven-development#12](https://github.com/PsychQuant/issue-driven-development/issues/12)): NEW Step 3.4 in `idd-diagnose` between Layer 1 disqualifier and Layer 2 Spectra evaluation. Closes the routing gap where scope-small + request-vague issues (quadrant A: "menu feels off, fix it") were forced to `Simple` verdict, AI pattern-matched a wrong direction, then needed rework.

  - **Heuristic**: AI scores V1 (vague WHAT) + V4 (vague ACCEPTANCE) on Likert 6-point scale (no neutral midpoint); trigger threshold `max(V1, V4) ≥ 4` (per-axis OR semantics)
  - **Hybrid 3-option AskUserQuestion** when triggered: `clarify now` / `proceed anyway` / `escalate to Plan`. Default option score-driven: V=4 → proceed, V=5 → clarify, V=6 → escalate
  - **Choice effects**: clarify appends Q/A pairs to issue body via `gh issue edit` then re-runs Layer V; proceed continues to Layer 2/3/P with audit trail; escalate force-sets verdict = `Plan via Layer V` and skips Layer 2/3/P
  - **5-layer evaluation order**: Layer 1 → V → 2+3 → P → Simple
  - **V2 (vague HOW) and V3 (vague SCOPE) intentionally excluded**: V2 already covered by Layer P "decision-heavy"; V3 overlaps with IC_R011 sister sweep (idd-diagnose Step 3.6)

- **`.claude/rules/attribute-assessment.md` project rule** (NEW file): codifies meta-principle "**attribute scoring SHALL use Likert scale, not keyword matching**". Applies repo-wide via root `CLAUDE.md` `@import`. Scope intentionally beyond Layer V — any future attribute scoring need (confidence, priority, risk) follows the same rule. Includes V1 + V4 6-point anchors with concrete examples per Likert level.

- **MANIFESTO 6-axis bug-fix model** (was 5-axis): NEW axis 6 "Alignment quality (問題本身的清晰度)". Coverage: TDD ❌ / SDD ❌ / IDD ✅. Evidence: Layer V Vagueness Pre-check.

- **`vagueness_precheck` TaskCreate entry** in `idd-diagnose` Step 0 Bootstrap Stage Task List.

### Changed

- **`rules/sdd-integration.md`**: 4-layer evaluation order → 5-layer (Layer V inserted between Layer 1 and Layer 2). NEW "Layer V: Vagueness Pre-check" section documenting heuristic, threshold, 3-option, audit trail, unattended mode, backward compat. NEW "Retrospective dry-run" table with 5 sample closed issues (#7-#11) — all V≤3, none triggered (expected: IDD-self-improvement issues are inherently high-clarity since they originate from verify findings).

- **`idd-implement` Step 2.5 routing parser**: NEW logic strips ` via X` suffix to extract canonical tier. `Plan via Layer V` → `Plan` (routes identically to bare `Plan`). Bare verdicts unchanged (backward compat).

- **`idd-all` Phase 3 routing parser**: same suffix-stripping logic as `idd-implement`. NEW `Plan via Layer V` row in Complexity-to-action table.

- **`idd-all` unattended mode**: Layer V auto-applies `proceed anyway` + audit trail `[Layer V: V1=N V4=M, clarify-default skipped under unattended mode, defaulting to proceed]`. Same pattern as Plan tier under unattended mode (no user in current loop to review prompt).

- **`idd-diagnose` Step 3.5**: 4-layer evaluation order updated to 5-layer; Layer V handling added (escalate short-circuits Layer 2/3/P).

### Backward compatibility

- Pre-v2.50 diagnoses **NOT** retroactively re-evaluated. Existing `Simple` / `Plan` / `Spectra` / `SDD-warranted` verdicts remain valid.
- No `--ignore-vagueness` flag introduced. The 3-option `proceed anyway` choice covers the "user knows what they want, just didn't write it down" case. Adding a flag would invite habitual bypass.
- Plugin trade-off acknowledged: `.claude/rules/attribute-assessment.md` lives in this repo, not in the plugin. Other repos installing `issue-driven-dev` won't have the file. Step 3.4 has a fallback that uses built-in anchors and prints a warning. If/when the rule proves stable, promote to plugin internal or to global `~/.claude/CLAUDE.md`.

### Spectra change

`add-vagueness-layer-routing` in `openspec/changes/` (this repo). Capability `routing-vagueness-layer` documents the 9 normative requirements with scenarios and example tables.

## [2.49.0] - 2026-05-03

### Added
- **`references/ic-r011-checkpoint.md` v1.1.0 — Third-Party Skill Alignment section** ([kiki830621/ai_martech_global_scripts#530](https://github.com/kiki830621/ai_martech_global_scripts/issues/530), sub-issue E of [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) systematic plugin alignment, **last sub-issue closing the parent epic**): adds documentation guidance for applying IC_R011 checkpoint to third-party spectra-* skills.

  - `/spectra-discuss` (deliberation moment): SHALL apply manual checkpoint at discussion convergence — review log, AskUserQuestion 3-option, file via `gh issue create`, note in conclusion artifact under `### Tangential Observations (post-discuss)` heading.
  - `/spectra-propose` (deliberation moment): SHALL apply manual checkpoint at proposal drafting completion — re-read drafted artifact, AskUserQuestion 3-option, file via `gh issue create`, note in proposal under `### Tangential Observations (post-propose)` heading.
  - Eligible-skills inventory: explicitly N/A for `/spectra-apply` / `/spectra-archive` / `/spectra-ask` / `/spectra-ingest` / `/spectra-commit` / `/spectra-debug` (all mechanical execution, no deliberation moment).

### Why documentation-only (no SKILL.md modification)
spectra-* skills are published by third-party `kaochenlong/spectra-app` repo. Direct upstream SKILL.md modification would require:
- Cross-plugin coordination governance (different commit cycle)
- Upstream PR review by third-party maintainer

Documentation-side alignment delivers immediate value: agents/users reading this canonical doc when invoking `/spectra-*` know to apply the pattern manually at the equivalent lifecycle moments.

If spectra-app upstream adopts native IC_R011 checkpoint in their SKILL.md files, the new "Third-Party Skill Alignment" section becomes redundant and can be removed. Until then, the canonical doc is the single source of truth that bridges the gap.

### #523 parent epic closing
This is **sub-issue E**, the **last** of 6 sub-issues filed under #523 systematic plugin alignment. With #530 closed, the parent epic [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) is fully resolved across the IDD lifecycle:

| Sub-issue | Skill | Released | Strength |
|---|---|---|---|
| F #525 | canonical reference doc | v2.43.0 | (foundation) |
| A #526 | `/idd-implement` Step 5.7 Sister Bug Sweep | v2.44.0 | SHALL |
| B #527 | `/idd-close` Step 3.5 Closing Summary Scan | v2.45.0 | SHOULD |
| C #528 | `/idd-diagnose` Step 3.6 Sister Concern Surfacing | v2.47.0 | SHALL |
| D #529 | `/idd-issue` Step 4.7 Linked-Context Sister Sweep | v2.48.0 | SHOULD |
| **E #530** | `/spectra-discuss` + `/spectra-propose` (docs-only) | **v2.49.0** | SHALL |

Pre-existing alignment retained:
- `/idd-verify` Step 5b follow-up triage (pre-existing in plugin)
- `/idd-plan` Step 2.5 Tangential Observations Sweep ([#524](https://github.com/kiki830621/ai_martech_global_scripts/issues/524), v2.42.0)
- `/idd-close` Step 0 supersession ([#515](https://github.com/kiki830621/ai_martech_global_scripts/issues/515), v2.41.0 — gate logic, distinct from #527 IC_R011 checkpoint)

### Backward compatibility
Documentation-only addition. No SKILL.md behavioral change. spectra-* invocations continue to work exactly as before; the alignment is opt-in guidance for agents/users who want IC_R011-spirit follow-up filing during spectra deliberation moments.

### Related issues
- Parent: [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) (parent epic — fully resolved with this release)
- Canonical reference doc: [#525](https://github.com/kiki830621/ai_martech_global_scripts/issues/525) (v2.43.0, doc bumped to v1.1.0 in this release)
- Sibling sub-issues (all closed): [#526](https://github.com/kiki830621/ai_martech_global_scripts/issues/526), [#527](https://github.com/kiki830621/ai_martech_global_scripts/issues/527), [#528](https://github.com/kiki830621/ai_martech_global_scripts/issues/528), [#529](https://github.com/kiki830621/ai_martech_global_scripts/issues/529)
- IC_R011 codification: [#516](https://github.com/kiki830621/ai_martech_global_scripts/issues/516)

## [2.48.0] - 2026-05-03

### Added
- **`idd-issue` Step 4.7: Linked-Context Sister Sweep** ([kiki830621/ai_martech_global_scripts#529](https://github.com/kiki830621/ai_martech_global_scripts/issues/529), sub-issue D of [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) systematic plugin alignment): new advisory step between Step 4.5 (auto-milestone) and Step 5 (回報並停止). Scans 3 sources for sibling-concern markers:
  - Issue body draft (`also` / `additionally` / `related` / 「另外」 / 「順便」 / `BTW`)
  - Linked attachments (per IC_R007 attachments policy)
  - Recent session conversation (~20 turns before `/idd-issue` invocation)

  - If any source hits, AskUserQuestion three-option (`file as sibling issues now` / `file selected` / `skip`) per canonical [`references/ic-r011-checkpoint.md`](plugins/issue-driven-dev/references/ic-r011-checkpoint.md).
  - `file as sibling issues now`/`file selected` filing pipeline: `gh issue create` per orphan mention (parallel issues — **NOT** cross-linked into the just-created issue body), each with `confidence:confirmed` + `priority:P3` labels and source link `surfaced during /idd-issue #NEW linked-context sister sweep (Step 4.7)`.
  - PATCHes the just-created issue body via `gh issue edit` to append `### Linked-Context Siblings Filed (v2.48.0+ #529)` audit-trail line per canonical heading conventions.
  - Strength: **SHOULD (advisory, non-blocking)** per canonical eligibility criteria §6 — issue creation is light-touch (user is already in filing-active mode, double-prompt risks friction). Empty list = silent no-op default for clean single-issue invocations.
  - `AI_LOW_BAR_ISSUE_FILING=false` env var (per IC_R011 rollback hatch) silences AskUserQuestion silently with audit-trail line.

### Changed
- **Step 0 Bootstrap Task List**: added `linked_context_sister_sweep` TaskCreate entry between `create_milestone` and `report_and_stop`.

### Why
When user invokes `/idd-issue` from a session with scout history / attached document / linked source material, the session log + attachments often contain references to **sibling concerns** that are tangentially relevant but not the user's primary issue. Without checkpoint, those mentions stay in conversation; the user files one issue + walks away with N orphan mentions still un-tracked.

Sibling issues are **filed in parallel** (not as children of the just-created issue), preserving primary-concern focus. The just-created issue body simply tracks the audit trail of which siblings got filed alongside.

### Backward compatibility
- Empty surface list = silent no-op: existing single-issue invocations unchanged for clean filing without scout context.
- `AI_LOW_BAR_ISSUE_FILING=false` env var (per IC_R011 rollback hatch) skips AskUserQuestion silently.
- Existing issue creation flows without the new section: continue to work; section only appears when Step 4.7 surfaces a hit.

No flag deprecations. No breaking changes for any existing issue creation workflow.

### Related issues
- Parent: [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) (closed as parent tracker)
- Blocking dependency landed: [#525](https://github.com/kiki830621/ai_martech_global_scripts/issues/525) (canonical reference doc v2.43.0)
- Sibling shipped: [#526](https://github.com/kiki830621/ai_martech_global_scripts/issues/526) (idd-implement Step 5.7 v2.44.0), [#527](https://github.com/kiki830621/ai_martech_global_scripts/issues/527) (idd-close Step 3.5 v2.45.0), [#528](https://github.com/kiki830621/ai_martech_global_scripts/issues/528) (idd-diagnose Step 3.6 v2.47.0)
- IC_R011 codification: [#516](https://github.com/kiki830621/ai_martech_global_scripts/issues/516)

## [2.47.0] - 2026-05-03

### Added
- **`idd-diagnose` Step 3.6: Sister Concern Surfacing** ([kiki830621/ai_martech_global_scripts#528](https://github.com/kiki830621/ai_martech_global_scripts/issues/528), sub-issue C of [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) systematic plugin alignment): new mandatory step between Step 3.5 (Complexity Assessment) and Step 3.7 (Agent Routing). Surfaces sister-concern markers in the just-posted Diagnosis content + scout session log.

  - Trigger phrases: 「也有」 / 「same pattern」 / 「related」 / 「另外」 / 「sister」 / 「likewise affects」 — references to other files where the same root cause might apply, plus "this won't solve X" disclaimers in Strategy section.
  - Agent re-reads posted Diagnosis content after `complexity_assessment`, lists candidates per canonical [`references/ic-r011-checkpoint.md`](plugins/issue-driven-dev/references/ic-r011-checkpoint.md) heuristic, then AskUserQuestion three-option (`file all` / `file selected` / `skip`).
  - Files via `gh issue create` with `confidence:confirmed` + `priority:P3` + source link `surfaced during /idd-diagnose #NNN sister concern surfacing (Step 3.6)` for traceability.
  - PATCHes the Step 3 Diagnosis comment to add `### Sister Concerns Filed (mid-diagnose, v2.47.0+ #528)` audit-trail line per canonical heading conventions.
  - Strength: **SHALL** (mandatory step) per canonical eligibility criteria — diagnosis is a deliberation moment where sister concerns naturally surface during Strategy authoring. Empty surface list is a legitimate result.
  - `AI_LOW_BAR_ISSUE_FILING=false` env var (per IC_R011 rollback hatch) silences AskUserQuestion silently with audit-trail line.

### Changed
- **Step 0 Bootstrap Task List**: added `sister_concern_surfacing` TaskCreate entry between `complexity_assessment` and `confirm_and_route`.

### Why
Diagnosis Strategy section is **prime authoring territory** for sister concerns — the AI agent thinks about root cause, identifies the failing pattern, then naturally observes "this same pattern likely affects X / Y / Z elsewhere." Without mechanical checkpoint, those observations live only in conversation + Diagnosis comment text, never tracked as proper follow-up issues.

This is the **earliest** lifecycle moment in the IDD chain where sister concerns surface organically. Catching them here prevents downstream cascading manual reminders during implement / verify / close (the previously-observed `#510 → #518 → #520` cluster pattern).

### Backward compatibility
- Empty surface list = no-op: existing diagnose flow unchanged for issues with no sister concerns.
- `AI_LOW_BAR_ISSUE_FILING=false` env var (per IC_R011 rollback hatch) skips AskUserQuestion silently.
- Existing Diagnosis comments without the new section: continue to work; section only appears when Step 3.6 runs.

No flag deprecations. No breaking changes for any existing diagnose workflow.

### Related issues
- Parent: [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) (closed as parent tracker)
- Blocking dependency landed: [#525](https://github.com/kiki830621/ai_martech_global_scripts/issues/525) (canonical reference doc v2.43.0)
- Sibling shipped: [#526](https://github.com/kiki830621/ai_martech_global_scripts/issues/526) (idd-implement Step 5.7 v2.44.0), [#527](https://github.com/kiki830621/ai_martech_global_scripts/issues/527) (idd-close Step 3.5 v2.45.0)
- IC_R011 codification: [#516](https://github.com/kiki830621/ai_martech_global_scripts/issues/516)
- Reference impl pattern: [#524](https://github.com/kiki830621/ai_martech_global_scripts/issues/524) (idd-plan Step 2.5 v2.42.0)

## [2.46.0] - 2026-05-03

### Added
- **`idd-all` HITL mode** ([PsychQuant/issue-driven-development#1](https://github.com/PsychQuant/issue-driven-development/issues/1)): Phase 0.5 now resolves a `(path, interaction)` tuple from existing `pr_policy` config field + new `--pr` / `--no-pr` flags, replacing the hardcoded `--pr` enforcement.
  - Resolution precedence: `--pr` → `--no-pr` → fork detect → `pr_policy: always|never|ask`. Fork detection always overrides config to PR mode (no push to upstream).
  - **`(PR, unattended)`**: feature branch `idd/<N>-<slug>` from default branch + push + PR + sub-skill args carry `UNATTENDED MODE` directive (suppress `AskUserQuestion`/`EnterPlanMode`). v2.40.0 regression — `/loop` automation observes zero behavioral drift.
  - **`(direct-commit, attended)`**: stays on user's current checkout + no push + no PR + sub-skill args **omit** unattended hint. Native attended-by-default behavior fires: `idd-implement` Plan tier `EnterPlanMode` approval, `spectra-discuss` multi-turn pacing, `spectra-propose` Step 10 Park/Apply, `spectra-apply` Step 4 continue-confirmation. HITL scenario for solo/personal repos where PR is ceremony.
  - Mandatory resolved-tuple notice line printed before any state-mutating action: `→ Path: direct-commit (attended) — pr_policy=never`.
  - Phase 6 next-step copy is mode-aware: PR mode → `Next: review PR <url>, merge, then run /idd-close #N`; direct-commit mode → `Next: review last <N> commits, then run /idd-close #N`. **Verify is the terminal phase regardless of mode** — `idd-all` never auto-invokes `idd-close`.
  - **No silent timeout in attended mode**: documentation explicit that attended mode assumes a user is in session; `idd-all` imposes no timeout on sub-skill prompts.
- **`references/pr-flow.md`**: new `idd-all path resolution` section documenting that `idd-all` consumes `pr_policy` per the same algorithm as `idd-implement` (no behavioral divergence). Captures the "two axes from one source" architectural decision so future maintainers don't reintroduce duplicate config surfaces.

### Migration
Pure additive — no breaking change. Existing callers (`/loop`, `/idd-all #N`, `/idd-all #N --pr`, `/idd-all #N --cwd /path`) all continue to resolve to `(PR, unattended)`. Opt into HITL via `--no-pr` flag or `pr_policy: never` config.

### Spec
New capability `idd-orchestrator-modes` (`openspec/changes/idd-all-hitl-mode/specs/idd-orchestrator-modes/spec.md`) with 7 ADDED Requirements covering mode resolution, PR-path regression guarantee, direct-commit branch behavior, attended-interaction permits sub-skill questions, terminal-verify-regardless-of-mode, no-silent-timeout, and documentation contract.

## [2.45.0] - 2026-05-03

### Added
- **`idd-close` Step 3.5: Closing Summary Follow-up Keyword Scan** ([kiki830621/ai_martech_global_scripts#527](https://github.com/kiki830621/ai_martech_global_scripts/issues/527), sub-issue B of [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) systematic plugin alignment): new advisory step between Step 3 (review with user) and Step 4 (gh issue close). Scans drafted closing summary for trigger phrases (`follow-up` / `follow up` / `deferred` / `future` / `TODO` / `later` / `之後` / `未來` / `待` / `待 follow` / `順便` / `我之前觀察到` / `之後再` / `改天`).

  - Each match checked against existing `#NNN` cross-links via `gh issue view` — orphan mentions (no link or stale link to wrong-scope issue) trigger AskUserQuestion three-option (`file all` / `file selected` / `skip`) per canonical [`references/ic-r011-checkpoint.md`](plugins/issue-driven-dev/references/ic-r011-checkpoint.md).
  - `file all`/`file selected` filing pipeline: `gh issue create` with `confidence:confirmed` + `priority:P3` labels + source link `surfaced during /idd-close #NNN closing summary scan (Step 3.5)`, then **PATCHes the closing summary inline** to replace each filed mention with `(see #NEW)` cross-link.
  - `skip` keeps closing summary as-is, appends `### Closing Follow-ups Filed (v2.45.0+ #527)` audit trail with `Skipped per user choice (kept inline mentions without cross-links: ...)`.
  - Strength: **SHOULD (advisory, non-blocking)** per canonical eligibility criteria §6 — closure is mostly mechanical action with text artifact;hard-blocking on every "future" keyword would create user-friction. Empty-list and skip-with-reason are both legitimate outcomes. The value is making orphan-mention pattern visible at decision moment, not enforcing filing.
  - `AI_LOW_BAR_ISSUE_FILING=false` env var (per IC_R011 rollback hatch) silences AskUserQuestion silently with audit-trail line.

### Changed
- **Step 0.5 Bootstrap Task List**: added `closing_followup_keyword_scan` TaskCreate entry between `review_with_user` and `publish_and_close`.

### Disambiguation
A note added to Step 3.5 explicitly disambiguates this from Step 0 supersession check (#515 v2.41.0):
- **Step 0 supersession** is **gate logic** (recognize Implementation Complete > Checklist as canonical when supersession active) — operates on pre-implementation Strategy/Plan checkboxes
- **Step 3.5 closing summary scan** is the **IC_R011 checkpoint** (orphan mentions in drafted summary)

The two are orthogonal concerns. Step 0 runs at gate time;Step 3.5 runs after summary draft + before final close.

### Why
Closing summaries often contain phrases like "will follow up later" / "之後再做" / "deferred to next sprint" — but if the mention isn't linked to an actual issue, it vanishes into the closing comment never to be tracked. By scan time, the user has just typed the summary, the matched phrase is fresh in context — best moment to prompt for filing.

This step closes a gap in the IDD lifecycle: **closure** is the final discipline checkpoint where audit trail completeness matters most, since after close the issue artifact is frozen and orphan mentions become unrecoverable without manual archaeology.

### Backward compatibility
- Empty match list = no-op: closing flow unchanged for clean summaries (most common case).
- Existing closing summaries unaffected: Step 3.5 only runs on the **draft** before `gh issue close`.
- `AI_LOW_BAR_ISSUE_FILING=false` env var skips AskUserQuestion silently, only writes the skip-reason to closing summary audit trail.

No flag deprecations. No breaking changes for any existing close workflow.

### Related issues
- Parent: [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) (closed as parent tracker)
- Blocking dependency landed: [#525](https://github.com/kiki830621/ai_martech_global_scripts/issues/525) (canonical reference doc v2.43.0)
- Sibling already shipped: [#526](https://github.com/kiki830621/ai_martech_global_scripts/issues/526) (idd-implement Step 5.7 v2.44.0)
- IC_R011 codification: [#516](https://github.com/kiki830621/ai_martech_global_scripts/issues/516)
- Disambiguates from: [#515](https://github.com/kiki830621/ai_martech_global_scripts/issues/515) (idd-close Step 0 supersession v2.41.0 — gate logic, not IC_R011 checkpoint)

## [2.44.0] - 2026-05-03

### Added
- **`idd-implement` Step 5.7: Sister Bug Sweep** ([kiki830621/ai_martech_global_scripts#526](https://github.com/kiki830621/ai_martech_global_scripts/issues/526), sub-issue A of [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) systematic plugin alignment): new mandatory step between Step 5.5 (Open PR, if PR path) and chain to `/idd-verify`. Surfaces sister bugs discovered during TDD reproduction (Step 3 manual reproduction often reveals same-root-cause sibling files in adjacent paths).

  - Agent reviews session log + grep paths + reproduction trace, identifies candidates per canonical [`references/ic-r011-checkpoint.md`](plugins/issue-driven-dev/references/ic-r011-checkpoint.md) heuristic (same root cause manifesting in different file / unrelated quality issue from manual reproduction / TODO-FIXME hits / refactor opportunities adjacent to fix path), surfaces numbered list, then AskUserQuestion three-option (`file all` / `file selected` / `skip`).
  - Files via `gh issue create` with `confidence:confirmed` + `priority:P3` labels and source link `surfaced during /idd-implement #NNN reproduction (Step 5.7)` for traceability.
  - PATCHes the Step 5 Implementation Complete comment to add `### Sister Bugs Filed (mid-impl, v2.44.0+ #526)` audit-trail line per canonical heading conventions table: `Filed: #NNN, #MMM, #PPP` / `none surfaced` / `Skipped per user choice (...)` / `skipped (AI_LOW_BAR_ISSUE_FILING=false)`.
  - Strength: **SHALL** (mandatory step), but empty surface list is a legitimate result. `AI_LOW_BAR_ISSUE_FILING=false` env var (per IC_R011 rollback hatch) silences the AskUserQuestion prompt while preserving audit trail.

### Changed
- **Step 0 Bootstrap Task List**: added `sister_bug_sweep` TaskCreate entry between `open_pr_if_pr_path` and chain-to-verify.

### Why
2026-05-03 cluster `#510 → #518 → #520` proves the inconsistency: 3 separate same-pattern bugs (`gen_product_attribute_*` / `fix_wiser_poisson_tables.R` / `_build.R`) — each manual reminder was needed despite same root-cause pattern. Without mechanical checkpoint at this lifecycle moment, AI spirit-alignment drifts. Implementation is the **prime moment** for sister bugs to surface (manual reproduction is when they're most visible);30-second filing × N items vs. 30+ min reconstructing the cluster pattern weeks later (per IC_R011 cost calibration).

### Backward compatibility
- Empty observation list = no-op: existing implement flow unchanged for focused fixes with no sister observations.
- `AI_LOW_BAR_ISSUE_FILING=false` env var (per IC_R011) skips AskUserQuestion silently, only writes the skip-reason to Implementation Complete audit trail.
- Existing Implementation Complete comments without the new section: continue to work; section only appears when Step 5.7 runs.

No flag deprecations. No breaking changes for any existing implement workflow.

### Related issues
- Parent: [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) (closed 2026-05-03 as parent tracker, decomposed into 6 sub-issues)
- Blocking dependency landed: [#525](https://github.com/kiki830621/ai_martech_global_scripts/issues/525) (sub-issue F, canonical reference doc v2.43.0)
- IC_R011 codification: [#516](https://github.com/kiki830621/ai_martech_global_scripts/issues/516)
- Reference impl pattern: [#524](https://github.com/kiki830621/ai_martech_global_scripts/issues/524) (idd-plan Step 2.5 v2.42.0 — direct sibling at deliberation moment;Step 5.7 is the execution-moment counterpart)

## [2.43.0] - 2026-05-03

### Added
- **NEW canonical reference doc**: [`references/ic-r011-checkpoint.md`](plugins/issue-driven-dev/references/ic-r011-checkpoint.md) ([kiki830621/ai_martech_global_scripts#525](https://github.com/kiki830621/ai_martech_global_scripts/issues/525), sub-issue F of [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) systematic plugin alignment). Standardizes the IC_R011 ([#516](https://github.com/kiki830621/ai_martech_global_scripts/issues/516)) checkpoint pattern across all eligible IDD + Spectra skills:
  - **The 3-option AskUserQuestion structure** — exact labels (`file all` / `file selected` / `skip`), filing command template, sub-prompt structure for cherry-pick
  - **Heuristic triggers** — what counts as "concern worth surfacing" with 7 categories + trigger phrase regex
  - **Default-off exemptions** — narrow list (pure exploration / existing issue / hallucinated / CONSTRAINT / mechanical execution stages)
  - **Audit trail format** — uniform contents + per-skill heading conventions table
  - **Rollback escape hatch** — env var (`AI_LOW_BAR_ISSUE_FILING=false`) + repo CLAUDE.md flag (`# Disable IC_R011`); both layers honored additively
  - **Eligibility criteria** — SHALL (deliberation moments + manual reproduction) / SHOULD (closure + issue creation) / N/A (mechanical execution)
  - **Citation pattern** — exact Markdown for skills to back-reference the canonical doc

### Changed
- **`skills/idd-plan/SKILL.md` Step 2.5** now back-references the canonical doc: link added to `references/ic-r011-checkpoint.md`, and skill-specific sections marked as "this skill's specific application of that pattern". Step 2.5's own normative content unchanged (3-option AskUserQuestion + audit trail format already match canonical).
- **`skills/idd-close/SKILL.md` Step 0 supersession check** now disambiguates itself from IC_R011 checkpoint: a sentinel note marks supersession as "gate logic, NOT IC_R011 checkpoint", and points to [#527](https://github.com/kiki830621/ai_martech_global_scripts/issues/527) as the proper IC_R011 closing summary keyword scan tracker.

### Why
Sub-issues [#526–#530](https://github.com/kiki830621/ai_martech_global_scripts/issues/526) (sibling sub-issues of [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523)) all need the IC_R011 checkpoint pattern in their respective skills. Without a canonical reference, each implementation drifts in option labels, heuristic phrasing, audit format, and rollback semantics. This doc is the **mechanical anchor** that makes cross-skill consistency a verification artifact rather than a code-review aspiration.

Filing this as a separate sub-issue (F) before A-E (per [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) phasing rationale) means:
- A-E start by citing F → no per-skill drift
- Future skill alignments (whatever's added beyond #530's scope) follow the same pattern

### Backward compatibility
- No behavioral change to existing skills. `idd-plan` Step 2.5 + `idd-close` Step 0 supersession both keep their existing logic;only added doc back-references.
- `references/ic-r011-checkpoint.md` is a new file, no existing code references it (yet). Sub-issues #526–#530 will introduce citations as their Plan tier lands.

### Related issues
- Parent: [#523](https://github.com/kiki830621/ai_martech_global_scripts/issues/523) (closed 2026-05-03 as parent tracker, decomposed into 6 sub-issues F + A-E)
- Sibling sub-issues (open): [#526](https://github.com/kiki830621/ai_martech_global_scripts/issues/526) [#527](https://github.com/kiki830621/ai_martech_global_scripts/issues/527) [#528](https://github.com/kiki830621/ai_martech_global_scripts/issues/528) [#529](https://github.com/kiki830621/ai_martech_global_scripts/issues/529) [#530](https://github.com/kiki830621/ai_martech_global_scripts/issues/530) (all blocked on this doc)
- Source principle: [#516](https://github.com/kiki830621/ai_martech_global_scripts/issues/516) (IC_R011 codification)
- Reference impl back-link: [#524](https://github.com/kiki830621/ai_martech_global_scripts/issues/524) (idd-plan Step 2.5 v2.42.0) + [#515](https://github.com/kiki830621/ai_martech_global_scripts/issues/515) (idd-close Step 0 supersession v2.41.0)

## [2.42.0] - 2026-05-03

### Added
- **`idd-plan` Step 2.5: Tangential Observations Sweep** ([kiki830621/ai_martech_global_scripts#524](https://github.com/kiki830621/ai_martech_global_scripts/issues/524)): new mandatory step between Step 2 (Draft Plan) and Step 3 (Confirm post) that surfaces mid-plan tangential discoveries — Phase 1 Explore agents' pass-by sister bugs, Phase 2 grep-discovered drift, Phase 3 user-mentioned sub-concerns — previously falling into the gap between In-scope and Out-of-scope categorization, vanishing into conversation.
  - Agent self-reviews session log from Step 1 to current point, identifies candidates per IC_R011 (#516) default-on heuristic (verifiable behavior gap / sister bug / out-of-scope user-mentioned), surfaces numbered list, then AskUserQuestion three-option (`file all` / `file selected` / `skip`).
  - Files via `gh issue create` with `confidence:confirmed` + `priority:P3` labels and source link `surfaced during /idd-plan #NNN tangential sweep (Step 2.5)` for traceability.
  - PATCHes the Step 2 plan comment to add `### Tangential Observations (filed mid-plan, v2.42.0+ #524)` audit trail line: `filed #NNN, #MMM, #PPP` / `none surfaced` / `skipped per user choice` / `skipped (AI_LOW_BAR_ISSUE_FILING=false)`.
  - Strength: **SHALL** (mandatory step), but empty surface list is a legitimate result. `AI_LOW_BAR_ISSUE_FILING=false` env var (per IC_R011 rollback hatch) silences the AskUserQuestion prompt while preserving audit trail.

### Changed
- **`skills/idd-plan/SKILL.md` Implementation Plan template**: added `### Tangential Observations` section after `### Out-of-scope` (filled by Step 2.5).
- **Step 0 Bootstrap Task List**: added `tangential_sweep` TaskCreate entry between `draft_implementation_plan` and `enter_plan_mode_for_approval`.

### Why
The original `idd-plan` flow had Out-of-scope as the only categorization for non-implemented items, but **Out-of-scope is a categorized exclusion** (diagnosis-mentioned items deliberately deferred). Mid-plan **tangential discoveries** are different — they emerge during scouting/design without a categorization channel, so they vanish into conversation. The plan structure itself didn't have a slot for them, leading to recurring audit-trail loss observed in #524-trigger session.

This step is the plugin-side enforcement of IC_R011 (#516) "when in doubt, file the issue" applied specifically to the mid-plan deliberation window. Finer-grained than #523 broader systematic alignment, which covers Out-of-scope items + manual reproduction sister concerns + verify Step 5b + closing summary mentions but does NOT cover the mid-plan-without-categorization gap.

### Backward compatibility
- Empty observation list = no-op: existing plan flow unchanged for focused-scout cases.
- `AI_LOW_BAR_ISSUE_FILING=false` env var (per IC_R011) skips AskUserQuestion silently, only writes the skip-reason to plan body.
- Existing plan bodies without the new section: continue to work; section only appears when Step 2.5 runs.

No flag deprecations. No breaking changes for any existing plan workflow.

### Related issues
- #516 (IC_R011 Commercial Project Low-Bar Issue Filing — codifies the spirit being mechanically enforced here)
- #523 (broader plugin systematic alignment — sibling, but #524 is finer gap)
- #515 (idd-close skill design gap — sibling, different layer)

## [2.41.0] - 2026-05-03

### Fixed
- **`idd-close` Step 0 false-positive on pre-implementation Strategy/Plan checkboxes** ([kiki830621/ai_martech_global_scripts#515](https://github.com/kiki830621/ai_martech_global_scripts/issues/515)): `idd-close`'s gate scanned `Strategy` + `Implementation Plan` + `Implementation Complete > Checklist` as equal sources, but `idd-implement` Step 5 only writes back to its own `## Implementation Complete > ### Checklist` subsection — never PATCHes the pre-implementation Strategy/Plan comments. Result: complete IDD-lifecycle issues (work done, Implementation Complete fully `- [x]`) still showed 8+ stale `- [ ]` in Strategy/Plan, refusing close until user manually `gh api PATCH`ed both comments. Observed in #455 + #510 close, 2026-05-03.

### Added
- **Pre-implementation supersession check** in `idd-close` Step 0 (`skills/idd-close/SKILL.md`): when `## Implementation Complete > ### Checklist` exists and **all** its items are `- [x]`, that subsection is recognized as the canonical state of truth and `Strategy` / `Implementation Plan` `- [ ]` items are auto-superseded (skipped from gate). Logged as `(superseded by Implementation Complete > Checklist)` for audit trail.

### Why
The original Step 0 spec implicitly assumed `idd-implement` Step 5 syncs all checkbox sources, but the actual implementation only writes the canonical `## Implementation Complete > ### Checklist`. Strategy/Plan are pre-implementation **snapshots** — they record design intent at diagnose/plan time, and shouldn't function as a ship gate after the canonical implementation record exists. Strategy A from #515 diagnosis (header-based supersession) was chosen over B (sync-at-write — adds idd-implement Step 5 complexity, error-prone PATCH fan-out) and C (narrow gate — too aggressive, loses Strategy/Plan defensive coverage when Implementation Complete is missing/partial).

### Backward compatibility
- Legacy issues without `## Implementation Complete` (idd-implement never ran): unchanged, full spec table still scanned.
- Issues with `## Implementation Complete` but containing any `- [ ]`: supersession **not** triggered; falls back to full spec scan (defensive — catches both pre-impl AND post-impl unchecked items).
- Issues already manually `PATCH`ed via the workaround: continue to pass (Strategy/Plan items already `- [x]`; gate succeeds via either the supersession path or the legacy path).

No flag deprecations. No breaking changes for any existing close workflow.

### Spec table update
The `Step 0 > 掃描範圍` table in `skills/idd-close/SKILL.md` now documents the supersession rule explicitly: Strategy and Implementation Plan rows note `**Superseded** when Implementation Complete > Checklist 全 [x]`; Implementation Complete > Checklist row notes that triggering supersession requires all items to be `- [x]`.

## [2.40.0] - 2026-05-03

### Added
- **`--cwd` flag propagated to all cwd-aware sub-skills**: `idd-diagnose`, `idd-implement`, and `idd-verify` now accept `--cwd /path/to/local/clone` with the same semantics as `idd-all` v2.39.0. Each sub-skill's Step 0 parses `--cwd`, derives `$CWD` and `$GITHUB_REPO` from origin remote, and applies a substitution rule to all subsequent `git`/`gh` calls.
- **`references/cross-repo-cwd.md`**: Single source of truth for the `--cwd` convention — resolution algorithm (BSD-sed-compatible), substitution table (`git X` → `git -C "$CWD" X`, `gh issue/pr/repo X` → `gh ... -R "$GITHUB_REPO"`), failure modes, sibling-flag interaction (`--target` for read-only vs `--cwd` for git-writing skills).
- **`idd-all` Phase 1/2/3a/4 forwarding**: When `idd-all` invokes a sub-skill, it now appends `--cwd "$CWD"` (for git-writing skills) or `--target "$GITHUB_REPO"` (for read-only skills like `idd-issue`) to the args string. Without this, sub-skills would inherit Claude Code's session-level cwd and operate on the wrong repo — silently committing to repo A while user expected repo B.

### Changed
- **`idd-diagnose` argument-hint** advertises `--cwd /path/to/clone`.
- **`idd-implement` argument-hint** advertises `--cwd /path/to/clone` alongside `--pr` / `--no-pr`.
- **`idd-verify` argument-hint** advertises `--cwd /path/to/clone` alongside `--pr` / `--commits` / `--branch` / `--since`.
- **`idd-all` Phase 2 / 3a / 4 / Phase 4 follow-up creation**: explicit `--cwd "$CWD"` / `--target "$GITHUB_REPO"` propagation (was: implicit cwd inheritance via Skill tool).

### Why
v2.39.0 introduced `--cwd` only on `idd-all`, but the orchestrator's primary job is to invoke sub-skills via the Skill tool. Skill calls inherit Claude Code's session-level cwd, not anything `idd-all` resolved internally — so sub-skills would still operate on the wrong repo. This release closes that gap by extending the convention to every sub-skill that does local git ops, plus updating `idd-all` to forward the flag explicitly.

### Backward compatibility
Omitting `--cwd` reads from session `pwd` — identical to v2.39.0 behavior. No flag deprecations. Single-repo workflows (the common case) are unchanged.

## [2.39.0] - 2026-05-03

### Added
- **`idd-all --cwd /path/to/clone` flag**: Per-invocation override that decouples the orchestrator from Claude Code's session-level working directory. Previously, running `idd-all` on a repo other than the one your session started in required exiting Claude Code and re-launching with `cd <path>` first — because Skill tool calls inherit session cwd and don't follow mid-session `cd`. New `--cwd` flag breaks that friction; cross-repo orchestration (e.g. thesis work in repo A, want pipeline on dependency repo B) now works without session restart.
- **Step 0.2 "Resolve Working Tree"**: Explicit phase that derives `$CWD` from `--cwd` flag (or falls back to session `pwd`) and `$GITHUB_REPO` from `git -C $CWD remote get-url origin`. All subsequent phases reference these variables instead of relying on cwd defaults.
- **Improved abort messages**: Phase 0.2/0.3 abort guidance now includes `--cwd /path/to/clone` as an explicit alternative to `cd $path && claude`. Failure Modes table grew 3 new rows for `--cwd` validation errors.
- **Cross-repo invocation example** in Examples section: `/idd-all #43 --cwd /Users/che/Developer/macdoc/packages/ooxml-swift`.

### Changed
- All `git` calls in idd-all use `git -C "$CWD" ...` (was: implicit cwd)
- All `gh` calls in idd-all use `gh -R "$GITHUB_REPO" ...` (was: implicit cwd repo detect)
- `argument-hint` updated to advertise the new flag

### Backward compatibility
- Omitting `--cwd` reads from session `pwd` — identical to v2.38.0 behavior. No flag deprecations.

## [2.38.0] - 2026-05-02

### Added
- **`idd-diagnose` Step 3.7**: Calls `~/bin/idd-route recommend` after Complexity Assessment. Injects "Recommended Agent" section into diagnosis comment with confidence + expected metrics + per-candidate stats + reasoning. Powered by data-driven recommendation against `<repo>/.claude/.idd/routing-stats.jsonl` + global mirror at `~/.cache/idd-route/stats.jsonl`. Falls back to static heuristic on cold start.
- **`idd-verify` Step 5d**: Calls `~/bin/idd-route record` after findings post + triage. Captures (issue, agent, complexity, scope_files, scope_loc, signals, round_trips, blocking, medium, low, followups) + initial outcome=in_review. Append-only JSONL.
- **`idd-close` Step 4.5**: Calls `~/bin/idd-route update-outcome` after issue close. Appends a follow-up record with outcome=merged or outcome=abandoned (auto-detected from `gh pr view --json merged`). Original in_review record from idd-verify Step 5d stays for audit. Requires `idd-route-swift` v0.3.0 (P2 of plan); gracefully no-ops on `command not found`.
- **`references/agent-routing.md`**: Canonical contract for IDD ⇄ idd-route boundary. Lifecycle integration (diagnose recommends, verify records, close finalizes), graceful-skip semantics when binary missing, signal extraction conventions, opt-out mechanisms (kill-switch flag / per-project / per-machine config / uninstall).

### Changed
- All three new step blocks gracefully no-op via `command -v idd-route` check — IDD flow is unchanged for users who don't install the companion `idd-route` plugin.
- Marketplace migration: this is the first issue-driven-dev release shipping in `PsychQuant/issue-driven-development` (the new dedicated marketplace). Full 63-commit history preserved via `git filter-repo` from the previous home (`PsychQuant/psychquant-claude-plugins`). `git log -- plugins/issue-driven-dev/` shows complete evolution since v1.0.0.

## [2.37.0] - 2026-05-02
### NEW: External-agent / PR mode for `idd-verify` + use-case routing reference

Closes a structural gap: `idd-verify` previously assumed Claude was always the implementer (operating on `git diff` / `HEAD~1`). When implement is delegated to another agent (Codex via `codex exec`, Copilot Workspace, remote claw on PsychQuantClaw), the change set lives in a PR or remote branch — current verify couldn't reach it.

#### `idd-verify` new input source flags

| Flag | Mode | Diff source |
|------|------|------------|
| `--pr <N>` | PR mode | `gh pr diff <N>` (with `gh pr checkout` so reviewer agents see file context); auto-restore original branch after verify |
| `--commits <N>` | Local mode | `HEAD~N..HEAD` |
| `--since <ref>` | Local mode | `<ref>..HEAD` |
| `--branch <name>` | Branch mode | `git diff origin/<default>...<name>` |
| (no flag) | **Auto-detect** | Count `Refs #N` commits since `origin/<default>` → if N>0 use HEAD~N; else `gh pr list --search "#N in:body" --state open` → AskUserQuestion to pick |

Auto-detect catches the common "I cloned this repo, Codex committed 3 things, I forgot `--commits 3`" scenario without silently switching modes.

#### Issue ↔ PR correspondence gate (PR mode iron rule)

`--pr <N>` runs a hard gate before invoking the 6-AI ensemble:

- `gh pr view --json body` → grep `Refs #N` patterns into **discovered set**
- PR body has zero `Refs #N` → **ABORT** with "violates IDD discipline; add `Refs #N` and retry"
- User passed `#98` but PR doesn't ref #98 → **ABORT** with "correspondence broken"
- PR refs `{#98, #105}` but user only passed `#98` → **AskUserQuestion** to confirm scope

A PR without any issue ref is an untrackable change. IDD's audit value evaporates if the PR-issue link doesn't exist.

#### PR-as-master cross-post

PR mode flips master comment location from issue → PR (external agent owners work in PR view; never see issue comments). Each ref'd issue receives a 1-line pointer comment back:

```markdown
## Verify (via PR #123)
**Result**: PASS — no blocking findings
**Full report**: https://github.com/owner/repo/pull/123#issuecomment-NNN

This issue's findings: see "#98" section in the linked report.
```

Capture-master-URL-then-write-pointer SOP enforced (preventing the recurring bug class where pointer URLs accidentally referenced earlier diagnosis / implementation comments instead of the actual verify report).

#### NEW reference: `references/external-agent-delegation.md`

Single source of truth for IDD ⇄ external agent contract. Covers:

- 4-phase delegation impact matrix (diagnose / implement / verify / close)
- Hands-off principle (no babysitting external agents; strict verify + opt-in fix takeover)
- Three input modes + auto-detect resolution algorithm
- Issue↔PR correspondence gate
- PR-as-master cross-post + working tree handling
- Out-of-scope items deferred to v2 (`--takeover`, `idd-handoff`, force-push detection)

#### NEW reference: `references/usecase-routing.md`

Discoverability gap fix: 24-row table mapping common scenarios → exact skill chain + flags + contract doc. Covers single-issue, batch, cluster-PR, external-agent (PR/commits/branch/auto), Plan tier, Spectra-warranted, bundle close, Spectra-bridge, multi-repo monorepo. Plus a top-of-doc decision tree ("你正要做什麼？") for users who don't know which entry point to start from.

Linked from CLAUDE.md (Claude-facing) and README.md (human-facing) so both audiences find it.

#### Touched files

- `skills/idd-verify/SKILL.md` — argument-hint, description, allowed-tools, Cluster-PR mode section, External-agent / PR mode section (new), 參數 section, Step 0 TaskCreate list (+ resolve_input_source / gate_pr_correspondence / post_master_and_pointers / restore_working_tree), Step 0.5 (new), Step 0.7 (new), Step 1 multi-source, Step 4 master-pointer rules per mode, report format examples
- `references/external-agent-delegation.md` — new
- `references/usecase-routing.md` — new
- `CLAUDE.md` — Use-Case Routing section (new) before Multi-issue Invocation
- `README.md` — Use-Case Routing + External-Agent Verify sections (new) before Multi-issue Invocation

#### Backward compatibility

Single-issue invocation `idd-verify #42` without flags still works exactly as v2.36 in the common case (no Refs commits, no open PRs → falls back to `HEAD~1`). Auto-detect only activates AskUserQuestion when ambiguous; never silently switches modes. Cluster-PR mode (`#34 #36 #38`) unchanged. No flag deprecations.

## [2.35.0] - 2026-04-30
### NEW: `scripts/process-attachments.sh` + `rules/process-attachments.md` — attachment 上下游處理協定

Closes a recurring gap: `gh issue view --json` 抓不到 issue body 含的 user-attachments docx/pdf 內容,IDD skills 過去全程沒處理 → diagnosis 漏關鍵 source-of-truth(歷史案例:kiki830621/collaboration_liu-thesis-analysis#21 摘要 docx 結尾段落「mismatch / SP 作為機制 / construct mapping」三條 narrative bridge 因 idd-diagnose 沒讀附件被遺漏,後續 spectra-propose 重建 design/spec/tasks 全部要回頭補)。

**設計選擇**:把機械工作(detection / curl / sha256 / manifest write / diff check / disk verify)放進 `scripts/process-attachments.sh` helper,**不**依賴 SKILL.md 文檔 link 讓 Claude follow — shell call 一定執行,文檔 link Claude 不一定 follow。SKILL.md 只 call `bash $CLAUDE_PLUGIN_ROOT/scripts/process-attachments.sh {download|check|verify} <NUMBER>`,parse 部分(docx → text)由 Claude 用 MCP tool(che-word-mcp / che-pdf-mcp / Read)處理,因為 parse 本來就需要 LLM 介入。

### Helper script: 3 個 commands

| Command | 用途 | 主要 caller | Exit code 0 / 1 |
|---------|------|-------------|-----------------|
| `download <N>` | 偵測 issue body/comments 的 attachment URL,curl 下載到 `.claude/.idd/attachments/issue-N/`,寫 `_manifest.json` | idd-diagnose Step 1.5 / idd-issue | 0=完成或無 attachment;1=部分下載失敗(error 條目寫進 manifest) |
| `check <N>` | 確認 manifest 涵蓋當下 issue attachment list;偵測 diagnose 後新增 | idd-implement Step 1.2 / idd-verify Step 1.5 / idd-report | 0=up-to-date;1=manifest missing 或有新增(警告但不 auto-repair) |
| `verify <N>` | 確認 manifest 列出的檔案在 disk 上還在 | idd-close Step 1.4 | 0=all present;1=部分被搬走/刪掉(警告但不 abort close) |

Repo 自動從 walk-up config 解析(支援新 `.claude/.idd/local.json` / 舊 `.claude/issue-driven-dev.local.json` / 更舊 `.claude/issue-driven-dev.local.md` YAML frontmatter);可用 `--repo owner/repo` 顯式 override。`IDD_CALLER` 環境變數記錄到 manifest `fetched_by` 欄位作 audit。

### Changed

<!-- (formerly: 上下游責任分工) -->

- **上游下載(`idd-issue`, `idd-diagnose`)** — call `download` 機械抓取 + manifest;Claude 後續用 MCP-first parser 讀內容(`.docx` → che-word-mcp、`.pdf` → che-pdf-mcp、圖片 → Read tool;fallback pandoc / pdftotext)
- **下游檢查(`idd-implement`, `idd-verify`, `idd-close`, `idd-report`)** — call `check` 或 `verify`,缺漏輸出警告引導使用者重跑 idd-diagnose,**不 auto-fetch**(避免 mask 上游 skill bug)
- **不適用** — idd-list / idd-config(不分析 issue 內容)

### Manifest schema(`_manifest.json`)

```json
{
  "issue": 21,
  "fetched_at": "2026-04-30T03:13:02Z",
  "fetched_by": "idd-diagnose",
  "files": [
    {"filename": "1.docx", "url": "https://...", "sha256": "2ae0...", "size_bytes": 16363}
  ]
}
```

下載失敗的條目改為 `{filename, url, error: "download_failed"}`。

### Namespace 重組:`.claude/.idd/`

統一所有 idd 工作流檔案到 `.claude/.idd/`:

```
.claude/.idd/
  ├── local.md         # was .claude/issue-driven-dev.local.md
  ├── local.json       # was .claude/issue-driven-dev.local.json
  ├── state/
  │   └── bridge.json  # was .claude/state/idd-bridge.json
  └── attachments/
      └── issue-NNN/   # 新功能
```

理由:idd config + state + attachments 屬於 issue 工作流,不該散在 `.claude/` root 跟 `.claude/state/` 兩處;統一到 `.claude/.idd/` 子目錄讓 namespace 收斂,協作者一看就知道「這些是 IDD 的東西」。

### Backward compat

Walk-up search 同時找新舊路徑,**新路徑優先**;偵測到 legacy(`.claude/issue-driven-dev.local.json` / `.claude/state/idd-bridge.json`)印一行 migration hint 但 skill 仍正常運作。新 install 一律寫新路徑(config-protocol.md `When skills should write back to config` 段落更新)。

Migration 命令:

```bash
cd <repo-root>
mkdir -p .claude/.idd .claude/.idd/state
[ -f .claude/issue-driven-dev.local.json ] && mv .claude/issue-driven-dev.local.json .claude/.idd/local.json
[ -f .claude/issue-driven-dev.local.md ] && mv .claude/issue-driven-dev.local.md .claude/.idd/local.md
[ -f .claude/state/idd-bridge.json ] && mv .claude/state/idd-bridge.json .claude/.idd/state/bridge.json
```

### Changed
- **NEW** `plugins/issue-driven-dev/scripts/process-attachments.sh`(150 行 bash + python3 inline,3 個 commands;支援 walk-up config 含 .md frontmatter fallback)
- **NEW** `plugins/issue-driven-dev/rules/process-attachments.md`(薄薄的:scope / storage / manifest schema doc / parser strategy / reference convention / .gitignore guidance / 6 條 iron rules;機械邏輯不重複,引用 helper script)
- `skills/idd-diagnose/SKILL.md` — Bootstrap Task List 加 `download_attachments`;Step 1.5 改為 `bash $CLAUDE_PLUGIN_ROOT/scripts/process-attachments.sh download $NUMBER` + Claude 後續 parse
- `skills/idd-implement/SKILL.md` — Bootstrap Task List 加 `check_attachments`;Step 1.2 改為 `bash ... check $NUMBER`,exit 1 警告不 abort
- `skills/idd-verify/SKILL.md` — Bootstrap Task List 加 `check_attachments`;Step 1.5 改為 `bash ... check $NUMBER`,把 attachment path 塞進 reviewer agent prompt 作 source-of-truth
- `skills/idd-close/SKILL.md` — Bootstrap Task List 加 `check_attachments`;Step 1.4 改為 `bash ... verify $NUMBER`,disk integrity check
- `references/config-protocol.md` — Walk-up algorithm 雙路徑;first-run write 寫新路徑;新增 Migration command
- `rules/spectra-bridge.md` — bookmark path 全面換新;Hard rule #6 加 backward compat 條款
- `CLAUDE.md` — 新增「Attachments」「Namespace Migration」段

### Iron rules added

- 下載 = mandatory for upstream(idd-diagnose 偵測到 attachment URL 必須下載,不可跳過)
- Reference by path, never by URL(comment / report 一律用 repo 相對 path)
- Failure must be visible(下載 / parse 失敗一律輸出警告,禁止靜默)
- Downstream never auto-repairs upstream(下游發現 manifest 缺漏 → 警告 + 引導,不偷偷補抓)
- Storage location is fixed(`.claude/.idd/attachments/issue-{NNN}/`,skill 不允許各自選位置)
- Script is source of truth(機械工作由 helper script 處理,SKILL.md 不得 inline 重新實作)

### Out of scope (留下次)

- `idd-issue` 處理「下載別人 issue 的 attachment」(目前只處理「上傳本地素材」,反方向)
- `idd-report` / `idd-all` 的 attachment check
- `idd-config` 的 auto-migrate 命令(目前只在 walk-up 印 hint,沒主動搬)
- `.gitignore` template 自動生成

## [2.33.0] - 2026-04-28
### NEW: `MANIFESTO.md` — methodology thesis

Formalizes the IDD methodology argument as a standalone document, separating "what the plugin does" (README) from "why this is a methodology not a workflow tool" (MANIFESTO).

### Changed

<!-- (formerly: Thesis) -->

> **TDD writes tests. SDD writes specs. IDD solves bugs.**
> 前兩個是手段，IDD 是目的。

### Document structure

- **三 methodology 各自回答的問題** — TDD/SDD/IDD 對應 verification unit；只有 IDD 給出 DONE definition
- **5-axis 解 bug 能力拆解** — diagnosis quality / fix completeness / verification independence / regression prevention / audit traceability。TDD 覆蓋 1.5/5，SDD 覆蓋 0/5，IDD 覆蓋 5/5
- **Verification × Closure 兩個正交軸** — TDD/SDD 在 verification axis 高，但在 closure axis 是 0；IDD 兩軸都正
- **Falsifiability strict superset** — formal proof: IDD ⊋ TDD ∪ SDD via Step 3 RED→GREEN inheritance + spectra-apply conformance inheritance + Step 1.6 semantic gate
- **TDD/SDD ⊂ IDD 的包含關係** — TDD/SDD 是 IDD 的 special case，不是並列方法論
- **Case study: che-word-mcp #56 cluster** — empirical proof. 30 findings via 6-AI verify, 5 sub-stack rounds, v3.13.0-v3.13.5 共 6 個 patch release, zero zombie issues. 對照假想 TDD-only 路徑會 leak 29/30 findings 成為使用者後續半年才陸續報的獨立 bug。
- **5 個 Skill = 5 個 Checkpoint** — 人決定，AI 執行
- **這個 plugin 不是什麼** — disclaimer (不是 issue tracker、不是 GitHub workflow automation、不是 ceremony for ceremony 的 process)
- **一句話總結** — 「TDD 跟 SDD 都驗證『對』，只有 IDD 驗證『完』」

### Changed
- **NEW** `plugins/issue-driven-dev/MANIFESTO.md` (~1100 字)
- **README.md** — opening 加 thesis blockquote + link 到 MANIFESTO.md
- **CLAUDE.md** — 「設計哲學」段加 link 到 MANIFESTO.md，標明本段是濃縮版

### Changed
No code changes. New artifact, opt-in reading. Plugin behavior identical to v2.32.0.

### Why now

`che-word-mcp` 是第一個用 IDD 從 v3.0 一路打到 v3.15 的大專案，#56 cluster 是 IDD 解 bug 能力的 empirical demo。把抽象論述跟具體 case study 一起寫進 MANIFESTO，讓 IDD 從「個人 plugin 的 README 描述」升級為「可被引用的 methodology 論述」。

## [2.32.0] - 2026-04-28
### NEW two protocols closing real-world workflow gaps

Two recurring failure modes observed in real IDD usage now have explicit, mandatory protocols.

#### Feature 1: `rules/tagging-collaborators.md` — collaborator-list-driven `@`-mention

Any IDD skill that posts `@xxx` to GitHub must follow a 5-step protocol:

1. **Detect intent** — `--mention <login>` flag or natural-language ("tag X" / "ping X" / "通知 X")
2. **Fetch real list** — `gh api repos/$REPO/collaborators` (+ org members for org repos); training-data / chat-history / git-log handles are forbidden
3. **Resolve** — fuzzy match against `login` + `name` field; unique match → use, otherwise fallback
4. **AskUserQuestion fallback** — 0 or 2+ matches → menu populated from the real collaborator list, not guessed
5. **Verify pre-post** — grep `@\w+` from body, every token must be in the verified set, otherwise abort

Skills with explicit `--mention <login>[,<login>...]` flag: `idd-issue`, `idd-comment`. Other skills (`idd-diagnose`, `idd-implement`, `idd-verify`, `idd-close`) reference the rule from their Step 0 task list — the protocol applies whenever prose contains `@xxx` regardless of how it got there.

Why now: in PsychQuant/contact-book#96 the AI happened to resolve "Hardy" → `@Hardy1Yang` correctly via `gh api`, but only because of careful prompting — without the protocol formalized, the next call could pick a hallucinated handle, ping the wrong person, and the notification can't be undone. GitHub mentions are an irreversible side effect; the rule is mandatory not advisory.

#### Feature 2: `rules/spectra-bridge.md` — preserve and resume spectra context across IDD detours

When `spectra-discuss` is interrupted mid-flow to invoke an IDD skill (e.g. "let me capture this finding to the issue"), the user previously had to re-explain the topic and assumptions on return. New bridge protocol:

- **Step 0.7 Detect** in IDD skills: trigger `SPECTRA_BRIDGE_ACTIVE=1` if any signal fires — `--resume-spectra="<topic>"` flag, `--source` contains `spectra-discuss`, `spectra list --json` shows in-flight changes, or `.claude/state/idd-bridge.json` already exists
- **Step N-1 Bookmark**: write `.claude/state/idd-bridge.json` with `spectra_topic` (verbatim), `issue_number`, `idd_action`, `idd_action_url`, `open_questions[]`, `next_step_hint`
- **Step N Resume Prompt**: emit a clearly-delimited `↩ Resume spectra-discuss` block with a copy-pasteable `/spectra-discuss <topic>...` prompt the user can paste back

`idd-comment` is the first skill to implement the bridge end-to-end (Step 0.7 detect, Step 7 bookmark + resume prompt). `idd-issue` and `idd-edit` will gain it in subsequent versions; the rule defines the contract for all skills.

Hard rules: never auto-invoke `/spectra-discuss` (user controls pacing); never paraphrase `spectra_topic` (user's wording carries assumptions); resume prompt is the actual recovery — bookmark file is convenience.

### Changed
- **NEW `rules/tagging-collaborators.md`** — 5-step protocol with examples, hard rules, implementation contract for skill authors
- **NEW `rules/spectra-bridge.md`** — detection signals, bookmark schema, resume prompt format, future-compat with spectra-side complement
- **`skills/idd-comment/SKILL.md`** — Step 0 task list expanded (added `detect_spectra_context`, `resolve_mentions`, `verify_mentions`, `spectra_bridge_resume`); new Step 0.7 (Detect Spectra Context), Step 2.5 (Resolve Mentions), Step 3.5 (Verify mentions), Step 7 (Spectra Bridge Resume Prompt); two new flags `--mention <login>[,<login>...]` and `--resume-spectra="<topic>"`; two new examples (`Note with mention`, `Spectra-bridge resume`); two new 鐵律 entries
- **`skills/idd-issue/SKILL.md`** — Step 0 task list adds `resolve_mentions`; Step 2 gathers `Stakeholders` (point 5); new Step 2.6 (Resolve Mentions); rule reference in 鐵律
- **`skills/idd-diagnose/SKILL.md`** — Step 0 footnote: tagging in diagnosis comment must follow `rules/tagging-collaborators.md`
- **`skills/idd-implement/SKILL.md`** — same footnote for Implementation Plan / Complete comments
- **`skills/idd-verify/SKILL.md`** — same footnote for Verify findings comments
- **`skills/idd-close/SKILL.md`** — same footnote for Closing Summary comments
- **`CLAUDE.md`** — new top-level sections "Tagging Collaborators (v2.32.0+)" and "Spectra ↔ IDD Bridge (v2.32.0+)"
- **No breaking changes**. Existing skills work as before; the new flags are opt-in. Skills without `--mention` flag still scan body for `@xxx` tokens and route through the protocol — but only when tokens are present, so empty-mention flows are unaffected.

### Why now

Two failure modes observed in PsychQuant/contact-book#96 (the ContactBook cloud-data-layer architecture decision):

1. The AI was asked to "tag Hardy" — happened to resolve correctly only because the human had reflexes to verify; the protocol formalizes what was previously ad-hoc luck.
2. The conversation pivoted: spectra-discuss → idd-comment (to capture findings + tag Hardy) → user wanted to resume spectra-discuss but the session state was lost. The bridge fixes this for the next person running the same flow.

Both gaps are skill-level (every IDD skill that posts to GitHub needs them), so they live as rules and are referenced from each skill's Step 0 — same pattern as `sdd-integration.md` for the spectra escalation protocol.

## [2.31.0] - 2026-04-27
### NEW `idd-config` skill — independent entry for config lifecycle

Filling a long-standing gap where `.claude/issue-driven-dev.local.json` setup, inspection, and predicate debugging were only available as side effects of `idd-issue` Step 0.5.

### Changed
- **NEW `skills/idd-config/SKILL.md`** with four subcommands:
  - `show` (default, no args) — prints resolved target + cwd-aware predicate trace from current `.claude/issue-driven-dev.local.json`. Walks up filesystem to find config (eslint/tsconfig pattern). Reports candidates / groups / `ask_each_time` if present.
  - `init` — interactive first-time setup. Equivalent to `idd-issue` Step 0.5.E fork-aware detection, but as a standalone command so users can configure before creating any issue. Detects fork via `gh repo view --json isFork,parent`; for forks, presents three-option AskUserQuestion (Upstream / Own fork / Both). Writes `github_repo` + optional `tracking_upstream`; "Both" mode writes an ad-hoc `groups[]` with primary + tracking entries.
  - `validate` — JSON schema check + `gh repo view` existence verification + predicate-key sanity (warns on unknown `when.*` keys). Validates groups (exactly one primary), `github_repo` regex, etc.
  - `which` — dry-run resolution at current cwd. Shows step-by-step trace of Phase 0.5 (path-class predicates) and optionally Phase 2.5 (with `--title <T>` / `--label <L>` to evaluate content predicates). Helps debug "why did `idd-issue` route to repo X instead of Y?"

- **No breaking changes**. `idd-issue` Step 0.5.E fork-detection is retained for users who prefer creating their first issue immediately. A future v3.0 may delegate to `idd-config init`, but v2.31.0 keeps both entry points functional.

### Why now

The IDD plugin's monorepo + multi-repo support has grown sophisticated since v2.25.0 (six-mechanism resolution, candidates with predicates, groups with cross-link tracking), but config management remained tied to `idd-issue`. Real-world use cases:

- Setting up a new project where you want to verify config before filing the first issue
- Debugging "this issue went to the wrong repo" by replaying the resolution at cwd
- Validating a hand-edited config file
- Inspecting which candidate matches at the current cwd

These all required either side-effect-creating `idd-issue` runs or manual JSON editing. `idd-config` is the missing read/inspect/init layer.

## [2.30.0] - 2026-04-26
### Data preservation hard rule in `idd-issue` + extra-requirements channel in `idd-implement`

Two long-standing gaps surfaced during real-world IDD use on the gukai spondylodiscitis project (`kiki830621/collaboration_gukai#4` and `#5`). Both were fixed as additive changes — existing flows are untouched.

### Changed
- **`idd-issue` — 資料保留鐵律 (HARD RULE)**

  - Step 1 renamed `讀取來源（如果是 .docx）` → `讀取來源並保留所有原始資料` with explicit hardline: "all source attachments uploaded to attachments release by default, without asking; only fall back to manual when MCP extraction is technically impossible".
  - New **Source Type Adapter** table covers `.docx` / `.pdf` / Telegram / Apple Mail / Apple Notes / pasted text / mixed.
  - New **Telegram source 專屬流程**: when chat_id / Telegram URL is referenced, enumerate all attachments via MCP `get_chat_history`, attempt download (or fallback to a specific manual-save prompt listing timestamp + sender + caption + suggested filename — never silently skip).
  - Step 4 renamed `附加圖片（如果有）` → `附加所有原始素材（鐵律：預設全保留）` with mandatory **violation checklist** at the end.
  - **Closes a recurring gap**: SNQ issue (`#5`) PDF + 2 timeline images were originally dropped because skill default was "ask first" — should have been "preserve first".

- **`idd-implement` — `--with-skill` + `--extra` flags**

  - `argument-hint` extended: `[--with-skill <skill>] [--extra '<requirement>']` (e.g., `'#42 --with-skill perspective-writer --extra ''500-800 chars'''`).
  - New **Step 1.5: Resolve Extra Requirements** merges three sources: explicit `--with-skill` flag, `--extra "<text>"` free-text constraint, and auto-detected `透過 X` / `via X` patterns from diagnosis Strategy.
  - Step 2 Implementation Plan template gains optional `### Extra Requirements` section listing the resolved with-skill + extra-text.
  - Step 3 GREEN phase: when `with_skill` set, calls `Skill(skill=...)` instead of direct Edit/Write; sub-skill completes the file write, then idd-implement resumes commit + checklist update.
  - Spectra-warranted complexity (SDD path) ignores `--with-skill` — `spectra-apply` already has sub-skill orchestration; no double-layering.
  - **First-class formalization** of the idd-implement × perspective-writer integration pattern that emerged in `#4` — previously hacked via free-form Implementation Plan bullet, now skill-supported.

### Why these changes

| Gap before 2.30.0 | Failure mode | Fix |
|-------------------|--------------|-----|
| Skill default = "ask before attaching" | Easy to skip when AI plays safe — preservation duty silently shifted to user | Default flipped to "preserve all" with explicit violation checklist |
| No documented way to inject "use skill X for execution" | Each prose deliverable hacks Implementation Plan bullets to mention X-skill — no checklist-level verification that X actually ran | First-class flag + Step 1.5 resolution + Step 5 sync verifies sub-skill invocation |

### Backwards compatibility

- All changes additive. Existing flows without Telegram sources / without `--with-skill` flag behave identically to 2.29.0.
- Configs not touched. `pr_policy`, `candidates`, `groups` semantics unchanged.

---

## [2.29.0] - 2026-04-26
### Two-tier checklist gate in `idd-close`

The structural gate (v2.17.0) catches **honest forgetting** — you can't close an issue with unticked `- [ ]` items. But it can't catch **motivated cheating** — ticking `- [x]` without doing the work. v2.29.0 adds a semantic gate to address the second failure mode.

### Changed
- **`idd-close` Step 1.6 — Semantic Checklist Gate** — for each `- [x]` bullet that passed the structural gate, classify against three keyword patterns and verify the underlying artifact exists:

  | Pattern | Check |
  |---------|-------|
  | Contains test/regression/coverage keywords | `git log --grep="#${N}" -- '**/*test*' ...` must return ≥1 commit |
  | References `openspec/changes/<name>/{proposal,design,tasks,spec}.md` | File must exist |
  | Contains backtick-wrapped file path with extension | Path must appear in `git log --grep="#${N}" --name-only` |
  | No recognized pattern | Skip (counted as "unchecked") |

- **Warn-only behavior** — semantic gate doesn't hard-refuse like the structural gate. Keyword extraction has false positives (e.g. test commit landed in earlier PR), so warnings are presented with AskUserQuestion three-way choice: proceed / investigate / edit checklist.

- **`idd-close` Step 0.5 task list** — added `semantic_gate_check` entry.

- **`idd-close` 鐵律 section** — added "打勾沒做要 warn" rule alongside "沒打勾就不關".

- **`CLAUDE.md` Two-Tier Gate section** — new section comparing structural vs semantic gate, and explicit falsifiability claim that IDD is now strict superset of TDD ∪ SDD on the falsifiability surface (outcome verification inherited from inner methodologies + IDD-only audit-level semantic check).

### Why warn-only and not hard-refuse

The structural gate can hard-refuse because false positives are impossible — either a `- [ ]` exists or it doesn't. The semantic gate works on heuristics: a test commit might legitimately live in a prior PR not referencing #NNN, an external file might be modified by tooling, etc. A hard-refuse on heuristic check would block legitimate closes. The warn + AskUserQuestion approach surfaces the suspicious signal, makes the user explicitly acknowledge it, and lets them either proceed (confirming the heuristic was wrong) or investigate (treating the heuristic as right).

### Changed
No breaking changes. Issues that previously closed cleanly under v2.28.0 still close cleanly under v2.29.0 — the semantic gate adds a warning step but doesn't refuse anything. Issues with semantic mismatches now surface them at close time instead of staying hidden.

## [2.28.0] - 2026-04-26
### `idd-all` SDD path is now unattended

`idd-all` is a fire-and-forget orchestrator — it assumes nobody is watching. Previously the SDD path called `spectra-discuss` and `spectra-apply` directly, with two problems:

1. The middle step `spectra-propose` was missing from the chain.
2. Each spectra skill's built-in `AskUserQuestion` checkpoints would stall the pipeline — `spectra-discuss` paces conversation one question at a time; `spectra-propose` Step 10 asks "Park or Apply?" defaulting to Park; `spectra-apply` Step 4 asks for continue-confirmation.

This release makes the SDD path a true unattended chain.

### Changed
- **`idd-all` Phase 3b** — rewrote as four sub-steps: capture issue context, then call `spectra-discuss` / `spectra-propose` / `spectra-apply` in sequence. Each call passes a long `args` string with explicit instructions to suppress `AskUserQuestion` checkpoints and produce a structured marker line (`Conclusion: ...` / `Change: ...`) that the next step parses.
- **`spectra-propose` chaining** — `idd-all` calls `spectra-apply` itself rather than letting `spectra-propose` chain. This respects the architectural `NEVER invoke /spectra-apply` guardrail in spectra-propose (L267) while still achieving end-to-end automation.
- **New core principle: "Unattended assumption"** — added to idd-all's core principles. Sub-skills' attended-by-default behavior is correct for solo use; idd-all is the one promising "unattended", so it's idd-all's responsibility to override via args, not by modifying sub-skill plugins.
- **Failure modes table** — added entries for spectra-discuss / propose / apply specific failure modes (missing marker line, unrecoverable validation, unfinished tasks).
- **Complexity table footnote** — clarifies that users wanting attended SDD discussion should run `/spectra-discuss` etc. manually, not `idd-all`.
- **CLAUDE.md workflow diagram** — annotated to show idd-all's SDD path is unattended chain; manual SDD path remains attended.

### Changed
No breaking changes for users running `idd-all` from scratch — the SDD path now finishes more reliably (no longer stalls on `Park or Apply` prompt). If you were relying on the prior "abort on user input needed" escape hatch, you now need to run the SDD skills manually instead of `idd-all`. The trade-off matches the orchestrator's stated promise: pick `idd-all` for fire-and-forget, pick manual `/spectra-*` for attended alignment.

## [2.27.0] - 2026-04-26
### PR vs Direct-commit path routing

`idd-implement` now explicitly resolves between two execution paths instead of implicitly following whatever branch the user happens to be on:

- **PR path** — feature branch `idd/<N>-<slug>` + push + `gh pr create`
- **Direct-commit path** — current branch, no push, no PR

Resolution priority (highest first):

1. `--pr` / `--no-pr` flag (per-invocation)
2. Fork detection (`gh repo view --json isFork` true → forced PR path)
3. `pr_policy` config field (`always` / `never` / `ask`, default `ask`)

### Changed
- **`idd-implement`** — added Phase 0.5 PR Decision step; added Phase 5.5 PR creation (idempotent — skips if PR for branch already open). New `--pr` / `--no-pr` flags. argument-hint updated.
- **`idd-close`** — added Step 1.5 PR Gate Check. Refuses close when an open PR references the issue, instructing the user to merge first. Mirrors the "no `--force`" philosophy of the checklist gate.
- **`idd-all`** — explicitly enforces `--pr` when calling `idd-implement` (orchestrator path always = PR path, overriding `pr_policy`). Phase 3a doc clarifies this. Phase 5.5 idempotency means orchestrator's Phase 5 PR creation no longer collides with idd-implement's.
- **Config schema** — new optional `pr_policy` field in `.claude/issue-driven-dev.local.json`. Backward compatible (absent = `ask`).
- **`references/pr-flow.md`** — new canonical contract document. Branch naming, PR body template, decision matrix, all in one place. Three SKILLs link here instead of duplicating.
- **`references/config-protocol.md`** — added `pr_policy` documentation to schema and field reference.
- **`CLAUDE.md`** — new "PR vs Direct-commit Path" section describing the routing.

### Changed
No breaking changes. Existing configs without `pr_policy` default to `ask` (prompts on first `idd-implement`). Existing `idd-all` users see no behavior change — it always was PR-only; this release just makes that contract explicit and consistent with the new flag system.

If you want to opt out of the prompt on a solo / personal repo:

```json
{
  "github_repo": "owner/repo",
  "pr_policy": "never"
}
```

If you want to enforce PR for a team repo:

```json
{
  "github_repo": "owner/repo",
  "pr_policy": "always"
}
```

## [2.26.0] - 2026-04-25
(prior history not migrated to CHANGELOG; see git log)
