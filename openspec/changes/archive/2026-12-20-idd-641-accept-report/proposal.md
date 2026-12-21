**GitHub-side tracker**: #641

## Why

維護者決定合併一輪 close stage 不合併的 verify 時，沒有正式的做法，兩次都是臨時寫程式蓋掉 `merge_gate`；擱置了哪些規則沒有紀錄，也沒有測試。

## What Changes

- `run --accept-report <comment id> --max-severity LOW|MEDIUM`：擱置封閉列舉的三條規則，其餘照舊。
- 要有報告之後的 Decision comment；無人值守的標記在時拒絕。
- 結果與 squash 訊息寫明是決定，以及擱置了哪幾條。

## Non-Goals

- (none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/scripts/verify-gate.py`, `plugins/issue-driven-dev/references/close-stage-rerun.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
