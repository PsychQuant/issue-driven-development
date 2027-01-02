## 1. 測試

- [x] 1.1 選項的六種順序，以及放在號碼後面的選項：`commit-issue-ref` suite；驗證：把解析改回只認舊的順序時失敗
- [x] 1.2 改名之後，前面寫舊名稱的 commit 不算：`commit-issue-ref` suite 照原文跑 `idd-verify` Step 0.5 與 `idd-report` 的那幾行；它寫明既有的限制，改動之前就通過
- [x] 1.3 skill 與 reference 不用筆數決定範圍：`commit-issue-ref` suite；驗證：改動之前列出四行

## 2. 規格與文件

- [x] 2.1 [after: 1.1, 1.2] requirement「A commit lookup for an issue SHALL use the bounded pattern」寫明選項的順序與舊名稱的限制，兩列 Example 改成「on a later line」；驗證：`commit-issue-ref` suite
- [x] 2.2 [after: 1.3] `references/external-agent-delegation.md` 與 `idd-verify` Step 0 改成 `issue-ref.py --range`；驗證：`commit-issue-ref` suite
- [x] 2.3 `references/pr-issue-matching.md` 與 `CHANGELOG.md` 寫明舊名稱的限制
