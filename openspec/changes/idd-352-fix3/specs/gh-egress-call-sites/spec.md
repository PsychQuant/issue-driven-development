## MODIFIED Requirements

### Requirement: The plan, clarify, residue and chain-audit writes go through the wrapper

The four writes below SHALL be dispatched by `scripts/gh-egress.sh` with `--scrub-attested "$SCRUB_LEVEL"`, after the privacy self-review of `rules/privacy-scrubbing.md`, and SHALL NOT call `gh issue` directly. None of them SHALL be piped into another command: the status of a pipeline is that of its last command, and a refusal would read as success. Each of the four skills SHALL list a `privacy_scrub_gate` task in its Step 0 task list.

| Skill | Write | Verb | When the wrapper refuses or gh fails |
| --- | --- | --- | --- |
| `idd-plan` Step 2 | the Implementation Plan comment | `comment` | the skill stops and does not enter Plan Mode |
| `idd-clarify` Step 6 | the annotated issue body | `edit` | the skill aborts; the issue body is unchanged |
| `idd-close` Step 3.6 | a residue follow-up issue | `create` | that item is recorded as `Not filed`, never as `Filed` |
| `idd-all-chain` Step 0.4 | the proceed-anyway audit block in the root issue body | `edit` | one warning line is printed, the chain goes on, and the Phase 4 report lists the audit that was not written |

`idd-all-chain` SHALL NOT write the root issue body when it could not read the current body; it SHALL then print the `proceed-anyway audit not written` line that Phase 4 lists, and go on. Whether the body was read is decided by the exit status of the read, not by the text: an issue with a title and an empty body was read and SHALL get the audit block. The Vagueness audit that `idd-diagnose` Step 3.4 adds to its Diagnosis comment SHALL end with the exit status of the wrapper, after its scratch file is removed.

#### Scenario: The clarify write is refused

- **WHEN** `idd-clarify` Step 6 runs with an empty `NEW_BODY`
- **THEN** `gh-egress.sh edit` exits 15, the skill aborts, and the issue body is unchanged

#### Scenario: A residue follow-up cannot be filed

- **WHEN** `gh-egress.sh create` refuses the residue follow-up of `idd-close` Step 3.6
- **THEN** the audit block records `Not filed` with the title and the reason, and no issue number is used for that item

##### Example: the four writes that went around the wrapper

| Skill file | The raw line that is gone | What is there instead |
| --- | --- | --- |
| `skills/idd-plan/SKILL.md` | `gh issue comment $NUMBER --repo $GITHUB_REPO --body "$IMPLEMENTATION_PLAN"` | `gh-egress.sh" comment … --scrub-attested "$SCRUB_LEVEL"` |
| `skills/idd-clarify/SKILL.md` | `gh issue edit "$NUMBER" --repo "$GITHUB_REPO" --body "$NEW_BODY"`, piped into `tail -1` | `gh-egress.sh" edit …`, no pipe |
| `skills/idd-close/SKILL.md` | `NEW_ISSUE_URL=$(gh issue create --repo "$GITHUB_REPO"` | `NEW_ISSUE_URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create --repo "$GITHUB_REPO"`, and a `Not filed: ` line |
| `skills/idd-all-chain/SKILL.md` | `gh issue edit "$ROOT_ISSUE" -R "$GITHUB_REPO" --body "$NEW_BODY"` | `gh-egress.sh" edit …`, and `audit not written` when the body cannot be read |
| all four | — | `TaskCreate(name="privacy_scrub_gate"` in Step 0 |

##### Example: what the two audit blocks do with a failed read and a failed write

| Block | Read | Wrapper | Exit | Result |
| --- | --- | --- | --- | --- |
| `idd-diagnose` Step 3.4 E | the comment | 0 | 0 | the comment keeps its text and gains the audit; with a deferred record in it, a summary asks a person to look at it (capability `plain-summary`) |
| `idd-diagnose` Step 3.4 E | the comment | 10 | 10 | stderr names the status; no scratch file is left |
| `idd-all-chain` Step 0.4 | an empty body | 0 | 0 | the body is the audit block |
| `idd-all-chain` Step 0.4 | gh fails | not called | 0 | stderr: `proceed-anyway audit not written` |
| `idd-all-chain` Step 0.4 | an empty body | 11 | 0 | stderr: `proceed-anyway audit not written (gh-egress exit 11)` |

---
### Requirement: A body that could not be read is not written back

A step that reads an issue body or a comment, adds a block and writes the whole text back SHALL NOT write when the read failed. The exit status of the read decides, not the text: an empty body was read and SHALL be written, and what a failed read printed SHALL NOT be taken for the body. The step SHALL print one line that says the block was not written, and the run SHALL go on. The text SHALL be read in the same call that writes it, not taken from an earlier step: what was written in between would be lost. The four code blocks of the Example below SHALL behave as it says.

#### Scenario: The Diagnosis comment cannot be read back

- **WHEN** the audit block of `idd-diagnose` Step 3.4 runs and `gh api` exits with a code other than 0
- **THEN** `gh-egress.sh` is not called, one line on stderr says that the audit was not written, the block exits 1, and the Diagnosis comment is unchanged

##### Example: a body that could not be read is not written back

| Block | Read | Exit | Result |
| --- | --- | --- | --- |
| `idd-diagnose` Step 3.4 E | gh fails, and prints an error as JSON on stdout | 1 | nothing is written; stderr: `讀不到原本的留言` |
| `idd-diagnose` Step 3.4 E | an empty comment | 0 | the comment is the audit |
| `idd-issue` `--parent` handler | gh fails | 1 | nothing is written; stderr names the parent |
| `idd-issue` `--parent` handler | an empty body | 0 | the body gets the entry of the child |
| `idd-issue` `--blocked-by` handler, Layer 2 | gh fails | 0 | nothing is written; stderr names the child; the native dependency is still tried |
| `idd-issue` `--blocked-by` handler, Layer 2 | the child, edited after it was created | 0 | the edit stays, the blockquote lines come before it |
| `idd-issue` Step 4.6, after a failed `/idd-clarify` | the body | 0 | the body keeps its text and gains the placeholder, and a summary asks for the answer (capability `idd-clarify`) |
| `idd-issue` Step 4.6, after a failed `/idd-clarify` | gh fails | 0 | nothing is written; stderr says so, and Step 4.7 follows |

---
### Requirement: An issue body is not changed on its way through a skill

A block of a skill that reads an issue body, changes one place in it and writes the whole body back SHALL give the same result in bash and in zsh, and every byte outside that place SHALL be the byte that was read, except line breaks at the end of the body. `idd-all-chain` (the proceed-anyway audit) SHALL compose the new body with `scripts/issue-body.py`, and `idd-clarify --status` with `scripts/clarity-rows.py`. In a body with a summary, the item that says what a person has to do belongs to the place that `idd-clarify --status` changes (capability `idd-clarify`, requirement "The summary of an issue body follows its Clarity rows"). No block in a skill, a reference or a rule SHALL pass a variable into a pipe through `echo`: the `echo` of zsh reads backslash sequences in its argument. What `gh` prints on stderr SHALL NOT become part of a body that is written back.

`clarity-rows.py apply` SHALL exit 3 when the body has no `### Clarity Surface` block and 4 when the row does not exist, and SHALL print no body in either case; the skill then writes nothing.

#### Scenario: A body with LaTeX in it

- **GIVEN** an issue body without a summary that holds `$\nu \equiv \theta$` and `$a \cdot b$`, a Clarity Surface table and a Current Status
- **WHEN** the audit block of `idd-all-chain`, or Steps 3, 5b and 6 of `idd-clarify --status resolved=1,…`, run in zsh
- **THEN** the body that is sent differs from the body that was read only in the audit block, or only in the Status cell of row 1

##### Example: bodies with backslashes

| Block, in bash and in `zsh -f` | Result |
| --- | --- |
| `idd-all-chain` audit | the body that was read, with the audit block above its first `---` |
| `idd-clarify --status`, row 1, a reason with `\cdot`, `\nu` and a bar | one cell changed; the bar is written `\|` |
| `idd-clarify --status`, row 2, the last one without an answer, in a body with a summary | that cell and the item of the summary changed, nothing else |
| `idd-clarify --status`, row 9 of 2 | exit 1, nothing sent, stderr names `rows 1..2` |
| `idd-clarify --status`, the read fails | exit 1, nothing sent |
| `idd-diagnose` Step 0.5, unattended, the table stands after a `\cdot` | refused with `SURFACED=2` |
