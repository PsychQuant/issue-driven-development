測試在 `plugins/issue-driven-dev/scripts/tests/issue-labels/test.sh`。每個 Example 的檢查上方有 `spec-example: idd-issue-labels / <Example 標題>`。先寫測試、看到失敗，再改 skill。

## 1. 測試

- [x] 1.1 `issue-labels` suite：對 stub `gh` 跑 `issue-labels.py`（六個 Example 的前四個），再把 Step 3.A 與 3.G 的區塊從 SKILL.md 切出來實跑（後兩個 Example），外加舊寫法的對照；驗證：改 skill 前 29 項失敗（3.A、3.G 與 SKILL.md 的內容檢查）

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/issue-labels.py`：`resolve` 與 `exists`，type 的封閉列舉，查詢失敗與不存在分開；驗證：suite 的 helper 區段通過
- [x] 2.2 [after: 2.1] `idd-issue/SKILL.md`：Step 3 新增「Label 規則」，3.A 與 3.G 的三個 create 改帶 `resolve` 的結果，空陣列用 bash 3.2 也安全的寫法；`label_exists()` 改呼叫 `exists`；Step 3.5 的錯誤註解與 Step 5 的報告；驗證：`issue-labels` suite 全過
- [x] 2.3 [after: 2.2] `label-exists`、`bundle-epic-create`、`baseline-tag-guard`、`group-primary-guard` 四個 suite 跟著調整（plugin root、斷言的字串、stub）；驗證：四個 suite 全過

## 3. 收尾

- [x] 3.1 [after: 2.3] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 issue-labels、label-exists、bundle-epic-create、baseline-tag-guard、group-primary-guard、skill-positional-params、skill-plugin-root、skill-arg-parsing；驗證：皆 0 失敗
