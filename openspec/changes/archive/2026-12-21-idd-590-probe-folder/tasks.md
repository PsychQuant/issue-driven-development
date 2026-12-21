## 1. 測試

- [x] 1.1 `spec-example: idd-verify / what becomes of a round's probe directory` 的測試（verify-round）
- [x] 1.2 每個 lens 的 prompt 與引擎的 context 都有 `Probe dir:` 那一行（verify-scratch-paths）

## 2. 實作

- [x] 2.1 `scripts/verify-round.py` 的 `new`、`remove` 與清理
- [x] 2.2 `skills/idd-verify/SKILL.md`、`references/verify-round.md`、CHANGELOG

## 3. 收尾

- [x] 3.1 在 bash 5 與 `/bin/bash` 3.2 跑 verify-round、verify-scratch-paths；驗證：皆 0 失敗
