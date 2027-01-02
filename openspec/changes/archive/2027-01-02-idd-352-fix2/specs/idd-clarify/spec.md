## MODIFIED Requirements

### Requirement: The summary of an issue body follows its Clarity rows

An issue body may open with a summary that says what a person has to do (capability `plain-summary`). While a row of its `### Clarity Surface` has no answer (`surfaced`, `deferred` with any reason, a value the gate does not know, or no Status cell), that item SHALL begin with the sentence `ASK` of `scripts/clarity-rows.py`, in the language of the item; when every row has an answer the sentence SHALL be gone, and `沒有` or `Nothing` stands there when nothing else is left. An item whose text stands in a list below its line, and not on it, gets the sentence on that line, and an empty line again. Nothing else in the body SHALL change for it, and a body without such a summary SHALL stay as it is.

Whoever adds rows to an issue body SHALL pass the new body through `clarity-rows.py summary` in the same write: Step 6 of `/idd-clarify`, Step 4.6 of `/idd-issue` with its placeholder, and `/idd-issue --multi-finding`, which drafts the rows itself, before it creates the issue. `clarity-rows.py apply` SHALL do the same by itself, except when every entry is `later`. When the body has such a summary and no `python3` on PATH has the Markdown parser, both SHALL exit 6 and print no body.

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
| one waits, then it is answered by `apply` | empty, with a list below it | `ASK`, then empty again; the list stays |
| one waits in the draft of a `--multi-finding` issue | 沒有 | `ASK` |
| one waits, the first `python3` on PATH has no parser for Markdown, a later one has | 沒有 | `ASK` |
| one waits, no `python3` on PATH has the parser | 沒有 | exit 6, no body |
