**GitHub-side tracker**: #467

## Why

IDD 的流程會在本機跑被開發專案的測試（TDD 循環、commit 前的全套件、verify 時的查證），但沒有任何一處規定怎麼跑，所以每個 session 各自決定，通常是序列。`pytest` 與 `swift test` 的預設都不是平行。維護者要求這兩個 runner 預設平行，而且不能因為平行讓結果變得不可信。

## What Changes

- 新的 helper `scripts/project-test.py`：`plan` 印出 IDD 要跑的測試指令（pytest：`-n auto`，有 module-scoped fixture 時加 `--dist loadfile`；swift：`--parallel`），`rerun` 印出序列重跑失敗測試的指令，`classify` 把「平行失敗」分成序列下也失敗與只在平行下失敗。helper 只印指令，不跑測試、不安裝東西。
- 沒裝 `pytest-xdist` 時不自動安裝：attended 問一次，unattended 退回序列並寫明原因。
- 設定檔新增 `project_tests`：`parallel`（關掉平行）、`workers`、`test_command`（專案自己的指令，照原樣跑、不加旗標）。
- `Implementation Complete` 多一行 `**Tests**`；verify 報告的 Scope Check 多一行 `Tests:`，寫明平行或序列與 worker 數。
- 新的說明 `references/project-tests.md`（含 `PYTEST_XDIST_WORKER` 的隔離做法）。

## Non-Goals

- IDD 自己的流程平行化（它自己的測試套件、verify 的 reviewer）：那是 #466。
- pytest 與 `swift test` 以外的 runner：照專案自己的指令跑，IDD 不加旗標。
- 改寫專案自己的測試指令或 `ci.command`。
- 改變 TDD 的委派：仍由 `superpowers:test-driven-development` 負責。

## Capabilities

### New Capabilities

- `project-test-policy`: IDD 自己組專案測試指令時的預設（平行）、降級、序列重跑、設定與報告。

### Modified Capabilities

(none)

## Impact

- Affected specs: `project-test-policy`（新）
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/project-test.py`
  - New: `plugins/issue-driven-dev/scripts/tests/project-test/test.sh`
  - New: `plugins/issue-driven-dev/references/project-tests.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
