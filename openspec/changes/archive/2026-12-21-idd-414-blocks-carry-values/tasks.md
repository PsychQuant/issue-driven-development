## 1. 測試

- [x] 1.1 `tests/block-values`：形狀檢查的每一種值；驗證：helper 不存在時失敗
- [x] 1.2 `tests/self-contained-gates`：六個區塊從 SKILL.md 切出來，在新的 shell 照字面執行要停下、填入後要執行；驗證：修改前 `idd-implement`、`idd-all-chain` 的三個區塊以 0 結束

## 2. 實作

- [x] 2.1 [after: 1.1] 新增 `scripts/block-values.py`；驗證：`tests/block-values` 通過
- [x] 2.2 [after: 1.2, 2.1] 改六個區塊，`idd-comment` 的驗證與送出併成一次呼叫；驗證：`tests/self-contained-gates`、`tests/clarity-gate`、`tests/check-existing-work`、`tests/verify-scratch-paths` 通過
- [x] 2.3 [after: 2.2] 調降 `tests/cross-block-vars/limits.tsv`，新增 `references/self-contained-blocks.md`；驗證：`tests/cross-block-vars` 通過
