## MODIFIED Requirements

### Requirement: idd-comment errata SHALL route by comment author

`/idd-comment --type errata --target-comment <id>` SHALL resolve the target comment's author. When the author is the authenticated `gh` user, the skill SHALL delegate to `/idd-edit comment:<id> --correct --repo <the repository it checked the author in>` with the supplied scope or section and a `--note`, and SHALL NOT post a separate errata comment. When the author is anyone else, the repository OWNER and a bot included, the skill SHALL post the errata comment only and SHALL NOT attempt to modify the target comment. When `/idd-edit` refuses the correction or its write fails (exit 4), the skill SHALL post the errata comment instead and state that the in-place correction did not succeed — summarising the correction file, except when the refusal was `egress`, where it SHALL state only that the correction was refused by the egress gates and SHALL NOT restate its content; when its arguments are rejected (exit 2, 3 or 5, which includes a correction file the path gate refused) the skill SHALL post nothing, SHALL NOT read the correction file by other means, and SHALL report the argument error; when `/idd-edit` exits 7 (written but not confirmed) it SHALL report that and post nothing; when it exits 9 (declined) it SHALL post nothing and report it. When the author cannot be determined, the skill SHALL post the errata comment and SHALL NOT modify the target. After posting an errata comment because the in-place correction of the user's own comment did not succeed (exit 4), the skill SHALL propose `/idd-edit comment:<id> --prepend-note` pointing to the errata comment, under that skill's own preview and confirmation; anyone else's comment, the OWNER's and a bot's included, SHALL receive no note (user decision 2026-10-17).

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

#### Scenario: Collaborator comment left untouched

- **WHEN** the errata target comment was authored by anyone other than the authenticated `gh` user — a collaborator, the repository OWNER, or a bot
- **THEN** the skill SHALL post the errata comment, SHALL NOT call `/idd-edit`, and the target comment SHALL be unchanged
