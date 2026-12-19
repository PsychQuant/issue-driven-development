測試在 `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh`（`spec-example: gh-egress-call-sites / the four writes that went around the wrapper`）。

## 1. 測試

- [x] 1.1 rollout suite 加上四個 skill 的 wrapper、attestation、`privacy_scrub_gate`，四行原文的 refute，以及 `idd-clarify` 不接管線；驗證：修改前 17 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] 四個 SKILL.md 的呼叫處、Step 0 task、被拒時的處理；驗證：rollout suite 在 bash 5 與 /bin/bash 3.2 全過
- [x] 2.2 [after: 2.1] `CHANGELOG.md`
