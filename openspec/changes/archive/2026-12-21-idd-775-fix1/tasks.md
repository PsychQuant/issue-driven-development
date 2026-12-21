測試在 `plugins/issue-driven-dev/scripts/tests/issue-last/test.sh`。

## 1. 測試

- [x] 1.1 `issue-last` 檢查補留言那一句帶 `--repo "$GITHUB_REPO"`；驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `references/issue-last.md` Step 7；驗證：suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 這一批 #775 的條目補一句；驗證：內容檢查
