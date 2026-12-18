測試在 `plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh`（`spec-example: idd-close-routing-outcome / the block finds the pull request and the history itself`）。

## 1. 測試

- [x] 1.1 替身 `gh` 回應 `pr list`（照 `--limit` 截斷、要求 `--repo` 與 `--state merged`）；加上單獨執行、只提及、fence 裡的宣告、第 35 筆、查詢失敗、shallow clone、`git log` 失敗的案例；驗證：修改前 18 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-close/SKILL.md` Step 4.5：區塊自己查宣告的已合併 PR；`abandoned` 只在查詢成功、歷史完整時才寫；驗證：suite 85 項全過
- [x] 2.2 [after: 2.1] `references/agent-routing.md` 的列表補上兩列
