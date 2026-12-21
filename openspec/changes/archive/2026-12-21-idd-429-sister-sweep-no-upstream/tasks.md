測試在 `plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh`。每個 Example 的檢查上方有 `spec-example: <capability> / <Example 標題>`。

## 1. 測試

- [x] 1.1 `third-party-target` suite 加上 Step 4.7 的區段：把區塊從 SKILL.md 切出來，在 bash、`/bin/bash` 3.2、zsh 實跑（第三方、沒有候選、無人值守、有寫入權、權限讀不到），以及 references 的內容檢查；驗證：改 skill 前 29 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-issue/SKILL.md` Step 4.7 的區塊與一段說明；驗證：suite 的 Step 4.7 區段
- [x] 2.2 [after: 2.1] `references/third-party-target.md` 的〈sister sweep〉、`references/ic-r011-checkpoint.md` §1.3 第五列、`references/working-tree-writers.md`；驗證：suite 的內容檢查

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 `third-party-target`、`target-place` 與提到改過檔案的 suite；驗證：皆 0 失敗
