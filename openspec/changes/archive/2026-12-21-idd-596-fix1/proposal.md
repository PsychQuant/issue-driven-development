**GitHub-side tracker**: #596

## Why

verify 第 1 輪：重貼較舊 commit 的報告會讓輪次顛倒；PR mode 的報告在本地模式的下一輪讀不到。

## What Changes

- 之前各輪依審過的 commit 先後排列，不依留言時間。
- issue 上的指標（`## Verify (via PR #P)`）指到的 PR 留言也一起讀。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 見 spec delta。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/verifyhistory.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
