測試在 `plugins/issue-driven-dev/scripts/tests/commit-issue-ref/test.sh` 與 `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`。

## 1. 測試

- [x] 1.1 新 suite `commit-issue-ref`：暫存 repo 的 commit 組照 Example 逐列斷言、`--then`、不是 issue 號的輸入、`close-final-state.py` 的 `-E`、drift guard（沒有邊界的 `--grep` 只剩點名的例外）、`idd-verify` 的整行比對；驗證：修改前 21 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/issuerefs.py` 加 `git_ere`；新增 `scripts/issue-ref.py`；`scripts/close-final-state.py` 用 `-E`；七份 SKILL.md 的呼叫點、`idd-verify` 的整行比對、references 與 `idd-comment` 的文字；驗證：`commit-issue-ref` 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 2.1] `close-semantic-final-state` 的文字鎖改成 `$REF_RE`，「helper 不在」的 fixture 改成只缺 `close-final-state.py` 的 plugin root，另加「pattern 建不出來」一列；驗證：bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.3 [after: 2.1] `CHANGELOG.md` 的 [Unreleased] 補上；驗證：內容檢查
