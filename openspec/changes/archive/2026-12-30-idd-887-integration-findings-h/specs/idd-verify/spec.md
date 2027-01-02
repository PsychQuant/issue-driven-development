## ADDED Requirements

### Requirement: A changed file whose content the diff does not show is shown or named

git prints only `Binary files … differ` for a file it takes for a binary one, and one NUL byte or an attribute that comes with the change is enough for that. A reviewer SHALL NOT take such a file for reviewed without having read it. This holds for a diff from git and for one from `gh pr diff`.

Before the prompts are built, the skill SHALL run `scripts/verify-round.py show-text` with the two commits under review. For each such file it SHALL ask git for the lines (`--text --no-textconv`) and put them into `diff.patch` in place of that part when they are text: at most one byte in a hundred is a control character other than tab, line feed, form feed, carriage return, backspace and escape. What it puts in SHALL be at most 200,000 bytes for one diff; a file that does not fit stays as it was. A NUL byte SHALL stand as `␀` in the diff. When git cannot say, `show-text` SHALL exit 3 and leave the diff as it was, and the round goes on. The diffs the skill takes with git SHALL be taken with `--no-textconv`.

`codex-prompt` and `lens-prompt` SHALL name, outside the diff and between markers of their own, each changed file whose content the diff still does not hold: one for which it has only that line, an encoded patch, or a pointer of git-lfs. They SHALL tell the Claude seats to open it, and the cross-model seat, which cannot, that it is not reviewed; the cross-model prompt SHALL NOT say then that everything is in it. A file a seat did not read SHALL be recorded as UNKNOWN, with the line `FINDING INFO: not reviewed: <path>`. The rules of every seat under the `code` profile SHALL say the same, so that the seats of the workflow engine get it too. A review of files without commits names none.

#### Scenario: git shows a changed script as a binary file

- **GIVEN** a change whose own attributes make git print `Binary files … differ` for a shell script it changes, and which also changes a picture
- **WHEN** `show-text` has run and the prompts are built
- **THEN** the lines of the script are in the diff, and each prompt names the picture as content that is not shown

##### Example: which content a prompt shows or names

| The changed file, for which the diff has only `Binary files … differ` | After `show-text` | In the prompts |
| --- | --- | --- |
| a script the attributes of the change turn off the diff for; changed, added, or renamed and changed | its lines are in the diff | not named |
| a text with one NUL byte | its lines are in the diff, `␀` for the byte | not named |
| a picture, or a text in UTF-16 | as it was | named |
| a script whose lines are more than 200,000 bytes | as it was | named |
| none: the diff has the pointer of git-lfs | as it was | named |
| any of them, when `show-text` did not run or exited 3 | as it was | named |

## MODIFIED Requirements

### Requirement: The cross-model seat gets everything in one message

`codex-call` has no file tool, so everything the cross-model seat needs SHALL be in the one prompt file `scripts/verify-round.py codex-prompt` assembles: the requirements of the issues, the record of writes outside the diff, the spec context and the diff, the text of others in each between one pair of markers and no more, with a token generated for this run, an occurrence of the token inside the text neutralised. Every sentence IDD writes to a reviewer, what the markers mean and how to read what is between them included, SHALL be outside every pair. A file whose data the step that wrote it has already marked goes in as it stands; one whose text before the first marker is not word for word that of the step, or that has a marker of another name, a marker that is not closed or text of others after a marker, SHALL be marked as a whole. The prompt SHALL NOT ask for a file to be read. A part that cannot be read SHALL be named as unavailable and unknown, and a changed file whose content the diff does not show as requirement "A changed file whose content the diff does not show is shown or named" says. A diff that is not all UTF-8 SHALL go in all the same, as requirement "A program writes the prompt of each Claude seat" says. The instructions given on the command line SHALL be fixed text: no title, body or other text of an issue is in the command. Both backends send this file. A prompt too large to send is not split or summarised: the call fails and the seat is `not completed`.

#### Scenario: Shell syntax in an issue body

- **GIVEN** an issue body with a double quote, a command substitution and backticks
- **WHEN** the command of Step 2b runs
- **THEN** the body reaches the prompt unchanged and nothing in it is executed

##### Example: what reaches the cross-model seat

| Input | In the prompt | In the arguments |
| --- | --- | --- |
| issue title | yes | no |
| issue body | yes | no |
| external-writes record | yes | no |
| spec context | yes | no |
| diff | yes | no |
| a path of the round, or a request to read a file | no | — |

#### Scenario: The files of a round arrive already marked

- **GIVEN** `context.md`, `settled.md`, `ew-block.md` and `spec-block.md`, each as the step that writes it leaves it
- **WHEN** `verify-round.py codex-prompt` assembles the prompt
- **THEN** between the two markers of any pair there is no other pair and no sentence of IDD to a reviewer

##### Example: what is between two markers

| File | In the prompt |
| --- | --- |
| as its step writes it, two issues in one file included | as it stands; each part has one pair |
| the same, with text of another person that looks like a marker | as it stands; that text stays data |
| one sentence of IDD and no data (no issue, a profile without the spec checks) | as it stands, without markers |
| no marker, a marker that is not closed, of another name or a fixed word, other words before it (also after the first words of the step), text after it | marked as a whole |
| a record of external writes that found nothing | the state between the markers, how to read it before them |

### Requirement: The diff-freshness gate reads the reviewed source again

Before the findings of a review of commits are merged, `idd-verify` SHALL read the head of what was reviewed again and compare it with `FROZEN_SHA`, the head that was recorded when the diff was taken: for a pull request its head on GitHub, for `--branch` the head of that branch, and only for a review of the local checkout (`--commits`, `--since`, a change that is not committed) `HEAD`. When they differ, the findings SHALL NOT be merged, and the block SHALL end with a non-zero exit. The block SHALL carry every value it reads as a single-quoted value: the source, `FROZEN_SHA`, the number of the pull request, its repository, and the branch. It SHALL end with a non-zero exit and say that nothing was compared when the source is anything but `pr`, `branch` or `local`, when `FROZEN_SHA` is no commit, or when the head of the source could not be read: `HEAD` never stands in for a source that was not named, and a head that could not be read is not one that moved.

A value that a later step needs SHALL be printed by the step that found it, since the later step runs in another shell. For a pull request that is, with the two commits, what was checked out before; the step that restores it SHALL carry it as a single-quoted value and SHALL fail when it was not filled in.

#### Scenario: The source did not reach the gate

- **GIVEN** a review of a pull request whose head is checked out, and a commit pushed to it while the reviewers read
- **WHEN** the gate runs with the placeholder of its source left as written
- **THEN** it ends with a non-zero exit and says that nothing was compared, and does not compare `HEAD` with itself

##### Example: what the freshness gate compares

| Source | `FROZEN_SHA` | What it is compared with | Result |
| --- | --- | --- | --- |
| `branch` | the head of the branch, another branch is checked out | the head of that branch | goes on |
| `branch` | an earlier head | the head of that branch | refused, a non-zero exit |
| `branch` | any; the branch is gone or its name was not filled in | nothing | a non-zero exit |
| `pr` | the head of the pull request, another commit is checked out | the head on GitHub | goes on |
| `pr` | the commit that is checked out; the pull request got another one | the head on GitHub | refused, a non-zero exit |
| `pr` | any; the head cannot be read, or the pull request or its repository was not filled in | nothing | a non-zero exit |
| `local` | `HEAD` | `HEAD` | goes on |
| not filled in, empty, or `commits` | any | nothing | a non-zero exit |
| `branch` | not filled in or empty | nothing | a non-zero exit |
