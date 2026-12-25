## MODIFIED Requirements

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
### Requirement: A failed lookup or a truncated list SHALL be reported as unknown, never as clear

When `gh` or `git ls-remote` fails, or when a PR list reaches its limit, the helper SHALL say so and SHALL NOT return `clear` for an issue it could not check completely. Calling skills SHALL print the `unknown` verdict and continue; they SHALL NOT stop on it. A calling skill that gets no output from the helper (the helper crashed or could not start) SHALL treat every issue it asked about as `unknown`; it SHALL NOT print or act on an empty verdict.

A list at its limit has one exception, and only this one; it SHALL NOT be extended to the open list or to any other lookup. The merged PR list is read newest-created first, and a PR created before the issue is never reported. So when the merged list reaches its limit and the PR created earliest among those read was created strictly before the issue, the cut SHALL NOT count as a truncated list for that issue: its verdict SHALL be decided on the evidence, and `notes` SHALL carry one line that says so. The bound is the PR's creation time, not its merge time. The exception is decided for each issue of the call separately. It SHALL NOT apply when the list read is not ordered newest-created first or a PR in it has no creation time; `errors` SHALL then say that the order was not the expected one. `truncated` SHALL stay `true` whenever a list reached its limit, and `errors` SHALL carry the line about the merged list's limit only when at least one issue of the call is not covered by the exception.

The limit is 100 for each list; a caller MAY give another one from 100 to 10000 (`--pr-limit L`). `limits` SHALL hold those entries of `errors` that are a limit of the helper: a list that is longer than what was read, or that is not in the order its limit relies on. Every other entry of `errors` is a read that failed. A caller that must not take a failed read for an answer (rest mode, capability `idd-all-rest`) tells the two apart by it.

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

#### Scenario: The merged PR list reaches its limit and the issue is newer than the oldest PR read

- **GIVEN** the merged PR listing returns exactly its limit, newest-created first, and the last PR in it was created before issue 9
- **WHEN** the helper is called for issue 9, which has no evidence
- **THEN** the verdict for 9 SHALL be `clear`
- **AND** the result SHALL carry `truncated: true`, no error about the limit, and a note that names the issue

#### Scenario: The merged PR list reaches its limit and every PR read is newer than the issue

- **GIVEN** the merged PR listing returns exactly its limit and every PR in it was created after issue 9
- **WHEN** the helper is called for issue 9, which has no evidence
- **THEN** the verdict for 9 SHALL be `unknown`, with the reason `merged PR list reached its limit (100); older merged PRs were not checked`

#### Scenario: The helper produces no output

- **GIVEN** the helper exits non-zero without printing anything
- **WHEN** `idd-all`, `idd-all-chain`, `idd-implement` or `idd-diagnose` runs its existing-work step for issue 5
- **THEN** it SHALL print `verdict=unknown` for 5

##### Example: the merged list at its limit is bounded by the issue's creation time

Issue 9 was created at 2026-10-01T00:00:00Z and has no evidence unless the row says so. The merged list holds 100 PRs.

| the 100 merged PRs read, in the order returned | verdict for 9 | errors |
| --- | --- | --- |
| all created 2026-09-01, merged 2026-10-05 | `clear` | none about the limit |
| three created after the issue, the first of them with the line `Refs #9`, then 97 created 2026-09-01 | `blocked` (E3) | none about the limit |
| all created 2026-10-05 | `unknown` | the merged list reached its limit |
| 99 created 2026-10-05, the last created 2026-10-01T00:00:00Z | `unknown` | the merged list reached its limit |
| one created 2026-09-01 first, then 99 created 2026-10-05 | `unknown` | the list was not ordered newest-created first |
| all created 2026-09-01, called for issue 8 (created 2026-08-01) and issue 9 together | 8 `unknown`, 9 `clear` | the merged list reached its limit |

#### Scenario: a caller tells a limit from a failed read

- **WHEN** a caller needs to know whether reading again could change the answer
- **THEN** `limits` names the errors for which it could not

##### Example: a list that was cut and one that could not be read

- **GIVEN** 150 merged pull requests that were all created after issue 9, and no evidence for it
- **WHEN** the helper is called for issue 9 without `--pr-limit`, with `--pr-limit 1000`, and with an open list that cannot be read; and with `--pr-limit` as `99`, `10001` or `x`
- **THEN** the first answer is `unknown` with the limit in `errors` and in `limits`; the second is `clear` with both empty; in the third `errors` names the failed read and `limits` does not; and the last three are usage errors (exit 2)
