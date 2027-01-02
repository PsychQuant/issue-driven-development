## MODIFIED Requirements

### Requirement: /idd-clarify SHALL operate in two dispatch modes (scan / update)

The `/idd-clarify` skill SHALL dispatch on presence of `--status` flag at invocation time. Without `--status` → scan mode: parse issue body for terminology / ambiguity / missing-context candidates against the terminology library; emit `### Clarity Surface` annotation block at issue body tail, and then, with a person present, ask the unanswered rows (requirement "The unanswered rows are asked where a person can answer"). With `--status action=row[,reason]` → update mode: locate the named row and mutate only its status enum field, preserving all other row content; the summary of the body follows in the same write (requirement "The summary of an issue body follows its Clarity rows"). `--status` MAY be given several times; every one SHALL be kept, and they SHALL be written in one write or not at all. A `--status` without a value SHALL be refused, not read as scan mode. Update mode SHALL ask nothing: it is the interface for scripts and other non-interactive use, a thin wrapper of `scripts/clarity-rows.py apply`.

#### Scenario: Scan mode without status flag

- **WHEN** `/idd-clarify #42` is invoked with no `--status` flag
- **THEN** the skill SHALL execute scan mode and emit a `### Clarity Surface` block to the issue body

#### Scenario: Update mode with status flag

- **WHEN** `/idd-clarify #42 --status resolved=2,user-confirmed-canonical-term` is invoked
- **THEN** the skill SHALL execute update mode, locate row 2 in the existing `### Clarity Surface` block, and change its status from previous value to `resolved` with the reason field set

#### Scenario: Several rows in one call

- **WHEN** `/idd-clarify #42 --status resolved=1,a --status dismissed=3` is invoked
- **THEN** both rows change in one write, and when one of the two cannot be applied neither is written

##### Example: every --status reaches the helper

| Arguments | `STATUS_ARGS` after Step 1 |
| --- | --- |
| `#8 --status 'resolved=1,a b' --status dismissed=3` | `--status`, `resolved=1,a b`, `--status`, `dismissed=3` |
| `#8 --status` | `--status` and an empty value: update mode, and the helper refuses it |
| `#8` | empty: scan mode |

---
### Requirement: Update mode SHALL preserve IC_R007 verbatim discipline

Update mode SHALL modify only the status enum field of the named rows. The skill SHALL NOT alter the Source quoted excerpt (IC_R007 verbatim preservation), Type field, Question for you field, or any other row content. Update mode SHALL NOT alter any other row beyond the named ones, nor any issue body content outside the `### Clarity Surface` blocks, with one exception: the item of the summary that says what a person has to do (requirement "The summary of an issue body follows its Clarity rows"). The same holds for the answers written after the rows were asked.

The rows are written by `scripts/clarity-rows.py` (requirement "One helper lists the unanswered rows and writes several back at once"). This requirement names the third column by the name the skill writes since #294 (`Question for you`), and the suite `clarify-question-column` checks that column in the examples of the skill.

#### Scenario: Update mode preserves Source field

- **WHEN** `/idd-clarify #42 --status resolved=2,reason text` is invoked and row 2 has Source `"particularly important variables in MLM"`
- **THEN** after invocation, row 2 Source SHALL still be `"particularly important variables in MLM"` verbatim — only the Status field SHALL change to `resolved`

#### Scenario: Update mode does not affect other rows

- **WHEN** update mode targets row 2, and rows 1 and 3 exist in the block
- **THEN** rows 1 and 3 SHALL remain unchanged in all fields after the update completes

##### Example: what an answer changes

| The body | Changed by an answer to row 2 |
| --- | --- |
| has no summary | the Status cell of row 2 |
| has a summary, and row 2 is the last one without an answer | that cell, and the item of the summary |

---
### Requirement: The summary of an issue body follows its Clarity rows

An issue body may open with a summary that says what a person has to do (capability `plain-summary`). While a row of its `### Clarity Surface` has no answer (`surfaced`, `deferred` with any reason, a value the gate does not know, or no Status cell), that item SHALL begin with the sentence `ASK` of `scripts/clarity-rows.py`, in the language of the item; when every row has an answer the sentence SHALL be gone, and `沒有` or `Nothing` stands there when nothing else is left. An item whose text stands in a list below its line, directly or behind a blank line, and not on it, gets the sentence on that line, and an empty line again. When the sentence cannot be taken back, because the summary or the fold has another form by then, the answers SHALL be written all the same, the sentence stays, and one line on stderr SHALL say that the summary was not changed. Nothing else in the body SHALL change for it, and a body without such a summary SHALL stay as it is.

Whoever adds rows to an issue body SHALL pass the new body through `clarity-rows.py summary` in the same write: Step 6 of `/idd-clarify`, Step 4.6 of `/idd-issue` with its placeholder, and `/idd-issue --multi-finding`, which drafts the rows itself, before it creates the issue. `clarity-rows.py apply` SHALL do the same by itself, except when every entry is `later`. When the body has such a summary and no `python3` on PATH has the pinned Markdown parser, both SHALL exit 6 and print no body.

#### Scenario: The summary of the body follows the rows

- **GIVEN** an issue body whose summary asks nothing of a person
- **WHEN** a scan adds a `surfaced` row, and later the row is answered
- **THEN** the summary first asks a person to answer the rows, and then asks nothing again

##### Example: what the summary asks for

| The rows | The item before | The item after |
| --- | --- | --- |
| one is `surfaced`, `open`, or deferred with the registered reason | 沒有, or Nothing in English | `ASK` in that language |
| the same | another sentence | `ASK`, then the other sentence |
| some were answered by `apply`, one is left | `ASK` | `ASK` |
| all were answered by `apply` | `ASK`, or `ASK` and another sentence | 沒有, or the other sentence |
| `later` for each row | 沒有 | 沒有: the body as it was, byte for byte |
| one waits, then it is answered by `apply` | empty, with a list below it, also behind a blank line | `ASK`, then empty again; the list stays |
| all were answered by `apply`, and somebody edited the body so that its fold is not whole | `ASK` | `ASK`; the answers are written, and one line says that the summary was not changed |
| one waits in the draft of a `--multi-finding` issue | 沒有 | `ASK` |
| one waits, the first `python3` on PATH has no parser for Markdown, a later one has | 沒有 | `ASK` |
| one waits, no `python3` on PATH has the parser | 沒有 | exit 6, no body |
