測試在 `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`。

## 1. 規格與標記

- [x] 1.1 兩個 requirement 加 Example；suite 加五個 `spec-example:` 標記；驗證：`spec-change.py links --base origin/main` 回 `missing: []`

## 2. 收尾

- [x] 2.1 [after: 1.1] 以 bash 5 與 `/bin/bash` 3.2 跑 close-semantic-final-state；驗證：皆 0 失敗
