# idd-run-receipt Specification

## Purpose

Defines what a run of `/idd-all` leaves behind wherever it ends: a pull request with a receipt that says what was done, why it stopped and who is needed (#903). The program is `scripts/deliver.py`, the classes are in `scripts/lib/receipt.py`, and the text for people is `references/run-receipt.md`.

## Requirements

### Requirement: A run that stops leaves a pull request

A run of `/idd-all` on the PR path that ends before it opened its ordinary pull request SHALL run `scripts/deliver.py stop` before its clean-up, whatever the reason of the stop. The step SHALL push the branch of the issue and open a **draft** pull request from it with a receipt, or put the newest receipt into the open pull request this account has from that branch. When the branch has no commit of its own, the step SHALL add one commit that changes no file and holds the line `Idd-Receipt: no file is changed`, because GitHub opens no pull request without a commit. It SHALL never force a push, and it SHALL never open an ordinary pull request instead of a draft.

The text SHALL pass `close-stage.py pr-check --draft yes` and the gates of `gh-egress.sh`. It SHALL refer to the issue with words that close nothing. When the title of the issue does not pass, the pull request gets the title `Stopped run of issue N (#N)`; when the code is in another repository than the issue, it always gets a plain title that names the issue in full.

The step SHALL look for the pull requests of the branch before it pushes in a local session. An open one that is no draft SHALL be made a draft before unfinished commits reach it (in a rest run after the push, which takes only the pull request as it was found). Where that is not possible, a push that may ask an owner named in `CODEOWNERS` for a review SHALL NOT be made. In every text of a stopped run the line about the verify gate that an earlier run wrote SHALL be replaced, and the text SHALL hold words by which a rest run leaves the pull request to a person.

The caller SHALL give the step at which the run stopped; what is not done, and whether verify is asked for its state, SHALL follow from it and not from the class. The next run SHALL bring a branch that only holds a receipt to the default branch as it is then.

When GitHub or the push does not take it, the step SHALL exit 5, print a line that starts with `Delivery pending:`, and keep what is to be sent in the state folder of the clone; `deliver.py retry` and the next stop send it. When the answer to the request was lost, it SHALL look for the open pull request of the branch before it sends another request. In a cloud session the commits SHALL be pushed before anything else is read from GitHub.

In a rest run the push and the pull request SHALL be made by `close-stage.py push` with the token of the run; without that token the step SHALL exit 4 and send nothing. `retry` with the token SHALL also send the pending delivery of an issue that the run recorded as stopped.

#### Scenario: A run that stops leaves a pull request

- **GIVEN** a run on the PR path that stops before Phase 5
- **WHEN** `deliver.py stop` runs
- **THEN** one open draft pull request from the branch of the issue holds one receipt that names the step, the reason and who is needed

##### Example: what a stop leaves

| State | Result |
| --- | --- |
| no commit yet | a draft; one commit, no file changed |
| commits that no verify judged | a draft with those commits; the receipt says `not_run` |
| the same stop again | the same pull request, no second commit |
| a later stop of a later run | the same pull request, the new reason, one receipt |
| the title of the issue mentions an account | a draft with the plain title |
| the default branch has `CODEOWNERS` | a draft |
| a pull request that is ready, whose text says that `/idd-all` merges it next | a draft with the new commits; the text says that a person decides |
| the same in a cloud session | it stays ready; the text says that a person decides |
| `other` at the step `merge` | `not_done` is `merge`, `close` |
| the answer of GitHub was lost | one pull request |
| GitHub cannot be reached; the repository has no drafts | exit 5, `Delivery pending:` |

#### Scenario: A stop of a rest issue

- **GIVEN** issue #5 that a rest run handed out, with a commit on `idd/5-x`
- **WHEN** `deliver.py stop` runs there without the token of the run, and then with it
- **THEN** the first call exits 4 and sends nothing, and the second leaves a draft pull request

### Requirement: What may not be public is withheld

`deliver.py stop` SHALL open and change no pull request in the cases of this closed list, and SHALL exit 3 and print `Delivery withheld:` with the class: `security` (a security finding, a credential in a commit, a branch that is withheld already, or `--security` without one of `yes`, `no`, `unverified`), `privacy` (the commits or the text do not pass the scan), `show-first` (the hold of a cloud session, or a push that may ask an owner for a review), `other-account` (the open pull request of the branch is another account's), `closed-by-person` (the newest pull request of the branch was closed without a merge), `declined` (a person said no to the pull request text or to this commit in the run; silence is no such answer), `no-write-access`, and `replaced` (another run took the issue over). It SHALL print `→ Delivery: none` for a run that has nothing to hand over: `not-started`, `parking-lot`, `meeting`, `direct-commit` and `in-chain`.

Every commit that is not on origin yet, neither in the branch nor in the default branch, SHALL pass the scan of `scripts/lib/cloud-session.sh` before the step pushes it, in a local session too. What origin has SHALL be asked of origin; when that cannot be read, nothing is pushed. A doubt that is no credential SHALL be released by `--person-approved` with the commit, when the question list has the consent of a person to it, as in `publish-gate.sh`. The title and every line of the text that the open pull request does not show already SHALL pass the scan for credentials and private text in every environment.

When the branch is on origin already, the line SHALL say so and name the commit: a cloud run pushes its commits before verify judges them. In a cloud session every push SHALL go through `scripts/publish-gate.sh`. After a security finding the branch SHALL be recorded as withheld in the clone, in a local session too, so that a later stop does not publish those commits.

The scan finds credentials and private text. It does not find a vulnerability in the code, and the reference SHALL say so.

#### Scenario: What may not be public is withheld

- **GIVEN** a branch with a commit
- **WHEN** the run stops in the state of a row
- **THEN** nothing is pushed, no pull request is opened, and the line names the class of the row

##### Example: the cases

| State | Line |
| --- | --- |
| verify found a vulnerability | `Delivery withheld: security` |
| a later stop of the same clone with `--security no` | `Delivery withheld: security` |
| a commit adds a credential | `Delivery withheld: security` |
| a commit adds a home path | `Delivery withheld: privacy` |
| a cloud session with a show-first hold | `Delivery withheld: show-first` |
| the account cannot push | `Delivery withheld: no-write-access` |
| another run took over | `Delivery withheld: replaced` |
| the run changed a file below `.github/` | `Delivery withheld: privacy`, with the commit to approve |
| a person said no to the pull request | `Delivery withheld: declined` |
| the pull request of the branch was closed without a merge | `Delivery withheld: closed-by-person` |
| parking lot, a meeting, nothing begun, the direct-commit path | `→ Delivery: none` |

### Requirement: The receipt follows the close stage

The pull request that Phase 5 opens or refreshes SHALL hold a receipt too, made by `deliver.py section` from the same gate answer as its Verification section. The text SHALL be the same when the same state is looked at again, so that what a person agreed to stays what is sent. After the close stage `deliver.py update` SHALL put its result into the receipt. Every reason SHALL be a class of the closed lists in `scripts/lib/receipt.py`; words of an error, a report or a close-stage reason SHALL NOT be copied. A reason that no class fits is `other`.

A later run that reaches Phase 5 with a clean verify SHALL take the draft mark off only when a run of IDD put it there and nobody changed it since: the receipt holds how (`drafted`: `opened`, or the id of the event of GitHub), and the newest draft event of the pull request is that one. Any other draft, and one for which this cannot be read, SHALL stay a draft, and the step SHALL say so. `draft` in a receipt SHALL be what GitHub has. In a cloud session that is not possible, and the step SHALL say that a person presses Ready for review.

#### Scenario: The receipt follows the close stage

- **WHEN** the run hands over its pull request, or its close stage ends, as a row says
- **THEN** the receipt has the class of the row

##### Example: classes

| State | Class |
| --- | --- |
| verify clean, the run goes on | `to-close-stage` |
| verify clean, `--review` | `review` |
| verify clean, a setting of the repository leaves the merge to a person | `repo-setting` |
| findings left | `findings-left` |
| a row that needs a decision | `needs-decision` |
| merged and closed | `merged-and-closed` |
| merged, the issue still open | `close-unfinished` |
| the close stage stopped for a failed check | `ci-failed` |
| … for a default branch that moved on | `branch-behind` |
| … for a setting of the repository | `repo-setting` |
| … for a question nobody answered | `unanswered-question` |
| … for somebody's comment | `someone-else` |
| … for a reason no line knows | `other` |

### Requirement: The receipt is information and holds no evidence

The receipt SHALL be one section of the body between `<!-- idd:receipt -->` and `<!-- /idd:receipt -->`, with lines for a person, the questions of the run (`run-questions.py report --format pr`) unless the body lists them elsewhere, and one JSON object whose `schema` is `idd-receipt/1`. The questions about one exact text or commit (`cloud-post`, `cloud-push`, `pr-check`) SHALL be left out: their answer would change the text the person agreed to. The object SHALL name the issue, the repository of the code, the branch, the commit, the step, the class, what is not done, who is needed, what comes next and the state of verify. No gate of IDD SHALL read it to let something happen; taking off the draft mark that a run put on is no gate. The reference SHALL say that anyone can write such a section into a pull request of their own, so a reader looks at who opened it.

#### Scenario: A program reads a receipt

- **WHEN** `deliver.py read` gets the body of a pull request with exactly one receipt
- **THEN** it prints the object; without one, with two, or with another schema it exits 1

### Requirement: A branch that only carries a receipt holds no work

Whether the commits of a branch hold work SHALL be read from git, not from a pull request. A branch holds only a receipt when the default branch lacks at least one commit of it, every one of these commits apart from merges has the line `Idd-Receipt: no file is changed` and changes no file, and together they change none. The next run of the issue SHALL go on with that branch and its pull request, also when the title of the issue changed.

#### Scenario: The issue of a receipt is run again

- **GIVEN** an issue whose only branch `idd/5-old` holds one receipt commit
- **WHEN** a rest run looks for the next issue, or `/idd-all #5` sets its branch up
- **THEN** the rest run hands #5 out, and the branch setup goes on with `idd/5-old` when it is on origin
