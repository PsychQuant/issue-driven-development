**GitHub-side tracker**: #877

## Problem

#877 的 verify 第 2 輪找到：測試只看訊號之後每一次等待的上限，連等兩次五秒仍會通過；規格沒有寫明清不掉探測的暫存資料夾不算錯誤。

## Root Cause

- 第 1 輪的修正把規格的「最多五秒」讀成單次等待的上限，而規格說的是總共。
- `probe()` 不論呼叫怎麼結束都略過清理的錯誤，規格只寫了呼叫結束不了的情況。

## Proposed Solution

- 測試的替身把訊號之後每次等待的上限與每次 `sleep` 加總，超過五秒就失敗。
- 規格寫明五秒是總共，並寫明清不掉資料夾時答案不變。

## Non-Goals

- 不改產品程式：它已經符合這兩句。

## Success Criteria

- 連等兩次五秒、或等完再睡 20 秒的版本，測試會失敗。
- 呼叫正常寫出答案而資料夾清不掉時，`verify-round.py probe` 以 0 結束。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/tests/verify-round/probe-end.py, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/CHANGELOG.md
