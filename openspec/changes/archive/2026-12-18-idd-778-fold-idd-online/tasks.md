測試寫在 `plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh` 與 `scripts/tests/check-existing-work/test.sh`（用 `scripts/lib/assert-helpers.sh` 與 `scripts/lib/git-fixture-helpers.sh`；GitHub 是 `cloud-session/fake-gh.py`）。每個 Example 的檢查上方有一行註解 `spec-example: <capability> / <Example 標題>`。每個測試 task 都先寫測試、先看到它失敗，再做同一組的實作 task。

## 1. 檢查的 helper

- [x] 1.1 為 Example "what the mechanical privacy line prints"、"what the commit check reads" 與 "where a push may go" 寫測試；驗證：`cloud-session` suite 在 helper 還沒寫時失敗
- [x] 1.2 [after: 1.1] 在 `scripts/lib/cloud-session.sh` 加 `idd_cloud_privacy_scan`、`idd_cloud_commit_doubts`、`idd_cloud_origin_check`、`idd_cloud_outside_authors`；驗證：1.1 的檢查通過，helper 自己的那一行不觸發

## 2. push 之前

- [x] 2.1 [after: 1.2] 為 Example "a doubt in the commits withholds the push" 寫測試（疑慮、withheld、人同意、本機不讀、origin 指到別的 repo、`push.followTags`）；驗證：測試在 `keep-commits.sh` 還沒改時失敗
- [x] 2.2 [after: 2.1] `scripts/keep-commits.sh`：雲端 push 之前與 `--check` 時查 origin、讀 commit，疑慮記成 withheld，push 不帶 tag 與 submodule；`skills/idd-all/SKILL.md` Phase 5 的 push 加同樣的旗標；驗證：2.1 的檢查與既有的 keep-commits 檢查都通過

## 3. idd-all 的雲端規則

- [x] 3.1 [after: 1.2] 為 Example "what a cloud run checks at the start"、"a doubtful premise stops a cloud run after the diagnosis" 與 "when the texts are shown first" 寫測試；whole run 加跑兩個新區塊；驗證：測試在 SKILL.md 還沒改時失敗
- [x] 3.2 [after: 3.1] `skills/idd-all/SKILL.md`：〈雲端 session：先看清單〉、Step 0.5 的 `cloud-start`、Phase 2 的 `cloud-premise`、Phase 4 的 follow-up、Phase 6 的 `Undo:`、開頭的雲端說明；驗證：3.1 的檢查通過
- [x] 3.3 為 Example "the existing-work check prints no text of a pull request" 在 `check-existing-work` suite 加檢查（既有行為，釘住它）；驗證：suite 通過

## 4. 拿掉 idd-online、文件

- [x] 4.1 [after: 3.2] 刪 `docs/idd-online/SKILL.md` 與 suite `idd-online-doc`；`docs/commands.md` 改成一句；`references/claude-code-remote-tools.md` 的 setup script 與 spxa、GitHub 呼叫表；驗證：`grep -rn idd-online` 只剩封存與 CHANGELOG 的舊條目，`docs-catalog-sync` 通過
- [x] 4.2 [after: 4.1] `plugins/issue-driven-dev/CHANGELOG.md` 的 `## [Unreleased]` 寫一段，寫明哪些對本機也成立；驗證：內容檢查，該段提到 #778 且沒有承諾規格以外的行為
- [x] 4.3 [after: 4.2] 在 bash 5 與 `/bin/bash` 3.2 下跑 cloud-session、check-existing-work、spec-change、spec-wrapper-contract、skill-arg-parsing、plan-routing-consistency、docs-catalog-sync、git-fixture-isolation，與讀到改動檔案的 suite；驗證：與 main 相比沒有新的失敗
