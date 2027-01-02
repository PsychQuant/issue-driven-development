# gh-egress-call-sites Specification

## Purpose

TBD - created by archiving change 'idd-427-wire-remaining-egress'. Update Purpose after archive.

## Requirements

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
| `idd-diagnose` Step 3.4 E | the comment | 0 | 0 | the comment keeps its text and gains the audit |
| `idd-diagnose` Step 3.4 E | the comment | 10 | 10 | stderr names the status; no scratch file is left |
| `idd-all-chain` Step 0.4 | an empty body | 0 | 0 | the body is the audit block |
| `idd-all-chain` Step 0.4 | gh fails | not called | 0 | stderr: `proceed-anyway audit not written` |
| `idd-all-chain` Step 0.4 | an empty body | 11 | 0 | stderr: `proceed-anyway audit not written (gh-egress exit 11)` |


<!-- @trace
source: idd-427-audit-read-and-write-status
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/rules/process-attachments.md
  - plugins/issue-driven-dev/scripts/followup-ledger.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/followup-ledger.md
  - plugins/issue-driven-dev/scripts/attach-upload.py
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh
  - plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
-->

---
### Requirement: No code block sends an issue body or a comment around the wrapper

`scripts/egress-callsites.py [--root <plugin root>]` SHALL read the fenced code blocks of `skills/*/SKILL.md`, `references/**/*.md` and `rules/*.md` and SHALL print one line, `path:line: [kind] text`, for every command line that sends an issue body, a comment, or the title or body of a pull request without naming `gh-egress.sh`. A line that ends in a backslash is joined with the next one and reported at its first line. What counts is a closed list, and nothing is added to it by likeness:

1. `gh issue create`
2. `gh issue comment` and `gh pr comment`
3. `gh issue edit` with `--body`, `-b`, `--body-file` or `-F`
4. `gh api` on a path that holds `/issues`, with a `body=` field or `--input`. The field counts in every form gh takes: `-f`, `-F`, `--field` or `--raw-field`, then white space or `=` (or, for the two short flags, nothing), with or without quotes
5. `gh pr create` (#832)
6. `gh pr edit` with `--body`, `-b`, `--body-file`, `-F`, `--title` or `-t`
7. `gh api` on a path that holds `/pulls`, with a `body=` field, a `title=` field (in the forms of item 4) or `--input`

What does not count is also a closed list: `gh issue edit` without a body flag, `gh pr edit` without a body or title flag, `gh issue close`, a read of the pulls endpoint, the merge of a pull request (`commit_title=` is not `title=`), text outside a code block, and a comment line inside one. The words count wherever they stand on a command line, inside an `echo` too. A write that stays raw on purpose SHALL be listed in the script's `ALLOW` table by file and exact text, with its reason; an `ALLOW` entry that matches no line SHALL be reported like a raw write. The script SHALL exit 0 when it has nothing to report, 1 when it reports something, and 2 on a usage error or a file it cannot read. The `gh-egress-rollout` suite SHALL require exit 0 for the shipped files.

#### Scenario: A raw write is added to a skill later

- **WHEN** a code block of any `skills/*/SKILL.md` gains the line `gh issue comment $NUMBER --repo $GITHUB_REPO --body "$X"`
- **THEN** the script prints that file and line and exits 1, and the `gh-egress-rollout` suite fails

#### Scenario: A label-only edit

- **WHEN** a code block holds `gh issue edit "$NUMBER" --repo "$GITHUB_REPO" --add-label "$LABEL_NAME"`
- **THEN** the script does not report it

##### Example: which writes the call-site scan reports

| Line in a code block | Reported |
| --- | --- |
| `gh issue create --repo o/r --title T --body B` | yes |
| `URL=$(gh issue comment 5 --repo o/r --body-file f)` | yes |
| `gh pr comment 7 --repo o/r --body B` | yes |
| `gh issue edit 5 --repo o/r \` then `--body "$NEW"` on the next line | yes, at the first of the two lines |
| `gh issue edit 5 -F file.md` | yes |
| `gh api -X PATCH "/repos/o/r/issues/comments/9" -f body="$B"` | yes |
| `gh api repos/o/r/issues/5/comments --input payload.json` | yes |
| `gh api -X PATCH repos/o/r/issues/comments/9 --raw-field='body=x'`, `--field=body=@f`, `"--raw-field=body=$B"`, `-fbody=x` | yes |
| `gh api repos/o/r/issues/5 --raw-field=title=T` | no |
| `gh issue create --title T` in a `rules/*.md` block, `gh issue comment 1 --body x` in a `~~~` block below `references/` | yes |
| `gh issue edit 5 --repo o/r --add-label bug`, `gh issue edit 5 --milestone M --add-assignee me` | no |
| `gh issue close 5 --reason completed` | no |
| `gh pr create --title T --body B`, `gh api repos/o/r/pulls -X POST -f title=T -F body=@f` | yes |
| `gh pr edit 7 --repo o/r --body-file f`, `gh pr edit 7 --title T2` | yes |
| `printf %s "$B" \| gh api "repos/o/r/pulls/7" -X PATCH -F body=@-`, `gh api repos/o/r/pulls/7 -X PATCH -f title=T`, `gh api repos/o/r/pulls/7 --input payload.json` | yes |
| `gh pr edit 7 --add-label bug`, `gh pr view 7 --json title,body`, `gh api "repos/o/r/pulls?state=open&head=o:b"` | no |
| `gh api repos/o/r/pulls/7/merge -X PUT -f merge_method=squash -f commit_title=T` | no |
| a line that calls `gh-egress.sh" pr-create …` | no |
| `gh api repos/o/r/issues/5/labels -X POST -f "labels[]=bug"`, `gh api "repos/o/r/issues/5" --jq .body` | no |
| a line that calls `gh-egress.sh" comment …` | no |
| `# a comment line: gh issue create --title T`, and the same words in prose outside a block | no |
| a root without a `skills` directory; an unknown argument | exit 2 |


<!-- @trace
source: idd-832-pull-request-egress
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/rules/privacy-scrubbing.md
  - plugins/issue-driven-dev/references/chain-flow.md
  - plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/pr-flow.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - plugins/issue-driven-dev/scripts/egress-callsites.py
  - plugins/issue-driven-dev/scripts/gh-egress.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
  - plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh
-->

---
### Requirement: An edit that would drop a heading of the issue body is not sent

When `gh-egress.sh edit` sends a body, the REST transport SHALL read the body it replaces before any write of that call (label and assignee calls included). Every heading above the first line that reads exactly `## Current Status` in that body SHALL be in the new body as many times as it is there; otherwise the transport SHALL write nothing and exit 18, naming the headings and `--allow-heading-loss`. What counts as a heading SHALL be only these two kinds, and no other kind SHALL be inferred: (1) an ATX line — after any leading spaces, tabs and blockquote markers, one to six `#` followed by a space, a tab or the end of the line — whether or not a Markdown parser would read it as code; (2) a line made only of `=` or only of `-` directly below a line that is not blank. Without a `## Current Status` line the whole old body SHALL be compared. One block of the old body SHALL be left out of the comparison, and no other by analogy: IDD's own list of attachments that were not uploaded, from a line `<!-- idd:attachments-not-uploaded -->` to the line `<!-- /idd:attachments-not-uploaded -->` (the upload step removes it with its heading); a start line without its end line SHALL leave the rest of the body in the comparison. A body that cannot be read SHALL NOT be replaced: the exit SHALL be gh's own code and the message SHALL say that nothing was written. `--allow-heading-loss`, accepted by `edit` and `edit-comment` only, SHALL skip the read and SHALL NOT reach gh; another verb SHALL refuse it with exit 14, and so SHALL the wrapper when it stands where a value for `--body`, `--title` or `--body-file` is expected. An edit without a body SHALL NOT read the body. The wrapper SHALL pass exit 18 through.

#### Scenario: Only the Current Status block is left

- **WHEN** the body of the issue has `## Problem`, `## Expected` and a Clarity Surface above `## Current Status`, and `gh-egress.sh edit` is called with a body that holds only a new Current Status block
- **THEN** the exit is 18, no write reaches GitHub, and stderr names `## Problem` and `--allow-heading-loss`

##### Example: which edits are sent

| Old body | New body | Exit |
| --- | --- | --- |
| headings above Current Status | the Current Status block alone | 18 |
| headings above Current Status | everything above Current Status kept, a new block after it (idd-update Branch A) | 0 |
| no Current Status | the old body and a new block after it (idd-update Branch B) | 0 |
| a body | `> Blocked by #5` in front of the same body | 0 |
| `## Problem` and `## Expected` | `## Problem` rewritten, `## Expected` kept | 0 |
| `## Problem` and `## Expected` | `## Expected` gone | 18 |
| `## Notes` twice | `## Notes` once | 18 |
| a setext heading an older idd-update left above Current Status | that heading kept | 0 |
| a heading-shaped line in a code block | the code block gone | 18 |
| an empty body | anything | 0 |
| headings | anything, with `--allow-heading-loss` | 0, and the body is not read |
| a body that cannot be read | anything | gh's code, nothing written |
| `## Problem` and the not-uploaded attachment list | `## Problem` and the links of the uploaded files | 0 |
| `## Problem` and the not-uploaded attachment list | the links alone | 18 |
| `## Problem` and a not-uploaded list without its closing marker | `## Problem` alone | 18 |


<!-- @trace
source: idd-858-comment-heading-check
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/lib/heading_keep.py
  - plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py
  - plugins/issue-driven-dev/scripts/gh-egress.sh
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
-->

---
### Requirement: idd-update reads the issue without an echo-to-jq step

idd-update Step 1 SHALL be a code block that reads the title, the state, the labels and the body through REST and the comments page by page, and that parses every JSON value with gh's `--jq`. No code block of the skill SHALL pass JSON from a variable to `jq` through `echo`. The body Step 1 prints SHALL be for reading only (the `### Tasks` Step 4 keeps, the original record Scope Changes compares with): the body Step 5 writes back SHALL be the one Step 5 reads in the same call that writes it.

#### Scenario: An echo that reads backslashes

- **WHEN** Step 1 and Step 5 run under bash with `xpg_echo` or under zsh, and the issue has a body of several lines and a comment that holds a control character
- **THEN** Step 1 prints the issue line, every line of the body, and one valid JSON line per comment, and the body Step 5 sends starts with every line of the body it read

<!-- @trace
source: idd-345-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/scripts/run-log-local.sh
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/references/pr-issue-matching.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/heading_keep.py
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/multi-finding-third-party/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-update-read/test.sh
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
  - plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh
-->

---
### Requirement: Unattended, a post that needs a person first is not sent

In an unattended run, a post that needs a person's answer before it may be sent SHALL NOT be sent, SHALL be recorded as one line, and SHALL NOT stop the run. "Needs a person first" is a closed list of two cases, not extended by likeness: (1) the privacy self-review at the `enforce` level found text to redact, which `rules/privacy-scrubbing.md` sends only after the user confirms; (2) a reply whose points come from text the user pasted, which needs the user's explicit consent. The run SHALL NOT attest a level it did not review, SHALL NOT attest a lower level, and SHALL NOT fall back to a raw `gh` call to get the post through.

`scripts/lib/unattended-state.sh` SHALL provide `record_not_sent <repo_root> <what> <why>`, which appends `Not sent: <what> — <why>` on one line and refuses (exit 2) an empty `<what>`, and `list_not_sent <repo_root>`, which prints the lines and prints nothing when there are none. `mark_unattended` SHALL empty the list and `clear_unattended` SHALL remove it. `idd-all` (Phase 6) and `idd-all-chain` (Phase 4) SHALL print the lines of `list_not_sent` before they clean up. The other refusals of `gh-egress.sh` (exit 10 to 15) and the cloud-session exits 16 and 17 are outside this requirement.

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

<!-- @trace
source: idd-483-egress-callsite-scan
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/egress-callsites.py
  - plugins/issue-driven-dev/scripts/lib/unattended-state.sh
  - plugins/issue-driven-dev/rules/privacy-scrubbing.md
  - plugins/issue-driven-dev/references/external-agent-delegation.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/references/unattended-contract.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/verify-scratch-paths/test.sh
  - plugins/issue-driven-dev/scripts/tests/unattended-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh
-->

---
### Requirement: The title and the body of a pull request go through the wrapper

`scripts/gh-egress.sh` SHALL take two verbs for pull requests, and the text they send SHALL pass every gate an issue write passes, in a local session and in a cloud session: the attestation (`--scrub-attested`), the home-path net and the `~/.claude.json` net on the title and the body, the mention net on the body, the empty-body guard, the email net, and in a cloud session the privacy line and the hold of the session. The exit codes SHALL be those of the other verbs: 10 and more is a refusal of the wrapper, a code below 10 is that of `gh`.

- `pr-create --repo R --title T (--body B | --body-file F) --base D --head H` SHALL open a pull request with one `POST repos/R/pulls` whose JSON holds `title`, `body`, `head` and `base`, after one read of the repository, and SHALL print the URL GitHub answers with on one line. Title, body, base and head are all required; a positional argument and every other flag SHALL be refused with exit 14.
- `pr-edit <number|URL> [--repo R] [--title T] [--body B | --body-file F]` SHALL change the title, the body or both with one `PATCH repos/R/pulls/N`, after one read of that pull request; when the read fails nothing is written. At least one of title and body is required. It overwrites, so the empty-body guard SHALL apply to it as to `edit`: a body of fewer than 10 visible characters is refused with exit 15 unless `--allow-empty-body` is given.

`--base` and `--head` SHALL take the next argument as their value, as the transport does, and SHALL NOT be part of the digest `--shown` names: that digest is the title and then the body, the same one `scripts/publish-gate.sh` computes for the pull request text, so that one approval of the person serves both.

Every code block of a skill or a reference that opens or rewrites a pull request SHALL call these verbs: `idd-implement` Step 5.5, `idd-all-chain` Phase 3, `references/pr-flow.md`, and `idd-all` Phase 5 (open with `pr-create`; refresh the open one with `pr-edit`, sending the title along only when `PR_SHOWN` is set). `idd-all` Phase 5 SHALL resolve the privacy level in the block that sends, and SHALL say, when the pull request was not opened, whether the wrapper refused the text or `gh` failed. When `pr-edit` of the open pull request fails, `idd-all` Phase 5 SHALL NOT say that the body was refreshed: it SHALL stop the run with exit 1 and say that the open pull request keeps its earlier text, and whether the wrapper refused the text or `gh` failed. In a rest run `close-stage.py push` opens or refreshes the pull request itself; before that call the block SHALL run `gh-egress.sh check` on the title and the body file, and when it refuses SHALL push the branch without opening or changing a pull request and print one line for the report.

Limits — the complete list: (1) `close-stage.py` still calls `gh pr create` and `gh pr edit` itself; the check before it covers the same text, and nothing checks a call of `close-stage.py push` made outside `idd-all`; (2) the message of a merge commit (`commit_title`, `commit_message`) is not a pull request title or body and passes no gate here; (3) review comments and review bodies are not covered by these verbs.

#### Scenario: A pull request body holds a home path

- **WHEN** `gh-egress.sh pr-create` runs in a local session with an attestation and a body that holds `/Users/<name>/x.sh` with an account name in place of `<name>`
- **THEN** it exits 10 and no request reaches GitHub

#### Scenario: The person was shown the title and the body in a cloud session

- **WHEN** the session has a show-first hold, is attended, and `pr-create` runs with `--shown` naming the digest of the title and the body that `publish-gate.sh` was given
- **THEN** the pull request is opened; without `--shown`, or unattended, it exits 17

##### Example: what pr-create and pr-edit send and refuse

| Call (with `--scrub-attested warn` unless the row says otherwise) | Result |
| --- | --- |
| `pr-create --repo o/r --title "A title (#5)" --base main --head idd/5-x --body "Refs #5, a clean body"` | exit 0; one `POST repos/o/r/pulls` with `{"title","body","head","base"}`; stdout is one URL line |
| the same without `--scrub-attested` | exit 13; nothing written |
| the same with a macOS home path in the body, or in the title | exit 10 |
| the same with `@victim` in the body | exit 11 |
| the same with a body of white space | exit 15 |
| the same with an email address, at `enforce` | exit 10 |
| the same without `--base`, `--head`, `--title` or a body; with a positional; with `--label bug`; with `--draft`; with two bodies | exit 14 |
| `pr-create --repo o/r --title T --base -b --body-file=<a file with a macOS home path>` (also `-B`, `--head`, `-H`) | exit 10: the file is still scanned |
| `comment 5 --repo o/r --base main --body "a comment"` | exit 14 |
| `pr-edit 7 --repo o/r --body "a refreshed body, long enough"` | exit 0; one read of `repos/o/r/pulls/7`, then one `PATCH` with `{"body"}` |
| `pr-edit https://github.com/o/r/pull/7 --title "T2 (#5)"` | exit 0; `PATCH` with `{"title"}`, the host named |
| `pr-edit 7 --repo o/r --body "x"`, `--body ""` | exit 15 |
| `pr-edit 7 --repo o/r` with nothing to change; without a pull request; with `--base main` | exit 14 |
| `pr-edit 7 …` when the pull request cannot be read | the exit code of `gh` (1); nothing written |
| `check --title "A title" --body "a clean body"` | exit 0; with a macOS home path in the title, exit 10 |
| cloud session, a title that holds a path below `/tmp` | exit 16 |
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
| `skills/idd-all-chain/SKILL.md` | `PR_URL=$(gh pr create -R "$GITHUB_REPO"` | `gh-egress.sh" pr-create …`, and the block stops when it fails |
| `skills/idd-all/SKILL.md` Phase 5 | `gh api "repos/$GITHUB_REPO/pulls" -X POST …` and `gh api "repos/$GITHUB_REPO/pulls/…" -X PATCH …` | `gh-egress.sh" pr-create …` and `gh-egress.sh" pr-edit …`; `SCRUB_LEVEL` resolved in the block; the message says `10 or more` for a refusal |
| `skills/idd-all/SKILL.md` Phase 5, rest run | — | `gh-egress.sh" check --title … --body-file …` before `close-stage.py push` |


<!-- @trace
source: idd-832-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/references/worktree-isolation.md
  - plugins/issue-driven-dev/scripts/marketplace-members.py
  - plugins/issue-driven-dev/scripts/ic-stale.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/workdirs.py
  - plugins/issue-driven-dev/references/distribution-detection.md
  - plugins/issue-driven-dev/scripts/idd-ci-gate.sh
  - plugins/issue-driven-dev/scripts/idd-clone.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/issueprs.py
tests:
  - plugins/issue-driven-dev/scripts/tests/ci-gate-stopped/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-clone-cleanup/test.sh
  - plugins/issue-driven-dev/scripts/tests/ic-stale/test.sh
  - plugins/issue-driven-dev/scripts/tests/idd-workdirs/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-prs/test.sh
  - plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
-->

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
| `idd-issue` Step 4.6, after a failed `/idd-clarify` | the body | 0 | the body keeps its text and gains the placeholder |
| `idd-issue` Step 4.6, after a failed `/idd-clarify` | gh fails | 0 | nothing is written; stderr says so, and Step 4.7 follows |

<!-- @trace
source: idd-833-blocked-by-reads-the-child
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/lib/attachment_links.py
  - plugins/issue-driven-dev/scripts/find-idd-config.sh
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/blocked-by-handler/test.sh
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
  - plugins/issue-driven-dev/scripts/tests/find-idd-config/test.sh
-->

---
### Requirement: An issue body is not changed on its way through a skill

A block of a skill that reads an issue body, changes one place in it and writes the whole body back SHALL give the same result in bash and in zsh, and every byte outside that place SHALL be the byte that was read, except line breaks at the end of the body. `idd-all-chain` (the proceed-anyway audit) SHALL compose the new body with `scripts/issue-body.py`, and `idd-clarify --status` with `scripts/clarity-rows.py`. No block in a skill, a reference or a rule SHALL pass a variable into a pipe through `echo`: the `echo` of zsh reads backslash sequences in its argument. What `gh` prints on stderr SHALL NOT become part of a body that is written back.

`clarity-rows.py apply` SHALL exit 3 when the body has no `### Clarity Surface` block and 4 when the row does not exist, and SHALL print no body in either case; the skill then writes nothing.

#### Scenario: A body with LaTeX in it

- **GIVEN** an issue body that holds `$\nu \equiv \theta$` and `$a \cdot b$`, a Clarity Surface table and a Current Status
- **WHEN** the audit block of `idd-all-chain`, or Steps 3, 5b and 6 of `idd-clarify --status resolved=1,…`, run in zsh
- **THEN** the body that is sent differs from the body that was read only in the audit block, or only in the Status cell of row 1

##### Example: bodies with backslashes

| Block, in bash and in `zsh -f` | Result |
| --- | --- |
| `idd-all-chain` audit | the body that was read, with the audit block above its first `---` |
| `idd-clarify --status`, row 1, a reason with `\cdot`, `\nu` and a bar | one cell changed; the bar is written `\|` |
| `idd-clarify --status`, row 9 of 2 | exit 1, nothing sent, stderr names `rows 1..2` |
| `idd-clarify --status`, the read fails | exit 1, nothing sent |
| `idd-diagnose` Step 0.5, unattended, the table stands after a `\cdot` | refused with `SURFACED=2` |

<!-- @trace
source: idd-802-body-bytes
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-config/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/references/agent-routing.md
  - plugins/issue-driven-dev/scripts/issue-body.py
  - plugins/issue-driven-dev/references/pr-flow.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/references/cross-repo-cwd.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/external-agent-delegation.md
tests:
  - plugins/issue-driven-dev/scripts/tests/branch-slug/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-body/test.sh
  - plugins/issue-driven-dev/scripts/tests/clarity-block-and-row/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh
  - plugins/issue-driven-dev/scripts/tests/discussion-metadata/test.sh
-->

---
### Requirement: A table shown as an example is not the Clarity Surface table

`clarity-rows.py` SHALL leave out every line inside a closed code fence when it looks for the table of a `### Clarity Surface` block and for the end of that block: such a table or heading is an example.

#### Scenario: An example stands above the table

- **WHEN** a block holds a fenced example of a table and then the real table, and row 1 is resolved
- **THEN** row 1 of the real table is changed and the example is not

##### Example: a table shown as an example

| Block | Row 1 |
| --- | --- |
| a fenced table with a `###` line in it, then a table | the first row of the second table |

<!-- @trace
source: idd-802-fix1
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/lib/diagnosis.py
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/scripts/issue-body.py
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
tests:
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/check.py
  - plugins/issue-driven-dev/scripts/tests/manifest-append-callers/test.sh
  - plugins/issue-driven-dev/scripts/tests/issue-body/test.sh
  - plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh
  - plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh
  - plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh
  - plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh
-->

---
### Requirement: An edit that would drop a heading of a comment is not sent

`gh-egress.sh edit-comment` overwrites a whole comment. Before it writes, the REST transport SHALL read the comment, and every heading in it SHALL be in the new text as many times as it is there; otherwise it SHALL write nothing and exit 18, naming the headings and `--allow-heading-loss`. What counts as a heading is the closed list of the requirement for the issue body. A comment has no managed zone: `## Current Status` ends nothing there, and no block is left out. A comment that cannot be read SHALL NOT be replaced: the exit SHALL be gh's own code, and the message SHALL say that nothing was written.

`--allow-heading-loss` SHALL skip the read, for a caller that rewrites the comment on purpose. In this plugin these callers pass it, and the list is closed: `/idd-edit --replace` and `/idd-edit --correct` on a comment, which showed the person both versions and compare the comment with the one shown right before the write. `/idd-edit --append` and `--prepend-note` SHALL NOT pass it.

#### Scenario: a Diagnosis replaced by its audit block

- **WHEN** a comment holds `## Diagnosis` and `### Strategy`, and `edit-comment` is called with a file that holds only `### Vagueness Pre-check`
- **THEN** the exit is 18, nothing is written, and stderr names `## Diagnosis`

##### Example: which comment edits are sent

| Old comment | New comment | Exit |
| --- | --- | --- |
| `## Diagnosis`, `### Strategy` | the audit block alone | 18 |
| `## Diagnosis`, `### Strategy` | the old comment and the audit block after it | 0 |
| text, `## Current Status`, `## After it` | text alone | 18 |
| no heading | anything | 0 |
| `## Diagnosis` | anything, with `--allow-heading-loss` | 0, and the comment is not read |
| cannot be read | anything | gh's code, nothing written |

<!-- @trace
source: idd-858-comment-heading-check
updated: 2026-12-22
code:
  - plugins/issue-driven-dev/scripts/lib/heading_keep.py
  - plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py
  - plugins/issue-driven-dev/scripts/gh-egress.sh
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
-->

---
### Requirement: The text the model writes into a pull request of idd-all passes no shell expansion

The block of `idd-all` Phase 5 SHALL take the three texts the model writes, the summary, the related issues and the title, each from a heredoc whose delimiter is quoted, so that the shell runs and replaces nothing in them and the model escapes nothing. The heredoc that puts the values of the run into the body (the issue number, the line of the verify gate, the number of commits) SHALL hold no text for the model to fill in: it takes the summary and the related issues as variables. The same title and the same body SHALL be used on every path that opens or refreshes the pull request: a local run, a cloud session and a rest run.

The three heredocs SHALL NOT stand inside a command substitution: bash 3.2 reads an apostrophe in such a heredoc as an open quote. When one of the texts cannot be written or read back, the block SHALL stop without opening or changing a pull request.

Limit: a line of the text that is exactly the delimiter, `IDD_PR_TEXT`, ends the heredoc there; the block says so.

#### Scenario: The summary of a pull request holds code spans

- **GIVEN** a summary, a line of related issues and a title that hold code spans, `$( )`, `${ }`, quotes and backslashes, written without any escape
- **WHEN** the block of Phase 5 opens the pull request, in a cloud session or locally
- **THEN** nothing in these texts has run, and the pull request holds each of them character for character

##### Example: the text the model writes reaches the pull request as it stands

| Placeholder | What is written there | In the pull request |
| --- | --- | --- |
| the summary | two lines with `` `touch ran1` ``, `"$(touch ran2)"`, `${HOME}`, `$PATH_AXIS`, an apostrophe, `` \`x\` ``, `C:\new` and one open parenthesis | the same two lines; no file `ran1` or `ran2` |
| the related issues | `` #8 `touch ran3` $(touch ran4) `` | the same; no file `ran3` or `ran4` |
| the title | `` Crash in `touch ran5` of $(touch ran6) "x" `` | the same, followed by ` (#7)`; no file `ran5` or `ran6` |

---
### Requirement: The texts of a pull request of idd-implement pass no shell expansion

`idd-implement` Step 5.5 SHALL take the summary of the pull request from a file whose path is filled into the block and checked there by `scripts/block-values.py`. The template of `references/pr-flow.md` SHALL take the summary, the verification and the related issues each from a here-document whose delimiter is quoted. Both SHALL read the title of an issue from GitHub into a variable. So no shell runs or replaces anything in these texts, and whoever writes them escapes nothing.

The here-document that puts the body together SHALL hold only variables and fixed text, and no unquoted here-document in a skill, a reference or a rule SHALL hold a text in braces for somebody to fill in. In the two blocks it SHALL NOT stand inside a command substitution: bash 3.2 reads a quote or a `#` there as shell code.

A summary nobody wrote SHALL stop the block with exit 1 before the push, and no pull request SHALL be opened: a path that was not filled in, a file that is not there or is empty, and a summary of white space. So SHALL each of these texts that begins with `{` and ends with `}`, which is the text of a template.

Limits: in `pr-flow.md` a line that is exactly the delimiter, `IDD_PR_TEXT`, ends the text there, and the reference says so. What the texts say is checked by `gh-egress.sh`, as before.

#### Scenario: A summary and an issue title hold what a shell would run

- **GIVEN** a summary and the title of an issue that hold code spans, `$( )`, `${ }`, quotes, backslashes and a line that is the end of another here-document, written without any escape
- **WHEN** the block of Step 5.5, or that of `pr-flow.md`, opens the pull request, in bash, in bash 3.2 or in zsh
- **THEN** nothing in these texts has run, and the pull request holds each of them character for character

##### Example: the texts reach the pull request as they were written

| Block | What is written there | In the pull request |
| --- | --- | --- |
| Step 5.5, the summary file | `` `touch ran1` ``, `"$(touch ran2)"`, `${HOME}`, `$PATH`, single quotes, `C:\new\`, a line ` # like a comment`, the lines `EOF` and `IDD_PR_TEXT`, an open `$(` and a single backtick | the same lines; no file `ran1` or `ran2` |
| Step 5.5 and `pr-flow.md`, the title on GitHub | `` Crash in `touch ran8` of $(touch ran9), "x" isn't ${HOME} or C:\new\t (half `` | the same title; no file `ran8` or `ran9` |
| `pr-flow.md`, the three texts | the lines above without `IDD_PR_TEXT`; code spans and `$( )` in the verification and in the related issues | the same |
| every other unquoted here-document of a skill, a reference or a rule | there is no `{…}` in it to fill in | |

#### Scenario: A text that nobody wrote

- **GIVEN** one of the two blocks in which a text was not filled in, or was filled in with nothing
- **WHEN** the block runs
- **THEN** it exits 1 and says which text it is, nothing is pushed, and no pull request is opened

##### Example: a text that is missing stops before the push

| Block | The text | Exit |
| --- | --- | --- |
| Step 5.5 | the block as it is written | 1; GitHub is not asked anything |
| Step 5.5 | the summary left as `'<FILE>'` | 1 |
| Step 5.5 | a file that is not there, an empty file, a file of blanks | 1 |
| Step 5.5 | a file that holds `{from issue title + Implementation Plan}` | 1 |
| `pr-flow.md` | the summary, the verification or the related issues as it is in the template | 1 |
| `pr-flow.md` | a summary of blanks | 1 |

---
### Requirement: idd-implement Step 5.5 pushes the branch of the work and opens one pull request for the run

The block SHALL carry its values itself: whether the caller opens the pull request, the path of Step 0.5 (`pr` or `no-pr`), every issue of the run, the repository, the folder of the work, the file with the summary and the privacy level. When one of them is missing or does not have its form, or when the default branch or the title of an issue cannot be read, it SHALL stop with exit 1 and push nothing. With the path `no-pr`, or when the caller opens the pull request, it SHALL end with 0, push nothing and ask GitHub nothing.

The branch SHALL be the one the folder is on. The block SHALL refuse the default branch, a folder that is on no branch, and a name that begins with `+` or `refs/`. It SHALL push `refs/heads/<branch>:refs/heads/<branch>`, so that a tag of the same name does not change what is pushed. When git refuses the push, the block SHALL say so and exit 1 without opening a pull request.

For one issue the title of the pull request SHALL be that of the issue, and the body SHALL begin with `Refs #N`. Two or more issues (a cluster) SHALL get one pull request: its title is `cluster: <slug> (#A #B)`, where the slug is the name of the branch without `idd/cluster-`, and its body begins with `Refs #A #B` and then has the section `## Cluster` with one line `- Refs #N — <title>` per issue.

Limit: the titles in that section are the words of the authors of the issues. A closing word in front of an issue number in one of them closes that issue when the pull request is merged; `idd-verify` Step 0.8 looks for this before the merge.

#### Scenario: A cluster of three issues

- **GIVEN** a run over #34, #36 and #38 on the branch `idd/cluster-sanitizer`
- **WHEN** the block of Step 5.5 runs
- **THEN** one pull request is opened, its title and the first line of its body name the three issues, and its body has a line with the title of each

##### Example: the title and the first lines of the pull request

| Issues | Title | The body begins with |
| --- | --- | --- |
| `34` | the title of #34 | `Refs #34`, then `## Summary` |
| `34 34` | the title of #34 | `Refs #34` |
| `34 36 38` | `cluster: sanitizer (#34 #36 #38)` | `Refs #34 #36 #38`, then `## Cluster` with `- Refs #34 — <title>`, `- Refs #36 — <title>` and `- Refs #38 — <title>`, then `## Summary` |
| `34 36 40`, and the title of #40 cannot be read | no pull request; exit 1 | |
| `#34` | no pull request; exit 1 | |

#### Scenario: The push is refused

- **GIVEN** origin has a branch of the same name with a commit of somebody else
- **WHEN** the block of Step 5.5 pushes
- **THEN** it says that the push failed and exits 1, no pull request is opened, and the commit of the other person stays

##### Example: which branch Step 5.5 pushes and when it stops

| The folder is on | Result |
| --- | --- |
| `idd/34-x`, and a tag `idd/34-x` is there too | the branch is pushed, the tag is not; the pull request is opened |
| the default branch | exit 1; nothing is pushed |
| `+main`, or `refs/heads/main` as the name of a branch | exit 1; `main` on origin does not move |
| a commit without a branch | exit 1; nothing is pushed |
| `idd/34-x`, and the default branch cannot be read | exit 1; nothing is pushed |
| `idd/34-x`, and origin refuses the push | exit 1; no pull request |
| `idd/34-x`, and `gh-egress.sh` refuses the title or the body | the exit code of the wrapper |
| `idd/34-x`, and a pull request of it is open | exit 0; nothing is pushed, no second one is opened |
| `idd/34-x`, with the path `no-pr` or with `--pr-by-caller` | exit 0; nothing is pushed, GitHub is not asked anything |
| `idd/34-x`, with the path left empty | exit 1; nothing is pushed |