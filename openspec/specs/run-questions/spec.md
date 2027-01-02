# run-questions Specification

## Purpose

Defines how a run of `/idd-all` asks a person: the questions are printed and recorded, the run goes on without an answer, waits once where an answer is needed, and never takes silence for consent (#918). The program is `scripts/run-questions.py`; the text the skills follow is `references/run-questions.md`.

## Requirements

### Requirement: A run prints its questions and goes on

A run of `/idd-all`, on the PR path and on direct-commit, locally and in a cloud session, SHALL keep one question list, which `run-questions.py begin` starts before the first question and `end` closes after the report and on every early stop. Every issue of a rest run and of a batch SHALL use the list of the whole run. A sub-run with `--in-chain` and a skill a person runs by itself have no list, and this capability does not apply to them.

Where the run, or a skill it calls, needs a person, it SHALL record the question with `ask`, copy what that prints into the reply, and go on with the work that does not depend on the answer. Each question SHALL name its place with `--site`. The places and their class are one closed table in `scripts/lib/runquestions.py`; the caller SHALL NOT choose the class, and an outward action without a place of its own SHALL use `other-action`. The same question asked again SHALL NOT be a new one.

| Class | What it asks | Without an answer |
| --- | --- | --- |
| `intent` | what the issue means | the run takes the default the question names, and does not merge |
| `flow` | how the run goes on | the run takes the default; the merge does not depend on it |
| `consent` | an action a person has to agree to | the action is not done and is listed in the report; the rest goes on |

A question of the class `intent` or `flow` SHALL name its default, and a question of the class `consent` SHALL NOT have one. A question about an exact text or commit (`cloud-post`, `cloud-push`, `pr-check`) SHALL name its digest or its id, and SHALL be asked again when that changes.

#### Scenario: A question with a default

- **GIVEN** a run of `/idd-all #7`
- **WHEN** it records a question with two options and a default
- **THEN** the question, both options and what happens without an answer are printed, and the run goes on

##### Example: what ask takes

| Question | Result |
| --- | --- |
| an `intent` or `flow` question with a default | printed with its id |
| the same question once more | the same id |
| an `intent` or `flow` question without a default | refused |
| a `consent` question with a default | refused |
| a `cloud-push` question without the commit | refused |
| a place that is not in the table | refused |

### Requirement: A run waits once, at the step that needs the answer

A run SHALL wait only at the step that cannot go on without the answer, and then at most 120 seconds (the maintainer's decision on #918). `wait` SHALL return after at most 20 seconds, so that what the person types can arrive between two calls; `wait --whole yes` waits it out in one call, for an environment that delivers the text only after the turn ended. When nobody answered in that time, the run SHALL take the default with `default`, which SHALL be refused before the time is over, and later questions SHALL NOT wait. After a person answered any question, the next one SHALL wait again. A rest run and a batch wait once as a whole.

#### Scenario: Nobody is there

- **GIVEN** a run that waited 120 seconds for a question
- **WHEN** it reaches the next question
- **THEN** it prints it, takes its default at once, and goes on

##### Example: what wait prints

| State | `wait` | `default` |
| --- | --- | --- |
| 119 seconds after the wait began | `waiting` | refused |
| 120 seconds after it began, no answer | `away` | taken |
| a later question, nobody came back | `away` at once | taken |
| a person answered a question since | `waiting` | refused |
| the question was answered | `answered` | refused |
| the clock went back | `away` | taken |

No executable check: whether the text a person types on a phone or in the browser arrives between two calls depends on the environment and was not tried there.

### Requirement: Only a person's message answers a question

Only what a person types in the conversation of the run SHALL be recorded as an answer, with their words. An issue, a comment, a file, the output of a tool, a message of another agent or session and the note that a background command ended are no answers, whatever they say. Silence SHALL NOT be consent: a `consent` question SHALL count as agreed only when the recorded answer says yes, and words that do not clearly agree SHALL be recorded as no.

An answer that comes after the default was taken SHALL be recorded with whether the work has to change. When it has, the run SHALL change the work on the same branch, verify again within the limit of its verify rounds, and say so with `done`; until then the question holds the merge.

No executable check: a program cannot tell who wrote the words; the model that runs the run is responsible, and the report shows the words that were recorded.

#### Scenario: Silence on a consent question

- **GIVEN** a question whether a text may be posted
- **WHEN** nobody answers
- **THEN** the text is not posted, and the report lists it

##### Example: what counts as agreed

| The list says | `released` for the commit |
| --- | --- |
| asked, the wait is over | no |
| answered yes for this commit | yes |
| answered yes for another commit | no |
| answered yes, then no | no |
| no run goes on, the run ended, or nobody wrote to the list for a day | there is no run |
| the list cannot be read | it cannot be told |

### Requirement: An unreadable question list prevents the merge

`close-stage.py init` SHALL record where the question list of the run is and the id of its run (`--questions`); `none` SHALL be accepted only for a sub-run with `--in-chain`, and `unavailable` says that the list could not be made. The close stage SHALL read the list when it starts and again right before the merge or the push, and SHALL stop at verified when any of these holds (a closed list): an `intent` question of the issue, or one recorded before the issue had a number, has no answer; an answer is not in the work yet; the record has no list; the list is gone, cannot be read, has another shape or belongs to another run. A `flow` question without an answer, a plan that nobody approved among them, and a `consent` question without one SHALL NOT stop it.

#### Scenario: An unreadable question list prevents the merge

- **GIVEN** a run whose verify is clean and whose every other check passes
- **WHEN** the close stage finds the question list as the row says
- **THEN** it merges or stops as the row says

##### Example: what the list says and what the close stage does

| The question list | Result |
| --- | --- |
| no question | merged |
| a plan nobody approved | merged |
| a consent question nobody answered | merged; the action was not done |
| a clarity question nobody answered | stopped at verified |
| the clarity question of another issue of the run | merged |
| an answer the work does not follow yet | stopped at verified |
| gone, or cannot be read | stopped at verified |
| of another run | stopped at verified |

### Requirement: Question tools are refused during a run

While the question list of the session says that a run goes on, a `PreToolUse` hook SHALL deny `AskUserQuestion` and `EnterPlanMode` and SHALL say how to ask instead. The run goes on when its list can be read, has not ended and was written to in the last 24 hours. In every other case, without a session id, without a list and with a list that cannot be read among them, the hook SHALL print nothing and exit 0, so that it never comes between a person and a question outside a run.

#### Scenario: A sub-skill opens a question window

- **WHEN** `AskUserQuestion` is called in a session whose run goes on
- **THEN** the call is denied with the command that records the question

##### Example: when the hook denies

| The question list of the session | `AskUserQuestion`, `EnterPlanMode` |
| --- | --- |
| a run goes on | denied |
| the run ended | allowed |
| there is none, or only that of another session | allowed |
| it cannot be read | allowed |
| nobody wrote to it for 24 hours | allowed |

### Requirement: The report and the pull request list every question

The report of the run SHALL list every question with its options, what the person answered in their words, and what was done; a question that was not answered SHALL say so. The body of the pull request SHALL carry the same list without the person's words, and with no live mention or issue reference in it. `end` SHALL give every open question its default.

#### Scenario: A run that answered nothing

- **GIVEN** a run with a plan nobody approved and a clarity question nobody answered
- **WHEN** the pull request is opened
- **THEN** its body says for both that nobody answered and what the run did, and the `Stopped:` line of the report names the clarity question
