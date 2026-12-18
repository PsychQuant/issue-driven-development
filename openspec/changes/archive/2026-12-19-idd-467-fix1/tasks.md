測試在 `plugins/issue-driven-dev/scripts/tests/project-test/test.sh`（`spec-example: project-test-policy / where a test_command is accepted from`）。

## 1. 測試

- [x] 1.1 每一項來源條件各一個案例（上層目錄、子目錄、不在 git 工作樹、被追蹤、group 可寫、others 可寫的資料夾、別人擁有、symbolic link 的檔與資料夾、舊檔名、`.claude` 裡有 `.git`）；驗證：修改前 36 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/project-test.py`：`test_command` 只從工作樹最上層自己的設定讀並檢查，否則 exit 6；驗證：suite 128 項全過（bash 5 與 bash 3.2）
- [x] 2.2 [after: 2.1] `references/project-tests.md`、`references/config-protocol.md` 同步
