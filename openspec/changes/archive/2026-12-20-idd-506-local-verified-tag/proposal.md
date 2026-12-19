**GitHub-side tracker**: #506

## Why

`/idd-all` 帶起的 run 裡，verify 通過時 `idd-verify` 會推 `idd-<N>-verified`。那時 branch 還沒推、CI gate 還沒跑，推 tag 就把 commit 送上遠端。

## What Changes

- 由 `/idd-all` 帶起的 run 只打本機 tag、不推；直接跑 `/idd-verify` 時照舊（維護者 2026-12-17 的決定）。
- `idd-all` 的權限表加一列寫明。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 新增一條 requirement。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/auto-tag/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
