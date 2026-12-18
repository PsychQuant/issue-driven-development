測試在 `plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh`。每個 Example 的檢查上方有 `spec-example: distribution-detection / <Example 標題>`。先寫測試、看到失敗，再寫指令。

## 1. 測試

- [x] 1.1 `marketplace-members` suite：在 fixture repo 上跑 `marketplace-members.py scan`，逐列檢查輸出（路徑字串、三種物件型、指向別的 repo、沒有判斷的各種情形、讀不了的 `marketplace.json`）；驗證：指令還不存在時 95 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/marketplace-members.py`：walk-up、判斷的 source 形式（封閉列舉）、`verdict`／`candidate`／`unjudged`／`detected`／`note` 各列；URL 的比對用 `gh_rest.split_repo`；驗證：suite 的指令區段通過
- [x] 2.2 [after: 2.1] `scripts/lib/resolve-plugin-candidates.sh` 改成呼叫這支指令；驗證：`resolve-plugin-candidates` suite 原有 6 項照舊通過
- [x] 2.3 [after: 2.1] `idd-close` Step 6.5：detection 區塊改讀這支指令的輸出，`n/a` 的 audit 用 `detected` 列，沒有判斷的 entry 寫進每一個 audit 區塊；區塊加上 `distribution-detection` 標記，suite 在 bash 與 zsh 照原文執行；驗證：suite 的 Step 6.5 區段通過
- [x] 2.4 [after: 2.3] `references/distribution-detection.md`：marketplace 一節改成這支指令的契約（兩份封閉列舉、輸出各列、找不到的情形），拿掉兩份 inline 的 bash；Schema note 改成沿革；驗證：`distribution-detection` suite 的兩項新檢查

## 3. 收尾

- [x] 3.1 [after: 2.4] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 marketplace-members、resolve-plugin-candidates、distribution-detection，另跑 git-fixture-isolation、skill-positional-params、skill-arg-parsing、skill-plugin-root；驗證：皆 0 失敗
