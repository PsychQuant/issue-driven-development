測試在 `plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh`（`spec-example: idd-close-merge-completeness / the list is read whole and the baseline is the fetched commit`）。

## 1. 測試

- [x] 1.1 替身 `gh` 照 `--limit` 截斷（不給是 30）；加上第 35 筆才是真的、1000 筆全是假的、fetch 失敗、追蹤 ref 落後四個案例；既有的 baseline 斷言改成 fetch 回來的 commit；驗證：修改前 22 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-close/SKILL.md` Step 1.55：`--limit`、讀滿的處理、`FETCH_HEAD` 當 baseline；驗證：suite 112 項全過
