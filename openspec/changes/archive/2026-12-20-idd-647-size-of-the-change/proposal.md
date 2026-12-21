**GitHub-side tracker**: #647

## Why

修正輪每輪都新增東西，新增的東西成為下一輪的審查對象；沒有任何一步讓人看到改動一直在變大。

## What Changes

- 報告每一輪寫出 `git diff` 的大小並與上一輪比。
- 修正的指引寫進 `references/fix-rounds.md`：能停下就不加機制、保證只寫到做得到的程度、base 就有的不在這一輪修。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 見 spec delta。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/verifyhistory.py`
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/references/fix-rounds.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
