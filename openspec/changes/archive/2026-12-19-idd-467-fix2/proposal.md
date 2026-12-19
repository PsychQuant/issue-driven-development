**GitHub-side tracker**: #467

## Why

`parallel: false` 時 `plan` 印 `python -m pytest`，但專案自己的 pytest 設定若有 `-n auto`，實際仍是平行執行，報告卻寫序列（用 pytest-xdist 實跑確認）。另外設定檔是 FIFO 時，`plan` 會卡在開檔。

## What Changes

- `parallel: false` 而且有 `xdist` 時加 `-n 0`。
- 設定檔不是一般檔案時不讀，回 exit 4。

## Non-Goals

- 改動其他讀者或其他 requirement 的行為。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `project-test-policy`: 見上方 What Changes。

## Impact

- Affected specs: `project-test-policy`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/project-test.py`
  - Modified: `plugins/issue-driven-dev/references/project-tests.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/project-test/test.sh`
