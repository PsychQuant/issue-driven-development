測試在 `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh`（`spec-example: gh-egress-call-sites / which writes the call-site scan reports`）與 `scripts/tests/unattended-state/test.sh`（`spec-example: gh-egress-call-sites / what an unattended run does with a post that needs a person`）。

## 1. 測試

- [x] 1.1 rollout suite：掃描對出貨的檔案回 0、fixture 的九筆與不算的各列、用法錯誤；無人值守規則的文字檢查；驗證：修改前 7 項失敗
- [x] 1.2 unattended-state suite：`record_not_sent`、`list_not_sent` 與清單的生命週期；驗證：修改前 4 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/egress-callsites.py`；掃描抓到的呼叫處改走 wrapper（`idd-verify`、`external-agent-delegation.md`、`idd-close`、`idd-diagnose`、`idd-issue`）；`verify-scratch-paths` 的一條斷言跟著改；驗證：rollout、verify-scratch-paths 在 bash 5 與 /bin/bash 3.2 全過
- [x] 2.2 [after: 1.2] `scripts/lib/unattended-state.sh`、`references/unattended-contract.md`〈Not sent〉、`rules/privacy-scrubbing.md` 第 5 點、`idd-all` 與 `idd-all-chain` 的報告；驗證：unattended-state 全過
- [x] 2.3 [after: 2.1] `CHANGELOG.md`
