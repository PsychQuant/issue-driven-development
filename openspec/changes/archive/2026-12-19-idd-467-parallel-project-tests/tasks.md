測試在 `plugins/issue-driven-dev/scripts/tests/project-test/test.sh`。

## 1. 測試

- [x] 1.1 suite 涵蓋 `plan`（pytest、swift、設定、認 runner）、`rerun`、`classify` 與各 skill 的指標；驗證：helper 與文件都還沒有時 79 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/project-test.py` 的 `plan`、`rerun`、`classify`；驗證：suite 的 helper 部分全過
- [x] 2.2 [after: 2.1] `references/project-tests.md`、`config-protocol.md` 的 `project_tests` 一節
- [x] 2.3 [after: 2.2] `idd-implement` Step 3 與 Implementation Complete 的 `**Tests**` 行、`idd-verify` Step 3 第 7 項；驗證：suite 89 項全過（bash 5 與 bash 3.2）
