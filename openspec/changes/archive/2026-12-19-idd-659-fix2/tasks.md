測試在 `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`，接在 `spec-example: local-ci-gate / what is stored` 那一組。

## 1. 測試

- [x] 1.1 `idd-ci-gate` suite 加：state 資料夾存在但 git 不忽略它時，閘門通過而資料夾裡沒有結果檔；驗證：實作前這一項失敗（寫出了結果檔）

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-ci-gate.sh` 的 `store_result`：`git check-ignore -q` 不是 0 就不寫；驗證：suite 全過
- [x] 2.2 [after: 2.1] `references/working-tree-writers.md`、`references/config-protocol.md`、`idd-all/SKILL.md` 的說明

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 idd-ci-gate、rest-queue（它檢查寫入端的盤點）；驗證：皆 0 失敗
