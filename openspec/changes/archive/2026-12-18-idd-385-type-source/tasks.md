測試在 `plugins/issue-driven-dev/scripts/tests/type-source/test.sh`。每個 Example 的檢查上方有 `spec-example: <capability> / <Example 標題>`。先寫測試、看到失敗，再改 helper 與兩份 skill。

## 1. 測試

- [x] 1.1 `type-source` suite：對 stub `gh` 跑 `issue-labels.py type-signals`；抽出 `idd-diagnose` Step 1 的訊號區塊與 `idd-close` Step 0 之前的區塊，只給 `NUMBER`、`GITHUB_REPO`、`CLAUDE_PLUGIN_ROOT`，在 bash 與 `zsh -f` 下執行；stub 以真的 `jq` 套用區塊自己的 filter。驗證：改動之前 110 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/issue-labels.py`：`type-signals` 子命令，反查表由 `TYPE_LABELS` 產生；驗證：suite 的 Part 1 通過
- [x] 2.2 [after: 2.1] `skills/idd-close/SKILL.md`：Step 0 之前的區塊與四種結果的表、Meeting close 一節的來源說明、Step 0 的 meeting 分支、task 清單、summary 變體；驗證：suite 的 Part 3、Part 4 通過
- [x] 2.3 [after: 2.1] `skills/idd-diagnose/SKILL.md` Step 1：Type 訊號區塊、type label 的封閉列舉、`RESOLVED` 的四列、`### Type` 的五個值；驗證：suite 的 Part 2 通過
- [x] 2.4 [after: 2.2] `references/actionability-gate.md`：`idd-close` 讀同一個值；驗證：suite 的 Part 4 與 `actionability-gate` suite

## 3. 收尾

- [x] 3.1 [after: 2.4] CHANGELOG `[Unreleased]` 加一條
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 type-source、actionability-gate、meeting-issue-type、meeting-deliverable、issue-labels 與其他讀到這幾個檔案的 suite；驗證：皆 0 失敗
