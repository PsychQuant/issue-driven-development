## ADDED Requirements

### Requirement: The diff-freshness gate reads the reviewed source again

Before the findings of a review of commits are merged, `idd-verify` SHALL read the head of what was reviewed again and compare it with `FROZEN_SHA`, the head that was recorded when the diff was taken: for a pull request its head on GitHub, for `--branch` the head of that branch, and only for a review of the local checkout (`--commits`, `--since`, a change that is not committed) `HEAD`. When they differ, the findings SHALL NOT be merged. The block SHALL carry the source and `FROZEN_SHA` as single-quoted values, and SHALL end with a non-zero exit, without a comparison, when the source is anything but `pr`, `branch` or `local`, or `FROZEN_SHA` is no commit: `HEAD` never stands in for a source that was not named.

A value that a later step needs SHALL be printed by the step that found it, since the later step runs in another shell. For a pull request that is, with the two commits, what was checked out before; the step that restores it SHALL carry it as a single-quoted value and SHALL fail when it was not filled in.

#### Scenario: The source did not reach the gate

- **GIVEN** a review of a pull request whose head is checked out, and a commit pushed to it while the reviewers read
- **WHEN** the gate runs with the placeholder of its source left as written
- **THEN** it ends with a non-zero exit and says that nothing was compared, and does not compare `HEAD` with itself

##### Example: what the freshness gate compares

| Source | `FROZEN_SHA` | What it is compared with | Result |
| --- | --- | --- | --- |
| `branch` | the head of the branch, another branch is checked out | the head of that branch | goes on |
| `branch` | an earlier head, or the branch is gone | the same | refused |
| `pr` | the head of the pull request, another commit is checked out | the head on GitHub | goes on |
| `pr` | the commit that is checked out; the pull request got another one | the head on GitHub | refused |
| `local` | `HEAD` | `HEAD` | goes on |
| not filled in, empty, or `commits` | any | nothing | a non-zero exit |
| `branch` | not filled in or empty | nothing | a non-zero exit |

## MODIFIED Requirements

### Requirement: The cross-model seat gets everything in one message

`codex-call` has no file tool, so everything the cross-model seat needs SHALL be in the one prompt file `scripts/verify-round.py codex-prompt` assembles: the requirements of the issues, the record of writes outside the diff, the spec context and the diff, the text of others in each between one pair of markers and no more, with a token generated for this run, an occurrence of the token inside the text neutralised. Every sentence IDD writes to a reviewer, what the markers mean and how to read what is between them included, SHALL be outside every pair. A file whose data the step that wrote it has already marked goes in as it stands; one whose text before the first marker is not word for word that of the step, or that has a marker of another name, a marker that is not closed or text of others after a marker, SHALL be marked as a whole. The prompt SHALL NOT ask for a file to be read. A part that cannot be read SHALL be named as unavailable and unknown. A diff that is not all UTF-8 SHALL go in all the same, as requirement "A program writes the prompt of each Claude seat" says. The instructions given on the command line SHALL be fixed text: no title, body or other text of an issue is in the command. Both backends send this file. A prompt too large to send is not split or summarised: the call fails and the seat is `not completed`.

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

### Requirement: A program writes the prompt of each Claude seat

On the manual fan-out the prompt of each of the five Claude seats (the four lenses and the devil's advocate) SHALL be a file `prompt_<seat>.md` that `scripts/verify-round.py lens-prompt` builds from the round's directory. The coordinator SHALL dispatch a seat, dispatch it again and review in its place with the path of that file, and SHALL NOT write, paste or shorten a prompt; the skill SHALL hold no text of a prompt but the one message that names the file.

The file SHALL hold, before any data: the number of its lines and that all of them are read, what the seat is and does, its review rules, the one folder for its probes, and that the report is returned as text with the closing `FINDING` lines; then the checkout, the two commits under review and whether the head is checked out there, and the path of the diff. The devil's advocate SHALL also get the path of the report of every lens. The requirements, the list of earlier rounds, the record of writes outside the diff and the spec checks SHALL be put in by the same code as in the cross-model prompt, so that their text is the same for all six seats; the files kept as attachments of the issues in the checkout under review and in its main working tree SHALL be listed by path; two of one name whose contents differ SHALL both be listed, with the sentence that they differ, and one the diff adds or changes SHALL stand in a list of its own, with the sentence that it is part of the change and no requirement, and SHALL NOT take the place of another one of its name. Text of others (an issue, a comment, a spec, the name of an attachment) SHALL stand only between two markers with a token of the run; a file the prompt names by its path (the diff, a report, an attachment) SHALL be said to be data. The commits SHALL be those `verify-round.py history` was given, which it records in `history.json`; a review of files, which has none, SHALL say `--no-range`. The skill SHALL take them from what is reviewed: for a pull request the start is the merge base with the branch the pull request names as its base, and for `--branch` the head is the head of that branch, whatever is checked out.

An input that is missing, empty or unreadable, or that does not go with the others, SHALL stop the program with exit 2 and the name of what is wrong. The diff goes with the commits when both change the same files and each file has the same content before and after; when the two commits are one, the diff is compared with the working tree. The spec checks go with them when they were run for these two commits. The requirements go with the round when they hold the issue it was made for; `context` SHALL refuse numbers without that issue. When the program stops, no prompt for the seat is left, one of an earlier call included, and the skill SHALL dispatch no reviewer. The bytes of the diff are those of the files, which need not be UTF-8: they SHALL NOT stop a prompt, each byte that does not read stands as U+FFFD, and the cross-model prompt SHALL say so outside the markers. A diff that cannot be read and one that is empty SHALL have a reason each. Nothing SHALL be left out of a prompt without a word. Earlier rounds that could not be read from GitHub do not stop it: the prompt says that there is no list.

A review without an issue SHALL get its reviewers: the skill SHALL write the record of external writes with the state `(none recorded.)` when the round was made for no issue, there is no pull request, and the list of issues reached the shell and is empty. In any other case an empty list or none SHALL stop the round before the record is written.

A report counts for the diff and the commits its seat's prompt was built for. When a prompt is built for another diff or other commits, the report of that seat SHALL be moved aside in the round's directory, not deleted; the prompt of the devil's advocate SHALL NOT be built while the prompt of a lens is of another diff or other commits than the round. A seat that cannot read its prompt file SHALL answer only `PROMPT NOT READ`; `save` SHALL refuse that text, and the seat counts as one without a report. The coordinator SHALL recover a missing report of a lens before it builds the prompt of the devil's advocate.

Under a built-in profile other than `code` the program SHALL take the text of the four lenses, in the order of their table, and the devil's-advocate focus from `references/verify-profiles.md`, word for word. The devil's advocate SHALL wait for all four. For a profile of the configuration `--focus-file` gives the text of a seat and `--lenses` the number of its lenses, and a call without one of them SHALL be refused; the devil's advocate then waits for that many seats, whether or not their prompt files are there, and for any other seat that has a prompt.

#### Scenario: The coordinator gives a path

- **GIVEN** a round of the manual fan-out whose directory holds what the steps before it wrote
- **WHEN** the skill's command builds the prompts of the four lenses and the reviewers are dispatched
- **THEN** each reviewer is given one path, and the file there holds everything else the seat needs

##### Example: what the prompt of a Claude seat holds

| Part | In the prompt of a lens | In that of the devil's advocate |
| --- | --- | --- |
| the task, the rules, the probe folder, how to report | before the first marker | before the first marker |
| the commits under review and the checkout | yes | yes |
| the diff | its path | its path |
| the title and the body of an issue, the earlier rounds, the writes outside the diff, the spec checks | between markers, byte for byte as in the cross-model prompt | the same |
| the attachments of the issues under review | their paths, between markers | the same |
| a file the change brings at the place of an attachment | its path, between markers, in a list of its own | the same |
| the files kept for an issue number that only the text of an issue names | no | no |
| the reports of the four lenses | no | their paths |

#### Scenario: An input of the round is missing

- **GIVEN** a round whose `ew-block.md` was not written, and a `prompt_logic.md` of an earlier call
- **WHEN** the prompt of the logic lens is built
- **THEN** the program exits 2 and names the external-writes record, and no `prompt_logic.md` is there

##### Example: what stops a prompt

| The round | Result |
| --- | --- |
| one of the diff, the requirements, the record of external writes, the spec checks or the rules of the seat is missing, empty or no text | exit 2 |
| `history.json` is missing or names no commits, or one of them is not in the checkout | exit 2 |
| `history.json` has earlier rounds and `settled.md` is missing or empty | exit 2 |
| the rules were written before `settled.md` | exit 2 |
| the spec checks are those of another profile, or of other commits | exit 2 |
| the round was made for issue 7, and `context.md` does not hold it | exit 2 |
| `--no-range`, and `history.json` names commits | exit 2 |
| the devil's advocate, and the report of a lens is not saved | exit 2; with `--reports-in-message` the prompt says that it is in the message |
| the devil's advocate, and the diff was taken again after the prompt of a lens was built | exit 2 |
| the earlier rounds could not be read from GitHub | a prompt that says so |
| the round's directory is gone | exit 4 |

#### Scenario: The change has a line that is not UTF-8

- **GIVEN** a change of a Big5 text, whose bytes git writes into `diff.patch` as they are
- **WHEN** the prompts of the six seats are built
- **THEN** each of them is there, and no reviewer is missing for it

##### Example: what a prompt does with the bytes of the diff

| `diff.patch` | A prompt of a Claude seat | The cross-model prompt |
| --- | --- | --- |
| UTF-8 | names the file | the text |
| one line that is not UTF-8 | names the file | the text, U+FFFD for each byte that does not read, and a sentence that says so |
| the same, without a file of the change | exit 2, that file is named | — |
| a document under `--no-range`, then the same with one other byte that is not UTF-8 | names the file; the report on the first is moved aside | — |
| not there | exit 2, it could not be read | exit 2 |
| empty | exit 2, it is empty | a prompt that says so |

#### Scenario: A review without an issue

- **GIVEN** `/idd-verify` called without an issue and without a pull request
- **WHEN** the steps before the reviewers have run
- **THEN** the record of external writes says that nothing is recorded, and the four lenses get their prompts

##### Example: which record of external writes a round gets

| The round | `REFD_ISSUES` | Pull request | Result |
| --- | --- | --- | --- |
| made for no issue | empty | none | a record with `(none recorded.)` |
| made for no issue | did not reach the shell | none | refused, no record |
| made for no issue | empty | 9 | refused, no record |
| made for no issue | `7 8`, those the pull request names | 9 | a record of both |
| made for issue 7 | empty | none | refused, no record |

#### Scenario: The diff and the commits are of two changes

- **GIVEN** a round whose diff was taken again after a commit that changes the same file, without `history`
- **WHEN** the prompt of a lens is built
- **THEN** the program exits 2 and names the file, and no reviewer is told that the older head is what it reviews

##### Example: which diff goes with the commits

| `history.json` | `diff.patch` | Result |
| --- | --- | --- |
| S0..S3 | S0..S3, with or without renames, with any prefix or quoting of the names | a prompt |
| S0..S3 | S0..S2 or S1..S3, the same file | exit 2, the file is named as another version |
| S0..S3 | S0..S3 without one of the files | exit 2, that file is named |
| S3..S3, a working tree without a change | S0..S3 | exit 2 |
| S3..S3, a working tree with changes | all of them against S3, staged ones included | a prompt |
| S0..S3 | text that is no diff of git | exit 2 |

#### Scenario: The change brings a file of the name of an attachment

- **GIVEN** `spec.docx` kept for issue 7 in the main working tree, and a change that commits another `spec.docx` at that path
- **WHEN** the change is reviewed in a linked worktree
- **THEN** the prompt lists the file of the main working tree as an attachment, and that of the change apart from it

##### Example: which of two files of one name is listed

| In the checkout under review | Listed as attachments | Listed as part of the change |
| --- | --- | --- |
| none, or one with the same content that the change does not bring | one path | none |
| one with another content that the change does not bring | both paths, and that they differ | none |
| one the change brings, with the same or another content | that of the main working tree | that of the checkout |
| the folder is a link the change brings | that of the main working tree | what is in the link |

#### Scenario: A document is reviewed

- **GIVEN** a round of the `prose` profile on a file
- **WHEN** the prompts are built with `--no-range`
- **THEN** the four lens seats get the four lenses of the profile, and no text of the `code` lenses

##### Example: which text a seat gets under another profile

| Profile | Seat | Its text |
| --- | --- | --- |
| `prose`, `academic` | requirements, logic, security, regression | the first, second, third and fourth lens of the table |
| `prose`, `academic` | devil's advocate | the DA focus of that profile |
| one of the configuration, with `--focus-file` and `--lenses 2` | requirements, logic, devil's advocate | that of the file |
| the same | security, regression | refused, exit 64 |
| one of the configuration, without one of the two; a built-in one with one of them | any | refused, exit 64 |
| `prose`, when the table does not hold four lenses | any | none, exit 2 |
