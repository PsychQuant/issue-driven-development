**GitHub-side tracker**: #324

## Why

第一輪的自我審查找到三處：`added-then-deleted` 區塊在 issue 號是空的或不是純數字時照樣查，`--grep="#"` 會選到所有提過任何 issue 的 commit，別的 issue 的新增與刪除會被算成本 issue 的；helper 沒有關掉簽章輸出，使用者設了 `log.showSignature` 時簽章的行會被讀成不認得的行，每次 close 都多一條「沒查成」；Orchestrated close 表那一列只寫了兩種警告，requirement 寫了三種。

## What Changes

- `added-then-deleted` 區塊：issue 號是空的或含非數字時不執行 helper，`FINAL_STATE_RC` 設成非 0。
- `scripts/close-final-state.py` 的兩個 git 呼叫加 `--no-show-signature`。
- Orchestrated close 表的 Step 1.6 那一列補上「最終狀態沒查成」。

## Non-Goals

- Step 1.6 其他以 `--grep="#${N}"` 查詢的地方在 issue 號不是純數字時的行為（#348 會改這幾行）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-final-state`: issue 號不是純數字時不查、記成沒查成；查詢關掉簽章輸出。

## Impact

- Affected specs: `idd-close-final-state`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-final-state.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
