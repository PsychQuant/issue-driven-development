# idd-existing-work-lookup Specification

## Purpose

Define how the IDD skills find out whether a pull request or a branch already addresses an issue before they start work on it: one helper that holds the matching rule, a closed list of evidence kinds, the verdicts it returns, and what each calling skill does with them. It exists so that `/idd-all #N` does not diagnose and implement an issue a second time.

## Requirements

### Requirement: One helper SHALL answer whether work already exists for an issue

A script `scripts/check-existing-work.sh <owner/repo> <issue-number>...` SHALL return, for every issue number given, a verdict and the list of evidence it found, as JSON on stdout. It SHALL fetch the open PRs, the merged PRs and the remote branches once for the whole call and match every issue on the client side. It SHALL be the only implementation of the question "does work already exist for issue N" (the evidence kinds and the verdict): no calling skill SHALL carry its own matcher for "which PR addresses issue N". The exit status SHALL be 0 whenever a result was produced, including a result whose verdict is `unknown`, 1 when no result could be produced at all, and 2 for a usage error.

The rule for whether a text references `#N` has two layers, mentioned and declared, and SHALL have one definition: the module `scripts/lib/issuerefs.py`. The helper SHALL import it and SHALL NOT define the pattern itself. Besides the helper, exactly these programs and modules import the module directly, and this list SHALL NOT be extended by analogy: `scripts/lib/issueprs.py`, which looks up the pull requests of an issue where the code is; `scripts/ic-stale.py` and `scripts/no-repo-change.py`, which look for commits that cite an issue; `scripts/rest-queue.py`, which reads which issues the commits of local `idd/` branches name; `scripts/pr-ref-index.py`, which sorts the open PRs of a whole `idd-list` listing into declared and mentioned (requirement "The idd-list index SHALL use the same matching rule"); `scripts/issue-ref.py`, which prints the same rule as a pattern for `git log -E --grep`; `scripts/marketplace-members.py`, which looks up the commits of an issue to narrow the plugins to sync (both: requirement "A commit lookup for an issue SHALL use the bounded pattern"); `scripts/release-scope.py`, which reads which issues the commits, the pull requests and the changelog entries of a release name (capability `idd-release`), for which the module also finds a number behind a declaring word elsewhere in a line; `scripts/open-corrections.py`, which takes from it which lines of a comment are outside a code fence and matches no `#N`; and `scripts/reorganize-downstream.py`, which looks for the Spectra changes whose text names an issue and, before a comment is posted, which of its lines are outside a code fence (capability `cloud-session-runtime`, #959). None of them asks a question about existing work; for that, `idd-list` calls the helper like every other skill. When the module cannot be loaded the helper SHALL exit 1 with nothing on stdout and name the module on stderr, so that its callers read the result as `unknown`.

#### Scenario: Several issues in one call

- **WHEN** the helper is called with three issue numbers
- **THEN** the PR lists and the branch list SHALL be fetched once, not once per issue
- **AND** the JSON SHALL contain one entry per issue number

#### Scenario: A caller needs the matching rule

- **WHEN** a skill other than the helper needs to know whether work already exists for an issue
- **THEN** it SHALL call the helper and SHALL NOT embed its own pattern

##### Example: who imports the module

- **GIVEN** the Python programs and modules below `scripts/`, the tests left out
- **WHEN** those that import `issuerefs` are compared with the closed list of this requirement
- **THEN** the two lists are the same

#### Scenario: The idd-list index sorts the PRs of a listing

- **WHEN** `scripts/pr-ref-index.py` decides which open PR declares which listed issue
- **THEN** it SHALL import `scripts/lib/issuerefs.py` and SHALL NOT embed its own pattern

#### Scenario: The module is missing

- **WHEN** the helper runs and `scripts/lib/issuerefs.py` cannot be loaded
- **THEN** it SHALL exit 1, print nothing on stdout and name `issuerefs.py` on stderr

---
### Requirement: Evidence kinds SHALL be a closed list and SHALL NOT include content similarity

The helper SHALL report only these kinds of evidence, and no other. A PR or branch SHALL NOT be reported because its content resembles the issue; it SHALL be reported only when it references the issue, or the issue names it, in one of the ways below.

- **E1**: an open PR whose body has a line, outside a fenced code block, that starts with `Refs`, `Closes`, `Fixes` or `Resolves` (any letter case, optionally followed by a colon) and contains `#N`, where the PR was created no earlier than the issue.
- **E2**: an open PR whose body contains `#N`, which is not E1, and which was created no earlier than the issue.
- **E3**: a merged PR that satisfies E1 for an issue that is still OPEN.
- **E4**: a remote branch named `idd/N` or `idd/N-*` that is not a stale merged leftover; or a branch of that name that exists only in the clone, is no stale merged leftover and has a commit that is not on the default branch. The second form carries `"local": true` and is what a run leaves that stopped before its push.
- **E6**: a commit that is not on the default branch and whose message contains `Refs #N`, on a branch that is not a stale merged leftover.
- **E7**: an open PR of the issue's repository that is not E1 and that the issue's own body names on a line `**PR**:` (a list marker before it and a full-width colon are allowed) below the heading `## Current Status`, outside a fenced code block and before the next `#` or `##` heading. The PR is named by `#P`, by `OWNER/REPO#P` of that repository or by its address there, also as a link to that address or in bold, and in no other form. Only the references the line's value starts with SHALL count, with `,` (or `，`) or `、` between them: reading stops at the first other word, and text that is struck out or in an HTML comment SHALL be read as absent. Before a reference only these MAY stand (closed list): the words `PR`, `draft` and `open` in any letter case, each with or without a colon after it, an opening bracket (`(`, `（`, `[`, `<`), backticks, and the marks of bold and italic text. An open PR that the value names further on SHALL NOT be reported as E7. It is reported whenever it was created, also before the issue. The entry carries `trusted`: `true` when the issue's author has the association OWNER, MEMBER or COLLABORATOR, else `false`, because anyone can open an issue and edit its body. The association SHALL be asked for only when such a PR was found; when it cannot be read, `trusted` is `false`, the lookup of that issue counts as failed, and the reason names the PR.

`#N` SHALL match only when the character before `#` is not one of `A-Za-z0-9_/-` and the character after the digits is not a digit, so that `codex-pro#7`, `owner/repo#7` and `#70` do not match `#7`.

Judging existing work by likeness is a permanent non-goal, not a gap to close later: a PR that never references the issue, and that the issue does not name, SHALL NOT be reported because its content resembles the issue or because it changes the same files, neither as evidence nor as context, since that gives false alarms and the judgement belongs to a person, who writes it in the Diagnosis.

#### Scenario: A PR that only mentions the issue

- **GIVEN** an open PR whose body lists `#265` under "Recorded, not changed" and has no line starting with `Refs`, `Closes`, `Fixes` or `Resolves` that contains `#265`
- **WHEN** the helper is called for 265
- **THEN** the PR SHALL be reported as E2
- **AND** the verdict SHALL NOT be `blocked` because of it

#### Scenario: A PR that declares the issue

- **GIVEN** an open PR created after issue 258 whose body has the line `Refs #258`
- **WHEN** the helper is called for 258
- **THEN** the PR SHALL be reported as E1

#### Scenario: A declaration inside a fenced code block

- **GIVEN** an open PR whose only `Closes #42` appears inside a fenced code block
- **WHEN** the helper is called for 42
- **THEN** it SHALL NOT be reported as E1

#### Scenario: A cross-repository reference

- **GIVEN** an open PR whose body has the line `Refs codex-pro#7`
- **WHEN** the helper is called for 7
- **THEN** the PR SHALL NOT be reported

#### Scenario: A PR older than the issue

- **GIVEN** a PR whose body has `Refs #50` but whose creation time is earlier than issue 50's
- **WHEN** the helper is called for 50
- **THEN** the PR SHALL NOT be reported as E1 or as E2

#### Scenario: A branch with another prefix

- **GIVEN** a remote branch `codex/119-124-install-contract` whose commits carry no `Refs #124`
- **WHEN** the helper is called for 124
- **THEN** the branch SHALL NOT be reported

##### Example: a branch that was never pushed is resumed

| branch in the clone, not on origin | verdict for its issue |
| --- | --- |
| `idd/701-stopped`, with a commit | `resume`, one E4 with `"local": true` |
| `idd/702-empty`, at the tip of the default branch | `clear` |
| `idd/703-done`, at the head commit of a merged PR | `clear` |

- **GIVEN** the branch of the row
- **WHEN** the helper is called for its issue
- **THEN** it answers as the row says; after the first is pushed it is reported once, as the remote branch

#### Scenario: The issue's Current Status names an open PR

- **GIVEN** an open PR whose body does not mention issue 387, and issue 387, by the repository's owner, whose `## Current Status` has the line `**PR**: #327`
- **WHEN** the helper is called for 387
- **THEN** PR 327 SHALL be reported as E7
- **AND** the verdict SHALL be `blocked`

##### Example: an open PR named in Current Status

PR 327 is open on the branch `idd/266-scan` and older than issue 387; 328 is open on `idd/387-scan`; 329 is open with the line `Refs #387`; 330 is merged.

| Current Status of issue 387 | issue's author | verdict and evidence |
| --- | --- | --- |
| `none yet, wait for #327 to merge`, `#330 (stacked on #327)` or `#330, then #327` after `**PR**:` | OWNER | `clear`, none; the reason names PR 327 as not counted |
| `(none) <!-- not #327 -->` or `~~#327~~ (superseded)` after `**PR**:` | OWNER | `clear`, none, and no reason |
| `**PR**: #330, #327`; `**PR**: ~~#330~~ #327` | OWNER | `blocked`, E7 |
| `PR #327`, `draft #327`, `open #327`, `` `#327` ``, `(#327)`, `（#327）` or `__#327__` after `**PR**:` | OWNER | `blocked`, E7 |
| `**PR**: #328 (stacked on #327)` | OWNER | `resume`, E7 of 328 alone; the reason names PR 327 as not counted |
| `**PR**: #327`, also with text after it, as a list item, with `：`, as `test/repo#327` or as the PR's address in `test/repo` | OWNER, MEMBER, COLLABORATOR | `blocked`, E7 |
| `**PR**: #327` | NONE, CONTRIBUTOR | `clear`, E7 with `trusted` `false`; the reason names PR 327 |
| `**PR**: #327` | cannot be read | `unknown`, E7 with `trusted` `false` |
| `**PR**: #328` | OWNER | `resume`, E7 |
| `**PR**: #329` | OWNER | `blocked`, E1 alone |
| `**PR**: #330`; `**PR**: other/repo#327`; `**PRs**: #327`; `the PR is #327` | OWNER | `clear`, none |
| no such line there; `**PR**: #327` above it, below a later `##` heading, below a quoted heading or in a fence | OWNER | `clear`, none |

---
### Requirement: A merged leftover branch SHALL NOT count as work in progress

A remote branch whose tip equals the head commit of a merged PR SHALL be classified `stale-merged` and SHALL NOT be reported as E4 or E6. The helper SHALL decide this from the merged PR's head commit and not from the branch name.

#### Scenario: A branch that survived a squash merge

- **GIVEN** issue 255 is closed, its PR was squash-merged, and `origin/idd/255-js-fewer-roundtrips` still exists with a tip that is not an ancestor of the default branch
- **WHEN** the helper is called for 255
- **THEN** that branch SHALL be classified `stale-merged` and SHALL NOT be reported as E4

#### Scenario: A branch with commits no merged PR contains

- **GIVEN** a branch `idd/300-x` whose tip is not the head commit of any merged PR
- **WHEN** the helper is called for 300
- **THEN** it SHALL be reported as E4

---
### Requirement: An issue SHALL get exactly one verdict

The helper SHALL assign each issue one of `blocked`, `resume`, `unknown` or `clear`, and SHALL list all evidence regardless of the verdict. When the verdict is not `blocked`, its reason SHALL also name every E7 whose issue's author cannot write to the repository, and every open PR that is not E1 and stands on such a `**PR**:` line where E7 does not count it, because a caller may print the verdict and the reason alone; a reason with the verdict `clear` SHALL NOT stop a caller.

- `blocked`: at least one E1, or E7 with `trusted` `true`, whose head branch is not `idd/N` or `idd/N-*`, or at least one E3 that is not excused by a reopen.
- `resume`: no blocking evidence, and an E1, or E7 with `trusted` `true`, whose head branch is `idd/N` or `idd/N-*`, or an E4.
- `unknown`: no blocking evidence, and a lookup failed or a list was truncated. A failed lookup of the pull requests of a separate code repository comes before `resume`; any other failed lookup comes after it.
- `clear`: none of the above.

An E3 SHALL NOT be blocking when the issue has a `reopened` event later than that PR's merge time; it SHALL still be listed. When both an own `idd/N-*` PR and another PR that declares the issue exist, the verdict SHALL be `blocked`.

#### Scenario: Merged PR, issue still open

- **GIVEN** a merged PR with the line `Closes #12` and issue 12 is OPEN with no later reopen
- **WHEN** the helper is called for 12
- **THEN** the verdict SHALL be `blocked`
- **AND** the evidence SHALL name the PR as E3

#### Scenario: Merged PR, issue reopened afterwards

- **GIVEN** the same PR and a `reopened` event on issue 12 dated after the PR's merge time
- **WHEN** the helper is called for 12
- **THEN** the verdict SHALL NOT be `blocked` because of that PR
- **AND** the PR SHALL still be listed

#### Scenario: The run's own PR

- **GIVEN** an open PR whose head is `idd/258-isolated-bootstrap-test-timeout` and whose body has `Refs #258`
- **WHEN** the helper is called for 258
- **THEN** the verdict SHALL be `resume`

#### Scenario: Own PR and a foreign declaring PR

- **GIVEN** the own PR of the previous scenario and another open PR from `codex/258-x` that has `Refs #258`
- **WHEN** the helper is called for 258
- **THEN** the verdict SHALL be `blocked`


<!-- @trace
source: idd-861-code-repo-pull-requests
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/check-existing-work.sh
  - plugins/issue-driven-dev/scripts/lib/issueprs.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh
-->

---
### Requirement: A failed lookup or a truncated list SHALL be reported as unknown, never as clear

When `gh` or `git ls-remote` fails, or when a PR list reaches its limit, the helper SHALL say so and SHALL NOT return `clear` for an issue it could not check completely. Calling skills SHALL print the `unknown` verdict and continue; they SHALL NOT stop on it. A calling skill that gets no output from the helper (the helper crashed or could not start) SHALL treat every issue it asked about as `unknown`; it SHALL NOT print or act on an empty verdict.

The merged PR list is read newest-created first, page by page; GitHub lists the PRs that were closed without a merge among the merged ones. The helper SHALL read it on until a page ends with a PR created strictly before the oldest issue of the call, and at least until it has seen 100 merged PRs, whose head commits tell a leftover branch. It SHALL stop earlier only in two cases: the list ends, or it reaches its limit. A PR that two pages hold SHALL count once.

A list that was not read to its end has one exception, and only this one; it SHALL NOT be extended to the open list or to any other lookup. A PR created before the issue is never reported. So when the merged list was not read to its end and the PR created earliest among those read was created strictly before the issue, what was not read SHALL NOT count as a truncated list for that issue: its verdict SHALL be decided on the evidence, and `notes` SHALL carry one line that says so. The bound is the PR's creation time, not its merge time. The exception is decided for each issue of the call separately. It SHALL NOT apply when the list read is not ordered newest-created first or a PR in it has no creation time; `errors` SHALL then say that the order was not the expected one. `truncated` SHALL be `true` whenever a list was not read to its end, and `errors` SHALL carry the line about the merged list's limit only when at least one issue of the call is not covered by the exception. That line SHALL say which limit it was and down to which day the list was read. The answer for an issue the merged list was not read whole for SHALL carry `merged_unread` with the reason, whatever its verdict is, and no other answer SHALL carry it. When a later page of the merged list cannot be read, the helper SHALL keep what it read before: the exception applies to it in the same way, and `errors` SHALL name the failed read and the day.

The open list SHALL be read page by page too, to its end or its limit. The limit is 1000 open PRs and 1000 merged ones; a caller MAY give another one from 100 to 10000 for both (`--pr-limit L`). A PR that was closed without a merge SHALL NOT count toward the limit of the merged list. That list has a second limit, which counts pages whatever is on them: 30, or three times as many as the merged PRs of the first limit fill when that is more. `limits` SHALL hold those entries of `errors` that are a limit of the helper: a list that is longer than what was read, or that is not in the order its limit relies on. Every other entry of `errors` is a read that failed, and a failed read about a single issue SHALL be there too when other evidence decides the verdict of that issue, such as who wrote an issue that names a pull request (E7). It SHALL NOT change the verdict of another issue of the same call. A caller that must not take a failed read for an answer (rest mode, capability `idd-all-rest`) tells the two apart by it.

#### Scenario: gh fails

- **GIVEN** the PR listing command exits non-zero
- **WHEN** the helper is called for issue 9
- **THEN** the verdict for 9 SHALL be `unknown`
- **AND** the JSON SHALL carry the reason

#### Scenario: The open PR list reaches its limit

- **GIVEN** the open PR listing returns exactly its limit
- **WHEN** the helper is called
- **THEN** the result SHALL carry `truncated: true`
- **AND** an issue with no evidence SHALL get `unknown`, not `clear`

#### Scenario: More open pull requests than one page holds

- **GIVEN** 116 open PRs, none of which names issue 9, which has no other evidence
- **WHEN** the helper is called for issue 9; and again with one more open PR behind them that declares it
- **THEN** the first verdict SHALL be `clear`, with `truncated: false`; the second SHALL be `blocked` (E1)

#### Scenario: The merged PR list reaches its limit and the issue is newer than the oldest PR read

- **GIVEN** the merged PR list is not read to its end, newest-created first, and the last PR read was created before issue 9
- **WHEN** the helper is called for issue 9, which has no evidence
- **THEN** the verdict for 9 SHALL be `clear`
- **AND** the result SHALL carry `truncated: true`, no error about the limit, and a note that names the issue

#### Scenario: The merged PR list reaches its limit and every PR read is newer than the issue

- **GIVEN** the merged PR list has more PRs than its limit, and every PR read was created after issue 9, the last one on 2026-10-05
- **WHEN** the helper is called for issue 9, which has no evidence
- **THEN** the verdict for 9 SHALL be `unknown`, with the reason `merged PR list reached its limit (1000); read down to 2026-10-05, older merged PRs were not checked`

#### Scenario: An issue older than the first hundred merged pull requests

- **WHEN** the helper is called for an issue that is older than every PR of the first page of the merged list
- **THEN** it SHALL read on until it has the PRs created since that issue, or until the limit

##### Example: the merged list is read down to the issue

Issue 9 was created at 2026-10-01T00:00:00Z, issue 8 at 2026-08-01T00:00:00Z.

| the merged list, newest-created first | asked about | pages read | the answer |
| --- | --- | --- | --- |
| 250 created after issue 9, then 100 created 2026-09-01 | 9 | 3 | `clear`, no error |
| 200 created after issue 9, the next one with the line `Refs #9`, then 100 created 2026-09-01 | 9 | 3 | `blocked` (E3) |
| 1100 created 2026-10-05 | 9 | 11 | `unknown`; the reason names the limit 1000 and the day 2026-10-05 |
| 1100 closed without a merge on top, created 2026-10-05, then 150 merged ones created 2026-09-01 | 9 | 14 | `clear`, no error |
| 3100 closed without a merge, created 2026-10-05 | 9 | 30 | `unknown`; the reason names the limit of 30 pages and the day 2026-10-05 |
| 60 merged and 40 closed without a merge, the last created 2026-09-01, then 200 merged ones | 9 | 2 | `clear` |
| 300 created 2026-09-01, and the second page cannot be read | 9 and 8 | 1 | 9 `clear`, 8 `unknown` with `merged_unread`; `errors` names the failed read, `limits` is empty |

- **GIVEN** the merged list of the row, and no other evidence
- **WHEN** the helper is called for the issues of the row
- **THEN** it reads that many pages and answers as the row says

#### Scenario: The helper produces no output

- **GIVEN** the helper exits non-zero without printing anything
- **WHEN** `idd-all`, `idd-all-chain`, `idd-implement` or `idd-diagnose` runs its existing-work step for issue 5
- **THEN** it SHALL print `verdict=unknown` for 5

##### Example: the merged list at its limit is bounded by the issue's creation time

Issue 9 was created at 2026-10-01T00:00:00Z and has no evidence unless the row says so. The limit is 1000.

| the merged PRs, in the order returned | verdict for 9 | errors |
| --- | --- | --- |
| 150 created 2026-09-01, merged 2026-10-05 | `clear` | none about the limit |
| three created after the issue, the first of them with the line `Refs #9`, then 97 created 2026-09-01 | `blocked` (E3) | none about the limit |
| 1100 created 2026-10-05 | `unknown` | the merged list reached its limit |
| 999 created 2026-10-05, then two created 2026-10-01T00:00:00Z | `unknown` | the merged list reached its limit |
| one created 2026-09-01 first, then 1099 created 2026-10-05 | `unknown` | the list was not ordered newest-created first |
| 1100 created 2026-09-01, called for issue 8 (created 2026-08-01) and issue 9 together | 8 `unknown`, 9 `clear` | the merged list reached its limit |

#### Scenario: a caller tells a limit from a failed read

- **WHEN** a caller needs to know whether reading again could change the answer
- **THEN** `limits` names the errors for which it could not

##### Example: a list that was cut and one that could not be read

- **GIVEN** 150 merged pull requests that were all created after issue 9, and no evidence for it
- **WHEN** the helper is called for issue 9 with `--pr-limit 100`, with `--pr-limit 1000` and without the option, and with an open list that cannot be read; and with `--pr-limit` as `99`, `10001` or `x`
- **THEN** the first answer is `unknown` with the limit in `errors` and in `limits`; the second and the third are `clear` with both empty; in the fourth `errors` names the failed read and `limits` does not; and the last three are usage errors (exit 2)

#### Scenario: a read about one issue failed

- **WHEN** what decides about one piece of evidence of an issue cannot be read
- **THEN** `errors` names it, whatever the verdict is

##### Example: the author of an issue that has work of its own

- **GIVEN** issue 387, whose Current Status names the open PR 327 of another branch, and whose author cannot be read
- **WHEN** the helper is called for it while it has no branch of its own; while `idd/387-own` is on `origin`; and together with issue 388, which has no evidence
- **THEN** the first verdict is `unknown`; the second is `resume`; in both `errors` names the read that failed, and `limits` does not; and 388 is `clear`

---
### Requirement: Starting skills SHALL act on a blocked verdict

`idd-all`, `idd-all-chain` and `idd-implement` SHALL call the helper before they start work on an issue. On `blocked`, an attended run SHALL ask the user to choose between continuing on that PR, verifying that PR with `idd-verify #N --pr P`, and ignoring it, and SHALL record an ignore as one line in the issue body. An unattended run SHALL NOT start work on that issue, SHALL continue with the rest of the batch, and SHALL add one line for the issue to the Phase 6 section `## Action items (require human review)`, with the outcome `existing PR #P` or, for E3, `already merged in PR #P -> /idd-close #N`. On `resume` the run SHALL continue on that PR or branch. `idd-implement` SHALL skip its own call when its caller passes `--existing-work-checked`.

In rest mode (capability `idd-all-rest`, an `/idd-all` without an issue) `idd-all` still calls the helper before it starts work on an issue. What differs is what it does with `resume` and with `blocked`: it starts no work on the issue, asks no question and writes no Action item. It records the issue as existing work, with the outcome and the next step for a person, and the report of the rest run lists it. The issues a rest run hands out for an open pull request it takes over (capability `idd-all-rest`, requirement "Open pull requests are handled before the issues") are the exception: `rest-queue.py next` asks the helper about them, and takes the pull request over only when the verdict is `resume` and the evidence names nothing but that pull request and its branch.

#### Scenario: Unattended batch with one blocked issue

- **GIVEN** `/idd-all #1 #2 #3` runs unattended and issue 2 has an E1 from a foreign branch
- **WHEN** the run reaches issue 2
- **THEN** no branch SHALL be created for issue 2
- **AND** issues 1 and 3 SHALL still run
- **AND** the Phase 6 Action items SHALL contain one line for issue 2 naming the PR

#### Scenario: Attended run

- **GIVEN** an attended `/idd-all #5` and a blocked verdict
- **WHEN** the helper returns
- **THEN** the run SHALL ask the user to choose between the three options before any branch is created

#### Scenario: idd-all calls idd-implement

- **WHEN** `idd-all` has already called the helper and invokes `idd-implement`
- **THEN** it SHALL pass `--existing-work-checked`
- **AND** `idd-implement` SHALL NOT call the helper again

#### Scenario: rest mode meets a blocked verdict

- **WHEN** `/idd-all` without an issue hands out an issue whose verdict is `blocked`
- **THEN** no question is asked, no branch is created, and the issue is recorded as stopped with a reason that begins with `existing work: `

##### Example: rest mode records existing work instead of acting on it

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the rest section and Step 0.5.1 are read
- **THEN** the rest section states that `verdict=resume` and `verdict=blocked` are recorded with the reason `existing work: ` without a question, and Step 0.5.1 points a rest run to the rest section

---
### Requirement: The idd-list index SHALL use the same matching rule

`scripts/pr-ref-index.py`, which builds the issue→PR index of `idd-list` Step 3.5 from the open PRs fetched once, SHALL import `scripts/lib/issuerefs.py` and SHALL NOT define a `#N` pattern of its own; neither SHALL `skills/idd-list/SKILL.md`. What the index does with a reference is a closed list, and only these three:

- **Declared** (a line outside a fenced block starts with `Refs`, `Closes`, `Fixes` or `Resolves` and holds `#N`): the PR covers the issue. Only a declared issue of the listed state SHALL get an entry in `issue_to_prs`, and only declared issues SHALL count as members of a cluster.
- **Mentioned only**: the PR SHALL NOT appear under the issue and SHALL NOT make or widen a cluster. Such pairs SHALL be reported in `mentions`, and `idd-list` SHALL print one footer line `N mention-only refs not shown` when N, the number of such pairs whose issue is in the current view, is greater than 0.
- **The PR was created before the issue**: neither of the two; the issue SHALL be named in `dropped.pr_older_than_issue`.

`idd-list` Step 2 SHALL fetch each issue's creation time for that comparison. When one of the two creation times is missing the comparison SHALL NOT be applied to that pair, the pair SHALL be counted in `time_check_skipped`, and stderr SHALL say so.

#### Scenario: A PR that only mentions an issue

- **GIVEN** an open PR whose body has the line `Refs #42` and, in another paragraph, `Follow-ups recorded, not changed: #43, #44`
- **WHEN** the index is built for a listing that holds 42, 43 and 44
- **THEN** only 42 SHALL have that PR in `issue_to_prs`
- **AND** the PR SHALL NOT be a cluster

#### Scenario: A cross-repository reference

- **GIVEN** an open PR whose body is `Fixes codex-pro#7 upstream`
- **WHEN** the index is built for a listing that holds 7
- **THEN** 7 SHALL have no entry in `issue_to_prs` and none in `mentions`

##### Example: the index and the helper split the same PR bodies the same way

Every issue is OPEN and was created at 2026-10-01; every PR is open and was created later unless the row says otherwise.

| PR body | in `issue_to_prs` (helper: E1) | in `mentions` (helper: E2) |
| --- | --- | --- |
| `Fixes codex-pro#7 upstream` | none | none |
| `see PsychQuant/foo#12` | none | none |
| `Refs #42`, then a paragraph `Follow-ups recorded, not changed: #43, #44` | 42 | 43, 44 |
| `Refs #45`, then a `~~~` block holding `Refs #46` | 45 | 46 |
| `refs #51`, `CLOSES #52`, `Fixes: #53`, `  Resolves #54`, one per line | 51, 52, 53, 54 (one cluster) | none |
| `- Closes #61` | none | 61 |
| `Refs #60`, PR created 2026-09-01 | none (`dropped.pr_older_than_issue` holds 60) | none |

- **GIVEN** the PR bodies of the table
- **WHEN** `pr-ref-index.py` and `check-existing-work.sh --skip-branches` both read them
- **THEN** for every issue the PRs in `issue_to_prs` equal the helper's E1 evidence and the PRs in `mentions` equal its E2 evidence

<!-- @trace
source: idd-368-one-matching-rule
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/lib/issuerefs.py
  - plugins/issue-driven-dev/scripts/check-existing-work.sh
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/skills/idd-list/SKILL.md
  - plugins/issue-driven-dev/scripts/pr-ref-index.py
tests:
  - plugins/issue-driven-dev/scripts/tests/pr-ref-index/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-refs/test.sh
-->

---
### Requirement: The helper can take the state and creation time of issues from a listing

`check-existing-work.sh` SHALL accept `--issues-file F` before the repository argument, where F is a JSON array of issue objects a caller has already listed. For an issue number whose entry in F carries both a state (`OPEN` or `CLOSED`, any letter case) and a creation time (`createdAt`), the helper SHALL use those two values and SHALL NOT read the issue again; any other number SHALL be read as without the flag. With the flag the issue numbers MAY be left out: the helper SHALL then answer for every entry of F whose state is `OPEN`, and when F holds none it SHALL print an answer without issues, exit 0 and fetch no PR list. A file that cannot be read, is not JSON, or is not an array of objects SHALL be a usage error (exit 2). The matching, the evidence kinds and the verdicts SHALL be the same with and without the flag, with one exception: E7 is not looked for in an issue whose state and creation time came from F, because a listing does not say whether the issue's author can write.

#### Scenario: A listing of twenty open issues

- **WHEN** a caller that has already fetched twenty open issues with their creation times calls the helper once with `--issues-file` and no issue number
- **THEN** the helper SHALL fetch the open PR list and the merged PR list once each
- **AND** it SHALL NOT read any of the twenty issues again

##### Example: issue metadata from a listing gives the same answer without a read per issue

The file lists #12 and #14 as OPEN with a creation time, #16 as CLOSED, and #17 as OPEN without a creation time. A merged PR has the line `Closes #12`.

| Call | Issues in the answer | Issues read one by one |
| --- | --- | --- |
| `--issues-file F`, no number | 12, 14, 17 | 17 |
| `--issues-file F 12 18` | 12, 18 | 18 |
| no flag, `12 14 17` | 12, 14, 17 | 12, 14, 17 |
| `--issues-file` of a file that only lists a CLOSED issue, no number | none, exit 0, no PR list fetched | none |

- **GIVEN** the file and the PR of the text above
- **WHEN** the helper is called as in the first and as in the third row
- **THEN** both answers hold the same verdict and evidence for 12, 14 and 17, and #12 has the merged PR as E3


<!-- @trace
source: idd-581-list-sees-merged-work
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/pr-ref-index.py
  - plugins/issue-driven-dev/skills/idd-list/SKILL.md
  - plugins/issue-driven-dev/scripts/check-existing-work.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-list-merged-work/test.sh
-->

---
### Requirement: idd-list SHALL show an open issue that a merged PR already declares

`idd-list` SHALL ask the helper, in one call for the whole listing with `--skip-branches` and `--issues-file`, about the open issues it lists, and SHALL NOT match merged PRs with a pattern of its own. `scripts/pr-ref-index.py` SHALL copy the answer into its output: `merged` names, for each open issue, the merged PRs that are E3 evidence not excused by a later reopen, and `merged_lookup` carries a status and the issues the helper could not answer for. The status SHALL be one of `ok`, `not-run` (no answer was handed over), `unreadable` (the answer is missing, empty or not the helper's JSON) and `not-applicable` (a listing of closed issues); an open issue the answer leaves out SHALL count as unknown, never as clear. Whether the merged PRs were read is its own question, and it is answered for each issue: an open issue without a merged declaring PR SHALL count as unknown when the helper says that the merged list was not read whole for it (`merged_unread`), also when an open PR settled its verdict at `blocked`, and SHALL NOT count as unknown because of another issue of the listing. A listing of closed issues SHALL NOT call the helper.

What the listing shows is a closed list of three rows:

- An issue in `merged` whose group is actionable or undiagnosed, whose phase is not `tracking` and which no open PR declares SHALL be listed under the actionable group with the next step `/idd-close #N` and the note `already merged in PR #P`; it SHALL NOT be offered a diagnose or implement command.
- Any other issue in `merged` SHALL keep its row as it is, with the note `already merged in PR #P` added and no further command.
- When the lookup is incomplete (`merged_lookup.unknown` is not empty, or the status is `not-run` or `unreadable`) the suggestions SHALL stay as they are and the footer SHALL print the reason.

#### Scenario: The work of an open issue was merged

- **GIVEN** an open issue 12 without a Diagnosis, and a merged PR 30 with the line `Closes #12`
- **WHEN** `/idd-list` lists issue 12
- **THEN** its next step SHALL be `/idd-close #12` with the note `already merged in PR #30`
- **AND** it SHALL NOT be `/idd-diagnose #12`

#### Scenario: The merged PR list failed and an open PR declares the issue

- **GIVEN** an open PR declares issue 15, so the helper answers `blocked` for it, and the merged PR list failed
- **WHEN** `/idd-list` lists issue 15
- **THEN** the footer SHALL name issue 15 among the issues whose merged-PR lookup is incomplete

#### Scenario: The merged PR list was read for some of the issues

- **WHEN** the merged list was not read to its end, because a later page failed or a limit was reached
- **THEN** only the issues that what was not read could matter for are named as incomplete

##### Example: a later page that cannot be read

- **GIVEN** 100 merged PRs on the first page, all created 2026-10-03, one of them with the line `Closes #24`; a second page that cannot be read; issue 21 created 2026-10-04; issues 22, 23 and 24 created 2026-10-01; and an open PR that declares issue 23
- **WHEN** the helper is called for the listing and `pr-ref-index.py` gets its answer
- **THEN** `merged` names issue 24, `merged_lookup.unknown` names 22 and 23 with a reason that ends in `(read down to 2026-10-03)`, and 21 is not named

#### Scenario: The merged PR list could not be read

- **GIVEN** the helper answers `unknown` for issue 12 because the merged PR list failed
- **WHEN** `/idd-list` lists issue 12
- **THEN** the suggestion for 12 SHALL be the one it gets without the lookup
- **AND** the footer SHALL name issue 12 and the reason

##### Example: the listing names the merged PR the helper names

Issues 12 to 15 are OPEN. Merged PRs: 30 `Closes #12`; 31 `Refs #13`, and #13 was reopened after it merged; 33 `Fixes #15`; 34 mentions #14 in a sentence. Open PR 32 has `Refs #15`.

| Issue | `merged` | The helper asked directly (`/idd-all`) |
| --- | --- | --- |
| 12 | PR 30 | E3 PR 30, verdict `blocked` |
| 13 | none | E3 PR 31, excused |
| 14 | none | no E3 |
| 15 | PR 33 (and its row keeps open PR 32) | E3 PR 33 |

- **GIVEN** the issues and PRs of the text above
- **WHEN** the Step 3.5 block of the skill runs, and the helper is called with the four numbers as arguments
- **THEN** for every issue the PRs in `merged` equal the helper's E3 evidence that is not excused


<!-- @trace
source: idd-581-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/target-place.py
  - plugins/issue-driven-dev/references/north-star-tracker.md
  - plugins/issue-driven-dev/scripts/lib/issuerefs.py
  - plugins/issue-driven-dev/scripts/issue-last.py
  - plugins/issue-driven-dev/scripts/lib/heading_keep.py
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/references/issue-last.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/references/milestone-first-tracking.md
  - plugins/issue-driven-dev/scripts/routing-record.py
  - plugins/issue-driven-dev/scripts/run-log-local.sh
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/scripts/issue-ref.py
  - plugins/issue-driven-dev/scripts/pr-ref-index.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/issue-last/test.sh
  - plugins/issue-driven-dev/scripts/tests/multi-finding-third-party/test.sh
  - plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh
  - plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-routing-record/test.sh
  - plugins/issue-driven-dev/scripts/tests/target-place/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-refs/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-list-merged-work/test.sh
-->

---
### Requirement: A commit lookup for an issue SHALL use the bounded pattern

A step that looks for the commits that reference issue N SHALL run `git log -E --grep` with the pattern that `scripts/issue-ref.py --repo OWNER/REPO N` prints, where `OWNER/REPO` is the repository the issue lives in. The pattern is the rule of `scripts/lib/issuerefs.py` as a POSIX extended expression. On any line of the message it takes one of these two forms, and no third:

- `#N`, with nothing of A-Z, a-z, 0-9, `_`, `/` or `-` right before `#`;
- `OWNER/REPO#N` of that repository, in any letter case, with nothing of A-Z, a-z, 0-9, `_`, `.`, `/` or `-` right before `OWNER`.

In both no digit follows N. `#N` with any other repository in front is another issue. Without `--repo` the script SHALL print the pattern of `#N` alone. The options of the script SHALL come before N, in any order.

`scripts/issue-ref.py` SHALL refuse anything that is not an issue number (1 to 9 digits, no leading zero) and a value of `--repo` that does not name a repository, the empty one included, with exit 2 and nothing on stdout. Its message SHALL NOT show a refused value of `--repo`, which can be a URL with a credential in it. `HOST/OWNER/REPO` names `OWNER/REPO`. The blocks of `idd-close` Step 1 and Step 1.6, `idd-update` Step 3 and `idd-issue` Step 4.8 take `OWNER/REPO` only: `scripts/block-values.py` checks their values first, and with a host in front they stop and say so. A step SHALL NOT run the lookup when the pattern could not be built, since an empty `--grep` matches every commit, and SHALL NOT go on with the pattern of `#N` alone when it does not know the repository. One call is made without a repository, `scripts/marketplace-members.py` without `--github-repo` (capability `distribution-detection`); no step makes it.

Only the name that is passed counts. `idd-verify` Step 0.5 and `idd-report`, which take the repository's current name for a search (capability `repo-current-name`), SHALL take it before they look up the commits. When that gives them a new name, a commit with the old name in front is not found, whenever it was made: they do not search a second time under another name. Only `idd-reorganize` Step 2 looks under more than one: `scripts/reorganize-downstream.py` SHALL take one pattern for each name it has for the repository, the current one, the one that was given and the one of `origin` (capability `cloud-session-runtime`). `idd-issue` Step 4.8 lists the commits made since the umbrella issue was created: it SHALL read that date from the repository the issue lives in, and SHALL stop when it gets no date.

The steps are this closed list: `idd-update` Step 3, `idd-close` Step 1, Step 1.6 (with `scripts/close-final-state.py`, which reads its pattern as an extended expression), Step 4.5, its summaries of a cluster close and its Step 2 draft of `--retroactive`, `idd-issue` Step 4.8, `idd-verify` Step 0.5, the evidence check of a reply by `idd-comment`, the report of `idd-all-chain`, `idd-report`, `idd-reorganize` Step 2 (by `scripts/reorganize-downstream.py`), and `scripts/marketplace-members.py`, `scripts/ic-stale.py` and `scripts/no-repo-change.py`, which take the same pattern from the module. No step of the list is exempt. Other programs tell the commits of an issue apart by rules of their own, among them evidence E6 of `scripts/check-existing-work.sh`, `scripts/rest-queue.py`, `scripts/release-scope.py`, `scripts/close-stage.py`, `scripts/spec-change.py`, `scripts/run-route.sh` and `scripts/take-branch.sh`; this requirement does not say which commits they count.

The check of `idd-verify` that a PR refs the issue SHALL compare whole lines of the PR's `#N` list. When `idd-verify` is given no input it SHALL NOT turn a count of matches into a range: `scripts/issue-ref.py --range --base <default branch> --repo OWNER/REPO N` SHALL print `HEAD~K..HEAD` only when the commits of that range are exactly the K commits that reference the issue, SHALL print nothing (exit 0) when no commit references it, and SHALL exit 3 with nothing on stdout when they are not the last commits of HEAD; `idd-verify` SHALL then stop and ask for `--commits`, `--since` or `--branch`.

#### Scenario: Another issue's commit came last

- **WHEN** a branch has a commit that references `#10` and, after it, one that references only `#107`, and `idd-verify #10` runs without an input
- **THEN** `issue-ref.py --range` exits 3, no range is reviewed, and the user is asked to name the input

#### Scenario: An earlier commit names the issue with its repository in front

- **WHEN** the last commits of a branch are about issue 10 of `acme/my.repo`, some of them name it `acme/my.repo#10`, and `idd-verify #10` runs without an input
- **THEN** all of them are in the range that is reviewed

##### Example: the range of a branch that uses both forms

| The commits after the default branch, oldest first | Range |
| --- | --- |
| `fix: one (acme/my.repo#10)`, `fix: two (#10)` | `HEAD~2..HEAD` |
| `fix: one (acme/my.repo#10)`, `fix: two (Acme/My.Repo#10)` | `HEAD~2..HEAD` |
| `fix: one (acme/my.repo#10)`, `later (other/my.repo#10)` | none, exit 3 |

#### Scenario: The repository was renamed

- **WHEN** the configured name is the one the repository had before it was renamed, commits name issue 7 with the current name in front, and `idd-verify #7` runs without an input or `idd-report` lists the commits of the issue
- **THEN** those commits are found

##### Example: the commits of an issue after a rename

- **GIVEN** a repository renamed from `o/old` to `n/new`, `o/old` as the configured name, and the commits `fix: one (n/new#7)` and `fix: two (#7)` after the default branch
- **WHEN** the lines of `idd-verify` Step 0.5 and of `idd-report` that look up the commits run as written
- **THEN** the range of `idd-verify` is `HEAD~2..HEAD`, and `idd-report` lists both commits

#### Scenario: A smaller issue number

- **WHEN** a repository has commits that reference `#10`, `#107` and `#10` of another repository, and a step looks up the commits of issue 10
- **THEN** it finds the commit that references `#10` and neither of the others

##### Example: which commits reference issue 10

| Commit message | Found for issue 10 |
| --- | --- |
| `fix: the parser (#10)` | yes |
| `Refs #10 in a subject` | yes |
| `#10 at the start` | yes |
| `ends with #10.` | yes |
| a message with `Refs #10` on a later line | yes |
| `bestASR #107 unrelated` | no |
| `x#100 glued` | no |
| `cross-repo PsychQuant/other#10 mention` | no |
| `another repo#10 mention` | no |
| `a different issue #1000` | no |

#### Scenario: The issue's own repository is written in front

- **WHEN** a repository has commits that name issue 20 as `acme/my.repo#20`, the issue lives in `acme/my.repo`, and a step looks up the commits of issue 20
- **THEN** it finds them and the ones that say `#20`, and none that names another repository or another issue

##### Example: which commits reference issue 20 of acme/my.repo

| Commit message | Found with `--repo acme/my.repo` | Found without `--repo` |
| --- | --- | --- |
| `the full form (acme/my.repo#20)` | yes | no |
| `other letter case (Acme/My.Repo#20)` | yes | no |
| `acme/my.repo#20 at the start` | yes | no |
| a message with `Refs acme/my.repo#20` on a later line | yes | no |
| `the short form (#20)` | yes | yes |
| `another owner (other/my.repo#20)` | no | no |
| `another name (acme/myXrepo#20)` | no | no |
| `a longer owner (x-acme/my.repo#20)` | no | no |
| `a longer path (github.com/acme/my.repo#20)` | no | no |
| `a dot in front (.acme/my.repo#20)` | no | no |
| `a longer number (acme/my.repo#200)` | no | no |
| `the name alone (my.repo#20)` | no | no |

##### Example: what issue-ref.py takes as a repository

| `--repo` | Result |
| --- | --- |
| `acme/my.repo` | the pattern |
| `github.com/acme/my.repo` | the same pattern |
| nothing after it, an empty value, `acme`, `a/b/c/d`, `a b/c`, `acme/..`, or `--repo` twice | exit 2, nothing on stdout |
| a URL with a credential in it | exit 2, nothing on stdout, and the message does not show the value |

#### Scenario: idd-close does not know the repository

- **WHEN** the block of `idd-close` Step 1 or Step 1.6 runs with a repository that was not filled in, or with one that has its host in front
- **THEN** it stops before it searches the history, and says what is wrong with the repository

#### Scenario: The umbrella issue lives in another repository than the code

- **WHEN** the block of `idd-issue` Step 4.8 runs for issue 42 of `o/r` in a clone of another repository
- **THEN** the date is the one of issue 42 of `o/r`
- **AND** when `gh` gives no date, the block stops before it searches the history


<!-- @trace
source: idd-993-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/lib/issuerefs.py
  - plugins/issue-driven-dev/scripts/issue-ref.py
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/scripts/ic-stale.py
  - plugins/issue-driven-dev/scripts/no-repo-change.py
  - plugins/issue-driven-dev/scripts/reorganize-downstream.py
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-report/SKILL.md
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/references/batch-and-cluster.md
  - plugins/issue-driven-dev/references/usecase-routing.md
  - plugins/issue-driven-dev/references/external-agent-delegation.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - docs/commands.md
tests:
  - plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-cloud/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/test.sh
  - plugins/issue-driven-dev/scripts/tests/reorganize-cloud/test.sh
-->

---
### Requirement: idd-diagnose SHALL report existing work and SHALL NOT stop on it

`idd-diagnose` SHALL call the helper and write the evidence into the Diagnosis under a heading `### Existing work`, including the `unknown` case and the `(none)` case. It SHALL NOT refuse or stop because of any verdict.

#### Scenario: Diagnose on an issue with a declaring PR

- **GIVEN** an issue with an E1
- **WHEN** `/idd-diagnose #N` runs
- **THEN** the Diagnosis SHALL contain `### Existing work` naming the PR
- **AND** the diagnosis SHALL still be posted

---
### Requirement: A clone without a remote is not fetched

When `git remote` lists no remote in `--cwd` and `--skip-branches` is not given, `check-existing-work.sh` SHALL NOT run `git fetch` and SHALL NOT add an error for it, nor for a default branch it cannot determine; it SHALL add a `notes` entry that says the clone has no remote. It SHALL still read the clone's own `idd/N` and `idd/N-*` branches, and SHALL compare them with the local branch that has the name of the default branch; when GitHub does not name it, with the local `main`, else `master`.

#### Scenario: a new issue in a repository without a remote

- **GIVEN** a code repository without a remote, and an issue nobody has worked on
- **WHEN** an unattended run asks whether work exists
- **THEN** the verdict is `clear`, and the final report has no Action item about the lookup

##### Example: a clone without a remote

| in the clone | verdict |
| --- | --- |
| nothing about the issue | `clear`, no error, `notes` says there is no remote |
| a branch `idd/62-x` with a commit that is not on the local `main` | `resume` |
| the same branch, merged into the local `main` | `clear` |
| the same, and GitHub does not name the default branch | not `resume`: `unknown`, because the lookup on GitHub failed |

---
### Requirement: idd-close SHALL use the same evidence for its open-PR gate

`idd-close` Step 1.5 SHALL obtain the open PRs that reference the issue from the helper and not from a pattern of its own. The gate SHALL stay as it is: it SHALL refuse to close while any open PR references the issue, whether the evidence is E1 or E2 and whether the PR is the run's own or another's. It SHALL refuse to close, and say why, when the open PR list could not be fetched or reached its limit, or when the helper could not read the issue itself (PRs are matched against the issue's creation time, so an unread issue has no evidence at all), because a closing summary, once posted, notifies everyone watching the issue and cannot be withdrawn (the close itself can be reopened) and an unknown SHALL NOT be read as none. Evidence of a separate code repository (an entry with `repo`) SHALL be left out here and in Step 4.5: `scripts/issue-prs.py` answers for that repository. Step 1.55 SHALL keep its own matching.

#### Scenario: Close with an open PR that only mentions the issue

- **GIVEN** an open PR that mentions `#N` without declaring it
- **WHEN** `/idd-close #N` runs
- **THEN** it SHALL refuse to close, as it does today

#### Scenario: Close with the run's own unmerged PR

- **GIVEN** an open PR from `idd/N-x` that declares `#N`
- **WHEN** `/idd-close #N` runs
- **THEN** it SHALL refuse to close

#### Scenario: The open PR list cannot be fetched

- **GIVEN** the helper reports that `gh pr list --state open` failed
- **WHEN** `/idd-close #N` runs
- **THEN** it SHALL refuse to close and print the reason

#### Scenario: The issue itself cannot be read

- **GIVEN** the helper reports that `gh issue view N` failed
- **AND** an open PR declares `#N`
- **WHEN** `/idd-close #N` runs
- **THEN** it SHALL refuse to close and print the reason


<!-- @trace
source: idd-861-code-repo-pull-requests
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/check-existing-work.sh
  - plugins/issue-driven-dev/scripts/lib/issueprs.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh
-->

---
### Requirement: The helper can skip the branch lookup

`check-existing-work.sh` SHALL accept `--skip-branches` before the repository argument. With it, the helper SHALL NOT run `git fetch` or list remote-tracking or local branches in `--cwd`, SHALL treat the clone as having no branches, SHALL NOT look up the default branch (it asks neither GitHub nor `refs/remotes/origin/HEAD`, a remote-tracking ref; with no branches to compare it is not needed, so no default-branch error is added), SHALL NOT add a `git fetch failed` error, and SHALL add a top-level `notes` list that says the branch lookup was skipped. The PR lookups on the repository argument SHALL run as without the flag, and their failures and limits SHALL be reported as before. Without the flag, in a clone that has a remote, the helper's output SHALL be as before, without a `notes` field about the branch lookup; a clone without any remote is the subject of requirement "A clone without a remote is not fetched".

`idd-close` Step 1.5 SHALL pass `--skip-branches` only when `spec-change.py archive-ref` prints `local` for its working directory (requirement "A repository without a remote can opt into its local default branch" of `spec-on-every-issue`), and SHALL then print that the branch lookup was skipped and that the open PRs were checked on the issue's repository. The open-PR gate itself is unchanged.

#### Scenario: idd-close in a repository opted into its local branch

- **GIVEN** the working directory of `/idd-close` is a repository without a remote, opted into its local branch
- **WHEN** Step 1.5 runs
- **THEN** it calls the helper with `--skip-branches`, prints that the branch lookup was skipped, and still refuses to close while an open PR on the issue's repository references the issue

##### Example: the branch lookup can be skipped

| Clone | Flag | `git fetch` run | `errors` | `notes` | An open PR declaring the issue |
| --- | --- | --- | --- | --- | --- |
| has an `origin` that cannot be fetched | none | yes | has `git fetch failed` | absent | reported as E1 |
| has no remote | `--skip-branches` | no | no `git fetch failed` | says the branch lookup was skipped | reported as E1 |
| has no remote, the open PR list fails | `--skip-branches` | no | has the PR list failure | says the branch lookup was skipped | verdict `unknown` |
| has an `origin` and its `origin/HEAD`; `gh repo view` fails | `--skip-branches` | no | no default-branch error | says the branch lookup was skipped | none open; `origin/HEAD` is not read |

---
### Requirement: The lookup reads the pull requests of a separate code repository

When `origin` of `--cwd` is another repository on github.com than the one the issue lives in (`place` of `scripts/lib/issueprs.py`), the helper SHALL also read that repository's open and merged pull requests through that module, once per call and not once per issue. Only the full form `OWNER/REPO#N` of the issue's repository counts there; a bare `#N` is that repository's own number. A pull request that declares the issue is E1 or, merged with the issue still open, E3 (excused by a later reopen as before); one that only mentions it is E2. Such an entry SHALL carry `repo`, and its `ref` SHALL be `PR <that repository>#<number>`.

The branches are read from `origin`, so in this case the default branch they are compared with, and the merged pull requests whose head commit makes a branch a leftover, SHALL be that repository's (the issue repository's merged heads count as well). A merged pull request counts for this whenever it was created, also before the issue: the head commits of every merged one on the pages that were read.

The open and the merged list SHALL be read each by itself: what one holds SHALL count when the other could not be read. When one of them could not be read, or not whole, an issue without blocking evidence SHALL get `unknown`, also when a branch would give `resume`: a pull request that blocks may be among those not read. The evidence SHALL still be listed, and evidence that blocks SHALL still give `blocked`. Whether a list was read whole is judged for each issue of the call: both lists are read newest-created first down to the oldest issue of the call, so a list that stopped at its limit was read whole for an issue created strictly after the oldest PR it holds, as when that issue is asked about alone; `errors` and `limits` SHALL name such a list only when it was not whole for at least one issue. When `origin` is on another host its pull requests SHALL NOT be read, and `notes` SHALL say so. With `--skip-branches`, `origin` SHALL NOT be looked at.

#### Scenario: a second run on an issue whose pull request is open in the code repository

- **GIVEN** an issue in `o/tracker`, a clone whose `origin` is `o/app`, and an open pull request in `o/app` with the line `Refs o/tracker#11`
- **WHEN** the helper is called for `o/tracker` and 11
- **THEN** the verdict is `blocked` with that pull request as E1

##### Example: the pull requests of a separate code repository

| pull request in the code repository | verdict | evidence |
| --- | --- | --- |
| open, `Refs test/repo#11` | `blocked` | E1, with `repo` |
| open, `Refs #12` | `clear` for 12 | none |
| open, `see test/repo#13` | `clear` | E2 |
| open, declares 14, created before the issue | `clear` | none |
| merged, `Closes Test/Repo#15`, issue open | `blocked` | E3 |

- **AND** one call for these five issues reads the open list and the merged list of that repository once each

##### Example: the branches of a separate code repository are judged by that repository

- **GIVEN** the default branch of the issue's repository is `main` and that of the code repository is `trunk`

| case | verdict | evidence |
| --- | --- | --- |
| a local `idd/11` that `origin/trunk` contains | `clear` | none |
| `origin/idd/11` with a commit of its own | `resume` | E4 |
| the same, and the code repository's open list cannot be read | `unknown`, with that reason | E4 |
| the same, and a merged pull request of the code repository declares it | `blocked` | E3, E4 |
| an open one there declares it, and the merged list cannot be read | `blocked` | E1, E4 |
| the open list cannot be read, and an open pull request in the issue's repository declares it | `blocked` | E1, E4 |
| the branch was squash-merged there and the issue reopened | `clear` | E3, excused |
| the branch was squash-merged there before the issue was created | `clear` | none |

##### Example: a list of the code repository that is cut

- **GIVEN** 1100 open pull requests in the code repository, all created 2026-09-01, issue 8 created 2026-08-01 and issue 9 created 2026-10-01
- **WHEN** the helper is called for 8 and 9, and for 9 alone
- **THEN** 8 is `unknown` with the reason that the list was not read whole; 9 is `clear` in both calls; and `errors` and `limits` name the list once in the first call and are empty in the second

<!-- @trace
source: idd-861-fix1
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/check-existing-work.sh
  - plugins/issue-driven-dev/scripts/lib/issueprs.py
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh
-->

---
### Requirement: idd-update SHALL keep the lines that name a pull request

When `idd-update` rebuilds `## Current Status`, the new block SHALL hold every `**PR**:` line of the old one that E7 reads, verbatim and above the first `###` section, because the lookup before work starts reads it there and every later skill rebuilds the block. It SHALL NOT change, add or remove such a line by its own judgement.

#### Scenario: Current Status is rebuilt after a PR was named in it

- **GIVEN** an issue whose `## Current Status` has the line `**PR**: #327`
- **WHEN** `/idd-diagnose` runs and updates the issue's Current Status
- **THEN** the new block SHALL have the same line, and the next lookup SHALL still report PR 327 as E7

##### Example: what an update does with the **PR** lines

| old Current Status | new Current Status |
| --- | --- |
| `**PR**: #328 (stacked on #327) <!-- ours -->` | the same line, with the text and the comment after it |
| two `**PR**:` lines | both, unchanged |
| no such line | none |

---
### Requirement: No pull request is missed when one leaves a list while it is read

A pull request that leaves a list between the reads of two pages (a closed one is reopened, an open one is closed) moves those behind it up. The helper SHALL read the open and the merged list of the issue's repository, and those of a separate code repository, so that every page begins at or before the last pull request that was read. When a page holds none that was read before, the helper SHALL NOT use it; it SHALL go back and read again from further up. When that did not help three times, the list SHALL count as one whose next page could not be read: `errors` SHALL say that the list changed while it was read, `limits` SHALL NOT, and what was read before stays.

#### Scenario: a row leaves a list between two pages

- **WHEN** pull requests leave a list after its first page was read
- **THEN** the helper reads those that moved up, or says that it could not read the list

##### Example: what is read when rows leave the list

Issue 9 was created at 2026-10-01T00:00:00Z. PR 77 has the line `Refs #9` and is the 101st of its list.

| the list | what leaves it after the first page was read | the answer for issue 9 |
| --- | --- | --- |
| merged | 1, 2 or 40 of the first page, once | `blocked` (E3, PR 77), no error |
| open, with `--pr-limit 1000` | 2 of the first page, once | `blocked` (E1, PR 77), no error |
| open, of the separate code repository | 2 of the first page, once | `blocked` (E1, PR 77, one entry), no error |
| merged, 1000 PRs without PR 77 | 90 more before every read | `unknown`; `errors` says that the list changed while it was read, `limits` is empty; an issue created 2026-11-01 is `clear` |

- **GIVEN** the list of the row, and no other evidence
- **WHEN** the helper is called for issue 9
- **THEN** it answers as the row says

---
### Requirement: A read about one issue decides about that issue only

When the helper is asked about several issues and a read that is about one of them fails (the issue itself, or the events that say whether it was reopened), it SHALL answer for that issue as if it had been asked about it alone, and SHALL answer for every other issue of the call as if the read had not been made. `errors` SHALL name the failed read. An answer about an issue that gives no creation time, and events that cannot be parsed, SHALL count as a read that failed. The entry of a merged pull request (E3) for whose issue the events could not be read SHALL carry `events_unread` as `true`: it blocks only because nothing says that the issue was reopened. A failure of a read the whole call shares (the first page of a pull request list, the fetch, the default branch) SHALL still leave every issue without blocking evidence at `unknown` or `resume`. The helper MAY read several issues at the same time.

#### Scenario: one issue of a call cannot be read

- **WHEN** a caller asks about several issues and one of them cannot be read
- **THEN** that one is `unknown`, and the others get the answer they get without it

##### Example: one read that fails among several issues

| the call | what fails | the verdicts | `errors` |
| --- | --- | --- | --- |
| 2 1 3 | reading issue 2 | 2 `unknown`, 1 and 3 `clear` | the read of issue 2; `limits` is empty |
| 2 1 | the answer for issue 2 has no creation time | 2 `unknown`, 1 `clear` | the read of issue 2 |
| 3 1 | reading the events of issue 3, which a merged pull request declares | 3 `blocked`, its entry with `events_unread`, 1 `clear` | the read of the events |

- **GIVEN** open issues without other evidence
- **WHEN** the helper is called as in the row
- **THEN** it answers as the row says
