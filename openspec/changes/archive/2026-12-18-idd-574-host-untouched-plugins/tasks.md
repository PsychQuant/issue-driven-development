測試在 `plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh`。每個 Example 的檢查上方有 `spec-example: distribution-detection / <Example 標題>`。先寫測試、看到失敗，再改指令與 skill。

## 1. 測試

- [x] 1.1 host fixture：兩個 plugin，七個各引用一個 issue 號的 commit（只改 CLI 與測試、只改一個 plugin、只改 `marketplace.json`、兩個 plugin 都改、檔名與 plugin 目錄同開頭、沒有改檔的 commit）；issue 號彼此不是前綴；另有不是 host 的幾種 fixture 與 Step 6.5 區塊的實跑；驗證：改之前 34 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `marketplace-members.py`：`--issue`、六個條件、`untouched` verdict、`Commits read` 與 `Plugins touched` 兩種 note；驗證：suite 的指令區段通過
- [x] 2.2 [after: 2.1] `idd-close` Step 6.5：把 `$NUMBER` 交給指令，`n/a` 的文字多一種，新增〈A marketplace host〉一節（六個條件的封閉列舉）；驗證：suite 在 bash、`/bin/bash` 3.2 與 zsh 實跑區塊
- [x] 2.3 [after: 2.1] `references/distribution-detection.md`：指令的用法、輸出各列與 host 一節；驗證：內容檢查

## 3. 收尾

- [x] 3.1 [after: 2.3] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 2.4 [after: 2.1] 審查後補上：搬動的檔案讀新舊兩個路徑（`--no-renames`）、merge commit 讀它相對第一個 parent 的改動、第六個條件（一個 plugin 都沒碰到時，`marketplace.json` 不得有沒交代的 entry）；驗證：先加 fixture 看到 9 項失敗，改完全過

- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 marketplace-members、resolve-plugin-candidates、distribution-detection 與其他讀 `idd-close/SKILL.md` 的 suite，另跑 git-fixture-isolation、skill-positional-params、skill-arg-parsing；驗證：皆 0 失敗
