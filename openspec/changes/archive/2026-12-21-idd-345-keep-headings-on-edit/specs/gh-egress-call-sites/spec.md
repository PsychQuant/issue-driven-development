## ADDED Requirements

### Requirement: An edit that would drop a heading of the issue body is not sent

When `gh-egress.sh edit` sends a body, the REST transport SHALL read the body it replaces before any write of that call (label and assignee calls included). Every heading above the first line that reads exactly `## Current Status` in that body SHALL be in the new body as many times as it is there; otherwise the transport SHALL write nothing and exit 18, naming the headings and `--allow-heading-loss`. What counts as a heading SHALL be only these two kinds, and no other kind SHALL be inferred: (1) an ATX line — after any leading spaces, tabs and blockquote markers, one to six `#` followed by a space, a tab or the end of the line — whether or not a Markdown parser would read it as code; (2) a line made only of `=` or only of `-` directly below a line that is not blank. Without a `## Current Status` line the whole old body SHALL be compared. A body that cannot be read SHALL NOT be replaced: the exit SHALL be gh's own code and the message SHALL say that nothing was written. `--allow-heading-loss`, accepted by `edit` only, SHALL skip the read and SHALL NOT reach gh; another verb SHALL refuse it with exit 14, and so SHALL the wrapper when it stands where a value for `--body`, `--title` or `--body-file` is expected. An edit without a body SHALL NOT read the body. The wrapper SHALL pass exit 18 through.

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

### Requirement: idd-update reads the issue without an echo-to-jq step

idd-update Step 1 SHALL be a code block that reads the title, the state and the labels through REST and the comments page by page, and that parses every JSON value with gh's `--jq`. No code block of the skill SHALL pass JSON from a variable to `jq` through `echo`. Step 1 SHALL NOT read the body: Step 5 reads it in the same call that writes it.

#### Scenario: An echo that reads backslashes

- **WHEN** Step 1 and Step 5 run under bash with `xpg_echo` or under zsh, and the issue has a body of several lines and a comment that holds a control character
- **THEN** Step 1 prints the issue line and one valid JSON line per comment, and the body Step 5 sends starts with every line of the body it read
