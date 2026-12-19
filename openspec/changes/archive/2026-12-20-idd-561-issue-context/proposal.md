**GitHub-side tracker**: #561

## Why

reviewer 的 context 含整個 issue 正文，`## Current Status` 裡寫給操作者的步驟也在不可信區塊裡，每一輪都被當成疑似指令回報。

## What Changes

- `verify-round.py context` 把需求與流程狀態分開：reviewer 讀標題與 `## Current Status` 以外的正文，另有一句說明與 phase。
- 分不出界線時正文整份保留，並說明那一段是流程狀態。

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
