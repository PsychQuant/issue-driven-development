**GitHub-side tracker**: #345

## Why

`gh-egress.sh edit` overwrites the whole issue body. Its only guard against a lost body was the #275 floor (empty, or under 10 visible characters). A session piped the issue JSON through `echo` to `jq`; an echo that reads backslashes turned valid JSON into text jq refused, the body variable was empty, and "" plus the Current Status block — a few hundred characters — passed the floor and replaced the whole issue, its original record and its Clarity Surface audit included. idd-update Step 1 also fetched body and comments as one JSON value, which invited that shape, and read only the oldest 100 comments.

## What Changes

- The REST transport of `gh-egress.sh` reads the body an `edit` replaces before any write of that call. Every heading above the first `## Current Status` line of that body (a closed list in `scripts/lib/heading_keep.py`: ATX lines, including ones in code blocks and blockquotes, and setext lines) must still be in the new body; otherwise nothing is written and the exit is 18. A body that cannot be read is not replaced (gh's exit code).
- `--allow-heading-loss` (edit only) skips that read, for an edit that rewrites the body on purpose. The wrapper forwards it to the transport, which never passes it to gh; it is refused as a split token where a body value is expected.
- idd-update Step 1 becomes a code block: title, state and labels from REST, comments page by page, every JSON value parsed by gh's `--jq`; the body is left to Step 5, which reads it in the same call that writes it.

## Non-Goals

- The comment PATCH of `idd-diagnose` and `gh-egress.sh edit-comment` (the maintainer's decision moves them to another issue).
- The `CURRENT_BODY` of `idd-issue` Step 4.6 and the unchecked parent read: #833 already fixed both on main.
- Restoring bodies that were already overwritten.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`: two new requirements.

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/heading_keep.py`
  - New: `plugins/issue-driven-dev/scripts/tests/idd-update-read/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py`
  - Modified: `plugins/issue-driven-dev/scripts/gh-egress.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh` (its edit kept the issue's heading)
  - Modified: `plugins/issue-driven-dev/references/claude-code-remote-tools.md` (the flags of `edit`)
  - Modified: `plugins/issue-driven-dev/skills/idd-update/SKILL.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
