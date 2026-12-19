測試在 `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh`（`spec-example: mention-markdown-safety / which python3 runs the scan`）與 `scripts/tests/mention-markdown/test_mention_markdown.py`。

## 1. 測試

- [x] 1.1 gh-egress suite 加上 Example 表的每一列；mention-markdown 加上「換到後面的直譯器」「版本不對視同沒有」「載得了 parser 的不換」三個測試；驗證：修改前 gh-egress 有 9 項失敗
- [x] 1.2 mention-markdown 原本用「第一個 python3 壞掉」模擬 parser 不可用的測試，改成 PATH 上沒有別的 python3；驗證：它們仍然要求 exit 12

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/mention_scan_text.py` 加 `--probe`；`scripts/gh-egress.sh` 掃描失敗時才找下一個直譯器，訊息列出試過的；驗證：gh-egress、mention-markdown、cloud-session 在 bash 5 與 /bin/bash 3.2 全過
- [x] 2.2 [after: 2.1] `CHANGELOG.md`
