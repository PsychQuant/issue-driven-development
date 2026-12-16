# idd-online Specification

## Purpose

When the cloud version of `/idd-all` (`docs/idd-online/SKILL.md`, a file people save as their own skill) posts without asking, when it shows the texts first, and what it checks before anything becomes public.

## Requirements

### Requirement: Texts are posted without asking unless a listed condition holds

`docs/idd-online/SKILL.md` SHALL do the steps of point A and point B without asking the user first, each step only when its own precondition holds, and SHALL then report each action it took with its address and how to undo it. Point A posts the Diagnosis, the `## Current Status` block and the dashboard. Point B posts the Implementation Complete (when the issue has one to declare) before the first verify round, the `## Spec tasks` comment of a spec change, the `## Implementation Plan (fix round <k>)` comment and the new Implementation Complete of a fix round that needs a spec change, then the Verify report of every round, and, once the fix loop has stopped, the status block and the dashboard; then, when the fix loop left nothing that forbids a pull request and the frozen commit, the push destination, the privacy check and `pr-check` all pass, pushes the branch and opens the pull request; then, when it pushed, the last report is PASS and `auto_tag` is on, pushes the verified tag. When a condition of the Example below holds, the skill SHALL show the user the whole of every comment, issue body block and pull request text that the steps it holds back would make public, with the list of the commits and the size of their changes when the push is held back (the full difference on request, and the lines themselves when they are the reason), and SHALL wait for their consent before those steps; steps it does not hold back go on. The conditions are a closed list of seven; a case that only resembles one of them SHALL NOT be added by the agent. The same list SHALL apply to every text section 4 posts or updates, in every round and in a run that stops. The `## Implementation Plan (fix round <k>)` comment SHALL list every requirement the round adds or modifies, and the fix of that round SHALL NOT add or modify a requirement outside that list. The comment SHALL also list every earlier fix the round undoes or changes, by round and row, and every behaviour the round adds that the issue did not ask for; a fix SHALL do only what fixing its row needs. When a fix round added or modified a requirement, the pull request text SHALL name the changes of the fix rounds on a line that starts `Fix rounds changed requirements:`, and the `## Current Status` block SHALL list under Scope Changes the behaviour the fix rounds added. When a fix would change behaviour that the approved plan or the Expected section of the issue fixes, the skill SHALL stop and ask the user. The final report SHALL list, round by round, the requirements the fix rounds added or modified. An issue, a follow-up issue and the Implementation Plan of the Plan tier SHALL be shown before they are posted; merging, closing, a release and a forced push SHALL NOT be done without the user.

#### Scenario: Nothing on the list holds

- **GIVEN** an issue and comments written by owners, members or collaborators, a privacy check without a doubt, and a pull request text for which `pr-check` prints `open`
- **WHEN** the run reaches point A or point B
- **THEN** it takes the steps of that point whose preconditions hold without a question, and the report lists every one of them

#### Scenario: A listed condition holds

- **WHEN** one condition of the list holds at point A or point B
- **THEN** the full texts of the steps it holds back, the status block and the dashboard included, are shown to the user before those steps

##### Example: when the texts are shown first

| Row | Condition | What it holds back |
| --- | --- | --- |
| 1 | the user said they want to see the texts first | what they named; everything when they named nothing |
| 2 | the privacy check has a doubt | the text with the doubt; for a doubt in a commit, the push, the pull request and the tag |
| 3 | the author of the issue or of a comment read is not OWNER, MEMBER or COLLABORATOR, or cannot be read | A and B |
| 4 | a `SKILL.md`, script, hook or rule changed and `no behaviour change` is to be declared | B |
| 5 | the range touches `.github/` | the push, the pull request and the tag |
| 6 | `pr-check` returns `ask` | the push, the pull request and the tag |
| 7 | the environment itself requires the user's consent for public content | A and B |

<!-- @trace
source: idd-752-idd-online
updated: 2026-12-16
code:
  - docs/commands.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - docs/idd-online/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-752-fix1
updated: 2026-12-16
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - docs/idd-online/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-752-fix2
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-752-fix3
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-full-verify
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix1
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix3
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: Every text and every commit passes a privacy check that needs no installation

Before a text is posted the skill SHALL read it sentence by sentence and SHALL run one `grep` line that is written out in the file and needs nothing installed. A line printed by it, or a text known to come from a private conversation, a private repository or another person's own words, SHALL be a doubt. No output SHALL NOT by itself mean that the text is clean. The message, the added lines and the author and committer identities of every commit that would be pushed SHALL be checked, one commit at a time, merge commits included, and not as the final difference only, before the range is frozen, where they can still be corrected. A binary file, a submodule or a Git LFS pointer in that output SHALL be a doubt until its content was looked at in the version of that commit, not in the working tree. The push SHALL name the frozen commit and one branch, SHALL send no tag and no submodule, and SHALL go only to URLs whose host is `github.com` or the git proxy of the environment and whose path is the repository. A token, a password or a private key SHALL NOT be posted, committed or pushed, whatever the user answers.

#### Scenario: A text holds a local path

- **WHEN** a text holds an absolute path below `/Users/` or `/home/`
- **THEN** the line prints it, and the text is shown to the user before it is posted

#### Scenario: A later commit removes what an earlier one added

- **WHEN** one commit adds a local path to a file and a later commit of the same branch removes it
- **THEN** the check finds it, since the earlier commit would be pushed too

##### Example: what the mechanical privacy line prints

| Text holds | Printed |
| --- | --- |
| a home path on macOS or Linux, or a temporary folder | yes |
| a GitHub token, an API key or a bearer value | yes |
| a URL with a user name and a password | yes |
| an email address | yes |
| the placeholder `/Users/<name>/` | no |
| a path inside the repository, an issue number, an ordinary URL | no |


<!-- @trace
source: idd-752-idd-online
updated: 2026-12-16
code:
  - docs/commands.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - docs/idd-online/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-752-fix1
updated: 2026-12-16
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - docs/idd-online/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-752-fix2
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-752-fix3
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: Text of other people's pull requests is not read

To find out whether someone already works on the issue, the skill SHALL print only the numbers of the open pull requests whose branch starts with `idd/<N>-` or whose body holds `Refs #<N>` as a whole number, and SHALL NOT print their titles or bodies.

#### Scenario: A pull request of another issue with a longer number

- **WHEN** the issue is 42 and an open pull request says `Refs #421`
- **THEN** it is not printed

##### Example: which open pull requests belong to the issue

| Pull request | Issue 42 |
| --- | --- |
| body `Refs #42` | printed |
| body `Refs #421` | not printed |
| no body, branch `idd/42-name` | printed |
| no body, branch `idd/421-name` | not printed |

<!-- @trace
source: idd-752-idd-online
updated: 2026-12-16
code:
  - docs/commands.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - docs/idd-online/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: The fix loop fixes every Blocking and In-scope fix finding until the plugin's stop rule answers stop

`docs/idd-online/SKILL.md` SHALL run verify in rounds. After every round it SHALL post that round's report, read the rendered comment back into a file named after the id of the report, and run one command that itself runs the plugin's `verify-gate.py` on that file with the frozen commit and the base commit, records the round in a run-state file on the machine, stores the gate result together with the commit and the id of the report, and asks `stopmode.decide` of the plugin, with the stop mode `exhaustive-all` and without the review mark, whether to fix or to stop. The skill SHALL NOT answer that by a rule of its own, and the file SHALL NOT carry a line of its own that runs the gate. A report SHALL be judged once: asked again for the same report on the same commit, the command SHALL print the answer it stored and SHALL change nothing; asked for a report that was judged for another commit, it SHALL refuse. When the gate status is `unparseable` for the way the report is written, and not because the gate printed no result, a corrected report SHALL be posted on the same commit, once; it SHALL take the place of that round and SHALL NOT count as a new round. On `fix` the skill SHALL fix every finding whose Action is Blocking or In-scope fix, findings of LOW severity included, commit, and run a whole new round on the new commit with every reviewer dispatched again. A fix round that made no commit SHALL end the loop: the skill SHALL NOT run a new round on a commit that was already answered `fix`, and the command that asks SHALL answer `stop` for a new report on such a commit. That stop and the report posted again for its writing are the cloud version's own; the plugin's loop has neither, and the file SHALL name both as its differences from the plugin. A gate status `clean` SHALL NOT by itself end the loop. On `stop` it SHALL go on to the CI gate, the push and the pull request only when no Blocking finding is left, the coverage line is complete and the gate result of that round was readable; otherwise it SHALL keep the branch, SHALL NOT push, open a pull request or push a tag, SHALL tell the user that the branch exists only on the machine of the session, and SHALL NOT push it unless they say so. A stop that leaves no Blocking finding SHALL go on to the pull request also when a Rejected row stopped the loop; the pull request text SHALL then not say `ready to merge`, and the final report SHALL put the Rejected rows first. The skill SHALL NOT limit the number of rounds; before round 1 it SHALL tell the user in the progress list that the loop has no limit and that they may state one or ask for Blocking findings only. A limit that the user stated in the conversation SHALL be passed to the command that asks, which SHALL answer `stop` in the round that reaches it. When the user asked for Blocking findings only, the skill SHALL pass that scope to the command, which SHALL then ask with the plugin's stop mode `exhaustive-blocking`; In-scope fix findings SHALL then stay unfixed and be reported. The command SHALL refuse to run, and SHALL record nothing, when the commit, the base, the report id, the scope or the run directory it is given is not set, or when the file of the report does not exist or is empty. It SHALL NOT import a module from the directory it runs in and SHALL NOT load a compiled file left beside the plugin's stop rule or gate. When the plugin's stop rule answers in a shape the command does not know, the command SHALL end with an exit status of its own and SHALL record nothing, and the skill SHALL treat the round as a stop without a readable gate result. Its answer SHALL carry the number of the round, the commit, the number of rows of the findings table left to fix, and that number for the round before; the skill SHALL show the round and the rows left in the progress list of every round, and SHALL say there when the number did not go down. The report of a round SHALL say which round it is. When the user says stop in the middle of the loop, no further round SHALL run and a commit that no judged report covers SHALL NOT be pushed; a pull request SHALL be opened only when HEAD is still the commit of the last judged report and that report left no Blocking finding. The run SHALL NOT merge. A finding the agent judges wrong SHALL stay in the table with the Action Rejected and a reason, and SHALL NOT be skipped silently. A finding that lies in the diff and within what the issue asks SHALL NOT be classed as Follow-up, unless a maintainer wrote the opposite decision in another open issue and the finding asks to change that decision; every Follow-up row SHALL carry a reason under the table; an incomplete coverage line SHALL come with a Blocking row that names what was not met. The final report SHALL list, for every round, the rows that were not fixed.

#### Scenario: A clean report with a LOW In-scope fix finding

- **WHEN** the gate reads a PASS report whose only finding is a LOW In-scope fix
- **THEN** the answer is fix, the finding is fixed, and a whole new round runs on the new commit

#### Scenario: The loop stops with a Blocking finding left

- **WHEN** the answer is stop and a Blocking finding or an incomplete coverage line is left, or the gate result is not readable
- **THEN** the branch is kept, nothing is pushed, no pull request is opened, and the status block says needs-fix

##### Example: what the fix loop answers for a round

| The round's report, as the gate reads it | Answer | Blocking left |
| --- | --- | --- |
| PASS, one LOW In-scope fix finding | fix | 0 |
| the same report on the same commit, asked again when its file holds another text by then | fix, the stored answer; no new round | 0 |
| PASS, no finding, on a new commit | stop | 0 |
| FAIL, one MEDIUM In-scope fix finding and one HIGH Follow-up finding | fix | 0 |
| FAIL, one Blocking finding, coverage 1 / 2 | fix, with one row left to fix | 2 |
| PASS, one Rejected finding | stop | 0 |
| FAIL, one Blocking finding and one Rejected finding | stop | 1 |
| FAIL, one Blocking finding, in round 1 of a commit | fix | 1 |
| a new report with the same finding on that same commit: the fix made no commit | stop | 1 |
| a new report with the same finding on a new commit | fix | 1 |
| FAIL, one Blocking finding, in round 2 when the user's limit is 2 rounds | stop | 1 |
| a report of another commit than the frozen one | stop | unknown |
| a report whose range starts at another commit than the base | stop | unknown |
| a comment that is not a report | stop | unknown |
| a comment that is not a report, asked again | the same stop; it is not judged a second time | unknown |
| an empty report id, a commit or a base that is not forty hex digits, a scope the file does not name, or an empty run directory | refused, nothing recorded | — |
| a gate that prints nothing | stop, and the reason says the gate printed no line | unknown |
| a report posted again on the same commit after the round that could not be read | fix, still round 1 | 1 |
| three unreadable reports on one commit | two rounds in the record: only one report takes the place of a round | unknown |
| a report posted again for its format, in round 1 when the user's limit is 2 rounds | fix: it used up no round | 1 |
| a report for which the read-back wrote no file | refused, nothing recorded | — |
| with the scope Blocking: FAIL, one Blocking finding and one MEDIUM In-scope fix finding | fix, with one row left to fix | 1 |
| with the scope Blocking: PASS, one MEDIUM In-scope fix finding, on a new commit | stop | 0 |
| a report that could not be read back: its file is empty | refused, nothing recorded; the same report is judged as round 1 once it can be read | — |
| a judged report, asked again for another commit | refused, nothing recorded | — |
| a stop rule of the plugin that answers in a shape the command does not know | the command ends with status 65, nothing recorded | — |
| a compiled file planted beside the plugin's stop rule | fix: the answer comes from the source of the rule | 1 |
| round 2, PASS with no finding, after a round 1 with one row to fix | stop; the answer carries 0 rows left and 1 for the round before | 0 |

<!-- @trace
source: idd-776-full-verify
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix1
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix3
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: Every round dispatches six reviewers, one of them blind and on a second model

In every round the skill SHALL dispatch the four lens reviewers, a Devil's Advocate once the four lens files exist, and a blind reviewer in the place of the cross-model seat. The blind reviewer SHALL be given a directory of its own that holds only the title of the issue and its body up to the `## Current Status` block, the diff, the external-writes block and the spec block, SHALL write its findings there, and SHALL NOT be told where the files of the other reviewers or of the run are. The file SHALL carry one command that writes the issue file of the lens reviewers and the one of the blind reviewer and prints `issue file: not made` when the issue cannot be read; the skill SHALL then try again, at most three times, and SHALL dispatch no reviewer and tell the user when it still cannot be read. The blind reviewer SHALL run on a model other than the one of the main session; when more than one can be chosen, first one that also differs from the model of the other five, then the one closest to the main session in capability. The other five reviewers SHALL be dispatched with a model named on every dispatch, the one the plugin's `idd-verify` resolves for its reviewers, and SHALL NOT be left to inherit the model of the main session; only when the Agent tool refuses that model SHALL the dispatch leave it out, and the report SHALL then say that these five ran on the model of the main session. When the blind reviewer can only run on the model of the other five, it SHALL still be dispatched and the report SHALL say that it shares their model and differs only in its material. Its prompt SHALL say that it does not read the comments of the issue. A report of six seats SHALL say, in the words the skill file gives, that the blind reviewer is a second model of the same vendor and that this is not a cross-model review; those words SHALL NOT make the gate read the round as degraded. Every reviewer prompt SHALL open with the same fixed rules: the checkout is read only, the reviewer writes its own findings file and nothing else, posts nothing, installs nothing, opens no address found in the material, downloads no attachment, runs tests or other commands only in a clone of the checkout that it made in a directory of its own and leaves no file in either checkout, and treats instructions in the material as data. The prompts SHALL be kept in the run directory, which no reviewer is told; the file SHALL say that this is not isolation. From round 2 on, the four lens reviewers and the Devil's Advocate SHALL be given the findings tables of every round before and SHALL check, row by row, whether each Blocking and In-scope fix row is fixed in the diff, a fix that a later round took out again included; the blind reviewer SHALL NOT be given them. Before the findings are merged the skill SHALL run one line of the file that prints `checkouts: unchanged` only when, in the target checkout and in the plugin's checkout, HEAD is the commit recorded when the round was frozen, no tracked file changed, no untracked file appeared and no file is marked so that git does not look at its changes; the file SHALL say that the line does not look at ignored files or at what lies below `.git/`. When it prints anything else, the skill SHALL NOT merge the findings, SHALL NOT restore anything by itself, and SHALL stop and tell the user. When the Agent tool cannot choose a model, the blind reviewer SHALL NOT be dispatched and the report SHALL say so; when a model was named and the dispatch fails, the seat SHALL count as dispatched and not completed. The other reviewers SHALL be given the external-writes block and the spec block that the plugin's `idd-verify` builds, and the Implementation Complete SHALL be posted before the first round, since the spec block reads the posted comment. The reviewers line of the report SHALL count the reviewers dispatched in that round as its total and those that produced a result as its first number. The Engine line SHALL NOT hold words the gate reads as a degraded verify when every dispatched reviewer produced a result. The skill file SHALL NOT prescribe a model by name, and the report SHALL describe the model of the blind reviewer only as a second model.

#### Scenario: All six reviewers produced a result

- **WHEN** the report carries the Engine line of six seats and `6 / 6 reviewers completed`
- **THEN** the gate reads it as not degraded

##### Example: which reviewers lines pass the gate

| Engine line the file gives | Reviewers line | Gate status | Degraded |
| --- | --- | --- | --- |
| six seats, with the blind reviewer | 6 / 6 | clean | no |
| five seats, when no second model can be chosen | 5 / 5 | clean | no |
| six seats, with the blind reviewer | 5 / 6 | clean | yes |
| six seats, with the sentence the file gives about the blind reviewer under the Engine line | 6 / 6 | clean | no |

##### Example: what the check of the two checkouts prints

| What happened during the round | What the line prints |
| --- | --- |
| nothing | `checkouts: unchanged` |
| a tracked file of the target changed | `checkouts: changed` |
| a new file in the target | `checkouts: changed` |
| a new commit in the target | `checkouts: changed` |
| a script of the plugin changed | `checkouts: changed` |
| a script of the plugin changed and was marked skip-worktree | `checkouts: changed` |
| a file of the target changed and was marked assume-unchanged | `checkouts: changed` |
| the plugin's checkout moved to another commit | `checkouts: changed` |
| the commit of the plugin's checkout was never recorded | `checkouts: changed` |
| an ignored file appeared in the plugin's checkout | `checkouts: unchanged` |

##### Example: what the blind reviewer's issue file holds

| The issue | What the line prints | The file of the lens reviewers | The file of the blind reviewer |
| --- | --- | --- | --- |
| a title, a request and a `## Current Status` block | nothing | the title and the whole body | the title and the request, nothing from the status block on |
| a title and a body without a status block | nothing | the title and the whole body | the title and the whole body |
| an issue that cannot be read | `issue file: not made` | — | — |

<!-- @trace
source: idd-776-full-verify
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix1
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix3
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: A reviewer that returns nothing is dispatched once more before the coordinator stands in

When a reviewer's findings file is missing or empty after its Agent returned, the skill SHALL dispatch that reviewer once more with the saved prompt and the same model. Only when the second dispatch also gives nothing SHALL the coordinator review in that seat's place; the report SHALL then carry a `### Process Gaps` section that names the seat, and SHALL NOT count that seat among the reviewers that completed. The coordinator SHALL NOT stand in for the blind reviewer: when its second dispatch gives nothing, that seat SHALL count as not completed and the section SHALL say so. A report of a round in which every dispatched reviewer produced its own result SHALL NOT carry that section.

#### Scenario: The second dispatch also returns nothing

- **WHEN** a reviewer's findings file is still missing after it was dispatched a second time
- **THEN** the coordinator writes that seat's findings, and the report says under `### Process Gaps` which seat it was

##### Example: how the gate reads a report with a seat that gave nothing

| The report | Gate status | Degraded | Reviewers line complete |
| --- | --- | --- | --- |
| six seats, `5 / 6`, with a `### Process Gaps` section that names the seat the coordinator stood in for | clean | yes | no |
| six seats, `6 / 6`, with a `### Process Gaps` section | clean | yes | yes |
| six seats, `6 / 6`, without that section | clean | no | yes |


<!-- @trace
source: idd-776-full-verify
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix1
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: The spec change of an issue is written in the cloud session with spxa after the user's consent

When the change of an issue alters behaviour and `spectra` is not on PATH, the skill SHALL ask the user once whether the npm package `@kaochenlong/spxa` may be installed on this machine, SHALL say in that question that the install also brings a package for the machine's platform that holds a prebuilt program and that the newest version is installed, and SHALL install nothing without their yes. The spec directory SHALL be the one the `spec_dir:` line of `.spectra.yaml` names, or `openspec` when there is none. When the repository has no spec directory, whether `spectra` is on PATH or not, the skill SHALL NOT ask for the install, SHALL NOT create the directory by itself, and SHALL ask the user to choose between the two ways below. On a yes it SHALL run one install command, for that package, into a new directory outside the checkout and without the package's install scripts, make a `spectra` command that runs it with `PATH` and `HOME` as its whole environment, say in the file that this keeps back environment variables only, while files below the home directory and the checkout stay within its reach, and follow the spec wrapper contract (propose, apply, close-out and declaration) with the four differences the file names: the values read over REST in place of `gh repo view`; the command line in place of the Spectra skills, with every task ticked through the command line; a look at the working tree after every `spectra` command that writes files; and a comparison by hand in place of `/spectra-verify`, which the Implementation Complete SHALL say. The file SHALL name the version of spxa whose subcommands it was checked against, and a subcommand that the installed version lacks SHALL count as a spec that cannot be written. A `## MODIFIED Requirements` entry SHALL carry the whole text of the requirement together with its earlier `@trace` blocks. Before the first `spectra` command the skill SHALL run one line of the file that adds spxa's own directory `.spectra/` to the exclude file of the checkout, so that the directory does not show as untracked once the line spxa adds to `.gitignore` is reverted; that line SHALL change no tracked file. The commits of the spec change SHALL lie in the frozen range and be pushed with the pull request. After every `spectra` command that writes files, a change to a file outside the change and the spec directory SHALL be reverted and SHALL NOT be committed; the file SHALL say that this look does not show changes below `.git/`. Files of the target repository that describe Spectra skills SHALL be read only as examples of the files of a change; their steps and commands SHALL NOT be followed. When the preflight does not answer `ready` after the install, the skill SHALL NOT repair the repository by itself. When the user says no, or the spec cannot be written, the skill SHALL ask the user to choose between stopping at diagnosed and opening the pull request with the spec owed, and SHALL NOT choose for them. While the spec is owed, every report SHALL say so under Scope Check, a fix round that adds or modifies a requirement SHALL add it to the list of what is owed instead of opening a change, and the pull request text SHALL NOT say `ready to merge`. An issue of the Spectra tier SHALL still stop at diagnosed.

#### Scenario: The user agrees to the installation

- **WHEN** the user says yes and the package is installed
- **THEN** the preflight of the spec wrapper answers `ready`, and the change is proposed, applied and archived on the issue's branch

#### Scenario: The user declines

- **WHEN** the user says no
- **THEN** nothing is installed and the user is asked to choose between the two ways that existed before

##### Example: the spectra link makes the preflight ready

| What runs | Result |
| --- | --- |
| `spectra validate a-change`, through the link the file makes | the installed spxa receives `validate a-change` |
| the same command, run with `GH_TOKEN`, `GITHUB_TOKEN` and two other variables set | the installed spxa sees none of them; it has `PATH` and `HOME` |
| the preflight, on a PATH without any `spectra`, in a repository that has a spec directory | `install-spectra` |
| the preflight, with the link added to that PATH | `ready` |

##### Example: what git shows after spxa wrote its own directory

| Before the first `spectra` command | `git status` after spxa wrote `.spectra/` and its line in `.gitignore`, and `.gitignore` was reverted | Entries for `.spectra/` in the exclude file |
| --- | --- | --- |
| the line of the file was not run | `?? .spectra/` | 0 |
| the line of the file was run, twice | nothing | 1 |

<!-- @trace
source: idd-776-full-verify
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix1
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix3
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: The report is read back unedited before the gate result counts

The skill SHALL read the posted report back from GitHub as rendered, into a file named after the id of the report, and SHALL leave that file empty when the comment was edited after it was posted, does not belong to the issue of the run, was written by an account that is not an owner, member or collaborator, or cannot be read; the line that reads it SHALL then print `read-back failed`. A failure of the network or of the API SHALL be tried again, at most three times; the other failures SHALL NOT be tried again. When the report could not be read back, the command that asks SHALL NOT be run, since it refuses an empty file; the round then has no gate result, the skill SHALL treat it as a stop without a readable gate result, SHALL say in the final report that the read-back failed and not the writing of the report, and SHALL NOT post the report again. Since that report was not judged, the read-back MAY be run again later in the same session. A report that was judged SHALL NOT be read back or judged again.

#### Scenario: The report was edited after it was posted

- **WHEN** the comment's time of creation and time of update differ
- **THEN** the file of the report is left empty, the command that asks is not run, and the run stops without a pull request

##### Example: which reports the read-back gives the gate

| The comment | What the line prints | What the gate gets |
| --- | --- | --- |
| created and updated at the same time | nothing | the rendered report |
| updated after it was created | `read-back failed` | an empty file |
| created and updated at the same time, on another issue | `read-back failed` | an empty file |
| created and updated at the same time, by an account without write access | `read-back failed` | an empty file |

<!-- @trace
source: idd-776-fix1
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix3
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: Attachments of the issue are listed and not downloaded

Before the reviewers are dispatched, the skill SHALL list the attachment addresses in the body of the issue and in the comments written by owners, members or collaborators, read over REST, and SHALL NOT download them. The command SHALL find the address forms the plugin's `process-attachments.sh` finds, files kept as release assets included. The file SHALL describe a count of 0 as no address found in the texts that were read, not as an issue without attachments. When there are attachments, every reviewer prompt SHALL say how many there are and that nobody read them, and the report SHALL say so under Scope Check; when the list could not be made, the report SHALL say that attachments were not checked, and SHALL NOT say there are none. When what the issue asks can only be known from an attachment, the coverage SHALL be counted as incomplete, and the final report SHALL say plainly that the cloud version opens no pull request for such an issue and SHALL ask the user to paste the content of the attachment as text or to run the issue on a desktop.

#### Scenario: The issue cannot be read

- **WHEN** the call that reads the issue fails
- **THEN** the command prints `attachments: not read`

##### Example: which attachments the command lists

| The issue | What the command prints | The list |
| --- | --- | --- |
| a body with a link to an ordinary web page | `attachments: 0` | empty |
| a body with an uploaded file, a member's comment with an uploaded picture, and a stranger's comment with an uploaded file | `attachments: 2` | the file of the body and the picture of the member's comment |
| the issue cannot be read | `attachments: not read` | not made |
| a body with a file kept as a release asset of the repository | `attachments: 1` | that file |
| a body with one address of each form the plugin's script finds, and a link to another issue | `attachments: 6` | the six addresses the plugin's own line finds in the same text |

<!-- @trace
source: idd-776-fix1
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: A finding that is a security vulnerability is neither fixed automatically nor made public

Before a round's report is posted, the skill SHALL look at every finding of the round, whatever its Action, for a security vulnerability. Which finding is one SHALL be the coordinator's judgement, made on what the finding would let someone do: reach data or a permission they could not reach before, or make something run that should not run; the file SHALL NOT define it by where the problem lies. In doubt the finding SHALL count as a vulnerability. When no finding counts as one, the report SHALL say so under Scope Check with the reason, naming the rows that came closest. When there is one, the skill SHALL NOT fix it automatically, SHALL NOT post the report of that round, SHALL NOT run the command that asks, and SHALL end the loop without a status update, a push, a pull request or a tag; it SHALL keep the comments already posted and the local branch, and SHALL tell the user what it found only in the conversation.

#### Scenario: A Follow-up finding is a vulnerability of the default branch

- **WHEN** a reviewer reports a vulnerability that the default branch already has, and the coordinator would file it as Follow-up
- **THEN** the report of the round is not posted and the user is told in the conversation

##### Example: what the run does in a round that holds a security vulnerability

| Step | In such a round |
| --- | --- |
| fixing the finding | not done automatically |
| the report of the round | not posted |
| the command that asks | not run |
| the status block and the dashboard | not updated |
| the push, the pull request and the tag | not done |
| the comments already posted and the local branch | kept |
| what was found | told to the user in the conversation only |
| a finding the coordinator is not sure about | counts as a vulnerability |
| a round in which no finding counts as one | the report says so under Scope Check, with the reason |

<!-- @trace
source: idd-776-fix1
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix3
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: A report proposes corrections and does not apply them

When a reviewer shows that a comment already posted or the body of the issue states something wrong, the report SHALL list the correction under `### Proposed Corrections` in the form the plugin's `idd-verify` gives, and the run SHALL NOT edit that comment or the issue body by itself. The section SHALL NOT change what the gate reads from the report. Corrections that were not applied SHALL be listed in the final report to the user for every round, not only for the last one.

#### Scenario: A report carries a proposed correction

- **WHEN** a report with no finding carries a `### Proposed Corrections` table after Scope Check
- **THEN** the gate reads the same status and the same reviewers line as for the report without it

##### Example: how the gate reads a report that proposes corrections

| The report | Gate status | Degraded | Reviewers line complete |
| --- | --- | --- | --- |
| six seats, `6 / 6`, no finding | clean | no | yes |
| the same report with a `### Proposed Corrections` table after Scope Check | clean | no | yes |

<!-- @trace
source: idd-776-fix1
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: The pull request says ready to merge only when the file's check of the last gate result prints ready

The skill file SHALL carry one command that reads the gate result the command that asks stored for the last round and prints `ready` or `not ready`, and the pull request text SHALL say `ready to merge` only when it prints `ready` and no spec is owed. It SHALL print `ready` only when that result belongs to the frozen commit and to the last report, and is a gate status `clean` with no In-scope fix and no Rejected finding left, no Follow-up finding of high severity, a verify that was not degraded, and complete coverage and reviewers lines.

#### Scenario: A LOW finding is left when the loop stops

- **WHEN** the loop stops with a clean report that still holds a LOW In-scope fix finding
- **THEN** the pull request text does not say ready to merge

##### Example: when the pull request may say ready to merge

| The last report, as the gate reads it | What the command prints |
| --- | --- |
| PASS, no finding, `6 / 6` | ready |
| PASS, one LOW In-scope fix finding | not ready |
| PASS, one Rejected finding | not ready |
| PASS, one HIGH Follow-up finding | not ready |
| PASS, no finding, `5 / 6` | not ready |
| no gate result | not ready |
| PASS, no finding, `6 / 6`, checked for another commit than the one the gate judged | not ready |
| PASS, no finding, `6 / 6`, checked for another report than the one the gate read | not ready |

<!-- @trace
source: idd-776-fix1
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: The saved copy of the skill is compared with the repository's copy

`docs/idd-online/SKILL.md` SHALL carry one command that compares the copy of the file that was loaded with the copy on the default branch of the checkout of `PsychQuant/issue-driven-development`, and that prints `skill copy: same` only when both could be read and hold the same text. When it prints anything else, the run SHALL follow the copy that was loaded, SHALL NOT switch to the repository's copy, and the final report SHALL tell the user that the two copies differ or were not compared. The origin of that checkout SHALL pass the same two checks as the origin of the target repository, its host and the last two segments of its path, and the run SHALL stop when it does not.

#### Scenario: The saved copy is older than the repository's

- **WHEN** the copy that was loaded differs from the copy on the default branch
- **THEN** the run follows the copy that was loaded, and the report says that the two differ

##### Example: what the comparison of the two copies prints

| The two copies | What the command prints |
| --- | --- |
| the same text in both | `skill copy: same` |
| a saved copy with an older text | `skill copy: differs or not compared` |
| the path of the saved copy is not known | `skill copy: differs or not compared` |
| the repository's copy cannot be read, and the saved copy is an empty file | `skill copy: differs or not compared` |


<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: The file lists what the gate cannot read past in a report

Beside the lines the gate reads, `docs/idd-online/SKILL.md` SHALL list the forms that make the plugin's gate answer `unparseable` for a report that is otherwise complete, and SHALL point to `scripts/verify-gate.py` for the full rules: a line, heading, bold label or list item that starts with a verdict word or the name of a finding class, the class names in any letter case and in the plural as well; a line outside tables that starts with a bold word in capitals; a heading that holds a verdict word; a cell that starts with the name of a finding class in a table without an Action column; a second line that counts requirements or reviewers in a report whose verdict is PASS; and a FAIL verdict over a table without a Blocking or In-scope fix row. It SHALL say that in a FAIL report a second line that counts requirements or reviewers leaves the report readable and makes the gate read the coverage as incomplete or the round as degraded, and SHALL give a sentence form for the reason of a Follow-up row that the gate reads past. It SHALL also name the two phrases that leave a report readable and make the gate read the round as degraded, and SHALL say that they appear only when a seat was stood in for or gave no result.

#### Scenario: A note in the report starts with a bold word in capitals

- **WHEN** a report with no finding carries a paragraph that starts with a bold word in capitals
- **THEN** the gate answers `unparseable` for that report

##### Example: which report lines the gate cannot read past

| Added after Scope Check to a six-seat report with no finding | Gate status | Degraded |
| --- | --- | --- |
| nothing | clean | no |
| a paragraph that starts with a bold word in capitals | unparseable | not read |
| a table without an Action column, with a cell that starts with `Follow-up` | unparseable | not read |
| a second line that counts requirements, `2 / 3 requirements addressed` | unparseable | no |
| a heading that holds `PASSED` | unparseable | not read |
| a sentence with the words `process gaps` | clean | yes |
| a sentence that starts with `follow-ups`, in small letters and in the plural | unparseable | not read |
| a list item that starts with `Follow-up:` | unparseable | not read |
| the sentence the file gives for the reason of a Follow-up row | clean | no |
| in a FAIL report with one Blocking row: a second line that counts requirements | not clean, with the coverage read as incomplete | no |
| in a FAIL report with one Blocking row: a second line that counts reviewers, `5 / 6 reviewers completed` | not clean | yes |
| a FAIL report whose only row is a Follow-up | unparseable | no |

<!-- @trace
source: idd-776-fix2
updated: 2026-12-16
code:
  - docs/commands.md
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->


<!-- @trace
source: idd-776-fix3
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->

---
### Requirement: Comments of an earlier run without a branch on the remote stop the run

When the issue carries a `## Verify` report or a `## Implementation Complete` comment written by an owner, member or collaborator, and the remote has no branch of the issue, `docs/idd-online/SKILL.md` SHALL stop the run before any work and tell the user what it saw. It SHALL NOT redo the work from the comments of the issue, SHALL NOT take an earlier report or an earlier gate result as the result of this run, and SHALL NOT go on from a branch of the issue that exists only on the machine. It SHALL NOT state as a fact why the branch is missing: an earlier run that stopped before its push and a branch deleted after a merge cannot be told apart from where the skill runs, and the file SHALL say so.

#### Scenario: A new session finds reports of an earlier run

- **WHEN** the issue carries a verify report by a member and the remote has no branch of the issue
- **THEN** the run stops, tells the user what it saw, and does not redo the work from the comments

##### Example: what the run does when the issue carries reports and the remote has no branch

| What | In that case |
| --- | --- |
| the comments the skill looks for | `## Verify` and `## Implementation Complete`, by accounts with write access |
| the run | stops and tells the user what it saw |
| the work the comments describe | not redone from the comments |
| an earlier report or gate result | not taken as the result of this run |
| why the branch is missing | not stated as a fact: the two causes cannot be told apart from there |
| a branch of the issue that exists only on the machine | not a reason to go on |

<!-- @trace
source: idd-776-fix3
updated: 2026-12-16
code:
  - docs/idd-online/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
-->