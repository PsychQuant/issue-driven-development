測試在 `plugins/issue-driven-dev/scripts/tests/verify-routing-record/test.sh`，兩個 Example 的檢查上方各有 `spec-example: idd-verify-routing-record / <Example 名稱>`。

## 1. 測試

- [x] 1.1 新增 `verify-routing-record`：從 SKILL.md 抽出標記的區塊，在 bash 與 zsh 下照原文執行，配替身 `gh` 與 `idd-route`；驗證：修改前第一版的 153 項裡 99 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/routing-record.py`：各值的來源、讀不到就不寫；驗證：suite 全過
- [x] 2.2 [after: 2.1] `skills/idd-verify/SKILL.md` Step 5d 的區塊改成呼叫它
- [x] 2.3 [after: 2.2] `references/agent-routing.md` 的兩段示意碼改成指向同一份實作

## 3. 收尾

- [x] 3.1 [after: 2.3] CHANGELOG `[Unreleased]` 加一條
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 verify-routing-record 與受影響的 suite；用真的 `idd-route` 0.3.0 與 GitHub 的渲染試跑一次
