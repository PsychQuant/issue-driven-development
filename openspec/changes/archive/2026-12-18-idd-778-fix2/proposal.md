**GitHub-side tracker**: #778

## Why

The last review round of PR #792 found seven places where the cloud gates still let something through: a `--security yes` that ended early before it wrote the hold; a credential the publish gate found that did not hold the session; a `--sha` that need not be the branch's tip, and a Phase 5 that went on when the withheld check failed with another code than 3; labels and other values gh-egress sends that were not scanned; approvals that counted in an unattended session; errors of the scan that an approval could release, one of them hidden by a pipe; and an attended `--shown` that could not release a privacy line that is not a credential.

## What Changes

- `keep-commits.sh --security yes` writes the security hold first; approvals count for nothing unattended.
- `publish-gate.sh`: `--sha` must be the branch's tip; a credential writes the security hold; unattended approvals count for nothing; an error of the check (`doubt: error:`) stops with exit 2, whatever is approved.
- `scripts/lib/cloud-session.sh`: the scans return 2 for their own errors; `idd_cloud_commit_doubts` checks every git call on its own and prints `doubt: error:`.
- `gh-egress.sh`: scans every text value it sends; attended, `--shown` of exactly what is sent releases a privacy line that is not a credential; a credential never passes; a scan error is exit 12.
- `/idd-all` Phase 5 stops on any exit of `keep-commits.sh --check` but 0.

## Non-Goals

- Anything beyond the seven points of the review.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`: the privacy check of gh-egress covers every value and lets an attended person release a non-credential line; the publish gate releases nothing it could not check, and nothing unattended.

## Impact

- Affected specs: `cloud-session-runtime`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/gh-egress.sh`、`scripts/publish-gate.sh`、`scripts/keep-commits.sh`、`scripts/lib/cloud-session.sh`、`skills/idd-all/SKILL.md`、`CHANGELOG.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh`、`scripts/tests/gh-egress/test.sh`
