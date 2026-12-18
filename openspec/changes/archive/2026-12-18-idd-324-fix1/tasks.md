測試在 `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`。

## 1. 測試

- [x] 1.1 issue 號為空、`#52`、`52 91`、`52a` 四種情形在 bash 與 `zsh -f` 下都得到非 0 的 `FINAL_STATE_RC` 與空清單；Orchestrated close 那一列含「最終狀態沒查成」；驗證：suite 多 17 項

## 2. 實作

- [x] 2.1 [after: 1.1] `added-then-deleted` 區塊的 issue 號判斷；helper 的 `--no-show-signature`；Orchestrated close 表那一列；驗證：suite 全過（118 項）

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG 的 #324 那一條補上；驗證：內容檢查
- [x] 3.2 [after: 3.1] 以 bash 5 與 `/bin/bash` 3.2 跑 close-semantic-final-state、close-test-file-pattern、skill-positional-params、skill-arg-parsing；驗證：皆 0 失敗
