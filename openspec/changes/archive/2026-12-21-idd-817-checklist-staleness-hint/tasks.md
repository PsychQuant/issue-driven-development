測試在 `plugins/issue-driven-dev/scripts/tests/ic-stale/test.sh`，`gh` 以 `IDD_GH_BIN` 指到的替身回答，verify 報告用 `scripts/tests/verify-gate/fixtures` 的檔案。

## 1. 測試

- [x] 1.1 squash 合併後不出提示、PR 讀不到時照實列出、修正輪（失敗的報告與 PR 上的 commit）、較新的 IC、沒有寫入權的帳號、報告的幾種判定、PR 上的報告、直接 commit 的路徑、沒有 IC、留言讀不到、用法錯誤；`idd-close` 的區塊在 bash 與 zsh 實跑；驗證：suite 是在 helper 寫好之後才第一次跑的，不是先寫測試；事後把 helper 移開跑一次，41 項有 18 項失敗（其餘是「沒有印出某個字」與用法錯誤的結束碼，沒有 helper 時也成立）

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/ic-stale.py`；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗
- [x] 2.2 [after: 2.1] `idd-close/SKILL.md`：Step 0 之後的區塊、Step 0.5 的 TaskCreate、〈Orchestrated close〉補一句；驗證：suite 實跑區塊

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
