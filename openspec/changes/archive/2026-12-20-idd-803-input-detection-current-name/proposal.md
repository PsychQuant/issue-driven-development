**GitHub-side tracker**: #803

## Why

`idd-verify` 自動偵測輸入來源的 PR 搜尋用 git remote 的舊名稱，repo 改名後安靜地回零筆。

## What Changes

- 這一處先取 repo 的現行名稱，再以 `--repo` 搜尋；清單改成已接上。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `repo-current-name`: 見 spec delta。

## Impact

- Affected specs: `repo-current-name`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/repo-current-name/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
