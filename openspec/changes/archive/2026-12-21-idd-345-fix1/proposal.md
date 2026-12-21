**GitHub-side tracker**: #345

## Why

Two gaps of `idd-345-keep-headings-on-edit`, found before the batch was handed over:

- idd-update Step 1 stopped printing the body. Step 4 keeps an existing `### Tasks` section from the body, and Scope Changes compares with the original record, so the next idd-update without `--tasks-file` would have dropped the Tasks section.
- The heading check refused the edit of the attachment step of `idd-issue`: when the files are uploaded later, that step removes IDD's own "not uploaded" list, and the list has a heading of its own.

## What Changes

- Step 1 prints the body again, for reading only; the body that is written back is still the one Step 5 reads in the same call.
- `scripts/lib/heading_keep.py` leaves out the block between `<!-- idd:attachments-not-uploaded -->` and its closing marker (a closed exception of one).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`: the two requirements of `idd-345-keep-headings-on-edit`.

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/heading_keep.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-update/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-update-read/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
