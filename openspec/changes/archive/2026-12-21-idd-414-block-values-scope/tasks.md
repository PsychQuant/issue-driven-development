## 1. 測試

- [x] 1.1 `tests/block-values` 的 `scrub`；`tests/self-contained-gates` 的 F11b–F11e（沒有 mention 不抓清單、隱私等級沒填就停）；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] helper 加 `scrub`，`idd-comment` Step 4 交給它檢查並改成有 mention 才抓清單；驗證：上述測試與 `tests/verify-scratch-paths` 通過
