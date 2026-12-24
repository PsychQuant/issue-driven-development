## ADDED Requirements

### Requirement: A verify report SHALL NOT be corrected in place

`validate-target` with the mode `--correct` SHALL refuse a comment that is a verify report with exit 4, also when the authenticated `gh` user wrote it, and `correct-prepare` SHALL then report the target as `REASON=R5` and leave the comment as it is. A verify report is a comment whose first line begins with `## Verify: #` and a digit; blank lines and lines that hold one whole HTML comment are not counted as its first line, as the verify gate reads it. The refusal SHALL point to `/idd-comment --type errata` and SHALL say that no note is put on the report either.

The reason: the gate that merges and closes reads only a report that was not edited after it was posted (capability `idd-pr-hitl-modes`), so a corrected sentence would turn a clean report into one that cannot be read and cost a whole round of verify. The other modes of `/idd-edit`, which show a preview and ask, are not refused.

#### Scenario: A sentence of the run's own verify report is wrong

- **GIVEN** a verify report posted by the authenticated `gh` user, with a wrong sentence outside its findings
- **WHEN** `/idd-edit comment:<id> --correct` or `/idd-comment --type errata --target-comment <id>` runs on it
- **THEN** the report is not edited, and the refusal points to an errata comment

##### Example: which comments --correct takes for a verify report

| The user's own comment begins with | `validate-target … --correct` |
| --- | --- |
| `## Verify: #42`, also with text after the number, with blank lines or a `<!-- idd:comment type=verify -->` line before it, or with CRLF line ends | exit 4 |
| `## Diagnosis`; `## Verification: #42`; `## Verify (via PR #7)`; `> ## Verify: #42`; `Verify: #42`; nothing | exit 0 |
| `## Implementation Complete`, with a `## Verify: #42` line further down | exit 0 |

## MODIFIED Requirements

### Requirement: idd-comment errata SHALL route by comment author

`/idd-comment --type errata --target-comment <id>` SHALL resolve the target comment's author. When the target is a verify report (requirement "A verify report SHALL NOT be corrected in place"), whoever posted it, the skill SHALL do as for a comment of anyone else, and SHALL NOT propose a note on it. Otherwise, when the author is the authenticated `gh` user, the skill SHALL delegate to `/idd-edit comment:<id> --correct --repo <the repository it checked the author in>` with the supplied scope or section and a `--note`, and SHALL NOT post a separate errata comment. When the author is anyone else, the repository OWNER and a bot included, the skill SHALL post the errata comment only and SHALL NOT attempt to modify the target comment. When `/idd-edit` refuses the correction or its write fails (exit 4), the skill SHALL post the errata comment instead and state that the in-place correction did not succeed — summarising the correction file, except when the refusal was `egress`, where it SHALL state only that the correction was refused by the egress gates and SHALL NOT restate its content; when its arguments are rejected (exit 2, 3 or 5, which includes a correction file the path gate refused) the skill SHALL post nothing, SHALL NOT read the correction file by other means, and SHALL report the argument error; when `/idd-edit` exits 7 (written but not confirmed) it SHALL report that and post nothing; when it exits 9 (declined) it SHALL post nothing and report it. When the author cannot be determined, the skill SHALL post the errata comment and SHALL NOT modify the target. After posting an errata comment because the in-place correction of the user's own comment did not succeed (exit 4), the skill SHALL propose `/idd-edit comment:<id> --prepend-note` pointing to the errata comment, under that skill's own preview and confirmation; anyone else's comment, the OWNER's and a bot's included, SHALL receive no note (user decision 2026-10-17).

#### Scenario: Own comment corrected in place

- **WHEN** a user runs `/idd-comment #351 --type errata --target-comment 5805214375 --section "### Strategy" --correction-file fixed.md` and comment 5805214375 was written by the authenticated `gh` user
- **THEN** no new comment SHALL be posted and `/idd-edit comment:5805214375 --correct --section "### Strategy"` SHALL run, showing its preview and writing without asking

#### Scenario: Own comment, correction refused

- **WHEN** the errata target is the user's own plain comment and `/idd-edit --correct` exits 4 with a reason other than `egress`
- **THEN** the skill SHALL post an errata comment summarising the correction and stating that the in-place correction did not succeed, then propose `/idd-edit --prepend-note` pointing to it

##### Example: the errata pointer on the user's own comment

| The comment begins with | Pointer proposed | Where the note goes |
| ----------------------- | ---------------- | ------------------- |
| `stale analysis` | yes | on top |
| `## Diagnosis` | yes | below the heading |

#### Scenario: Own comment, correction declined or unverified

- **WHEN** `/idd-edit --correct` exits 9 (declined) or 7 (written but not confirmed)
- **THEN** the skill SHALL post nothing and report the outcome

#### Scenario: The run's own verify report

- **WHEN** the errata target is a comment by the authenticated `gh` user that opens with `## Verify: #42`
- **THEN** the skill SHALL post the errata comment, SHALL NOT call `/idd-edit`, and the report SHALL be unchanged

#### Scenario: Collaborator comment left untouched

- **WHEN** the errata target comment was authored by anyone other than the authenticated `gh` user — a collaborator, the repository OWNER, or a bot
- **THEN** the skill SHALL post the errata comment, SHALL NOT call `/idd-edit`, and the target comment SHALL be unchanged
