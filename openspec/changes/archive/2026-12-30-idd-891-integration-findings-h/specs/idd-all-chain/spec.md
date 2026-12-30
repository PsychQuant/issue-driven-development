## MODIFIED Requirements

### Requirement: An open security vulnerability keeps the cluster branch in the clone

After each chained run the model that runs the chain SHALL say whether one of the Blocking, In-scope fix and Needs decision rows of the newest verify report about the commit at `HEAD` is a security vulnerability, as Phase 4 of `idd-all` judges it. The shell SHALL hand that answer to `scripts/chain-outcome.sh`. On yes, and without an answer whenever `close-stage.py gate` does not say that this commit is clean, the root of the issue SHALL be a failed root, also with 0 Blocking rows, and the issue SHALL be recorded in the git configuration of the clone, `branch.<cluster branch>.iddwithheld`, whatever phase the issue body says. When the script cannot answer, the shell SHALL write the record itself. Two runs without an answer are not recorded: the one of a meeting, and one that surely added nothing, which is a run of an issue that is no meeting where `HEAD` is still the commit the run began at, no commit of the cluster branch names the issue, and the comments of the issue could be read and hold no verify report of this account. While that record is there Phase 3 SHALL push nothing and SHALL open no pull request, also when other roots passed and where another requirement says that one pull request is opened. The final report SHALL name the issue, SHALL say that a security vulnerability is open or not ruled out, SHALL say that the branch is only in this clone and how a person goes on, and SHALL NOT call the cluster ready to merge. The commits stay on the cluster branch.

#### Scenario: a root is left with a security vulnerability

- **GIVEN** a chain whose root #5 spawned #6, and a second root #12
- **WHEN** the run of #6 ends at `needs-fix` with 0 Blocking rows and one In-scope fix
- **THEN** root #5 goes on, and the branch is published, only when the row says so

##### Example: which rows keep the cluster branch in the clone

| Is the open row a security vulnerability | Root #5 | Phase 3 |
| --- | --- | --- |
| no | goes on | pushes the branch and opens the pull request |
| yes | failed | pushes nothing and opens none |
| nobody said | failed | pushes nothing and opens none |

##### Example: which runs without an answer keep the cluster branch in the clone

| Phase in the issue body | What the run left | Recorded |
| --- | --- | --- |
| `needs-fix`, `implemented`, `verified` or none | a report about `HEAD` that is not clean | yes |
| `implemented` | a report about another commit | yes |
| `implemented` | a new commit and no report | yes |
| `diagnosed` | no commit and no report | no |
| `diagnosed` | no commit and no report, and GitHub does not answer | yes |
| `diagnosed` | no commit, and a report that is not clean | yes |
| `implemented` | no new commit and no report, and the branch has a commit of the issue | yes |
| `verified` | a report about `HEAD` that is clean | no |
| any | `chain-outcome.sh` does not run | yes |

## ADDED Requirements

### Requirement: A chained issue counts as verified only when the gate says so

The chain shell SHALL take the phase of an issue from the one `## Current Status` section of its body, from the text right below that heading, as `scripts/lib/current_status_splice.py` reads it. A body with no such section, with two of them, or without exactly one phase there has no phase. The phase alone SHALL NOT make an issue verified: `close-stage.py gate` SHALL also say that the commit at `HEAD` is clean. Otherwise the issue SHALL be handled as one that did not end at `verified`.

#### Scenario: the issue body says verified and the commit is not

- **GIVEN** a chained run of #6 that ended
- **WHEN** its issue body and its newest verify report are as in the row
- **THEN** #6 counts as verified only when both say so

##### Example: when a chained issue counts as verified

| Issue body | Newest verify report | #6 |
| --- | --- | --- |
| Current Status: `verified` | PASS about `HEAD` | verified |
| Current Status: `verified`; another phase in the original text | PASS about `HEAD` | verified |
| Current Status: `verified` | PASS about another commit | failed |
| Current Status: `verified` | none | failed |
| Current Status: `needs-fix`; the original text says `verified` | PASS about `HEAD` | failed |
| two Current Status sections, one in a code block, or none | PASS about `HEAD` | failed |
| Current Status: `implemented` | PASS about `HEAD` | failed |
