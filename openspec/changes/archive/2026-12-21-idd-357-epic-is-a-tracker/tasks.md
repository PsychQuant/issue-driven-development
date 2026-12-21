測試在 `plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh`、`plugins/issue-driven-dev/scripts/tests/bundle-epic-create/test.sh` 與 `plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh`。

## 1. 測試

- [x] 1.1 新的 `tracker-check` suite：兩個訊號、結束碼、children 的計數、`epic-body`、各 skill 的呼叫；`bundle-epic-create` 加上正文的檢查；`rest-queue` 的 classes 情境加一張只有 Phase 行的 issue。驗證：修改前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/tracker.py`、`scripts/tracker-check.py`，`rest-queue.py` 改用共用規則；驗證：`tracker-check` 與 `rest-queue` suite 通過
- [x] 2.2 [after: 2.1] `idd-issue` 的 bundle handler 改用 `epic-body`；`idd-all`、`idd-implement`、`idd-verify` 加上檢查；`idd-all-chain`、`idd-list` 各補一句；驗證：`bundle-epic-create` 在 bash 5、`/bin/bash` 3.2 與 zsh 通過
- [x] 2.3 [after: 2.2] `references/milestone-first-tracking.md`、`references/north-star-tracker.md`、`references/bundle-flags.md` 與 `CHANGELOG.md`；驗證：內容檢查
