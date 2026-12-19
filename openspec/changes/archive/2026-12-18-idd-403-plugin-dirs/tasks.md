測試在 `plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh`。每個 Example 的檢查上方有 `spec-example: superpowers-integration / <Example 標題>`。先寫測試、看到失敗，再改腳本。

## 1. 測試

- [x] 1.1 `check-plugin-presence` suite 加 #403 的 case：(a) 宣告的 plugin 根目錄、資料夾形式、多項、不比 marketplace；(b) 三參數看宣告的目錄；(c) 不算數的各種原因與只有分隔符；(d) 快取那份停用時不回 3；(e) 只有宣告那份有 skill；(f) 路徑含空白；(g) `check-ralph-loop.sh`；(h) 沒有宣告時 not-found 訊息逐 byte 相同、未設與空字串相同；沒有 `python3`；`IDD_SKIP_PLUGIN_CHECK=1` 仍優先。既有的 `run` 清掉 `IDD_PLUGIN_DIRS`，腳本改用跑 suite 的那個 bash；驗證：實作前 25 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/plugin-dirs.py`：讀 `IDD_PLUGIN_DIRS`，兩種形狀、只比 `name`、依宣告順序取第一個；不算數的原因是封閉列舉；驗證：suite 的 (a)(c)(f) 通過
- [x] 2.2 [after: 2.1] `check-plugin-presence.sh`：在快取之前查宣告；命中即定案、不跑 enabled 檢查、stderr 印路徑；沒有 `python3` 時不算數；not-found 訊息在有宣告時列出每個位置；沒有宣告時輸出不變；驗證：suite 全過，bash 5 與 `/bin/bash` 3.2
- [x] 2.3 [after: 2.2] 未宣告時與 origin/main 的腳本逐 byte 比對（九種情境 × 未設／空字串，bash 5 與 3.2）；驗證：18 組皆相同

## 3. 收尾

- [x] 3.1 [after: 2.2] 檔頭註解（來源順序、設定方式、信任模型）、README 的 Security model、CHANGELOG `[Unreleased]`；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 check-plugin-presence、cloud-session、idd-comment-reply、superpowers-staging；`git-fixture-isolation`、`skill-positional-params`、`skill-arg-parsing` 各一次；驗證：皆 0 失敗
