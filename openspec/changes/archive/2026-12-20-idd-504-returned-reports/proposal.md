**GitHub-side tracker**: #504

## Why

Claude Code 拒絕 subagent 寫報告檔，而 `idd-verify` 要求每個 reviewer 寫 `findings_*.md`。每一輪都違反 skill，還出現過教 reviewer 繞過檢查的情形。

## What Changes

- reviewer 用最後一則訊息的文字回傳，結尾列 `FINDING` 行；coordinator 用 `verify-round.py save` 原樣存檔。
- 是否完成看有沒有回傳報告；沒有就重派一次，再沒有才由 coordinator 代審並標示。
- 寫入被拒時不換方法寫同一個檔。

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
