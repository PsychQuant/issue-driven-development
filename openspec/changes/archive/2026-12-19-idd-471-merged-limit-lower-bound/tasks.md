測試在 `plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh`（`spec-example: idd-existing-work-lookup / the merged list at its limit is bounded by the issue's creation time`）。

## 1. 測試

- [x] 1.1 替身 `gh` 回 100 筆已合併的 PR：最舊一筆早於 issue、全部晚於 issue、與 issue 同一秒、順序不對、一次呼叫兩張 issue、open 清單讀滿；驗證：修改前 5 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/check-existing-work.sh`：已合併清單讀滿時逐張 issue 判定，界線是讀到的最舊一筆的建立時間；驗證：suite 114 項全過
- [x] 2.2 [after: 2.1] `references/pr-issue-matching.md` 寫明這條下界規則
