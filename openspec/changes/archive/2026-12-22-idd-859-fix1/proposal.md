**GitHub-side tracker**: #859

## Why

PR #869 的審查：五個 sweep 區塊把稽核內容放在固定結束符的 here-document 裡。內容可能引用 issue 或留言，其中一行剛好等於結束符時，後面的文字會被 shell 執行。

## What Changes

- 稽核內容先用 Write 工具寫成檔案，指令只從檔案讀。

## Non-Goals

- `target-place.py` 的介面不變，照舊讀標準輸入。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `third-party-target`

## Impact

- Affected specs: `third-party-target`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/target-place.py`, `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`, `plugins/issue-driven-dev/skills/idd-plan/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`, `plugins/issue-driven-dev/references/third-party-target.md`, `plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
