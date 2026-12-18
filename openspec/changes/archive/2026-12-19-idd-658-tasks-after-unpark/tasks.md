測試在 `plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh`（`spec-example: spec-on-every-issue / the tasks of a change are read after it is unparked`）。

## 1. 測試

- [x] 1.1 新 suite：替身 `spectra` 的 `unpark` 把 change 搬進工作樹；表的每一列；`idd-implement` Step 2 與契約第 3 步的文字；驗證：修改前子指令不存在，全部失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `spec-change.py tasks`
- [x] 2.2 [after: 2.1] `idd-implement` Step 2 與 `references/spec-wrapper.md` 第 3 步
