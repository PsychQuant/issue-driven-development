## 1. 測試

- [x] 1.1 `tests/idd-clone-cleanup`：檢查不改任何 ref（遠端追蹤 ref 被 prune 時失敗）、查 origin 期間寫進的檔案與新 branch、查 origin 期間另一個 session 要 tree lock 被拒、`.claude/.idd` 底下的更正歸檔、附件、run state、改過的 `local.json`；驗證：改之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/idd-clone.py` 的 `cleanup`：`take_lock`、`remote_reasons` 的 namespace fetch、`fingerprint` 前後比對、`idd_reasons` 的封閉清單；說明文字與 `references/worktree-isolation.md`；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.1] CHANGELOG 併進 #836 那一條；驗證：內容檢查
