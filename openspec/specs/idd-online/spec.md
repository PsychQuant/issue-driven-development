# idd-online Specification

## Purpose

When the cloud version of `/idd-all` (`docs/idd-online/SKILL.md`, a file people save as their own skill) posts without asking, when it shows the texts first, and what it checks before anything becomes public.

## Requirements

### Requirement: Texts are posted without asking unless a listed condition holds

`docs/idd-online/SKILL.md` SHALL do the steps of point A and point B without asking the user first, each step only when its own precondition holds, and SHALL then report each action it took with its address and how to undo it. Point A posts the Diagnosis, the `## Current Status` block and the dashboard. Point B posts the Implementation Complete (when the issue has one to declare) before the first verify round, then the Verify report of every round, and, once the fix loop has stopped, the status block and the dashboard; then, when the fix loop left nothing that forbids a pull request and the frozen commit, the push destination, the privacy check and `pr-check` all pass, pushes the branch and opens the pull request; then, when it pushed, the last report is PASS and `auto_tag` is on, pushes the verified tag. When a condition of the Example below holds, the skill SHALL show the user the whole of every comment, issue body block and pull request text that the steps it holds back would make public, with the list of the commits and the size of their changes when the push is held back (the full difference on request, and the lines themselves when they are the reason), and SHALL wait for their consent before those steps; steps it does not hold back go on. The conditions are a closed list of seven; a case that only resembles one of them SHALL NOT be added by the agent. The same list SHALL apply to every text section 4 posts or updates, in every round and in a run that stops. An issue, a follow-up issue and an Implementation Plan SHALL be shown before they are posted; merging, closing, a release and a forced push SHALL NOT be done without the user.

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

`docs/idd-online/SKILL.md` SHALL run verify in rounds. After every round it SHALL post that round's report, read the rendered comment back, run `verify-gate.py` on it with the frozen commit, record the result in a run-state file on the machine, and ask `stopmode.decide` of the plugin, with the stop mode `exhaustive-all` and without the review mark, whether to fix or to stop; it SHALL NOT answer that by a rule of its own. On `fix` it SHALL fix every finding whose Action is Blocking or In-scope fix, findings of LOW severity included, commit, and run a whole new round on the new commit with every reviewer dispatched again. A gate status `clean` SHALL NOT by itself end the loop. On `stop` it SHALL go on to the CI gate, the push and the pull request only when no Blocking finding is left, the coverage line is complete and the gate result of that round was readable; otherwise it SHALL keep the branch and SHALL NOT push, open a pull request or push a tag. The skill SHALL NOT limit the number of rounds; a limit or a narrower scope that the user stated in the conversation SHALL be followed. The run SHALL NOT merge. A finding to fix that is a security vulnerability SHALL NOT be fixed automatically, and the report of its round SHALL NOT be posted. A finding the agent judges wrong SHALL stay in the table with the Action Rejected and a reason, and SHALL NOT be skipped silently. The pull request text SHALL say `ready to merge` only when the last gate result is `clean` with no In-scope fix, Rejected or high Follow-up finding left and the verify was not degraded.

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
| the same report on the same commit, asked again | stop | 0 |
| PASS, no finding, on a new commit | stop | 0 |
| FAIL, one MEDIUM In-scope fix finding and one HIGH Follow-up finding | fix | 0 |
| FAIL, one Blocking finding, coverage 1 / 2 | fix | 2 |
| PASS, one Rejected finding | stop | 0 |
| FAIL, one Blocking finding and one Rejected finding | stop | 1 |
| a report of another commit than the frozen one | stop | unknown |
| a comment that is not a report, or no output of the gate | stop | unknown |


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

---
### Requirement: Every round dispatches six reviewers, one of them blind and on a second model

In every round the skill SHALL dispatch the four lens reviewers, a Devil's Advocate once the four lens files exist, and a blind reviewer in the place of the cross-model seat. The blind reviewer SHALL be given only the title and body of the issue, the diff, the external-writes block and the spec block, and SHALL run on a model other than the one of the main session. When the Agent tool cannot choose a model, the blind reviewer SHALL NOT be dispatched and the report SHALL say so. The other reviewers SHALL be given the external-writes block and the spec block that the plugin's `idd-verify` builds, and the Implementation Complete SHALL be posted before the first round, since the spec block reads the posted comment. The reviewers line of the report SHALL count the reviewers dispatched in that round as its total and those that produced a result as its first number. The Engine line SHALL NOT hold words the gate reads as a degraded verify when every dispatched reviewer produced a result. The skill file SHALL NOT prescribe a model by name, and the report SHALL describe the model of the blind reviewer only as a second model.

#### Scenario: All six reviewers produced a result

- **WHEN** the report carries the Engine line of six seats and `6 / 6 reviewers completed`
- **THEN** the gate reads it as not degraded

##### Example: which reviewers lines pass the gate

| Engine line the file gives | Reviewers line | Gate status | Degraded |
| --- | --- | --- | --- |
| six seats, with the blind reviewer | 6 / 6 | clean | no |
| five seats, when no second model can be chosen | 5 / 5 | clean | no |
| six seats, with the blind reviewer | 5 / 6 | clean | yes |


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

---
### Requirement: A reviewer that returns nothing is dispatched once more before the coordinator stands in

When a reviewer's findings file is missing or empty after its Agent returned, the skill SHALL dispatch that reviewer once more with the saved prompt and the same model. Only when the second dispatch also gives nothing SHALL the coordinator review in that seat's place; the report SHALL then carry a `### Process Gaps` section that names the seat, and SHALL NOT count that seat among the reviewers that completed. A report of a round without such a substitution SHALL NOT carry that section.

No executable check: these steps run only when an Agent call returns without a findings file, which a test suite cannot bring about; the suite only pins that the file names the second dispatch and the `### Process Gaps` section.

#### Scenario: The second dispatch also returns nothing

- **WHEN** a reviewer's findings file is still missing after it was dispatched a second time
- **THEN** the coordinator writes that seat's findings, and the report says under `### Process Gaps` which seat it was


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

---
### Requirement: The spec change of an issue is written in the cloud session with spxa after the user's consent

When the change of an issue alters behaviour and `spectra` is not on PATH, the skill SHALL ask the user once whether the npm package `@kaochenlong/spxa` may be installed on this machine, and SHALL install nothing without their yes. On a yes it SHALL install that one package outside the checkout, make a `spectra` command that runs it, and follow the spec wrapper contract (propose, apply, close-out and declaration), with the values read over REST in place of `gh repo view`. The commits of the spec change SHALL lie in the frozen range and be pushed with the pull request. After `spectra archive`, a change to a file outside the change and the spec directory SHALL be reverted and SHALL NOT be committed. When the user says no, or the spec cannot be written, the skill SHALL ask the user to choose between stopping at diagnosed and opening the pull request with the spec owed, and SHALL NOT choose for them. An issue of the Spectra tier SHALL still stop at diagnosed.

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
| the preflight, with the link on PATH, in a repository that has a spec directory | `ready` |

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