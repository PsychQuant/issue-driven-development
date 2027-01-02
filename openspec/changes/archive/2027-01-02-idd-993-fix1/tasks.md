## 1. 測試

- [x] 1.1 Example「the issue's repository written in front of the number」：`marketplace-members` suite 的那一項改成說出它檢查的內容，另加 `--issue ''` 與 `--github-repo ''` 一起是空的；驗證：後者在改動之前失敗
- [x] 1.2 Example「the commits of an issue after a rename」：`commit-issue-ref` suite 照原文跑 `idd-verify` Step 0.5 與 `idd-report` 的那幾行；驗證：改動之前失敗
- [x] 1.3 Example「what issue-ref.py takes as a repository」新增的一列：`commit-issue-ref` suite；驗證：改動之前訊息裡看得到那個值
- [x] 1.4 `idd-issue` Step 4.8 的日期從 issue 所在的 repo 讀，讀不到就停下：`self-contained-gates` suite；驗證：改動之前失敗
- [x] 1.5 文件與主規格不再寫沒有邊界的 `--grep "#N"`：`commit-issue-ref` suite；驗證：改動之前列出兩處

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「In a marketplace host only the plugins the issue touched are candidates」：`marketplace-members.py` 先看 repo，再看號碼；驗證：`marketplace-members` suite
- [x] 2.2 [after: 1.2, 1.3, 1.4] requirement「A commit lookup for an issue SHALL use the bounded pattern」：`issue-ref.py`、`idd-verify`、`idd-report` 與 `idd-issue`；驗證：`commit-issue-ref`、`self-contained-gates` 與 `repo-current-name` suite
- [x] 2.3 [after: 1.5] requirement「Verify-before-claim gate」與 `docs/commands.md` 改寫有邊界的樣式；驗證：`commit-issue-ref` suite

## 3. 文件

- [x] 3.1 `references/pr-issue-matching.md` 與 `CHANGELOG.md` 寫明以上的改變
