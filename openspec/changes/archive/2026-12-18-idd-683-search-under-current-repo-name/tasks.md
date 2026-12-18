測試在 `plugins/issue-driven-dev/scripts/tests/repo-current-name/test.sh`。每個 Example 的檢查上方有 `spec-example: repo-current-name / <Example 標題>`。先寫測試、看到失敗，再接上各個呼叫點。

## 1. 測試

- [x] 1.1 `repo-current-name` suite：對 stub `gh`（`o/old` 已轉移成 `n/new`，舊名稱的搜尋回空清單）跑 `repo-current.py`、實跑 `idd-issue` Step 2a 與 `idd-find` Step 2 的區塊（含拿掉那一行的對照）、檢查每個出現搜尋的檔案；驗證：接上之前 34 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/repo-current.py`：三種結果，讀不到時印警告並沿用手上的名稱；驗證：suite 的 helper 區段通過
- [x] 2.2 [after: 2.1] `references/config-protocol.md` 新增一節：規則、三種結果、呼叫點的封閉列舉、config 不改寫；驗證：suite 的內容檢查
- [x] 2.3 [after: 2.2] 逐一接上：`idd-issue`（Step 2a 與 Step 0.5 的說明）、`idd-find`、`idd-ask`、`idd-list`、`idd-reorganize`、`idd-close`、`idd-report`、`pr-flow.md`、`pr-issue-matching.md`、`discussions-intake.md`、`ic-r011-checkpoint.md`；驗證：`repo-current-name` suite 全過

## 3. 收尾

- [x] 3.1 [after: 2.3] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 repo-current-name、idd-find、idd-ask、check-existing-work、merge-and-close-contract、spec-close-gate、discussions-intake、skill-positional-params、skill-plugin-root、skill-arg-parsing；驗證：皆 0 失敗
