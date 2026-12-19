## MODIFIED Requirements

### Requirement: No code block sends an issue body or a comment around the wrapper

`scripts/egress-callsites.py [--root <plugin root>]` SHALL read the fenced code blocks of `skills/*/SKILL.md`, `references/**/*.md` and `rules/*.md` and SHALL print one line, `path:line: [kind] text`, for every command line that sends an issue body or a comment without naming `gh-egress.sh`. A line that ends in a backslash is joined with the next one and reported at its first line. What counts is a closed list, and nothing is added to it by likeness:

1. `gh issue create`
2. `gh issue comment` and `gh pr comment`
3. `gh issue edit` with `--body`, `-b`, `--body-file` or `-F`
4. `gh api` on a path that holds `/issues`, with a `body=` field or `--input`. The field counts in every form gh takes: `-f`, `-F`, `--field` or `--raw-field`, then white space or `=` (or, for the two short flags, nothing), with or without quotes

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
| `gh api -X PATCH repos/o/r/issues/comments/9 --raw-field='body=x'`, `--field=body=@f`, `"--raw-field=body=$B"`, `-fbody=x` | yes |
| `gh api repos/o/r/issues/5 --raw-field=title=T` | no |
| `gh issue create --title T` in a `rules/*.md` block, `gh issue comment 1 --body x` in a `~~~` block below `references/` | yes |
| `gh issue edit 5 --repo o/r --add-label bug`, `gh issue edit 5 --milestone M --add-assignee me` | no |
| `gh issue close 5 --reason completed` | no |
| `gh pr create --title T --body B`, `gh api repos/o/r/pulls -X POST -f title=T -F body=@f` | no |
| `gh api repos/o/r/issues/5/labels -X POST -f "labels[]=bug"`, `gh api "repos/o/r/issues/5" --jq .body` | no |
| a line that calls `gh-egress.sh" comment …` | no |
| `# a comment line: gh issue create --title T`, and the same words in prose outside a block | no |
| a root without a `skills` directory; an unknown argument | exit 2 |
