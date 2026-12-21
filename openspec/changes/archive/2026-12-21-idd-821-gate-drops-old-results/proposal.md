**GitHub-side tracker**: #821

## Why

CI 閘門每檢查一個 commit，就在 clone 的 `.claude/.idd/state/` 留下一個 `idd-ci-gate-<sha>.json`（#659）。沒有任何程式移除它們：`close-stage.py reset` 只認 run state 與 issue 的結果檔。這個目錄被 git 忽略，所以檔案不會出現在 `git status`，但 clone 存在多久就累積多久。

## What Changes

- 閘門寫入新的結果檔之後，移除同一個目錄裡最後寫入時間超過 24 小時的結果檔。
- 只移除檔名是閘門自己格式（`idd-ci-gate-<完整 commit id>.json`）、屬於目前使用者的一般檔案；其他一律不動。
- `status` 與沒有寫入結果的 run 不移除任何檔案。

## Non-Goals

- 不動 `close-stage.py`。過期的結果檔本來就不會被誤用（close stage 只接受這次 run 開始之後結束的結果）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 新增一條 requirement，見 delta。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`, `plugins/issue-driven-dev/references/config-protocol.md`, `plugins/issue-driven-dev/references/working-tree-writers.md`, `plugins/issue-driven-dev/CHANGELOG.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
