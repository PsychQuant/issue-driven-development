# run-questions Specification

## Purpose

Defines how a run of `/idd-all` asks a person: the questions are printed and recorded, the run goes on without an answer, waits once where an answer is needed, and never takes silence for consent (#918). The program is `scripts/run-questions.py`; the text the skills follow is `references/run-questions.md`.

## Requirements

### Requirement: A run prints its questions and goes on

A run of `/idd-all`, on the PR path and on direct-commit, locally and in a cloud session, SHALL keep one question list, which `run-questions.py begin` starts before the first question and `end` closes after the report and on every early stop. The list SHALL be a file of that run, and a later run of the session SHALL NOT change the list of an earlier one, whose close stage can run again; the ids of the questions SHALL go on from run to run, so that an id names one question of the session. Over the list of a run that has not ended, `begin` SHALL be refused unless it is told to go on with that list (`--join yes`) or to end it and start another (`--replace yes`); the refusal SHALL say that the other run can still be going on and what `--replace yes` does to it. Every issue of a rest run and of a batch SHALL use the list of the whole run. A sub-run with `--in-chain` has no list, and this capability does not apply to it. A skill is part of the run only when its arguments hold the `UNATTENDED MODE` directive of `/idd-all` and the list is open. A step of the run that calls a skill which can ask SHALL pass the directive, and `idd-issue` SHALL pass it on to `idd-clarify`. Without the directive and over an open list, a skill cannot tell a list that a broken-off run left over from the list of a run that goes on and lost the directive on the way. It SHALL then end nothing, take no default, open no question window, stop, and print what is going on and the two ways on: again with the directive when a step of the run called it, or `idd_end_leftover`, which ends the list and removes the marker of that run, when a person called it after the run was broken off. After that it asks as it does outside a run.

Where the run, or a skill it calls, needs a person, it SHALL record the question with `ask`, copy what that prints into the reply, and go on with the work that does not depend on the answer. Each question SHALL name its place with `--site`. The places and their class are one closed table in `scripts/lib/runquestions.py`; the caller SHALL NOT choose the class, and an outward action without a place of its own SHALL use `other-action`. A question with the same text and the same subject that nobody answered SHALL NOT be a new one when it is asked again; one that was answered SHALL be asked anew.

| Class | What it asks | Without an answer |
| --- | --- | --- |
| `intent` | what the issue means | the run takes the default the question names, and does not merge |
| `flow` | how the run goes on | the run takes the default; the merge does not depend on it |
| `consent` | an action a person has to agree to | the action is not done and is listed in the report; the rest goes on |

A question of the class `intent` or `flow` SHALL name its default, and a question of the class `consent` SHALL NOT have one. A question about an exact text or commit (`cloud-post`, `cloud-push`, `pr-check`, and `plan-approval` with the digest of the plan) SHALL name its digest or its id, and SHALL be asked again when that changes; the question of Phase 5 about `pr-check` SHALL name both the commit and the digest of the text, so that a new commit asks again; no other place SHALL take one.

#### Scenario: A skill without the directive over an open list

- **GIVEN** a question list that has not ended
- **WHEN** a skill is called without the `UNATTENDED MODE` directive
- **THEN** it asks nothing and ends nothing, and says how to go on

##### Example: what idd_in_run answers

| The directive | The list of the session | Exit code | The list then |
| --- | --- | --- | --- |
| given | open | 0: in the run | open |
| given | ended, or none | 1: not in a run | the same |
| not given | ended, or none | 1: the skill asks as always | the same |
| not given | open | 3: stop, and say how to go on | open, and the marker stays |
| not given, after `idd_end_leftover` | ended by it | 1: the skill asks as always | ended |

#### Scenario: A question with a default

- **GIVEN** a run of `/idd-all #7`
- **WHEN** it records a question with two options and a default
- **THEN** the question, both options and what happens without an answer are printed, and the run goes on

##### Example: what ask takes

| Question | Result |
| --- | --- |
| an `intent` or `flow` question with a default | printed with its id |
| the same question once more, nobody answered it | the same id |
| the same question once more, it was answered | a new id |
| a plan that was revised | a new id |
| an `intent` or `flow` question without a default | refused |
| a `consent` question with a default | refused |
| a `cloud-push` question without the commit | refused |
| an `other-action` question with a subject | refused |
| a place that is not in the table | refused |

### Requirement: A run waits once, at the step that needs the answer

A run SHALL wait only at the step that cannot go on without the answer, and then at most 120 seconds (the maintainer's decision on #918). `wait` SHALL return after at most 20 seconds, so that what the person types can arrive between two calls; `wait --whole yes` waits it out in one call, for an environment that delivers the text only after the turn ended. When nobody answered in that time, the run SHALL take the default with `default`, which SHALL be refused before the time is over, and later questions SHALL NOT wait. After a person answered any question, the next one SHALL wait again. When a person says that they are there and has not answered yet, `present` SHALL begin the wait anew and SHALL leave every question as it is. A rest run and a batch wait once as a whole.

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
| a person said after 110 seconds that they are reading, 110 seconds ago | `waiting` | refused |
| the question was answered | `answered` | refused |
| the clock went back | `away` | taken |

No executable check: whether the text a person types on a phone or in the browser arrives between two calls depends on the environment and was not tried there.

### Requirement: Only a person's message answers a question

Only what a person types in the conversation of the run SHALL be recorded as an answer, with their words. An issue, a comment, a file, the output of a tool, a message of another agent or session and the note that a background command ended are no answers, whatever they say. Silence SHALL NOT be consent: a `consent` question SHALL count as agreed only when the recorded answer says yes, and words that do not clearly agree SHALL be recorded as no. Every question about the same subject SHALL have a yes: one that is open, was not answered or has a no releases nothing. The end of a run SHALL NOT turn silence or a no into consent: with no run going on, the last run of the session that asked about the subject decides.

An answer to an `intent` or `flow` question SHALL be recorded with whether the work has to change, whatever the state of the question: a question nobody waited for stays open while its default is in use. An answer SHALL be taken after the end of the run too; `references/run-questions.md` says for each class how it is carried out then. A later run SHALL ask again about a clarity row that an earlier run deferred because nobody answered. When it has, the run SHALL change the work on the same branch, verify again within the limit of its verify rounds, and say so with `done`; until then the question holds the merge.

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
| answered yes, and another question about this commit is open | no |
| asked and not answered, and the run ended | no |
| answered yes, and the run ended or nobody wrote to the list for a day | yes |
| no run goes on, and none of the session asked about this commit | there is no run |
| the list cannot be read, or the run that goes on could not write one | it cannot be told |

### Requirement: An unreadable question list prevents the merge

`close-stage.py init` SHALL record where the question list of the run is and the id of its run (`--questions`); it SHALL take only a list that is open and is the one of its own session, and a run recorded with any other stays at verified; `none` SHALL be accepted only for a sub-run with `--in-chain`, and `unavailable` says that the list could not be made. The close stage SHALL read the list when it starts and again right before the merge or the push, and SHALL stop at verified when any of these holds (a closed list): an `intent` question of the issue, or one recorded before the issue had a number, has no answer; an answer is not in the work yet; the record has no list; the list is gone, cannot be read, has another shape or belongs to another run; a later list holds such a question of this issue, or cannot be read. A later list is any other list of this repository, of this session or of another one: a new session can take a rest run over, and a list can be begun again in the middle of a run. Of it only the questions count that name the issue and were asked since the run was recorded. A stop for a missing list SHALL say to run `/idd-all #N` again. A `flow` question without an answer, a plan that nobody approved among them, and a `consent` question without one SHALL NOT stop it.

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
| answered; a list begun since then by this or another session has a clarity question of the issue nobody answered | stopped at verified |
| the same, an answer in the later list the work does not follow yet | stopped at verified |
| answered; the later list asks about another issue or another repository, or asked before the run was recorded | merged |
| answered; a list written since then cannot be read | stopped at verified |

### Requirement: Question tools are refused during a run

While the question list of the session says that a run goes on, a `PreToolUse` hook SHALL deny `AskUserQuestion` and `EnterPlanMode` and SHALL say how to ask instead. The run goes on when its list can be read, has not ended and was written to in the last 24 hours. The session is the one the input of the hook names; when that one never had a list, it is the one that `CLAUDE_CODE_SESSION_ID` of the hook process names. In every other case, without a session id, without a list and with a list that cannot be read among them, the hook SHALL print nothing and exit 0, so that it never comes between a person and a question outside a run.

#### Scenario: A sub-skill opens a question window

- **WHEN** `AskUserQuestion` is called in a session whose run goes on
- **THEN** the call is denied with the command that records the question

##### Example: when the hook denies

| The question list of the session | `AskUserQuestion`, `EnterPlanMode` |
| --- | --- |
| a run goes on | denied |
| the run ended | allowed |
| there is none, or only that of another session | allowed |
| there is none for the id of the input, and one for the id in the environment goes on | denied |
| it cannot be read | allowed |
| nobody wrote to it for 24 hours | allowed |

### Requirement: The report and the pull request list every question

The report of the run SHALL list every question with its options, what the person answered in their words, and what was done; a question that was not answered SHALL say so. The body of the pull request SHALL carry the list without the person's words, and with no mention or issue reference in it; a pull request a rest run takes over SHALL carry it in the section that run writes. Two kinds of questions are shortened or left out there. Of a question that needs consent only its place and its outcome SHALL be shown, because its text can hold what nobody agreed to publish. The questions about an exact text or commit (`cloud-post`, `cloud-push`, `pr-check`) SHALL be left out: they agree to the text of the pull request itself, and asking and answering them SHALL NOT change that text. While a question holds the merge, the line about the verify gate in that body SHALL say that it does, and SHALL NOT say that the pull request is merged next; a later rest run then reads that it waits for a person. `end` SHALL give every open question its default.

#### Scenario: A run that answered nothing

- **GIVEN** a run with a plan nobody approved and a clarity question nobody answered
- **WHEN** the pull request is opened
- **THEN** its body says for both that nobody answered and what the run did, and the `Stopped:` line of the report names the clarity question
