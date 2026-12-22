## MODIFIED Requirements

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

## ADDED Requirements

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
