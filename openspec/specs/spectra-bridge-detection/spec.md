# spectra-bridge-detection Specification

## Purpose

Defines which signals tell an IDD skill that it was called in the middle of a spectra-discuss session, so that it saves a bookmark and prints a resume prompt (the bridge of `rules/spectra-bridge.md`), and which facts are not such a signal. It exists so that the state of the repository is not read as where a call came from.

## Requirements

### Requirement: Open Spectra changes do not turn the spectra bridge on

The detection block of `skills/idd-comment/SKILL.md` Step 0.7 SHALL set `SPECTRA_BRIDGE_ACTIVE=1` when at least one of these holds, and SHALL leave it `0` otherwise: the `--resume-spectra` value is not empty; the `--source` value contains `spectra-discuss`, in any letter case; a bridge file whose `active_spectra_session` is `true` exists at `.claude/.idd/state/bridge.json`, or at the legacy path `.claude/state/idd-bridge.json` when the new path has no file. When both files exist, the block SHALL read only the one at the new path. Open Spectra changes in the repository SHALL NOT be a signal, and the block SHALL NOT run the `spectra` command. The places that list the signals for a reader SHALL NOT list open or in-flight Spectra changes, whether the sentence is in English or in Chinese: the detection table of `rules/spectra-bridge.md`, the Step 0 task description of `idd-comment`, and the sentence of the plugin's `CLAUDE.md` and of its `README.md` that lists them. A row of the detection table SHALL NOT mention Spectra changes at all. The three sentences may say that open changes do not count; they are checked as the requirement "The three sentences that list the bridge signals are pinned verbatim" says, not by a judgment of their wording. The `CLAUDE.md` and `README.md` sentences SHALL name `active_spectra_session` for the bridge file. Step 7 of the skill, which writes the bookmark and prints the resume prompt, SHALL be headed as applying only when `SPECTRA_BRIDGE_ACTIVE=1`.

#### Scenario: A comment in a repository that has open changes

- **GIVEN** a repository with eight open Spectra changes, none of them about the comment being posted
- **AND** `/idd-comment` is called without `--resume-spectra`, with a `--source` that does not mention spectra-discuss, and no bridge file exists
- **WHEN** Step 0.7 runs
- **THEN** `SPECTRA_BRIDGE_ACTIVE` stays `0`, so Step 7 does not apply: no bookmark is written and no resume prompt is printed

##### Example: what turns the spectra bridge on

In every row the block does not run `spectra`.

| `--resume-spectra` | `--source` | Bridge file | Open Spectra changes | `SPECTRA_BRIDGE_ACTIVE` |
| --- | --- | --- | --- | --- |
| empty | empty | none | 8 | `0` |
| empty | empty | none | none | `0` |
| `my topic` | empty | none | none | `1` |
| empty | `Spectra-Discuss session` | none | none | `1` |
| empty | empty | new path, `active_spectra_session: true` | none | `1` |
| empty | empty | legacy path only, `active_spectra_session: true` | none | `1` |
| empty | empty | new path, `active_spectra_session: false` | 8 | `0` |
| empty | empty | new path, `active_spectra_session: false`, and legacy path, `active_spectra_session: true` | none | `0` |

##### Example: where the bridge signals are listed

| Place | Lists open or in-flight Spectra changes | Names `active_spectra_session` for the bridge file |
| --- | --- | --- |
| the rows of the detection table in `rules/spectra-bridge.md` | no | yes |
| the `detect_spectra_context` task description in `skills/idd-comment/SKILL.md` | no, by the pinned text | not checked |
| the "Step 0.7 Detect" sentence of the plugin's `CLAUDE.md` | no, by the pinned text | yes |
| the "Step 0.7 Detect" sentence of the plugin's `README.md` | no, by the pinned text | yes |

##### Example: Step 7 applies only when the bridge is on

| Place | Says |
| --- | --- |
| the heading of Step 7 in `skills/idd-comment/SKILL.md` | `僅當 SPECTRA_BRIDGE_ACTIVE=1` (only when it is 1) |


<!-- @trace
source: idd-525-fix4
updated: 2026-12-16
tests:
  - plugins/issue-driven-dev/scripts/tests/spectra-bridge-detect/test.sh
-->

---
### Requirement: Conversation context does not turn the spectra bridge on

What the model that runs a skill knows from the conversation SHALL NOT be a signal: the three signals read by the detection block are the only ones. The detection table of `rules/spectra-bridge.md` SHALL have exactly three signal rows, for the `--resume-spectra` flag, the `--source` argument and the bridge file, and SHALL NOT have a row for conversation context. Below the table, the Detection section of the rule SHALL say that conversation context is not a signal and that a call made in the middle of a spectra-discuss session passes `--resume-spectra`. Below its block, Step 0.7 of `skills/idd-comment/SKILL.md` SHALL say the same in one line that names `--resume-spectra`. Both lines SHALL say that the user gives the flag and that the model running the skill does not add it from the conversation. The skill's rule that a spectra context must not be ignored silently SHALL tie the resume prompt to `SPECTRA_BRIDGE_ACTIVE=1` as Step 0.7 decides it, SHALL say that this is not inferred from the conversation, and SHALL state the exception of `rules/spectra-bridge.md`: when the topic is empty, no resume prompt is printed, only the line that tells the user to run again with `--resume-spectra`.

#### Scenario: A comment posted in the middle of a spectra-discuss session

- **GIVEN** a spectra-discuss session in which `/idd-comment` is called without `--resume-spectra`, with a `--source` that does not mention spectra-discuss, and no bridge file exists
- **WHEN** Step 0.7 runs
- **THEN** `SPECTRA_BRIDGE_ACTIVE` stays `0`
- **AND** the same call with `--resume-spectra="<topic>"`, given by the user, turns the bridge on

##### Example: what the rule and the skill say about conversation context

| Place | What it holds |
| --- | --- |
| the signal rows of the detection table in `rules/spectra-bridge.md` | three: the `--resume-spectra` flag, the `--source` argument, the bridge file |
| every row of that table | no mention of conversation context, in English or as `對話脈絡` |
| the text below that table, inside the Detection section | one line that says conversation context is not a signal, that a call from a spectra-discuss session passes `--resume-spectra`, that `The user gives` the flag, and that the model `does not add it from the conversation` |
| the text below the block of Step 0.7 in `skills/idd-comment/SKILL.md` | one line that says `對話脈絡` is not a signal (`不是訊號`), names `--resume-spectra`, says the user gives it (`由使用者帶`) and that the model does not add it from the conversation (`不從對話自己補上`) |
| the rule `Spectra context 不可靜默忽略` in the same file | names `SPECTRA_BRIDGE_ACTIVE=1`, says `不從對話推斷` (not inferred from the conversation), and states that with an empty topic (`主題是空的`) no resume prompt is printed (`不印 resume prompt`) |

<!-- @trace
source: idd-525-fix3
updated: 2026-12-16
code:
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/spectra-bridge-detect/test.sh
-->

---
### Requirement: The three sentences that list the bridge signals are pinned verbatim

The suite spectra-bridge-detect SHALL hold the exact text of the three sentences that list the bridge signals for a reader: the `detect_spectra_context` task description in `skills/idd-comment/SKILL.md`, and the "Step 0.7 Detect" sentence of the plugin's `CLAUDE.md` and of its `README.md`. It SHALL fail when one of those lines differs from its pinned text, or when there is not exactly one such line, with a message that says a person must read the changed sentence and, when it does not list open Spectra changes as a signal, update the pin. No automated judgment of whether a sentence lists open changes SHALL be used for these sentences: three rounds of review of #525 (verify rounds 1 and 2, and a Codex review of the branch carried onto main) each found a new wording that the text judgment of the time read wrongly, so the maintainer chose on 2026-12-16 to pin the text and leave the reading to a person.

#### Scenario: A sentence that lists the signals is edited

- **GIVEN** the "Step 0.7 Detect" sentence of the plugin's `README.md` is changed in any way
- **WHEN** the suite spectra-bridge-detect runs
- **THEN** it fails, and the message says that a person must review the changed sentence and update the pin

##### Example: the three sentences that list the bridge signals

| Place | Found by the line that contains | Checked |
| --- | --- | --- |
| the task description in `skills/idd-comment/SKILL.md` | `name="detect_spectra_context"` | equal to the pinned text |
| the plugin's `CLAUDE.md` | `Step 0.7 Detect` | equal to the pinned text |
| the plugin's `README.md` | `Step 0.7 Detect` | equal to the pinned text |

<!-- @trace
source: idd-525-fix4
updated: 2026-12-16
tests:
  - plugins/issue-driven-dev/scripts/tests/spectra-bridge-detect/test.sh
-->