測試在 `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh`（`spec-example: gh-egress-identifier-net / what the identifier net does with an address`）。

## 1. 測試

- [x] 1.1 gh-egress suite 加上 Example 表的每一列；驗證：修改前 16 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/egress_body.py` 的 `identifiers`；`scripts/gh-egress.sh` 的第 5 項與 `--email-attested`；驗證：gh-egress、cloud-session、mention-markdown 在 bash 5 與 /bin/bash 3.2 全過
- [x] 2.2 [after: 2.1] `rules/privacy-scrubbing.md`、`CHANGELOG.md`
