## ADDED Requirements

### Requirement: No code block sends an issue body or a comment around the wrapper

`scripts/egress-callsites.py [--root <plugin root>]` SHALL read the fenced code blocks of `skills/*/SKILL.md`, `references/**/*.md` and `rules/*.md` and SHALL print one line, `path:line: [kind] text`, for every command line that sends an issue body or a comment without naming `gh-egress.sh`. A line that ends in a backslash is joined with the next one and reported at its first line. What counts is a closed list, and nothing is added to it by likeness:

1. `gh issue create`
2. `gh issue comment` and `gh pr comment`
3. `gh issue edit` with `--body`, `-b`, `--body-file` or `-F`
4. `gh api` on a path that holds `/issues`, with a `body=` field or `--input`

What does not count is also a closed list: `gh issue edit` without a body flag, `gh issue close`, writes to a pull request itself (`gh pr create`, `gh pr edit`, `gh api …/pulls`), text outside a code block, and a comment line inside one. A write that stays raw on purpose SHALL be listed in the script's `ALLOW` table by file and exact text, with its reason; an `ALLOW` entry that matches no line SHALL be reported like a raw write. The script SHALL exit 0 when it has nothing to report, 1 when it reports something, and 2 on a usage error or a file it cannot read. The `gh-egress-rollout` suite SHALL require exit 0 for the shipped files.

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
| `gh issue create --title T` in a `rules/*.md` block, `gh issue comment 1 --body x` in a `~~~` block below `references/` | yes |
| `gh issue edit 5 --repo o/r --add-label bug`, `gh issue edit 5 --milestone M --add-assignee me` | no |
| `gh issue close 5 --reason completed` | no |
| `gh pr create --title T --body B`, `gh api repos/o/r/pulls -X POST -f title=T -F body=@f` | no |
| `gh api repos/o/r/issues/5/labels -X POST -f "labels[]=bug"`, `gh api "repos/o/r/issues/5" --jq .body` | no |
| a line that calls `gh-egress.sh" comment …` | no |
| `# a comment line: gh issue create --title T`, and the same words in prose outside a block | no |
| a root without a `skills` directory; an unknown argument | exit 2 |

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
