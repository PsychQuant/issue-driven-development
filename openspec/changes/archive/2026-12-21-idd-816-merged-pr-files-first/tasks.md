測試在 `plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh`（`spec-example: distribution-detection / the merged pull request is read before the local history`），`gh` 以 `IDD_GH_BIN` 指到的替身回答。

## 1. 測試

- [x] 1.1 PR 碰到 plugin 而本機 commit 沒有、本機沒有 commit、搬動的檔案、`marketplace.json`、檔案數對不上、只提及與早於 issue 的 PR、GitHub 不回答、獨立的程式 repo、不帶 `--github-repo`、詞界；驗證：改之前 17 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/issueprs.py`：在哪個 repo 找、宣告的判定、依建立時間由新到舊讀到 issue 建立之前為止、PR 的檔案清單；驗證：suite 通過
- [x] 2.2 [after: 2.1] `marketplace-members.py`：`--github-repo`、四種結果、詞界、note 的來源；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 皆 0 失敗
- [x] 2.3 [after: 2.2] `idd-close` Step 6.5 把 `$GITHUB_REPO` 交給指令並改寫〈A marketplace host〉；`references/distribution-detection.md` 寫四種結果的表；驗證：suite 實跑 Step 6.5 區塊（bash 與 zsh）

## 3. 收尾

- [x] 3.1 [after: 2.3] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
