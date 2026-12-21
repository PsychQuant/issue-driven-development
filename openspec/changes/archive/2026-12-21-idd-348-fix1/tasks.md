測試在 `plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh` 與 `plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh`。

## 1. 測試

- [x] 1.1 `commit-issue-ref` 的 drift guard 拿掉例外，另查 `marketplace-members.py` 用 `issuerefs.git_ere`；驗證：修改前這兩項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/marketplace-members.py` 改用有邊界的 pattern；`idd-close`、`distribution-detection.md`、`pr-issue-matching.md` 的文字；驗證：`commit-issue-ref`、`marketplace-members`、`distribution-detection` 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `CHANGELOG.md` 的 #348 條目改寫；驗證：內容檢查
