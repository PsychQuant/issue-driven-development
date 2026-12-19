**GitHub-side tracker**: #349

## Why

manual fan-out 裡，跨模型那一席要逐項審需求，卻只收到 issue 的標題，沒有正文；標題還放在雙引號的 shell 引數裡。

## What Changes

- `verify-round.py codex-prompt` 組一份自含的提示檔：需求、diff 外的寫入、規格對照、diff，各自用隨機標記包住。
- `--instructions` 是固定文字，不含任何 issue 的內容。太大送不出去時不切分，記為沒有完成。
- 兩個 backend 的那一席收到同一份提示。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 新增一條 requirement。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
