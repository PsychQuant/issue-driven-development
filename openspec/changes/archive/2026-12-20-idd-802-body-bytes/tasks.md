測試在 `plugins/issue-driven-dev/scripts/tests/issue-body/test.sh`。

## 1. 測試

- [x] 1.1 新 suite 把三個 skill 的區塊照原文在 bash 與 `zsh -f` 執行，正文含 `\nu`、`\cdot`；驗證：修改前 chain 與 clarify 的案例失敗，diagnose 的案例通過

## 2. 實作

- [x] 2.1 [after: 1.1] 新增 `scripts/issue-body.py`，改 `idd-all-chain` 與 `idd-clarify`；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] 其餘 `echo "$VAR" |` 改成 `printf`；驗證：suite 的掃描沒有命中
- [x] 2.3 [after: 2.2] `CHANGELOG.md` 的 [Unreleased] 補上；驗證：內容檢查
