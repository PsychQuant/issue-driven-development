測試在 `plugins/issue-driven-dev/scripts/tests/baseline-tag-target/test.sh`。每個 Example 的檢查上方有 `spec-example: idd-issue-baseline-tag / <Example 標題>`。先寫測試、看到失敗，再改 skill。

## 1. 測試

- [x] 1.1 `baseline-tag-target` suite：把 Step 3.6 的區塊從 SKILL.md 切出來，在 bash、`/bin/bash` 3.2、zsh 實跑；clone 有真的 bare remote，`origin` 寫成 GitHub 的 URL 並以 `url.<path>.insteadOf` 指到 bare repo；`gh` 是記錄每次呼叫的 stub。涵蓋六個 Example；驗證：改 skill 前 90 項失敗（「clone 沒有新的 tag」那一項失敗就是 issue 描述的行為）

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/baseline-tag.py`：`place` 與 `remote`；驗證：suite 的 `place` 區段通過
- [x] 2.2 [after: 2.1] `idd-issue/SKILL.md` Step 3.6：兩種情況的表、區塊加上 `api` 分支與「沒有回答就不打」、Step 0 的 task 說明、Step 5 的報告；Step 3.G 設 `GITHUB_REPO="$PRIMARY_REPO"`；驗證：`baseline-tag-target` 全過
- [x] 2.3 [after: 2.2] `baseline-tag-remote-head`、`baseline-tag-guard` 的 clone 改成 `origin` 指向 `o/r`（原本是本機路徑，照新規則會走 `api`），兩個 suite 原有的斷言不改；驗證：兩個 suite 全過，證明 `cwd` 那一種行為不變
- [x] 2.4 [after: 2.2] `references/config-protocol.md` 的 `auto_tag` 一節補上規則；驗證：suite 的內容檢查

## 3. 收尾

- [x] 3.1 [after: 2.4] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 baseline-tag-target、baseline-tag-remote-head、baseline-tag-guard、auto-tag、group-primary-guard、git-fixture-isolation；驗證：皆 0 失敗
