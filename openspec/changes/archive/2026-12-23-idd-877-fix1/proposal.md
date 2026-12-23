**GitHub-side tracker**: #877

## Problem

#877 的 verify 第 1 輪找到：測試沒有驗到「最多五秒」，把上限改成 35 秒仍會通過；呼叫結束不了、又在清暫存資料夾時寫檔，探測仍丟出 `OSError`，`close-stage.py init` 以 1 結束；規格有三處寫得不完整。

## Root Cause

- 測試量的是時間，為了忙碌的機器放寬到 45 秒，所以只分得出有沒有上限。
- `tempfile.TemporaryDirectory` 收尾時若有別的行程還在寫檔，會丟出 `ENOTEMPTY`，沒有人接。
- 舊表寫「what was started is ended」，沒有把結束不了的情況算進去；第四列的 `init` 欄寫「the same probe」，不是可以檢查的結果；原因句只寫了一種。

## Proposed Solution

- 測試的替身讀第二次等待收到的上限，超過五秒就失敗，不量時間。
- `probe()` 自己建暫存資料夾，清不掉不算錯誤。
- 規格的三處寫清楚，第四列加上「呼叫還在寫檔」。

## Non-Goals

- 不改輸出的文字來說明還有行程留著：#885。
- 不改 `idd-ci-gate.sh` 的等待：#884。

## Success Criteria

- 呼叫結束不了、又一直往探測的資料夾寫檔時，`verify-round.py probe` 以 11 結束。
- 等待上限改成 30 秒的版本，測試會失敗。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/codexprobe.py, plugins/issue-driven-dev/scripts/tests/verify-round/probe-end.py, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/CHANGELOG.md
