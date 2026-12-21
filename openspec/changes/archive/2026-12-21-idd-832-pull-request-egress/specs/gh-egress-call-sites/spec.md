## MODIFIED Requirements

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

## ADDED Requirements

### Requirement: The title and the body of a pull request go through the wrapper

`scripts/gh-egress.sh` SHALL take two verbs for pull requests, and the text they send SHALL pass every gate an issue write passes, in a local session and in a cloud session: the attestation (`--scrub-attested`), the home-path net and the `~/.claude.json` net on the title and the body, the mention net on the body, the empty-body guard, the email net, and in a cloud session the privacy line and the hold of the session. The exit codes SHALL be those of the other verbs: 10 and more is a refusal of the wrapper, a code below 10 is that of `gh`.

- `pr-create --repo R --title T (--body B | --body-file F) --base D --head H` SHALL open a pull request with one `POST repos/R/pulls` whose JSON holds `title`, `body`, `head` and `base`, after one read of the repository, and SHALL print the URL GitHub answers with on one line. Title, body, base and head are all required; a positional argument and every other flag SHALL be refused with exit 14.
- `pr-edit <number|URL> [--repo R] [--title T] [--body B | --body-file F]` SHALL change the title, the body or both with one `PATCH repos/R/pulls/N`, after one read of that pull request; when the read fails nothing is written. At least one of title and body is required. It overwrites, so the empty-body guard SHALL apply to it as to `edit`: a body of fewer than 10 visible characters is refused with exit 15 unless `--allow-empty-body` is given.

`--base` and `--head` SHALL take the next argument as their value, as the transport does, and SHALL NOT be part of the digest `--shown` names: that digest is the title and then the body, the same one `scripts/publish-gate.sh` computes for the pull request text, so that one approval of the person serves both.

Every code block of a skill or a reference that opens or rewrites a pull request SHALL call these verbs: `idd-implement` Step 5.5, `idd-all-chain` Phase 3, `references/pr-flow.md`, and `idd-all` Phase 5 (open with `pr-create`; refresh the open one with `pr-edit`, sending the title along only when `PR_SHOWN` is set). `idd-all` Phase 5 SHALL resolve the privacy level in the block that sends, and SHALL say, when the pull request was not opened, whether the wrapper refused the text or `gh` failed. In a rest run `close-stage.py push` opens or refreshes the pull request itself; before that call the block SHALL run `gh-egress.sh check` on the title and the body file, and when it refuses SHALL push the branch without opening or changing a pull request and print one line for the report.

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
| `skills/idd-all-chain/SKILL.md` | `PR_URL=$(gh pr create -R "$GITHUB_REPO"` | `gh-egress.sh" pr-create …`, and the block stops when it fails |
| `skills/idd-all/SKILL.md` Phase 5 | `gh api "repos/$GITHUB_REPO/pulls" -X POST …` and `gh api "repos/$GITHUB_REPO/pulls/…" -X PATCH …` | `gh-egress.sh" pr-create …` and `gh-egress.sh" pr-edit …`; `SCRUB_LEVEL` resolved in the block; the message says `10 or more` for a refusal |
| `skills/idd-all/SKILL.md` Phase 5, rest run | — | `gh-egress.sh" check --title … --body-file …` before `close-stage.py push` |
