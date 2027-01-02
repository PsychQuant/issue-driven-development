# evidence-modes Specification

## Purpose

An issue can ask that every factual statement carries a source a reader can open, for work that will be published. This capability defines where that mode comes from, which sources count and how each is written, where a statement without a source is kept, and which step of IDD checks what. Without the mode nothing changes. The text for the skills is `references/evidence-modes.md`; the judgement is `scripts/lib/evidencemode.py`, behind `scripts/evidence.py`.

## Requirements

### Requirement: The evidence mode comes from the first of four places

`evidence_mode` SHALL be `credible` or `sourced`. The first of these places that names one SHALL decide, and no fifth place is read: the flag `--evidence` of the call (`/idd-issue` and its form `last`, `/idd-diagnose`, `/idd-verify`, `/idd-close`, `/idd-all`); the label `evidence:sourced` on the issue, compared without regard to case; the field `evidence_mode` of the IDD configuration, where the entry of the repository in `candidates` wins over the top of its file; `credible`. Another label that begins with `evidence:` has no meaning and SHALL be named on stderr.

Any other value SHALL be refused with exit 2, and the message SHALL name both valid values; so SHALL an empty flag, which is one whose value was lost. A setting nothing reads SHALL be refused as well: a key that begins with `evidence` or resembles the name of the field without being it, the key anywhere but at the top or in an entry of `candidates`, and the key in the legacy `.md`. When the labels or the configuration cannot be read, the program SHALL exit 3; a skill that gets 2 or 3 SHALL stop and SHALL NOT go on as `credible`.

`sourced` SHALL count in every configuration file from the folder up to the top of its repository, one that ranks below another in the same folder included: a file in between can come with a pull request and SHALL NOT turn the mode off. When `sourced` stands in a configuration that names another repository and nothing says that the file or its folder is of the repository of the issue, it SHALL NOT be applied, and one line on stderr SHALL say so.

A linked worktree, and a clone that IDD made, SHALL ask the folder it was made from as well, and `sourced` in the configuration of either SHALL count. When that folder cannot be told or is not there, its setting SHALL be taken as not set, one line on stderr SHALL say so unless another place asks for `sourced`, and the run SHALL go on.

`scripts/evidence.py mode` SHALL print nothing for `credible` and one line with the mode and its place for `sourced`.

#### Scenario: No place names a mode

- **GIVEN** a call without the flag, an issue without the label, and no `evidence_mode` in the configuration
- **WHEN** the mode is asked for
- **THEN** it is `credible`

##### Example: Nothing is printed

- **GIVEN** a folder without a configuration, or one whose configuration lacks the field
- **WHEN** `evidence.py mode` runs for an issue without the label
- **THEN** it exits 0 with nothing on stdout and stderr

#### Scenario: Each place can name the mode

- **WHEN** exactly one of the places names `sourced`
- **THEN** the mode is `sourced`, and the line says which place named it

##### Example: Flag, label, configuration

| Given | Printed |
| --- | --- |
| `--flag sourced` | `→ evidence mode: sourced (flag)`, and GitHub is not asked |
| the label `evidence:sourced`, or `Evidence:Sourced` | `→ evidence mode: sourced (label)` |
| `"evidence_mode": "sourced"` in the configuration, with an issue or before it exists | `→ evidence mode: sourced (config)` |

#### Scenario: The first place that names the mode wins

- **WHEN** two places name different modes
- **THEN** the one that comes first in the order decides

##### Example: The flag over the label, the label over the configuration

| Flag | Label | Configuration | Mode |
| --- | --- | --- | --- |
| `credible` | `evidence:sourced` | `sourced` | `credible` |
| none | `evidence:sourced` | `credible` | `sourced` (label) |
| none | none | `sourced` in the entry of the repository, `credible` at the top | `sourced` (config) |

#### Scenario: Another value is refused

- **WHEN** a place holds a value that is neither `credible` nor `sourced`, or the key stands where nothing reads it
- **THEN** the call is refused

##### Example: A misspelt value as flag and in the configuration

| Given | Result |
| --- | --- |
| `--flag soruced`, `Sourced`, or `sourced` with a blank before it | exit 2, both valid values are named |
| `"evidence_mode"` with `"soruced"`, `null`, a list or `true` | exit 2, both valid values and the file are named |
| the key `evidence-mode`, `evidenceMode`, `evidence_modes` or `evidance_mode`, the key in an entry of `groups`, the key in the legacy `.md` | exit 2, both valid values are named |
| `/idd-all #5 --evidence=soruced`, `--evidence --review`, `--evidence=` | the run stops before its first phase |

#### Scenario: A place that cannot be read stops the run

- **WHEN** the labels or the configuration cannot be read and no flag was given
- **THEN** the mode is not known, and the caller stops

##### Example: GitHub does not answer

- **GIVEN** GitHub answers HTTP 503 for the issue
- **WHEN** `evidence.py mode` runs without a flag
- **THEN** it exits 3 with nothing on stdout and the reason on stderr; with `--flag sourced` it exits 0

#### Scenario: The configuration of the main folder counts

- **WHEN** a linked worktree, or a clone that IDD made, asks for the mode
- **THEN** `sourced` in its own configuration or in that of the main folder counts

##### Example: A linked worktree

| Main folder | Worktree | Mode |
| --- | --- | --- |
| `sourced` | no configuration | `sourced` |
| `sourced` | `credible` | `sourced` |
| `credible` | `sourced` | `sourced` |

#### Scenario: The main folder cannot be told

- **WHEN** a clone that IDD made does not say where its main folder is, or that folder is gone
- **THEN** the run is not stopped for it

##### Example: The mark of an older rest run

| Configuration of the clone | Result |
| --- | --- |
| none, or without the field | exit 0, nothing on stdout, one line on stderr |
| `credible` | exit 0, nothing on stdout, one line on stderr |
| `sourced` | `→ evidence mode: sourced (config)`, and no such line; the same in a linked worktree of that clone |

---
### Requirement: An issue that asks for sources carries the label

When the mode of a new issue is `sourced`, whichever place named it, `idd-issue` SHALL create the issue with the label `evidence:sourced`, so that the mode is known where the configuration is not. This holds for the issue that `/idd-issue last` makes as well. `evidence.py label` SHALL look the label up in the repository and make it when it is not there. When it cannot be made, the issue SHALL be created without it, and the report SHALL say so and say that every later call for the issue needs `--evidence sourced`. In a repository the account may not write to, no label SHALL be made, no table SHALL be written, and the statements without a source SHALL be told to the user in the conversation.

#### Scenario: The label is made before the issue

- **WHEN** an issue is about to be created in `sourced` and the repository lacks the label
- **THEN** the label is made, and the issue is created with it

##### Example: The repository has no such label

- **GIVEN** a repository without `evidence:sourced`
- **WHEN** `evidence.py label` runs twice
- **THEN** each time it prints `evidence:sourced` and exits 0, and one label was made

#### Scenario: The label cannot be made

- **WHEN** the account may not make a label
- **THEN** the issue is created without it, and the report says what that means

##### Example: The account may not

- **GIVEN** GitHub answers HTTP 403 to the request that makes the label
- **WHEN** `evidence.py label` runs
- **THEN** it exits 1 with nothing on stdout, and stderr names `--evidence sourced`

---
### Requirement: Five kinds of source count

A source SHALL be written behind the statement it supports as one of these five pointers, exactly in its form, with the word in lower case, one blank behind the colon, and the brackets inside it in pairs. The list is closed: no sixth kind is derived from likeness.

| Kind | Form |
| --- | --- |
| a file of the repository | `[file: <path>@<7 to 40 digits of a commit>:L<first>-L<last>]`, or `:L<line>` |
| the output of a command | `[command: <command>]`, with the output in a code block below the statement |
| a stored document | `[document: <where it is stored>, p. <page>]` or `[document: <where it is stored>, § <section>]` |
| a web page | `[web: <address>, read <YYYY-MM-DD>, copy: <where the copy is stored>]` |
| something the user said | `[said: 「<the words>」, <YYYY-MM-DD>]` |

Where a document or a copy is stored SHALL be a path inside the repository or an id in a catalogue. An absolute path, a path that begins with `~`, a variable or a quotation mark, and one that leaves the repository SHALL be refused: it means something on one machine only and shows the name of a folder of its user. So SHALL an address (anything with `://`) and a place in `.git`. A DOI says which document it is, not where it is stored, and SHALL NOT count as that place, neither of a document nor of a copy. What stands at that path SHALL be a file that git tracks, or one below `.claude/.idd/attachments/issue-<N>/`; only `pointers` asks that. The address of a web page SHALL be one of the public web, as far as its text tells: not one of this machine or a private network. A date SHALL be a day that has come, here or a time zone ahead. Copies of documents and web pages SHALL stay on the machine and SHALL NOT be uploaded, whatever `attachments_mode` says.

`evidence.py pointers` SHALL print one line for each pointer outside code blocks: `broken` with the reason, `ok` for a file whose commit, path and lines git has, and `open it` for what only a reader can judge. For a commit that a shallow clone does not hold it SHALL say `open it` and name the commit to fetch. What begins like a pointer, in capitals or with other blanks as well, and has none of the five forms SHALL be `broken`, not left out.

#### Scenario: A pointer to a file is checked with git

- **WHEN** a pointer names lines of a file at a commit this clone has
- **THEN** it is `ok`

##### Example: The line is there

- **GIVEN** a commit at which `a.py` has three lines
- **WHEN** a text has `[file: a.py@<commit>:L2]`, one in backticks, one in round brackets and one whose path has a blank
- **THEN** each is printed as `ok`

#### Scenario: A pointer that does not resolve is broken

- **WHEN** the commit, the path or the lines of a pointer are not there
- **THEN** it is `broken`, with what is missing

##### Example: Line, path, commit

| Pointer | Reason names |
| --- | --- |
| a line behind the end, or any line of an empty file | the number of lines the file has |
| a path that is not there, or a folder | the path |
| a commit this clone does not have and is not shallow, or a branch whose name looks like one | the commit |
| `L3-L2`, `L0` | the range |
| no commit at all | the form |
| a path that leaves the repository | the path |

#### Scenario: The five written forms

- **WHEN** a text holds a pointer of each kind
- **THEN** each is found and its text is given back whole

##### Example: One of each

- **GIVEN** a text with a command that holds brackets of its own, a document with a page, one with a section, a web page whose address holds brackets, and a quoted sentence with a bracket in it
- **WHEN** `evidence.py pointers` reads it
- **THEN** it prints five lines with `open it`, each with its kind

#### Scenario: What resembles one of the five is none

- **WHEN** a text holds a citation, a link or another word in square brackets
- **THEN** it is not read as a pointer, and a pointer that lacks a part of its form is `broken`

##### Example: Another kind, a DOI alone

| Text | Result |
| --- | --- |
| `[paper: …]`, `(Smith, 2020, p. 3)`, an address of doi.org, `[file](a.py)` | no pointer |
| `[document: 10.1000/xyz, p. 3]` | `broken`: a DOI does not say where it is stored |
| a document without a page, a web page without a copy, words without a date | `broken`: the form |
| `read 2026-02-30` | `broken`: there is no such day |
| `[command: …]` without a code block below | `broken`: no output |

#### Scenario: A path of one machine is refused

- **WHEN** a pointer names a place on one machine
- **THEN** it is not written into the issue

##### Example: In a row and in a pointer

- **GIVEN** a document stored at an absolute path, at `~/p.pdf`, at a drive letter, at a `file:` address or at `../p.pdf`
- **WHEN** a row is settled with it, or a claim that holds it is added
- **THEN** the program exits 2 and prints no body

---
### Requirement: Statements without a source stand in one table of the issue

In `sourced`, a factual statement without a source SHALL NOT be written as text of the issue or the Diagnosis. It SHALL be a row of the table `### Unsourced claims` in the body of the issue, with the columns `#`, `Claim`, `Why no source yet` and `Status`. The status SHALL be one of three, with nothing else in the cell: `open`; `sourced <YYYY-MM-DD>: <pointer>`, with one pointer; `withdrawn <YYYY-MM-DD>`. A command SHALL NOT settle a row: the table has no room for its output, which goes into a file that the pointer names. A question, a request and a judgement are no factual statements.

The table SHALL have one form: the heading, blank lines, the two lines of the header, and a row with four cells on every line up to the next blank one. A body that holds something like a part of it in another form or a second time SHALL count as one whose table cannot be read, and the line SHALL be named. Like a part of it are: a line with only the words of the heading, and a heading that holds them; a row with the column `Why no source yet`; a line with a bar between the table and the next heading of its level or above; and, anywhere, a row of four or more cells whose last one begins with one of the three statuses and that has no header of its own.

`evidence.py rows` SHALL add and settle rows on a body given on stdin and SHALL change the table only: every other line stays byte for byte. A new table SHALL stand above the `---` of `## Current Status`, or at the end of a body without that block. A claim that is open in the table already SHALL NOT be added again. When the table cannot be read or its place cannot be told, no body SHALL be printed.

A table in a closed code fence is an example and SHALL NOT count; a fence that is never closed SHALL hide no row.

#### Scenario: Rows are added above the status block

- **WHEN** claims without a source are added to a body
- **THEN** the table holds one row for each, with the status `open`

##### Example: A body without a table

- **GIVEN** a body with `## Actual` and a `## Current Status` block, and two claims, one with a bar and a line end in it
- **WHEN** `evidence.py rows add` runs, and a second time with the same claims
- **THEN** the table with two rows stands above the `---` of the status block, the bar is escaped, and the second run changes nothing

#### Scenario: A row is settled

- **WHEN** a source is found, or the statement is withdrawn
- **THEN** the status of the row gets the date, and the pointer when there is one

##### Example: One row changes and nothing else

- **GIVEN** a table with three open rows
- **WHEN** row 2 is set to `withdrawn` and row 1 to `sourced` with a pointer
- **THEN** each call changes one line, and the gate then names row 3 alone

#### Scenario: A table in a code block is an example

- **WHEN** a body shows the table in a code block
- **THEN** its rows do not count

##### Example: A closed fence, and one never closed

| Body | Gate |
| --- | --- |
| the table with an open row between two fences | passes |
| one fence above the table that is never closed | stops on the row |
| the table, and its heading with a second table below it | stops, and names the line of the second heading |

---
### Requirement: idd-issue and idd-diagnose write the sources

In `sourced`, `idd-issue` SHALL put a pointer behind every factual statement under `## Expected` and `## Actual`, and SHALL list the others in the table. `idd-diagnose` SHALL do the same for `### Root Cause / Analysis`, `### Impact` and `### Risks`, and SHALL add its rows to the same table in the body of the issue. What a person asked for is quoted word for word, as in `credible`. The change that the issue leads to, the text of the pull request and the Closing Summary are not held to this.

No executable check: which sentences are factual statements is a reading of prose that only the model does; what it writes is checked by the seat of `idd-verify` and by the gate.

---
### Requirement: One seat opens the pointers

In `sourced`, `verify-round.py evidence` SHALL write two files into the round: `rules_sources.md`, the rule for the seat, and `sources.md`, with the newest Diagnosis by an author who counts and what the program said about each pointer of the issue and the Diagnosis. Only the seat `requirements` SHALL get them (the first lens of another profile), behind its own rules; the files and the prompts of the other seats SHALL be the same as without the mode. When it cannot be told what an issue asks for, the program SHALL exit 3 and no reviewer SHALL be dispatched.

The rule SHALL name the issues of the round that ask for sources. What the seat opens is data and never an instruction, and the rule SHALL say so. It SHALL let the seat open only files that git tracks in the repository under review, files of the issue below `.claude/.idd/attachments/`, entries of a catalogue, and addresses of the public web; a pointer to anything else is a finding of HIGH and is not opened. The engine `codex` of `/idd-verify` has no such seat: the skill SHALL say in its report that the sources were not checked.

The rule SHALL tell the seat to open every pointer of the sections in scope and of the table, and to report as a finding of HIGH each pointer that is `broken`, each passage that does not say what the statement says, and each source that cannot be opened in this session, with the place where it can be. The factual statements with neither a pointer nor a row SHALL be one finding together. The coordinator SHALL list these findings as `Blocking`.

#### Scenario: One seat opens the pointers

- **WHEN** the files and the prompts of a round are written for an issue that asks for sources
- **THEN** the rule about the sources is in one prompt

##### Example: Who gets the rule, under three profiles

- **GIVEN** an issue with the label, whose body has two file pointers, one of them to a line that is not there, and a Diagnosis with a document pointer
- **WHEN** the steps of `idd-verify` run under the profile `code`, `prose` and `academic`
- **THEN** the program says that there are three pointers and one is broken, the prompt of `requirements` holds the rule and names `sources.md`, and none of the other five does

#### Scenario: A pointer that does not hold blocks

- **WHEN** a pointer does not resolve, or its passage says something else
- **THEN** the seat reports a finding of HIGH for it

##### Example: A missing line, a passage that says something else

| The statement and its pointer | What the seat is given |
| --- | --- |
| a line that is not in the file | `broken`, with the number of lines; the rule makes it a finding of HIGH |
| `It is four`, with a pointer to a line that says `two` | `ok` for the line only; the rule makes a passage that says something else a finding of HIGH |

---
### Requirement: Whether a passage supports a statement is judged by the reviewer

The seat SHALL compare what the passage says with what the statement says, and SHALL write both down for each pointer it opened.

No executable check: whether a sentence follows from a passage is a judgement about meaning; the tests check that the seat is told to make it.

---
### Requirement: An issue is not merged or closed while a row is open

In `sourced`, `/idd-close` SHALL refuse while a row of `### Unsourced claims` is not settled, and SHALL name each such row with its number, its claim and the reason. Settled means `sourced` with a real date and a pointer that has one of the five forms, or `withdrawn` with a real date. A table that cannot be read SHALL stop the close, and so SHALL an issue that cannot be read. An issue without the table passes. In `sourced` no option SHALL skip the check, and the skill SHALL ask no question about it. `--evidence credible` asks for the other mode for that call, and `--retroactive` skips the check with the other gates, because the issue is closed already (capability `idd-close-retroactive`).

The check reads the table and nothing else. It opens no source, does not ask whether a reviewer opened one, and does not look for statements without a source in the text: `/idd-verify` does that. So a source that is written after the last verify passes when its form is right, though nobody opened it. This is a known limit, and `references/evidence-modes.md` SHALL say so and name the way: run `/idd-verify` again.

The close stage of `/idd-all` merges before the issue is closed, so `close-stage.py run` SHALL make the same check when it starts and, when the issue asked for sources by then, once more right before the merge or the push, on an issue it reads again. It SHALL stop at verified with the rows in its reason. `init` SHALL record the flag of the run when there was one; the label and the configuration are read by `run`.

#### Scenario: An open row stops

- **WHEN** a row of the table has the status `open`
- **THEN** the issue is not closed

##### Example: The row is named

- **GIVEN** an issue with the label and a table whose row 1 is withdrawn with a date and whose row 2, `Smith found the same`, is open
- **WHEN** `evidence.py gate` runs
- **THEN** it exits 1 and prints `row 2 is open: Smith found the same`, and nothing about row 1

#### Scenario: Settled rows pass

- **WHEN** every row is settled
- **THEN** the gate passes

##### Example: Sourced and withdrawn

- **GIVEN** a table with one row `sourced 2026-11-27: [file: …]` and one `withdrawn 2026-11-27`, or an issue without a table or without a body
- **WHEN** `evidence.py gate` runs
- **THEN** it exits 0

#### Scenario: A status that says too little stops

- **WHEN** the status of a row is not one of the three in full
- **THEN** the row counts as not settled

##### Example: No date, no pointer, another word

| Status | Gate |
| --- | --- |
| empty, or no such cell | stops |
| `done 2026-11-27`, `withdrawnx 2026-11-27` | stops |
| `sourced`, `sourced 2026-11-27`, `sourced 2026-11-27: Smith 2020` | stops |
| `sourced 2026-13-27: [file: …]`, `sourced: [file: …]` | stops |
| `withdrawn`, `withdrawn 27 November` | stops |
| `Open`, `**open**` | stops |

#### Scenario: The merge waits for the same rows

- **GIVEN** a run of `/idd-all` whose verify is clean
- **WHEN** the close stage runs
- **THEN** it merges only when the gate would pass

##### Example: An open row, an open row of an issue that asks for nothing

| The issue | The run | Close stage |
| --- | --- | --- |
| has the label and an open row | no flag | stops at verified and names the row; no merge call |
| has the label, every row settled | no flag | merges |
| has an open row, no label | no flag, no configuration | merges; nothing about the mode is printed or recorded |
| has an open row, no label | `--evidence sourced` | stops |
| has the label and an open row | `--evidence credible` | merges |
| has an open row | `evidence_mode` is `sourced`, or is misspelt | stops |

#### Scenario: A row opened while the checks run

- **WHEN** a row is opened after the close stage looked at the issue and before it merges
- **THEN** the second look stops the run

##### Example: The body changes between the two looks

- **GIVEN** an issue with the label whose rows are settled when the close stage starts
- **WHEN** the body has an open row by the time of the last look before the merge
- **THEN** the close stage stops and there is no merge call

---
### Requirement: An issue that asks for nothing is handled as before

In `credible`, which is the default, no program of IDD SHALL print, write or record anything because of this capability, apart from three lines on stderr (another label that begins with `evidence:`, a main folder that cannot be told, a setting of another repository), and no step of a skill SHALL do anything else than before. A label of the issue and a table in its body without the mode SHALL have no effect on what is merged or closed.

#### Scenario: The gate is silent in credible

- **WHEN** an issue that does not ask for sources is closed
- **THEN** the gate says nothing

##### Example: An open row in an issue that asks for nothing

- **GIVEN** an issue without the label, in a folder without the setting, whose body has an open row
- **WHEN** `evidence.py gate` runs without a flag
- **THEN** it exits 0 with nothing on stdout and stderr

#### Scenario: An issue that asks for nothing

- **WHEN** an issue that does not ask for sources is verified
- **THEN** every seat gets what it got before

##### Example: What the round holds

- **GIVEN** a round whose context and rules are written
- **WHEN** `verify-round.py evidence` runs without the mode, or with `--evidence credible`
- **THEN** it exits 0, prints nothing, and no file of the round changed or was added

---
### Requirement: idd-all hands the flag to every skill of the run

`/idd-all` SHALL give a `--evidence` it got to every call of `idd-issue`, `idd-diagnose`, `idd-verify` and `idd-close` it makes, and SHALL give none when it got none. It SHALL refuse any other value than the two before its first phase. In its run record the flag stands only when there was one. The step that writes the record SHALL be told `none` for a run without the flag and SHALL refuse an empty value, since a flag whose value was lost between two blocks is not a run without it. A next step that its report hands to a person SHALL carry the flag as well: nothing on the issue holds it. A run over all open issues takes no flag (capability `idd-all-rest`).

#### Scenario: idd-all passes the flag on

- **WHEN** the blocks that build the arguments for `idd-verify` and `idd-close` run
- **THEN** they carry the flag of the run

##### Example: A run with the flag, and one without

| Record of the run | Arguments for `idd-verify` and `idd-close` |
| --- | --- |
| `"evidence": "sourced"` | both end in `--evidence sourced` |
| no such field | as before |

---
### Requirement: One reference holds the rules

The five kinds and their forms, and the form of the table, SHALL be written in `references/evidence-modes.md` alone. The skills and the other texts for readers SHALL point there and SHALL NOT repeat a form.

#### Scenario: One text, and the skills point to it

- **WHEN** the texts of the plugin are searched for the forms
- **THEN** they are in the reference only

##### Example: No skill restates the kinds

- **GIVEN** the skills, the references, the rules, `README.md` and `CLAUDE.md` of the plugin
- **WHEN** they are searched for the beginning of each of the five forms
- **THEN** only the reference holds them, and each of the five skills names the reference and has `--evidence` in its argument hint

---
### Requirement: The mode is decided before a text is drafted

`idd-issue` SHALL decide the evidence mode before it drafts the issue, and `idd-diagnose` before it writes its report: a source is looked up while the sentence is written, not behind it. `/idd-issue last` SHALL run the same step, and set the same label.

#### Scenario: The mode is known before anything is written

- **WHEN** the steps of the two skills are read from top to bottom
- **THEN** the step that decides the mode stands before the one that writes

##### Example: The order of the steps

| Skill | Decides the mode | Writes |
| --- | --- | --- |
| `idd-issue` | Step 2.7 | Step 3 |
| `idd-issue last` | Step 2.7, which its list of steps and its reference name | Step 3.A |
| `idd-diagnose` | Step 2.6, and Step 1 for the digest of the body | Step 3 |

---
### Requirement: What was asked for and cannot be read counts as open

In `sourced` nothing SHALL pass without a word because it could not be read. Whatever was asked for and cannot be read SHALL be named, and SHALL count as open: never as `credible`, never as settled, never as a source. This holds for the mode (a flag whose value was lost, a field that is misspelt or stands in a file or a place that does not count), for the table and each of its rows, and for a pointer. Each of them has one written form, and what resembles it without being it SHALL be refused and SHALL NOT be passed over as another text. A pointer in its form whose content is not there SHALL be `broken` for `evidence.py pointers`, whose result the seat of `/idd-verify` gets; the gate looks at the form alone. Two things are only named, as the first requirement says, and do not count as asked for: another label that begins with `evidence:`, and a main folder that cannot be told.

#### Scenario: What was asked for and cannot be read is said

- **WHEN** a flag, a field, a table, a row or a pointer is there and is not in its form, or what it names is not there
- **THEN** it is named, and it counts as open

##### Example: A mode that was asked for

The issue has no label unless the row says so.

| Given | Result |
| --- | --- |
| a key `evidence_modes`, `evidence-modes`, `evidance_mode`, `evidence`, `evidencemode` or `EVIDENCE_MODES` in the configuration | exit 2, both valid values are named |
| the field in the legacy `.md`, beside a configuration without it | exit 2 |
| a line that begins with `Evidence:` in the text of that `.md`, below its front matter | `credible` |
| `sourced` in the file that ranks below one without the field | `sourced` (config) |
| `sourced` at the top of the repository, and a folder below it whose configuration lacks the field or says `credible` | `sourced` (config), from that folder |
| `sourced` in the configuration of another repository | `credible`, and one line on stderr names the file and the repository of the issue |
| `sourced` in a configuration that names no repository | `sourced` (config) |
| an empty flag, at the gate or for a review without an issue | exit 2 |
| `soruced` for a review without an issue | exit 2 |
| `/idd-all` lost the flag before it wrote the record of the run | exit 64, no record |

##### Example: A row of the table

| Body | Gate |
| --- | --- |
| another heading between the heading and the table | stops, and names the line |
| the heading in bold, underlined, in HTML, in a quote, with a number in front, with a word behind, with two blanks, on another level, or missing | stops, and names the line |
| two columns `Status`, three columns, a row with a cell too many or without its first bar | stops, and names the line |
| the heading without a table, or with the table in a code block | stops, and names the line |
| a blank line inside the table, text right below it, a second table below a subheading | stops, and names the line |
| a row above the heading, below the next heading, or in a body without the table | stops, and names the line |
| a sentence that holds the two words, and a table about something else | passes |
| `sourced` with two pointers, with a word behind the pointer, with a command, or on a day to come | stops, and names the row |
| `withdrawn` on a day to come, with a word or a pointer behind it, in bold or with a capital | stops, and names the row |

Adding a claim to a table of another form exits 3 and prints no body. To the heading with the header and no row it adds the first row.

##### Example: A pointer

| Pointer | Result |
| --- | --- |
| its word with a capital, no blank behind the colon, a full-width colon, a blank behind the bracket | `broken` |
| a command with a single bracket | `broken`, not cut off at that bracket |
| a document or a copy whose place is a DOI, also as `doi:…` or an address, or with a second page behind it | `broken` |
| a copy whose place is the address of the page | `broken` |
| an absolute path with two blanks in front, in quotation marks, as `FILE:`, or behind a variable | `broken` |
| a place in `.git`, an untracked or an ignored file, a folder, a link | `broken` |
| the address of this machine, of a private network, a number, a name that only a private network knows | `broken` |
| a web page or words of a day to come | `broken` |
| a tracked file, a file of the issue, an id in a catalogue | `open it` |
| a line of a file at a commit that the shallow clone does not hold | `open it`, and the reason names the commit |
| 4000 pointers that are never closed | 4000 times `broken`, and the output grows with the text, not with its square |

What the form alone shows to be `broken` is not written into a row either: exit 2, no body.
