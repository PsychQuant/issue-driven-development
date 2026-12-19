**GitHub-side tracker**: #824

## Why

三處自己列 plugin cache 找別的 plugin 的目錄或版本，用 `IDD_PLUGIN_DIRS` 宣告的 plugin 找不到，理由也說錯。

## What Changes

- `plugin-dirs.py locate` 先看宣告的目錄、再看 cache，連版本下限一起回答。
- `idd-verify` 兩處與 `idd-comment` 一處改用它；宣告的目錄沒有版本時說 version-unknown，不當成夠新。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `superpowers-integration`: 見 spec delta。
- `idd-verify`: 見 spec delta。

## Impact

- Affected specs: `superpowers-integration`, `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/plugin-dirs.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-comment/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/reply-calibrate-header/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
