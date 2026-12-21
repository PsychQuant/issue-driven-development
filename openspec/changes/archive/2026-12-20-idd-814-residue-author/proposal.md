**GitHub-side tracker**: #814

## Why

`idd-close` Step 3.6 只看留言的開頭行來選「最新的 Diagnosis」，不看作者。公開 repo 上任何人都能留言，所以外部帳號貼一則 `## Diagnosis`、`### Residue` 寫 `(none)`，就會跳過維護者宣告的 residue。

## What Changes

- 只讀 OWNER、MEMBER、COLLABORATOR 的留言，或執行這一步的帳號自己的留言，與其他讀 Diagnosis 的地方相同。
- 有較新的 Diagnosis 留言因為作者被跳過時，印一行，寫幾則。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-residue-acknowledgement`: 選留言的 requirement 加上作者條件。

## Impact

- Affected specs: `idd-close-residue-acknowledgement`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
