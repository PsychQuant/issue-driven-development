**GitHub-side tracker**: #415

## Why

`idd-implement` Step 5b 直接用 `gh release upload --clobber` 上傳圖表：公開 repo 不問、會蓋掉同名附件、連結固定寫 github.com。

## What Changes

- 圖表改走 `scripts/attach-upload.py`，規則與附件相同；無人值守時不上傳、只留清單、不停下。

## Non-Goals

(none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-attachments`: 新增一條 requirement。

## Impact

- Affected specs: `issue-attachments`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`
  - Modified: `plugins/issue-driven-dev/rules/process-attachments.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/attachment-retention/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
