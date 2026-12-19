**GitHub-side tracker**: #430

## Why

對 repo 有寫入權、但 repo 不在自己帳號底下時，`/idd-issue` 第一次帶附件就會在上面建立一個公開的 `attachments` release。這會通知關注者，也收不回來（維護者 2026-12-19 的決定）。

## What Changes

- `scripts/attach-upload.py`：release 不存在而 repo 的 owner 不是執行者的帳號時，不建立、不上傳，只留清單；release 已經存在就照常上傳。新旗標 `--create-release own|yes`，`yes` 表示使用者同意建立。
- `--check` 把這件事與「公開 repo」合在同一個回答裡，`/idd-issue` 互動時併成一題問；無人值守時不建立、不停下。
- `/idd-comment` 用同一支 script，所以行為相同，但不問。

## Non-Goals

- 沒上傳的檔案另存：併入 #420。
- 已經建在別人 repo 上的 release 不找也不清。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-attachments`: 兩條 requirement。
- `idd-issue-multi-finding-source`: 附件那一條多一個例外。

## Impact

- Affected specs: `issue-attachments`, `idd-issue-multi-finding-source`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/attach-upload.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/rules/process-attachments.md`
  - Modified: `docs/commands.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/attachment-retention/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
