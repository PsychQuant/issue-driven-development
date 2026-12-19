測試在 `plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh`（`spec-example: spec-on-every-issue / one lookup of the issue's open change`、`spec-example: spec-on-every-issue / idd-implement detects an approved plan`）。

## 1. 測試

- [x] 1.1 `open-change` 表的每一列；驗證：修改前子指令不存在
- [x] 1.2 `plan` 的 `approved_plan` 與 `--spec-change` 表的每一列，以及三份 SKILL.md 與契約的文字；驗證：修改前 26 項失敗
- [x] 1.3 `spec-wrapper-contract`：兩處的查詢改成比對同一個呼叫；替身環境帶 `CLAUDE_PLUGIN_ROOT`

## 2. 實作

- [x] 2.1 [after: 1.1] `spec-change.py open-change`；契約第 3 步與 `idd-plan` Step 2 改用它
- [x] 2.2 [after: 1.2] `spec-change.py plan`；`idd-implement` 的 argument-hint、Step 0.6、Step 2、Step 2.5
- [x] 2.3 [after: 2.2] `idd-all` 的兩種結果；`idd-plan` 的說明
