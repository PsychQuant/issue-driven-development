## MODIFIED Requirements

### Requirement: Unattended, a post that needs a person first is not sent

In an unattended run, a post that needs a person's answer before it may be sent SHALL NOT be sent, SHALL be recorded as one line, and SHALL NOT stop the run. "Needs a person first" is a closed list of two cases, not extended by likeness: (1) the privacy self-review at the `enforce` level found text to redact, which `rules/privacy-scrubbing.md` sends only after the user confirms; (2) a reply whose points come from text the user pasted, which needs the user's explicit consent. The run SHALL NOT attest a level it did not review, SHALL NOT attest a lower level, and SHALL NOT fall back to a raw `gh` call to get the post through.

`scripts/lib/unattended-state.sh` SHALL provide `record_not_sent <repo_root> <what> <why>`, which appends `Not sent: <what> — <why>` on one line and refuses (exit 2) an empty `<what>`, and `list_not_sent <repo_root>`, which prints the lines and prints nothing when there are none. `mark_unattended` SHALL empty the list and `clear_unattended` SHALL remove it. `idd-all` (Phase 6) SHALL print the lines of `list_not_sent` before they clean up. The other refusals of `gh-egress.sh` (exit 10 to 15) and the cloud-session exits 16 and 17 are outside this requirement.

#### Scenario: An enforce-level review finds something in an unattended run

- **WHEN** an unattended run is about to comment on a third-party repository and its self-review finds a collaborator's name to redact
- **THEN** the comment is not sent, `record_not_sent` adds one line that names the action and its target and not the text, the run goes on, and the final report prints that line

##### Example: what an unattended run does with a post that needs a person

| Calls, in order | `list_not_sent` prints |
| --- | --- |
| none | nothing |
| `mark_unattended`; `record_not_sent R "comment on #12" "enforce: the review found text to redact"`; `record_not_sent R` with a two-line `<what>` and a reason | two lines, in order, each on one line |
| then `record_not_sent R "" "why"` | exit 2; still two lines |
| then `record_not_sent R "edit of #14" ""` | a third line ending in `no reason given` |
| then `mark_unattended` again | nothing |
| `record_not_sent`, then `clear_unattended` | nothing; the file is gone |

### Requirement: The title and the body of a pull request go through the wrapper

`scripts/gh-egress.sh` SHALL take two verbs for pull requests, and the text they send SHALL pass every gate an issue write passes, in a local session and in a cloud session: the attestation (`--scrub-attested`), the home-path net and the `~/.claude.json` net on the title and the body, the mention net on the body, the empty-body guard, the email net, and in a cloud session the privacy line and the hold of the session. The exit codes SHALL be those of the other verbs: 10 and more is a refusal of the wrapper, a code below 10 is that of `gh`.

- `pr-create --repo R --title T (--body B | --body-file F) --base D --head H` SHALL open a pull request with one `POST repos/R/pulls` whose JSON holds `title`, `body`, `head` and `base`, after one read of the repository, and SHALL print the URL GitHub answers with on one line. Title, body, base and head are all required; a positional argument and every other flag SHALL be refused with exit 14.
- `pr-edit <number|URL> [--repo R] [--title T] [--body B | --body-file F]` SHALL change the title, the body or both with one `PATCH repos/R/pulls/N`, after one read of that pull request; when the read fails nothing is written. At least one of title and body is required. It overwrites, so the empty-body guard SHALL apply to it as to `edit`: a body of fewer than 10 visible characters is refused with exit 15 unless `--allow-empty-body` is given.

`--base` and `--head` SHALL take the next argument as their value, as the transport does, and SHALL NOT be part of the digest `--shown` names: that digest is the title and then the body, the same one `scripts/publish-gate.sh` computes for the pull request text, so that one approval of the person serves both.

Every code block of a skill or a reference that opens or rewrites a pull request SHALL call these verbs: `idd-implement` Step 5.5, `references/pr-flow.md`, and `idd-all` Phase 5 (open with `pr-create`; refresh the open one with `pr-edit`, sending the title along only when `PR_SHOWN` is set). `idd-all` Phase 5 SHALL resolve the privacy level in the block that sends, and SHALL say, when the pull request was not opened, whether the wrapper refused the text or `gh` failed. When `pr-edit` of the open pull request fails, `idd-all` Phase 5 SHALL NOT say that the body was refreshed: it SHALL stop the run with exit 1 and say that the open pull request keeps its earlier text, and whether the wrapper refused the text or `gh` failed. In a rest run `close-stage.py push` opens or refreshes the pull request itself; before that call the block SHALL run `gh-egress.sh check` on the title and the body file, and when it refuses SHALL push the branch without opening or changing a pull request and print one line for the report.

Limits — the complete list: (1) `close-stage.py` still calls `gh pr create` and `gh pr edit` itself; the check before it covers the same text, and nothing checks a call of `close-stage.py push` made outside `idd-all`; (2) the message of a merge commit (`commit_title`, `commit_message`) is not a pull request title or body and passes no gate here; (3) review comments and review bodies are not covered by these verbs.

#### Scenario: A pull request body holds a home path

- **WHEN** `gh-egress.sh pr-create` runs in a local session with an attestation and a body that holds `/Users/alice/x.sh`
- **THEN** it exits 10 and no request reaches GitHub

#### Scenario: The person was shown the title and the body in a cloud session

- **WHEN** the session has a show-first hold, is attended, and `pr-create` runs with `--shown` naming the digest of the title and the body that `publish-gate.sh` was given
- **THEN** the pull request is opened; without `--shown`, or unattended, it exits 17

##### Example: what pr-create and pr-edit send and refuse

| Call (with `--scrub-attested warn` unless the row says otherwise) | Result |
| --- | --- |
| `pr-create --repo o/r --title "A title (#5)" --base main --head idd/5-x --body "Refs #5, a clean body"` | exit 0; one `POST repos/o/r/pulls` with `{"title","body","head","base"}`; stdout is one URL line |
| the same without `--scrub-attested` | exit 13; nothing written |
| the same with a home path in the body, or in the title | exit 10 |
| the same with `@victim` in the body | exit 11 |
| the same with a body of white space | exit 15 |
| the same with an email address, at `enforce` | exit 10 |
| the same without `--base`, `--head`, `--title` or a body; with a positional; with `--label bug`; with `--draft`; with two bodies | exit 14 |
| `pr-create --repo o/r --title T --base -b --body-file=<a file with a home path>` (also `-B`, `--head`, `-H`) | exit 10: the file is still scanned |
| `comment 5 --repo o/r --base main --body "a comment"` | exit 14 |
| `pr-edit 7 --repo o/r --body "a refreshed body, long enough"` | exit 0; one read of `repos/o/r/pulls/7`, then one `PATCH` with `{"body"}` |
| `pr-edit https://github.com/o/r/pull/7 --title "T2 (#5)"` | exit 0; `PATCH` with `{"title"}`, the host named |
| `pr-edit 7 --repo o/r --body "x"`, `--body ""` | exit 15 |
| `pr-edit 7 --repo o/r` with nothing to change; without a pull request; with `--base main` | exit 14 |
| `pr-edit 7 …` when the pull request cannot be read | the exit code of `gh` (1); nothing written |
| `check --title "A title" --body "a clean body"` | exit 0; with a home path in the title, exit 10 |
| cloud session, a title that holds `/tmp/x` | exit 16 |
| cloud session, show-first hold, attended: `pr-create` without `--shown` | exit 17 |
| the same with `--shown` naming the title and the body | exit 0 |
| the same hold: `pr-edit` with that title and body and that `--shown` | exit 0 |
| the same hold: `pr-edit` with the body only and that `--shown` | exit 17 |
| the same hold, unattended, with `--shown` | exit 17 |

##### Example: the pull request writes that went around the wrapper

| File | The raw line that is gone | What is there instead |
| --- | --- | --- |
| `skills/idd-implement/SKILL.md` | `gh pr create --title "$PR_TITLE" --body "$PR_BODY"` | `gh-egress.sh" pr-create … --scrub-attested "$SCRUB_LEVEL"` |
| `references/pr-flow.md` | the same line | the same call |
| `skills/idd-all/SKILL.md` Phase 5 | `gh api "repos/$GITHUB_REPO/pulls" -X POST …` and `gh api "repos/$GITHUB_REPO/pulls/…" -X PATCH …` | `gh-egress.sh" pr-create …` and `gh-egress.sh" pr-edit …`; `SCRUB_LEVEL` resolved in the block; the message says `10 or more` for a refusal |
| `skills/idd-all/SKILL.md` Phase 5, rest run | — | `gh-egress.sh" check --title … --body-file …` before `close-stage.py push` |

### Requirement: An issue body is not changed on its way through a skill

A block of a skill that reads an issue body, changes one place in it and writes the whole body back SHALL give the same result in bash and in zsh, and every byte outside that place SHALL be the byte that was read, except line breaks at the end of the body. `idd-clarify --status` SHALL compose the new body with `scripts/clarity-rows.py`. No block in a skill, a reference or a rule SHALL pass a variable into a pipe through `echo`: the `echo` of zsh reads backslash sequences in its argument. What `gh` prints on stderr SHALL NOT become part of a body that is written back.

`clarity-rows.py apply` SHALL exit 3 when the body has no `### Clarity Surface` block and 4 when the row does not exist, and SHALL print no body in either case; the skill then writes nothing.

#### Scenario: A body with LaTeX in it

- **GIVEN** an issue body that holds `$\nu \equiv \theta$` and `$a \cdot b$`, a Clarity Surface table and a Current Status
- **WHEN** Steps 3, 5b and 6 of `idd-clarify --status resolved=1,…` run in zsh
- **THEN** the body that is sent differs from the body that was read only in the Status cell of row 1

##### Example: bodies with backslashes

| Block, in bash and in `zsh -f` | Result |
| --- | --- |
| `idd-clarify --status`, row 1, a reason with `\cdot`, `\nu` and a bar | one cell changed; the bar is written `\|` |
| `idd-clarify --status`, row 9 of 2 | exit 1, nothing sent, stderr names `rows 1..2` |
| `idd-clarify --status`, the read fails | exit 1, nothing sent |
| `idd-diagnose` Step 0.5, unattended, the table stands after a `\cdot` | refused with `SURFACED=2` |

## ADDED Requirements

### Requirement: The plan, clarify and residue writes go through the wrapper

The three writes below SHALL be dispatched by `scripts/gh-egress.sh` with `--scrub-attested "$SCRUB_LEVEL"`, after the privacy self-review of `rules/privacy-scrubbing.md`, and SHALL NOT call `gh issue` directly. None of them SHALL be piped into another command: the status of a pipeline is that of its last command, and a refusal would read as success. Each of the three skills SHALL list a `privacy_scrub_gate` task in its Step 0 task list.

| Skill | Write | Verb | When the wrapper refuses or gh fails |
| --- | --- | --- | --- |
| `idd-plan` Step 2 | the Implementation Plan comment | `comment` | the skill stops and does not enter Plan Mode |
| `idd-clarify` Step 6 | the annotated issue body | `edit` | the skill aborts; the issue body is unchanged |
| `idd-close` Step 3.6 | a residue follow-up issue | `create` | that item is recorded as `Not filed`, never as `Filed` |

Whether a body was read is decided by the exit status of the read, not by the text. The Vagueness audit that `idd-diagnose` Step 3.4 adds to its Diagnosis comment SHALL end with the exit status of the wrapper, after its scratch file is removed.

#### Scenario: The clarify write is refused

- **WHEN** `idd-clarify` Step 6 runs with an empty `NEW_BODY`
- **THEN** `gh-egress.sh edit` exits 15, the skill aborts, and the issue body is unchanged

#### Scenario: A residue follow-up cannot be filed

- **WHEN** `gh-egress.sh create` refuses the residue follow-up of `idd-close` Step 3.6
- **THEN** the audit block records `Not filed` with the title and the reason, and no issue number is used for that item

##### Example: the writes that went around the wrapper

| Skill file | The raw line that is gone | What is there instead |
| --- | --- | --- |
| `skills/idd-plan/SKILL.md` | `gh issue comment $NUMBER --repo $GITHUB_REPO --body "$IMPLEMENTATION_PLAN"` | `gh-egress.sh" comment … --scrub-attested "$SCRUB_LEVEL"` |
| `skills/idd-clarify/SKILL.md` | `gh issue edit "$NUMBER" --repo "$GITHUB_REPO" --body "$NEW_BODY"`, piped into `tail -1` | `gh-egress.sh" edit …`, no pipe |
| `skills/idd-close/SKILL.md` | `NEW_ISSUE_URL=$(gh issue create --repo "$GITHUB_REPO"` | `NEW_ISSUE_URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create --repo "$GITHUB_REPO"`, and a `Not filed: ` line |
| all three | — | `TaskCreate(name="privacy_scrub_gate"` in Step 0 |

##### Example: what the audit block does with a failed read and a failed write

| Block | Read | Wrapper | Exit | Result |
| --- | --- | --- | --- | --- |
| `idd-diagnose` Step 3.4 E | the comment | 0 | 0 | the comment keeps its text and gains the audit |
| `idd-diagnose` Step 3.4 E | the comment | 10 | 10 | stderr names the status; no scratch file is left |

## REMOVED Requirements

### Requirement: The plan, clarify, residue and chain-audit writes go through the wrapper

**Reason**: the chain audit block is no longer written (#457).

**Migration**: requirement "The plan, clarify and residue writes go through the wrapper".
