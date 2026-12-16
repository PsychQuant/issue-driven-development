# idd-online Specification

## Purpose

When the cloud version of `/idd-all` (`docs/idd-online/SKILL.md`, a file people save as their own skill) posts without asking, when it shows the texts first, and what it checks before anything becomes public.

## Requirements

### Requirement: Texts are posted without asking unless a listed condition holds

`docs/idd-online/SKILL.md` SHALL do the steps of point A and point B without asking the user first, each step only when its own precondition holds, and SHALL then report each action it took with its address and how to undo it. Point A posts the Diagnosis, the `## Current Status` block and the dashboard. Point B posts the Implementation Complete (when the issue has one to declare), the Verify report, the status block and the dashboard; then, when the frozen commit, the push destination, the privacy check and `pr-check` all pass, pushes the branch and opens the pull request; then, when it pushed, the report is PASS and `auto_tag` is on, pushes the verified tag. When a condition of the Example below holds, the skill SHALL show the user the whole of every comment, issue body block and pull request text that the steps it holds back would make public, with the list of the commits and the size of their changes when the push is held back (the full difference on request, and the lines themselves when they are the reason), and SHALL wait for their consent before those steps; steps it does not hold back go on. The conditions are a closed list of seven; a case that only resembles one of them SHALL NOT be added by the agent. The same list SHALL apply where section 4 posts the comments of a run that stops. An issue, a follow-up issue and an Implementation Plan SHALL be shown before they are posted; merging, closing, a release and a forced push SHALL NOT be done without the user.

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